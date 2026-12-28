{ pkgs, inputs }:

let
  release = builtins.fromJSON (builtins.readFile inputs.tern-release);
  runtimeLibraries = with pkgs; [
    libGL
    vulkan-loader
    wayland
    libxkbcommon
    libxcb
    libpulseaudio
    pam
  ];
  desktop = pkgs.makeDesktopItem {
    name = "tern";
    desktopName = "Tern";
    comment = "Multiplexing terminal";
    icon = "so.stencil.tern";
    exec = "tern";
    categories = [ "System" "TerminalEmulator" ];
    startupWMClass = "so.stencil.tern";
  };
in
pkgs.stdenv.mkDerivation {
  pname = "tern";
  version = release.build.version;

  src = pkgs.fetchurl {
    url = release.download;
    inherit (release.file) sha256;
  };

  nativeBuildInputs = [ pkgs.autoPatchelfHook pkgs.makeWrapper ];
  buildInputs = [ pkgs.stdenv.cc.cc.lib ];

  installPhase = ''
    install -Dm755 tern $out/libexec/tern/tern
    install -Dm644 -t $out/share/licenses/tern LICENSE THIRD-PARTY-NOTICES.txt
    install -Dm644 -t $out/share/applications ${desktop}/share/applications/tern.desktop
    autoPatchelf $out/libexec/tern
    HOME=$TMPDIR XDG_DATA_HOME=$TMPDIR/share $out/libexec/tern/tern register > /dev/null
    cp -r $TMPDIR/share/icons $out/share/
    makeWrapper $out/libexec/tern/tern $out/bin/tern \
      --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath runtimeLibraries} \
      --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.zenity pkgs.xdg-utils ]}
  '';

  meta = {
    description = "Tern terminal by Stencil";
    homepage = "https://docs.stencil.so/tern";
    license = pkgs.lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "tern";
  };
}
