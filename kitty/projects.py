import os
from pathlib import Path

from project_events import command_json, focused_window, main, still_focused, terminal_data


def sample():
    window = focused_window("kitty")
    if not window:
        return None
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    windows = command_json([
        "kitten", "@", "--to", f"unix:{runtime}/screen-time-kitty-{window['pid']}",
        "--use-password", "never", "ls",
    ])
    for os_window in windows:
        if not os_window["is_focused"]:
            continue
        for tab in os_window["tabs"]:
            if not tab["is_focused"]:
                continue
            for pane in tab["windows"]:
                if pane["is_focused"]:
                    data = terminal_data(
                        f"kitty:{window['pid']}:{pane['id']}", pane["cwd"], pane.get("foreground_processes", []),
                    )
                    return data if still_focused(window) else None
    return None


if __name__ == "__main__":
    main("kitty", "terminal", sample)
