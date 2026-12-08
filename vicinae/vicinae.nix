{ config, lib, pkgs, ... }:

let
  settingsPath = "${config.xdg.configHome}/vicinae/settings.json";
  managedConfigName = "home-manager.json";
  googleShortcut = {
    id = "sct_google_search";
    name = "Google Search";
    icon = "builtin:globe";
    url = "https://www.google.com/search?q={query}";
    app = "zen-beta";
  };
  shortcutsPath = "${config.xdg.dataHome}/vicinae/shortcuts/shortcuts.json";
  googleShortcutFile = pkgs.writeText "vicinae-google-search.json" (builtins.toJSON googleShortcut);
  initialSettings = pkgs.writeText "vicinae-initial-settings.json" (builtins.toJSON {
    imports = [ "./${managedConfigName}" ];
  });
in
{
  programs.vicinae.enable = true;

  xdg.configFile."vicinae/${managedConfigName}".text = builtins.toJSON {
    search_files_in_root = true;
    close_on_focus_loss = true;
    pop_to_root_on_close = true;
    launcher_window.layer_shell.keyboard_interactivity = "on_demand";
    fallbacks = [ "shortcuts:${googleShortcut.id}" "files:search" ];
  };

  home.activation.vicinaeGoogleSearch = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    shortcuts=${lib.escapeShellArg shortcutsPath}
    if [[ -z "''${DRY_RUN_CMD:-}" ]]; then
      mkdir -p "$(dirname "$shortcuts")"
      if [[ ! -e "$shortcuts" ]]; then
        printf '[]\n' > "$shortcuts"
      fi
      tmp=$(mktemp "$shortcuts.XXXXXX")
      if ${lib.getExe pkgs.jq} --slurpfile shortcut ${googleShortcutFile} '
        if any(.[]; .id == $shortcut[0].id) then
          map(if .id == $shortcut[0].id then . + $shortcut[0] else . end)
        else . + $shortcut end
      ' "$shortcuts" > "$tmp"; then
        mv "$tmp" "$shortcuts"
      else
        rm -f "$tmp"
        exit 1
      fi
    fi
  '';

  home.activation.vicinaeInitializeSettings = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    settings=${lib.escapeShellArg settingsPath}
    if [[ ! -e "$settings" && ! -L "$settings" ]]; then
      run install -Dm600 ${initialSettings} "$settings"
    fi
  '';
}
