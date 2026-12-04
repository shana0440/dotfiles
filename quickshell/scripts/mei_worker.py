import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

from mei_job import home, legal_columns, options as job_options, reload, unchanged


NAME = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9_-]*")
INHERITABLE = {"model": "model", "takesFrom": "takes_from", "requiresTags": "requires_tags"}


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


def version(content):
    return hashlib.sha256(content).hexdigest()


def as_draft(name, content):
    try:
        settings = tomllib.loads(content.decode())
    except (UnicodeDecodeError, tomllib.TOMLDecodeError) as error:
        raise ValueError(f'Worker "{name}" is not valid TOML: {error}')
    return {
        "name": name,
        "job": settings.get("job", ""),
        "paused": settings.get("paused", False),
        "instructions": settings.get("instructions", ""),
        **{key: settings.get(field) for key, field in INHERITABLE.items()},
    }


def changed_inheritance(draft, reviewed):
    if reviewed is None:
        return None
    current = jobs()[draft["job"]]
    changed = [key for key in INHERITABLE if draft.get(key) is None and reviewed.get(key) != current[key]]
    return current if changed else None


def options():
    return {**job_options(), "jobs": jobs(), "workers": sorted(path.stem for path in (home() / "workers").glob("*.toml"))}


def load(name):
    if not NAME.fullmatch(name):
        raise ValueError(f'"{name}" is not a worker name.')
    try:
        content = (home() / "workers" / f"{name}.toml").read_bytes()
    except FileNotFoundError:
        return {**options(), "ok": False, "removed": True, "error": f'Worker "{name}" was removed before Discard. Your draft is kept; save it to create the worker, or Cancel.'}
    worker = as_draft(name, content)
    choices = options()
    missing = worker["job"] not in choices["jobs"]
    return {**choices, "ok": True, "worker": worker, "version": version(content), "warning": f'Worker "{name}" uses job "{worker["job"]}", which does not exist.' if missing else ""}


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
    if not isinstance(name, str) or not NAME.fullmatch(name):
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


def remove(path, what):
    try:
        path.unlink()
    except FileNotFoundError:
        return ""
    except OSError as error:
        return f"Could not remove {what} {path}: {error}. Remove it yourself."
    return ""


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
    return (stat.st_dev, stat.st_ino), remove(Path(temporary), "temporary file")


def detach(path, prefix):
    fd, temporary = tempfile.mkstemp(prefix=prefix, dir=path.parent)
    os.close(fd)
    detached = Path(temporary)
    try:
        os.replace(path, detached)
    except BaseException:
        detached.unlink()
        raise
    return detached


class Outcome(Exception):
    def __init__(self, result):
        super().__init__(result["error"])
        self.result = result


def replace(path, name, content, confirmed, editing):
    previous = detach(path, ".replaced-worker-")
    failure = "it changed after you were shown it"
    stale = True
    try:
        if version(previous.read_bytes()) == confirmed:
            identity, warning = publish(path, content)
            return identity, previous, warning
    except FileExistsError:
        failure, stale = "another version appeared while overwriting", False
    except OSError as error:
        failure, stale = str(error), False
    problem, cleanup = restore(path, previous)
    if problem and path.exists():
        raise Outcome({**conflict(path, name, editing), "error": f"Did not overwrite: {failure}. {problem}", "recoveryArtifact": str(previous)})
    if problem:
        raise Outcome({"ok": False, "error": f"Did not overwrite: {failure}. {problem}", "disk": "unrecovered", "recoveryArtifact": str(previous), "runtime": "unchanged"})
    current = conflict(path, name, editing)
    error = current["error"] if editing and stale else f"Did not overwrite: {failure}. The version on disk was left in place; check it, then Overwrite or Discard."
    raise Outcome({**current, "error": error + (f" {cleanup}" if cleanup else ""), "warning": cleanup})


def restore(path, previous):
    try:
        os.link(previous, path)
    except FileExistsError:
        return f"A newer version appeared; the version you overwrote is kept at {previous}.", ""
    except OSError as error:
        return f"Could not restore the version you overwrote from {previous}: {error}", ""
    return "", remove(previous, "the backup of the version you overwrote")


DELETED = "The worker file was deleted elsewhere while reloading; it stays deleted on disk."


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
            return DELETED, None
        if unchanged(detached, identity, content):
            return "", str(detached)
        try:
            os.link(detached, path, follow_symlinks=False)
        except FileExistsError:
            return "An external replacement raced recovery; current file retained.", str(detached)
        return "An external edit raced recovery; that version was restored untouched.", str(detached)
    except FileNotFoundError:
        return DELETED, str(detached) if detached and detached.exists() else None
    except OSError as error:
        return str(error), str(detached) if detached and detached.exists() else None


def conflict(path, name, editing):
    try:
        current = path.read_bytes()
    except FileNotFoundError:
        removed = (f'Worker "{name}" was deleted elsewhere after you opened it. Overwrite to recreate it with your draft, or Discard your draft.'
                   if editing else f'Worker "{name}" was removed while saving. Save again to create it.')
        return {"ok": False, "conflict": "worker", "version": None, "error": removed, "disk": "unchanged"}
    return {
        "ok": False,
        "conflict": "worker",
        "version": version(current),
        "error": f'Worker "{name}" was {"changed" if editing else "created"} elsewhere after you opened this form. Overwrite it with your draft, or discard your draft and load its current settings.',
        "disk": "unchanged",
    }


def create(request):
    return save(request, request.get("overwrite"), False)


def update(request):
    if not isinstance(request, dict) or "version" not in request:
        raise ValueError("Add the version the draft was loaded from (from mei-worker load), or null to recreate a deleted worker.")
    return save(request, request["version"], True)


def save(request, confirmed, editing):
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
    previous = None
    try:
        if confirmed:
            identity, previous, warning = replace(path, name, content, confirmed, editing)
        else:
            identity, warning = publish(path, content)
    except Outcome as outcome:
        return outcome.result
    except (FileExistsError, FileNotFoundError):
        return conflict(path, name, editing)
    failure = reload()
    if not failure:
        cleanup = remove(previous, "the backup of the version you overwrote") if previous else ""
        return {"ok": True, "name": name, "disk": ("updated" if editing else "overwritten") if previous else ("recreated" if editing else "created"), "runtime": "reloaded", "warning": " ".join(filter(None, [warning, cleanup]))}
    recovery, artifact = rollback(path, identity, content)
    cleanup = ""
    if previous and recovery:
        recovery = f"{recovery} The version you overwrote is kept at {previous}."
    elif previous:
        recovery, cleanup = restore(path, previous)
    second_failure = reload()
    undone = "The previous version was restored" if previous else "This worker's file was removed"
    warning = " ".join(filter(None, [warning, cleanup]))
    return {
        "ok": False,
        "error": f"Reload failed: {failure}\n" +
                 (f"Recovery failed: {recovery}\n" if recovery else f"{undone}; unrelated files were not changed.\n") +
                 (f"Recovery copy retained at {artifact}; inspect it for concurrent edits before removing it.\n" if artifact else "") +
                 (f"{warning}\n" if warning else "") +
                 (f"Recovery reload failed: {second_failure}. Runtime state is uncertain." if second_failure else "Recovery reload succeeded; runtime matches current disk settings."),
        "disk": "external-or-unrecovered" if recovery else "restored",
        "recoveryArtifact": artifact,
        "runtime": "uncertain" if second_failure else "reloaded",
        "warning": warning,
    }


def put_back(detached, path):
    try:
        os.link(detached, path, follow_symlinks=False)
    except FileExistsError:
        return "unrecovered", f"Recovery failed: a new worker file appeared at {path}; it was kept and the deleted definition is retained at {detached}."
    except OSError as error:
        return "unrecovered", f"Recovery failed: could not restore {path}: {error}. The deleted definition is retained at {detached}."
    return "restored", remove(detached, "the hidden copy")


def busy_card(name):
    try:
        result = subprocess.run(["mei", "worker", "list", "--json"], capture_output=True, text=True, timeout=15)
        if result.returncode != 0:
            raise ValueError(result.stderr.strip() or f"exit {result.returncode}")
        workers = {worker["name"]: worker for worker in json.loads(result.stdout)}
        card = workers[name]["holds"]
        if card is not None and not (isinstance(card, dict) and isinstance(card.get("id"), int) and isinstance(card.get("title"), str)):
            raise ValueError(f"unrecognized holds value {card!r}")
        return card
    except (OSError, subprocess.TimeoutExpired, ValueError, KeyError, TypeError) as error:
        raise ValueError(f'Could not check whether worker "{name}" is busy: {error!r}. Nothing was deleted.') from error


def held_card_from_board(name):
    try:
        result = subprocess.run(["mei", "board", "--json"], capture_output=True, text=True, timeout=15)
        if result.returncode != 0:
            raise ValueError(result.stderr.strip() or f"exit {result.returncode}")
        columns = json.loads(result.stdout)
        if not isinstance(columns, list):
            raise ValueError("board is not a list of columns")
        held = None
        for column in columns:
            if not isinstance(column, dict) or not isinstance(column["cards"], list):
                raise ValueError("column has no card list")
            for card in column["cards"]:
                if not isinstance(card, dict) or not isinstance(card["id"], int) or not isinstance(card["title"], str):
                    raise ValueError("unrecognized card shape")
                if card["holder"] == name:
                    held = {"id": card["id"], "title": card["title"]}
        return held, None
    except (OSError, subprocess.TimeoutExpired, ValueError, KeyError, TypeError) as error:
        return None, f"Could not verify the board after reload: {error!r}"


def safe_reload():
    try:
        return reload()
    except Exception as error:
        return f"Could not read the reload result: {error!r}"


def blocked(name, card):
    return {"ok": False, "blocked": True, "card": {"id": card["id"], "title": card["title"]}, "disk": "unchanged",
            "error": f'Worker "{name}" is working on card #{card["id"]}. Wait until it finishes or release the card first; nothing was deleted.'}


def worker_path(name):
    if not NAME.fullmatch(name):
        raise ValueError(f'"{name}" is not a worker name.')
    path = home() / "workers" / f"{name}.toml"
    if not path.exists():
        raise ValueError(f'Worker "{name}" no longer exists. Nothing was deleted.')
    return path


def check(name):
    worker_path(name)
    card = busy_card(name)
    return blocked(name, card) if card else {"ok": True, "name": name, "card": None}


def delete(name):
    path = worker_path(name)
    status = check(name)
    if not status["ok"]:
        return status
    detached = detach(path, ".delete-worker-")
    try:
        card = busy_card(name)
    except ValueError as error:
        disk, note = put_back(detached, path)
        return {"ok": False, "error": "\n".join(filter(None, [str(error), note])), "disk": "unchanged" if disk == "restored" else disk}
    if card:
        disk, note = put_back(detached, path)
        return blocked(name, card) | ({"error": note, "disk": disk} if disk != "restored" else {})
    failure = safe_reload()
    claimed = None
    if not failure:
        claimed, problem = held_card_from_board(name)
        if claimed:
            failure = f'Worker "{name}" claimed card #{claimed["id"]} while it was being removed.'
        elif problem:
            failure = problem
    if not failure and path.exists():
        return {"ok": False, "disk": "recreated", "runtime": "reloaded",
                "error": f'Worker "{name}" was created again while it was being deleted, so it was not reported as deleted. The new file was kept and loaded; the old definition is retained at {detached}.'}
    if not failure:
        result = {"ok": True, "name": name, "disk": "deleted", "runtime": "reloaded"}
        warning = remove(detached, "the hidden copy")
        return result | ({"warning": warning} if warning else {})
    disk, note = put_back(detached, path)
    second_failure = safe_reload()
    outcome = {
        "ok": False,
        "error": "\n".join(filter(None, [
            f"Reload failed: {failure}" if not claimed else failure + (" Deletion was undone; the worker keeps the card." if disk == "restored" else ""),
            note if disk != "restored" else f'Worker "{name}" was restored; unrelated files were not changed.',
            note if disk == "restored" else "",
            f"Recovery reload failed: {second_failure}. Runtime state is uncertain." if second_failure else "Recovery reload succeeded; runtime matches current disk settings.",
        ])),
        "disk": disk,
        "runtime": "uncertain" if second_failure else "reloaded",
    }
    if claimed:
        outcome |= {"blocked": True, "card": claimed}
    return outcome


def main():
    try:
        if sys.argv[1:] == ["options"]:
            result = options()
        elif len(sys.argv) == 3 and sys.argv[1] == "load":
            result = load(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] == "check":
            result = check(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] == "delete":
            result = delete(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] in ("create", "update"):
            request = json.load(sys.stdin) if sys.argv[2] == "-" else json.loads(sys.argv[2])
            result = (create if sys.argv[1] == "create" else update)(request)
        else:
            raise ValueError("Usage: mei-worker options | mei-worker load <name> | mei-worker create|update '<JSON draft>' | mei-worker create|update - < draft.json | mei-worker check <worker> | mei-worker delete <worker>")
    except (OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        result = {"ok": False, "error": str(error), "disk": "unchanged"}
    print(json.dumps(result))


if __name__ == "__main__":
    main()
