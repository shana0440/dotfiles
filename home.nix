{ ... }:

{
  imports = [
    ./config.nix
    ./git/git.nix
    ./neovim/neovim.nix
    ./agents/agents.nix
    ./mei/mei.nix
    ./tmux/tmux.nix
    ./rex/rex.nix
    ./shell/shell.nix
    ./programs.nix
    ./bittorrent.nix
    ./obsidian.nix
    (import ./applications.nix).homeManager
    ./browser.nix
    ./spotify/spotify.nix
    (import ./vpn/vpn.nix).homeManager
    ./kitty/kitty.nix
    ./fonts/fonts.nix
    ./gtk/gtk.nix
    ./vicinae/vicinae.nix
    (import ./file-manager/file-manager.nix).homeManager
    ./hyprland/hyprland.nix
    ./wallpaper/wallpaper.nix
    ./quickshell/quickshell.nix
    ./screen-capture/screen-capture.nix
    ./activity-watch/activity-watch.nix
    ./agent-workspace/agent-workspace.nix
  ];

  home.homeDirectory = "/home/kwguo";
}
