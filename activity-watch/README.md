# Project reporters

Keep each project's sampler and user service in the application module. Use
`project-reporter.nix` to package its script with `project_events.py`; call
`main(source, "terminal", sample)` from the script. Return `None` while the
application is unfocused. Return `terminal_data(context, cwd, processes)` while
focused; provide foreground processes with `pid`, `argv` and optional `cwd`.
The helper groups Git subfolders/worktrees and adds process IDs to the context.

Use the [desktop commands](../mei/skills/desktop/SKILL.md) to inspect producers
and read totals.

## Event interface

Publish into a separate ActivityWatch bucket per source and hostname:

- Bucket type: `screen-time.project`.
- Bucket hostname: the desktop's hostname, including for remote terminals.
- Bucket data: `{"role":"terminal"}` for a terminal source, or
  `{"role":"override"}` for a folder refinement.
- Event data: `{"context":"opaque-terminal-process-id","project":"/repo","priority":0}`.

Send heartbeats every two seconds with a five-second pulse limit. Publish an
empty context and project when inactive. Keep event durations intact; totals
exclude gaps between heartbeats and apply the existing idle rules.

A terminal source may include `processes` and `machine` for refinements. Use
`machine:cwd` for remote project names; `machine` identifies a connected
herdr-core machine. Store only process metadata needed to identify the terminal;
never include process environments.

A refinement publishes the same context with a higher priority. It replaces the
base project only while that context is active; it adds no extra time. An empty
project suppresses the base folder when resolution fails. Use a different
context whenever the foreground process changes. The reader discovers sources
by type and hostname, without an application registry.
