#!/usr/bin/env bash
# Denies non-read-only commands (read-only allows cd, bash -n, redirects to /dev/null) naming the confirmation record, shell writes to lane artifacts and to a run's .artifacts/progress-log.md (every caller), and subagent lane-bind.sh calls, and lane agents (builder/coder/contract-tester) writing into a linked parent worktree outside its .artifacts/; python/perl/node/ruby/bash/sh -c/-e text, heredoc bodies and script files are scanned for those artifact paths (bash -n syntax checks and scripts identical to their merge-base with origin/HEAD are not).
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import json, os, posixpath, pwd, re, shlex, subprocess, sys, time

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
ti = d.get("tool_input")
cmd = ti.get("command") if isinstance(ti, dict) else ""
if not cmd or not isinstance(cmd, str):
    sys.exit(0)
is_subagent = "agent_type" in d
agent_type = d.get("agent_type")
lane_agent = agent_type in ("builder", "coder", "contract-tester")
payload_cwd = d.get("cwd")
vcwd = payload_cwd if isinstance(payload_cwd, str) and payload_cwd else None

RO_WORDS = {"cat", "head", "tail", "less", "wc", "ls", "stat", "file", "grep", "egrep", "fgrep",
            "rg", "ugrep", "diff", "cmp", "sha256sum"}
RO_GIT = {"add", "commit", "diff", "log", "show", "status", "blame", "grep", "ls-files", "rev-parse"}
RO_REDIRECTS = {">", ">>", ">|", "&>", "&>>", ">&"}
RO_SEPARATORS = {"&&", "||", ";", "|", "&", "(", ")", ";;", "|&"}
RO_GIT_DENY = ("-c", "--config-env", "--exec-path")
trust_deadline = time.monotonic() + 10
trust_dead = False

def shell_walk(args):
    n = odd = unplaced = False
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--":
            i += 1
            break
        if re.match(r"^[-+][A-Za-z]+$", a):
            consume = 0
            for ch in a[1:]:
                if ch == "n":
                    n = a[0] == "-"
                elif ch in "oO":
                    odd = True
                    consume += 1
                elif ch in "cs":
                    return None, n, True, unplaced
            i += 1 + consume
            continue
        if a in ("--rcfile", "--init-file"):
            odd = True
            i += 2
            continue
        if a.startswith("--"):
            odd = True
            i += 1
            continue
        if a != "-" and a[:1] in "-+":
            unplaced = True
            i += 1
            continue
        break
    script = args[i] if i < len(args) else None
    return script, n, odd, unplaced

def syntax_check(walk):
    script, n, odd, unplaced = walk
    return script is not None and n and not odd and not unplaced

def read_only(text):
    if re.search(r"\$\(|`|\beval\b", text):
        return False
    try:
        lx = shlex.shlex(text.replace("\n", " ; "), posix=True, punctuation_chars=True)
        lx.whitespace_split = True
        lx.commenters = ""
        raw = list(lx)
    except Exception:
        return False
    toks, i = [], 0
    while i < len(raw):
        t = raw[i]
        if t not in RO_REDIRECTS:
            toks.append(t)
            i += 1
            continue
        nxt = raw[i + 1] if i + 1 < len(raw) else ""
        if t in (">", ">>", "&>"):
            ok = nxt == "/dev/null"
        elif t == ">&":
            ok = re.fullmatch(r"[0-9]|-", nxt) is not None
        else:
            ok = False
        if not ok:
            return False
        if toks and toks[-1].isdigit():
            toks.pop()
        i += 2
    seg = []
    for t in toks + [";"]:
        if t not in RO_SEPARATORS:
            seg.append(t)
            continue
        words = list(seg)
        seg = []
        while words and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]):
            words.pop(0)
        if not words:
            continue
        name = os.path.basename(words[0])
        if name in RO_WORDS:
            continue
        if "-c" in words:
            return False
        if name in ("cd", "pushd", "popd"):
            continue
        if name in ("bash", "sh"):
            if syntax_check(shell_walk(words[1:])):
                continue
            return False
        if name != "git":
            return False
        if any(w in RO_GIT_DENY or w.startswith(("--config-env=", "--exec-path=")) for w in words):
            return False
        rest, i = words[1:], 0
        while i < len(rest) and rest[i].startswith("-"):
            i += 2 if rest[i] == "-C" else 1
        if i >= len(rest) or rest[i] not in RO_GIT:
            return False
    return True

MOVE_FROM = "agent-agnostic/hooks/confirm-record.sh"
MOVE_TO = "agent-specific/claude/hooks/confirm-record.sh"
MOVE_RE = re.compile(r"git mv (/[A-Za-z0-9_./-]*)/" + re.escape(MOVE_FROM) + r" (/[A-Za-z0-9_./-]*)/" + re.escape(MOVE_TO))
MOVE_LIMIT = 4096
READ_LIMIT = 100000
mv_paths = None

def git_out(folder, *args, strict=False, limit=3):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["GIT_CONFIG_GLOBAL"] = "/dev/null"
    env["GIT_CONFIG_NOSYSTEM"] = "1"
    base = ["git"]
    if strict:
        base.append("--no-replace-objects")
        env["GIT_NO_REPLACE_OBJECTS"] = "1"
    r = subprocess.run(base + ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null",
                               "-C", folder, *args],
                       capture_output=True, text=True, timeout=limit, env=env)
    return r.stdout.strip() if r.returncode == 0 else None

def trust_git(folder, *args, soft=False):
    global trust_dead
    left = trust_deadline - time.monotonic()
    if trust_dead or left <= 0:
        trust_dead = True
        return None
    try:
        out = git_out(folder, *args, strict=True, limit=min(3, left))
    except Exception:
        trust_dead = True
        return None
    if out is None and not soft:
        trust_dead = True
    return out

def common_dir(folder):
    out = trust_git(folder, "rev-parse", "--git-common-dir")
    return None if out is None else os.path.realpath(os.path.join(folder, out))

def trusted(script):
    try:
        path = os.path.expanduser(script)
        if not os.path.isabs(path):
            if vcwd is None:
                return False
            path = vcwd + "/" + path
        path = posixpath.normpath(path)
        if os.path.realpath(path) != path or not os.path.isfile(path):
            return False
        if ".artifacts" in path.split("/") or not isinstance(payload_cwd, str) or not payload_cwd:
            return False
        sdir = posixpath.dirname(path)
        top = trust_git(sdir, "rev-parse", "--show-toplevel")
        orig = trust_git(payload_cwd, "rev-parse", "--show-toplevel")
        if top is None or orig is None:
            return False
        top, orig = os.path.realpath(top), os.path.realpath(orig)
        if top != orig or not path.startswith(top.rstrip("/") + "/"):
            return False
        common = common_dir(sdir)
        if common is None or common != common_dir(payload_cwd):
            return False
        anchor = trust_git(top, "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD", soft=True)
        if anchor is None:
            anchor = "refs/remotes/origin/main"
            if trust_git(top, "rev-parse", "--verify", "--quiet", anchor, soft=True) is None:
                return False
        base = trust_git(top, "merge-base", "HEAD", anchor)
        if base is None:
            return False
        rel = path[len(top.rstrip("/")) + 1:]
        have = trust_git(top, "hash-object", "--no-filters", "--", rel)
        want = trust_git(top, "rev-parse", "--verify", base + ":" + rel, soft=True)
        return have is not None and have == want
    except Exception:
        return False

def move_within(path, root):
    return path == root or path.startswith(root.rstrip("/") + "/")

def move_paths(text):
    if len(text) > MOVE_LIMIT:
        return None
    m = MOVE_RE.fullmatch(text)
    if m is None or m.group(1) != m.group(2):
        return None
    top = m.group(1)
    if vcwd is None or top != posixpath.normpath(top) or os.path.realpath(top) != top:
        return None
    src_abs = top + "/" + MOVE_FROM
    dst_abs = top + "/" + MOVE_TO
    if os.path.lexists(dst_abs) or os.path.realpath(src_abs) != src_abs:
        return None
    dst_dir = posixpath.dirname(dst_abs)
    if not os.path.isfile(src_abs) or os.path.realpath(dst_dir) != dst_dir or not os.path.isdir(dst_dir):
        return None
    for folder in (dst_dir, os.path.realpath(vcwd)):
        if os.path.realpath(git_out(folder, "rev-parse", "--show-toplevel")) != top:
            return None
    if any(c in (".artifacts", "confirmations") for c in top.split("/")):
        return None
    homes = {os.path.expanduser("~"), pwd.getpwuid(os.getuid()).pw_dir}
    for home in homes:
        for sub in (".claude", ".gemini"):
            for root in (home + "/" + sub, os.path.realpath(home + "/" + sub)):
                if move_within(top, root):
                    return None
    if git_out(top, "ls-files", "--error-unmatch", "--", MOVE_FROM) is None:
        return None
    return (src_abs, dst_abs)

def move_allowed(text):
    global mv_paths
    try:
        mv_paths = move_paths(text)
    except Exception:
        mv_paths = None
    return mv_paths is not None

if re.search(r"\bconfirmations\b|confirm-record", cmd) and not move_allowed(cmd) and (len(cmd) > READ_LIMIT or not read_only(cmd)):
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - the command names the confirmation record "
        "(confirmations / confirm-record).\n\n"
        "A confirmation record is created only by AskUserQuestion, through the PostToolUse recorder; "
        "no agent writes or runs it from the shell.\n"
        "Only read-only commands may mention it: cat head tail less wc ls stat file grep egrep fgrep rg "
        "ugrep diff cmp sha256sum, cd/pushd/popd, bash -n / sh -n syntax checks, and git "
        "add/commit/diff/log/show/status/blame/grep/ls-files/rev-parse "
        "(redirects only to /dev/null or fd dups like 2>&1, no $(...), backticks, eval, or git -c/--config-env/--exec-path).\n")
    sys.exit(2)

INTERPRETERS = {"python", "python3", "perl", "node", "ruby", "bash", "sh"}
heredoc_texts = []
for m in re.finditer(r"^([^\n]*?)<<-?\s*[\x27\"]?(\w+)[\x27\"]?[^\n]*\n(.*?)^\s*\2\s*$", cmd,
                     flags=re.S | re.M):
    if re.search(r"(^|[\s;&|/(])(python3?|perl|node|ruby|bash|sh)\b", m.group(1)):
        heredoc_texts.append(m.group(3))

cmd = re.sub(r"(<<-?\s*[\x27\"]?(\w+)[\x27\"]?[^\n]*\n).*?^\s*\2\s*$", r"\1", cmd,
             flags=re.S | re.M)
cmd = cmd.replace("\n", " ; ")
cmd = re.sub(r"\$\([^()]*\)|`[^`]*`", "$X", cmd)

try:
    lex = shlex.shlex(cmd, posix=True, punctuation_chars=True)
    lex.whitespace_split = True
    lex.commenters = ""
    tokens = list(lex)
except Exception:
    tokens = cmd.split()

TARGET = re.compile(r"(^|/)\.artifacts/(contracts/l\d+\.md|reports/l\d+-exit\.md|lanes/.+|notes/l\d+/.+|(.*/)?confirmations/.+)$")
SEPARATORS = {"&&", "||", ";", "|", "&", "(", ")", ";;", "|&"}
REDIRECTS = {">", ">>", ">|", "&>", "&>>", ">&"}
WRAPPERS = {"sudo", "command", "env", "nohup", "exec", "time"}
COPIERS = {"cp", "mv", "install", "ln", "rsync"}

VAR_TARGET = re.compile(r"/(contracts/l\d+\.md|reports/l\d+-exit\.md)$")
VAR_BROAD = re.compile(r"/(lanes/.+|notes/l\d+/.+|confirmations/.+)$")
VAR_BROAD_ARTIFACTS = re.compile(r"\.artifacts/(lanes/.+|notes/l\d+/.+|confirmations/.+)$")

def is_target(tok):
    if TARGET.search(tok):
        return True
    if not re.search(r"[$~]", tok):
        return False
    if VAR_TARGET.search(tok):
        return True
    if tok.startswith("~"):
        return bool(VAR_BROAD.search(tok))
    return bool(VAR_BROAD_ARTIFACTS.search(tok))

PLOG = re.compile(r"(^|/)\.artifacts/progress-log\.md$")
VAR_PLOG = re.compile(r"/progress-log\.md$")
TEXT_PLOG = re.compile(r"\.artifacts/progress-log\.md")
TEXT_TARGET = re.compile(r"\.artifacts/(contracts/l\d+\.md|reports/l\d+-exit\.md|lanes/|notes/|(.*/)?confirmations/)")

def is_plog(tok):
    if PLOG.search(tok):
        return True
    return bool(re.search(r"[$~]", tok)) and bool(VAR_PLOG.search(tok))

def plog_deny(path, resolved=None):
    shown = path if resolved is None else path + " (resolves to " + resolved + ")"
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - shell write to the run progress log: " + shown + "\n\n"
        "The progress log is changed only through progress-log.sh:\n"
        "  progress-log.sh --set <run-dir> <section> <text>\n"
        "  progress-log.sh --append <run-dir> <section> <text>\n")
    sys.exit(2)

def write_deny(path, resolved=None):
    shown = path if resolved is None else path + " (resolves to " + resolved + ")"
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - shell write to lane artifact: " + shown + "\n\n"
        "Lane contracts, exit reports, bindings and hand-off notes are not written from the shell.\n"
        "Write the contract, exit report or hand-off note with the Write tool at the absolute path you were\n"
        "handed; scope-writes.sh checks it against your lane binding.\n")
    sys.exit(2)

def check_text(text, label):
    if TEXT_PLOG.search(text):
        plog_deny(label)
    if TEXT_TARGET.search(text):
        write_deny(label)

def read_script(path):
    if not path:
        return None
    path = os.path.expanduser(path)
    if not os.path.isabs(path):
        if vcwd is None:
            return None
        path = posixpath.normpath(vcwd + "/" + path)
    try:
        if not os.path.isfile(path) or os.path.getsize(path) >= 1024 * 1024:
            return None
        with open(path, errors="replace") as fh:
            return fh.read()
    except OSError:
        return None

def python_scripts(args):
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-W", "-X", "-Q"):
            i += 2
            continue
        if a in ("-m", "-c"):
            return []
        if a.startswith("-") and a != "-":
            i += 1
            continue
        return [a]
    return []

def check_interpreter(name, words):
    args = words[1:]
    for n, a in enumerate(args):
        if a in ("-c", "-e", "-E") and n + 1 < len(args):
            check_text(args[n + 1], "inline " + name + " code")
    trusting = False
    if name in ("bash", "sh"):
        walk = shell_walk(args)
        if syntax_check(walk):
            return
        if walk[3] or walk[0] is None:
            scripts = [a for a in args if not a.startswith(("-", "+"))]
        else:
            scripts = [walk[0]]
        for n, a in enumerate(args):
            if a in ("--rcfile", "--init-file") and n + 1 < len(args):
                scripts.append(args[n + 1])
            elif a.startswith(("--rcfile=", "--init-file=")):
                scripts.append(a.split("=", 1)[1])
        trusting = True
    elif name in ("python", "python3"):
        scripts = python_scripts(args)
    elif name in INTERPRETERS:
        scripts = [a for a in args if not a.startswith("-")]
    elif words[0].startswith("./"):
        scripts = [words[0]]
        trusting = True
    else:
        return
    for script in scripts:
        if trusting and trusted(script):
            continue
        body = read_script(script)
        if body is not None:
            check_text(body, script)

def git_dir(root, flag):
    try:
        r = subprocess.run(["git", "-C", root, "rev-parse", flag],
                           capture_output=True, text=True, timeout=5)
    except Exception:
        return None
    out = r.stdout.strip()
    if r.returncode != 0 or not out:
        return None
    return os.path.realpath(os.path.join(root, out))

def parent_write_deny(tok, root):
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - shell write to " + tok + " inside " + root + ": "
        "a lane agent writes only inside its own child worktree; the parent is merged into,\n"
        "never written by, a lane.\n")
    sys.exit(2)

def check_parent_scope(tok):
    if not tok or "$" in tok or tok[0] == "~":
        return
    if tok[0] == "/":
        resolved = posixpath.normpath(tok)
    elif vcwd is not None:
        resolved = posixpath.normpath(vcwd + "/" + tok)
    else:
        return
    cur = resolved
    while True:
        if os.path.isfile(cur + "/.artifacts/progress-log.md"):
            break
        up = posixpath.dirname(cur)
        if up == cur:
            return
        cur = up
    gd = git_dir(cur, "--git-dir")
    common = git_dir(cur, "--git-common-dir")
    if gd is None or common is None or gd == common:
        return
    if resolved.startswith(cur.rstrip("/") + "/.artifacts/"):
        return
    parent_write_deny(resolved, cur)

def check(tok, parent_scope=True):
    if is_plog(tok):
        plog_deny(tok)
    if is_target(tok):
        write_deny(tok)
    if vcwd is not None and tok and tok[0] not in "/~$":
        joined = posixpath.normpath(vcwd + "/" + tok)
        if is_plog(joined):
            plog_deny(tok, joined)
        if is_target(joined):
            write_deny(tok, joined)
    if lane_agent and parent_scope:
        check_parent_scope(tok)

def cd_target(args):
    ops = [a for a in args if a == "-" or not a.startswith("-")]
    if not ops or ops[0] in ("-", "~") or ops[0].startswith("~"):
        return None
    op = ops[0]
    if op.startswith("/"):
        return posixpath.normpath(op)
    if vcwd is None:
        return None
    return posixpath.normpath(vcwd + "/" + op)

def bind_deny():
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - lane-bind.sh called from a subagent.\n\n"
        "Only the main session / orchestrator records lane bindings (lane-bind.sh is run\n"
        "by lane-bind-on-launch.sh or by the orchestrator). A builder cannot bind itself.\n")
    sys.exit(2)

for body in heredoc_texts:
    check_text(body, "heredoc body")

if mv_paths is not None and lane_agent:
    try:
        for p in mv_paths:
            check_parent_scope(p)
    except Exception:
        sys.stderr.write("lane-artifact-shell-guard: BLOCKED - the recorder move could not be checked.\n")
        sys.exit(2)

segments, current = [], []
for tok in tokens:
    if tok in SEPARATORS:
        segments.append(current)
        segments.append(tok if tok in ("(", ")") else None)
        current = []
    else:
        current.append(tok)
segments.append(current)

cwd_stack = []
for seg in segments:
    if seg is None:
        continue
    if seg == "(":
        cwd_stack.append(vcwd)
        continue
    if seg == ")":
        if cwd_stack:
            vcwd = cwd_stack.pop()
        continue
    words, i = [], 0
    while i < len(seg):
        tok = seg[i]
        if tok in REDIRECTS or tok == "<&":
            if tok in (">&", "<&") and i + 1 < len(seg) and re.match(r"^([0-9]+-?|-)$", seg[i + 1]):
                i += 2
                continue
            if tok != "<&" and i + 1 < len(seg):
                check(seg[i + 1])
            i += 2
            continue
        if tok.isdigit() and i + 1 < len(seg) and seg[i + 1] in REDIRECTS | {"<&"}:
            i += 1
            continue
        words.append(tok)
        i += 1
    while words and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]) or words[0] in WRAPPERS):
        words.pop(0)
    if not words:
        continue
    name = os.path.basename(words[0])
    args = words[1:]
    check_interpreter(name, words)
    if name in ("bash", "sh") and args:
        script = [a for a in args if not a.startswith("-")]
        if script and os.path.basename(script[0]) == "lane-bind.sh" and is_subagent:
            bind_deny()
    if name == "lane-bind.sh" and is_subagent:
        bind_deny()
    if name in ("cd", "pushd"):
        vcwd = cd_target(args)
        continue
    if name == "popd":
        vcwd = None
        continue
    operands = [a for a in args if not a.startswith("-")]
    if name == "tee":
        for a in operands:
            check(a)
    elif name in COPIERS:
        if operands:
            check(operands[-1])
    elif name == "sed":
        if any(a == "--in-place" or a.startswith("--in-place=") or re.match(r"^-[A-Za-z]*i", a) for a in args):
            has_script_opt = any(re.match(r"^(-[A-Za-z]*[ef]|--expression|--file)", a) for a in args)
            for n, a in enumerate(operands):
                check(a, parent_scope=has_script_opt or n > 0)
    elif name == "perl":
        if any(re.match(r"^-[A-Za-z]*i", a) for a in args):
            for a in operands:
                check(a)
    elif name == "truncate":
        for a in operands:
            check(a)
    elif name == "dd":
        for a in args:
            if a.startswith("of="):
                check(a[3:])
sys.exit(0)
'
rc=$?
[ "$rc" = 2 ] && exit 2
exit 0
