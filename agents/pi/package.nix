{ pkgs, inputs }:

let
  inherit (pkgs) lib stdenv;
  sources = {
    x86_64-linux = inputs.pi-linux-x64;
    aarch64-linux = inputs.pi-linux-arm64;
    x86_64-darwin = inputs.pi-darwin-x64;
    aarch64-darwin = inputs.pi-darwin-arm64;
  };
  src = sources.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation {
  pname = "pi";
  version = (lib.importJSON "${src}/package.json").version;
  inherit src;

  nativeBuildInputs = lib.optionals stdenv.isLinux [ pkgs.autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.isLinux [
    pkgs.stdenv.cc.cc.lib
    pkgs.libxcb
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/pi" "$out/bin"
    cp -r . "$out/lib/pi/"
    chmod +x "$out/lib/pi/pi"
    substitute ${./launcher.py} "$out/bin/pi" --replace-fail '@python@' '${pkgs.python3}/bin/python3'
    chmod +x "$out/bin/pi"
    runHook postInstall
  '';

  meta = {
    description = "Pi coding agent";
    homepage = "https://github.com/earendil-works/pi";
    license = lib.licenses.mit;
    platforms = builtins.attrNames sources;
    mainProgram = "pi";
  };
}
