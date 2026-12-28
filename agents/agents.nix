{ config, lib, pkgs, inputs, ... }:

let
  herdr = import ./herdr/packages.nix { inherit pkgs inputs; };
  hasPiBoltRelease = pkgs.stdenv.hostPlatform.system != "x86_64-darwin";
  piBoltExitOutput = pkgs.writeShellApplication {
    name = "pi-bolt-exit-output";
    text = ''
      exec ${pkgs.python3}/bin/python3 ${./pi-bolt/exit-output.py} "$@"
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
    (if hasPiBoltRelease then import ./pi-bolt/package.nix { inherit pkgs inputs; }
     else pi-coding-agent)
    (import ./pi-roam/package.nix { inherit pkgs inputs; })
    agentUsage
    piBoltExitOutput
  ] ++ pkgs.lib.attrValues herdr;

  home.activation.piBoltExitOutput = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run env PI_CODING_AGENT_DIR=${lib.escapeShellArg "${config.home.homeDirectory}/.pi/agent"} \
      ${piBoltExitOutput}/bin/pi-bolt-exit-output resume-hint
  '';

  xdg.configFile."herdr-app/keys.json" = pkgs.lib.mkIf (herdr ? herdr-app) {
    source = ./herdr/keys.json;
  };
}
