#!/usr/bin/env bash
# Contract test for the dae run record helpers in agent-agnostic/hooks/dae-run-detect.sh
# and the scratch-baseline format of agent-agnostic/hooks/resolve-scratch.sh.
# Usage: bash tests/dae-run-record-helpers.test.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DETECT="$ROOT/agent-agnostic/hooks/dae-run-detect.sh"
RESOLVE="$ROOT/agent-agnostic/hooks/resolve-scratch.sh"

PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ok() { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1${2:+ -- $2}"; }
check() { # name, command...
  local name="$1"; shift
  if "$@"; then ok "$name"; else bad "$name"; fi
}
check_not() {
  local name="$1"; shift
  if "$@"; then bad "$name"; else ok "$name"; fi
}
eq() { # name, expected, actual
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "expected [$2] got [$3]"; fi
}
sha() { sha256sum "$1" | cut -d' ' -f1; }
sha_str() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }

export XDG_RUNTIME_DIR="$TMP/xdg"
mkdir -p "$XDG_RUNTIME_DIR"
export HOME="$TMP/home"
mkdir -p "$HOME"
unset CLAUDE_SCRATCH_DIR

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

# shellcheck disable=SC1090
source "$DETECT"

make_dirty_repo() { # dir
  local d="$1"
  mkdir -p "$d"
  git -C "$d" init -q
  mkdir -p "$d/sub"
  echo one > "$d/tracked.txt"
  echo two > "$d/sub/inner.txt"
  echo gone > "$d/removed.txt"
  printf 'node_modules/\n' > "$d/.gitignore"
  git -C "$d" add tracked.txt sub/inner.txt removed.txt .gitignore
  git -C "$d" commit -q -m init
  echo changed >> "$d/tracked.txt"
  echo changed2 >> "$d/sub/inner.txt"
  rm "$d/removed.txt"
  echo fresh > "$d/untracked.txt"
  mkdir -p "$d/newdir"
  echo deep > "$d/newdir/deep.txt"
  ln -s tracked.txt "$d/link"
}

# constants and store
eq "idle constant is 720" "720" "$DAE_RUN_IDLE_MIN"
eq "store path under XDG_RUNTIME_DIR" "$XDG_RUNTIME_DIR/dae-run" "$(dae_run_store)"
eq "store path falls back to /tmp" "/tmp/dae-run" "$(XDG_RUNTIME_DIR= dae_run_store)"
eq "run path joins store and id" "$XDG_RUNTIME_DIR/dae-run/abc-1_X" "$(dae_run_path abc-1_X)"

# id validation
LONG129="$(printf 'a%.0s' $(seq 1 129))"
LONG128="$(printf 'a%.0s' $(seq 1 128))"
for badid in "a/b" ".." "../x" "a b" "" "a.b" "$LONG129"; do
  check_not "path rejects id [${badid:0:20}]" dae_run_path "$badid"
  check_not "read rejects id [${badid:0:20}]" dae_run_read "$badid"
  check_not "write rejects id [${badid:0:20}]" dae_run_write "$badid" </dev/null
  check_not "touch rejects id [${badid:0:20}]" dae_run_touch "$badid"
  check_not "clear rejects id [${badid:0:20}]" dae_run_clear "$badid"
done
check "path accepts 128-char id" dae_run_path "$LONG128" >/dev/null
check "path accepts mixed id" dae_run_path "Ab_9-z" >/dev/null

# write then read
printf 'PIPELINE=build\nMODE=building\nNOTE=a=b=c\n' | dae_run_write rec1
check "write returns 0" test $? -eq 0
out="$(dae_run_read rec1)"
eq "read returns written lines" $'PIPELINE=build\nMODE=building\nNOTE=a=b=c' "$out"
eq "store folder mode is 700" "700" "$(stat -c %a "$(dae_run_store)")"
leftovers="$(find "$(dae_run_store)" -type f ! -name 'rec1' ! -name '*.baseline')"
eq "no temp file left behind" "" "$leftovers"
eq "only the record exists after write" "rec1" "$(ls "$(dae_run_store)")"

printf 'A=2\n' | dae_run_write rec1
eq "rewrite replaces record" "A=2" "$(dae_run_read rec1)"
eq "still no temp file after rewrite" "rec1" "$(ls "$(dae_run_store)")"

check_not "read absent record fails" dae_run_read nosuch
check_not "touch absent record fails" dae_run_touch nosuch
check "clear absent record returns 0" dae_run_clear nosuch

# get
data=$'PIPELINE=build\nMODE=building\nNOTE=a=b=c\nMODE=other'
eq "get returns first match" "building" "$(printf '%s\n' "$data" | dae_run_get MODE)"
eq "get returns value after first =" "a=b=c" "$(printf '%s\n' "$data" | dae_run_get NOTE)"
check_not "get absent key fails" bash -c 'source "$1"; printf "A=1\n" | dae_run_get B' _ "$DETECT"

# mode
for p in report proof; do eq "mode $p is look-only" "look-only" "$(dae_run_mode "$p")"; done
for p in build feature bugfix rework migration live diagnosis reconcile document sync ""; do
  eq "mode [$p] is building" "building" "$(dae_run_mode "$p")"
done

# touch and idle expiry
printf 'A=1\n' | dae_run_write exp1
printf 'x\n' > "$(dae_run_path exp1).baseline"
touch -d "11 hours ago" "$(dae_run_path exp1)"
check "record just under idle limit still readable" dae_run_read exp1 >/dev/null
touch -d "13 hours ago" "$(dae_run_path exp1)"
check_not "record past idle limit unreadable" dae_run_read exp1
check_not "expired record removed" test -e "$(dae_run_path exp1)"
check_not "expired baseline removed" test -e "$(dae_run_path exp1).baseline"

printf 'A=1\n' | dae_run_write exp2
touch -d "13 hours ago" "$(dae_run_path exp2)"
dae_run_touch exp2
check "touch returns 0 for existing record" test $? -eq 0
check "touched record readable again" dae_run_read exp2 >/dev/null
age_min=$(( ( $(date +%s) - $(stat -c %Y "$(dae_run_path exp2)") ) / 60 ))
check "touch refreshed mtime" test "$age_min" -lt 5

# clear removes record and baseline
printf 'A=1\n' | dae_run_write clr1
printf 'h /p\n' > "$(dae_run_path clr1).baseline"
dae_run_clear clr1
check "clear returns 0" test $? -eq 0
check_not "clear removes record" test -e "$(dae_run_path clr1)"
check_not "clear removes baseline" test -e "$(dae_run_path clr1).baseline"

# baseline seeding from a dirty repo
REPO="$TMP/repo"
make_dirty_repo "$REPO"
REPO="$(cd "$REPO" && pwd -P)"
BL="$TMP/baseline.txt"
dae_seed_baseline "$REPO" "$BL"
check "seed returns 0" test $? -eq 0
check "baseline file exists" test -f "$BL"
check "tracked modified file listed with sha256" dae_baseline_has "$BL" "$(sha "$REPO/tracked.txt")" "$REPO/tracked.txt"
check "nested modified file listed" dae_baseline_has "$BL" "$(sha "$REPO/sub/inner.txt")" "$REPO/sub/inner.txt"
check "untracked file listed" dae_baseline_has "$BL" "$(sha "$REPO/untracked.txt")" "$REPO/untracked.txt"
check "untracked file in new dir listed individually" dae_baseline_has "$BL" "$(sha "$REPO/newdir/deep.txt")" "$REPO/newdir/deep.txt"
linkhash="link:$(printf '%s' "$(readlink "$REPO/link")" | sha256sum | cut -d' ' -f1)"
linkhash_nl="link:$(readlink "$REPO/link" | sha256sum | cut -d' ' -f1)"
if dae_baseline_has "$BL" "$linkhash" "$REPO/link" || dae_baseline_has "$BL" "$linkhash_nl" "$REPO/link"; then
  ok "symlink listed with link: hash"
else
  bad "symlink listed with link: hash" "$(cat "$BL")"
fi
check_not "deleted path skipped" grep -q "removed.txt" "$BL"
check_not "clean path not listed" grep -q "\.gitignore" "$BL"
check "every line is '<hash> <abs-path>'" bash -c '! grep -vE "^(link:)?[0-9a-f]{64} /" "$1"' _ "$BL"
eq "line count matches dirty files" "5" "$(wc -l < "$BL" | tr -d ' ')"

# baseline_has hit/miss
check "baseline_has hit" dae_baseline_has "$BL" "$(sha "$REPO/untracked.txt")" "$REPO/untracked.txt"
check_not "baseline_has wrong hash misses" dae_baseline_has "$BL" "$(sha_str wrong)" "$REPO/untracked.txt"
check_not "baseline_has wrong path misses" dae_baseline_has "$BL" "$(sha "$REPO/untracked.txt")" "$REPO/other.txt"
check_not "baseline_has missing file misses" dae_baseline_has "$TMP/nonexistent" "$(sha "$REPO/untracked.txt")" "$REPO/untracked.txt"
check_not "baseline_has is exact, not substring" dae_baseline_has "$BL" "$(sha "$REPO/untracked.txt")" "$REPO/untracked.tx"

# gitignore stripped hash
GI="$TMP/gi"
mkdir -p "$GI"
printf 'node_modules/\ndist/\n' > "$GI/.gitignore"
h0="$(dae_gitignore_stripped_hash "$GI")"
check "gitignore hash is 64 hex" bash -c '[[ "$1" =~ ^[0-9a-f]{64}$ ]]' _ "$h0"
printf '\n# dae-pipeline worktrees (workflow-setup.sh)\n.workflows/\n\n# dae-pipeline run dirs, inside each worktree (workflow-setup.sh)\n.artifacts/\n' >> "$GI/.gitignore"
h1="$(dae_gitignore_stripped_hash "$GI")"
eq "gitignore hash unchanged after setup lines" "$h0" "$h1"
printf 'extra-line\n' >> "$GI/.gitignore"
h2="$(dae_gitignore_stripped_hash "$GI")"
check "gitignore hash differs after another line" test "$h2" != "$h1"
EMPTYDIR="$TMP/nogi"
mkdir -p "$EMPTYDIR"
eq "missing gitignore hashes as empty input" "$(printf '' | sha256sum | cut -d' ' -f1)" "$(dae_gitignore_stripped_hash "$EMPTYDIR")"
SETUPONLY="$TMP/setuponly"
mkdir -p "$SETUPONLY"
printf '\n# dae-pipeline worktrees (workflow-setup.sh)\n.workflows/\n\n# dae-pipeline run dirs, inside each worktree (workflow-setup.sh)\n.artifacts/\n' > "$SETUPONLY/.gitignore"
eq "setup-only gitignore hashes as empty input" "$(dae_gitignore_stripped_hash "$EMPTYDIR")" "$(dae_gitignore_stripped_hash "$SETUPONLY")"

# seed record baseline
dae_run_seed_record_baseline "$REPO" seed1
check "seed_record_baseline returns 0" test $? -eq 0
RB="$(dae_run_path seed1).baseline"
check "record baseline file exists" test -f "$RB"
check "record baseline has dirty file line" dae_baseline_has "$RB" "$(sha "$REPO/untracked.txt")" "$REPO/untracked.txt"
eq "record baseline last line is gitignore-stripped hash" "gitignore-stripped $(dae_gitignore_stripped_hash "$REPO")" "$(tail -n 1 "$RB")"
check_not "seed_record_baseline rejects invalid id" dae_run_seed_record_baseline "$REPO" "a/b"
dae_run_clear seed1
check_not "clear removes seeded baseline" test -e "$RB"

# resolve-scratch format unchanged
RS="$TMP/rsrepo"
make_dirty_repo "$RS"
RS="$(cd "$RS" && pwd -P)"
(cd "$RS" && bash "$RESOLVE" --slug s --runid r >"$TMP/rs.out" 2>"$TMP/rs.err")
check "resolve-scratch exits 0" test $? -eq 0
SB="$RS/.artifacts/scratch-baseline"
check "scratch-baseline written" test -f "$SB"
check "scratch-baseline has dirty tracked line" dae_baseline_has "$SB" "$(sha "$RS/tracked.txt")" "$RS/tracked.txt"
check "scratch-baseline has untracked line" dae_baseline_has "$SB" "$(sha "$RS/untracked.txt")" "$RS/untracked.txt"
check_not "scratch-baseline skips deleted path" grep -q "removed.txt" "$SB"
check "scratch-baseline lines are '<hash> <abs-path>'" bash -c '! grep -vE "^(link:)?[0-9a-f]{64} /" "$1"' _ "$SB"
check "progress-log marker written" test -f "$RS/.artifacts/progress-log.md"
check "marker has baseline-sha256 line" grep -q "baseline-sha256:" "$RS/.artifacts/progress-log.md"

# existing functions still defined
for fn in dae_workflows_dir dae_worktree_kind dae_linked_worktree dae_content_hash dae_porcelain_path dae_porcelain_abs dae_main_marker; do
  check "function $fn still defined" declare -F "$fn" >/dev/null
done

echo "passed=$PASS failed=$FAIL"
[ "$FAIL" -eq 0 ]
