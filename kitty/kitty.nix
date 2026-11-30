{ config, pkgs, ... }:

{
  home.packages = [ pkgs.kitty ];

  xdg.configFile."kitty/kitty.conf".source = config.lib.file.mkOutOfStoreSymlink
    "${config.dotfiles.directory}/kitty/kitty.conf";
  xdg.configFile."kitty/paste.py".source = config.lib.file.mkOutOfStoreSymlink
    "${config.dotfiles.directory}/kitty/paste.py";
}
