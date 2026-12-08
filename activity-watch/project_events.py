import argparse
import json
import os
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta
from pathlib import Path

SERVER = os.environ.get("ACTIVITYWATCH_URL", "http://127.0.0.1:5600")
HOST = socket.gethostname()
EVENT_TYPE = "screen-time.project"
INTERVAL = 2


def request(path, body=None):
    req = urllib.request.Request(
        f"{SERVER}/api/0/{path}",
        data=None if body is None else json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            content = response.read()
            return json.loads(content) if content else None
    except urllib.error.HTTPError as error:
        if error.code == 304:
            return None
        raise


def command(argv, env=None):
    result = subprocess.run(argv, capture_output=True, text=True, timeout=5, env=env)
    if result.returncode:
        raise RuntimeError(f"{' '.join(argv[:2])}: {result.stderr.strip()}")
    return result.stdout


def command_json(argv, env=None):
    return json.loads(command(argv, env))


def project_folder(cwd, prefix=(), machine=None):
    if not cwd or not cwd.startswith("/"):
        return ""
    folder = Path(cwd) if machine else Path(cwd).resolve()
    name = f"{machine}:" if machine else ""
    result = subprocess.run(
        [*prefix, "git", "-C", str(folder), "rev-parse", "--path-format=absolute", "--git-common-dir"],
        capture_output=True, text=True, timeout=5,
    )
    if result.returncode == 0:
        common = Path(result.stdout.strip())
        if common.name == ".git":
            return name + str(common.parent)
        root = command([*prefix, "git", "-C", str(folder), "rev-parse", "--show-toplevel"])
        return name + root.strip()
    return name + str(folder)


def terminal_data(context, cwd, processes, machine=None, prefix=()):
    folder = next((p["cwd"] for p in processes if p.get("cwd")), cwd)
    return {
        "context": context + ":" + ",".join(str(pid) for pid in sorted(p["pid"] for p in processes)),
        "project": project_folder(folder, prefix, machine),
        "processes": [{"pid": p["pid"], "argv": p.get("argv") or p.get("cmdline") or [], "name": p.get("name", "")} for p in processes],
        "machine": machine,
    }


def focused_window(app):
    window = command_json(["hyprctl", "-j", "activewindow"])
    return window if window.get("class") == app else None


def still_focused(window):
    latest = command_json(["hyprctl", "-j", "activewindow"])
    return latest.get("address") == window.get("address")


def terminal_events():
    now = datetime.now().astimezone()
    for bucket, metadata in request("buckets/").items():
        if metadata["type"] != EVENT_TYPE or metadata["hostname"] != HOST or metadata.get("data", {}).get("role") != "terminal":
            continue
        events = request(f"buckets/{bucket}/events?limit=1")
        if not events:
            continue
        event = events[0]
        end = datetime.fromisoformat(event["timestamp"]) + timedelta(seconds=event["duration"])
        if event["data"].get("context") and timedelta(0) <= now - end <= timedelta(seconds=5):
            yield event


def main(source, role, sample):
    parser = argparse.ArgumentParser(description=f"Publish {source} project events to ActivityWatch")
    parser.add_argument("command", choices=["current", "watch"])
    args = parser.parse_args()
    priority = 0 if role == "terminal" else 1

    def current():
        try:
            data = sample() or {"context": "", "project": ""}
        except (OSError, ValueError, KeyError, RuntimeError, subprocess.TimeoutExpired) as error:
            data = {"context": "", "project": "", "error": str(error)}
        return data | {"priority": priority}

    if args.command == "current":
        print(json.dumps(current()))
        return
    bucket = f"aw-project-{source}_{HOST}"
    while True:
        started = time.monotonic()
        try:
            request(f"buckets/{bucket}", {"client": source, "type": EVENT_TYPE, "hostname": HOST, "data": {"role": role}})
            data = current()
            if "error" in data:
                print(f"{source}: {data.pop('error')}", file=sys.stderr, flush=True)
            request(f"buckets/{bucket}/heartbeat?pulsetime=5", {
                "timestamp": datetime.now().astimezone().isoformat(), "duration": 0, "data": data,
            })
        except (OSError, ValueError) as error:
            print(f"{source}: {error}", file=sys.stderr, flush=True)
        time.sleep(max(0, INTERVAL - (time.monotonic() - started)))
