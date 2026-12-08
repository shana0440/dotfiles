import subprocess
from datetime import datetime, timedelta
from pathlib import Path

from project_events import command, main, project_folder, terminal_events


def pane_project(data):
    for process in data.get("processes", []):
        argv = process.get("argv") or []
        program = Path(argv[0]).name if argv else process.get("name", "")
        if program != "tmux" and not program.startswith("tmux:"):
            continue
        options = []
        arguments = iter(argv[1:])
        for argument in arguments:
            if not argument.startswith("-") or argument == "--":
                break
            if argument in {"-L", "-S"}:
                value = next(arguments, None)
                if value is None:
                    raise ValueError(f"missing tmux {argument} argument")
                options += [argument, value]
            elif argument.startswith(("-L", "-S")):
                options.append(argument)
            elif argument in {"-f", "-T", "-c"}:
                next(arguments, None)
        machine = data.get("machine")
        prefix = ["hc", "exec", "--on", machine, "--timeout", "3", "--"] if machine else []
        try:
            clients = command([
                *prefix, "tmux", *options, "list-clients", "-F", "#{client_pid}\t#{pane_current_path}",
            ])
            for line in clients.splitlines():
                pid, separator, folder = line.partition("\t")
                if separator and pid == str(process["pid"]) and folder:
                    return {"context": data["context"], "project": project_folder(folder, prefix, machine)}
            raise RuntimeError(f"tmux client {process['pid']} is not attached")
        except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
            return {"context": data["context"], "project": "", "error": str(error)}
    return None


def sample():
    events = sorted(
        terminal_events(),
        key=lambda event: datetime.fromisoformat(event["timestamp"]) + timedelta(seconds=event["duration"]),
        reverse=True,
    )
    for event in events:
        data = pane_project(event["data"])
        if data:
            return data
    return None


if __name__ == "__main__":
    main("tmux", "override", sample)
