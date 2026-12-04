import argparse
import json
import os
from pathlib import Path
import tempfile


parser = argparse.ArgumentParser(description="Read or change Pi-Bolt's fullscreen exit output.")
parser.add_argument("mode", nargs="?", choices=("resume-hint", "transcript"))
args = parser.parse_args()
agent_dir = Path(os.environ.get("PI_CODING_AGENT_DIR", "~/.pi/agent")).expanduser()
path = agent_dir / "settings.json"
settings = json.loads(path.read_text()) if path.exists() else {}

if args.mode:
    settings["fullscreenExitOutput"] = args.mode
    agent_dir.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".settings-", dir=agent_dir)
    try:
        with os.fdopen(fd, "w") as output:
            json.dump(settings, output, indent=2)
            output.write("\n")
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)

print(settings.get("fullscreenExitOutput", "transcript"))
