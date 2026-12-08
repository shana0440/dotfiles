{ config, pkgs, inputs, lib, ... }:
let
  herdr = import ./packages.nix { inherit pkgs inputs; };
  reporter = import ../../activity-watch/project-reporter.nix { inherit pkgs; } {
    name = "herdr-projects";
    script = ./projects.py;
    description = "Publish the focused Herdr terminal's project to ActivityWatch";
    runtimeInputs = [ pkgs.hyprland herdr.herdr-app herdr.herdr-core ];
  };
in
lib.mkIf (pkgs.stdenv.isLinux && config.services.activitywatch.enable) {
  home.packages = [ reporter.package ];
  systemd.user.services.herdr-projects = reporter.service;
}
