#!/usr/bin/env bash
# PreToolUse on Bash and the file tools: keeps agents out of the approvals store, and blocks a git commit, git push, gh pr create or gh ready flip that carries image bytes the user has not approved (rule: no-unrequested-art). Fails closed.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0
flat=${payload//[\"\'\\]/}
names_store='art-approval|file_path|notebook_path'
runs_script='\.(sh|py|js|rb|pl)|bash|python|\./'
sends_git='git.*(commit|push)|gh.*pr.*(create|new|ready)'
[[ $flat =~ $names_store|$runs_script|$sends_git ]] || exit 0

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

printf '%s' "$payload" | HOOKDIR="$hookdir" python3 -c '
import hashlib, json, os, re, shlex, subprocess, sys

IMAGE = re.compile(r"(\.(png|jpe?g|gif|webp|bmp|ico|svg|aseprite|ase|psd|tga)|\.sprite\.json)$", re.I)
STORE = os.path.join(os.path.expanduser("~"), ".claude", "art-approvals")
KEYWORDS = {"then", "do", "else", "elif", "if", "while", "until", "!", "{", "time", "command",
            "nohup", "exec", "builtin", "sudo", "env", "timeout", "nice", "xargs"}
OPTION_WRAPPERS = {"sudo", "env", "timeout", "nice", "xargs", "command", "exec"}
SHELLS = {"bash", "sh", "zsh", "dash"}
RUNNERS = SHELLS | {"python", "python3", "node", "perl", "ruby", "make", "just", "task", "source", "."}
READERS = {"rm", "rmdir", "mkdir", "ls", "cat", "echo", "printf", "file", "stat", "test", "[", "[[", "grep",
           "rg", "head", "tail", "wc", "sha256sum", "md5sum", "cmp", "diff", "identify", "du", "true",
           "cd", "pushd", "popd", "export", "git", "gh", "for", "done", "case", "esac", "fi", "}", "set",
           "sleep", "wait", "exit", "return", "break", "continue", "unset", "read", "trap"}
MOVERS = {"merge", "cherry-pick", "rebase", "am", "pull", "revert", "reset", "checkout", "switch"}
SUB = re.compile(r"\$__SUB(\d+)__")

class Fail(Exception):
    pass

class NoRepo(Fail):
    pass

def run(args, cwd, env=None, data=None):
    try:
        return subprocess.run(args, cwd=cwd, env=env, input=data, capture_output=True, timeout=90)
    except (OSError, subprocess.SubprocessError) as exc:
        raise Fail("%s did not run: %s" % (args[0], exc))

class Repo:
    def __init__(self, cwd, gargs, extra):
        self.cwd, self.gargs = cwd, gargs
        self.env = dict(os.environ, **extra)
        if not os.path.isdir(cwd):
            raise NoRepo("no such directory: " + cwd)
        r = run(["git", *gargs, "rev-parse", "--path-format=absolute", "--show-toplevel",
                 "--absolute-git-dir", "--git-common-dir"], cwd, self.env)
        lines = os.fsdecode(r.stdout).split("\n")
        if r.returncode != 0 or len(lines) < 4:
            raise NoRepo("not a git work tree: " + cwd)
        self.top, gitdir, common = lines[:3]
        self.main = os.path.dirname(common)
        self.topenv = dict(self.env, GIT_DIR=gitdir, GIT_WORK_TREE=self.top)
        self._base = None

    def try_git(self, *args, data=None):
        return run(["git", *args], self.top, self.topenv, data)

    def git(self, *args, data=None):
        r = self.try_git(*args, data=data)
        if r.returncode != 0:
            raise Fail("git %s failed: %s" % (args[0], os.fsdecode(r.stderr).strip()[:300]))
        return r.stdout

    def commit_of(self, ref):
        r = self.try_git("rev-parse", "--verify", "-q", "--end-of-options", ref + "^{commit}")
        return os.fsdecode(r.stdout).strip() if r.returncode == 0 else None

    def base_name(self):
        if self._base is None:
            r = run([os.path.join(os.environ["HOOKDIR"], "resolve-config.sh"), "CLAUDE_BASE_BRANCH",
                     "--base-branch-default", "--root", self.main], self.top)
            name = os.fsdecode(r.stdout).strip() if r.returncode == 0 else ""
            self._base = name[len("origin/"):] if name.startswith("origin/") else name
        return self._base

    def base_commit(self, local_ok):
        name = self.base_name()
        if not name:
            return None
        found = self.commit_of("refs/remotes/origin/" + name)
        return found or (self.commit_of("refs/heads/" + name) if local_ok else None)

    def empty_tree(self):
        return os.fsdecode(self.git("hash-object", "-t", "tree", "--stdin", data=b"")).strip()

    def changed(self, *args):
        fields = self.git("diff", *args[:1], "--raw", "-z", "--no-renames", "--no-abbrev", "--no-relative",
                          "--no-ext-diff", "--diff-filter=AMT", *args[1:]).split(b"\0")
        out = []
        for meta, path in zip(fields[::2], fields[1::2]):
            _, mode, old, new, _ = os.fsdecode(meta).split(" ")
            path = os.fsdecode(path)
            if IMAGE.search(path) and mode not in ("120000", "160000"):
                out.append((path, new, set(old) != {"0"}))
        return out

    def blob_shas(self, oids):
        oids = list(dict.fromkeys(oids))
        if not oids:
            return {}
        data = self.git("cat-file", "--batch", data="".join(o + "\n" for o in oids).encode())
        out, pos = {}, 0
        for oid in oids:
            end = data.find(b"\n", pos)
            head = data[pos:end].split(b" ") if end >= 0 else []
            if len(head) != 3 or head[1] != b"blob" or not head[2].isdigit():
                raise Fail("git cat-file could not read blob " + oid)
            start = end + 1
            body = data[start:start + int(head[2])]
            pos = start + int(head[2]) + 1
            m = re.match(rb"version https://git-lfs\.github\.com/spec/v1\n(?:.*\n)*?oid sha256:([0-9a-f]{64})\n", body)
            out[oid] = m.group(1).decode() if m else hashlib.sha256(body).hexdigest()
        return out

    def file_sha(self, path):
        try:
            with open(os.path.join(self.top, path), "rb") as fh:
                return hashlib.sha256(fh.read()).hexdigest()
        except OSError:
            return None

    def file_oid(self, path):
        return os.fsdecode(self.git("hash-object", "--", path)).strip()

    def reachable(self, *refs):
        refs = [r for r in refs if r]
        return set(self.git("rev-list", "--objects", "--no-object-names", *refs).decode().split()) if refs else set()

    def origin_refs(self):
        return self.git("for-each-ref", "--format=%(objectname)", "refs/remotes/origin/").decode().split()

    def local_base(self):
        name = self.base_name()
        return self.commit_of("refs/heads/" + name) if name else None

    def contains(self, ancestor, tip):
        r = self.try_git("merge-base", "--is-ancestor", tip, ancestor)
        if r.returncode > 1:
            raise Fail("git merge-base failed: %s" % os.fsdecode(r.stderr).strip()[:300])
        return r.returncode == 0

def approved(sha):
    try:
        with open(os.path.join(STORE, sha + ".json")) as fh:
            return json.load(fh).get("sha256") == sha
    except (OSError, ValueError, AttributeError):
        return False

NAMES_STORE = re.compile(r"\bart-approvals\b|art-approval-record")
RO_WORDS = {"cat", "head", "tail", "less", "wc", "ls", "stat", "file", "grep", "egrep", "fgrep",
            "rg", "ugrep", "diff", "cmp", "sha256sum"}
RO_GIT = {"add", "commit", "diff", "log", "show", "status", "blame", "grep", "ls-files", "rev-parse"}

def read_only(text):
    if re.search(r"\$\(|\x60|\beval\b", text):
        return False
    try:
        lex = shlex.shlex(text.replace("\n", " ; "), posix=True, punctuation_chars=True)
        lex.whitespace_split = True
        lex.commenters = ""
        toks = list(lex)
    except ValueError:
        return False
    seg = []
    for t in toks + [";"]:
        if not re.fullmatch(r"[();<>|&]+", t):
            seg.append(t)
            continue
        if ">" in t:
            return False
        words, seg = seg, []
        if not words or os.path.basename(words[0]) in RO_WORDS:
            continue
        rest = words[1:]
        while len(rest) > 1 and rest[0] == "-C":
            rest = rest[2:]
        if words[0] != "git" or not rest or rest[0] not in RO_GIT:
            return False
    return True

def deny_store(what):
    stop("art-approval-guard: BLOCKED - %s names the art approvals store or its recorder.\n\n"
         "An approval is created only when the user answers \"Approve art\" to AskUserQuestion. "
         "No agent writes the store or runs the recorder.\n"
         "Read-only commands may name it (cat, ls, grep, diff, git add/commit/diff/log/show/status), "
         "with no redirect and no $(...).\n" % what)

def in_store(path, cwd):
    full = os.path.join(cwd, os.path.expanduser(path))
    for p in (os.path.normpath(full), os.path.realpath(full)):
        for root in (STORE, os.path.realpath(STORE)):
            if p == root or p.startswith(root + "/"):
                return True
    return False

blocked = {}

def judge(repo, items, known, origin):
    shas = repo.blob_shas([o for _, o, _ in items if isinstance(o, str) and o not in known])
    for path, oid, existed in items:
        if oid in known:
            continue
        sha = shas[oid] if isinstance(oid, str) else oid[0]
        if approved(sha):
            continue
        full = os.path.join(repo.top, path)
        note = "new image"
        if existed:
            note = "changed, original: git -C %s show %s" % (shlex.quote(repo.top), shlex.quote(origin + ":" + path))
        if repo.file_sha(path) != sha:
            note += "; the file on disk is not the version in git, so put that version on disk or stage the disk one first"
        blocked[full] = note

def check_commit(repo, opts, adds):
    head = repo.commit_of("HEAD")
    specs, everything = [], opts["all"]
    candidates = {}

    def collect(cwd, gargs, env, flags, paths):
        r = run(["git", *gargs, "ls-files", "-z", "--full-name", *flags, "--", *paths], cwd, env)
        if r.returncode != 0:
            return False
        for raw in r.stdout.split(b"\0"):
            path = os.fsdecode(raw)
            full = os.path.join(repo.top, path)
            if path and IMAGE.search(path) and os.path.isfile(full) and not os.path.islink(full):
                candidates[path] = None
        return True

    def gather(owner, flags, paths):
        if not paths or not collect(owner.cwd, owner.gargs, owner.env, flags, paths):
            collect(repo.top, [], repo.topenv, flags, [])

    for owner, mode, paths in adds:
        if owner is None or owner.top != repo.top:
            continue
        flags = ["-m"] if mode == "update" else ["-m", "-o"] + ([] if mode == "force" else ["--exclude-standard"])
        for p in paths or []:
            if IMAGE.search(p) and not re.search(r"[*?\[]", p) and not os.path.lexists(os.path.join(owner.cwd, p)):
                if run(["git", *owner.gargs, "ls-files", "--error-unmatch", "--", p], owner.cwd, owner.env).returncode != 0:
                    raise Fail("%s is not on disk yet; create it in one command and commit it in the next" % p)
        gather(owner, flags, paths)
    if everything:
        gather(repo, ["-m"], None)
    elif opts["paths"] is not None:
        gather(repo, ["-m"], opts["paths"])

    against = head or repo.empty_tree()
    staged = repo.changed("--cached", against)
    if opts["paths"] and not opts["include"] and not everything:
        known_paths = run(["git", *repo.gargs, "ls-files", "-z", "--", *opts["paths"]], repo.cwd, repo.env)
        matches = known_paths.returncode == 0 and known_paths.stdout.strip(b"\0") != b""
    else:
        matches = False
    if matches:
        r = run(["git", *repo.gargs, "diff", "--cached", "--name-only", "-z", "--no-relative", against, "--",
                 *opts["paths"]], repo.cwd, repo.env)
        if r.returncode == 0:
            named = {os.fsdecode(p) for p in r.stdout.split(b"\0")}
            staged = [s for s in staged if s[0] in named]
    items = [s for s in staged if s[0] not in candidates]
    if not items and not candidates:
        return
    known = repo.reachable(repo.base_commit(True))
    tracked = {}
    if head:
        for line in repo.git("ls-tree", "-r", "-z", head).split(b"\0"):
            if line:
                meta, path = line.split(b"\t", 1)
                tracked[os.fsdecode(path)] = meta.split()[2].decode()
        known |= set(tracked.values())
    judge(repo, items, known, "HEAD")
    plain = [p for p in candidates if "\n" not in p]
    oids = {}
    if plain:
        got = os.fsdecode(repo.git("hash-object", "--stdin-paths", data=os.fsencode("".join(p + "\n" for p in plain)))).split("\n")
        if len(got) != len(plain) + 1:
            raise Fail("git hash-object returned an unexpected result")
        oids = dict(zip(plain, got))
    pending = []
    for path in candidates:
        if (oids[path] if path in oids else repo.file_oid(path)) not in known:
            pending.append((path, (repo.file_sha(path),), path in tracked))
    judge(repo, pending, known, "HEAD")

def check_tip(repo, ref):
    tip = repo.commit_of(ref) or repo.commit_of("HEAD")
    if tip is None:
        return
    base = repo.base_commit(False)
    known_refs = [base] if base else repo.origin_refs()
    if not base and not known_refs:
        local = repo.local_base()
        if local and not repo.contains(local, tip):
            base = local
            known_refs = [local]
    start = None
    if base:
        r = repo.try_git("merge-base", base, tip)
        if r.returncode == 0:
            start = os.fsdecode(r.stdout).strip()
        elif r.returncode != 1:
            raise Fail("git merge-base failed: %s" % os.fsdecode(r.stderr).strip()[:300])
    start = start or repo.empty_tree()
    items = repo.changed(start, tip)
    if items:
        judge(repo, items, repo.reachable(*known_refs), start[:12])

def strip_heredocs(text):
    bodies = []
    def take(m):
        if re.search(r"(^|[\s;&|/(])(bash|sh|zsh|dash)\b", m.group(1)):
            bodies.append(m.group(3))
        return m.group(1)
    text = re.sub(r"([^\n]*<<-?\s*[\x27\"]?(\w+)[\x27\"]?[^\n]*\n)(.*?)^\s*\2\s*$", take, text, flags=re.S | re.M)
    return text, bodies

def collapse(text, inners):
    out, i, n, double = [], 0, len(text), False
    while i < n:
        c = text[i]
        if c == "\\":
            out.append(text[i:i + 2])
            i += 2
            continue
        if c == "\x22":
            double = not double
        if c == "\x27" and not double:
            j = text.find("\x27", i + 1)
            j = n if j < 0 else j + 1
            out.append(text[i:j])
            i = j
            continue
        if c == "$" and text[i + 1:i + 2] == "(":
            depth, j = 1, i + 2
            while j < n and depth:
                depth += {"(": 1, ")": -1}.get(text[j], 0)
                j += 1
            inner = text[i + 2:j - 1] if depth == 0 else text[i + 2:]
            i = j
        elif c == "\x60":
            j = text.find("\x60", i + 1)
            inner = text[i + 1:] if j < 0 else text[i + 1:j]
            i = n if j < 0 else j + 1
        else:
            out.append(c)
            i += 1
            continue
        out.append("$__SUB%d__" % len(inners))
        inners.append(inner)
    return "".join(out)

def strip_fds(text):
    out, i, n, start = [], 0, len(text), True
    def quoted(j, close, escapes):
        while j < n and text[j] != close:
            j += 2 if text[j] == "\\" and escapes else 1
        return min(j + 1, n)
    while i < n:
        c = text[i]
        if c == "\\":
            j = min(i + 2, n)
        elif c == "\x27":
            j = quoted(i + 1, "\x27", False)
        elif c == "\x22":
            j = quoted(i + 1, "\x22", True)
        elif c == "$" and text[i + 1:i + 2] == "\x27":
            j = quoted(i + 2, "\x27", True)
        elif c.isspace() or c in ";&|()":
            out.append(c)
            i, start = i + 1, True
            continue
        elif start and c in "0123456789":
            j = i
            while j < n and text[j] in "0123456789":
                j += 1
            if text[j:j + 1] in ("<", ">"):
                i, start = j, False
                continue
        else:
            j = i + 1
        out.append(text[i:j])
        i, start = j, False
    return "".join(out)

class Shell:
    def __init__(self, cwd, whole):
        self.cwd, self.prev, self.vars = cwd, None, {}
        self.stack, self.dirs, self.adds = [], [], []
        self.writes = self.moved = self.ran = ""
        self.names_image = any(IMAGE.search(w) for w in re.split(r"[\s;&|()<>\x27\"]+", whole))

    def expand(self, word, inners):
        if word == "~" or word.startswith("~/"):
            word = os.path.expanduser(word)
        def value(m):
            name = m.group(1) or m.group(2)
            sub = re.fullmatch(r"__SUB(\d+)__", name)
            if sub:
                inner = inners[int(sub.group(1))].strip() if int(sub.group(1)) < len(inners) else ""
                if inner == "pwd":
                    return self.cwd or "\0"
                if inner == "git rev-parse --show-toplevel" and self.cwd:
                    try:
                        return Repo(self.cwd, [], {}).top
                    except Fail:
                        return "\0"
                return "\0"
            if name == "PWD":
                return self.cwd or "\0"
            got = self.vars[name] if name in self.vars else os.environ.get(name)
            return "\0" if got is None else got
        word = re.sub(r"\$(?:(\w+)|\{(\w+)\})", value, word)
        return None if "\0" in word or "$" in word else word

    def paths(self, words, inners):
        out = []
        for w in words:
            p = self.expand(w, inners)
            if p is None or "{" in p:
                return None
            out.append(p)
        return out

    def repo(self, gargs, env):
        if any(v is None for v in gargs) or any(v is None for v in env.values()):
            raise Fail("the repository path holds a variable; write the path out in full")
        cwd = self.cwd
        if cwd is None:
            if not (len(gargs) > 1 and gargs[0] == "-C" and os.path.isabs(gargs[1])):
                raise Fail("the working directory is unknown; use git -C with a full path")
            cwd = "/"
        return Repo(cwd, gargs, env)

    def feed(self, text, depth=0):
        if depth > 6:
            raise Fail("the command is nested too deeply to read")
        text = text.replace("\\\n", "")
        text, bodies = strip_heredocs(text)
        inners = []
        text = collapse(text, inners)
        text = strip_fds(text)
        for body in bodies:
            self.feed(body, depth + 1)
        try:
            lex = shlex.shlex(text.replace("\n", " ; "), posix=True, punctuation_chars=True)
            lex.whitespace_split = True
            lex.commenters = ""
            toks = list(lex)
        except ValueError:
            toks = re.sub(r"[\x27\"]", "", re.sub(r"([;&|()\n]+)", r" \1 ", text)).replace("\n", " ; ").split()
        seg, skip = [], False
        for t in toks + [";"]:
            if skip:
                skip = False
                if IMAGE.search(t):
                    self.writes = self.writes or t
            elif re.fullmatch(r"[();<>|&]+", t):
                redirect = re.search(r"[<>]", t)
                if redirect:
                    skip = True
                    t = t[:redirect.start()]
                    if t.endswith("&") and redirect.group() == ">":
                        t = t[:-1]
                    if not t:
                        continue
                self.segment(seg, inners, depth)
                seg = []
                for c in t:
                    if c == "(":
                        self.stack.append(self.cwd)
                    elif c == ")" and self.stack:
                        self.cwd = self.stack.pop()
            else:
                seg.append(t)

    def segment(self, words, inners, depth):
        words = list(words)
        for w in words:
            for m in SUB.finditer(w):
                if int(m.group(1)) < len(inners):
                    saved = self.cwd
                    self.feed(inners[int(m.group(1))], depth + 1)
                    self.cwd = saved
        env, via_xargs, assigned = {}, False, []
        while words:
            m = re.match(r"^([A-Za-z_]\w*)=(.*)$", words[0], re.S)
            if m:
                assigned.append((m.group(1), self.expand(m.group(2), inners)))
                words.pop(0)
            elif words[0] in KEYWORDS:
                w = words.pop(0)
                via_xargs = via_xargs or w == "xargs"
                if w in OPTION_WRAPPERS:
                    at = next((i for i, t in enumerate(words) if os.path.basename(t) in {"git", "gh"} | SHELLS), None)
                    if at is not None:
                        for t in words[:at]:
                            m = re.match(r"^([A-Za-z_]\w*)=(.*)$", t, re.S)
                            if m:
                                assigned.append((m.group(1), self.expand(m.group(2), inners)))
                        words = words[at:]
            else:
                break
        if not words:
            self.vars.update(assigned)
            return
        env = {k: v for k, v in assigned if k.startswith("GIT_")}
        head, name, args = words[0], os.path.basename(words[0]), words[1:]

        if name in ("export", "declare", "local", "readonly"):
            for a in args:
                m = re.match(r"^([A-Za-z_]\w*)=(.*)$", a, re.S)
                if m:
                    self.vars[m.group(1)] = self.expand(m.group(2), inners)
        elif name in ("cd", "pushd"):
            self.change_dir([a for a in args if a == "-" or not a.startswith("-")], name, inners)
        elif name == "popd":
            self.cwd = self.dirs.pop() if self.dirs else None
        elif name == "eval":
            self.feed(" ".join(args), depth + 1)
        elif name in SHELLS and any(re.fullmatch(r"-[a-z]*c", a) for a in args):
            at = next(i for i, a in enumerate(args) if re.fullmatch(r"-[a-z]*c", a))
            saved = self.cwd
            if at + 1 < len(args):
                self.feed(args[at + 1], depth + 1)
            self.cwd = saved
        elif name == "git":
            self.git(args, env, inners, via_xargs)
        elif name == "gh":
            self.gh(args, inners)
        elif name not in READERS and not (name == "find" and not any(a.startswith(("-exec", "-ok", "-fprint")) for a in args)):
            self.ran = self.ran or head
            hit = next((a for a in args if IMAGE.search(a)), None)
            self.writes = self.writes or hit or ""
            self.scan_script(head, name, args)
            own = os.path.dirname(os.path.expanduser(head)) == os.path.join(os.path.expanduser("~"), ".claude", "hooks")
            if (name in RUNNERS or "/" in head) and not own:
                self.moved = self.moved or head

    def scan_script(self, head, name, args):
        script = head if "/" in head else None
        if name in RUNNERS:
            script = next((a for a in args if not a.startswith("-")), None)
        if not script:
            return
        path = os.path.join(self.cwd or "/", os.path.expanduser(script))
        try:
            if not os.path.isfile(path) or os.path.getsize(path) > 1048576:
                return
            with open(path, errors="replace") as fh:
                body = fh.read()
        except OSError:
            return
        if re.search(r"\bart-approvals\b", body):
            deny_store("the script " + script)

    def change_dir(self, ops, name, inners):
        target = self.expand(ops[0], inners) if ops else os.path.expanduser("~")
        if name == "pushd":
            self.dirs.append(self.cwd)
        old = self.cwd
        if target == "-":
            self.cwd = self.prev
        elif target is None or (self.cwd is None and not os.path.isabs(target)):
            self.cwd = None
        else:
            self.cwd = os.path.normpath(os.path.join(self.cwd or "/", target))
        self.prev = old

    def git(self, args, env, inners, via_xargs):
        gargs, i = [], 0
        while i < len(args) and args[i].startswith("-"):
            a = args[i]
            if a in ("-C", "--git-dir", "--work-tree"):
                gargs += [a, self.expand(args[i + 1], inners) if i + 1 < len(args) else None]
                i += 2
            elif a.startswith(("--git-dir=", "--work-tree=")):
                gargs.append(self.expand(a, inners))
                i += 1
            else:
                i += 2 if a in ("-c", "--namespace", "--config-env") else 1
        if i >= len(args):
            return
        sub, rest = args[i], args[i + 1:]
        if sub in ("add", "stage"):
            self.git_add(gargs, env, rest, inners, via_xargs)
        elif sub == "commit":
            self.git_commit(gargs, env, rest, inners, via_xargs)
        elif sub == "push":
            self.git_push(gargs, env, rest, inners)
        elif sub in MOVERS:
            restores = sub in ("checkout", "reset") and "--" in rest
            plain = [a for a in rest if not a.startswith("-")]
            creates = sub in ("checkout", "switch") and len(plain) == 1 and {"-b", "-B", "-c", "-C"} & set(rest)
            if not restores and not creates:
                self.moved = self.moved or "git " + sub

    def git_add(self, gargs, env, rest, inners, via_xargs):
        flags = [a for a in rest[:rest.index("--")] if a.startswith("-")] if "--" in rest else [a for a in rest if a.startswith("-")]
        words = [a for a in rest if not a.startswith("-")]
        short = "".join(a[1:] for a in flags if not a.startswith("--"))
        paths = self.paths(words, inners)
        if via_xargs or any(a.startswith("--pathspec-from-file") for a in flags):
            paths = None
        mode = "normal"
        if "f" in short or "--force" in flags:
            mode = "force"
        elif "u" in short or "--update" in flags:
            mode = "update"
        try:
            owner = self.repo(gargs, env)
        except Fail:
            owner = None
        self.adds.append((owner, mode, paths or None))

    def git_commit(self, gargs, env, rest, inners, via_xargs):
        opts = {"all": False, "include": False, "paths": None}
        words, i = [], 0
        while i < len(rest):
            a = rest[i]
            if a == "--":
                words += rest[i + 1:]
                break
            if a in ("--help", "-h", "--dry-run"):
                return
            if a in ("--message", "--file", "--author", "--date", "--cleanup", "--fixup", "--squash",
                     "--template", "--reuse-message", "--reedit-message", "--trailer"):
                i += 1
            elif a in ("--all", "--patch", "--interactive"):
                opts["all"] = True
            elif a == "--include":
                opts["include"] = True
            elif a.startswith("--pathspec-from-file"):
                opts["all"] = True
                i += 0 if "=" in a else 1
            elif a.startswith("-") and not a.startswith("--") and len(a) > 1:
                for n, c in enumerate(a[1:], 1):
                    if c in "ap":
                        opts["all"] = True
                    elif c == "i":
                        opts["include"] = True
                    elif c in "mFCct":
                        i += 1 if n == len(a) - 1 else 0
                        break
                    elif c in "uS":
                        break
            elif not a.startswith("-"):
                words.append(a)
            i += 1
        if words:
            opts["paths"] = self.paths(words, inners)
        if via_xargs or (words and opts["paths"] is None):
            opts["all"] = True
        try:
            repo = self.repo(gargs, env)
        except NoRepo:
            return
        except Fail:
            if self.names_image:
                raise
            return
        picks_up = self.adds or opts["all"] or opts["paths"]
        if picks_up and self.writes:
            raise Fail("this command also writes an image (%s), so the bytes to commit are not known yet; "
                       "write the image in one command and commit it in the next" % self.writes)
        check_commit(repo, opts, self.adds)
        if picks_up and self.ran:
            self.moved = self.moved or self.ran

    def settled(self, what):
        if self.moved:
            raise Fail("%s runs after \"%s\" in the same command, so what it sends is not known yet; "
                       "run %s as its own command" % (what, self.moved, what))

    def git_push(self, gargs, env, rest, inners):
        words, i, every = [], 0, False
        while i < len(rest):
            a = rest[i]
            if a in ("-o", "--push-option", "--receive-pack", "--exec", "--repo"):
                i += 1
            elif a in ("-d", "--delete", "--help", "-h"):
                return
            elif a in ("--all", "--branches", "--mirror"):
                every = True
            elif not a.startswith("-"):
                words.append(a)
            i += 1
        tips = []
        for spec in words[1:]:
            src = (self.expand(spec, inners) or "HEAD").lstrip("+").split(":")[0]
            if src:
                tips.append(src)
        if words[1:] and not tips:
            return
        self.settled("git push")
        repo = self.repo(gargs, env)
        if every:
            tips = os.fsdecode(repo.git("for-each-ref", "--format=%(refname)", "refs/heads")).split()
        for tip in tips or ["HEAD"]:
            check_tip(repo, tip)

    def gh(self, args, inners):
        words, opts, i = [], {}, 0
        valued = {"-R": "repo", "--repo": "repo", "-H": "head", "--head": "head"}
        ignored = {"-t", "--title", "-b", "--body", "-F", "--body-file", "-B", "--base", "-a", "--assignee",
                   "-l", "--label", "-m", "--milestone", "-p", "--project", "-r", "--reviewer", "-T", "--template",
                   "--recover"}
        while i < len(args):
            a = args[i]
            key, eq, val = a.partition("=")
            if key in valued:
                if not eq:
                    i += 1
                    val = args[i] if i < len(args) else ""
                opts[valued[key]] = self.expand(val, inners)
            elif a in ignored:
                i += 1
            elif a in ("--help", "-h", "--undo", "--undo=true"):
                return
            elif not a.startswith("-"):
                words.append(a)
            i += 1
        if len(words) < 2 or words[0] != "pr" or words[1] not in ("create", "new", "ready"):
            return
        self.settled("gh pr " + words[1])
        if words[1] == "ready":
            return self.ready(self.expand(words[2], inners) if len(words) > 2 else "", opts.get("repo", ""))
        check_tip(self.repo([], {}), (opts.get("head") or "HEAD").split(":")[-1])

    def ready(self, selector, slug):
        if selector is None or slug is None:
            raise Fail("the PR is named through a variable; write it out in full")
        if self.cwd is None:
            raise Fail("the working directory is unknown; run the flip on its own")
        try:
            repo = self.repo([], {})
        except NoRepo:
            repo = None
        view = ["gh", "pr", "view"] + ([selector] if selector else []) + (["-R", slug] if slug else [])
        try:
            r = run(view + ["--json", "headRefOid,files"], self.cwd)
            info = json.loads(r.stdout) if r.returncode == 0 else None
        except (Fail, ValueError):
            info = None
        oid = info.get("headRefOid") if isinstance(info, dict) else None
        if not oid:
            if repo is None or selector or slug:
                raise Fail("gh could not read that PR")
            return check_tip(repo, "HEAD")
        if repo and repo.commit_of(oid):
            return check_tip(repo, oid)
        files = info.get("files") or []
        images = [f.get("path", "") for f in files if IMAGE.search(f.get("path", ""))]
        if images or len(files) >= 100:
            raise Fail("the PR head %s is not in this checkout; fetch it and run the flip there" % oid[:12])

def encode(path):
    for char, code in (("%", "%25"), (",", "%2C"), ("]", "%5D"), ("\n", "%0A")):
        path = path.replace(char, code)
    return path

def write_list(files):
    if any("\n" in f for f in files):
        return None
    data = "".join(f + "\n" for f in files).encode("utf-8", "surrogateescape")
    digest = hashlib.sha256(data).hexdigest()
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    folder = os.path.join(os.path.abspath(os.path.expanduser(cache)), "art-approval-lists")
    path = os.path.join(folder, digest + ".txt")
    if in_store(path, "/"):
        return None
    tmp = "%s.tmp%d" % (path, os.getpid())
    try:
        os.makedirs(folder, exist_ok=True)
        with open(tmp, "wb") as fh:
            fh.write(data)
        os.replace(tmp, path)
    except OSError:
        return None
    return path, digest

def write_notes(noted_lines, list_path):
    data = "".join(line + "\n" for line in noted_lines).encode("utf-8", "surrogateescape")
    path = list_path[:-4] + ".changed.txt"
    if in_store(path, "/"):
        return None
    tmp = "%s.tmp%d" % (path, os.getpid())
    try:
        with open(tmp, "wb") as fh:
            fh.write(data)
        os.replace(tmp, path)
    except OSError:
        return None
    return path

def stop(text):
    sys.stderr.write(text)
    sys.exit(2)

def main():
    try:
        d = json.load(sys.stdin)
    except ValueError:
        return
    ti = d.get("tool_input") if isinstance(d, dict) else None
    if not isinstance(ti, dict):
        return
    cwd = d.get("cwd")
    cwd = cwd if isinstance(cwd, str) and cwd else os.getcwd()
    target = ti.get("file_path") or ti.get("notebook_path")
    if isinstance(target, str) and d.get("tool_name") != "Bash":
        if in_store(target, cwd):
            deny_store("the path " + target)
        return
    cmd = ti.get("command")
    if not isinstance(cmd, str) or not cmd:
        return
    if NAMES_STORE.search(cmd) and not (len(cmd) <= 100000 and read_only(cmd)):
        deny_store("the command")
    try:
        Shell(cwd, cmd).feed(cmd)
    except Fail as exc:
        stop("art-approval-guard: BLOCKED - could not check this command for unapproved images.\n\n"
             "Reason: %s.\n" % exc)
    except Exception as exc:
        stop("art-approval-guard: BLOCKED - the image check failed: %s: %s\n" % (type(exc).__name__, exc))
    if not blocked:
        return
    files = sorted(blocked)
    header = "art-approval-guard: BLOCKED - the user has not approved these image files:"
    listed = write_list(files)
    notes_path = None
    if listed:
        noted = ["%s (%s)" % (f, blocked[f]) for f in files if blocked[f] != "new image"]
        if noted:
            notes_path = write_notes(noted, listed[0])
    if listed and (notes_path or not noted):
        list_path, digest = listed
        lines = [
            header, "",
            "%d images are blocked. The list is in %s" % (len(files), list_path),
            "",
        ]
        if notes_path:
            lines.append("Changed or mismatched images (%d): the notes are in %s" % (len(noted), notes_path))
            lines.append("")
        lines += [
            "If the user did not ask for this change, restore the original instead.",
            "If you are a subagent: do not ask. Return this list to your caller.",
            "Otherwise:",
            "  1. Show the user this picture before asking:",
            "     python3 ~/.claude/hooks/art-preview.py --list %s" % list_path,
            "     (add --variants <names> when the images are colour variants)",
            "  2. Ask with AskUserQuestion, options \"Approve art\" and \"Reject\", and this question:",
            "",
            "Approve these %d images? [art-ok manifest=%s sha256=%s]" % (len(files), encode(list_path), digest),
            "",
            "Only the answer \"Approve art\" counts, and only for these exact bytes.",
            "",
        ]
        stop("\n".join(lines))
    lines = [header, ""]
    lines += ["  %s (%s)" % (f, blocked[f]) for f in files]
    lines += [
        "",
        "If the user did not ask for this change, restore the original instead.",
        "If you are a subagent: do not ask. Return this list to your caller.",
        "Otherwise:",
        "  1. Show the user each picture, next to its original when there is one.",
        "  2. Ask with AskUserQuestion, options \"Approve art\" and \"Reject\", and this question:",
        "",
        "Approve this art? [art-ok files=%s]" % ",".join(encode(f) for f in files),
        "",
        "Only the answer \"Approve art\" counts, and only for these exact bytes.",
        "",
    ]
    stop("\n".join(lines))

main()
'
rc=$?
case "$rc" in
  0 | 2) exit "$rc" ;;
esac
echo "art-approval-guard: BLOCKED - the image check did not run (python3 exit $rc)." >&2
exit 2
