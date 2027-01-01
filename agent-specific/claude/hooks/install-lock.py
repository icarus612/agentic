#!/usr/bin/env python3
import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from datetime import datetime
from pathlib import Path

TOPS = ("rules", "skills", "hooks", "agents")
UNLOCKED_TREES = ("skills/synced", "skills/.trash")
NEVER_MOVED = ("settings.json", "AGENTS.md", ".gitkeep")
SETTINGS_SOURCE = "agent-specific/claude/settings.json"
SOURCE_DIRS = ("agent-agnostic/rules", "agent-agnostic/skills", "agent-agnostic/hooks",
               "agent-agnostic/agents", "agent-specific/claude")
MAIN = "refs/remotes/origin/main"
SETTINGS_OLD = "install-lock/own/settings-old"
MISSING = object()


class Refused(Exception):
    pass


def git(repo, *args):
    env = {k: v for k, v in os.environ.items()
           if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")}
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, env=env)


def commit_files(repo, commit):
    """Returns {path: (mode, sha)} of the commit's blobs, empty if unreadable."""
    listing = git(repo, "ls-tree", "-r", "-z", "--full-tree", commit)
    files = {}
    for entry in listing.stdout.split(b"\0"):
        if entry:
            info, name = entry.split(b"\t", 1)
            mode, kind, sha = info.decode().split()
            if kind == "blob":
                files[os.fsdecode(name)] = (mode, sha)
    return files if listing.returncode == 0 else {}


def source_of(repo, tree, path):
    """Returns (mode, sha) of path, following one link inside the tree."""
    mode, sha = tree[path]
    if mode != "120000":
        return mode, sha
    link = git(repo, "cat-file", "blob", sha)
    if link.returncode != 0:
        raise Refused("cannot read the repo")
    return tree.get(os.path.normpath(os.path.join(os.path.dirname(path), os.fsdecode(link.stdout))))


def blob_sha(data):
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def printable(text):
    return "".join(c if c.isprintable() else "?" for c in text)


def describe(error):
    if isinstance(error, OSError) and error.strerror:
        return printable(f"{error.strerror}: {error.filename}")
    if isinstance(error, Refused):
        return printable(str(error))
    return type(error).__name__


def lstat(path):
    try:
        return os.lstat(path)
    except (FileNotFoundError, NotADirectoryError):
        return None


def is_file(path):
    found = lstat(path)
    return found is not None and stat.S_ISREG(found.st_mode)


def read_own(path):
    return path.read_bytes() if is_file(path) else None


def parse_object(data):
    if data is None:
        return None
    try:
        value = json.loads(data)
    except (ValueError, RecursionError):
        return None
    return value if isinstance(value, dict) else None


def real_folder(base, parts, mode=None):
    path = base
    for part in parts:
        path = path / part
        try:
            os.mkdir(path)
            if mode is not None:
                os.chmod(path, mode)
        except FileExistsError:
            pass
        found = os.lstat(path)
        if stat.S_ISLNK(found.st_mode):
            raise Refused(f"{path.relative_to(base)} is a link")
        if not stat.S_ISDIR(found.st_mode):
            raise Refused(f"{path.relative_to(base)} is not a folder")
    return path


def blocked_parent(base, parts):
    path = base
    for part in parts[:-1]:
        path = path / part
        found = lstat(path)
        if found is None:
            return None
        if not stat.S_ISDIR(found.st_mode):
            kind = "a link" if stat.S_ISLNK(found.st_mode) else "not a folder"
            return f"{path.relative_to(base)} is {kind}"
    return None


@contextlib.contextmanager
def temporary(target, data, mode):
    handle, name = tempfile.mkstemp(dir=target.parent, prefix=".install-lock-")
    try:
        with os.fdopen(handle, "wb") as file:
            file.write(data)
            os.fchmod(file.fileno(), mode)
        yield name
    finally:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(name)


def write_file(target, data, mode=0o600):
    with temporary(target, data, mode) as name:
        os.replace(name, target)


def swap_in(target, data, expected, mode=0o600):
    target = Path(target)
    with temporary(target, data, mode) as name:
        if expected is None:
            try:
                os.link(name, target)
            except FileExistsError:
                return False
            return True
        try:
            current = target.read_bytes()
        except OSError:
            return False
        if current != expected:
            return False
        os.replace(name, target)
        return True


def valid(path):
    if path == "settings.json":
        return True
    parts = path.split("/")
    return (len(parts) >= 2 and parts[0] in TOPS and "\0" not in path
            and not any(part in ("", ".", "..") for part in parts))


def same(a, b):
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def combine(new, installed, old):
    out = {}
    for key, value in new.items():
        before = old.get(key, MISSING) if isinstance(old, dict) else MISSING
        if key not in installed:
            if before is MISSING:
                out[key] = value
        elif isinstance(value, dict) and isinstance(installed[key], dict):
            out[key] = combine(value, installed[key], before)
        elif before is not MISSING and same(installed[key], before):
            out[key] = value
        else:
            out[key] = installed[key]
    out.update((k, v) for k, v in installed.items() if k not in new)
    return out


def in_order_of(new, out):
    return {k: out[k] for k in new if k in out} | {k: v for k, v in out.items() if k not in new}


def merge_settings(new, installed, old=None):
    out = dict(new) if installed is None else combine(new, installed, old)
    wanted = new.get("permissions")
    if isinstance(wanted, dict):
        have = (installed or {}).get("permissions")
        have_allow = have.get("allow") if isinstance(have, dict) else None
        current = out.get("permissions")
        current = dict(current) if isinstance(current, dict) else {}
        for key in ("deny", "ask"):
            if key in wanted:
                current[key] = wanted[key]
        if isinstance(wanted.get("allow"), list):
            joined = wanted["allow"] + (have_allow if isinstance(have_allow, list) else [])
            current["allow"] = [x for i, x in enumerate(joined) if x not in joined[:i]]
        if current:
            out["permissions"] = in_order_of(wanted, current)
    if isinstance(new.get("hooks"), dict):
        events = out.get("hooks")
        events = (events if isinstance(events, dict) else {}) | new["hooks"]
        out["hooks"] = in_order_of(new["hooks"], events)
    if out.get("disableAllHooks") is True:
        del out["disableAllHooks"]
    permissions = out.get("permissions")
    if isinstance(permissions, dict) and permissions.get("defaultMode") == "bypassPermissions":
        out["permissions"] = {k: v for k, v in permissions.items() if k != "defaultMode"}
    return in_order_of(new, out)


def settings_bytes(settings):
    return (json.dumps(settings, indent=2, ensure_ascii=False) + "\n").encode()


def comparable(settings):
    permissions = settings.get("permissions")
    if isinstance(permissions, dict):
        permissions = dict(permissions)
        for key in ("allow", "deny", "ask"):
            if isinstance(permissions.get(key), list):
                permissions[key] = sorted({json.dumps(x, sort_keys=True) for x in permissions[key]})
        settings = settings | {"permissions": permissions}
    return json.dumps(settings, sort_keys=True)


def read_settings(path):
    try:
        if lstat(path) is None:
            return "missing", None
        if not stat.S_ISREG(os.stat(path).st_mode):
            return "closed", None
        data = path.read_bytes()
    except OSError:
        return "closed", None
    return ("bad" if parse_object(data) is None else "good"), data


def walk_locked(home, relative):
    folder = home / relative
    found = lstat(folder)
    if found is None or not stat.S_ISDIR(found.st_mode):
        return
    for entry in sorted(os.scandir(folder), key=lambda e: e.name):
        path = f"{relative}/{entry.name}"
        if path in UNLOCKED_TREES:
            continue
        if entry.is_dir(follow_symlinks=False):
            yield from walk_locked(home, path)
        elif entry.name not in NEVER_MOVED and (entry.is_symlink() or entry.is_file(follow_symlinks=False)):
            yield path


def walk_private(home, relative, files, unreadable, seen):
    """CLAUDE.md and commands/ as the user sees them, so links are followed."""
    path = home / relative
    try:
        if lstat(path) is None:
            return
        found = os.stat(path)
        if stat.S_ISREG(found.st_mode):
            files[relative] = path.read_bytes()
        elif stat.S_ISDIR(found.st_mode) and relative != "CLAUDE.md":
            key = (found.st_dev, found.st_ino)
            if key in seen:
                return
            seen.add(key)
            for name in sorted(os.listdir(path)):
                walk_private(home, f"{relative}/{name}", files, unreadable, seen)
        else:
            unreadable.append(relative)
    except OSError:
        unreadable.append(relative)


def under(path, roots):
    return any(path == root or path.startswith(root + "/") for root in roots)


def new_stamp():
    return datetime.now().strftime("%Y%m%d-%H%M%S-%f")


class Install:
    def __init__(self, home):
        self.home = home
        self.notes = home / "install-lock"
        self.own = self.notes / "own"
        self.stamp = new_stamp()
        self.said = []
        self.lasting = []
        self.listed = {}
        self.settings_checked = False

    def say(self, message):
        self.said.append(message)

    def note(self, heading, name, place=None):
        names, places = self.listed.setdefault(heading, ([], []))
        names.append(printable(name))
        if place and place not in places:
            places.append(place)

    def messages(self):
        out = list(self.said)
        for heading, (names, places) in self.listed.items():
            text = f"{heading}: {', '.join(names[:10])}"
            if len(names) > 10:
                text += f" and {len(names) - 10} more"
            if places:
                text += f" (kept copies in {', '.join(places[:3])})"
            out.append(text)
        return out

    def check_notes(self):
        for folder in (self.notes, self.own, self.notes / "changed"):
            found = lstat(folder)
            if found is not None and not stat.S_ISDIR(found.st_mode):
                kind = "a link" if stat.S_ISLNK(found.st_mode) else "not a folder"
                raise Refused(f"{folder.relative_to(self.home)} is {kind}")

    def slot(self, relative):
        """A free path under changed/ and the folder name to show for it."""
        *folders, name = relative.split("/")
        real_folder(self.home, ("install-lock", "changed"), 0o700)
        while True:
            try:
                folder = real_folder(self.notes / "changed", (self.stamp, *folders), 0o700)
                if lstat(folder / name) is None:
                    return folder / name, f"install-lock/changed/{self.stamp}"
            except Refused:
                pass
            self.stamp = new_stamp()

    def move_aside(self, relative):
        target, place = self.slot(relative)
        shutil.move(self.home / relative, target)
        return place

    def keep(self, unit, staged):
        """Carries the user's files over to the staged copy and copies aside what it would lose."""
        def stop(error):
            raise error

        record = self.record()
        ours = record["files"] if record else {}
        tree = commit_files(record["repo"], record["commit"]) if record else {}
        top = self.home / unit
        entries = [top]
        if stat.S_ISDIR(os.lstat(top).st_mode):
            entries = [Path(folder, name) for folder, folders, names in os.walk(top, onerror=stop)
                       for name in names + [n for n in folders if os.path.islink(os.path.join(folder, n))]]
        for live in entries:
            path = live.relative_to(self.home).as_posix()
            inside = live.relative_to(top)
            target = staged / inside
            if path in ours:
                try:
                    if is_file(live) and blob_sha(live.read_bytes()) == source_of(record["repo"], tree, ours[path])[1]:
                        continue
                except (KeyError, TypeError, Refused):
                    pass
            elif live != top and not blocked_parent(staged, inside.parts) and lstat(target) is None:
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(live, target, follow_symlinks=False)
                continue
            if not (is_file(live) and is_file(target) and live.read_bytes() == target.read_bytes()):
                kept, place = self.slot(path)
                shutil.copy2(live, kept, follow_symlinks=False)
                self.note("kept a copy of", path, place)

    def record(self):
        try:
            value = parse_object(read_own(self.notes / "record.json"))
        except OSError:
            return None
        if value is None:
            return None
        repo, commit = value.get("repo"), value.get("commit")
        files, sourceless = value.get("files"), value.get("sourceless")
        if not (isinstance(repo, str) and os.path.isabs(repo)
                and isinstance(commit, str) and re.fullmatch("[0-9a-f]{40}", commit)
                and isinstance(files, dict) and all(isinstance(v, str) for v in files.values())
                and isinstance(sourceless, list) and all(isinstance(v, str) for v in sourceless)):
            return None
        return value

    def repair_settings(self, record):
        """Returns False when settings.json stays unfit to install over."""
        path = self.home / "settings.json"
        state = read_settings(path)
        if state[0] in ("bad", "missing"):
            time.sleep(1)
            again = read_settings(path)
            if again != state:
                return again[0] == "good"
        kind, data = state
        if kind == "good":
            return True
        if kind == "closed":
            self.say("settings.json cannot be opened; it was left alone")
            return False
        copy = read_own(self.own / "settings.json")
        if parse_object(copy) is None:
            if kind == "bad":
                self.say("settings.json is damaged and there is no good copy of it; it was left alone")
                return False
            if record and "settings.json" in record["files"]:
                self.say("settings.json is missing and there is no good copy of it")
            return True
        place = None
        if kind == "bad":
            kept, place = self.slot("settings.json")
            write_file(kept, data)
            found = lstat(path)
            if found is not None and stat.S_ISLNK(found.st_mode):
                self.move_aside("settings.json")
                data = None
        if not swap_in(path, copy, data):
            return read_settings(path)[0] == "good"
        message = (f"settings.json was {'damaged' if place else 'missing'}: the last good copy is back. "
                   "Changes since the last check may be missing.")
        if place:
            message += f" The damaged file is in {place}."
        self.say(message)
        return True

    def verify(self, record):
        """Returns (trouble, files that still differ)."""
        repo, commit = record["repo"], record["commit"]
        ancestor = git(repo, "merge-base", "--is-ancestor", commit, MAIN).returncode
        if ancestor == 1:
            return "the installed commit is not on main; nothing was checked", []
        unreadable = "cannot read the repo; the install was not checked"
        if ancestor != 0:
            return unreadable, []
        tree = commit_files(repo, commit)
        if not tree:
            return unreadable, []

        self.move_new_files(record)
        differing = []
        for path, source in record["files"].items():
            if not valid(path):
                self.note("bad entry in the record, skipped", path)
            elif path != "settings.json" and source in tree:
                try:
                    wanted = source_of(repo, tree, source)
                    if wanted:
                        self.put_back(repo, path, *wanted)
                except (OSError, Refused) as error:
                    differing.append(path)
                    self.say(f"could not put back {printable(path)}: {describe(error)}")
        if record["files"].get("settings.json") in tree:
            if not self.check_settings(repo, tree[record["files"]["settings.json"]][1]):
                differing.append("settings.json")
        self.check_private()
        return None, differing

    def move_new_files(self, record):
        known = set(record["files"]) | set(record["sourceless"])
        for top in TOPS:
            found = lstat(self.home / top)
            if found is not None and stat.S_ISLNK(found.st_mode):
                self.lasting.append(f"{top} is a link; new files in it are not checked")
            try:
                for path in list(walk_locked(self.home, top)):
                    if path not in known:
                        self.note("moved aside", path, self.move_aside(path))
            except OSError as error:
                self.say(f"could not check {top}: {describe(error)}")

    def put_back(self, repo, path, mode, sha):
        if mode not in ("100644", "100755"):
            return
        live = self.home / path
        found = lstat(live)
        regular = found is not None and stat.S_ISREG(found.st_mode)
        if regular and bool(found.st_mode & stat.S_IXUSR) == (mode == "100755"):
            if blob_sha(live.read_bytes()) == sha:
                return
        parts = path.split("/")
        real_folder(self.home, parts[:-1])
        blob = git(repo, "cat-file", "blob", sha)
        if blob.returncode != 0:
            raise Refused("cannot read the repo")
        place = None
        if regular:
            kept, place = self.slot(path)
            shutil.copy2(live, kept)
        elif found is not None:
            place = self.move_aside(path)
        write_file(live, blob.stdout, 0o755 if mode == "100755" else 0o644)
        self.note("put back", path, place)

    def check_settings(self, repo, sha):
        """Returns False when the live file still differs in what counts."""
        path = self.home / "settings.json"
        kind, data = read_settings(path)
        if kind == "missing":
            return True
        if kind != "good":
            return False
        blob = git(repo, "cat-file", "blob", sha)
        source = parse_object(blob.stdout) if blob.returncode == 0 else None
        if source is None:
            self.say("cannot read agentic's settings.json; yours was not checked")
            return False
        installed = parse_object(data)
        merged = merge_settings(source, installed, source)
        if comparable(merged) != comparable(installed):
            kept, place = self.slot("settings.json")
            write_file(kept, data)
            mode = stat.S_IMODE(os.stat(path).st_mode)
            expected = data
            if stat.S_ISLNK(os.lstat(path).st_mode):
                self.move_aside("settings.json")
                expected = None
            data = settings_bytes(merged)
            if not swap_in(path, data, expected, mode):
                self.say("settings.json changed during the check; it was left for the next one")
                return False
            self.say(f"settings.json was put back: its safety parts had changed. "
                     f"Earlier good copies are in {SETTINGS_OLD}, the changed file in {place}.")
        self.save_good_settings(data)
        self.settings_checked = True
        return True

    def save_good_settings(self, data):
        copy = self.own / "settings.json"
        previous = read_own(copy)
        if previous == data:
            return
        real_folder(self.home, ("install-lock", "own"), 0o700)
        if previous is not None:
            old = real_folder(self.home, SETTINGS_OLD.split("/"), 0o700)
            target = old / f"{new_stamp()}.json"
            while lstat(target) is not None:
                target = old / f"{new_stamp()}.json"
            write_file(target, previous)
            for extra in sorted(old.glob("*.json"))[:-5]:
                extra.unlink()
        write_file(copy, data)

    def check_private(self, quiet=False):
        live, unreadable = {}, []
        copies, unreadable_copies = {}, []
        for root in ("CLAUDE.md", "commands"):
            walk_private(self.home, root, live, unreadable, set())
            walk_private(self.own, root, copies, unreadable_copies, set())
        unreadable += unreadable_copies
        # Deletions go first, so a folder can give way to a file of the same name.
        for path in sorted(set(live) | set(copies), key=lambda p: (p in live, p)):
            data, previous = live.get(path), copies.get(path)
            if data == previous or under(path, unreadable):
                continue
            try:
                place = None
                blocked = blocked_parent(self.own, path.split("/"))
                if blocked:
                    raise Refused(f"install-lock/own/{blocked}")
                if previous is not None:
                    kept, place = self.slot(f"own/{path}")
                    shutil.move(self.own / path, kept)
                    os.chmod(kept, 0o600)
                    parent = (self.own / path).parent
                    while parent != self.own and not any(parent.iterdir()):
                        parent.rmdir()
                        parent = parent.parent
                if data is not None:
                    parts = ("install-lock", "own", *path.split("/")[:-1])
                    write_file(real_folder(self.home, parts, 0o700) / path.split("/")[-1], data)
                if not quiet:
                    change = "deleted" if data is None else "new" if previous is None else "changed"
                    self.note(f"{change}, not undone", path, place)
            except (OSError, Refused) as error:
                self.say(f"could not keep a copy of {printable(path)}: {describe(error)}")

    def not_installed(self, record):
        changed = git(record["repo"], "diff", "--name-only", record["commit"], MAIN, "--", *SOURCE_DIRS)
        if changed.returncode != 0:
            return "cannot read the repo; the install was not checked"
        names = [os.fsdecode(line) for line in changed.stdout.splitlines()]
        if any(os.path.basename(name) not in ("AGENTS.md", ".gitkeep") for name in names):
            return ("a merged change is not installed yet; "
                    "agent-agnostic/hooks/sync-install.sh installs it")
        return None

    def check(self, session):
        record = self.record()
        self.repair_settings(record)
        if lstat(self.notes / "unfinished") is not None:
            self.lasting.append("an install broke off; run agent-agnostic/hooks/sync-install.sh again")
            return
        if record is None:
            self.lasting.append("no record of an install; the installed files are not checked")
            return
        trouble, _ = self.verify(record)
        if trouble:
            self.lasting.append(trouble)
        elif session:
            pending = self.not_installed(record)
            if pending:
                self.lasting.append(pending)

    def check_lock_descriptor(self, descriptor):
        try:
            handed = os.fstat(descriptor)
        except OSError:
            raise Refused(f"descriptor {descriptor} is not open") from None
        lock = lstat(self.notes / "lock")
        if (lock is None or not stat.S_ISREG(lock.st_mode)
                or (lock.st_dev, lock.st_ino) != (handed.st_dev, handed.st_ino)):
            raise Refused(f"descriptor {descriptor} is not the lock file")

    def begin(self, descriptor):
        self.check_notes()
        self.check_lock_descriptor(descriptor)
        deadline = time.monotonic() + 60
        while not try_lock(descriptor):
            if time.monotonic() >= deadline:
                raise Refused("another install or check holds the lock")
            time.sleep(0.2)
        record = self.record()
        if not self.repair_settings(record):
            reason = self.said[-1] if self.said else "settings.json is changing"
            raise Refused(reason)
        if record and lstat(self.notes / "unfinished") is None:
            self.verify(record)
        settings = self.home / "settings.json"
        if not self.settings_checked and lstat(settings) is not None:
            kept, place = self.slot("settings.json")
            write_file(kept, settings.read_bytes())
            self.note("kept a copy of", "settings.json", place)
        write_file(self.notes / "unfinished", b"")

    def finish(self, descriptor, repo, lines):
        self.check_notes()
        self.check_lock_descriptor(descriptor)
        probe = os.open(self.notes / "lock", os.O_RDWR | os.O_NOFOLLOW)
        try:
            free = try_lock(probe)
        finally:
            os.close(probe)
        if free or not try_lock(descriptor):
            raise Refused(f"descriptor {descriptor} does not hold the lock")

        files = {}
        for number, line in enumerate(lines, 1):
            fields = line.split("\t")
            if len(fields) != 2 or not fields[0] or not valid(fields[1]):
                raise Refused(f"bad line {number} in the file list")
            files[fields[1]] = fields[0]
        if not files:
            raise Refused("the file list is empty")
        repo = Path(repo).resolve()
        head = git(repo, "rev-parse", "--verify", "HEAD^{commit}")
        commit = head.stdout.decode().strip()
        if head.returncode != 0 or git(repo, "merge-base", "--is-ancestor", commit, MAIN).returncode != 0:
            raise Refused("HEAD of the repo is not part of origin/main")

        old = self.record()
        if old is None:
            sourceless = [p for top in TOPS for p in walk_locked(self.home, top) if p not in files]
            self.check_private(quiet=True)
        else:
            sourceless = [p for p in old["sourceless"] if p not in files]
            for path in old["files"]:
                if path in files or path == "settings.json" or not valid(path):
                    continue
                blocked = blocked_parent(self.home, path.split("/"))
                if blocked:
                    self.say(f"{printable(path)} was left: {printable(blocked)}")
                elif lstat(self.home / path) is not None:
                    self.note("moved aside", path, self.move_aside(path))

        record = {"repo": str(repo), "commit": commit, "files": files, "sourceless": sourceless}
        write_file(self.notes / "record.json", (json.dumps(record, indent=2) + "\n").encode())
        trouble, differing = self.verify(record)
        if trouble:
            raise Refused(trouble)
        (self.notes / "unfinished").unlink(missing_ok=True)
        if differing:
            raise Refused(f"still differs after the install: {printable(', '.join(differing[:10]))}")


def try_lock(descriptor):
    try:
        fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return False
    return True


def is_session_start():
    try:
        if sys.stdin.isatty():
            return False
        value = parse_object(sys.stdin.buffer.read())
    except (OSError, AttributeError, ValueError):
        return False
    return value is not None and value.get("hook_event_name") == "SessionStart"


def tell(session, run, stored):
    out = {}
    if run:
        out["systemMessage"] = "\n".join(run)
    if session and (stored or run):
        out["hookSpecificOutput"] = {
            "hookEventName": "SessionStart",
            "additionalContext": "\n".join(["Tell the user about this:", *stored, *run]),
        }
    if out:
        print(json.dumps(out))


def run_check(install):
    session = is_session_start()
    lock = None
    try:
        if lstat(install.notes) is None:
            if session:
                tell(session, ["no record of an install; the installed files are not checked"], [])
            return
        install.check_notes()
        flags = os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK
        lock = os.open(install.notes / "lock", flags, 0o600)
        if not try_lock(lock):
            return
        install.check(session)
    except Exception as error:
        install.say(f"the install check stopped: {describe(error)}")

    run = install.messages() + (install.lasting if session else [])
    stored = []
    if lock is not None:
        notices = install.notes / "notices"
        try:
            kept = (read_own(notices) or b"").decode(errors="replace").splitlines()
            if session:
                stored = kept
                notices.unlink(missing_ok=True)
            elif run:
                write_file(notices, ("\n".join(dict.fromkeys(kept + run)) + "\n").encode())
        except OSError as error:
            run.append(f"could not use install-lock/notices: {describe(error)}")
    tell(session, run, stored)


def run_merge(install, source_path, installed_path):
    def load(path):
        try:
            if not stat.S_ISREG(os.stat(path).st_mode):
                raise Refused(f"{path} is not a file")
            value = parse_object(Path(path).read_bytes())
        except OSError as error:
            raise Refused(f"cannot read {path}: {error.strerror}") from None
        if value is None:
            raise Refused(f"{path} is not a JSON object")
        return value

    source = load(source_path)
    installed = None if lstat(installed_path) is None else load(installed_path)
    old = None
    notes = lstat(install.notes)
    record = install.record() if notes is not None and stat.S_ISDIR(notes.st_mode) else None
    if record:
        shown = git(record["repo"], "show", f"{record['commit']}:{SETTINGS_SOURCE}")
        if shown.returncode == 0:
            old = parse_object(shown.stdout)
    sys.stdout.buffer.write(settings_bytes(merge_settings(source, installed, old)))


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise Refused(f"usage: {message}")


def parse_arguments(argv):
    parser = Parser(prog="install-lock.py")
    parser.add_argument("--home", default="~/.claude")
    commands = parser.add_subparsers(dest="command", required=True, parser_class=Parser)
    parsers = {name: commands.add_parser(name) for name in ("merge", "begin", "finish", "check", "keep")}
    for command in parsers.values():
        command.add_argument("--home", default=argparse.SUPPRESS)
    parsers["merge"].add_argument("source")
    parsers["merge"].add_argument("installed")
    for name in ("begin", "finish"):
        parsers[name].add_argument("--lock-fd", type=int, required=True)
    parsers["finish"].add_argument("--repo", required=True)
    parsers["keep"].add_argument("unit")
    parsers["keep"].add_argument("staged", type=Path)
    return parser.parse_args(argv)


def main(argv):
    sys.dont_write_bytecode = True
    install = None
    try:
        arguments = parse_arguments(argv)
        install = Install(Path(arguments.home).expanduser().resolve())
        if arguments.command == "check":
            run_check(install)
        elif arguments.command == "merge":
            run_merge(install, arguments.source, arguments.installed)
        elif arguments.command == "begin":
            install.begin(arguments.lock_fd)
        elif arguments.command == "keep":
            install.keep(arguments.unit, arguments.staged)
        else:
            lines = os.fsdecode(sys.stdin.buffer.read()).split("\n")
            install.finish(arguments.lock_fd, arguments.repo, [line for line in lines if line])
    except Exception as error:
        if "check" in argv:
            return 0
        print(f"install-lock: refused: {describe(error)}", file=sys.stderr)
        return 1
    finally:
        if install and "check" not in argv:
            for message in install.messages():
                print(message)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
