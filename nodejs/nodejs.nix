{ config, pkgs, ... }:

let
  npmPrefix = "${config.home.homeDirectory}/.npm-global";
in
{
  home.packages = [ pkgs.nodejs ];
  home.sessionVariables.NPM_CONFIG_PREFIX = npmPrefix;
  home.sessionPath = [ "${npmPrefix}/bin" ];
  home.file.".npmrc".text = ''
    prefix=${npmPrefix}
  '';

  programs.fish.interactiveShellInit = ''
    if not contains -- "${npmPrefix}/bin" $PATH
      set -gx PATH "${npmPrefix}/bin" $PATH
    end
  '';
}
