{ config, pkgs, inputs, lib, ... }:

let
  reporting = pkgs.stdenv.isLinux && config.services.activitywatch.enable;
  herdr = import ../agents/herdr/packages.nix { inherit pkgs inputs; };
  reporter = import ../activity-watch/project-reporter.nix { inherit pkgs; } {
    name = "tmux-projects";
    script = ./projects.py;
    description = "Publish active tmux pane projects to ActivityWatch";
    runtimeInputs = [ pkgs.tmux herdr.herdr-core ];
  };
in
{
  home.packages = [ pkgs.tmux ] ++ lib.optionals reporting [ reporter.package ];
  systemd.user.services.tmux-projects = lib.mkIf reporting reporter.service;

  home.file.".tmux.conf".source = config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/dotfiles/tmux/.tmux.conf";
}
