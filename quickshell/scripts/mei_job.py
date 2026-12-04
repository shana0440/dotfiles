import json
import os
import re
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path


def home():
    return Path(os.environ.get("MEI_HOME") or Path.home() / ".local/share/mei")


def definitions():
    for folder in ("jobs", "workers"):
        for path in (home() / folder).glob("*.toml"):
            yield tomllib.loads(path.read_text())


def legal_columns():
    board = tomllib.loads((home() / "board.toml").read_text())
    return [name for name, column in board["columns"].items()
            if name != "ATTENTION" and len(column.get("moves_to", [])) == 1]


def options():
    settings = list(definitions())
    result = subprocess.run(["mei", "board", "tags", "--json"], capture_output=True, text=True, timeout=15)
    if result.returncode != 0:
        raise ValueError(result.stderr.strip() or "Could not load existing board tags")
    tags = json.loads(result.stdout)
    return {
        "columns": legal_columns(),
        "tags": sorted(set(tags + [tag for entry in settings for tag in entry.get("requires_tags", [])])),
        "models": sorted({entry["model"] for entry in settings if entry.get("model")}),
    }


def encode_job(draft):
    if not isinstance(draft, dict):
        raise ValueError("Expected a job draft")
    name = draft.get("name", "")
    if not isinstance(name, str) or not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]*", name):
        raise ValueError("Name must start with a letter or number and use only letters, numbers, _ or -.")
    model = draft.get("model", "")
    if not isinstance(model, str) or not re.fullmatch(r"[^\s/]+/\S+", model):
        raise ValueError("Enter a model as provider/id.")
    columns = draft.get("takesFrom")
    tags = draft.get("requiresTags")
    for values in (columns, tags):
        if not isinstance(values, list) or any(not isinstance(value, str) or not value.strip() for value in values):
            raise ValueError("Columns and tags must be lists of nonempty names.")
        if len(set(values)) != len(values):
            raise ValueError("Remove duplicate columns or tags.")
    allowed = legal_columns()
    if any(column not in allowed for column in columns):
        raise ValueError("Select only legal pickup columns. Refresh the form if the board changed.")
    instructions = draft.get("instructions", "")
    if not isinstance(instructions, str):
        raise ValueError("Instructions must be text.")
    quoted = "\n".join(json.dumps(line, ensure_ascii=False)[1:-1] for line in instructions.split("\n"))
    text = (f'model = {json.dumps(model, ensure_ascii=False)}\n'
            f'takes_from = {json.dumps(columns, ensure_ascii=False)}\n'
            f'requires_tags = {json.dumps(tags, ensure_ascii=False)}\n'
            f'instructions = """\n{quoted}"""\n')
    parsed = tomllib.loads(text)
    if parsed["instructions"] != instructions:
        raise ValueError("Instructions could not be represented without changing their text.")
    return name, text.encode()


def reload():
    try:
        result = subprocess.run(["mei", "reload"], capture_output=True, text=True, timeout=30)
        if result.returncode == 0:
            return ""
        return (result.stderr.strip() or result.stdout.strip() or f"exit {result.returncode}")
    except (OSError, subprocess.TimeoutExpired) as error:
        return str(error)


def unchanged(path, identity, content):
    stat = path.lstat()
    return (stat.st_dev, stat.st_ino) == identity and path.read_bytes() == content


def rollback(path, identity, content):
    detached = None
    try:
        if not unchanged(path, identity, content):
            return "The new job was changed externally; left that file untouched.", None
        fd, temporary = tempfile.mkstemp(prefix=".recover-job-", dir=path.parent)
        os.close(fd)
        detached = Path(temporary)
        try:
            os.replace(path, detached)
        except FileNotFoundError:
            detached.unlink()
            return "", None
        if unchanged(detached, identity, content):
            return "", str(detached)
        try:
            os.link(detached, path, follow_symlinks=False)
        except FileExistsError:
            return "An external replacement raced recovery; current file retained.", str(detached)
        return "An external edit raced recovery; that version was restored untouched.", str(detached)
    except FileNotFoundError:
        return "", str(detached) if detached and detached.exists() else None
    except OSError as error:
        return str(error), str(detached) if detached and detached.exists() else None


def create(draft):
    name, content = encode_job(draft)
    directory = home() / "jobs"
    directory.mkdir(exist_ok=True)
    path = directory / f"{name}.toml"
    fd, temporary = tempfile.mkstemp(prefix=".create-job-", dir=directory)
    published = False
    cleanup_error = ""
    try:
        with os.fdopen(fd, "wb") as output:
            output.write(content)
            output.flush()
            os.fsync(output.fileno())
            stat = os.fstat(output.fileno())
            identity = (stat.st_dev, stat.st_ino)
        try:
            os.link(temporary, path)
            published = True
        except FileExistsError:
            return {"ok": False, "error": f'Job "{name}" already exists. Choose another name; nothing was overwritten.', "disk": "unchanged"}
    finally:
        try:
            os.unlink(temporary)
        except OSError as error:
            if not published:
                raise
            cleanup_error = f"Could not remove temporary file {temporary}: {error}"
    failure = cleanup_error or reload()
    if not failure:
        return {"ok": True, "name": name, "disk": "created", "runtime": "reloaded"}
    recovery, artifact = rollback(path, identity, content)
    second_failure = reload()
    return {
        "ok": False,
        "error": f"Save/reload failed: {failure}\n" +
                 (f"Recovery failed: {recovery}\n" if recovery else "This job's file was removed; unrelated files were not changed.\n") +
                 (f"Recovery copy retained at {artifact}; inspect it for concurrent edits before removing it.\n" if artifact else "") +
                 (f"Recovery reload failed: {second_failure}. Runtime state is uncertain." if second_failure else "Recovery reload succeeded; runtime matches current disk settings."),
        "disk": "external-or-unrecovered" if recovery else "restored",
        "recoveryArtifact": artifact,
        "runtime": "uncertain" if second_failure else "reloaded",
    }


def job_path(name):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]*", name):
        raise ValueError(f'"{name}" is not a job name.')
    return home() / "jobs" / f"{name}.toml"


def references(name):
    directory = home() / "workers"
    try:
        entries = sorted(os.scandir(directory), key=lambda entry: entry.name)
    except FileNotFoundError:
        return []
    except OSError as error:
        raise ValueError(f"Could not read the workers folder, so job references are unknown: {error}") from error
    found = []
    for entry in entries:
        if not entry.name.endswith(".toml"):
            continue
        worker = entry.name.removesuffix(".toml")
        try:
            settings = tomllib.loads(Path(entry.path).read_text())
        except (OSError, UnicodeDecodeError, tomllib.TOMLDecodeError) as error:
            raise ValueError(f'Could not read worker "{worker}", so its job is unknown: {error}') from error
        if not isinstance(settings.get("job"), str):
            raise ValueError(f'Worker "{worker}" names no job, so its job is unknown.')
        if settings["job"] == name:
            found.append({"name": worker, "paused": settings.get("paused") is True})
    return found


def blocked(name, workers):
    names = ", ".join(worker["name"] + (" (paused)" if worker["paused"] else "") for worker in workers)
    return {"ok": False, "blocked": True, "workers": workers, "disk": "unchanged",
            "error": f'Job "{name}" is used by {names}. Move or delete those workers first; nothing was deleted.'}


def check(name):
    path = job_path(name)
    if not path.exists():
        raise ValueError(f'Job "{name}" no longer exists.')
    workers = references(name)
    return blocked(name, workers) if workers else {"ok": True, "name": name, "workers": []}


def put_back(detached, path):
    try:
        os.link(detached, path, follow_symlinks=False)
    except FileExistsError:
        return "unrecovered", f"Recovery failed: a new job file appeared at {path}; it was kept and the deleted definition is retained at {detached}."
    except OSError as error:
        return "unrecovered", f"Recovery failed: could not restore {path}: {error}. The deleted definition is retained at {detached}."
    try:
        detached.unlink()
    except OSError as error:
        return "restored", f"The job was restored, but its hidden copy {detached} could not be removed: {error}"
    return "restored", ""


def late_references(name):
    try:
        return references(name), ""
    except ValueError as error:
        return [], f"Could not tell which workers use it now: {error}"


def delete(name):
    try:
        status = check(name)
    except ValueError as error:
        raise ValueError(f"{error} Nothing was deleted.") from error
    if not status["ok"]:
        return status
    path = job_path(name)
    fd, temporary = tempfile.mkstemp(prefix=".delete-job-", dir=path.parent)
    os.close(fd)
    detached = Path(temporary)
    try:
        os.replace(path, detached)
    except OSError:
        detached.unlink()
        raise
    try:
        workers = references(name)
    except ValueError as error:
        disk, note = put_back(detached, path)
        return {"ok": False, "error": "\n".join(filter(None, [str(error) if disk != "restored" else f"{error} Nothing was deleted.", note])),
                "disk": "unchanged" if disk == "restored" else disk}
    if workers:
        disk, note = put_back(detached, path)
        return blocked(name, workers) | ({"error": note, "disk": disk} if disk != "restored" else {})
    failure = reload()
    if not failure:
        result = {"ok": True, "name": name, "disk": "deleted", "runtime": "reloaded"}
        try:
            detached.unlink()
        except OSError as error:
            result["warning"] = f"Could not remove the hidden copy {detached}: {error}"
        return result
    disk, note = put_back(detached, path)
    second_failure = reload()
    workers, scan_error = late_references(name)
    result = {
        "ok": False,
        "error": "\n".join(filter(None, [
            f"Reload failed: {failure}",
            note if disk != "restored" else f'Job "{name}" was restored; unrelated files were not changed.',
            note if disk == "restored" else "",
            f"Recovery reload failed: {second_failure}. Runtime state is uncertain." if second_failure else "Recovery reload succeeded; runtime matches current disk settings.",
            scan_error,
        ])),
        "disk": disk,
        "runtime": "uncertain" if second_failure else "reloaded",
    }
    return result | ({"blocked": True, "workers": workers} if workers else {})


def main():
    try:
        if sys.argv[1:] == ["options"]:
            result = options()
        elif len(sys.argv) == 3 and sys.argv[1] == "check":
            result = check(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] == "delete":
            result = delete(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] == "create":
            result = create(json.load(sys.stdin) if sys.argv[2] == "-" else json.loads(sys.argv[2]))
        else:
            raise ValueError("Usage: mei-job options | mei-job create '<JSON draft>' | mei-job create - < draft.json | mei-job check <job> | mei-job delete <job>")
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        result = {"ok": False, "error": str(error), "disk": "unchanged"}
    print(json.dumps(result))


if __name__ == "__main__":
    main()
