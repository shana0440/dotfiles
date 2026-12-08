# Dashboard

Tap `Super` to open the dashboard. `Page Down` / `Page Up` switch tabs,
`Tab` / `Shift+Tab` move between the buttons of the current tab, and `Enter` or
`Space` presses one. A notification that arrives while it is open pops up
when it closes. A notification that never expires and offers buttons (e.g.
`notify-send -t 0 -A yes=Yes …`) stays in the bar until one is pressed; other
notifications show over it, then it returns. Clear all and its card's close
button leave it in place.

- **Home:** calendar and the weather from [wttr.in](https://wttr.in), located
  by your public IP. The weather pill left of the bar's clock shows details on
  hover and opens this tab on click; it hides while offline.
- **Settings:** Wi-Fi, Bluetooth, the dark/transparent theme, Do Not Disturb,
  and the input method. Click a tile to toggle it, or its `>` to join a Wi-Fi
  network, manage Bluetooth devices, or switch input method. Volume lives in
  the [status island](#status-island). Do Not Disturb keeps notifications
  in the list without popping them up, except urgent ones.
- **Network:** connection status.
- **Usage:** Claude and Codex subscription limits, also available as
  `agent-usage`. It reads the logins saved by Pi, Claude Code, or Codex CLI
  without refreshing them, so those tools stay signed in.
  `agent-usage reset-codex [CREDIT_ID]` redeems an earned Codex limit reset.
- **Pomodoro:** 25-minute focus sessions with 5-minute breaks and a 15-minute
  break after every fourth, with a notification at the end of each phase.
  Use the [Pomodoro island](#pomodoro-island) to start without the dashboard.

## Search

With the dashboard open, start typing to search it. Only matching tabs stay in
the sidebar, and the best match opens: `wifi` jumps to the settings tab. On the
usage tab, `claude` or `codex` shows only that card. `Page Down` / `Page Up`
step through the matches, `Enter` keeps the current tab, and `Esc` clears the
search.

Each tab matches its name and these keywords (`tabList` in `Dashboard.qml`):

| Tab | Keywords |
|---|---|
| Home | calendar, date, weather |
| Now playing | media, music, song, track, player |
| Notifications | alerts, messages |
| Network | ethernet, internet, connections, ip, speed |
| Settings | wifi, wi-fi, wlan, ssid, bluetooth, bt, pair, devices, theme, dark, transparent, do not disturb, dnd, quiet, input method, keyboard, language, ime |
| System | cpu, gpu, memory, ram, vram, storage, disk |
| Usage | claude, codex, agent, limit, quota |
| Pomodoro | timer, focus, break |
| Power | shutdown, power off, restart, reboot, lock, log out, logout |

## Pomodoro island

Click **Focus** left of the status island to start. Click the countdown to open
the timer controls in the right panel. Click outside to return to the bar.
When focus ends, click **Take a break** to start the break.

## Status island

The island at the right end of the bar holds the speaker and, when apps run in
the background with a tray icon, a layers button.

Scroll on the speaker to change the volume. Click it to expand the island into
the sound view: the output and input volume, with `>` to pick each device, and
the volume of each app playing sound. Click an app's icon to mute it. `Esc` or
a click outside closes it.

Click the layers button to expand the island with the background apps. Click
it again, or click anywhere outside the island, to collapse it.
Click a background app to open it, middle-click for its secondary action, and
right-click for its menu. In the menu, `Left` leaves a submenu and `Esc`
closes it.
