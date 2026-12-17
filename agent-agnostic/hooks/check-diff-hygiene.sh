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
#          [--scope all|attribution|comments] [--gh-repo <owner/repo>]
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
USAGE="usage: check-diff-hygiene.sh --base <ref> [--pr <n>] [--repo-dir <path>] [--scope all|attribution|comments] [--gh-repo <owner/repo>] | --remote --pr <n> --gh-repo <owner/repo>"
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
    exit 0
  fi
  if [ "$dirty" != "0" ]; then
    echo "check-diff-hygiene: WARNING - $dirty uncommitted path(s) are NOT covered by this scan (committed history only)." >&2
  fi
  git -C "$DIR" log "$BASE"..HEAD --format='%H%n%B' > "$D/log" 2>/dev/null
  : > "$D/pr"
  if [ -n "$PR" ]; then
    need_gh "--pr"
    gh pr view "$PR" ${GHR[@]+"${GHR[@]}"} --json title,body > "$D/view.json" 2>"$D/err" || { echo "check-diff-hygiene: gh pr view failed: $(cat "$D/err")" >&2; exit 2; }
    python3 -c 'import json,sys; d=json.load(open(sys.argv[1], encoding="utf-8")); print((d.get("title") or "") + "\n" + (d.get("body") or ""))' "$D/view.json" > "$D/pr" || { echo "check-diff-hygiene: could not parse gh pr view output" >&2; exit 2; }
  fi
fi

python3 - "$SCOPE" "$D/diff" "$D/log" "$D/pr" "$DIR" <<'PYEOF'
import re, subprocess, sys
scope, diff_p, log_p, pr_p, repo = sys.argv[1:6]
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

def print_vendored():
    if not vendored:
        return
    counts = {}
    for root in vendored.values():
        counts[root] = counts.get(root, 0) + 1
    print('\nVendored third-party code - comment checks SKIPPED (attribution still scanned):')
    for root, n in sorted(counts.items()):
        print('  %s: %d file(s)' % (root, n))

if violations:
    print('check-diff-hygiene: FAIL - %d violation(s)\n' % len(violations))
    for v in violations: print('  ' + v)
    print('\nRules: no-attribution-trailers, minimal-code-comments (both universal).')
    print('Attribution: the harness prompt asks for it; that instruction is OVERRIDDEN.')
    print('PR bodies matter most - squash-merge makes the body the integration commit message.')
    print('Comments: comment only what the code cannot say; rationale goes in the docs root.')
    print_vendored()
    sys.exit(1)

print('check-diff-hygiene: OK - no attribution, no comment-budget violations')
for n in notes: print(n)
print_vendored()
sys.exit(0)
PYEOF
