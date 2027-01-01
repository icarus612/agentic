#!/usr/bin/env bash
# branch-squash-guard.sh — PreToolUse hook enforcing this user's two-mode
# branch policy (see push-policy):
#
#   MODE A — the repo has a 'dev' branch (the general/enterprise case):
#     - dev is the integration branch: branch FROM dev, PR INTO dev
#       remotely, always squash-merged.
#     - main is off-limits: never branch FROM main, never `git merge` INTO
#       main, never commit (or write-tool edit) directly on main, never
#       commit on main — UNLESS CLAUDE_HOTFIX_MAIN_AUTHORIZED is set (see
#       below), an explicit, deliberate, per-hotfix opt-in, never implied.
#   MODE B — the repo has no 'dev' branch (personal repos generally):
#     - main IS the integration branch: branch from main, open a PR into
#       it, squash-merge.
#
#   Universal in BOTH modes, no exception, ever:
#     - never `git push` the integration branch, main, or dev — by explicit
#       refspec target or, with no refspec, from the current branch; the
#       hotfix escape does not lift this
#     - never commit, or write-tool edit, directly on the integration
#       branch (dev in mode A, main in mode B)
#     - `git merge` into the integration branch, or an authorized hotfix
#       merge into main, must be --squash
#     - `gh pr merge` must be --squash
#     - force-push, in any form (including a `+refspec`), is always denied
#
#   Mode is NOT a static config toggle — it is detected per invocation from
#   the target repo (see mode detection below), so the same installed hook
#   does the right thing in every repo it runs in.
#
# SYNOPSIS  (wired as a PreToolUse hook on Bash AND on the write tools
#            Write/Edit/MultiEdit/NotebookEdit for Claude Code; wired via
#            agy-hook-adapter.sh on run_command/write_to_file/
#            replace_file_content/multi_replace_file_content for
#            Antigravity. Reads the tool-call JSON on stdin.)
#
# MODE DETECTION
#   The integration branch is resolved via resolve-config.sh's
#   CLAUDE_BASE_BRANCH chain (--base-branch-default: main if it exists,
#   else the short name of origin/HEAD, else resolution fails rather
#   than inventing a branch), rooted at the MAIN repo (via
#   --git-common-dir, so this behaves the same whether invoked from the
#   main checkout or a linked worktree).
#   Mode A is then simply: the resolved integration branch is NOT literally
#   "main", AND a branch actually named "main" exists in this repo (local
#   or origin/main) — i.e., main exists as a DISTINCT, separately-protected
#   branch. This also correctly covers an explicit CLAUDE_BASE_BRANCH
#   override (e.g. "develop") in a repo that also has a main branch.
#
# HOTFIX ESCAPE
#   CLAUDE_HOTFIX_MAIN_AUTHORIZED, resolved via the SAME resolve-config.sh
#   settings chain (never a bare inherited env var — see the
#   artifact-locations rule on why the process env is not a substitute),
#   defaulting to unset/0. Set it to 1/true/yes in a settings.local.json
#   env block for the duration of an authorized hotfix, then unset it — it
#   is deliberately a manual, visible, easy-to-forget-to-set toggle rather
#   than a standing permission, matching "the user explicitly authorized
#   it." When set, it lifts ONLY the three Mode-A main-specific prohibitions
#   (branch-from-main, merge-into-main, commit-on-main); it does NOT lift
#   the push ban, force-push denial, or the squash-required rule — an authorized
#   hotfix merge into main must still be --squash.
#
# DESCRIPTION
#   Conservative by design, matching this repo's other Bash-parsing
#   PreToolUse hooks (scope-writes.sh): anything
#   this script cannot confidently reason about — no git repo, detached HEAD,
#   an unresolvable base branch, substitutions on the text-split fallback — gets NO OPINION
#   (exit 0) rather than a block. A wrongly-blocked command is worse than a
#   missed one here; the settings.json allow/deny/ask lists remain the real
#   backstop for Claude Code.
#
#   Segments are split and tokenised with quotes respected (python3, with a
#   whitespace-split fallback); each is judged in the repo it really targets.
#   Substitution bodies, ( ) / { } groups, shell keywords, env/command/timeout/
#   nohup/time/nice/exec/sudo wrappers and bash|sh|zsh|dash -c / eval strings
#   are analysed as their own commands (depth cap 8); heredoc bodies are data.
#
#   Write-tool git context comes from the TARGET FILE's path, never from
#   the tool call's "cwd" — a session's shell cwd is unrelated to what path
#   a Write/Edit/write_to_file call targets. Shell commands use the
#   directory the command executes in.
#
#   `gh pr merge` asks GitHub for the PR's target and refuses main, dev, the
#   project's base branch, and any case it cannot check. Helper agents (a
#   non-empty agent_id) may not push, except a general-purpose one pushing the
#   branch checked out where the push runs.
#
# EXIT CODES
#   0 - allowed (or hook has no opinion)
#   2 - denied (stderr carries the reason, fed back to the model)
set -uo pipefail

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0

# flat JSON field extraction, same style as
# scope-writes.sh — no jq dependency. Works regardless of nesting depth
# (tool_input.command for Claude, arguments.command for the AGY-translated
# payload) since it just scans the whole payload text for the key.
field() {
  printf '%s' "$input" | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"([^\"\\\\]|\\\\.)*\"" \
    | head -1 | sed -E "s/^\"$1\"[[:space:]]*:[[:space:]]*\"//; s/\"$//" \
    | sed -E 's/\\(["\\/])/\1/g'
}

deny() {
  echo "branch-squash-guard: DENIED — $1" >&2
  exit 2
}

tool=$(field tool_name)
[ -n "$tool" ] || exit 0

# ctx_gitdir, when set, makes every repo read use --git-dir instead of -C.
ctx_gitdir=""
ctx_key=""
ctx_rc=1

# gitc <dir> <git args...> — git against <dir>, or against $ctx_gitdir if set.
gitc() {
  local d="$1"
  shift
  if [ -n "$ctx_gitdir" ]; then
    git --git-dir="$ctx_gitdir" "$@"
  else
    git -C "$d" "$@"
  fi
}

# ref_exists <root> <name> — true if <name> exists as a local branch or an
# origin-tracking branch (covers a worktree that hasn't locally checked out
# a branch that exists on the remote).
ref_exists() {
  git -C "$1" rev-parse --verify -q "refs/heads/$2" >/dev/null 2>&1 && return 0
  git -C "$1" rev-parse --verify -q "refs/remotes/origin/$2" >/dev/null 2>&1 && return 0
  return 1
}

# resolve_ctx <dir> — prints 4 lines (branch, integration-branch, mode_a
# 0/1, hotfix-authorized 0/1) for <dir>'s repo; returns non-zero (caller:
# no opinion) if branch/base can't be resolved.
resolve_ctx() {
  local dir="$1" common root branch base mode_a=0 hotfix=0 hv hookdir
  common=$(gitc "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  root=$(dirname "$common")
  branch=$(gitc "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null) || return 1
  [ -n "$branch" ] && [ "$branch" != "HEAD" ] || return 1 # detached HEAD: no opinion
  hookdir=$(dirname "$0")
  base=$("$hookdir/resolve-config.sh" CLAUDE_BASE_BRANCH --base-branch-default --root "$root" 2>/dev/null) || return 1
  if [ "$base" != "main" ] && ref_exists "$root" main; then mode_a=1; fi
  hv=$("$hookdir/resolve-config.sh" CLAUDE_HOTFIX_MAIN_AUTHORIZED --default 0 --root "$root" 2>/dev/null)
  case "$hv" in 1 | [tT][rR][uU][eE] | [yY][eE][sS]) hotfix=1 ;; esac
  printf '%s\n%s\n%s\n%s\n' "$branch" "$base" "$mode_a" "$hotfix"
}

# merge_in_progress <dir> — true if <dir>'s worktree has a merge pending
# completion: SQUASH_MSG (a `git merge --squash` has staged changes, not
# yet committed — the "then git commit" half of the sanctioned squash-merge
# flow) or MERGE_HEAD (an ordinary merge mid-progress, e.g. an authorized
# Mode-A hotfix merge that hit conflicts). A commit made while either marker
# is present is COMPLETING that merge, not hand-authoring new work on the
# integration branch — the commit-on-integration-branch/commit-on-main
# denials below must not apply to it, or the "git merge --squash <branch>
# then git commit" flow push-policy.md itself documents dead-ends at its
# own second step.
#
# Resolved via `git rev-parse --path-format=absolute --git-path`, never a
# hand-built ".git/..." path: a worktree's ".git" is a FILE pointing
# elsewhere, and even where it's a real directory, SQUASH_MSG/MERGE_HEAD
# live in the per-worktree git-dir, not the shared common dir ($root, used
# elsewhere in this script for settings resolution) — building the path
# from $root would silently never match inside a worktree. <dir> here is
# always $cwd (the shell command's actual execution directory), which is
# the right context for a shell command exactly as established elsewhere
# in this file — this is NOT the write-tool cwd-vs-target-file case from
# an earlier round. --path-format=absolute is NOT optional: bare
# `--git-path` prints a path relative to THIS SCRIPT's own cwd, not to
# <dir> — caught live while building this fix (a manual `ls` against the
# bare relative output failed until absolute was added; the same silent
# mismatch would have made merge_in_progress() false-negative whenever the
# hook's own process cwd differs from <dir>, i.e. almost always).
merge_in_progress() {
  local dir="$1" p
  p=$(gitc "$dir" rev-parse --path-format=absolute --git-path SQUASH_MSG 2>/dev/null) && [ -f "$p" ] && return 0
  p=$(gitc "$dir" rev-parse --path-format=absolute --git-path MERGE_HEAD 2>/dev/null) && [ -f "$p" ] && return 0
  return 1
}

# reports_write_allowed <target> — true for an untracked file whose real path
# is inside <checkout>/.artifacts/reports/, with neither dir a symlink.
reports_write_allowed() {
  local t="$1" anc top co real
  anc=$(dirname "$t")
  while [ ! -d "$anc" ] && [ "$anc" != / ]; do anc=$(dirname "$anc"); done
  top=$(git -C "$anc" rev-parse --show-toplevel 2>/dev/null) || return 1
  co=$(realpath "$top" 2>/dev/null) || return 1
  real=$(realpath -m -- "$t" 2>/dev/null) || return 1
  case "$real" in "$co/.artifacts/reports/"*) : ;; *) return 1 ;; esac
  [ ! -L "$co/.artifacts" ] && [ ! -L "$co/.artifacts/reports" ] || return 1
  ! git -C "$co" ls-files --error-unmatch -- "$real" >/dev/null 2>&1
}

# --- write tools: no direct edits on the integration branch (either mode),
# and none on main specifically in Mode A unless hotfix-authorized ---------
case "$tool" in
  Write | Edit | MultiEdit | NotebookEdit | \
    write_to_file | *:write_to_file | \
    replace_file_content | *:replace_file_content | \
    multi_replace_file_content | *:multi_replace_file_content)
    target=$(field file_path)
    [ -n "$target" ] || target=$(field notebook_path)
    [ -n "$target" ] || target=$(field path)
    [ -n "$target" ] || target=$(field target_file)
    [ -n "$target" ] || target=$(field TargetFile)
    [ -n "$target" ] || exit 0 # can't locate the target — no opinion, never guess via cwd
    ctx=$(resolve_ctx "$(dirname "$target")") || exit 0
    { read -r branch; read -r base; read -r mode_a; read -r hotfix; } <<<"$ctx"
    if [ "$branch" = "$base" ]; then
      reports_write_allowed "$target" && exit 0
      deny "file write to '$target' while its repo's HEAD is on the integration branch '$base' — branch first, commit and squash-merge back rather than editing '$base' directly."
    elif [ "$mode_a" = 1 ] && [ "$branch" = "main" ] && [ "$hotfix" != 1 ]; then
      reports_write_allowed "$target" && exit 0
      deny "file write to '$target' while its repo's HEAD is on 'main' — this repo's integration branch is '$base', and main is off-limits unless an authorized hotfix (set CLAUDE_HOTFIX_MAIN_AUTHORIZED=1 to proceed)."
    fi
    exit 0
    ;;
esac

# --- shell commands: cwd IS the right context here (it's the directory the
# command actually executes in), unlike the write-tool case above -----------
case "$tool" in
  Bash | run_command | *:run_command) : ;;
  *) exit 0 ;;
esac

cwd=$(field cwd)
[ -n "$cwd" ] || cwd=$(field Cwd)
[ -n "$cwd" ] || cwd=$(pwd)

# set_ctx <dir> — resolve the git context for <dir> into the globals the
# segment loop reads. Returns non-zero (globals cleared) when unresolvable.
#
# RECURRING BUG CLASS — resolve git state from the directory the command
# ACTUALLY runs in, never from the payload's cwd alone. This has now bitten
# three times: the write-tool check (cwd vs the target file's own path),
# `git rev-parse --git-path` (resolved against the hook's process cwd), and
# `cd <dir> && git ...` (the leading cd changes the repo for everything
# after it). Any new resolution added here must answer "which directory does
# this specific thing run in?" before reading git state.
set_ctx() {
  local d="$1" c
  c=$(resolve_ctx "$d") || {
    branch="" base="" mode_a=0 hotfix=0 on_base=0 on_main_modeA=0
    return 1
  }
  { read -r branch; read -r base; read -r mode_a; read -r hotfix; } <<<"$c"
  on_base=0
  [ "$branch" = "$base" ] && on_base=1
  on_main_modeA=0
  [ "$mode_a" = 1 ] && [ "$branch" = "main" ] && on_main_modeA=1
  return 0
}

# ensure_ctx <dir> — set_ctx, cached per (ctx_gitdir, dir); the cache is
# cleared (ctx_cache_reset) after any git subcommand that may move refs/config.
# git subcommands that neither move refs/config nor consult the resolved context
RO_SUBS=" status log diff show rev-parse ls-files ls-tree blame grep add describe shortlog cat-file "
declare -A ctx_cache=()
ctx_cache_reset() {
  ctx_cache=()
  ctx_key=""
}
ensure_ctx() {
  local key="$ctx_gitdir|$1" ent
  if [ "$key" = "$ctx_key" ]; then
    return "$ctx_rc"
  fi
  ctx_key="$key"
  if [ -n "${ctx_cache[$key]+x}" ]; then
    ent="${ctx_cache[$key]}"
    ctx_rc="${ent%%$'\x1f'*}"
    ent="${ent#*$'\x1f'}"
    branch="${ent%%$'\x1f'*}"
    ent="${ent#*$'\x1f'}"
    base="${ent%%$'\x1f'*}"
    ent="${ent#*$'\x1f'}"
    mode_a="${ent%%$'\x1f'*}"
    hotfix="${ent#*$'\x1f'}"
    on_base=0
    [ "$ctx_rc" = 0 ] && [ "$branch" = "$base" ] && on_base=1
    on_main_modeA=0
    [ "$mode_a" = 1 ] && [ "$branch" = "main" ] && on_main_modeA=1
    return "$ctx_rc"
  fi
  set_ctx "$1"
  ctx_rc=$?
  ctx_cache[$key]="$ctx_rc"$'\x1f'"$branch"$'\x1f'"$base"$'\x1f'"$mode_a"$'\x1f'"$hotfix"
  return "$ctx_rc"
}

# join_path <base> <p> — absolute form of <p> (relative to <base>); fails when
# it cannot be resolved confidently (variable in the path, no base).
join_path() {
  case "$2" in
    *'$'*) return 1 ;;
    /*) printf '%s\n' "$2" ;;
    '~' | '~/'*) printf '%s\n' "$HOME${2#\~}" ;;
    *)
      [ -n "$1" ] || return 1
      printf '%s\n' "$1/$2"
      ;;
  esac
}

# Output: one record per segment (tokens end in \x1f, records in \x1e); a lone
# "(" or ")" record opens or closes a subshell scope.
read -r -d '' PY_TOKENIZE <<'PY'
import json, re, sys

MAXD = 8
ASSIGN = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=")
SUBST = re.compile(r"\\.|\$\(|`", re.S)
ARROW = re.compile(r"<<<|<>|<&|<|&>>|&>|>>|>&|>\||>")
KEYWORDS = {"{", "!", "if", "then", "else", "elif", "while", "until", "do"}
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


class Unbalanced(Exception):
    pass


def find(o, keys):
    if isinstance(o, dict):
        for k in keys:
            if isinstance(o.get(k), str):
                return o[k]
        for v in o.values():
            r = find(v, keys)
            if r is not None:
                return r
    elif isinstance(o, list):
        for v in o:
            r = find(v, keys)
            if r is not None:
                return r
    return None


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


def skip_wrapper(w, toks, j, assigns):
    n = len(toks)
    valued = WRAPPERS[w]
    if w in ("env", "sudo"):
        while j < n:
            j = skip_opts(toks, j, valued)
            if j < n and ASSIGN.match(toks[j]):
                assigns.append(toks[j])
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


SPLIT = re.compile(r"&&|\|\||;|\||&|\n|\(|\)|\{|\}|\$\(|`")
SKIP = KEYWORDS | SHELLS | {"eval"} | set(WRAPPERS)


def flat(s):
    out = []
    for part in SPLIT.split(s):
        toks = [t for t in part.replace("'", "").replace('"', "").replace("\\", "").split() if t]
        i = 0
        while i < len(toks) and (
            toks[i] in SKIP or toks[i][0] == "-" or toks[i].isdigit() or ASSIGN.match(toks[i])
        ):
            i += 1
        if i < len(toks) and base(toks[i]) in ("git", "gh", "cd", "pushd"):
            rest = toks[i:]
            rest[0] = base(rest[0])
            out.append("".join(x + "\x1f" for x in rest))
    return out


def nested(s, depth, out):
    out.append("(")
    if depth >= MAXD:
        out.extend(flat(s))
    else:
        try:
            out.extend(analyze(s, depth + 1))
        except Unbalanced:
            out.extend(naive(s, depth + 1))
    out.append(")")


def naive(s, depth):
    out = []
    for part in re.split(r"&&|\|\||;|\||\n|\(|\)|\$\(|`", s):
        words = part.split()
        if words:
            expand(words, depth, out)
    return out


def expand(toks, depth, out):
    n = len(toks)
    i = 0
    assigns = []
    while i < n:
        t = toks[i]
        if t in KEYWORDS:
            i += 1
            continue
        if ASSIGN.match(t):
            assigns.append(t)
            i += 1
            continue
        w = base(t)
        if w in WRAPPERS:
            i = skip_wrapper(w, toks, i + 1, assigns)
            continue
        if w in SHELLS:
            s = shell_string(toks, i + 1)
            if s is not None:
                nested(s, depth, out)
            return
        if w == "eval":
            nested(" ".join(toks[i + 1:]), depth, out)
            return
        break
    if i < n and base(toks[i]) in ("git", "gh", "cd", "pushd"):
        rest = toks[i:]
        rest[0] = base(rest[0])
        out.append("".join(x + "\x1f" for x in assigns + rest))


def analyze(cmd, depth):
    out, toks, cur, pend = [], [], [], []
    have = False
    plain = True
    redir = False
    q = None
    opens = 0
    braces = 0
    n = len(cmd)

    def flush_word():
        nonlocal have, plain, redir
        if have:
            if redir:
                redir = False
            else:
                toks.append("".join(cur))
            cur.clear()
            have = False
        plain = True

    def before_arrow():
        nonlocal have
        if have and plain and "".join(cur).isdigit():
            cur.clear()
            have = False
        else:
            flush_word()

    def flush_seg():
        nonlocal redir
        flush_word()
        redir = False
        if toks:
            expand(toks, depth, out)
            toks.clear()

    def subst(start, backtick):
        if backtick:
            e = find_bt(cmd, start)
            body = cmd[start:e].replace("\\`", "`")
        else:
            e = skip_paren(cmd, start)
            body = cmd[start:e]
        nested(body, depth, out)
        return min(e + 1, n)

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
                body = cmd[body_start:body_end]
                k = 0
                while True:
                    m = SUBST.search(body, k)
                    if not m:
                        break
                    if m.group() == "$(":
                        e = skip_paren(body, m.end())
                        nested(body[m.end():e], depth, out)
                        k = e + 1
                    elif m.group() == "`":
                        e = find_bt(body, m.end())
                        nested(body[m.end():e].replace("\\`", "`"), depth, out)
                        k = e + 1
                    else:
                        k = m.end()
        pend.clear()
        return pos

    i = 0
    while i < n:
        c = cmd[i]
        if q == "'":
            j = cmd.find("'", i)
            if j < 0:
                raise Unbalanced()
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
                plain = False
        elif c in "'\"":
            q = c
            have = True
            plain = False
        elif c == "#" and not have and not braces:
            j = cmd.find("\n", i)
            i = n if j < 0 else j
            continue
        elif c == "$" and cmd.startswith(("{", "$"), i + 1):
            braces += cmd[i + 1] == "{"
            cur.append(cmd[i:i + 2])
            have = True
            i += 2
            continue
        elif c == "}" and braces:
            braces -= 1
            cur.append(c)
            have = True
        elif c == "(" and redir:
            flush_word()
            redir = False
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
            before_arrow()
            redir = False
            j = i + 2
            strip = j < n and cmd[j] == "-"
            if strip:
                j += 1
            while j < n and cmd[j] in " \t":
                j += 1
            d, quoted = [], False
            while j < n and cmd[j] not in " \t\n;&|()<>":
                ch = cmd[j]
                if ch in "'\"":
                    k = cmd.find(ch, j + 1)
                    if k < 0:
                        raise Unbalanced()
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
        elif c in "<>" or (c == "&" and cmd.startswith(">", i + 1)):
            before_arrow()
            redir = True
            i = ARROW.match(cmd, i).end()
            continue
        elif c in " \t":
            flush_word()
        elif c == "\n":
            flush_seg()
            if pend:
                i = heredoc_bodies(i + 1)
                continue
        elif c == ";":
            flush_seg()
        elif c in "&|":
            if i + 1 < n and cmd[i + 1] == c:
                i += 1
            flush_seg()
        elif c == "(" and not have and not toks:
            opens += 1
            out.append("(")
        elif c == ")":
            flush_seg()
            if opens > 0:
                opens -= 1
                out.append(")")
        else:
            cur.append(c)
            have = True
        i += 1
    if q is not None:
        raise Unbalanced()
    flush_seg()
    out.extend(")" * opens)
    return out


cmd = find(json.loads(sys.stdin.read()), ("command", "CommandLine"))
if not cmd:
    sys.exit(3)
cmd = cmd.replace("\x00", " ")
try:
    recs = analyze(cmd, 0)
except Unbalanced:
    sys.exit(4)
sys.stdout.write("".join(r + "\x1e" for r in recs))
PY

records=()
if tokenized=$(printf '%s' "$input" | python3 -c "$PY_TOKENIZE" 2>/dev/null); then
  mapfile -d $'\x1e' -t records < <(printf '%s' "$tokenized")
else
  cmd=$(field command)
  [ -n "$cmd" ] || cmd=$(field CommandLine)
  [ -n "$cmd" ] || exit 0
  # the text split cannot see inside substitutions — no opinion rather than guess
  case "$cmd" in *'$('* | *'`'*) exit 0 ;; esac
  while IFS= read -r line; do
    read -ra words <<<"$line"
    rec=""
    for w in "${words[@]}"; do rec+="$w"$'\x1f'; done
    records+=("$rec")
  done < <(printf '%s\n' "$cmd" | sed -E 's/&&|\|\||;|\|/\n/g')
fi

[ "${#records[@]}" -ge 1 ] || exit 0

# branch_creation_start_point <tok...> — for a segment that creates a new
# branch (git checkout -b/-B, git switch -c/-C, git branch <name>, git
# worktree add ... -b/-B <name>), PRINTS the resolved start-point ref: the
# explicit one if given, else the CURRENT branch ($branch, a global set
# from resolve_ctx before the segment loop) — because with NO start-point
# argument, git cuts the new branch from HEAD, which is exactly the common,
# easy-to-miss way "branch from main" actually happens (HEAD already on
# main, plain `git checkout -b feature/x`, no explicit "main" anywhere in
# the command to grep for). Prints nothing and returns 1 if this segment
# doesn't create a branch at all (list/delete/rename forms, or a non-git
# command). git's own grammar fixes argument order for these forms, so
# fixed-position checks are safe; flags interleaved in unusual orders are a
# known, accepted gap — no opinion, not a false deny.
branch_creation_start_point() {
  local a=("$@") n="${#a[@]}"
  [ "${a[0]:-}" = "git" ] || return 1
  case "${a[1]:-}" in
    checkout | switch)
      case "${a[2]:-}" in
        -b | -B | -c | -C)
          if [ -n "${a[4]:-}" ]; then printf '%s\n' "${a[4]}"; else printf '%s\n' "$branch"; fi
          return 0
          ;;
      esac
      ;;
    branch)
      case "${a[2]:-}" in -*) return 1 ;; esac # delete/rename/list flags: not creation
      [ -n "${a[2]:-}" ] || return 1           # bare "git branch": lists, doesn't create
      if [ -n "${a[3]:-}" ]; then printf '%s\n' "${a[3]}"; else printf '%s\n' "$branch"; fi
      return 0
      ;;
    worktree)
      [ "$n" -ge 3 ] && [ "${a[2]:-}" = "add" ] || return 1
      case "${a[$((n - 2))]:-}" in
        -b | -B)
          # NAME is the very last token => no explicit start point given
          printf '%s\n' "$branch"
          return 0
          ;;
      esac
      local i has_bflag=0
      for ((i = 3; i < n; i++)); do
        case "${a[i]}" in -b | -B) has_bflag=1 ;; esac
      done
      [ "$has_bflag" = 1 ] || return 1 # no -b/-B at all: not creating a branch
      printf '%s\n' "${a[$((n - 1))]}"
      return 0
      ;;
  esac
  return 1
}

agent_id=$(field agent_id)
agent_type=$(field agent_type)

read -r -d '' PY_PR_BASE <<'PY'
import json, subprocess, sys

d, pr, repo = sys.argv[1:4]
args = ["gh", "pr", "view", pr] + (["-R", repo] if repo else []) + ["--json", "baseRefName"]
try:
    r = subprocess.run(args, cwd=d, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=10)
    ref = json.loads(r.stdout)["baseRefName"]
except Exception:
    sys.exit(1)
if r.returncode or not isinstance(ref, str) or not ref:
    sys.exit(1)
print(ref)
PY

# check_pr_merge <gh_env 0/1> <word...> — words after `gh pr merge`
check_pr_merge() {
  local gh_env="$1" pr="" npr=0 repo="" t target common base=""
  local shown="gh pr merge ${*:2}" tail="the user merges this PR"
  shift
  while [ "$#" -gt 0 ]; do
    t="$1"
    shift
    case "$t" in
      -t | --subject | -b | --body | -F | --body-file | -A | --author-email | --match-head-commit) [ "$#" -eq 0 ] || shift ;;
      -R | --repo)
        repo="${1:-}"
        [ "$#" -eq 0 ] || shift
        ;;
      --repo=*) repo="${t#*=}" ;;
      --subject=* | --body=* | --body-file=* | --author-email=* | --match-head-commit=*) : ;;
      --squash | --squash=* | --auto | --auto=* | --admin | --admin=* | -d | --delete-branch | --delete-branch=*) : ;;
      -*) deny "unknown option '$t' ('$shown') — $tail." ;;
      *)
        pr="$t"
        npr=$((npr + 1))
        ;;
    esac
  done
  # the word splitter hands a substitution over as "$"
  [[ "$pr$repo" != *[\$\`]* ]] || deny "write the PR number and repo out in full ('$shown')."
  [ "$npr" -ne 0 ] || deny "name the PR to merge ('$shown') — $tail."
  [ "$npr" -eq 1 ] || deny "more than one PR word ('$shown') — $tail."
  [ -n "$cur_dir" ] && [ -d "$cur_dir" ] || deny "the folder this merge runs in is unknown ('$shown') — $tail."
  [ "$gh_env" = 0 ] || deny "GH_REPO/GH_HOST changes which PR is merged ('$shown') — $tail."
  target=$(python3 -I -c "$PY_PR_BASE" "$cur_dir" "$pr" "$repo" 2>/dev/null) ||
    deny "could not read the PR's target branch from GitHub ('$shown') — $tail."
  if common=$(git -C "$cur_dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
    base=$("$(dirname "$0")/resolve-config.sh" CLAUDE_BASE_BRANCH --base-branch-default --root "$(dirname "$common")" 2>/dev/null) || base=""
    base="${base#origin/}"
  fi
  case "$target" in
    main | dev | "$base") deny "this PR targets '$target' ('$shown') — $tail." ;;
  esac
}

# check_agent_push <word...> — words after `git push`, for a helper agent
check_agent_push() {
  local t own="" dir="$eff" gd nonflag=() src dst
  local shown="git push $*"
  [ "$agent_type" = "general-purpose" ] ||
    deny "a helper agent of type '${agent_type:-none}' may not push ('$shown') — the publisher (push-pr) does the push."
  local how="run 'git -C <worktree> push origin <branch>:<branch>', with the path and branch written out in full"
  while [ "$#" -gt 0 ]; do
    t="$1"
    shift
    case "$t" in
      -o | --push-option) [ "$#" -eq 0 ] || shift ;;
      --set-upstream | --quiet | --verbose | --progress | --no-progress | --porcelain | --dry-run | --verify | --no-verify | --atomic | --thin | --no-thin | --no-follow-tags | --signed=* | --no-signed | --ipv4 | --ipv6 | --push-option=*) : ;;
      --*) deny "option '$t' is not allowed for a helper agent ('$shown') — $how." ;;
      -?*) [[ "$t" =~ ^-[uqvn46]+$ ]] || deny "option '$t' is not allowed for a helper agent ('$shown') — $how." ;;
      *) nonflag+=("$t") ;;
    esac
  done
  gd="${gd_opt:-$seg_gitdir}"
  if [ -n "$gd" ]; then
    gd=$(join_path "$dir" "$gd") && [ -d "$gd" ] &&
      own=$(git --git-dir="$gd" symbolic-ref -q HEAD 2>/dev/null)
  elif [ -n "$dir" ] && [ -d "$dir" ]; then
    own=$(git -C "$dir" symbolic-ref -q HEAD 2>/dev/null)
  fi
  own="${own#refs/heads/}"
  [ -n "$own" ] || deny "no branch can be read where this push runs ('$shown') — $how."
  for t in "${nonflag[@]:1}"; do
    src="${t%%:*}"
    dst="${t#*:}"
    src="${src#refs/heads/}"
    dst="${dst#refs/heads/}"
    [ "$src" = HEAD ] && src="$own"
    [ "$dst" = HEAD ] && dst="$own"
    [ "$src" = "$own" ] && [ "$dst" = "$own" ] ||
      deny "a helper agent may push only '$own' here, not '$t' ('$shown') — $how."
  done
}

merges=0

# cur_dir is the directory the next segment runs in; empty = unresolvable.
cur_dir="$cwd"
branch="" base="" mode_a=0 hotfix=0 on_base=0 on_main_modeA=0
# cur_dir saved at each "(" record, restored at its ")": a cd inside a subshell
# group or substitution does not reach later segments.
scope_stack=()

for rec in "${records[@]}"; do
  case "$rec" in
    "(")
      scope_stack+=("$cur_dir")
      continue
      ;;
    ")")
      if [ "${#scope_stack[@]}" -gt 0 ]; then
        cur_dir="${scope_stack[$((${#scope_stack[@]} - 1))]}"
        unset "scope_stack[$((${#scope_stack[@]} - 1))]"
      fi
      continue
      ;;
  esac
  IFS=$'\x1f'
  set -f
  toks=($rec)
  set +f
  IFS=$' \t\n'
  [ "${toks[0]:-}" = git ] && [[ "$RO_SUBS" == *" ${toks[1]:-?} "* ]] && continue

  seg_gitdir=""
  gh_env=0
  while [ "${#toks[@]}" -gt 0 ]; do
    case "${toks[0]}" in
      GIT_DIR=*) seg_gitdir="${toks[0]#GIT_DIR=}" ;;
      GH_REPO=* | GH_HOST=*) gh_env=1 ;;
      [A-Za-z_]*=*)
        case "${toks[0]%%=*}" in *[!A-Za-z0-9_]*) break ;; esac
        ;;
      *) break ;;
    esac
    toks=("${toks[@]:1}")
  done
  words=("${toks[@]}")
  [ "${#words[@]}" -ge 1 ] || continue

  # `cd <dir> && git ...` — every segment after the cd runs in a DIFFERENT
  # repo/branch than the payload's cwd. When the target can't be resolved
  # confidently (variables, missing dir), later repo-dependent checks have
  # no opinion rather than guessing.
  case "${words[0]}" in
    cd | pushd)
      i=1
      while [ "${words[0]}" = cd ] && [[ "${words[i]:-}" =~ ^-[LPe]+$ ]]; do i=$((i + 1)); done
      [ "${words[i]:-}" != -- ] || i=$((i + 1))
      nd="${words[i]:-}"
      [ -n "$nd" ] || continue
      case "$nd" in -*) continue ;; esac
      if nd=$(join_path "$cur_dir" "$nd") && [ -d "$nd" ]; then
        cur_dir="$nd"
      else
        cur_dir=""
      fi
      continue
      ;;
  esac

  ntoks=("${words[@]}")
  is_git=0
  cpaths=()
  gd_opt=""
  if [ "${words[0]}" = "git" ]; then
    is_git=1
    gi=1
    gn=${#words[@]}
    while [ "$gi" -lt "$gn" ]; do
      case "${words[gi]}" in
        -C)
          cpaths+=("${words[gi + 1]:-}")
          gi=$((gi + 2))
          ;;
        --git-dir)
          gd_opt="${words[gi + 1]:-}"
          gi=$((gi + 2))
          ;;
        -c | --work-tree | --namespace | --exec-path | --config-env | --super-prefix | --attr-source)
          gi=$((gi + 2))
          ;;
        --git-dir=*)
          gd_opt="${words[gi]#--git-dir=}"
          gi=$((gi + 1))
          ;;
        -*) gi=$((gi + 1)) ;;
        *) break ;;
      esac
    done
    ntoks=(git "${words[@]:gi}")
  fi
  sub="${ntoks[1]:-}"

  # effective repo for this one command: cd dir, then each -C in order, or
  # the --git-dir / GIT_DIR repo
  ctx_ok=0
  eff="$cur_dir"
  if [ "$is_git" = 1 ] && [[ "$RO_SUBS" != *" $sub "* ]]; then
    for p in "${cpaths[@]}"; do
      eff=$(join_path "$eff" "$p") || {
        eff=""
        break
      }
    done
    gd="${gd_opt:-$seg_gitdir}"
    if [ -n "$gd" ]; then
      if gd=$(join_path "$eff" "$gd") && [ -d "$gd" ]; then
        ctx_gitdir="$gd"
        ensure_ctx "$gd" && ctx_ok=1
      fi
    elif [ -n "$eff" ] && [ -d "$eff" ]; then
      ctx_gitdir=""
      ensure_ctx "$eff" && ctx_ok=1
    fi
  fi

  # force-push, any form — denied regardless of branch/mode/hotfix (defense
  # in depth; settings.json already denies this for Claude, but Antigravity
  # has no equivalent permission system, so this hook is its only backstop)
  if [ "$is_git" = 1 ] && [ "$sub" = "push" ]; then
    rest=("${ntoks[@]:2}")
    nonflag=()
    for t in "${rest[@]}"; do
      case "$t" in
        --force | --force=* | --force-with-lease | --force-with-lease=* | --force-if-includes | --force-if-includes=*)
          deny "force-push in any form is never allowed ('${words[*]}')."
          ;;
        --all | --mirror)
          deny "git push $t ('${words[*]}') can push '$base', main or dev — push a feature branch explicitly and open a PR."
          ;;
        -f) deny "force-push in any form is never allowed ('${words[*]}')." ;;
        --*) : ;; # other long flags: not force
        -*) case "$t" in *f*) deny "force-push in any form is never allowed ('${words[*]}')." ;; esac ;;
        +*) deny "force-push in any form is never allowed ('${words[*]}')." ;;
        *) nonflag+=("$t") ;;
      esac
    done

    # Both modes: pushing the integration branch, main, or dev is denied —
    # those land through a PR. The hotfix escape does not lift this.
    dests=()
    if [ "${#nonflag[@]}" -le 1 ]; then
      [ "$ctx_ok" = 1 ] && dests+=("$branch")
    else
      for t in "${nonflag[@]:1}"; do
        d="${t##*:}"
        d="${d#refs/heads/}"
        if [ "$d" = "HEAD" ]; then
          [ "$ctx_ok" = 1 ] || continue
          d="$branch"
        fi
        dests+=("$d")
      done
    fi
    for d in "${dests[@]}"; do
      if { [ "$ctx_ok" = 1 ] && [ "$d" = "$base" ]; } || [ "$d" = "main" ] || [ "$d" = "dev" ]; then
        deny "git push to '$d' ('${words[*]}') — '${base:-the integration branch}', main and dev are never pushed directly; push a feature branch and open a PR."
      fi
    done
    [ -z "$agent_id" ] || check_agent_push "${rest[@]}"
  fi

  # Mode A: branching FROM main is off-limits unless hotfix-authorized —
  # covers BOTH an explicit start-point of main/origin/main AND the
  # implicit case (no start-point given, HEAD already on main).
  if [ "$ctx_ok" = 1 ] && [ "$mode_a" = 1 ] && [ "$hotfix" != 1 ]; then
    sp=$(branch_creation_start_point "${ntoks[@]}") && case "$sp" in
      main | origin/main)
        deny "branching from 'main' — this repo's integration branch is '$base', and main is off-limits unless an authorized hotfix (set CLAUDE_HOTFIX_MAIN_AUTHORIZED=1 to proceed); branch from '$base' instead (e.g. 'git checkout -b <name> $base') ('${words[*]}')."
        ;;
    esac
  fi

  if [ "$ctx_ok" = 1 ] && [ "$is_git" = 1 ] && [ "$sub" = "commit" ]; then
    # A commit made while completing a merge (SQUASH_MSG/MERGE_HEAD present)
    # is NOT a hand-authored commit on the integration branch — it is the
    # second half of the sanctioned squash-merge flow (or, in Mode A, an
    # authorized hotfix merge's conflict-resolution commit). Trailing flags
    # (`-a`, `--amend`, etc.) are not special-cased.
    if ! merge_in_progress "$eff"; then
      # commit while HEAD is on the integration branch — universal, no exception
      if [ "$on_base" = 1 ]; then
        deny "git commit while HEAD is on the integration branch '$base' — branch first, commit there, then squash-merge back."
      fi
      # commit while HEAD is on main, Mode A, not hotfix-authorized
      if [ "$on_main_modeA" = 1 ] && [ "$hotfix" != 1 ]; then
        deny "git commit while HEAD is on 'main' — this repo's integration branch is '$base', and main is off-limits unless an authorized hotfix (set CLAUDE_HOTFIX_MAIN_AUTHORIZED=1 to proceed)."
      fi
    fi
  fi

  if [ "$ctx_ok" = 1 ] && [ "$is_git" = 1 ] && [ "$sub" = "merge" ]; then
    skip=0
    squashed=0
    for t in "${ntoks[@]:2}"; do
      case "$t" in
        --abort | --continue | --quit) skip=1 ;;
        --squash) squashed=1 ;;
      esac
    done
    if [ "$skip" = 0 ]; then
      if [ "$on_base" = 1 ]; then
        # merging into the integration branch — always requires squash
        [ "$squashed" = 1 ] || deny "non-squash merge into the integration branch '$base' ('${words[*]}') — squash is universal for this user's repos; use 'git merge --squash <branch>' then commit."
      elif [ "$on_main_modeA" = 1 ]; then
        # merging into main, Mode A — off-limits unless hotfix-authorized,
        # and even then must still be squash
        if [ "$hotfix" != 1 ]; then
          deny "merge into 'main' — this repo's integration branch is '$base', and main is off-limits unless an authorized hotfix (set CLAUDE_HOTFIX_MAIN_AUTHORIZED=1 to proceed) ('${words[*]}')."
        fi
        [ "$squashed" = 1 ] || deny "hotfix merge into 'main' ('${words[*]}') must still be --squash — squash is universal for this user's repos, with no exception."
      fi
    fi
  fi

  # gh pr merge: one per command, --squash, and a target GitHub says is not
  # main, dev or the base; the hotfix escape does not lift this.
  if [ "${words[0]:-}" = "gh" ] && [ "${words[1]:-}" = "pr" ] && [ "${words[2]:-}" = "merge" ]; then
    merges=$((merges + 1))
    [ "$merges" -le 1 ] || deny "more than one gh pr merge in one command — run one at a time."
    squashed=0
    for t in "${words[@]:3}"; do
      case "$t" in
        --squash | --squash=*) squashed=1 ;;
      esac
    done
    if [ "$squashed" = 0 ]; then
      deny "gh pr merge without --squash ('${words[*]}') — squash is universal for this user's repos; use 'gh pr merge --squash'."
    fi
    check_pr_merge "$gh_env" "${words[@]:3}"
  fi

  [[ "$RO_SUBS" == *" $sub "* ]] || ctx_cache_reset
done

exit 0
