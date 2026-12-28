{ pkgs, inputs }:

let
  inherit (pkgs) lib stdenv;
  manifest = builtins.fromJSON (builtins.readFile inputs.pi-roam-manifest);
  system =
    {
      x86_64-linux = "linux-x64";
      aarch64-linux = "linux-arm64";
      x86_64-darwin = "darwin-x64";
      aarch64-darwin = "darwin-arm64";
    }
    .${stdenv.hostPlatform.system};
  piece =
    { file, sha256, ... }:
    pkgs.fetchurl {
      url = "https://dl.earendil.com/pi-roam/stable/files/${file}";
      inherit sha256;
    };
  node = piece manifest.pieces.node.${system};
  piEnvs = lib.mapAttrsToList (piEnvSystem: info: {
    name = piEnvSystem;
    src = piece info;
  }) manifest.pieces.piEnv;
in
stdenv.mkDerivation {
  pname = "pi-roam";
  version = manifest.build;
  src = piece manifest.pieces.pi-roam;
  sourceRoot = ".";

  nativeBuildInputs = lib.optionals stdenv.isLinux [ pkgs.autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.isLinux [ pkgs.stdenv.cc.cc.lib ];
  dontAutoPatchelf = true;
  postFixup = lib.optionalString stdenv.isLinux ''
    autoPatchelf "$out/lib/pi-roam/node"
  '';

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    build="$out/lib/pi-roam"
    mkdir -p "$build/node" "$build/pi-env" "$out/bin"
    cp -r bin node_modules "$build/"
    tar -xzf ${node} -C "$build/node"
    ${lib.concatMapStrings (p: ''
      tar -xzf ${p.src} -C "$build/pi-env"
    '') piEnvs}
    ln -s ../lib/pi-roam/bin/pi-roam "$out/bin/pi-roam"
    runHook postInstall
  '';

  meta = {
    description = "Shared space to craft agentic apps with anyone, from any device";
    homepage = "https://pi.dev/roam";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "x86_64-darwin"
      "aarch64-darwin"
    ];
    mainProgram = "pi-roam";
  };
}
