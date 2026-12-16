#!/usr/bin/env bash
# Contract test: builder/coder/contract-tester agents carry the Shell rules list.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AG="$REPO_ROOT/agent-agnostic/agents"
BUILDER="$AG/builder.md"
CODER="$AG/coder.md"
CTEST="$AG/contract-tester.md"

FAILED=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILED=1; }
check() { local name="$1"; shift; if "$@"; then pass "$name"; else fail "$name"; fi; }
check_not() { local name="$1"; shift; if "$@"; then fail "$name"; else pass "$name"; fi; }

has() { [ -f "$1" ] && grep -qiE -- "$2" "$1"; }
has_all() { local f="$1"; shift; local p; for p in "$@"; do has "$f" "$p" || return 1; done; }

for f in "$BUILDER" "$CODER" "$CTEST"; do
  check "exists: ${f#$REPO_ROOT/}" test -f "$f"
done
check "positive control: builder names itself" has "$BUILDER" "name:[[:space:]]*builder"
check_not "negative control: absent token" has "$BUILDER" "zz-no-such-token-zz"

for f in "$BUILDER" "$CODER" "$CTEST"; do
  n="$(basename "$f" .md)"
  check "$n has Shell list heading" has "$f" "shell"
  check "$n: absolute paths or git -C, never cd X; cmd" has_all "$f" "git -C" "absolute" "cd "
  check "$n: Bash timeout parameter, never timeout N prefix" has_all "$f" "timeout" "parameter"
  check "$n: Monitor, never sleep/until loops" has_all "$f" "Monitor" "sleep" "until"
  check "$n: no VAR=...; preambles" has "$f" "VAR=|preamble"
  check "$n: Write/Edit, never cat > / tee" has_all "$f" "Write" "Edit" "cat >" "tee"
  check "$n: scratchpad script, not python3 - <<EOF" has_all "$f" "scratchpad" "python3" "<<"
  check "$n: in-place edit flags named" has_all "$f" "sed -i" "awk -i" "perl -i"
  check "$n: Write and Edit named for file changes" has_all "$f" "Write" "Edit"
  check "$n: pgrep -f named" has "$f" "pgrep -f"
  check "$n: wait-loop words while/until named" has_all "$f" "while" "until"
  check "$n: pgrep -f reason (own shell / never ends)" has "$f" "own shell|never ends|never end"
done

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
grep -vi -e "pgrep" -e "sed -i" "$BUILDER" > "$SCRATCH/stripped.md"
check_not "negative control: stripped copy lacks pgrep -f" has "$SCRATCH/stripped.md" "pgrep -f"
check_not "negative control: stripped copy lacks sed -i" has "$SCRATCH/stripped.md" "sed -i"
check "positive control: stripped copy still has Monitor" has "$SCRATCH/stripped.md" "Monitor"

check "builder: no git stash for red-run proof" has_all "$BUILDER" "git stash" "red"
check "builder: stash stack shared" has "$BUILDER" "stash.*shared|shared.*stash"
check "builder: restore recipe checkout HEAD~1" has "$BUILDER" "git -C <child> checkout HEAD~1 --"
check "builder: restore recipe checkout HEAD" has "$BUILDER" "checkout HEAD --"
check "builder: fixed files in recipe" has "$BUILDER" "fixed files"
check "builder: never git reset" has "$BUILDER" "never.*git reset|git reset.*never|not.*git reset"
check "builder: packets get disjoint file sets" has "$BUILDER" "disjoint"
check "builder: shared file owned by exactly one packet" has "$BUILDER" "shared file.*(exactly )?one packet|exactly one packet"
check_not "builder: must not contain 'cd <child>'" grep -qF -- 'cd <child>' "$BUILDER"
check "builder: exit report lists ids of packet agents still running" has "$BUILDER" "still running"
check "builder: exit report mentions ids of packet agents" has "$BUILDER" "ids?.*packet|packet.*ids?"

for f in "$CODER" "$CTEST"; do
  n="$(basename "$f" .md)"
  check_not "$n: no builder-only stash recipe" has "$f" "checkout HEAD~1"
done

exit "$FAILED"
