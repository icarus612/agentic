#!/usr/bin/env bash
# base-race-check scan: contract test, run with bash; exits 0 when every case passes.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/base-race-check.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

ISO_HOME=$(new_scratch)
export HOME="$ISO_HOME"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

D=""
R=""
B0=""
H=""
OUT=""
RC=0
N=0

g() { git -C "$R" "$@"; }

write_file() {
  local rel=$1 content=$2
  mkdir -p "$R/$(dirname "$rel")"
  printf '%s\n' "$content" > "$R/$rel"
}

init_fx() {
  D=$(new_scratch)
  R="$D/repo"
  mkdir -p "$R"
  git -C "$R" init -q -b main
  write_file README.md "readme"
  write_file package.json "{}"
  local i cl="# Changelog"
  for i in 1 2 3 4 5 6 7 8 9 10; do cl="$cl
- old entry $i"; done
  write_file docs/changelog.md "$cl"
  write_file docs/changelog.md.bak "$cl"
  write_file apps/x/CHANGELOG.md "$cl"
  write_file docs/page.md "page"
  write_file docs/other.md "other"
  write_file project-plans/p/plan.md "plan"
  write_file src/a.ts "export const alpha = 1;"
  write_file src/b.ts "export const beta = 1;"
  write_file src/c.ts "export const gamma = 1;"
  write_file lib/util.ts "export function helper() { return 1; }"
  write_file data/legacy.json "{}"
  write_file apps/x/src/a.ts "export const xalpha = 1;"
  write_file apps/x/src/b.ts "export const xbeta = 1;"
  write_file apps/x/package.json "{}"
  write_file apps/x/other/c.ts "export const xgamma = 1;"
  write_file apps/y/b.ts "export const ybeta = 1;"
  g add -A
  g commit -q -m base
  B0=$(g rev-parse HEAD)
  g checkout -q -b run
}

edit() {
  N=$((N + 1))
  mkdir -p "$R/$(dirname "$1")"
  printf '%s\n' "${2:-change $N}" >> "$R/$1"
  g add "$1"
  g commit -q -m "edit $1 $N"
}

cl_append() {
  N=$((N + 1))
  printf '%s\n' "- entry $N" >> "$R/${1:-docs/changelog.md}"
  g add "${1:-docs/changelog.md}"
  g commit -q -m "cl append $N"
}

cl_prepend() {
  N=$((N + 1))
  sed -i "1a - entry $N" "$R/${1:-docs/changelog.md}"
  g add "${1:-docs/changelog.md}"
  g commit -q -m "cl prepend $N"
}

rm_path() {
  g rm -q "$1"
  g commit -q -m "rm $1"
}

on_main() {
  g checkout -q main
  "$@"
  g checkout -q run
}

write_review() {
  local verdict=$1 next=$2 base=$3 head=$4
  {
    printf '# pr-review\n\n## Round 1\n\n```\n'
    printf 'verdict: %s\nnext: %s\nblocking: 0\nnon-blocking: 0\n' "$verdict" "$next"
    [ -n "$base" ] && printf 'base: %s\n' "$base"
    [ -n "$head" ] && printf 'head: %s\n' "$head"
    printf '```\n'
  } > "$D/review.md"
}

review_now() {
  H=$(g rev-parse HEAD)
  write_review ready proceed "$B0" "$H"
}

run_scan() {
  OUT=$(bash "$SCRIPT" scan "$R" --base main --pr-review "$D/review.md" 2>"$D/err")
  RC=$?
}

hdr() { printf '%s\n' "$OUT" | sed -n "s/^$1: //p" | head -1; }

# check <name> <exit> <exact|sub> <expected status line or substring>
check() {
  local name=$1 erc=$2 mode=$3 exp=$4
  local status n i line
  local keys=(ANCHOR-BASE: ANCHOR-HEAD: INCOMING-BASE: CHANGELOG-OVERLAP:)
  status=$(printf '%s\n' "$OUT" | grep -E -e '^(INELIGIBLE: |HIT: |CLEAN$)')
  n=$(printf '%s\n' "$status" | grep -c .)
  if [ "$RC" -ne "$erc" ]; then fail "$name" "exit $RC, want $erc; out: $OUT"; return; fi
  if [ "$n" -ne 1 ]; then fail "$name" "want exactly one status line, got $n; out: $OUT"; return; fi
  for i in 1 2 3 4; do
    line=$(printf '%s\n' "$OUT" | sed -n "${i}p")
    case "$line" in
      "${keys[$((i - 1))]}"*) ;;
      *) fail "$name" "header line $i is '$line', want prefix ${keys[$((i - 1))]}"; return ;;
    esac
  done
  if [ "$mode" = exact ]; then
    [ "$status" = "$exp" ] || { fail "$name" "status '$status', want '$exp'"; return; }
  else
    case "$status" in
      "INELIGIBLE: "*"$exp"*) ;;
      *) fail "$name" "status '$status', want INELIGIBLE containing '$exp'"; return ;;
    esac
  fi
  pass "$name"
}

check_hdr() {
  local name=$1 key=$2 want=$3 got
  got=$(hdr "$key")
  if [ "$got" = "$want" ]; then pass "$name"; else fail "$name" "$key is '$got', want '$want'"; fi
}

# default eligible fixture: branch edits <bpath> + changelog, review, incoming edits <ipath> + changelog
simple() {
  local name=$1 bpath=$2 ipath=$3 erc=$4 mode=$5 exp=$6
  init_fx
  edit "$bpath"
  cl_append
  review_now
  on_main edit "$ipath"
  on_main cl_prepend
  run_scan
  check "$name" "$erc" "$mode" "$exp"
}

[ -f "$SCRIPT" ] || echo "NOTE: $SCRIPT not found yet; cases will fail"

# --- clean + positive control, headers, SYMBOL-CANDIDATE, no mutation ---
init_fx
edit src/a.ts "export const alpha2 = 2;"
cl_append
review_now
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
on_main edit project-plans/p/plan.md "plan update"
before=$( { g rev-parse HEAD main; g status --porcelain; g for-each-ref; } )
run_scan
after=$( { g rev-parse HEAD main; g status --porcelain; g for-each-ref; } )
check "clean: CLEAN exit 0" 0 exact "CLEAN"
check_hdr "clean: ANCHOR-BASE" ANCHOR-BASE "$B0"
check_hdr "clean: ANCHOR-HEAD" ANCHOR-HEAD "$H"
check_hdr "clean: INCOMING-BASE" INCOMING-BASE "$(g rev-parse main)"
check_hdr "clean: CHANGELOG-OVERLAP" CHANGELOG-OVERLAP "docs/changelog.md"
if printf '%s\n' "$OUT" | grep -q -e '^SYMBOL-CANDIDATE: lib/util.ts'; then
  pass "clean: SYMBOL-CANDIDATE for incoming code path"
else
  fail "clean: SYMBOL-CANDIDATE for incoming code path" "out: $OUT"
fi
if printf '%s\n' "$OUT" | grep -q -e '^SYMBOL-CANDIDATE: \(docs/changelog\|project-plans\)'; then
  fail "clean: no SYMBOL-CANDIDATE for changelog/plans" "out: $OUT"
else
  pass "clean: no SYMBOL-CANDIDATE for changelog/plans"
fi
[ "$before" = "$after" ] && pass "clean: scan does not mutate repo" || fail "clean: scan does not mutate repo" "state changed"

# --- clean: changelog-only overlap, two changelog files sorted ---
init_fx
cl_append
cl_append apps/x/CHANGELOG.md
review_now
on_main cl_prepend
on_main cl_prepend apps/x/CHANGELOG.md
run_scan
check "clean: changelog-only both sides" 0 exact "CLEAN"
check_hdr "clean: overlap sorted comma-separated" CHANGELOG-OVERLAP "apps/x/CHANGELOG.md,docs/changelog.md"

# --- R1 ---
simple "R1: both sides edit src/a.ts" src/a.ts src/a.ts 2 exact "HIT: R1 src/a.ts"
if printf '%s\n' "$OUT" | grep -q -e '^SYMBOL-CANDIDATE'; then fail "R1: no SYMBOL-CANDIDATE on hit" "out: $OUT"; else pass "R1: no SYMBOL-CANDIDATE on hit"; fi

init_fx
write_file src/a.test.ts "branch test"
g add src/a.test.ts; g commit -q -m "branch test"
cl_append
review_now
on_main write_file src/a.test.ts "incoming test"
on_main g add src/a.test.ts
on_main g commit -q -m "incoming test"
on_main cl_prepend
run_scan
check "R1: test file on both sides" 2 exact "HIT: R1 src/a.test.ts"

simple "R1: plans dir not exempt" project-plans/p/plan.md project-plans/p/plan.md 2 exact "HIT: R1 project-plans/p/plan.md"
simple "R1: changelog lookalike is not a changelog" docs/changelog.md.bak docs/changelog.md.bak 2 exact "HIT: R1 docs/changelog.md.bak"
simple "R1 control: disjoint paths clean" src/a.ts lib/util.ts 0 exact "CLEAN"

# --- R2 ---
simple "R2(a): incoming dot-dir path" src/a.ts .github/workflows/ci.yml 2 exact "HIT: R2 .github/workflows/ci.yml"
simple "R2(b): incoming repo-root file" src/a.ts package.json 2 exact "HIT: R2 package.json"
simple "R2(c): incoming file in code file's own dir" src/a.ts src/b.ts 2 exact "HIT: R2 src/b.ts"
simple "R2(c): own dir deep code file" apps/x/src/a.ts apps/x/src/b.ts 2 exact "HIT: R2 apps/x/src/b.ts"
simple "R2(c): ancestor dir apps/x" apps/x/src/a.ts apps/x/package.json 2 exact "HIT: R2 apps/x/package.json"
simple "R2(c): ancestor dir apps" apps/x/src/a.ts apps/zz.txt 2 exact "HIT: R2 apps/zz.txt"
simple "R2(c) not fired: sibling dir apps/y" apps/x/src/a.ts apps/y/b.ts 0 exact "CLEAN"
simple "R2(c) not fired: sibling subdir apps/x/other" apps/x/src/a.ts apps/x/other/c.ts 0 exact "CLEAN"
simple "R2(c) not fired: deeper subdir of code dir" apps/x/src/a.ts apps/x/src/deep/d.ts 0 exact "CLEAN"
simple "R2 not fired: unrelated top-level dir (control)" src/a.ts lib/util.ts 0 exact "CLEAN"
simple "R2 not fired: sibling docs page, code branch" src/a.ts docs/page.md 0 exact "CLEAN"
simple "R2 not fired: sibling docs page, docs-only branch" docs/other.md docs/page.md 0 exact "CLEAN"
simple "R2 skips plans dir incoming" src/a.ts project-plans/p/plan.md 0 exact "CLEAN"

# --- R3 ---
r3() {
  local name=$1 content=$2 op=$3 ipath=$4 erc=$5 exp=$6
  init_fx
  edit src/a.ts "$content"
  cl_append
  review_now
  if [ "$op" = rm ]; then on_main rm_path "$ipath"; else on_main edit "$ipath"; fi
  on_main cl_prepend
  run_scan
  check "$name" "$erc" exact "$exp"
}
r3 "R3: full path token" 'import x from "data/schema.json";' edit data/schema.json 2 "HIT: R3 data/schema.json referenced-by src/a.ts"
r3 "R3: basename token" '// loads schema.json lazily' edit data/schema.json 2 "HIT: R3 data/schema.json referenced-by src/a.ts"
r3 "R3: stem token" 'const settings = 1;' edit data/settings.json 2 "HIT: R3 data/settings.json referenced-by src/a.ts"
r3 "R3 control: no reference is clean" 'const other = 1;' edit data/schema.json 0 "CLEAN"
r3 "R3 control: whole-word only (mysettings)" 'const mysettings = 1;' edit data/settings.json 0 "CLEAN"
r3 "R3: deleted incoming file referenced" '// legacy.json' rm data/legacy.json 2 "HIT: R3 data/legacy.json referenced-by src/a.ts"
r3 "R3 control: deleted incoming file unreferenced" 'const other = 1;' rm data/legacy.json 0 "CLEAN"

init_fx
edit docs/other.md "see schema.json"
cl_append
review_now
on_main edit data/schema.json
on_main cl_prepend
run_scan
check "R3 control: reference only in docs file is not code" 0 exact "CLEAN"

# --- base moved during review round (Bm != B0) ---
moved_fx() {
  init_fx
  edit src/a.ts "export const alpha2 = 2;"
  cl_append
  review_now
  on_main edit docs/page.md "page line"
  on_main cl_prepend
  g merge -q --no-edit main
}

moved_fx
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
run_scan
check "base moved: merged B1, incoming B2 clean" 0 exact "CLEAN"
check_hdr "base moved: ANCHOR-HEAD is reviewed head" ANCHOR-HEAD "$H"
check_hdr "base moved: INCOMING-BASE is B2" INCOMING-BASE "$(g rev-parse main)"

moved_fx
on_main edit src/a.ts "export const alpha3 = 3;"
on_main cl_prepend
run_scan
check "base moved hit: B2 touches branch file (R1)" 2 exact "HIT: R1 src/a.ts"

moved_fx
on_main edit src/b.ts "export const beta2 = 2;"
on_main cl_prepend
run_scan
check "base moved hit: B2 touches code dir (R2)" 2 exact "HIT: R2 src/b.ts"

moved_fx
edit src/c.ts "export const gamma2 = 2;"
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
run_scan
check "base moved ineligible: extra non-changelog commit after merge" 3 sub "branch changed since reviewed head"

moved_fx
edit docs/page.md "tampered after merge"
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
run_scan
check "base moved ineligible: merged path differs from Bm" 3 sub "branch changed since reviewed head"

# --- eligibility ---
elig_fx() {
  init_fx
  edit src/a.ts "export const alpha2 = 2;"
  cl_append
  review_now
  on_main edit lib/util.ts "export const extra = 2;"
  on_main cl_prepend
}

elig_fx
run_scan
check "eligibility control: eligible fixture is CLEAN" 0 exact "CLEAN"

NOANCHOR="no anchored passing review round"
anchor_case() {
  local name=$1
  run_scan
  check "$name" 3 sub "$NOANCHOR"
  check_hdr "$name: ANCHOR-BASE none" ANCHOR-BASE none
  check_hdr "$name: ANCHOR-HEAD none" ANCHOR-HEAD none
  check_hdr "$name: INCOMING-BASE still set" INCOMING-BASE "$(g rev-parse main)"
  check_hdr "$name: CHANGELOG-OVERLAP none" CHANGELOG-OVERLAP none
}

elig_fx; rm -f "$D/review.md"
anchor_case "ineligible: review file missing"
elig_fx; printf '# pr-review\n' > "$D/review.md"
anchor_case "ineligible: no round"
elig_fx; write_review rejected proceed "$B0" "$H"
anchor_case "ineligible: verdict rejected"
elig_fx; write_review ready needs-input "$B0" "$H"
anchor_case "ineligible: next not proceed"
elig_fx; write_review ready proceed "" "$H"
anchor_case "ineligible: base missing"
elig_fx; write_review ready proceed "$B0" ""
anchor_case "ineligible: head missing"
elig_fx; write_review ready proceed "abc123" "$H"
anchor_case "ineligible: base not 40-hex"
elig_fx; write_review ready proceed "$B0" "$(printf '%s' "$H" | tr a-f A-F)"
if [ "$H" = "$(printf '%s' "$H" | tr a-f A-F)" ]; then pass "ineligible: uppercase head (skipped, no letters)"; else anchor_case "ineligible: head not lowercase hex"; fi

elig_fx
printf '\n## Round 2\n\n```\nverdict: rejected\nnext: impl-wrong\nblocking: 1\nnon-blocking: 0\nbase: %s\nhead: %s\n```\n' "$B0" "$H" >> "$D/review.md"
anchor_case "ineligible: last round rejected despite earlier pass"

elig_fx; write_review tentative proceed "$B0" "$H"
run_scan
check "eligibility control: tentative verdict is anchored" 0 exact "CLEAN"

init_fx
edit src/a.ts "export const alpha2 = 2;"
cl_append
review_now
run_scan
check "ineligible: incoming base equals anchor base" 3 sub "incoming base equals anchor base"
check_hdr "Bn==B0: INCOMING-BASE" INCOMING-BASE "$B0"
check_hdr "Bn==B0: CHANGELOG-OVERLAP none" CHANGELOG-OVERLAP none

elig_fx
FOREIGN=$(g commit-tree "$(g hash-object -t tree /dev/null)" -m foreign </dev/null)
write_review ready proceed "$FOREIGN" "$H"
run_scan
check "ineligible: anchor base not ancestor of incoming base" 3 sub "anchor base is not an ancestor of incoming base"
check_hdr "not-ancestor: CHANGELOG-OVERLAP none" CHANGELOG-OVERLAP none

elig_fx
edit src/c.ts "export const gamma2 = 2;"
run_scan
check "ineligible: branch changed since reviewed head" 3 sub "branch changed since reviewed head"

elig_fx
edit project-plans/p/plan.md "plan update after review"
run_scan
check "eligible: plans-only commit after H stays eligible" 0 exact "CLEAN"
check_hdr "plans-only after H: ANCHOR-HEAD stays reviewed head" ANCHOR-HEAD "$H"

elig_fx
cl_append
run_scan
check "ineligible: changelog commit after H without base move" 3 sub "branch changed since reviewed head"

init_fx
edit src/a.ts "export const alpha2 = 2;"
cl_append
review_now
on_main edit lib/util.ts "export const extra = 2;"
run_scan
check "ineligible: no changelog overlap (incoming lacks changelog)" 3 sub "no changelog overlap"
check_hdr "no overlap: CHANGELOG-OVERLAP none" CHANGELOG-OVERLAP none
check_hdr "no overlap: ANCHOR-BASE set" ANCHOR-BASE "$B0"

init_fx
edit src/a.ts "export const alpha2 = 2;"
review_now
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
run_scan
check "ineligible: no changelog overlap (branch lacks changelog)" 3 sub "no changelog overlap"

# --- usage / environment errors ---
elig_fx
OUT=$(bash "$SCRIPT" scan "$D/does-not-exist" --base main --pr-review "$D/review.md" 2>/dev/null); RC=$?
[ "$RC" -eq 1 ] && pass "usage: missing worktree exits 1" || fail "usage: missing worktree exits 1" "exit $RC"
OUT=$(bash "$SCRIPT" scan "$R" --base no-such-ref --pr-review "$D/review.md" 2>/dev/null); RC=$?
[ "$RC" -eq 1 ] && pass "usage: unresolvable ref exits 1" || fail "usage: unresolvable ref exits 1" "exit $RC"
OUT=$(bash "$SCRIPT" scan "$R" --pr-review "$D/review.md" 2>/dev/null); RC=$?
[ "$RC" -eq 1 ] && pass "usage: absent --base exits 1" || fail "usage: absent --base exits 1" "exit $RC"
OUT=$(bash "$SCRIPT" scan "$R" --base main 2>/dev/null); RC=$?
[ "$RC" -eq 1 ] && pass "usage: absent --pr-review exits 1" || fail "usage: absent --pr-review exits 1" "exit $RC"

# --- chained race: branch already merged B1, base moved again to B2 ---
chain_fx() {
  init_fx
  edit src/a.ts "export const alpha2 = 2;"
  cl_append
  review_now
  on_main edit docs/page.md "b1 unrelated change"
  on_main cl_prepend
  g merge -q --no-edit main
  CH_MERGE=$(g rev-parse HEAD)
}

chain_fx
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
run_scan
check "chained race: merged B1 then B2 is CLEAN" 0 exact "CLEAN"
check_hdr "chained race: ANCHOR-BASE stays B0" ANCHOR-BASE "$B0"
check_hdr "chained race: ANCHOR-HEAD is reviewed head" ANCHOR-HEAD "$H"
check_hdr "chained race: INCOMING-BASE is B2" INCOMING-BASE "$(g rev-parse main)"
check_hdr "chained race: CHANGELOG-OVERLAP" CHANGELOG-OVERLAP "docs/changelog.md"

chain_fx
edit src/c.ts "export const gamma2 = 2;"
on_main edit lib/util.ts "export const extra = 2;"
on_main cl_prepend
run_scan
check "chained race control: hand edit beyond merge is INELIGIBLE" 3 sub "branch changed since reviewed head"

chain_fx
on_main edit src/a.ts "export const alpha3 = 3;"
on_main cl_prepend
run_scan
check "chained race control: B2 touches branch file is R1" 2 exact "HIT: R1 src/a.ts"

echo
echo "Total: $TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
