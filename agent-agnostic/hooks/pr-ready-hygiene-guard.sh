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

cmd=${cmd//$'\\\n'/}
payload_cwd=$(printf '%s' "$payload" | python3 -c '
import json, sys
try: d = json.load(sys.stdin)
except Exception: sys.exit(0)
print(d.get("cwd") or "")
' 2>/dev/null || true)
startdir="${payload_cwd:-$PWD}"

SEP=$'\x1f'
HINT="write the flip plainly, for example: gh pr ready <n> -R <owner>/<repo>"

printf '%s' "$cmd" | START="$startdir" python3 -c '
import os, re, sys
cmd = sys.stdin.read()
start = os.environ["START"]
RUNNERS = ("bash", "sh", "zsh", "dash", "source", ".")

def wild(token):
    return "$" in token

def collapse(text):
    out = []
    inners = []
    n = len(text)
    i = 0
    while i < n:
        c = text[i]
        if c == "$" and text[i + 1:i + 2] in ("(", "{"):
            opener = text[i + 1]
            closer = ")" if opener == "(" else "}"
            depth = 1
            j = i + 2
            while j < n and depth:
                if text[j] == opener:
                    depth += 1
                elif text[j] == closer:
                    depth -= 1
                j += 1
            inners.append(text[i + 2:j - 1] if depth == 0 else text[i + 2:])
            out.append("$S")
            i = j
        elif c == "\x60":
            j = text.find("\x60", i + 1)
            inners.append(text[i + 1:] if j < 0 else text[i + 1:j])
            out.append("$S")
            i = n if j < 0 else j + 1
        else:
            out.append(c)
            i += 1
    return "".join(out), inners

def has_flip(text, strict=False):
    text = re.sub(r"[\"\x27\\\\]", "", text)
    collapsed, inners = collapse(text)
    toks = [t for t in re.split(r"[\s;&|(){}]+", collapsed) if t]
    sub = (lambda t: False) if strict else wild
    for j, t in enumerate(toks):
        if not (os.path.basename(t) == "gh" or wild(t)):
            continue
        k = j + 1
        while k < len(toks):
            a = toks[k]
            if a in ("-R", "--repo"):
                k += 2
            elif a.startswith("--repo=") or (a.startswith("-R") and len(a) > 2):
                k += 1
            else:
                break
        if k + 1 < len(toks) and (toks[k] == "pr" or sub(toks[k])) and (toks[k + 1] == "ready" or sub(toks[k + 1])):
            if wild(t) and wild(toks[k]) and wild(toks[k + 1]):
                continue
            return True
    return any(has_flip(inner, strict) for inner in inners)

def unquote_separators(text):
    out = []
    quote = ""
    for c in text:
        if quote:
            if c == quote:
                quote = ""
            elif c in ";&|\n()":
                c = " "
        elif c in ("\"", "\x27"):
            quote = c
        out.append(c)
    return "".join(out)

def scripts(text):
    found = []
    for seg in re.split(r"[;&|\n()]+", unquote_separators(text)):
        words = [w for w in re.sub(r"[\"\x27]", "", seg).split() if w]
        while words and re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]):
            words.pop(0)
        if not words:
            continue
        head = words[0]
        if os.path.basename(head) in RUNNERS:
            rest = [w for w in words[1:] if not w.startswith("-")]
            if rest:
                found.append(rest[0])
        elif "/" in head:
            found.append(head)
    return found

if has_flip(cmd):
    sys.exit(10)
for path in scripts(cmd):
    full = os.path.normpath(os.path.join(start, os.path.expanduser(path)))
    try:
        if not os.path.isfile(full) or os.path.getsize(full) > 1048576:
            continue
        with open(full, errors="replace") as fh:
            body = fh.read()
    except OSError:
        continue
    if has_flip(body, strict=True):
        sys.exit(11)
sys.exit(20)
' 2>/dev/null
gate_rc=$?
case "$gate_rc" in
  10) ;;
  11)
    {
      echo "pr-ready-hygiene-guard: BLOCKED - a script run by this command flips a PR to ready."
      echo "  $HINT"
    } >&2
    exit 2
    ;;
  20) exit 0 ;;
  *) ;;
esac
ALLOWED="allowed: a plain flip (optionally after cd <dir> &&, with redirects, chained only to gh pr view), or a single echo/printf/grep/rg/git commit/git log/gh pr create/gh pr edit/progress-log.sh command"

# One record per evaluated invocation: kind SEP selector SEP repo SEP dir SEP text.
records=$(printf '%s' "$cmd" | START="$startdir" python3 -c '
import os, sys
SEP = "\x1f"
SQ = "\x27"
DQ = "\x22"
BQ = "\x60"
start = os.environ["START"]
cmd = sys.stdin.read()
out = []
HELP = ("--help", "-h", "--undo", "--undo=true")
MENTION_HEADS = ("echo", "printf", "grep", "rg")

class Bad(Exception):
    pass

def emit(kind, sel, repo, d, text):
    clean = lambda s: s.replace(SEP, " ").replace("\n", " ")
    out.append(SEP.join([kind, clean(sel), clean(repo), clean(d), clean(text)]))

def tokenize(text):
    if "\n" in text:
        raise Bad
    items = []
    word = []
    have = quoted = skip = False
    n = len(text)
    i = 0

    def flush():
        nonlocal word, have, quoted, skip
        if have:
            if skip:
                skip = False
            else:
                items.append(("w", "".join(word), quoted))
        word, have, quoted = [], False, False

    def op(token):
        flush()
        if skip:
            raise Bad
        items.append(("op", token))

    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if c == SQ:
            j = text.find(SQ, i + 1)
            if j < 0:
                raise Bad
            word.append(text[i + 1:j])
            have = quoted = True
            i = j + 1
        elif c == DQ:
            have = quoted = True
            i += 1
            while True:
                if i >= n:
                    raise Bad
                d = text[i]
                if d == DQ:
                    i += 1
                    break
                if d in ("$", BQ):
                    raise Bad
                if d == "\\":
                    e = text[i + 1:i + 2]
                    if e in ("$", BQ):
                        raise Bad
                    if e in (DQ, "\\"):
                        word.append(e)
                        i += 2
                        continue
                word.append(d)
                i += 1
        elif c in ("\\", "#", "$", BQ, "(", ")", "{", "}"):
            raise Bad
        elif c in (" ", "\t"):
            flush()
            i += 1
        elif c in ("<", ">"):
            if have and not quoted and "".join(word).isdigit():
                word, have = [], False
            else:
                flush()
            if skip:
                raise Bad
            if c == "<":
                if nxt == "<":
                    raise Bad
                i += 1
            else:
                i += 2 if nxt == ">" else 1
                if text[i:i + 1] == "&":
                    i += 1
            skip = True
        elif c == "&":
            if nxt == "&":
                op("&&")
                i += 2
            elif nxt == ">":
                flush()
                if skip:
                    raise Bad
                i += 3 if text[i + 2:i + 3] == ">" else 2
                skip = True
            else:
                raise Bad
        elif c == "|":
            if nxt != "|":
                raise Bad
            op("||")
            i += 2
        elif c == ";":
            op(";")
            i += 1
        else:
            word.append(c)
            have = True
            i += 1
    flush()
    if skip:
        raise Bad
    return items

def to_segments(items):
    segs = []
    cur = []
    for item in items:
        if item[0] == "op":
            if not cur:
                raise Bad
            segs.append((cur, item[1]))
            cur = []
        else:
            cur.append((item[1], item[2]))
    if cur:
        segs.append((cur, None))
    return segs

def bare(words, *literals):
    return len(words) >= len(literals) and all(
        not q and t == lit for (t, q), lit in zip(words, literals)
    )

def parse_args(args, view):
    sel = repo = ""
    skip = False
    i = 0
    while i < len(args):
        a = args[i][0]
        if a in ("-R", "--repo"):
            if i + 1 >= len(args) or not args[i + 1][0]:
                return None
            repo = args[i + 1][0]
            i += 2
            continue
        if a.startswith("--repo="):
            repo = a[len("--repo="):]
            if not repo:
                return None
        elif a.startswith("-R"):
            repo = a[2:][1:] if a[2:3] == "=" else a[2:]
            if not repo:
                return None
        elif view and a in ("--json", "--jq", "-q"):
            if i + 1 >= len(args):
                return None
            i += 2
            continue
        elif view and a.startswith(("--json=", "--jq=")):
            pass
        elif not view and a in HELP:
            skip = True
        elif a.startswith("-") or sel:
            return None
        else:
            sel = a
        i += 1
    return sel, repo, skip

def shape1(segs):
    cwd = start
    flips = []
    for idx, (words, op) in enumerate(segs):
        if bare(words, "cd"):
            if idx != 0 or op != "&&" or len(words) != 2:
                return None
            target = words[1][0]
            if not target or target.startswith("-"):
                return None
            cwd = os.path.normpath(os.path.join(cwd, os.path.expanduser(target)))
        elif bare(words, "gh", "pr", "ready"):
            parsed = parse_args(words[3:], False)
            if parsed is None:
                return None
            flips.append((parsed[0], parsed[1], cwd, " ".join(t for t, _ in words), parsed[2]))
        elif bare(words, "gh", "pr", "view"):
            if parse_args(words[3:], True) is None:
                return None
        else:
            return None
    return flips or None

def is_mention(words):
    head, quoted = words[0]
    if quoted:
        return False
    if head in MENTION_HEADS or os.path.basename(head) == "progress-log.sh":
        return True
    return any(bare(words, *pair) for pair in (
        ("git", "commit"), ("git", "log"), ("gh", "pr", "create"), ("gh", "pr", "edit")))

def shape2(segs):
    mentions = 0
    for words, _ in segs:
        if bare(words, "gh", "pr", "view"):
            if parse_args(words[3:], True) is None:
                return False
        elif is_mention(words):
            mentions += 1
        else:
            return False
    return mentions == 1

try:
    segs = to_segments(tokenize(cmd))
except Bad:
    segs = []
if any(not words for words, _ in segs):
    segs = []

flips = shape1(segs) if segs else None
if flips:
    for sel, repo, d, text, skip in flips:
        if not skip:
            emit("ok", sel, repo, d, text)
elif not (segs and shape2(segs)):
    emit("bad", "", "", start, cmd)

print("\n".join(out))
print("done")
' 2>/dev/null)
parse_rc=$?
if [ "$parse_rc" -ne 0 ] || [ "${records##*$'\n'}" != done ]; then
  {
    echo "pr-ready-hygiene-guard: BLOCKED - could not parse this ready invocation."
    echo "- unresolvable invocation (parser failed): $cmd"
    echo "  $HINT"
    echo "  $ALLOWED"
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

blocked=0
reasons=""
note() { reasons+="$1"$'\n'; blocked=1; }

while IFS="$SEP" read -r kind sel repoarg dir text; do
  [ -n "$kind" ] || continue
  [ "$kind" != done ] || continue
  if [ "$kind" = bad ]; then
    note "- unresolvable invocation: $text"$'\n'"  $HINT"$'\n'"  $ALLOWED"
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
