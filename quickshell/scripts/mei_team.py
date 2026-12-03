import json
import os
import subprocess
import sys
import tomllib
from pathlib import Path


def mei_home():
    return Path(os.environ.get("MEI_HOME") or Path.home() / ".local/share/mei")


def jobs():
    listed = []
    for path in sorted((mei_home() / "jobs").glob("*.toml")):
        try:
            settings = tomllib.loads(path.read_text())
        except (OSError, tomllib.TOMLDecodeError) as error:
            listed.append({"name": path.stem, "error": str(error)})
            continue
        listed.append({
            "name": path.stem,
            "model": settings.get("model", ""),
            "takesFrom": settings.get("takes_from", []),
            "requiresTags": settings.get("requires_tags", []),
        })
    return listed


def state(worker):
    if worker["holds"]:
        return "busy"
    return "paused" if worker["paused"] else "idle"


def workers():
    result = subprocess.run(["mei", "worker", "list", "--json"], capture_output=True, text=True)
    if result.returncode != 0:
        lines = result.stderr.strip().splitlines()
        raise RuntimeError(lines[-1] if lines else "mei worker list failed")
    return [{
        "name": worker["name"],
        "job": worker["job"],
        "state": state(worker),
        "paused": worker["paused"],
        "card": {"id": worker["holds"]["id"], "title": worker["holds"]["title"]} if worker["holds"] else None,
    } for worker in json.loads(result.stdout)]


def main():
    snapshot = {"jobs": jobs(), "workers": [], "error": ""}
    try:
        snapshot["workers"] = workers()
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        snapshot["error"] = str(error)
    json.dump(snapshot, sys.stdout)


main()
