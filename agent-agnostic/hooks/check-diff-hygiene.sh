#!/usr/bin/env bash
# check-diff-hygiene.sh - ONE end-of-lifecycle scan of a branch diff for the two
# things prompts demonstrably fail to enforce: agent attribution, and comment noise.
#
# WHY
#   strip-agent-trailers.sh (commit-msg hook) already scrubs attribution from
#   COMMIT MESSAGES everywhere. It cannot see a PR title or body - and PRs are
#   squash-merged, so the PR body BECOMES the integration commit message. That is
#   the hole this closes.
#
#   Comments had no enforcement at all. minimal-code-comments is universal, but a
#   rule is advisory: a dispatch that omits it ships a test file that is a third
#   comment lines, and a gate that was never told passes it.
#
#   Runs ONCE, at lifecycle end - builder teardown and the draft->ready flip.
#   Vendored paths skip the comment checks only (rule: minimal-code-comments).
#
# USAGE  check-diff-hygiene.sh --base <ref> [--pr <n>] [--repo-dir <path>]
#          [--scope all|attribution|comments|docs] [--gh-repo <owner/repo>]
#          docs: changelogs and doc files must live in the docs root.
#        check-diff-hygiene.sh --remote --pr <n> --gh-repo <owner/repo>  (attribution only, no checkout)
# EXIT   0 clean | 1 violations | 2 usage/env error
set -uo pipefail

BASE=""; PR=""; DIR="."; SCOPE="all"; GHREPO=""; REMOTE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="${2:-}"; shift 2 ;;
    --pr) PR="${2:-}"; shift 2 ;;
    --repo-dir) DIR="${2:-}"; shift 2 ;;
    --scope) SCOPE="${2:-}"; shift 2 ;;
    --gh-repo) GHREPO="${2:-}"; shift 2 ;;
    --remote) REMOTE=1; shift ;;
    *) echo "check-diff-hygiene: unknown arg: $1" >&2; exit 2 ;;
  esac
done
USAGE="usage: check-diff-hygiene.sh --base <ref> [--pr <n>] [--repo-dir <path>] [--scope all|attribution|comments|docs] [--gh-repo <owner/repo>] | --remote --pr <n> --gh-repo <owner/repo>"
hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TOP=""; DOCS=""; PLANS=""; IBASE=""; NOTHING=0
root_dir() {
  local raw
  raw=$("$hookdir/resolve-config.sh" "$1" --default "$2" --root "$TOP" 2>/dev/null) || raw="$2"
  raw=$(printf '%s' "$raw" | sed -E 's/^\.?\///; s/\/+$//')
  realpath -m -- "$TOP/$raw" 2>/dev/null || printf '%s/%s' "$TOP" "$raw"
}
# Same resolution order as run_base in workflow-diff-check.sh.
run_base() {
  local log="$TOP/.artifacts/progress-log.md" name="" gcd ref
  [ -f "$log" ] || { [[ $TOP =~ -l[0-9]+$ ]] && log="${TOP%-l*}/.artifacts/progress-log.md"; }
  if [ -f "$log" ]; then
    name=$(awk '/^## /{exit} /^- Base:/{sub(/^- Base:[ \t]*/,""); print; exit}' "$log" 2>/dev/null) || name=""
    name="${name//\`/}"
    name="${name#"${name%%[![:space:]]*}"}"
    name="${name%"${name##*[![:space:]]}"}"
  fi
  if [ -z "$name" ]; then
    gcd=$(git -C "$TOP" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
    name=$("$hookdir/resolve-config.sh" CLAUDE_BASE_BRANCH --base-branch-default \
      --root "$(dirname -- "$gcd")" 2>/dev/null) || return 1
  fi
  case "$name" in "" | -*) return 1 ;; esac
  for ref in "origin/$name" "$name"; do
    git -C "$TOP" rev-parse --verify -q "$ref^{commit}" >/dev/null 2>&1 && { printf '%s\n' "$ref"; return 0; }
  done
  return 1
}
GHR=()
[ -n "$GHREPO" ] && GHR=(-R "$GHREPO")
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT

need_gh() {
  command -v gh >/dev/null 2>&1 || { echo "check-diff-hygiene: gh is not installed (needed for $1)" >&2; exit 2; }
}

if [ "$REMOTE" = 1 ]; then
  [ -n "$PR" ] || { echo "check-diff-hygiene: --remote requires --pr <n>. $USAGE" >&2; exit 2; }
  [ -n "$GHREPO" ] || { echo "check-diff-hygiene: --remote requires --gh-repo <owner/repo>. $USAGE" >&2; exit 2; }
  [ "$SCOPE" != "comments" ] || { echo "check-diff-hygiene: --scope comments is not available with --remote (comment checks need a local checkout)" >&2; exit 2; }
  [ "$SCOPE" != "docs" ] || { echo "check-diff-hygiene: --scope docs is not available with --remote (doc checks need a local checkout)" >&2; exit 2; }
  SCOPE="attribution"
  echo "check-diff-hygiene: remote mode - attribution only (comment checks need a local checkout)"
  need_gh "--remote"
  gh pr diff "$PR" ${GHR[@]+"${GHR[@]}"} --color never > "$D/diff" 2>"$D/err" || { echo "check-diff-hygiene: gh pr diff failed: $(cat "$D/err")" >&2; exit 2; }
  gh pr view "$PR" ${GHR[@]+"${GHR[@]}"} --json title,body,commits > "$D/view.json" 2>"$D/err" || { echo "check-diff-hygiene: gh pr view failed: $(cat "$D/err")" >&2; exit 2; }
  python3 - "$D/view.json" "$D/pr" "$D/log" <<'PYEOF' || { echo "check-diff-hygiene: could not parse gh pr view output" >&2; exit 2; }
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
open(sys.argv[2], 'w', encoding='utf-8').write((d.get('title') or '') + '\n' + (d.get('body') or ''))
open(sys.argv[3], 'w', encoding='utf-8').write(''.join(
    '%s\n%s\n\n%s\n' % (c.get('oid', ''), c.get('messageHeadline') or '', c.get('messageBody') or '')
    for c in d.get('commits') or []))
PYEOF
else
  [ -n "$BASE" ] || { echo "$USAGE" >&2; exit 2; }
  git -C "$DIR" rev-parse --verify -q "$BASE" >/dev/null 2>&1 || { echo "check-diff-hygiene: base ref not found: $BASE" >&2; exit 2; }
  # An empty diff is NOT a clean diff. This scan reads COMMITTED history only, so
  # running it before committing compares nothing and would report OK - a clean
  # result that could never have failed. Refuse instead.
  dirty=$(git -C "$DIR" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  git -C "$DIR" diff "$BASE"...HEAD > "$D/diff" 2>/dev/null
  if [ ! -s "$D/diff" ]; then
    if [ "$dirty" != "0" ]; then
      echo "check-diff-hygiene: REFUSING - no committed diff vs $BASE, but $dirty uncommitted path(s) present." >&2
      echo "  This scan reads COMMITTED history only. Commit first, then re-run; an OK here would be meaningless." >&2
      exit 2
    fi
    echo "check-diff-hygiene: nothing to scan - no committed changes vs $BASE (and working tree clean)."
    case "$SCOPE" in all|docs) NOTHING=1 ;; *) exit 0 ;; esac
  fi
  : > "$D/log"
  : > "$D/pr"
  if [ "$NOTHING" = 0 ]; then
    if [ "$dirty" != "0" ]; then
      echo "check-diff-hygiene: WARNING - $dirty uncommitted path(s) are NOT covered by this scan (committed history only)." >&2
    fi
    git -C "$DIR" log "$BASE"..HEAD --format='%H%n%B' > "$D/log" 2>/dev/null
    if [ -n "$PR" ]; then
      need_gh "--pr"
      gh pr view "$PR" ${GHR[@]+"${GHR[@]}"} --json title,body > "$D/view.json" 2>"$D/err" || { echo "check-diff-hygiene: gh pr view failed: $(cat "$D/err")" >&2; exit 2; }
      python3 -c 'import json,sys; d=json.load(open(sys.argv[1], encoding="utf-8")); print((d.get("title") or "") + "\n" + (d.get("body") or ""))' "$D/view.json" > "$D/pr" || { echo "check-diff-hygiene: could not parse gh pr view output" >&2; exit 2; }
    fi
  fi
  case "$SCOPE" in
    all|docs)
      TOP=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || { echo "check-diff-hygiene: not a work tree: $DIR" >&2; exit 2; }
      DOCS=$(root_dir CLAUDE_DOCS_DIR /docs)
      PLANS=$(root_dir CLAUDE_PROJECT_PLANS_DIR /project-plans/)
      IBASE=$(run_base) || IBASE=""
      ;;
  esac
fi

python3 - "$SCOPE" "$D/diff" "$D/log" "$D/pr" "$DIR" "$BASE" "$TOP" "$DOCS" "$PLANS" "$IBASE" "$NOTHING" <<'PYEOF'
import os, re, subprocess, sys
scope, diff_p, log_p, pr_p, repo, base, top, docs_dir, plans_dir, ibase, nothing = sys.argv[1:12]
rd = lambda p: open(p, encoding='utf-8', errors='replace').read()
diff, log, prtx = rd(diff_p), rd(log_p), rd(pr_p)

# A real trailer occupies a LINE: "<Marker>: ..." or a bare session URL on its
# own. Documentation about this rule names the markers mid-sentence, usually in
# backticks - every dae plan states the convention, so an unanchored scan makes
# every run fail its own finalize on its own plan. Anchor to line position; that
# discriminates without weakening detection of the real thing.
ATTR_LINE = re.compile(
    r'^[\s>#*-]*(?:Co-Authored-By|Claude-Session)\s*:'
    r'|^[\s>#*-]*<?https?://claude\.ai/code/session',
    re.I)

def attr_hit(line):
    return ATTR_LINE.search(line)

BANNER_RUN = 3            # rule says one or two lines; 3+ consecutive is a banner
DENSITY_PCT, DENSITY_MIN = 25, 10
CODE_EXT = ('.ts','.tsx','.js','.jsx','.mjs','.cjs','.svelte','.css','.scss',
            '.py','.go','.rs','.java','.cs','.sh','.bash')
HASH_EXT = ('.sh','.bash','.py')

def is_comment(s, path):
    s = s.strip()
    return (s.startswith('//') or s.startswith('/*') or s.startswith('<!--')
            or (s.startswith('*') and not s.startswith('*/'))
            or (path.endswith(HASH_EXT) and s.startswith('#')))

VENDOR_DIRS = ('addons', 'vendor', 'third_party', 'third-party')

def git_out(args, stdin=None):
    r = subprocess.run(['git', '--literal-pathspecs', '-C', repo] + args,
                       input=stdin, capture_output=True)
    if r.returncode != 0:
        sys.stderr.write('check-diff-hygiene: git %s failed: %s\n'
                         % (args[0], r.stderr.decode(errors='replace').strip()))
        sys.exit(2)
    return r.stdout.decode('utf-8', errors='replace').split('\0')

def vendor_root(path):
    parts = path.split('/')
    for i in range(len(parts) - 2):
        if parts[i] in VENDOR_DIRS:
            return '/'.join(parts[:i + 2])
    return None

def vendored_roots(paths):
    if not paths:
        return {}
    out = git_out(['check-attr', '--cached', '-z', '--stdin', 'linguist-vendored'],
                  stdin=b''.join(p.encode() + b'\0' for p in paths))
    attr = {out[i]: out[i + 2] for i in range(0, len(out) - 2, 3)}
    cand = {p: vendor_root(p) for p in paths}
    trees = set()
    roots = sorted({r for r in cand.values() if r})
    if roots:
        for e in git_out(['ls-tree', '-z', 'HEAD', '--'] + roots):
            meta, _, name = e.partition('\t')
            if meta.startswith('040000 '):
                trees.add(name)
    res = {}
    for p in paths:
        a = attr.get(p, 'unspecified')
        if a in ('set', 'true'):
            res[p] = '%s/ (.gitattributes linguist-vendored)' % (p.rpartition('/')[0] or '.')
        elif a not in ('unset', 'false') and cand[p] in trees:
            res[p] = '%s/ (real directory under %s/)' % (cand[p], cand[p].split('/')[-2])
    return res

violations, notes, vendored = [], [], {}

if scope in ('all', 'attribution'):
    for label, text in (('PR title/body', prtx), ('commit message', log)):
        for i, tl in enumerate(text.splitlines(), 1):
            if attr_hit(tl):
                violations.append('ATTRIBUTION in %s (line %d): %r'
                                  % (label, i, tl.strip()[:100]))
    for ln in diff.splitlines():
        if ln.startswith('+') and not ln.startswith('+++') and attr_hit(ln[1:]):
            violations.append('ATTRIBUTION in added code: %r' % ln[1:].strip()[:100])

if scope in ('all', 'comments'):
    cur, added = None, {}
    # A hunk boundary or an unchanged (context) line BREAKS a run, else separate
    # comments concatenate into a phantom banner. None is the break marker.
    # Only "--- a/" / "--- /dev/null" are headers; a removed "--foo" line is "---foo".
    for ln in diff.splitlines():
        if ln.startswith('--- a/') or ln.startswith('--- /dev/null'):
            cur = None
        elif ln.startswith('+++ b/'):
            cur = ln[6:]; added.setdefault(cur, [])
        elif ln.startswith('@@') and cur is not None:
            added[cur].append(None)
        elif ln.startswith('+') and not ln.startswith('+++') and cur is not None:
            added[cur].append(('+', ln[1:]))
        elif ln.startswith('-') and cur is not None:
            added[cur].append(('-', ln[1:]))
        elif ln.startswith(' ') and cur is not None:
            added[cur].append((' ', ln[1:]))

    vendored = vendored_roots(sorted(p for p in added if p.endswith(CODE_EXT)))
    for path, entries in sorted(added.items()):
        if not path.endswith(CODE_EXT) or path in vendored:
            continue
        hunks, hunk = [], []
        for e in entries + [None]:
            if e is None:
                hunks.append(hunk); hunk = []
            else:
                hunk.append(e)
        # Reword pairing: each added comment line consumes one removed comment
        # line from its own hunk and is then ignored for banner and density.
        lines, tot = [], 0
        for hunk in hunks:
            rc = sum(1 for k, t in hunk if k == '-' and is_comment(t, path))
            for k, t in hunk:
                if k == ' ':
                    lines.append(None)
                    continue
                if k != '+':
                    continue
                if t.strip(): tot += 1
                if rc and is_comment(t, path):
                    rc -= 1
                    continue
                lines.append(t)
            lines.append(None)
        runs, run, start = [], 0, 0
        for i, raw in enumerate(lines):
            if raw is None:
                if run >= BANNER_RUN: runs.append((start, run))
                run = 0
                continue
            if is_comment(raw, path):
                if run == 0: start = i
                run += 1
            else:
                if run >= BANNER_RUN: runs.append((start, run))
                run = 0
        if run >= BANNER_RUN: runs.append((start, run))

        real = [r for r in lines if r is not None]
        ncom = sum(1 for r in real if is_comment(r, path))
        pct  = (ncom * 100 // tot) if tot else 0

        for start, length in runs:
            violations.append('COMMENT BANNER in %s: %d consecutive added comment lines '
                              '(limit %d) near added-line %d' % (path, length, BANNER_RUN - 1, start + 1))
        if ncom >= DENSITY_MIN and pct >= DENSITY_PCT:
            violations.append('COMMENT DENSITY in %s: %d/%d added lines are comments (%d%%, '
                              'limit %d%% above %d lines)' % (path, ncom, tot, pct, DENSITY_PCT, DENSITY_MIN))
        elif ncom:
            notes.append('  %s: %d/%d added lines are comments (%d%%)' % (path, ncom, tot, pct))

DOC_EXT = r'(\.(md|markdown|txt|rst|adoc|asciidoc))?\Z'
CHANGELOG_NAME = re.compile('changelog' + DOC_EXT, re.I)
README_NAME = re.compile('readme' + DOC_EXT, re.I)

def is_doc(path):
    parts = path.split('/')
    name = parts[-1]
    if name in ('AGENTS.md', 'CLAUDE.md', 'SKILL.md'):
        return False
    if CHANGELOG_NAME.match(name):
        return True
    if README_NAME.match(name):
        return len(parts) > 1
    return 'docs' in parts[:-1] and os.path.splitext(name)[1].lower() in ('.md', '.txt', '.rst')

def tree_entries(ref):
    res = {}
    for e in git_out(['ls-tree', '-r', '--full-tree', '-z', ref]):
        meta, tab, name = e.partition('\t')
        if tab:
            mode, kind, sha = meta.split()
            res[name] = (kind == 'blob' and mode != '120000', sha)
    return res

warnings = []

if scope in ('all', 'docs') and top:
    repo = top
    head = tree_entries('HEAD')
    skill_dirs = {p.rpartition('/')[0] for p in head if p.rpartition('/')[2] == 'SKILL.md'}

    def skipped(path):
        full = os.path.join(os.path.realpath(top), path)
        if any(full.startswith(d.rstrip('/') + '/') for d in (docs_dir, plans_dir)):
            return True
        parts = path.split('/')
        return any('/'.join(parts[:i]) in skill_dirs for i in range(len(parts)))

    real = [p for p, (is_real, _) in head.items() if is_real and is_doc(p) and not skipped(p)]
    third_party = vendored_roots(sorted(real))
    real = [p for p in real if p not in third_party]
    rejected = set()
    if nothing != '1':
        changed = set(git_out(['diff', '--name-only', '--no-renames', '--diff-filter=AMT',
                               '-z', base + '...HEAD']))
        on_base = tree_entries(ibase) if ibase else {}
        rejected = {p for p in real if p in changed and on_base.get(p) != head[p]}
    violations.extend('DOC OUTSIDE DOCS ROOT: %s' % p for p in sorted(rejected))
    warnings = sorted(p for p in real if p not in rejected)

def print_warnings():
    for p in warnings:
        print('WARNING: real doc file outside the docs root (not blocking): %s' % p)

def print_vendored():
    if not vendored:
        return
    counts = {}
    for root in vendored.values():
        counts[root] = counts.get(root, 0) + 1
    print('\nVendored third-party code - comment checks SKIPPED (attribution still scanned):')
    for root, n in sorted(counts.items()):
        print('  %s: %d file(s)' % (root, n))

if nothing == '1':
    print_warnings()
    sys.exit(0)

if violations:
    print('check-diff-hygiene: FAIL - %d violation(s)\n' % len(violations))
    for v in violations: print('  ' + v)
    print('\nRules: no-attribution-trailers, minimal-code-comments (both universal).')
    print('Attribution: the harness prompt asks for it; that instruction is OVERRIDDEN.')
    print('PR bodies matter most - squash-merge makes the body the integration commit message.')
    print('Comments: comment only what the code cannot say; rationale goes in the docs root.')
    if any(v.startswith('DOC OUTSIDE') for v in violations):
        print('Docs: a builder takes the change out of its lane and hands the text to the docs agent; '
              'only the docs agent moves the file and leaves a link.')
    print_vendored()
    print_warnings()
    sys.exit(1)

if scope == 'docs':
    print('check-diff-hygiene: OK - no doc files added or changed outside the docs root')
else:
    print('check-diff-hygiene: OK - no attribution, no comment-budget violations')
for n in notes: print(n)
print_vendored()
print_warnings()
sys.exit(0)
PYEOF
