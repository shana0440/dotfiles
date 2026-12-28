---
name: desktop
description: Control the user's Linux desktop (Hyprland and the Quickshell desktop shell). Use when the user asks to do something on their computer, such as switching workspaces, opening apps, changing the wallpaper or theme, notifications, screenshots, timers, volume, Wi-Fi, or Bluetooth, or asks what the desktop can do.
---

# Desktop

## Learn what it offers

- Features: `~/dotfiles/README.md` and the documents it links to.
- Shell commands: run `quickshell ipc show`. Use these targets:
  `dashboard`, `overview`, `wallpaper`, `wallpaperShuffle`, `theme`, `notifications`, `pomodoro`,
  `capture`, `screenshotEditor`, `lock`, `dock` (open apps; `activate <appId>`
  focuses or cycles one), `status` (background tray apps, sound view, and
  `showPomodoro` / `hidePomodoro` for timer controls), `media` (the player shown in Now playing), `sound`
  (output, input and app volume, audio devices), `windowSwitcher` (the
  Super+Tab window list), `pet` (the cat hopping along the bottom of the screen; `poke` toggles the
  phone, `jump left|right` or `goTo <x>` moves it, `show` and `hide` it), `usage` (the dashboard's
  cached Claude and Codex limits; `refresh` checks now), `sidebar` (the mei team sidebar
  behind the water drop on the right screen edge: workers, their state and held card,
  and jobs; `open`, `close`, `toggle`, `refresh`). Each has a `state` function
  that reads it. Leave the rest to the shell itself.

## Act

| To | Run |
| --- | --- |
| Use the shell | `quickshell ipc call <target> <function> [args]`, e.g. `quickshell ipc call dashboard open pomodoro` |
| See windows, workspaces, monitors | `hyprctl -j clients`, `hyprctl -j workspaces`, `hyprctl -j monitors` |
| Switch workspace | `hyprctl dispatch 'hl.dsp.focus({ workspace = 2 })'` |
| Focus, move or close a window | `hyprctl dispatch 'hl.dsp.focus({ window = "class:kitty" })'`, `hyprctl dispatch 'hl.dsp.window.move({ workspace = 3, window = "class:kitty" })'`, `hyprctl dispatch 'hl.dsp.window.close({ window = "class:kitty" })'` |
| Minimize or restore a window | `hyprctl dispatch 'hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "class:kitty" })'`; restore by moving it to a numbered workspace |
| Open an app | `hyprctl dispatch 'hl.dsp.exec_cmd("kitty")'` |
| Set the wallpaper | `wallpaper-set <image-or-video>` (files live in `~/Pictures/Wallpapers`); `quickshell ipc call wallpaperTransition state` shows the playing video |
| Shuffle the wallpaper every 5 minutes | `quickshell ipc call wallpaperShuffle on`, `off`, or `toggle`; `next` changes it now; read it with `wallpaperShuffle state` |
| Take a screenshot or record | `screen-capture-screenshot full`, `screen-capture-record full <monitor>`, `screen-capture-record stop` |
| Change the capture toolbar selection | `quickshell ipc call capture open`, then use `capture selectTarget <full\|window\|region>` and `capture selectKind <screenshot\|recording>` with `quickshell ipc call`; read the selection with `capture state` |
| Run terminals in the Rex server | `rex ls`, `rex new <label> -- <command>`, `rex capture -b <block>`, `rex server status`; run `rex --help` for the rest. Clients connect with `rex -S ssh://kwguo@<host> ls`. Check the server with `systemctl --user status rex` and `journalctl --user -u rex` |
| Show the user something | `notify-send '<title>' '<body>'` |
| Start, resume, or pause Pomodoro | `quickshell ipc call pomodoro start` (current phase) or `quickshell ipc call pomodoro pause`; check `pomodoro state` |
| Turn notification sounds on or off | `quickshell ipc call notifications sound true` or `quickshell ipc call notifications sound false` |
| Use the clipboard | `wl-copy`, `wl-paste` |
| Volume | `quickshell ipc call sound state`, `quickshell ipc call sound setVolume 40`, `quickshell ipc call sound setAppVolume spotify 60` |
| Input method | `quickshell ipc call inputMethod state`; switch with `quickshell ipc call inputMethod select <name>` using a name from `methods` |
| Cache an image from a mounted share | `python3 ~/dotfiles/quickshell/config/Services/cache_image.py <path-or-file-uri>` streams cached and refreshed local file URIs |
| Wi-Fi, Bluetooth | `nmcli`, `bluetoothctl` |
| Agent usage limits | `agent-usage` |
| Screen time per app or website | `screen-time apps` or `screen-time sites`; add `--day YYYY-MM-DD` for another day and `--json` for `[{name, seconds}]`. Time with no keyboard or mouse input for 3 minutes is an idle period; when it starts, a notification asks "Are you still there?" and the period counts only if the user answers Yes (a locked screen counts as away). `screen-time idle` lists today's idle periods and answers; `screen-time idle --working HH:MM` or `--away HH:MM` changes the one starting then. Raw events and queries: the ActivityWatch REST API at `http://127.0.0.1:5600/api/0/`. Check tracking with `systemctl --user status activitywatch activitywatch-watcher-awatcher screen-time-idle` |
| Screen time per project or folder | Run `screen-time projects` (`--day YYYY-MM-DD`, `--json`) for the focused Herdr or Kitty terminal's time, using the idle rules above. Git subfolders and worktrees share the main repository's absolute path; other folders keep their absolute path. Inside tmux, tracking follows that terminal client's active pane and its live folder, including servers selected with `-L` or `-S`. Remote Herdr paths carry a machine prefix. Tracking starts after activation; reopen Kitty windows after applying the configuration. Inspect each producer with `herdr-projects current`, `kitty-projects current`, or `tmux-projects current` (JSON, including lookup errors); replace `current` with `watch` to publish in the foreground. Check their matching user services with `systemctl --user status herdr-projects kitty-projects tmux-projects` or their journals. ActivityWatch discovers project sources by event type; see [the reporter interface](../../../activity-watch/README.md) to add one. Kitty grants only the read-only `ls` remote command. |
| Connect an MCP client to mei | Use `mei-mcp` as its stdio server command; Pi-Bolt connects automatically. Check the daemon with `systemctl --user status mei` and the connection with `pi-bolt mcp list`. |
| Browse the web in a headless Firefox | Use the `firefox` MCP server, or `firefox-mcp` as a stdio server command for other clients; each server starts Firefox with a fresh profile and deletes it on exit. Run `firefox-mcp --help` for options. |
| Play music | Run `sonora`; use `sonora --help` for command-line options |
| Control Now playing (also used by the keyboard media keys) | `quickshell ipc call media state`, `playPause`, `next`, `previous`, or `stop` |
| Control a specific media app | Use `playerctl -l` to list players and `playerctl --player=<name> <command>`; run `playerctl --help` for commands |
| Manage BitTorrent downloads | Start `qbittorrent` (Nightseed); keep it running for transfers and CLI access. Run `torrent list`, `status`, `info <hash>`, or `files <hash>` for JSON; `torrent add <magnet-or-torrent-path> [--path <directory>]`, `pause <hash>`, `resume <hash>`, or `remove <hash> [--delete-data]` to control it. The authenticated API listens on `127.0.0.1:8087`; credentials live in `$XDG_CONFIG_HOME/qBittorrent/agent.json` (default `~/.config`). Restart qBittorrent after applying configuration changes. |
| Manage the local Jellyfin server | Open [Jellyfin](http://localhost:8096) for setup and media libraries; run `systemctl status jellyfin` to check the service |
| Apps started in the tray at login | `app-autostart list`; start one again with `app-autostart start <name>`. Windows they open in the first 2 minutes after login go to the `special:magic` scratchpad (Alt+S) |

`hyprctl dispatch` takes Lua; `hyprland/hyprland.lua` in the dotfiles shows
more `hl.dsp` dispatchers. Act through these commands only. When something has
no command, tell the user it is missing.

## Ask first

- Look things up whenever it helps.
- Act when the user asks for it in the current conversation.
- Confirm with the user before you lock the screen, log out, restart or power
  off, start a recording, or close a window.
- In scheduled and background runs, report with `notify-send` and leave the
  desktop as it is.
