{ config, pkgs, ... }:

let
  screenTime = pkgs.writeShellApplication {
    name = "screen-time";
    runtimeInputs = [ pkgs.glib pkgs.libnotify pkgs.quickshell ];
    text = ''
      if [[ ! -v SCREEN_TIME_BROWSER_APPS ]]; then
        export SCREEN_TIME_BROWSER_APPS=${pkgs.lib.escapeShellArg (config.home.sessionVariables.SCREEN_TIME_BROWSER_APPS or "")}
      fi
      exec ${pkgs.python3}/bin/python3 ${./screen-time.py} "$@"
    '';
  };
in
{
  services.activitywatch = {
    enable = true;
    package = pkgs.aw-server-rust;
    watchers.awatcher.package = pkgs.awatcher;
  };

  systemd.user.services.activitywatch-watcher-awatcher = {
    Unit = {
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  systemd.user.services.screen-time-idle = {
    Unit = {
      Description = "Ask after each idle period whether it was working time";
      After = [ "activitywatch.service" "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${screenTime}/bin/screen-time watch-idle";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  home.packages = [ screenTime ];
}
