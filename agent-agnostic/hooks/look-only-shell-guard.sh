#!/usr/bin/env bash
# PreToolUse hook on Bash: in a look-only run, allows only read-only commands; in every session, a command naming the run record store must be read-only.
set -uo pipefail

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$hookdir/dae-run-detect.sh"

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0

sid=$(printf '%s' "$input" | grep -oE '"session_id"[[:space:]]*:[[:space:]]*"[^"]*"' \
  | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')
record=$(dae_run_read "$sid" 2>/dev/null) || record=""
run_mode=$(printf '%s\n' "$record" | dae_run_get MODE) || run_mode=""

names_store=0
if printf '%s' "$input" | grep -oE '"command"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"' \
  | grep -qE 'dae-run($|[^-A-Za-z0-9_.])'; then
  names_store=1
fi

[ "$run_mode" = "look-only" ] || [ "$names_store" = 1 ] || exit 0
[ "$run_mode" = "look-only" ] && dae_run_touch "$sid"

rigor_up=0
if printf '%s\n' "$record" | grep -E '^RIGOR_[A-Z_]+=' | grep -qv '=low$'; then
  rigor_up=1
fi

export LO_MODE="$run_mode" LO_NAMES_STORE="$names_store" LO_RIGOR_UP="$rigor_up"
LO_TYPE=$(printf '%s\n' "$record" | dae_run_get TYPE) || LO_TYPE=""
LO_SHIP=$(printf '%s\n' "$record" | dae_run_get SHIP) || LO_SHIP=""
LO_SCRATCH=$(printf '%s\n' "$record" | dae_run_get SCRATCHDIR) || LO_SCRATCH=""
LO_WORKTREE=$(printf '%s\n' "$record" | dae_run_get WORKTREE) || LO_WORKTREE=""
LO_PLANS=""
if [ "$run_mode" = "look-only" ] && [ "$LO_SHIP" = "publish" ] && [ -n "$LO_WORKTREE" ]; then
  plans_raw=$("$hookdir/resolve-config.sh" CLAUDE_PROJECT_PLANS_DIR --default /project-plans/ --root "$LO_WORKTREE" 2>/dev/null) || plans_raw="/project-plans/"
  plans_raw=$(printf '%s' "$plans_raw" | sed -E 's/^\.?\///; s/\/+$//')
  [ -n "$plans_raw" ] || plans_raw="project-plans"
  LO_PLANS=$(realpath -m -- "$LO_WORKTREE/$plans_raw" 2>/dev/null) || LO_PLANS="$LO_WORKTREE/$plans_raw"
fi
export LO_TYPE LO_SHIP LO_SCRATCH LO_WORKTREE LO_PLANS

py=$(cat <<'PYEOF'
import json, os, posixpath, re, shlex, sys

SUB = "__SUBST__"
PUNCT_RE = re.compile(r"&>>|&>|>>|>&|>\||<>|<<<|<<|<&|<|>|&&|\|\||\|&|;;&|;;|;&|;|\||&|\(|\)")
ASSIGN = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)=")
HEREDOC = re.compile(r"<<(-?)[ \t]*(\\?)(['\"]?)([^\s'\"<>|&;()]+)\3")
SEPS = {";", "&&", "||", "|", "&", "|&", ";;", "(", ")", ";&", ";;&"}
WRITE_OPS = {">", ">>", ">|", "&>", "&>>", ">&", "<>"}
READ_OPS = {"<", "<<<", "<<", "<&"}
RO_WORDS = set("cat head tail less wc ls stat file grep egrep fgrep rg ugrep diff cmp sha256sum sort uniq cut tr basename dirname realpath readlink pwd echo printf true test [ [[ date id which".split())
NAV = {"cd", "pushd", "popd"}
DAE_SCRIPTS = {"resolve-type.sh", "resolve-config.sh", "resolve-anchor.sh", "resolve-scratch.sh"}
INTERP = {"python", "python3", "perl", "node", "ruby", "bash", "sh", "zsh", "env", "eval", "exec", "source", "."}
XARGS_VALUE_SHORT = "adEILnPs"
XARGS_VALUE_LONG = ("--arg-file", "--delimiter", "--eof", "--replace", "--max-lines", "--max-args", "--max-procs", "--max-chars", "--process-slot-var")
MKDIR_SHORT = "pv"
MKDIR_LONG = ("--parents", "--verbose")
GIT_RO = {"log", "show", "diff", "status", "rev-parse", "ls-files", "grep", "blame", "merge-base", "cat-file", "for-each-ref"}
FIND_BAD = {"-exec", "-execdir", "-ok", "-okdir", "-delete", "-fprint", "-fprint0", "-fprintf", "-fls"}
BIN_DIRS = ("/usr/bin/", "/bin/", "/usr/local/bin/")
BAD_ENV_PREFIX = ("GIT_", "LD_", "LESS", "PYTHON", "NODE", "PERL", "RUBY", "BASH_", "XDG_")
BAD_ENV = {"PATH", "IFS", "PAGER", "EDITOR", "VISUAL", "ENV", "SHELL", "HOME"}


class Deny(Exception):
    pass


class Ctx:
    def __init__(self, published, scratch, snapshot, cwd, worktree="", plans=""):
        self.published = published
        self.scratch = os.path.realpath(scratch) if scratch else ""
        self.snapshot = snapshot
        self.cwd = cwd
        self.navigates = False
        self.artifacts = os.path.realpath(posixpath.join(worktree, ".artifacts")) if published and worktree else ""
        self.plans = os.path.realpath(plans) if published and plans else ""


def balanced(text, start):
    n = len(text)
    j = start
    depth = 1
    while j < n:
        c = text[j]
        if c == "\\":
            j += 2
            continue
        if c == "'":
            k = text.find("'", j + 1)
            if k < 0:
                raise Deny("unterminated quote in a substitution")
            j = k + 1
            continue
        if c == '"':
            k = j + 1
            while k < n and text[k] != '"':
                k += 2 if text[k] == "\\" else 1
            if k >= n:
                raise Deny("unterminated quote in a substitution")
            j = k + 1
            continue
        if c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return text[start:j], j + 1
        j += 1
    raise Deny("unterminated command substitution")


def scan(text):
    n = len(text)
    i = 0
    out = []
    subs = []
    pending = []
    sq = dq = False
    while i < n:
        c = text[i]
        if sq:
            out.append(c)
            if c == "'":
                sq = False
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            out.append(text[i:i + 2])
            i += 2
            continue
        if c == "'" and not dq:
            sq = True
            out.append(c)
            i += 1
            continue
        if c == '"':
            dq = not dq
            out.append(c)
            i += 1
            continue
        if c == "$" and text.startswith("$(", i):
            body, i = balanced(text, i + 2)
            subs.append(body)
            out.append(SUB)
            continue
        if c == "`":
            j = i + 1
            while j < n and text[j] != "`":
                j += 2 if text[j] == "\\" else 1
            if j >= n:
                raise Deny("unterminated backtick substitution")
            subs.append(text[i + 1:j].replace("\\`", "`"))
            out.append(SUB)
            i = j + 1
            continue
        if not dq and c in "<>" and text.startswith("(", i + 1):
            body, i = balanced(text, i + 2)
            subs.append(body)
            out.append(SUB)
            continue
        if not dq and text.startswith("<<", i) and not text.startswith("<<<", i) and (i == 0 or text[i - 1] != "<"):
            m = HEREDOC.match(text, i)
            if m:
                pending.append((m.group(4), m.group(1) == "-", bool(m.group(2) or m.group(3))))
                out.append(" << HEREDOC ")
                i = m.end()
                continue
        if c == "\n" and not dq:
            i += 1
            for delim, strip, quoted in pending:
                body = []
                while i < n:
                    k = text.find("\n", i)
                    line = text[i:] if k < 0 else text[i:k]
                    i = n if k < 0 else k + 1
                    if (line.lstrip("\t") if strip else line) == delim:
                        break
                    body.append(line)
                if not quoted and any("$(" in b or "`" in b for b in body):
                    raise Deny("an unquoted heredoc body runs a command")
            pending = []
            out.append(" ; ")
            continue
        out.append(c)
        i += 1
    if sq or dq:
        raise Deny("unterminated quote")
    return "".join(out), subs


def inside(path, root):
    return bool(root) and (path == root or path.startswith(root.rstrip("/") + "/"))


def write_target_ok(target, ctx, is_dir):
    if "$" in target or SUB in target or any(ch in target for ch in "*?[{~`"):
        return False
    if ctx.navigates and not target.startswith("/"):
        return False
    path = target if target.startswith("/") else posixpath.join(ctx.cwd or "/", target)
    real = os.path.realpath(path)
    if inside(real, ctx.scratch) or inside(real, ctx.artifacts):
        return True
    if not ctx.plans:
        return False
    if is_dir:
        return real != ctx.plans and posixpath.dirname(real) == ctx.plans
    return real.endswith("-review.md") and posixpath.dirname(posixpath.dirname(real)) == ctx.plans


def redirect_ok(target, ctx):
    if re.fullmatch(r"[0-9]+|-", target):
        return True
    if target in ("/dev/null", "/dev/stdout", "/dev/stderr"):
        return True
    if ctx.published:
        return write_target_ok(target, ctx, False)
    if not target.startswith("/") or "$" in target or SUB in target or any(ch in target for ch in "*?[{~"):
        return False
    return inside(os.path.realpath(target), ctx.scratch)


def tokens_of(outer):
    lx = shlex.shlex(outer, posix=True, punctuation_chars=True)
    lx.whitespace_split = True
    lx.commenters = ""
    try:
        raw = list(lx)
    except ValueError as e:
        raise Deny("the command does not parse (%s)" % e)
    toks = []
    for t in raw:
        if t and all(ch in "();|&<>" for ch in t):
            toks.extend(PUNCT_RE.findall(t))
        else:
            toks.append(t)
    return toks


def segments(toks, redirs):
    segs = []
    cur = []
    dbl = False
    i = 0
    while i < len(toks):
        t = toks[i]
        if dbl and t in ("&&", "||", "(", ")"):
            cur.append(t)
        elif t in SEPS:
            segs.append(cur)
            cur = []
            dbl = False
        elif t in WRITE_OPS or t in READ_OPS:
            if cur and re.fullmatch(r"[0-9]+", cur[-1]):
                cur.pop()
            i += 1
            if i >= len(toks) or toks[i] in SEPS or toks[i] in WRITE_OPS or toks[i] in READ_OPS:
                raise Deny("a redirect has no target")
            if t in WRITE_OPS:
                redirs.append(toks[i])
        else:
            if t == "[[" and not cur:
                dbl = True
            elif t == "]]":
                dbl = False
            cur.append(t)
        i += 1
    segs.append(cur)
    return segs


def is_install_script(cmd, ctx):
    p = os.path.expanduser(cmd)
    if not p.startswith("/"):
        p = posixpath.join(ctx.cwd or "/", p)
    p = posixpath.normpath(p)
    return bool(re.search(r"/\.claude/hooks/[^/]+$", p) or re.search(r"/\.claude/skills/[^/]+/scripts/[^/]+", p))


def skip_delim(s, i, d):
    n = len(s)
    while i < n:
        if s[i] == "\\":
            i += 2
            continue
        if s[i] == d:
            return i + 1
        i += 1
    raise Deny("a sed script it cannot read with confidence")


def sed_script_ok(s):
    n = len(s)
    i = 0
    while True:
        while i < n and s[i] in " \t\n;{}":
            i += 1
        if i >= n:
            return
        for _ in range(2):
            if i < n and s[i].isdigit():
                while i < n and s[i].isdigit():
                    i += 1
                if i < n and s[i] == "~":
                    i += 1
                    while i < n and s[i].isdigit():
                        i += 1
            elif i < n and s[i] == "$":
                i += 1
            elif i < n and s[i] == "/":
                i = skip_delim(s, i + 1, "/")
                while i < n and s[i] in "IM":
                    i += 1
            elif i < n and s[i] in "+~" and i + 1 < n and s[i + 1].isdigit():
                i += 1
                while i < n and s[i].isdigit():
                    i += 1
            else:
                break
            if i < n and s[i] == ",":
                i += 1
            else:
                break
        while i < n and s[i] in " \t!":
            i += 1
        if i >= n:
            raise Deny("a sed script it cannot read with confidence")
        c = s[i]
        i += 1
        if c in "pdDqQ=nNhHgGxPlz":
            while i < n and s[i].isdigit():
                i += 1
        elif c == "s":
            if i >= n or s[i].isalnum() or s[i] in " \\\n":
                raise Deny("a sed script it cannot read with confidence")
            d = s[i]
            i = skip_delim(s, i + 1, d)
            i = skip_delim(s, i, d)
            while i < n and s[i] not in ";}\n ":
                if not (s[i] in "gpiImM" or s[i].isdigit()):
                    raise Deny("a sed 's' command with write or exec flags")
                i += 1
        elif c == "y":
            if i >= n or s[i].isalnum() or s[i] in " \\\n":
                raise Deny("a sed script it cannot read with confidence")
            d = s[i]
            i = skip_delim(s, i + 1, d)
            i = skip_delim(s, i, d)
        else:
            raise Deny("a sed command that can write or run something ('%s')" % c)


def check_sed(args):
    quiet = False
    scripts = []
    pos = []
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--":
            pos += args[i + 1:]
            break
        if a.startswith("--"):
            if a in ("--quiet", "--silent"):
                quiet = True
            elif a.startswith("--expression="):
                scripts.append(a.split("=", 1)[1])
            elif a == "--expression":
                i += 1
                if i >= len(args):
                    raise Deny("sed with a missing script")
                scripts.append(args[i])
            elif a not in ("--regexp-extended", "--null-data", "--separate", "--unbuffered", "--posix", "--sandbox", "--debug", "--binary"):
                raise Deny("sed option '%s'" % a)
        elif a.startswith("-") and len(a) > 1:
            j = 1
            while j < len(a):
                ch = a[j]
                if ch == "n":
                    quiet = True
                elif ch in "Erzsu":
                    pass
                elif ch == "e":
                    rest = a[j + 1:]
                    if rest:
                        scripts.append(rest)
                    else:
                        i += 1
                        if i >= len(args):
                            raise Deny("sed with a missing script")
                        scripts.append(args[i])
                    break
                else:
                    raise Deny("sed option '-%s' (in-place or script-file use)" % ch)
                j += 1
        else:
            pos.append(a)
        i += 1
    if not quiet:
        raise Deny("sed without -n")
    if not scripts:
        if not pos:
            raise Deny("sed with no script")
        scripts.append(pos.pop(0))
    for s in scripts:
        sed_script_ok(s)


def long_opt_hits(a, names):
    if not a.startswith("--") or a == "--":
        return False
    opt = a.split("=", 1)[0]
    return any(n.startswith(opt) for n in names)


def check_git(args, ctx):
    if ctx.published:
        return
    i = 0
    while i < len(args) and args[i].startswith("-"):
        a = args[i]
        if a == "-C":
            i += 2
        elif a in ("--no-pager", "-P", "--no-optional-locks") or a.startswith(("--git-dir=", "--work-tree=")):
            i += 1
        else:
            raise Deny("git option '%s' before the subcommand" % a)
    if i >= len(args):
        raise Deny("git with no subcommand")
    sub, rest = args[i], args[i + 1:]
    for a in rest:
        if long_opt_hits(a, ("--output", "--ext-diff", "--textconv", "--open-files-in-pager", "--exec-path")):
            raise Deny("git option '%s'" % a)
        if sub == "grep" and re.match(r"^-[A-Za-z0-9]*O", a):
            raise Deny("git grep -O")
    if sub in GIT_RO:
        return
    if sub == "worktree" and rest and rest[0] == "list":
        return
    if sub == "worktree" and ctx.snapshot and ctx.scratch:
        snap = posixpath.join(ctx.scratch, "snapshot")

        def norm(p):
            return os.path.realpath(p) if p.startswith("/") else ""
        if len(rest) == 4 and rest[:2] == ["add", "--detach"] and rest[3] == "HEAD" and norm(rest[2]) == snap:
            return
        if len(rest) == 2 and rest[0] == "remove" and norm(rest[1]) == snap:
            return
    if sub == "branch":
        flags = {"--show-current", "--list", "-a", "-r", "-v", "-vv", "--all", "--remotes", "--verbose"}
        if ("--show-current" in rest or "--list" in rest) and all(a in flags or (not a.startswith("-") and "--list" in rest) for a in rest):
            return
    if sub == "symbolic-ref":
        left = [a for a in rest if a not in ("-q", "--quiet", "--short")]
        if len(left) == 1 and not left[0].startswith("-"):
            return
    raise Deny("git %s" % sub)


def check_mkdir(args, ctx):
    for a in args:
        if a.startswith("--") and len(a) > 2:
            if a not in MKDIR_LONG:
                raise Deny("mkdir option '%s'" % a)
        elif a.startswith("-") and len(a) > 1:
            if any(ch not in MKDIR_SHORT for ch in a[1:]):
                raise Deny("mkdir option '%s'" % a)
        elif not write_target_ok(a, ctx, True):
            raise Deny("mkdir makes '%s', which is outside the run's own folders" % a)


def check_xargs(args, ctx):
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--":
            i += 1
            break
        if not a.startswith("-") or a == "-":
            break
        if a.startswith("--"):
            if long_opt_hits(a, ("--interactive", "--open-tty")):
                raise Deny("xargs option '%s'" % a)
            if a.split("=", 1)[0] in XARGS_VALUE_LONG and "=" not in a:
                i += 1
        else:
            for j, ch in enumerate(a[1:], 1):
                if ch in "po":
                    raise Deny("xargs option '-%s'" % ch)
                if ch in XARGS_VALUE_SHORT:
                    if j == len(a) - 1:
                        i += 1
                    break
        i += 1
    rest = args[i:]
    if rest:
        judge_segment(rest, ctx)


def check_find(args, ctx):
    for i, a in enumerate(args):
        if ctx.published and a in ("-exec", "-execdir"):
            inner = args[i + 1:]
            if "+" in inner:
                k = inner.index("+")
                inner, rest = inner[:k], inner[k + 1:]
            else:
                rest = []
            if not inner:
                raise Deny("find %s with no command" % a)
            judge_segment(inner, ctx)
            for b in rest:
                if b in FIND_BAD:
                    raise Deny("find %s" % b)
            return
        if a in FIND_BAD:
            raise Deny("find %s" % a)


def check_for(name, args, ctx):
    if name == "for":
        if len(args) < 2 or args[1] != "in" or not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", args[0]):
            raise Deny("a 'for' loop it cannot read with confidence")
        return
    if name == "do":
        judge_segment(args, ctx)
        return
    if args:
        raise Deny("'done' with extra words")


def judge_segment(words, ctx):
    w = list(words)
    while w and ASSIGN.match(w[0]):
        name = ASSIGN.match(w[0]).group(1)
        if name in BAD_ENV or name.startswith(BAD_ENV_PREFIX):
            raise Deny("it sets %s" % name)
        w.pop(0)
    if not w:
        return
    cmd, args = w[0], w[1:]
    if cmd not in ("[", "[[") and (SUB in cmd or any(ch in cmd for ch in "$*?{}\\") or "~" in cmd[1:] or (cmd.startswith("~") and not cmd.startswith("~/"))):
        raise Deny("the command word '%s' is not a literal name" % cmd)
    name = cmd
    if "/" in cmd:
        base = posixpath.basename(cmd)
        if base in DAE_SCRIPTS:
            return
        if ctx.published and is_install_script(cmd, ctx):
            return
        if posixpath.dirname(cmd) + "/" in BIN_DIRS:
            name = base
        else:
            raise Deny("'%s' is not on the read-only list" % cmd)
    if name in DAE_SCRIPTS:
        return
    if ctx.published:
        if name in ("awk", "python3"):
            return
        if name == "xargs":
            check_xargs(args, ctx)
            return
        if name == "mkdir":
            check_mkdir(args, ctx)
            return
        if name in ("for", "do", "done"):
            check_for(name, args, ctx)
            return
    if name == "xargs" or name in INTERP:
        raise Deny("'%s' can run or change anything" % name)
    if name in NAV:
        ctx.navigates = True
        return
    if name == "git":
        check_git(args, ctx)
        return
    if name == "gh":
        if ctx.published:
            return
        raise Deny("'gh' is not on the read-only list")
    if name == "tee":
        for a in args:
            if not a.startswith("-") and not redirect_ok(a, ctx):
                raise Deny("tee writes outside the run's report folder")
        return
    if name == "sed":
        check_sed(args)
        return
    if name == "find":
        check_find(args, ctx)
        return
    if name == "sort":
        for a in args:
            if long_opt_hits(a, ("--output", "--compress-program")) or re.match(r"^-[A-Za-z0-9]*o", a):
                raise Deny("sort option '%s'" % a)
        return
    if name == "uniq":
        if len([a for a in args if not a.startswith("-")]) > 1:
            raise Deny("uniq with an output file")
        return
    if name == "less":
        for a in args:
            if re.match(r"^-[oO]", a) or long_opt_hits(a, ("--log-file", "--LOG-FILE", "--lesskey-file", "--lesskey-src", "--lesskey-content-file")):
                raise Deny("less option '%s'" % a)
        return
    if name == "rg":
        for a in args:
            if a.startswith(("--pre", "--hostname-bin")) or a in ("-z", "--search-zip"):
                raise Deny("rg option '%s'" % a)
        return
    if name == "ugrep":
        for a in args:
            if long_opt_hits(a, ("--filter", "--pager")):
                raise Deny("ugrep option '%s'" % a)
        return
    if name == "date":
        for a in args:
            if long_opt_hits(a, ("--set",)) or re.match(r"^-[A-Za-z]*s", a):
                raise Deny("date -s")
        return
    if name == "file":
        for a in args:
            if a == "-C" or long_opt_hits(a, ("--compile",)):
                raise Deny("file -C")
        return
    if name in RO_WORDS:
        return
    raise Deny("'%s' is not on the read-only list" % name)


def judge(text, ctx):
    outer, subs = scan(text)
    for body in subs:
        judge(body, ctx)
    toks = tokens_of(outer)
    redirs = []
    segs = segments(toks, redirs)
    for seg in segs:
        w = [x for x in seg]
        while w and (ASSIGN.match(w[0]) or w[0] in ("then", "do", "else", "{", "!")):
            w.pop(0)
        if w and w[0] in NAV:
            ctx.navigates = True
    for target in redirs:
        if not redirect_ok(target, ctx):
            raise Deny("it redirects output to '%s', which is not /dev/null or the run's report folder" % target)
    for seg in segs:
        judge_segment(seg, ctx)


def main():
    mode = os.environ.get("LO_MODE", "")
    names_store = os.environ.get("LO_NAMES_STORE") == "1"
    rtype = os.environ.get("LO_TYPE", "") or "unknown"
    ship = os.environ.get("LO_SHIP", "")
    scratch = os.environ.get("LO_SCRATCH", "")
    rigor_up = os.environ.get("LO_RIGOR_UP") == "1"
    d = json.load(sys.stdin)
    if not isinstance(d, dict) or d.get("tool_name") not in (None, "Bash"):
        return 0
    ti = d.get("tool_input")
    cmd = ti.get("command") if isinstance(ti, dict) else ""
    if not cmd or not isinstance(cmd, str):
        return 0
    cwd = d.get("cwd") if isinstance(d.get("cwd"), str) else ""
    if names_store:
        try:
            judge(cmd, Ctx(False, "", False, cwd))
        except Deny as e:
            sys.stderr.write(
                "look-only-shell-guard: DENIED - the command names the run record store and is not read-only (%s). "
                "Run records are written only by the recorder hook after a resolve-type.sh call. "
                "Only read-only commands may mention the store.\n" % e)
            return 2
    if mode == "look-only":
        published = ship == "publish"
        ctx = Ctx(published, scratch, (not published) and rigor_up, cwd,
                  os.environ.get("LO_WORKTREE", ""), os.environ.get("LO_PLANS", ""))
        ctx.navigates = bool(re.search(r"\b(cd|pushd|popd)\b", cmd))
        where = ("Its writes go to the run's own folder instead. " if published
                 else "Its report goes in the folder from `resolve-scratch.sh --slug <slug>`. ")
        try:
            judge(cmd, ctx)
        except Deny as e:
            sys.stderr.write(
                "look-only-shell-guard: DENIED - %s (run type '%s'); this run only looks. "
                "%sTo build, start a build type through `resolve-type.sh` and follow its workflow.\n" % (e, rtype, where))
            return 2
    return 0


try:
    code = main()
except SystemExit:
    raise
except BaseException as e:
    sys.stderr.write("look-only-shell-guard: DENIED - the check failed (%s: %s); blocking the command.\n" % (type(e).__name__, e))
    code = 2
sys.exit(code)
PYEOF
)

printf '%s' "$input" | python3 -I -c "$py"
exit $?
