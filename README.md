# Dotfiles

Nix configuration for a Hyprland + Quickshell desktop on NixOS, with the same
shell, Git, Neovim, and tmux setup on macOS and WSL. User settings are managed
by Home Manager (release 26.05); the system by `nixos/`.

https://github.com/user-attachments/assets/eda09a64-dbec-4a1f-8888-92dafc196aa6

The checkout must live at `~/dotfiles`: Git, Neovim, tmux, Kitty, and Hyprland
configs are live links into it, and the NAS service reads its secret from it.

## Before you start: username

The username `kwguo` is hard-coded. To use another name, replace it in:

- `config.nix` (`home.username`)
- `home.nix`, `macos.nix`, `wsl.nix` (`home.homeDirectory`)
- `nixos/user.nix` (`user.name`) and `nixos/configuration.nix` (`networking.hostName`)
- the profile names in `flake.nix` and `Makefile`

Also review `nixos/configuration.nix` for machine choices: time zone, and
`services.nas.enable` (see [`nixos/nas/`](nixos/nas/README.md)).

## Install

- **New NixOS machine (dual boot with Windows):** follow
  [`nixos/INSTALL.md`](nixos/INSTALL.md).
- **Existing system (any OS), Home Manager only, no sudo:** clone to
  `~/dotfiles`, then pick a profile and run:

  ```sh
  export NIX_CONFIG='extra-experimental-features = nix-command flakes'
  nix run 'https://github.com/nix-community/home-manager/archive/refs/heads/release-26.05.tar.gz' -- \
    switch -b backup --flake ~/dotfiles#kwguo-aarch64-darwin
  ```

  | Profile | Platform |
  | --- | --- |
  | `kwguo-x86_64-linux`, `kwguo-aarch64-linux` | Desktop Linux (Hyprland, Kitty, apps) |
  | `kwguo-x86_64-darwin`, `kwguo-aarch64-darwin` | macOS (CLI + Kitty) |
  | `kwguo-x86_64-linux-wsl`, `kwguo-aarch64-linux-wsl` | WSL (CLI only) |

  If `home-manager` is not found afterwards, open a new login session or use
  `~/.nix-profile/bin/home-manager`.
- **Existing NixOS machine:** generate `nixos/hardware-configuration.nix` with
  `nixos-generate-config --show-hardware-config > nixos/hardware-configuration.nix`,
  set the Windows EFI UUID in `nixos/grub.nix` (or remove that entry), then run
  `make nixos` and `make home`.

New files must be `git add`ed before a flake build sees them (no commit needed).

## Day-to-day commands

Run from `~/dotfiles`. Needs GNU Make (`nix-shell -p gnumake --run 'make home'`
if it is missing).

```sh
make home          # Apply Home Manager; detects macOS / Linux / WSL. No sudo.
make nixos         # Rebuild NixOS from nixos/configuration.nix (sudo).
make update        # Update flake.lock, apply Home Manager, then sync Neovim plugins.
make nixos-update  # Update the NixOS channel and rebuild.
make shell-memory  # Show memory usage of the running Quickshell desktop shell (Linux).
```

Override the profile with `make home HOME_CONFIG=<profile>`. Keep
`home.stateVersion` and `system.stateVersion` as they are; updating packages
doesn't involve them.

What needs which command:

- Native configs need no rebuild: `git/`, `neovim/config/`, `tmux/.tmux.conf`
  (`tmux source-file ~/.tmux.conf`), `kitty/` (Ctrl+Shift+F5), and
  `hyprland/hyprland.lua` (`hyprctl reload`).
- `.nix` files under the Home Manager profiles: `make home`.
- `nixos/`, and the `nixos` modules of `applications.nix`, `vpn/`, and
  `file-manager/`: `make nixos`.
- Fish is generated from `shell/fish.nix`; edit that file. The
  login shell is set by NixOS (`make nixos`, then log in again).

The first Neovim launch downloads plugins and Mason language servers (network
required).

## Layout

| Path | Contents |
| --- | --- |
| `flake.nix` | Profiles and pinned inputs |
| `config.nix` | Shared user settings |
| `home.nix` / `macos.nix` / `wsl.nix` | Per-platform module imports |
| `programs.nix`, `shell/`, `git/`, `neovim/`, `tmux/`, `agents/` | Shared CLI tools, Fish, editors, coding agents |
| `applications.nix` | Desktop apps (Home Manager) and Steam (NixOS), and the apps that start in the tray at login (`app-autostart list`) |
| `browser.nix` | Zen, Firefox and Brave, and the `firefox` MCP server that coding agents browse with |
| `spotify/spotify.nix` | Spotify with Spicetify Marketplace (x86_64 Linux); configure themes and extensions here |
| `hyprland/`, `quickshell/`, `kitty/`, `wallpaper/`, `screen-capture/` | Desktop Linux session |
| `nixos/` | System configuration |
| [`vpn/`](vpn/README.md), [`file-manager/`](file-manager/README.md), [`eagle/`](eagle/README.md), [`nexon/`](nexon/README.md) | Optional apps |
| `agent-workspace/` | Isolated X11 desktops for coding agents |
| [`activity-watch/`](activity-watch/README.md) | ActivityWatch screen time per app, per website in Zen and per project in Herdr or Kitty; after 3 minutes without input, a notification asks "Are you still there?"; answering Yes counts the idle time as work. Read it with `screen-time apps`, `screen-time sites`, `screen-time projects` or `screen-time idle`, or open the dashboard at http://localhost:5600 (Linux desktop) |
| `mei/` | The mei assistant daemon and its `mei` command (Linux desktop) |

## Desktop shortcuts

All bindings are in `hyprland/hyprland.lua`. The main ones:

- `Super+Space`: app launcher. `Super+E`: file manager. `Super+Q`: close window.
- `Super` acts like macOS `Cmd`, separate from `Ctrl`. keyd turns `Super+C/V/X/R`
  into the Copy, Paste, Cut and Reload keys. `Super+A/Z/F/S/O/L/T/W` send `Ctrl+`
  the same key, unless the app's module sets `hyprland.appShortcuts` (see
  `obsidian.nix`).
- `Alt+F`: toggle fullscreen. `Ctrl+Up`: workspace overview.
- Title bar buttons: yellow minimizes, green maximizes, red closes.
  `Super+Alt+M` shows minimized windows; `Alt+Shift+1`…`0` brings one back.
- `Alt+1`…`Alt+0`: workspaces 1–10; add `Shift` to move the focused window.
- `Alt+S`: show or hide the scratchpad. `Alt+Shift+S`: move the focused window
  to the scratchpad and switch to it. Click the dashed icon at the end of the
  workspace island to toggle the scratchpad when it holds windows.
- `Ctrl+Left` / `Ctrl+Right`: previous / next workspace (overrides apps'
  word navigation).
- `Super+Arrow`: move focus.
- `Super+Tab`: switch to the previous window. Keep `Super` held to show the
  window list; press `Tab` or `Right` to move through it (`Shift+Tab` or `Left`
  goes back), point at a window to select it, and release `Super` or click to
  switch. `Esc` closes the list.
- `Super+Shift+S`: screen capture ([details](quickshell/config/Capture/README.md)).
- `Super+Shift+L`: lock the screen.
- `Super+Shift+W`: wallpaper picker ([details](wallpaper/README.md)).
- `Super+K`: phone for chatting with mei ([details](quickshell/config/Phone/README.md)).
- Tap `Super`: dashboard ([details](quickshell/config/Bar/README.md)).
- Layers button in the status island at the right end of the bar: background apps
  ([details](quickshell/config/Bar/README.md#status-island)).
- Right screen edge: move the pointer toward it and a drop is drawn out of
  the edge and follows the pointer; click the drop to open the mei team sidebar (workers and jobs). `Esc` or a click
  outside closes it.
- Dock at the bottom of the screen: one icon per open app, ordered by
  workspace, then left to right and top to bottom, with a dot per window.
  Click to focus the app, again to cycle its windows.

### Input methods

Fcitx5 with Mozc (Japanese) and Chewing (Zhuyin). Log out and back in after the
first `make home`.

- `Ctrl+F1` / `Ctrl+F2` / `Ctrl+F3`: English / Mozc / Chewing.
- `Ctrl+Space`: cycle input methods.
- `Super+Ctrl+Space`: toggle Hiragana ↔ Katakana in Mozc.
- The bar shows the current one beside the notification bell; click it, or use
  the input method row in the dashboard's settings tab, to pick another. In the
  list, `Tab` / `Shift+Tab` move, `Enter` or `Space` picks and `Esc` closes.
- Engine list and shortcuts live in `hyprland/hyprland.nix`; other preferences
  in `fcitx5-configtool`.

## Secrets

Secrets are Git-ignored files created from committed `*.example.*` templates:

```sh
install -m 600 path/to/secrets.example.yaml path/to/secrets.yaml
```

`secrets.yaml` and `secrets.json` are ignored everywhere; add other names to
`.gitignore` before use. Modules read them at runtime, so they stay out of the
Nix store.

## Optional services

- **AirPlay receiver:** after `make nixos`, run `uxplay -p` and choose this
  computer under **Screen Mirroring** on an Apple device on the same LAN.
- **iPhone webcam:** see [`nixos/iphone-webcam.md`](nixos/iphone-webcam.md).
- **NAS mount:** see [`nixos/nas/`](nixos/nas/README.md).

## Credits

- The Quickshell bar's island design is inspired by
  [Ding](https://ding.yusufcengiz.dev/).
