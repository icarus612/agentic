#!/usr/bin/env bash
# pr-ready-hygiene-guard.sh - PreToolUse on Bash.
# The draft->ready flip is the last moment before work becomes mergeable, so it is
# where the one end-of-lifecycle hygiene scan is enforced. Blocks the flip when the
# branch carries agent attribution or comment noise.
#
# This is deliberately a HARNESS hook, not a step inside push-pr: a skill step only
# runs when an agent follows the skill. This fires on the tool call itself, so no
# agent - orchestrator or subagent - can route around it by calling gh directly.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

cmd=$(printf '%s' "$payload" | python3 -c '
import json, sys
try: d = json.load(sys.stdin)
except Exception: sys.exit(0)
print((d.get("tool_input") or {}).get("command") or "")
' 2>/dev/null || true)
[ -n "$cmd" ] || exit 0

cmd=${cmd//$'\\\n'/ }
printf '%s' "$cmd" | grep -qE 'gh\s+pr\s+ready\b' || exit 0

payload_cwd=$(printf '%s' "$payload" | python3 -c '
import json, sys
try: d = json.load(sys.stdin)
except Exception: sys.exit(0)
print(d.get("cwd") or "")
' 2>/dev/null || true)
startdir="${payload_cwd:-$PWD}"

SEP=$'\x1f'

# One record per evaluated invocation: kind SEP selector SEP repo SEP dir SEP text.
records=$(printf '%s' "$cmd" | START="$startdir" python3 -c '
import os, re, shlex, sys
SEP = "\x1f"
OPS = {"&&", "||", ";", "|", "&", ";;", "|&"}
start = os.environ["START"]
cmd = sys.stdin.read()
cwd = start
out = []
ready_re = re.compile(r"\bgh\s+pr\s+ready\b")
FD = "\x1e"
redir_re = re.compile(r"[<>&|]+")
fd_re = re.compile(r"(?<!\S)(\d+)(?=[<>])")

def drop_redirects(seg):
    kept = []
    i = 0
    while i < len(seg):
        tok = seg[i]
        if tok.endswith(FD):
            i += 1
        elif redir_re.fullmatch(tok) and tok not in OPS:
            i += 2
        else:
            kept.append(tok)
            i += 1
    return kept

def emit(kind, sel, repo, d, text):
    clean = lambda s: s.replace(SEP, " ").replace("\n", " ")
    out.append(SEP.join([kind, clean(sel), clean(repo), clean(d), clean(text)]))

def segments(tokens):
    seg = []
    for tok in tokens:
        if tok in OPS:
            yield seg
            seg = []
        else:
            seg.append(tok)
    yield seg

assign_re = re.compile(r"[A-Za-z_][A-Za-z0-9_]*=")
WRAPPERS = {"env", "command", "exec", "time", "nohup", "sudo"}
RUNNERS = {"bash", "sh", "zsh", "dash", "ksh", "fish", "eval", "source", ".", "xargs"}
LEFTOVER = WRAPPERS | {"timeout", "nice", "ionice", "setsid", "stdbuf", "doas"}
MAX_DEPTH = 5
MENTION_CMDS = {"echo", "printf", "grep", "rg"}

def has_subst(line):
    i, n = 0, len(line)
    while i < n:
        c = line[i]
        if c == "\\":
            i += 2
            continue
        if c == "\x27":
            j = line.find("\x27", i + 1)
            i = n if j < 0 else j + 1
            continue
        if (c == "$" or c in "<>") and line[i + 1:i + 2] == "(":
            depth, j = 1, i + 2
            while j < n and depth:
                if line[j] == "(":
                    depth += 1
                elif line[j] == ")":
                    depth -= 1
                j += 1
            if ready_re.search(line[i + 2:j]):
                return True
            i += 2
            continue
        if c == "`":
            j = i + 1
            while j < n and line[j] != "`":
                j += 2 if line[j] == "\\" else 1
            if ready_re.search(line[i + 1:j]):
                return True
            i = j + 1
            continue
        i += 1
    return False

def strip_prefixes(seg):
    while seg:
        tok = seg[0]
        nxt = seg[1] if len(seg) > 1 else ""
        if assign_re.match(tok):
            seg = seg[1:]
        elif tok == "env":
            if nxt.startswith("-"):
                break
            seg = seg[1:]
            while seg and assign_re.match(seg[0]):
                seg = seg[1:]
        elif tok == "sudo":
            if nxt.startswith("-"):
                break
            seg = seg[1:]
        elif tok in WRAPPERS:
            seg = seg[1:]
        else:
            break
    return seg

def whole_mention_ok(seg):
    hits = [i for i, t in enumerate(seg) if ready_re.search(t)]
    rest = " ".join(t for i, t in enumerate(seg) if i not in hits)
    if ready_re.search(rest):
        return False
    head = seg[0]
    if head in MENTION_CMDS:
        return True
    if head == "git" and seg[1:2] in (["log"], ["commit"]):
        if seg[1] == "log":
            return True
        return all(
            (i > 0 and seg[i - 1] in ("-m", "--message", "-F"))
            or seg[i].startswith(("--message=", "-m"))
            for i in hits
        )
    if head == "gh" and seg[1:2] == ["pr"] and seg[2:3] in (["create"], ["edit"]):
        return all(
            (i > 0 and seg[i - 1] in ("--title", "--body"))
            or seg[i].startswith(("--title=", "--body="))
            for i in hits
        )
    return False

def runs_code(seg):
    seg = strip_prefixes(seg)
    if not seg:
        return False
    return os.path.basename(seg[0]) in RUNNERS or seg[0] in LEFTOVER

def direct_flip(seg, d):
    args = seg[3:]
    if any(ready_re.search(a) for a in args):
        emit("bad", "", "", d, " ".join(seg))
        return
    if any(a in ("--help", "-h", "--undo", "--undo=true") for a in args):
        return
    sel = repo = ""
    malformed = False
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-R", "--repo"):
            if i + 1 < len(args):
                repo = args[i + 1]
            else:
                malformed = True
            i += 2
            continue
        if a.startswith("--repo="):
            repo = a[len("--repo="):]
            malformed = malformed or not repo
        elif a.startswith("-R"):
            repo = a[2:].lstrip("=") if a[2:3] == "=" else a[2:]
            malformed = malformed or not repo
        elif a.startswith("-"):
            pass
        elif not sel:
            sel = a
        i += 1
    malformed = malformed or (("-R" in args or "--repo" in args) and not repo)
    text_seg = " ".join(seg)
    if malformed or re.search(r"[$`]", sel + repo):
        emit("bad", sel, repo, d, text_seg)
    else:
        emit("ok", sel, repo, d, text_seg)

def process(text, depth):
    global cwd
    segs = []
    for line in text.splitlines():
        if depth > MAX_DEPTH:
            if ready_re.search(line):
                emit("bad", "", "", cwd, line.strip())
            continue
        if has_subst(line):
            emit("subst", "", "", cwd, line.strip())
        try:
            lex = shlex.shlex(fd_re.sub(lambda m: m.group(1) + FD, line), posix=True, punctuation_chars=True)
            lex.whitespace_split = True
            lex.commenters = ""
            tokens = list(lex)
        except ValueError:
            if ready_re.search(line):
                emit("bad", "", "", cwd, line.strip())
            continue
        for seg in segments(tokens):
            seg = drop_redirects(seg)
            if seg:
                segs.append(seg)
    for idx, raw in enumerate(segs):
        seg = strip_prefixes(raw)
        if not seg:
            continue
        if not ready_re.search(" ".join(raw)):
            if seg[0] == "cd" and len(seg) > 1:
                cwd = os.path.normpath(os.path.join(cwd, os.path.expanduser(seg[1])))
            continue
        if seg[:3] == ["gh", "pr", "ready"]:
            direct_flip(seg, cwd)
        elif os.path.basename(seg[0]) in ("bash", "sh", "zsh") and seg[1:2] == ["-c"] and len(seg) > 2:
            if any(ready_re.search(t) for t in seg[3:]):
                emit("bad", "", "", cwd, " ".join(seg))
            else:
                process(seg[2], depth + 1)
        elif seg[0] == "eval":
            process(" ".join(seg[1:]), depth + 1)
        elif whole_mention_ok(seg) and not any(runs_code(later) for later in segs[idx + 1:]):
            continue
        else:
            emit("bad", "", "", cwd, " ".join(seg))

process(cmd, 0)
print("\n".join(out))
print("done")
' 2>/dev/null)
parse_rc=$?
if [ "$parse_rc" -ne 0 ] || [ "${records##*$'\n'}" != done ]; then
  {
    echo "pr-ready-hygiene-guard: BLOCKED - could not parse this ready invocation."
    echo "- unresolvable invocation (parser failed): $cmd"
  } >&2
  exit 2
fi

norm_repo() {
  python3 -c '
import re, sys
s = sys.argv[1].strip()
m = (re.match(r"^[a-z][a-z0-9+.-]*://(?:[^/@]*@)?[^/]+/([^/]+)/([^/]+?)(?:\.git)?/?$", s, re.I)
     or re.match(r"^(?:[^/@]+@)?[^/:]+:([^/]+)/([^/]+?)(?:\.git)?/?$", s))
if m:
    print((m.group(1) + "/" + m.group(2)).lower())
' "$1" 2>/dev/null
}

pr_field() {
  printf '%s' "$1" | python3 -c '
import json, re, sys
try: d = json.load(sys.stdin)
except Exception: sys.exit(1)
key = sys.argv[1]
if key == "repo":
    m = re.match(r"^https?://[^/]+/([^/]+)/([^/]+)/pull/\d+", d.get("url") or "")
    print((m.group(1) + "/" + m.group(2)) if m else "")
else:
    print(d.get(key) or "")
' "$2" 2>/dev/null
}

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCAN="$hookdir/check-diff-hygiene.sh"

HINT="write the flip plainly, for example: gh pr ready <n> -R <owner>/<repo>"
blocked=0
reasons=""
note() { reasons+="$1"$'\n'; blocked=1; }

while IFS="$SEP" read -r kind sel repoarg dir text; do
  [ -n "$kind" ] || continue
  [ "$kind" != done ] || continue
  if [ "$kind" = subst ]; then
    note "- unresolvable invocation: cannot determine the PR targeted inside a command substitution: $text"$'\n'"  $HINT"
    continue
  fi
  if [ "$kind" = bad ]; then
    note "- unresolvable invocation (variable, substitution or unparseable): $text"$'\n'"  $HINT"
    continue
  fi

  viewargs=(pr view)
  [ -z "$sel" ] || viewargs+=("$sel")
  [ -z "$repoarg" ] || viewargs+=(-R "$repoarg")
  viewargs+=(--json number,url,headRefName,headRefOid,baseRefName)
  info=$(cd "$dir" 2>/dev/null && gh "${viewargs[@]}" 2>/dev/null) || info=""
  num=$(pr_field "$info" number)
  url=$(pr_field "$info" url)
  head=$(pr_field "$info" headRefName)
  oid=$(pr_field "$info" headRefOid)
  base=$(pr_field "$info" baseRefName)
  slug=$(pr_field "$info" repo)
  if [ -z "$num" ] || [ -z "$url" ] || [ -z "$head" ] || [ -z "$oid" ] || [ -z "$base" ] || [ -z "$slug" ]; then
    note "- unresolvable PR for invocation (gh pr view failed in $dir): $text"
    continue
  fi

  if [ ! -x "$SCAN" ]; then
    note "- $url: scanner not installed next to the guard ($SCAN)"
    continue
  fi

  wt=""
  mode=remote
  if git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    origin=$(git -C "$dir" remote get-url origin 2>/dev/null || true)
    if [ "$(norm_repo "$origin")" = "$(printf '%s' "$slug" | tr '[:upper:]' '[:lower:]')" ]; then
      curwt="" curhead="" curbranch=""
      while IFS= read -r wline || [ -n "$wline" ]; do
        case "$wline" in
          "worktree "*) curwt=${wline#worktree }; curhead=""; curbranch="" ;;
          "HEAD "*) curhead=${wline#HEAD } ;;
          "branch "*) curbranch=${wline#branch } ;;
          "")
            if [ "$curbranch" = "refs/heads/$head" ] && [ "$curhead" = "$oid" ]; then wt=$curwt; fi
            ;;
        esac
      done < <(git -C "$dir" worktree list --porcelain 2>/dev/null; echo)
      if [ -n "$wt" ] && ! git -C "$wt" rev-parse --verify -q "origin/$base^{commit}" >/dev/null 2>&1; then
        wt=""
      fi
    fi
  fi

  ghrepo="$slug"
  case "$repoarg" in
    *://*|*:*|*@*) ;;
    */*/*) ghrepo="$repoarg" ;;
  esac

  if [ -n "$wt" ]; then
    mode=local
    out=$("$SCAN" --base "origin/$base" --repo-dir "$wt" --pr "$num" --gh-repo "$ghrepo" --scope all 2>&1); rc=$?
  else
    out=$("$SCAN" --remote --pr "$num" --gh-repo "$ghrepo" 2>&1); rc=$?
  fi

  case "$rc" in
    0) ;;
    1) note "- $url (mode: $mode)"$'\n'"$out" ;;
    *) note "- could not scan $url (mode: $mode)"$'\n'"$out" ;;
  esac
done <<< "$records"

if [ "$blocked" = 1 ]; then
  {
    echo "pr-ready-hygiene-guard: BLOCKED - refusing to flip this PR to ready."
    echo
    printf '%s' "$reasons"
    echo
    echo "Fix the branch and push again, then retry. Do not route around this by"
    echo "editing the PR in the web UI - the violations are in the branch."
  } >&2
  exit 2
fi
exit 0
