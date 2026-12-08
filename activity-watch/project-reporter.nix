{ pkgs }:
{ name, script, description, runtimeInputs ? [ ] }:
let
  files = pkgs.runCommand "${name}-scripts" { } ''
    mkdir -p "$out"
    cp ${script} "$out/main.py"
    cp ${./project_events.py} "$out/project_events.py"
  '';
  package = pkgs.writeShellApplication {
    inherit name;
    runtimeInputs = [ pkgs.git ] ++ runtimeInputs;
    text = ''
      exec ${pkgs.python3}/bin/python3 ${files}/main.py "$@"
    '';
  };
in
{
  inherit package;
  service = {
    Unit = {
      Description = description;
      After = [ "activitywatch.service" "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${package}/bin/${name} watch";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
