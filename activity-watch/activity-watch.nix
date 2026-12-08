{ pkgs, ... }:

let
  screenTime = pkgs.writeShellApplication {
    name = "screen-time";
    runtimeInputs = [ pkgs.glib pkgs.libnotify pkgs.quickshell ];
    text = ''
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

  programs.zen-browser.policies.ExtensionSettings."{ef87d84c-2127-493f-b952-5b4e744245bc}" = {
    install_url = "https://addons.mozilla.org/firefox/downloads/latest/aw-watcher-web/latest.xpi";
    installation_mode = "force_installed";
  };

  home.packages = [ screenTime ];
}
