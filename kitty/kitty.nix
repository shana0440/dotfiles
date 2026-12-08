{ config, pkgs, lib, ... }:

let
  reporting = pkgs.stdenv.isLinux && config.services.activitywatch.enable;
  reporter = import ../activity-watch/project-reporter.nix { inherit pkgs; } {
    name = "kitty-projects";
    script = ./projects.py;
    description = "Publish the focused Kitty terminal's project to ActivityWatch";
    runtimeInputs = [ pkgs.hyprland pkgs.kitty ];
  };
in
{
  home.packages = [ pkgs.kitty ] ++ lib.optionals reporting [ reporter.package ];
  systemd.user.services.kitty-projects = lib.mkIf reporting reporter.service;

  xdg.configFile."kitty/kitty.conf".source = config.lib.file.mkOutOfStoreSymlink
    "${config.dotfiles.directory}/kitty/kitty.conf";
  xdg.configFile."kitty/screen-time.conf".text = lib.optionalString reporting ''
    allow_remote_control password
    remote_control_password "" ls
    listen_on unix:''${XDG_RUNTIME_DIR}/screen-time-kitty
  '';
  xdg.configFile."kitty/paste.py".source = config.lib.file.mkOutOfStoreSymlink
    "${config.dotfiles.directory}/kitty/paste.py";
}
