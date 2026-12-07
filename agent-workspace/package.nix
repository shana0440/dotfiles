{ pkgs, inputs }:

let
  pkgsWithGlibc243 = import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/1c89083e451e891152365b799595cf7790a43325.tar.gz";
    sha256 = "0gnw7gkrh9axnknb67627mf9sbdd7sbgw3148g5lh1d8hiks4l33";
  }) { system = pkgs.stdenv.hostPlatform.system; };
  release = builtins.fromJSON (builtins.readFile inputs.agent-workspace-linux-release);
  targets = {
    x86_64-linux = "x86_64-unknown-linux-gnu";
    aarch64-linux = "aarch64-unknown-linux-gnu";
  };
  asset = pkgs.lib.findFirst
    (asset: asset.name == "agent-workspace-linux-${targets.${pkgs.stdenv.hostPlatform.system}}")
    (throw "agent-workspace-linux release has no asset for ${pkgs.stdenv.hostPlatform.system}")
    release.assets;
  commands = with pkgs; [
    coreutils dbus imagemagick openbox xorg-server xauth xclip xdotool
    xdpyinfo xprop xwininfo xterm
  ];
in
pkgsWithGlibc243.stdenv.mkDerivation rec {
  pname = "agent-workspace-linux";
  version = pkgs.lib.removePrefix "v" release.tag_name;
  src = pkgsWithGlibc243.fetchurl {
    url = asset.browser_download_url;
    sha256 = pkgs.lib.removePrefix "sha256:" asset.digest;
  };
  dontUnpack = true;
  dontStrip = true;
  nativeBuildInputs = with pkgsWithGlibc243; [ autoPatchelfHook makeWrapper ];
  buildInputs = with pkgsWithGlibc243; [ libxcb libxkbcommon stdenv.cc.cc.lib ];
  runtimeDependencies = map pkgsWithGlibc243.lib.getLib (with pkgsWithGlibc243; [
    libglvnd vulkan-loader wayland fontconfig freetype libX11
  ]);
  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/agent-workspace-linux"
    runHook postInstall
  '';
  postFixup = ''
    wrapProgram "$out/bin/agent-workspace-linux" \
      --prefix PATH : ${pkgs.lib.makeBinPath commands}
  '';
  meta = {
    description = "Private desktop workspaces for agents, controlled through CLI or MCP";
    homepage = "https://github.com/agent-sh/agent-workspace-linux";
    license = pkgs.lib.licenses.mit;
    platforms = builtins.attrNames targets;
    mainProgram = "agent-workspace-linux";
  };
}
