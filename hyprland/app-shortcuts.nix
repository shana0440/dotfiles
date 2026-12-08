{ config, lib, pkgs, ... }:

{
  options.hyprland.appShortcuts = lib.mkOption {
    type = lib.types.attrsOf (lib.types.attrsOf lib.types.str);
    default = { };
    example = {
      "md.obsidian.Obsidian" = {
        "SUPER + W" = "SUPER + W";
        "CTRL + W" = "";
      };
    };
    description = ''
      Shortcuts per window class. While a window of that class is focused,
      each key combination sends the combination it maps to, or nothing when
      it maps to "". These override the Super shortcuts that every other app
      receives as Ctrl shortcuts.
    '';
  };

  config.xdg.configFile."hypr/app-shortcuts.lua" = lib.mkIf pkgs.stdenv.isLinux {
    text = "return " + lib.generators.toLua { } config.hyprland.appShortcuts + "\n";
    onChange = ''
      hyprctl=/run/current-system/sw/bin/hyprctl
      if [ -x "$hyprctl" ]; then
        "$hyprctl" --instance 0 reload >/dev/null 2>&1 || true
      fi
    '';
  };
}
