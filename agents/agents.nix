{ config, lib, pkgs, inputs, ... }:

let
  herdr = import ./herdr/packages.nix { inherit pkgs inputs; };
  piExitOutput = pkgs.writeShellApplication {
    name = "pi-exit-output";
    text = ''
      exec ${pkgs.python3}/bin/python3 ${./pi/exit-output.py} "$@"
    '';
  };
  agentUsage = pkgs.writeShellApplication {
    name = "agent-usage";
    text = ''
      exec ${pkgs.python3}/bin/python3 ${./usage.py}
    '';
  };
in
{
  imports = [ ./herdr/activity-watch.nix ];

  home.packages = with pkgs; [
    (import ./pi/package.nix { inherit pkgs inputs; })
    (import ./pi-roam/package.nix { inherit pkgs inputs; })
    agentUsage
    piExitOutput
  ] ++ pkgs.lib.attrValues herdr;

  home.activation.piExitOutput = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run env PI_CODING_AGENT_DIR=${lib.escapeShellArg "${config.home.homeDirectory}/.pi/agent"} \
      ${piExitOutput}/bin/pi-exit-output resume-hint
  '';

  home.file.".pi/agent/AGENTS.md".source = ./AGENTS.md;

  xdg.configFile."herdr-app/keys.json" = pkgs.lib.mkIf (herdr ? herdr-app) {
    source = ./herdr/keys.json;
  };
}
