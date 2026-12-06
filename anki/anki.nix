{ config, inputs, lib, pkgs, ... }:
let
  ankiPkgs = if lib.versionAtLeast pkgs.anki.version "26.09.4" then pkgs
    else inputs.nixpkgs-anki.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  ankiConnect = ankiPkgs.ankiAddons.anki-connect.withConfig {
    config = {
      webBindAddress = "127.0.0.1";
      webBindPort = 8765;
      webCorsOriginList = [ "http://localhost" ];
    };
  };
  studioSettings = {
    theme = "light";
    accent_color = "cyan";
    auto_launch_modern_ui = true;
    compat_mode = false;
  };
  configureStudio = pkgs.writeText "configure-anki-studio.py" ''
    import json
    import os
    from pathlib import Path
    import sys
    import tempfile

    path = Path(sys.argv[1]) / "Anki2/addons21/1071937836/meta.json"
    if not path.is_file():
        print("Anki Studio is not installed; skipping its settings.")
        sys.exit(0)

    metadata = json.loads(path.read_text())
    settings = json.loads(Path(sys.argv[2]).read_text())
    current = metadata.setdefault("config", {})
    if all(current.get(key) == value for key, value in settings.items()):
        sys.exit(0)

    current.update(settings)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            json.dump(metadata, output, ensure_ascii=False, indent=2)
            output.write("\n")
            output.close()
            temporary.chmod(path.stat().st_mode & 0o777)
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)
  '';
  studioConfig = pkgs.writeText "anki-studio-settings.json" (builtins.toJSON studioSettings);
  supported = lib.meta.availableOn pkgs.stdenv.hostPlatform ankiPkgs.anki;
in {
  home.packages = lib.optional supported ankiPkgs.anki;

  xdg.dataFile."Anki2/addons21/anki-connect" = lib.mkIf supported {
    source = "${ankiConnect}/share/anki/addons/anki-connect";
  };

  home.activation.configureAnkiStudio = lib.mkIf supported (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.python3}/bin/python3 ${configureStudio} \
      ${lib.escapeShellArg config.xdg.dataHome} ${studioConfig}
  '');

  warnings = lib.optional (!supported)
    "Skipping ${ankiPkgs.anki.pname}: unavailable on ${pkgs.stdenv.hostPlatform.system}.";
}
