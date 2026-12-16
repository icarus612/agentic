#!/usr/bin/env bash
# Denies non-read-only commands naming the confirmation record, shell writes to lane artifacts and to a run's .artifacts/progress-log.md (every caller), and subagent lane-bind.sh calls, and lane agents (builder/coder/contract-tester) writing into a linked parent worktree outside its .artifacts/; python/perl/node/ruby/bash/sh -c/-e text, heredoc bodies and script files are scanned for those artifact paths.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import json, os, posixpath, re, shlex, subprocess, sys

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

def read_only(text):
    if re.search(r"\$\(|`|\beval\b", text):
        return False
    try:
        lx = shlex.shlex(text.replace("\n", " ; "), posix=True, punctuation_chars=True)
        lx.whitespace_split = True
        lx.commenters = ""
        toks = list(lx)
    except Exception:
        return False
    if any(t in RO_REDIRECTS or t == "-c" for t in toks):
        return False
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
        if name != "git":
            return False
        rest, i = words[1:], 0
        while i < len(rest) and rest[i].startswith("-"):
            i += 2 if rest[i] == "-C" else 1
        if i >= len(rest) or rest[i] not in RO_GIT:
            return False
    return True

SAFE_PATH = re.compile(r"^[A-Za-z0-9_./-]+$")
BWRAP_FIXED = ("bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run "
               "--setenv TMPDIR /tmp --unshare-all --die-with-parent --new-session bash")
RECORDER = "hooks/confirm-record.sh"

def clean_path(p):
    return bool(p) and SAFE_PATH.match(p) is not None and ".." not in p and not p.startswith("-")

def toplevel(path):
    try:
        r = subprocess.run(["git", "-C", path, "rev-parse", "--show-toplevel"],
                           capture_output=True, text=True, timeout=5)
    except Exception:
        return None
    out = r.stdout.strip()
    if r.returncode != 0 or not out:
        return None
    return os.path.realpath(out)

def within(path, root):
    return path == root or path.startswith(root.rstrip("/") + "/")

def forbidden_part(path):
    return any(c in (".artifacts", "confirmations") for c in path.split("/"))

def exact_git_mv(text):
    if "\n" in text or text != text.strip() or "  " in text:
        return None
    words = text.split(" ")
    if len(words) == 4 and words[:2] == ["git", "mv"]:
        folder, src, dst = None, words[2], words[3]
    elif len(words) == 6 and words[0] == "git" and words[1] == "-C" and words[3] == "mv":
        folder, src, dst = words[2], words[4], words[5]
    else:
        return None
    if not all(clean_path(p) for p in (src, dst) + ((folder,) if folder else ())):
        return None
    base = vcwd
    if folder:
        base = folder if folder[0] == "/" else (posixpath.join(vcwd, folder) if vcwd else None)
    if base is None or base[0] != "/":
        return None
    src_abs = posixpath.normpath(src if src[0] == "/" else posixpath.join(base, src))
    dst_abs = posixpath.normpath(dst if dst[0] == "/" else posixpath.join(base, dst))
    base = posixpath.normpath(base)
    if src_abs == dst_abs:
        return None
    for p in (src_abs, dst_abs):
        if not p.endswith("/" + RECORDER) or forbidden_part(p):
            return None
    if os.path.realpath(src_abs) != src_abs or os.path.realpath(posixpath.dirname(dst_abs)) != posixpath.dirname(dst_abs):
        return None
    if os.path.lexists(dst_abs) or os.path.islink(src_abs) or not os.path.isfile(src_abs):
        return None
    if not os.path.isdir(posixpath.dirname(dst_abs)):
        return None
    top = toplevel(posixpath.dirname(src_abs))
    if top is None or toplevel(posixpath.dirname(dst_abs)) != top or toplevel(base) != top:
        return None
    if not (within(src_abs, top) and within(dst_abs, top) and within(base, top)):
        return None
    home = os.path.realpath(os.path.expanduser("~"))
    for p in (src_abs, dst_abs, base):
        if within(p, home + "/.claude") or within(p, home + "/.gemini"):
            return None
    try:
        r = subprocess.run(["git", "-C", top, "ls-files", "--error-unmatch", "--", posixpath.relpath(src_abs, top)],
                           capture_output=True, text=True, timeout=5)
    except Exception:
        return None
    if r.returncode != 0:
        return None
    return (src_abs, dst_abs)

def exact_ro_test(text):
    prefix = BWRAP_FIXED + " "
    if "\n" in text or not text.startswith(prefix):
        return False
    path = text[len(prefix):]
    if not clean_path(path) or path[0] != "/" or not path.endswith(".test.sh"):
        return False
    if posixpath.normpath(path) != path or os.path.realpath(path) != path or not os.path.isfile(path):
        return False
    tests_dir = posixpath.dirname(path)
    if posixpath.basename(tests_dir) != "tests":
        return False
    top = toplevel(tests_dir)
    return top is not None and top == posixpath.dirname(tests_dir)

mv_paths = exact_git_mv(cmd)
ro_test_ok = exact_ro_test(cmd)

if re.search(r"\bconfirmations\b|confirm-record", cmd) and mv_paths is None and not read_only(cmd):
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - the command names the confirmation record "
        "(confirmations / confirm-record).\n\n"
        "A confirmation record is created only by AskUserQuestion, through the PostToolUse recorder; "
        "no agent writes or runs it from the shell.\n"
        "Only read-only commands may mention it: cat head tail less wc ls stat file grep egrep fgrep rg "
        "ugrep diff cmp sha256sum, and git add/commit/diff/log/show/status/blame/grep/ls-files/rev-parse "
        "(no redirects, no $(...), backticks, eval or -c).\n")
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

def check_interpreter(name, words):
    args = words[1:]
    for n, a in enumerate(args):
        if a in ("-c", "-e", "-E") and n + 1 < len(args):
            check_text(args[n + 1], "inline " + name + " code")
    if name in INTERPRETERS:
        script = next((a for a in args if not a.startswith("-")), None)
    elif words[0].startswith("./"):
        script = words[0]
    else:
        return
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
    for p in mv_paths:
        check_parent_scope(p)

BWRAP_INNER_WRITERS = COPIERS | {"tee", "truncate"}

def unreadable_deny(script):
    sys.stderr.write(
        "lane-artifact-shell-guard: BLOCKED - bwrap runs a script this guard cannot read: " + script + "\n\n"
        "Only the exact read-only test command is allowed unread; any other bwrap command must name a\n"
        "script the guard can open and scan.\n")
    sys.exit(2)

def check_bwrap_inner(args):
    for j, a in enumerate(args):
        inner = os.path.basename(a)
        rest = args[j:]
        if inner == "lane-bind.sh" and is_subagent:
            bind_deny()
        if inner in INTERPRETERS or a.startswith("./"):
            check_interpreter(inner, rest)
            if inner in INTERPRETERS and not any(x in ("-c", "-e", "-E") for x in rest[1:]):
                script = next((x for x in rest[1:] if not x.startswith("-")), None)
                if script is not None and read_script(script) is None:
                    unreadable_deny(script)
        if inner in BWRAP_INNER_WRITERS:
            for o in rest[1:]:
                if not o.startswith("-"):
                    check(o)
        if inner in ("sed", "perl") and any(
                re.match(r"^-[A-Za-z]*i", x) or x.startswith("--in-place") for x in rest[1:]):
            for o in rest[1:]:
                if not o.startswith("-"):
                    check(o)
        if inner == "dd":
            for x in rest[1:]:
                if x.startswith("of="):
                    check(x[3:])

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
    if name == "bwrap" and not ro_test_ok:
        check_bwrap_inner(args)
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
