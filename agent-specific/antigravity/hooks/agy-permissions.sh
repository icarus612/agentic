#!/usr/bin/env bash
set -uo pipefail

if ! command -v python3 >/dev/null 2>&1; then
  echo '{"decision": "ask", "reason": "python3 not installed"}'
  exit 0
fi

IFS= read -r -d '' PY_DECIDE <<'PY'
import fnmatch
import glob
import json
import os
import re
import sys

MAXD = 8
MAXLEN = 200000
ASSIGN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=")
SUBST = re.compile(r"\\.|\$\(|`", re.S)
KEYWORDS = {"{", "}", "!", "if", "then", "else", "elif", "fi", "while", "until", "do", "done"}
SHELLS = {"bash", "sh", "zsh", "dash"}
WRAPPERS = {
    "env": {"-u", "-C", "-S", "--unset", "--chdir", "--split-string"},
    "command": set(),
    "timeout": {"-s", "-k", "--signal", "--kill-after"},
    "nohup": set(),
    "time": set(),
    "nice": {"-n", "--adjustment"},
    "exec": {"-a"},
    "sudo": {"-u", "-g", "-C", "-h", "-p", "-r", "-t", "-U", "-D", "-R", "-T"},
}
GIT_VALUED = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env", "--super-prefix", "--attr-source"}

DENY_PREFIX = (
    "git clean -f", "git clean -fd", "git push --force", "git push --force-with-lease",
    "git push -f", "git branch --delete --force", "git config", "git remote",
    "git tag -d", "git tag --delete", "git rebase --abort", "git reflog expire",
    "git gc --prune", "git filter-branch", "git reset --mixed HEAD~",
    "git reset --soft HEAD~", "git submodule deinit", "git rm --cached",
    "git update-ref -d", "sed -i", "sed --in-place", "awk -i", "awk --in-place",
)
FIVE = ("rm", "mv", "cp", "mkdir", "touch")
ASK_PREFIX = (
    "git push",
    "git worktree remove", "git branch -D", "git send-pack", "git http-push",
)
PUSHERS = ("push", "send-pack", "http-push")
PUSH_SUB = ("subtree", "lfs")
RUNNERS = {"guard-run.sh", "agy-hook-adapter.sh"}
HELPERS = {
    "workflow-setup.sh", "resolve-config.sh", "resolve-type.sh", "resolve-anchor.sh",
    "resolve-scratch.sh", "plan-lifecycle.sh", "progress-log.sh", "report-verdict.sh",
    "validate-report.sh", "verify-scope.sh", "verify-run-scope.sh", "check-diff-hygiene.sh",
    "mark-syllabus.sh", "mark-spec.sh", "base-race-check.sh", "lane-bind.sh",
    "agy-agent-register.sh", "confirm-check.sh",
}
EXEC_CMDS = {"xargs", "find", "fd", "fdfind"}
NONLITERAL = re.compile(r"[$`{}*?\[\\]")
ALLOW_WORDS = (
    "locate", "fd", "xargs", "less", "more", "bat", "pnpm", "grep", "git", "ls", "cat",
    "find", "echo", "head", "tail", "wc", "which", "file", "stat", "tree", "du", "df",
    "sort", "uniq", "cut", "diff", "realpath", "dirname", "basename", "printenv", "rg",
    "sed", "awk", "cd", "pushd", "popd", "jq", "date",
)
HOME = os.environ.get("HOME") or os.path.expanduser("~")
HOOK_RE = re.compile(
    r"(?:~|" + re.escape(HOME) + r")/\.gemini/config/hooks/([A-Za-z0-9][A-Za-z0-9._-]*)"
    r"(?: (?:[A-Za-z0-9._/=:,@%+-]+|'[^']*'|\"[^\"$`\\]*\"))*"
)
QUOTED = re.compile(r"'[^']*'|\"[^\"]*\"")
ALLOW_PREFIX = (
    HOME + "/.gemini/config/hooks/", "~/.gemini/config/hooks/",
    HOME + "/.claude/hooks/", "~/.claude/hooks/",
    "pwd", "docker ps", "kubectl get", "go test", "godot4 --headless",
    "python3 -m pytest", "node_modules/.bin/",
    "gh pr view", "gh pr diff", "gh pr list", "gh pr checks", "gh pr status",
    "gh issue view", "gh issue list", "gh run view", "gh run list", "gh repo view",
    "gh search", "gh auth status",
)
GODOT_RAW = "GODOT_BIN=godot4 libs/scripts/run_tests.sh"
WORKTREE_GLOBS = (
    glob.escape(HOME) + "/repos/*/.worktrees/*",
    glob.escape(HOME) + "/repos/*/.workflows/*",
)

DENY, ASK, ALLOW = 2, 1, 0


class Bail(Exception):
    pass


def base(w):
    return w.rsplit("/", 1)[-1]


def skip_paren(s, i):
    n = len(s)
    st = ["c"]
    while i < n:
        ch = s[i]
        top = st[-1]
        if ch == "\\":
            i += 2
            continue
        if top == "d":
            if ch == '"':
                st.pop()
            elif ch == "$" and s.startswith("(", i + 1):
                st.append("c")
                i += 1
            elif ch == "`":
                st.append("b")
        elif top == "b":
            if ch == "`":
                st.pop()
        elif ch == "'":
            j = s.find("'", i + 1)
            if j < 0:
                return n
            i = j
        elif ch == '"':
            st.append("d")
        elif ch == "`":
            st.append("b")
        elif ch == "(":
            st.append("c")
        elif ch == ")":
            st.pop()
            if not st:
                return i
        i += 1
    return n


def find_bt(s, i):
    n = len(s)
    while i < n:
        if s[i] == "\\":
            i += 2
        elif s[i] == "`":
            return i
        else:
            i += 1
    return n


def skip_opts(toks, j, valued):
    n = len(toks)
    while j < n:
        t = toks[j]
        if t == "--":
            return j + 1
        if len(t) < 2 or t[0] != "-":
            return j
        j += 2 if t in valued else 1
    return j


def skip_wrapper(w, toks, j):
    n = len(toks)
    valued = WRAPPERS[w]
    if w in ("env", "sudo"):
        while j < n:
            j = skip_opts(toks, j, valued)
            if j < n and ASSIGN.match(toks[j]):
                j += 1
                continue
            break
        return j
    j = skip_opts(toks, j, valued)
    if w == "timeout" and j < n:
        j += 1
    return j


def shell_string(toks, j):
    n = len(toks)
    while j < n:
        t = toks[j]
        if t in ("-o", "-O", "+o", "+O", "--rcfile", "--init-file"):
            j += 2
        elif len(t) > 1 and t[0] == "-" and t[1] != "-" and "c" in t:
            return toks[j + 1] if j + 1 < n else None
        elif len(t) > 1 and t[0] in "-+":
            j += 1
        else:
            return None
    return None


def norm_git(words):
    j, n = 1, len(words)
    while j < n:
        t = words[j]
        if t in GIT_VALUED:
            j += 2
        elif t.startswith("-"):
            j += 1
        else:
            break
    odd = any("alias." in t for t in words[1:j])
    if j < n and NONLITERAL.search(words[j]):
        odd = True
    return ["git"] + words[j:], odd


def env_split(toks, start, end):
    for t in toks[start:end]:
        if t.startswith("--split-string"):
            return True
        if t.startswith("-") and not t.startswith("--") and "S" in t:
            return True
    return False


def strict_shell(toks, i):
    return i + 3 == len(toks) and toks[i + 1] in ("-c", "-lc")


def mk(words, raw, stripped, subs, ask):
    return {"words": words, "raw": raw, "stripped": stripped, "subs": subs, "ask": ask, "sep": None}


def make_stmt(toks, subs, group, depth):
    raw = " ".join(toks)
    if group:
        return mk([], raw, False, subs, False)
    stripped = False
    odd = False
    n = len(toks)
    i = 0
    while i < n:
        t = toks[i]
        if t in KEYWORDS:
            i += 1
            continue
        if ASSIGN.match(t):
            stripped = True
            i += 1
            continue
        w = base(t)
        if w in WRAPPERS:
            stripped = True
            e = skip_wrapper(w, toks, i + 1)
            if w == "env" and env_split(toks, i + 1, e):
                odd = True
            i = e
            continue
        if w in SHELLS:
            s = shell_string(toks, i + 1)
            if s is not None:
                subs.append(analyze(s, depth + 1))
                return mk([], raw, stripped, subs, stripped or odd or not strict_shell(toks, i))
            return mk([], raw, stripped, subs, True)
        if w == "eval":
            subs.append(analyze(" ".join(toks[i + 1:]), depth + 1))
            return mk([], raw, stripped, subs, True)
        break
    words = toks[i:]
    if words and base(words[0]) == "git":
        words, gitodd = norm_git(words)
        odd = odd or gitodd
    if not words and stripped:
        odd = True
    return mk(words, raw, stripped, subs, odd)


def analyze(cmd, depth):
    if depth > MAXD:
        raise Bail("nesting deeper than 8")
    stmts, toks, cur, subs, pend = [], [], [], [], []
    have = False
    group = False
    q = None
    n = len(cmd)

    def flush_word():
        nonlocal have
        if have:
            toks.append("".join(cur))
            cur.clear()
            have = False

    def flush_seg():
        nonlocal group
        flush_word()
        if toks or subs or group:
            stmts.append(make_stmt(list(toks), list(subs), group, depth))
        toks.clear()
        subs.clear()
        group = False

    def set_sep(s):
        flush_seg()
        if stmts and stmts[-1]["sep"] is None:
            stmts[-1]["sep"] = s

    def scan_subst(body, target):
        k = 0
        while True:
            m = SUBST.search(body, k)
            if not m:
                return
            if m.group() == "$(":
                e = skip_paren(body, m.end())
                if e >= len(body):
                    raise Bail("unterminated substitution")
                target.append(analyze(body[m.end():e], depth + 1))
                k = e + 1
            elif m.group() == "`":
                e = find_bt(body, m.end())
                if e >= len(body):
                    raise Bail("unterminated backtick")
                target.append(analyze(body[m.end():e].replace("\\`", "`"), depth + 1))
                k = e + 1
            else:
                k = m.end()

    def subst(start, backtick):
        if backtick:
            e = find_bt(cmd, start)
            body = cmd[start:e].replace("\\`", "`")
        else:
            e = skip_paren(cmd, start)
            body = cmd[start:e]
        if e >= n:
            raise Bail("unterminated substitution")
        subs.append(analyze(body, depth + 1))
        return e + 1

    def arith(i):
        e = skip_paren(cmd, i + 2)
        if e >= n:
            raise Bail("unterminated arithmetic")
        scan_subst(cmd[i + 2:e], subs)
        return e + 1

    def heredoc_bodies(pos):
        for delim, quoted, strip in pend:
            body_start = pos
            body_end = n
            while pos < n:
                line_start = pos
                e = cmd.find("\n", pos)
                if e < 0:
                    e = n
                pos = min(e + 1, n)
                line = cmd[line_start:e]
                if (line.lstrip("\t") if strip else line) == delim:
                    body_end = line_start
                    break
            if not quoted:
                found = []
                scan_subst(cmd[body_start:body_end], found)
                for sub in found:
                    node = mk([], "", False, [sub], False)
                    node["sep"] = "\n"
                    stmts.append(node)
        pend.clear()
        return pos

    def at_command_start():
        return not have and all(t in KEYWORDS for t in toks)

    i = 0
    while i < n:
        c = cmd[i]
        if q == "'":
            j = cmd.find("'", i)
            if j < 0:
                raise Bail("unbalanced quote")
            cur.append(cmd[i:j])
            i = j + 1
            q = None
            continue
        if q == '"':
            if c == '"':
                q = None
            elif c == "\\" and i + 1 < n and cmd[i + 1] in '"\\$`':
                i += 1
                cur.append(cmd[i])
            elif c == "$" and cmd.startswith("((", i + 1):
                i = arith(i)
                cur.append("$")
                continue
            elif c == "$" and cmd.startswith("(", i + 1):
                i = subst(i + 2, False)
                cur.append("$")
                continue
            elif c == "`":
                i = subst(i + 1, True)
                cur.append("$")
                continue
            else:
                cur.append(c)
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            i += 1
            if cmd[i] != "\n":
                cur.append(cmd[i])
                have = True
        elif c in "'\"":
            q = c
            have = True
        elif c == "$" and cmd.startswith("((", i + 1):
            i = arith(i)
            cur.append("$")
            have = True
            continue
        elif c == "$" and cmd.startswith("(", i + 1):
            i = subst(i + 2, False)
            cur.append("$")
            have = True
            continue
        elif c in "<>" and cmd.startswith("(", i + 1):
            i = subst(i + 2, False)
            cur.append("$")
            have = True
            continue
        elif c == "`":
            i = subst(i + 1, True)
            cur.append("$")
            have = True
            continue
        elif c == "<" and cmd.startswith("<<", i) and not cmd.startswith("<<<", i):
            flush_word()
            j = i + 2
            strip = j < n and cmd[j] == "-"
            if strip:
                j += 1
            while j < n and cmd[j] in " \t":
                j += 1
            d, quoted = [], False
            while j < n and cmd[j] not in " \t\r\n;&|()<>":
                ch = cmd[j]
                if ch in "'\"":
                    k = cmd.find(ch, j + 1)
                    if k < 0:
                        raise Bail("unbalanced quote")
                    quoted = True
                    d.append(cmd[j + 1:k])
                    j = k + 1
                elif ch == "\\" and j + 1 < n:
                    quoted = True
                    d.append(cmd[j + 1])
                    j += 2
                else:
                    d.append(ch)
                    j += 1
            pend.append(("".join(d), quoted, strip))
            i = j
            continue
        elif c == "#" and not have:
            e = cmd.find("\n", i)
            i = n if e < 0 else e
            continue
        elif c in " \t\r":
            flush_word()
        elif c == "\n":
            set_sep("\n")
            if pend:
                i = heredoc_bodies(i + 1)
                continue
        elif c == ";":
            set_sep(";")
        elif c in "&|":
            nxt = cmd[i + 1] if i + 1 < n else ""
            prev = cmd[i - 1] if i > 0 else ""
            if nxt == c:
                i += 1
                set_sep(c * 2)
            elif c == "&" and (prev in "<>" and prev != "" or nxt == ">"):
                cur.append(c)
                have = True
            elif c == "|" and prev == ">":
                cur.append(c)
                have = True
            else:
                if c == "|" and nxt == "&":
                    i += 1
                set_sep(c)
        elif c == "(" and at_command_start():
            e = skip_paren(cmd, i + 1)
            if e >= n:
                raise Bail("unterminated group")
            subs.append(analyze(cmd[i + 1:e], depth + 1))
            group = True
            i = e + 1
            continue
        elif c == ")":
            set_sep(";")
        else:
            cur.append(c)
            have = True
        i += 1
    if q is not None:
        raise Bail("unbalanced quote")
    flush_seg()
    return stmts


def qual(path):
    if not path:
        return False
    return any(fnmatch.fnmatchcase(path, g) for g in WORKTREE_GLOBS)


def resolve_cd(words, cur):
    args = words[1:]
    if not args:
        return HOME if words[0] == "cd" else None
    if len(args) > 1:
        return None
    t = args[0]
    if t.startswith("-") or any(ch in t for ch in "$`*?["):
        return None
    if t == "~":
        return HOME
    if t.startswith("~/"):
        return os.path.normpath(HOME + t[1:])
    if t.startswith("~"):
        return None
    if t.startswith("/"):
        return os.path.normpath(t)
    if cur is None:
        return None
    return os.path.normpath(os.path.join(cur, t))


def push_args(w):
    if not w:
        return None
    if w[0] in PUSHERS:
        return w[1:]
    if w[0] in PUSH_SUB and len(w) > 1 and w[1] == "push":
        return w[2:]
    return None


def force_push(args):
    for t in args:
        if t in ("--force", "--mirror", "--force-with-lease", "--force-if-includes"):
            return True
        if t.startswith(("--force=", "--force-with-lease=", "--force-if-includes=")):
            return True
        if t.startswith("+"):
            return True
        if t.startswith("-") and not t.startswith("--") and "f" in t:
            return True
    return False


def date_sets(args):
    for t in args:
        if t == "--":
            return False
        if t.startswith("--"):
            name = t.split("=", 1)[0]
            if len(name) >= 3 and "--set".startswith(name):
                return True
        elif t.startswith("-") and "s" in t:
            return True
    return False


def judge(st, cur):
    words = st["words"]
    text = " ".join(words)
    first = words[0]
    if text.startswith(DENY_PREFIX):
        return DENY, "Command blocked by agy-permissions deny list"
    if base(first) in RUNNERS:
        return ASK, ""
    pargs = push_args(words[1:]) if first == "git" else None
    if pargs is not None:
        if force_push(pargs):
            return DENY, "force-push in any form is blocked by agy-permissions"
        return ASK, ""
    if first in FIVE and not st["stripped"] and qual(cur):
        if (
            " /" not in text
            and "~/" not in text
            and "../" not in text
            and not any(
                w.startswith("~") or "$" in w or "`" in w or ">" in w or "<" in w
                for w in words
            )
        ):
            return ALLOW, ""
    if text.startswith(ASK_PREFIX):
        return ASK, ""
    if base(first) in EXEC_CMDS:
        flat = [p for t in words[1:] for p in t.split()]
        for k, t in enumerate(flat):
            if base(t) != "git":
                continue
            for m in range(k + 1, len(flat)):
                hit = push_args(flat[m:])
                if hit is not None:
                    if force_push([a for a in hit if a != "+"]):
                        return DENY, "force-push in any form is blocked by agy-permissions"
                    return ASK, ""
    if first == "date" and date_sets(words[1:]):
        return ASK, ""
    if st["raw"].startswith(GODOT_RAW):
        return ALLOW, ""
    if (
        any(text == w or text.startswith(w + " ") for w in ALLOW_WORDS)
        or text.startswith(ALLOW_PREFIX)
        or text == "godot4 --version"
    ):
        return (ASK if st["stripped"] else ALLOW), ""
    return ASK, ""


def run(stmts, cur, verdict):
    chain_old = None
    chain = False
    prev_sep = None
    prev_cd = False
    for st in stmts:
        for sub in st["subs"]:
            run(sub, cur, verdict)
        words = st["words"]
        if st["ask"]:
            verdict.add(ASK, "")
        if words:
            level, reason = judge(st, cur)
            verdict.add(level, reason)
        is_cd = False
        if words and not st["stripped"] and words[0] in ("cd", "pushd", "popd"):
            target = resolve_cd(words, cur) if words[0] != "popd" else None
            own_ok = st["sep"] in ("&&", ";", "\n", None)
            start_ok = prev_sep in (None, ";", "\n") or (prev_sep == "&&" and prev_cd)
            if target is not None and own_ok and start_ok:
                if not chain:
                    chain_old = cur
                    chain = True
                cur = target
                is_cd = True
            else:
                cur = None
                chain = False
        if chain and st["sep"] not in ("&&", "|"):
            if qual(chain_old) != qual(cur):
                cur = None
            chain = False
        prev_sep = st["sep"]
        prev_cd = is_cd


class Verdict:
    def __init__(self):
        self.level = ALLOW
        self.reason = ""

    def add(self, level, reason):
        if level > self.level or (level == self.level == DENY and not self.reason):
            self.level = level
            self.reason = reason


def dig(data, *path):
    for key in path:
        if not isinstance(data, dict):
            return None
        data = data.get(key)
    return data


def first_str(data, paths):
    for path in paths:
        v = dig(data, *path)
        if isinstance(v, str) and v != "":
            return v
    return ""


def bypass_state(data):
    state = "off"
    for path in (("toolCall", "args"), ("toolCall", "arguments"), ("tool_arguments",)):
        a = dig(data, *path)
        if not isinstance(a, dict) or "BypassSandbox" not in a:
            continue
        v = a["BypassSandbox"]
        if isinstance(v, str):
            v = v.strip().lower()
            v = True if v == "true" else False if v == "false" else None
        if v is True:
            return "on"
        if v is not False:
            state = "odd"
    return state


def plain_hook_script(cmd):
    hooks = HOME + "/.gemini/config/hooks"
    m = HOOK_RE.fullmatch(cmd.strip())
    if not m or m.group(1) not in HELPERS or re.search(r"(^|[/ ])\.\.(/| |$)", QUOTED.sub("", cmd)):
        return False
    script = hooks + "/" + m.group(1)
    return os.path.dirname(os.path.realpath(script)) == os.path.realpath(hooks)


def decide():
    raw = sys.stdin.buffer.read().decode("utf-8", "replace")
    try:
        data = json.loads(raw)
    except ValueError:
        return {"decision": "ask", "reason": "input is not valid JSON"}
    if not isinstance(data, dict):
        return {"decision": "ask", "reason": "input is not a JSON object"}
    tool = first_str(data, [("toolCall", "name"), ("tool_name",)])
    if tool not in ("run_command", "default_api:run_command"):
        return {"decision": "allow"}
    cmd = first_str(
        data,
        [
            ("toolCall", "args", "CommandLine"),
            ("toolCall", "arguments", "CommandLine"),
            ("tool_arguments", "CommandLine"),
        ],
    )
    cwd = first_str(
        data,
        [
            ("cwd",),
            ("toolCall", "args", "Cwd"),
            ("toolCall", "arguments", "Cwd"),
            ("tool_arguments", "Cwd"),
        ],
    )
    if not cmd.strip():
        return {"decision": "ask", "reason": "empty command"}
    if len(cmd) > MAXLEN:
        return {"decision": "ask", "reason": "command too long to analyse"}
    cmd = cmd.replace("\x00", " ")
    start = os.path.normpath(cwd) if cwd.startswith("/") else None
    stmts = analyze(cmd, 0)
    if not stmts:
        return {"decision": "ask", "reason": "no command found"}
    verdict = Verdict()
    run(stmts, start, verdict)
    bypass = bypass_state(data)
    if bypass != "off" and verdict.level != DENY:
        solo = len(stmts) == 1 and not stmts[0]["subs"] and not stmts[0]["ask"]
        if bypass == "odd" or verdict.level != ALLOW or not solo or not plain_hook_script(cmd):
            return {"decision": "ask", "reason": "BypassSandbox is only for one installed hook script"}
    if verdict.level == DENY:
        return {"decision": "deny", "reason": verdict.reason}
    if verdict.level == ASK:
        return {"decision": "ask"}
    return {"decision": "allow"}


try:
    out = decide()
except Bail as exc:
    out = {"decision": "ask", "reason": "cannot analyse command: " + str(exc)}
except BaseException as exc:
    out = {"decision": "ask", "reason": "analysis failed: " + type(exc).__name__}
sys.stdout.write(json.dumps(out, ensure_ascii=True) + "\n")
PY

exec python3 -I -c "$PY_DECIDE"
