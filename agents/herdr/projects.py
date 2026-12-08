import os
from pathlib import Path

from project_events import command_json, focused_window, main, still_focused, terminal_data


def sample():
    window = focused_window("herdr-app")
    if not window:
        return None
    environ = dict(
        item.split("=", 1) for item in Path(f"/proc/{window['pid']}/environ").read_bytes().decode().split("\0")
        if "=" in item
    )
    env = os.environ | {key: value for key, value in environ.items() if key in {"HERDR_APP_HOME", "XDG_CONFIG_HOME", "HOME"}}
    if "HERDR_APP_HOME" not in environ:
        env.pop("HERDR_APP_HOME", None)
    status = command_json(["herdr-app", "status"], env)
    layout = command_json(["herdr-app", "ls"], env)
    for space in layout["spaces"]:
        for tab in space["tabs"]:
            for terminal in tab["terminals"]:
                if terminal["pane"] != status["focused_pane"]:
                    continue
                address = terminal["terminal"]
                live = command_json(["hc", "get", address], env)
                foreground = live.get("foreground")
                machine = space["machine"]
                prefix = ["hc", "exec", "--on", machine, "--timeout", "3", "--"] if machine else []
                data = terminal_data(
                    f"herdr:{address}", live["cwd"], [foreground] if foreground else [], machine, prefix,
                )
                return data if still_focused(window) else None
    return None


if __name__ == "__main__":
    main("herdr", "terminal", sample)
