import ctypes
import fcntl
import hashlib
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import tomllib
from dataclasses import dataclass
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


def job_name(name):
    if not isinstance(name, str) or not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_-]*", name):
        raise ValueError("Name must start with a letter or number and use only letters, numbers, _ or -.")
    return name


def revision(content):
    return hashlib.sha256(content).hexdigest()


def encode_job(draft):
    if not isinstance(draft, dict):
        raise ValueError("Expected a job draft")
    name = job_name(draft.get("name", ""))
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


def write_hidden(directory, prefix, content, mode=None):
    fd, temporary = tempfile.mkstemp(prefix=prefix, dir=directory)
    try:
        with os.fdopen(fd, "wb") as output:
            if mode is not None:
                os.fchmod(output.fileno(), mode)
            output.write(content)
            output.flush()
            os.fsync(output.fileno())
            stat = os.fstat(output.fileno())
    except BaseException:
        os.unlink(temporary)
        raise
    return Path(temporary), (stat.st_dev, stat.st_ino)


libc = ctypes.CDLL(None, use_errno=True)


def exchange(first, second):
    at_fdcwd, rename_exchange = -100, 2
    if libc.renameat2(at_fdcwd, os.fsencode(first), at_fdcwd, os.fsencode(second), rename_exchange) != 0:
        number = ctypes.get_errno()
        raise OSError(number, os.strerror(number), str(second))


@dataclass
class Kept:
    path: str
    reason: str


@dataclass
class Unverified:
    path: str
    problem: str


@dataclass
class Discarded:
    pass


@dataclass
class Differs:
    current: bytes | None


@dataclass
class Published:
    leftover: Kept | None


@dataclass
class Refused:
    current: bytes | None
    kept: str | None
    unverified: str | None = None


@dataclass
class Stranded:
    current: bytes | None
    kept: str
    problem: str


def read_or_none(path):
    try:
        return path.read_bytes()
    except OSError:
        return None


UNREMOVABLE = "it could not be removed; it is a hidden duplicate and can be deleted"
STILL_OPEN = "another program has it open and may still write to it"


def unchecked(error):
    return f"it could not be checked ({error}); it may hold an external edit, so compare it before deleting it"


def remove_or_keep(path):
    try:
        path.unlink(missing_ok=True)
        return None
    except OSError:
        return Kept(str(path), UNREMOVABLE)


def read_descriptor(fd):
    os.lseek(fd, 0, os.SEEK_SET)
    chunks = []
    while chunk := os.read(fd, 1 << 16):
        chunks.append(chunk)
    return b"".join(chunks)


def take_write_lease(fd):
    try:
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_WRLCK)
        return True
    except OSError:
        return False


def still_leased(fd):
    return fcntl.fcntl(fd, fcntl.F_GETLEASE) == fcntl.F_WRLCK


def unlink_if_same_file(path, stat):
    try:
        if not os.path.samestat(os.lstat(path), stat):
            return False
        Path(path).unlink()
        return True
    except OSError:
        return False


def discard_unless_changed_or_open(path, expected, identity=None):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    except FileNotFoundError:
        return Differs(None)
    except OSError as error:
        return Unverified(str(path), str(error))
    try:
        leased = take_write_lease(fd)
        try:
            stat = os.fstat(fd)
            current = read_descriptor(fd)
        except OSError as error:
            return Unverified(str(path), str(error))
        if current != expected or (identity is not None and (stat.st_dev, stat.st_ino) != identity):
            return Differs(current)
        try:
            if not leased or not still_leased(fd):
                return Kept(str(path), STILL_OPEN)
        except OSError as error:
            return Kept(str(path), unchecked(error))
        return Discarded() if unlink_if_same_file(path, stat) else Kept(str(path), UNREMOVABLE)
    finally:
        os.close(fd)


def live_version(path, ours):
    try:
        return "ours" if path.read_bytes() == ours else "other"
    except FileNotFoundError:
        return "missing"
    except OSError:
        return "other"


LIVE_PHRASES = {"missing": "the job file is now missing", "other": "the job file now holds another version"}


def replace_if_unchanged(path, content, mode, expected, prefix):
    staged, _ = write_hidden(path.parent, prefix, content, mode)
    try:
        exchange(staged, path)
    except BaseException:
        remove_or_keep(staged)
        raise
    match discard_unless_changed_or_open(staged, expected):
        case Discarded():
            return Published(leftover=None)
        case Kept() as kept:
            return Published(leftover=kept)
        case Differs(current):
            unverified = None
        case Unverified(_, problem):
            current, unverified = None, problem
    try:
        exchange(staged, path)
    except OSError as error:
        return Stranded(current, kept=str(staged), problem=str(error))
    if unverified:
        current = read_or_none(path)
    match discard_unless_changed_or_open(staged, content):
        case Discarded():
            return Refused(current, None, unverified)
        case _:
            return Refused(current, str(staged), unverified)


def remove_created(path, identity, content):
    detached = None
    try:
        if not unchanged(path, identity, content):
            return "This job's file was changed externally; left that file untouched.", None
        fd, temporary = tempfile.mkstemp(prefix=".recover-job-", dir=path.parent)
        os.close(fd)
        detached = Path(temporary)
        os.replace(path, detached)
        match discard_unless_changed_or_open(detached, content, identity):
            case Discarded():
                return "", None
            case Kept(kept, _):
                return "", kept
        try:
            os.link(detached, path, follow_symlinks=False)
        except FileExistsError:
            return "An external replacement raced recovery; current file retained.", str(detached)
        return "An external edit raced recovery; that version was restored untouched.", str(detached)
    except FileNotFoundError:
        return "", str(detached) if detached and detached.exists() else None
    except OSError as error:
        return str(error), str(detached) if detached and detached.exists() else None


def restore_previous(path, content, previous):
    old, mode = previous
    try:
        outcome = replace_if_unchanged(path, old, mode, content, ".restore-job-")
    except FileNotFoundError:
        return "This job's file was removed externally; left it removed.", None
    except OSError as error:
        return str(error), None
    match outcome:
        case Published(leftover):
            return "", leftover and leftover.path
        case Refused(_, kept, unverified):
            if unverified:
                return (f"The replaced job file could not be checked ({unverified}), so it was put back as it was; "
                        "it may still hold the draft rather than the previous settings."), kept
            return "This job's file was changed externally; left that version in place.", kept
        case Stranded(_, kept, problem):
            live = live_version(path, old)
            on_disk = "the previous settings are on disk" if live == "ours" else LIVE_PHRASES[live]
            return (f"This job's file was changed externally and putting that version back failed ({problem}); "
                    f"{on_disk} and the external version is kept."), kept


def leftover_note(leftover):
    return f"Kept the replaced copy at {leftover.path}: {leftover.reason}." if leftover else ""


def publish_new(path, content):
    temporary, identity = write_hidden(path.parent, ".create-job-", content)
    try:
        os.link(temporary, path)
    except BaseException:
        remove_or_keep(temporary)
        raise
    return identity, remove_or_keep(temporary)


def create(draft):
    name, content = encode_job(draft)
    directory = home() / "jobs"
    directory.mkdir(exist_ok=True)
    path = directory / f"{name}.toml"
    try:
        identity, leftover = publish_new(path, content)
    except FileExistsError:
        return {"ok": False, "error": f'Job "{name}" already exists. Choose another name; nothing was overwritten.', "disk": "unchanged"}
    return reload_or_recover({"name": name, "disk": "created"}, leftover,
                             lambda: remove_created(path, identity, content), None)


def reload_or_recover(success, leftover, rollback, previous):
    note = leftover_note(leftover)
    failure = reload()
    if not failure:
        return {"ok": True, **success, "runtime": "reloaded", "leftover": leftover and leftover.path, "note": note}
    return recover(failure, rollback(), previous, note)


def recover(failure, rollback, previous, note=""):
    recovery, artifact = rollback
    second_failure = reload()
    undone = "This job's file was removed" if previous is None else "This job's previous settings were restored"
    return {
        "ok": False,
        "error": f"Save/reload failed: {failure}\n" +
                 (f"Recovery failed: {recovery}\n" if recovery else f"{undone}; unrelated files were not changed.\n") +
                 (f"Recovery copy retained at {artifact}; inspect it for concurrent edits before removing it.\n" if artifact else "") +
                 (f"{note}\n" if note else "") +
                 (f"Recovery reload failed: {second_failure}. Runtime state is uncertain." if second_failure else "Recovery reload succeeded; runtime matches current disk settings."),
        "disk": "external-or-unrecovered" if recovery else "restored",
        "recoveryArtifact": artifact,
        "runtime": "uncertain" if second_failure else "reloaded",
    }


def decode_job(name, content):
    settings = tomllib.loads(content.decode())
    return {
        "name": name,
        "model": settings.get("model", ""),
        "takesFrom": settings.get("takes_from", []),
        "requiresTags": settings.get("requires_tags", []),
        "instructions": settings.get("instructions", ""),
    }


def workers_of(name):
    using = []
    for path in sorted((home() / "workers").glob("*.toml")):
        try:
            if tomllib.loads(path.read_text()).get("job") == name:
                using.append(path.stem)
        except (OSError, tomllib.TOMLDecodeError):
            continue
    return using


def show(name):
    path = home() / "jobs" / f"{job_name(name)}.toml"
    try:
        content = path.read_bytes()
    except FileNotFoundError:
        return {"ok": False, "missing": True, "error": f'Job "{name}" does not exist.'}
    draft = decode_job(name, content)
    try:
        _, encoded = encode_job(draft)
        problem = ""
    except ValueError as error:
        encoded, problem = None, f"Fix before saving: {error}"
    return {
        "ok": True,
        "draft": draft,
        "revision": revision(content),
        "normalizes": encoded != content,
        "problem": problem,
        "workers": workers_of(name),
    }


def conflict(name, content):
    if content is None:
        error = f'Job "{name}" was deleted outside this form after you opened it. Overwrite recreates it from your draft; Discard drops your draft.'
    else:
        error = f'Job "{name}" was changed outside this form after you opened it. Overwrite saves your draft over it; Discard loads the current settings.'
    return {
        "ok": False,
        "conflict": True,
        "currentRevision": None if content is None else revision(content),
        "error": error,
        "disk": "unchanged",
    }


def recreate(name, path, content):
    try:
        identity, leftover = publish_new(path, content)
    except FileExistsError:
        return conflict(name, read_or_none(path))
    return reload_or_recover({"name": name, "disk": "recreated", "revision": revision(content)}, leftover,
                             lambda: remove_created(path, identity, content), None)


def update(draft):
    name, content = encode_job(draft)
    loaded = draft.get("revision", "")
    if not (loaded is None or isinstance(loaded, str) and loaded):
        raise ValueError("Missing the revision this draft was loaded from. Reopen the job.")
    path = home() / "jobs" / f"{name}.toml"
    try:
        previous = path.read_bytes()
        mode = path.stat().st_mode & 0o7777
    except FileNotFoundError:
        return conflict(name, None) if loaded is not None else recreate(name, path, content)
    if loaded is None or revision(previous) != loaded:
        return conflict(name, previous)
    try:
        outcome = replace_if_unchanged(path, content, mode, previous, ".edit-job-")
    except FileNotFoundError:
        return conflict(name, None)
    except OSError as error:
        return {"ok": False, "error": f"Could not write the job file: {error}. Nothing was saved; your draft is retained.", "disk": "unchanged"}
    match outcome:
        case Refused(None, kept, unverified) if unverified:
            return {
                "ok": False,
                "error": (f'Job "{name}" could not be checked while saving ({unverified}), so the file on disk was put back '
                          "as it was and your draft was not saved. mei was not reloaded; your draft is retained."
                          + (f"\nYour draft copy was kept at {kept}." if kept else "")),
                "disk": "unchanged",
                "recoveryArtifact": kept,
                "runtime": "not-reloaded",
            }
        case Refused(current, kept, unverified):
            result = conflict(name, current)
            if unverified:
                result["error"] += f"\nThe replaced file could not be checked ({unverified}), so it was put back."
            if kept:
                result["error"] += f"\nAnother edit raced this check; it was kept at {kept}."
            return result
        case Stranded(_, kept, problem):
            live = live_version(path, content)
            on_disk = "Your draft is on disk" if live == "ours" else LIVE_PHRASES[live].capitalize()
            return {
                "ok": False,
                "error": (f'Job "{name}" was changed outside this form while saving, and putting that version back failed ({problem}). '
                          f"{on_disk}; the external version is kept at {kept}. mei was not reloaded; "
                          "compare them and reload when the file is right."),
                "disk": "draft-saved-external-kept" if live == "ours" else "external-or-unrecovered",
                "recoveryArtifact": kept,
                "runtime": "not-reloaded",
            }
    return reload_or_recover({"name": name, "disk": "updated", "revision": revision(content)}, outcome.leftover,
                             lambda: restore_previous(path, content, (previous, mode)), (previous, mode))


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
    signal.signal(signal.SIGIO, signal.SIG_IGN)
    try:
        if sys.argv[1:] == ["options"]:
            result = options()
        elif len(sys.argv) == 3 and sys.argv[1] == "check":
            result = check(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] == "delete":
            result = delete(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] == "show":
            result = show(sys.argv[2])
        elif len(sys.argv) == 3 and sys.argv[1] in ("create", "update"):
            draft = json.load(sys.stdin) if sys.argv[2] == "-" else json.loads(sys.argv[2])
            result = (create if sys.argv[1] == "create" else update)(draft)
        else:
            raise ValueError("Usage: mei-job options | mei-job show <name> | mei-job create|update '<JSON draft>' | mei-job create|update - < draft.json | mei-job check <job> | mei-job delete <job>")
    except OSError as error:
        result = {"ok": False, "error": f"{error}. Nothing was changed on disk.", "disk": "unchanged"}
    except (ValueError, KeyError, tomllib.TOMLDecodeError, subprocess.TimeoutExpired) as error:
        result = {"ok": False, "error": str(error), "disk": "unchanged"}
    print(json.dumps(result))


if __name__ == "__main__":
    main()
