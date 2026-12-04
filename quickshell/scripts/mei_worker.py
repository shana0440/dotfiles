import json
import os
import re
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

from mei_job import home, legal_columns, options as job_options, reload, unchanged


def jobs():
    listed = {}
    for path in sorted((home() / "jobs").glob("*.toml")):
        try:
            settings = tomllib.loads(path.read_text())
        except (OSError, tomllib.TOMLDecodeError):
            continue
        listed[path.stem] = {
            "model": settings.get("model", ""),
            "takesFrom": settings.get("takes_from", []),
            "requiresTags": settings.get("requires_tags", []),
        }
    return listed


def changed_inheritance(draft, reviewed):
    if reviewed is None:
        return None
    current = jobs()[draft["job"]]
    changed = [key for key in ("model", "takesFrom", "requiresTags") if draft.get(key) is None and reviewed.get(key) != current[key]]
    return current if changed else None


def options():
    return {**job_options(), "jobs": jobs(), "workers": sorted(path.stem for path in (home() / "workers").glob("*.toml"))}


def names(values, kind):
    if not isinstance(values, list) or any(not isinstance(value, str) or not value.strip() for value in values):
        raise ValueError(f"{kind} must be a list of nonempty names.")
    if len(set(values)) != len(values):
        raise ValueError(f"Remove duplicate {kind.lower()}.")
    return values


def multiline(instructions):
    if not isinstance(instructions, str):
        raise ValueError("Instructions must be text.")
    return '"""\n' + "\n".join(json.dumps(line, ensure_ascii=False)[1:-1] for line in instructions.split("\n")) + '"""'


def encode_worker(draft):
    if not isinstance(draft, dict):
        raise ValueError("Expected a worker draft")
    name = draft.get("name", "")
    if not isinstance(name, str) or not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]*", name):
        raise ValueError("Name must start with a letter or number and use only letters, numbers, _ or -.")
    job = draft.get("job", "")
    if not isinstance(job, str) or job not in jobs():
        raise ValueError("Select an existing job. Refresh the form if jobs changed.")
    paused = draft.get("paused", True)
    if not isinstance(paused, bool):
        raise ValueError("Paused must be true or false.")
    lines = [f"job = {json.dumps(job)}", f"paused = {json.dumps(paused)}"]
    model = draft.get("model")
    if model is not None:
        if not isinstance(model, str) or not re.fullmatch(r"[^\s/]+/\S+", model):
            raise ValueError("Enter a model override as provider/id, or turn the override off.")
        lines.append(f"model = {json.dumps(model, ensure_ascii=False)}")
    columns = draft.get("takesFrom")
    if columns is not None:
        allowed = legal_columns()
        if any(column not in allowed for column in names(columns, "Columns")):
            raise ValueError("Select only legal pickup columns. Refresh the form if the board changed.")
        lines.append(f"takes_from = {json.dumps(columns, ensure_ascii=False)}")
    tags = draft.get("requiresTags")
    if tags is not None:
        lines.append(f"requires_tags = {json.dumps(names(tags, 'Tags'), ensure_ascii=False)}")
    instructions = draft.get("instructions", "")
    lines.append(f"instructions = {multiline(instructions)}")
    text = "\n".join(lines) + "\n"
    if tomllib.loads(text).get("instructions") != instructions:
        raise ValueError("Instructions could not be represented without changing their text.")
    return name, text.encode()


def publish(path, content):
    fd, temporary = tempfile.mkstemp(prefix=".create-worker-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as output:
            output.write(content)
            output.flush()
            os.fsync(output.fileno())
            stat = os.fstat(output.fileno())
        os.link(temporary, path)
    except BaseException:
        os.unlink(temporary)
        raise
    try:
        os.unlink(temporary)
    except OSError as error:
        return (stat.st_dev, stat.st_ino), f"Could not remove temporary file {temporary}: {error}"
    return (stat.st_dev, stat.st_ino), ""


def rollback(path, identity, content):
    detached = None
    try:
        if not unchanged(path, identity, content):
            return "The new worker was changed externally; left that file untouched.", None
        fd, temporary = tempfile.mkstemp(prefix=".recover-worker-", dir=path.parent)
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


def create(request):
    name, content = encode_worker(request)
    current_job = changed_inheritance(request, request.get("reviewedJob"))
    if current_job:
        return {
            "ok": False,
            "conflict": "job",
            "job": request["job"],
            "current": current_job,
            "error": f'Job "{request["job"]}" changed after you reviewed it. Check the updated inherited settings, then save again.',
            "disk": "unchanged",
        }
    directory = home() / "workers"
    directory.mkdir(exist_ok=True)
    path = directory / f"{name}.toml"
    try:
        identity, cleanup_error = publish(path, content)
    except FileExistsError:
        return {"ok": False, "error": f'Worker "{name}" already exists. Choose another name; nothing was overwritten.', "disk": "unchanged"}
    failure = cleanup_error or reload()
    if not failure:
        return {"ok": True, "name": name, "disk": "created", "runtime": "reloaded"}
    recovery, artifact = rollback(path, identity, content)
    second_failure = reload()
    return {
        "ok": False,
        "error": f"Save/reload failed: {failure}\n" +
                 (f"Recovery failed: {recovery}\n" if recovery else "This worker's file was removed; unrelated files were not changed.\n") +
                 (f"Recovery copy retained at {artifact}; inspect it for concurrent edits before removing it.\n" if artifact else "") +
                 (f"Recovery reload failed: {second_failure}. Runtime state is uncertain." if second_failure else "Recovery reload succeeded; runtime matches current disk settings."),
        "disk": "external-or-unrecovered" if recovery else "restored",
        "recoveryArtifact": artifact,
        "runtime": "uncertain" if second_failure else "reloaded",
    }


def main():
    try:
        if sys.argv[1:] == ["options"]:
            result = options()
        elif len(sys.argv) == 3 and sys.argv[1] == "create":
            result = create(json.load(sys.stdin) if sys.argv[2] == "-" else json.loads(sys.argv[2]))
        else:
            raise ValueError("Usage: mei-worker options | mei-worker create '<JSON draft>' | mei-worker create - < draft.json")
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        result = {"ok": False, "error": str(error), "disk": "unchanged"}
    print(json.dumps(result))


if __name__ == "__main__":
    main()
