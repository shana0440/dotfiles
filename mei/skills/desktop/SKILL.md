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
  `showPomodoro` / `hidePomodoro` for timer controls), `sound`
  (output, input and app volume, audio devices), `windowSwitcher` (the
  Super+Tab window list), `pet` (the cat hopping along the bottom of the screen; `poke` toggles the
  phone, `jump left|right` or `goTo <x>` moves it, `show` and `hide` it), `usage` (the dashboard's
  cached Claude and Codex limits; `refresh` checks now), `sidebar` (the mei team sidebar
  behind the water drop on the right screen edge: workers, their state and held card,
  and jobs; `open`, `close`, `toggle`, `refresh`). Each has a `state` function
  that reads it. Leave the rest to the shell itself.

### Create a job

Call `sidebar createJob`, then `sidebar jobDraft '<JSON>'` with `name`, `model`
(`provider/id`), `takesFrom`, `requiresTags` and multiline `instructions`; call
`saveJob`. Read `state`'s `jobForm` for choices, errors, save outcome,
whether the model dropdown is open (`modelSuggestionsOpen`) and a draft
whose `instructions` preview is capped at 512 UTF-16 code units;
`instructionsLength` and `instructionsTruncated` describe the full retained text.
Read it with `sidebar jobInstructions <offset> <limit>`: the JSON reply contains
`text`, `offset`, `totalLength` and `nextOffset` (null at EOF). Start at 0 and
follow `nextOffset` and join the chunks. Offsets and lengths use UTF-16 code
units; limit is clamped to 1–4096 and offset to the
text bounds. Surrogate pairs stay intact: an offset inside a pair moves back one
unit, and a one-unit limit can return a whole two-unit pair. Keep the draft
unchanged during a multi-chunk read. Reads also work after successful save hides
the form.
`cancelJob` and closing a dirty form prompt for `continueJob` or `discardJob`.
Names are fixed after creation; duplicates require another name.

### Edit a job

Call `sidebar editJob <name>`; the form loads the job's settings and `jobForm`
reports `editing`, `loading` and `affectedWorkers` (each worker using the job and
its state). A nonempty `problem` names what must change before the loaded
settings can be saved. Change it with `jobDraft` (the name stays fixed) and `saveJob`.
Saved changes apply to cards workers take next; held cards keep running. When the
file changed on disk since the form loaded it, `jobForm.conflict` is true: call
`overwriteJob` to save the draft over it, or `discardJobConflict` to drop the
draft and load the current settings. If that load fails, the draft, the conflict
and the unsaved-changes prompt stay; fix the file and discard again, or overwrite.
A job deleted on disk is also a conflict: `overwriteJob` recreates it unless
another file appeared there meanwhile, and `discardJobConflict` closes the form
and says so in `state`'s `notice`.

For direct configuration automation, run `mei-job options`, `mei-job show <name>`
(settings as a draft, its `revision`, the `workers` using it, and any `problem`), or `mei-job
create '<JSON>'` with the same draft, or `mei-job create - < draft.json` for large
drafts. `mei-job update` takes the same draft plus the `revision` it was loaded
from; a changed file returns `conflict` and `currentRevision`, which you pass as
`revision` to overwrite. A deleted file has `currentRevision` `null`; passing `null`
recreates the job only if it is still absent (`disk: recreated`). `show` of a missing
job returns `missing: true`. All honor `MEI_HOME`; create and update return JSON
describing disk/runtime state and reload recovery. Inspect a reported `recoveryArtifact` for concurrent
edits before removing it; this hidden copy is excluded from mei's job list. When `disk` is
`draft-saved-external-kept`, the draft is on disk, the external version is that artifact and mei
was not reloaded: merge them, then run `mei reload`. A reported `leftover` is the replaced copy;
`note` says why it was kept. If it could not be checked or another program had it open,
compare it with the job file before deleting it; otherwise it is a hidden duplicate you can delete.
If the replaced file cannot be read or opened at all during `update`, the save is not published:
the file is put back, a readable one is reported as `conflict`, and an unreadable one is an error with
`runtime` `not-reloaded`. The same failure while undoing a save after a failed reload reports
`disk` `external-or-unrecovered` and still reloads again.

### Create a worker

Call `sidebar createWorker`, then `sidebar workerDraft '<JSON>'` with `name`, an
existing `job`, `paused` (default `true`) and multiline `instructions` appended to
the job's. `model`, `takesFrom` and `requiresTags` override the job: omit them or
set `null` to inherit; `[]` is an explicit empty override. Call `saveWorker`.
Read `state`'s `workerForm` for choices (`jobs` with their settings), the
`inherited` settings, `duplicateName`, errors and save outcome. Its draft preview,
`sidebar workerInstructions <offset> <limit>`, and `cancelWorker`,
`continueWorker` and `discardWorker` work like the job form's.

When Save finds that the job changed, the form shows the job's new settings
and keeps the draft; check them and save again. When a worker with the same name
was created after the form loaded, `workerForm.conflict` is set: call
`overwriteWorker` to replace that version, or `discardWorkerConflict` to drop the
draft and load its current settings (`loadedFrom`). If that worker was removed or
cannot be read, Discard keeps the draft and sets `error`.

### Edit a worker

Call `sidebar editWorker <name>` (the name stays fixed); `workerForm.editing` names
the worker and `heldCard` its running card, which keeps running. The draft holds the
raw file settings: `null` means inherited, `[]` an explicit empty override. Change
it with `workerDraft` (set `job` to see the new `inherited` values; set `model`,
`takesFrom` or `requiresTags` to `null` to restore inheritance), then `saveWorker`.
Changes, including `paused`, apply from the worker's next card. Save, cancel and
conflicts work as when creating; a conflict also arises when the file changed on disk
since loading or the job's inherited values changed after you reviewed them (Overwrite
keeps the draft with the new values; Discard reloads the worker), and Discard on a worker deleted elsewhere closes the form. Outside
the sidebar, pass the `version` from `mei-worker load <name>` to
`mei-worker update '<JSON>'` (or `-`), with `null` to recreate a deleted worker.

For direct automation, run `mei-worker options`, `mei-worker load <name>` (choices
plus that worker's settings) or `mei-worker create '<JSON>'` (or `-` for stdin)
with the same draft; it behaves like `mei-job`, and reports leftover backups in
`warning`. Add
`reviewedJob` (the job's settings from `options`) to reject a save after the
job changed, and `overwrite` (a conflict's `version`) to replace that exact
version. Enable a paused worker with `mei worker resume <name>`.

### Delete a worker

Call `sidebar deleteWorker <name>` to open its confirmation, then
`confirmDeleteWorker` or `cancelDeleteWorker`. Read `state`'s `workerDelete`:
`card` is the card a busy worker holds, `deletable` says whether confirming will
delete, `busyChanged` means the worker became busy after the confirmation opened,
and `outcome` holds the delete result. A worker is never deleted while it holds
a card, and never when its busy state cannot be read.

Without the sidebar, run `mei-worker check <name>` or `mei-worker delete <name>`.
Delete reports `disk` (`deleted`, `unchanged`, `restored` or `unrecovered`) and
`runtime` (`reloaded` or `uncertain`); after a failed reload it restores the
worker and reloads again.

### Delete a job

Call `sidebar deleteJob <name>` to open its confirmation, then
`confirmDeleteJob` or `cancelDeleteJob`. Read `state`'s `jobDelete`: `workers`
lists the workers (with `paused`) that block deletion, `deletable` says whether
confirming will delete, `referencesChanged` means workers started using the job
after the confirmation opened, and `outcome` holds the delete result. A job is
never deleted while any worker uses it; move or delete those workers first.

Without the sidebar, run `mei-job check <name>` or `mei-job delete <name>`.
Delete reports `disk` (`deleted`, `unchanged`, `restored` or `unrecovered`) and
`runtime` (`reloaded` or `uncertain`); after a failed reload it restores the job
and reloads again.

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
| Show the user something | `notify-send '<title>' '<body>'` |
| Start, resume, or pause Pomodoro | `quickshell ipc call pomodoro start` (current phase) or `quickshell ipc call pomodoro pause`; check `pomodoro state` |
| Turn notification sounds on or off | `quickshell ipc call notifications sound true` or `quickshell ipc call notifications sound false` |
| Use the clipboard | `wl-copy`, `wl-paste` |
| Volume | `quickshell ipc call sound state`, `quickshell ipc call sound setVolume 40`, `quickshell ipc call sound setAppVolume spotify 60` |
| Wi-Fi, Bluetooth | `nmcli`, `bluetoothctl` |
| Agent usage limits | `agent-usage` |
| Display Pi-Bolt `read` images in Kitty under tmux | Check `tmux show -gv allow-passthrough`, reload with `tmux source-file ~/.tmux.conf` if needed, then restart `pi`. |
| Manage Anki add-ons | Run `ls "${XDG_DATA_HOME:-$HOME/.local/share}/Anki2/addons21"` to list them or `anki /absolute/path/to/add-on.ankiaddon` to install a package. Use `applications.nix` to configure AnkiConnect. |
| Install the Media Preview Server plugin in Eagle | `eagle-media-preview-install`; see [Eagle on Linux](../../../eagle/README.md) |
| Play music | Run `sonora`; use `sonora --help` for command-line options |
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
