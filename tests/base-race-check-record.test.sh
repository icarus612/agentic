#!/usr/bin/env bash
# base-race-check record: contract test, run with bash; exits 0 when every case passes.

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
fail() { echo "FAIL: $1"; [ -n "${2:-}" ] && echo "      $2"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

has_line() { grep -qxF -e "$2" "$1" 2>/dev/null; }

check_line() {
  local name="$1" file="$2" line="$3"
  if has_line "$file" "$line"; then pass "$name"; else fail "$name" "missing line: $line"; fi
}

check_no_line() {
  local name="$1" file="$2" line="$3"
  if has_line "$file" "$line"; then fail "$name" "unexpected line: $line"; else pass "$name"; fi
}

check_eq() {
  local name="$1" want="$2" got="$3"
  if [ "$want" = "$got" ]; then pass "$name"; else fail "$name" "want [$want] got [$got]"; fi
}

git_q() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}" >/dev/null 2>&1; }

# build_fixture <var-prefix> [inc-path inc-content]
# Sets FX_DIR FX_WT FX_B0 FX_H FX_BN; incoming ref is branch `incoming`.
build_fixture() {
  local inc_path="${1:-}" inc_content="${2:-}"
  FX_DIR="$(mktemp -d)"
  SCRATCH_DIRS+=("$FX_DIR")
  FX_WT="$FX_DIR/wt"
  mkdir -p "$FX_WT/docs" "$FX_WT/apps/x/src" "$FX_WT/lib"
  git init -q -b main "$FX_WT"
  printf 'one\n' >"$FX_WT/docs/changelog.md"
  printf 'const a = 1\n' >"$FX_WT/apps/x/src/a.ts"
  printf 'hello\n' >"$FX_WT/lib/keep.txt"
  git_q "$FX_WT" add -A
  git_q "$FX_WT" commit -q -m base
  FX_B0="$(git -C "$FX_WT" rev-parse HEAD)"

  git_q "$FX_WT" checkout -q -b incoming
  printf 'one\nincoming entry\n' >"$FX_WT/docs/changelog.md"
  if [ -n "$inc_path" ]; then
    mkdir -p "$FX_WT/$(dirname "$inc_path")"
    printf '%s\n' "$inc_content" >"$FX_WT/$inc_path"
  fi
  git_q "$FX_WT" add -A
  git_q "$FX_WT" commit -q -m incoming
  FX_BN="$(git -C "$FX_WT" rev-parse HEAD)"

  git_q "$FX_WT" checkout -q -b run "$FX_B0"
  printf 'one\nbranch entry\n' >"$FX_WT/docs/changelog.md"
  printf 'const a = 2\nuse widget\n' >"$FX_WT/apps/x/src/a.ts"
  git_q "$FX_WT" add -A
  git_q "$FX_WT" commit -q -m branch
  FX_H="$(git -C "$FX_WT" rev-parse HEAD)"
}

# write_review <file> <verdict> <next> <base> <head>
write_review() {
  cat >"$1" <<EOF
# pr-review

## Round 1 — 12-12-26

\`\`\`
verdict: $2
next: $3
blocking: 0
non-blocking: 0
base: $4
head: $5
\`\`\`

### Findings
none
EOF
}

# rec <extra args...>; uses FX_*, REVIEW, REPORT; sets OUT ERR RC
rec() {
  OUT="$FX_DIR/out.txt"; ERR="$FX_DIR/err.txt"
  bash "$SCRIPT" record "$FX_WT" --base "${REF:-incoming}" --pr-review "$REVIEW" --report "$REPORT" "$@" >"$OUT" 2>"$ERR"
  RC=$?
}

setup_case() {
  build_fixture "$@"
  REVIEW="$FX_DIR/pr-review.md"
  REPORT="$FX_DIR/race-review.md"
  REF=incoming
  write_review "$REVIEW" ready proceed "$FX_B0" "$FX_H"
}

echo "== clean scan, no --hit =="
setup_case
rec --symbols "no symbol collisions"
check_eq "clean: exit 0" 0 "$RC"
check_line "clean: stdout round line" "$OUT" "## Round 1 — result: clean"
check_line "clean: title created" "$REPORT" "# race-review"
check_line "clean: round heading is Round 1" "$REPORT" "## Round 1 — $(date +%m-%d-%y)"
check_line "clean: result clean" "$REPORT" "result: clean"
check_line "clean: anchor-base" "$REPORT" "anchor-base: $FX_B0"
check_line "clean: anchor-head" "$REPORT" "anchor-head: $FX_H"
check_line "clean: incoming-base" "$REPORT" "incoming-base: $FX_BN"
check_line "clean: changelog-overlap" "$REPORT" "changelog-overlap: docs/changelog.md"
check_line "clean: mechanical" "$REPORT" "- mechanical: scan clean"
check_line "clean: symbols text" "$REPORT" "- symbols: no symbol collisions"
check_line "clean: Hit section" "$REPORT" "### Hit"
check_line "clean: Checked section" "$REPORT" "### Checked"
check_eq "clean: no bullet under Hit" 0 "$(grep -c -e '^- R[0-9]:' "$REPORT")"
check_eq "clean: no INELIGIBLE bullet" 0 "$(grep -c -e '^- INELIGIBLE:' "$REPORT")"
check_eq "clean: exactly one round" 1 "$(grep -c -e '^## Round [0-9]' "$REPORT")"

echo "== round numbering =="
rec --symbols "second pass"
check_eq "second call: exit 0" 0 "$RC"
check_line "second call: stdout Round 2" "$OUT" "## Round 2 — result: clean"
check_eq "second call: two rounds" 2 "$(grep -c -e '^## Round [0-9]' "$REPORT")"
check_line "second call: Round 2 heading" "$REPORT" "## Round 2 — $(date +%m-%d-%y)"
check_eq "second call: title once" 1 "$(grep -c -x -F -e '# race-review' "$REPORT")"
check_line "second call: first round preserved" "$REPORT" "- symbols: no symbol collisions"
check_line "second call: second round symbols" "$REPORT" "- symbols: second pass"
rec --symbols "third pass"
check_line "third call: stdout Round 3" "$OUT" "## Round 3 — result: clean"

echo "== clean scan with --hit/--evidence =="
setup_case
rec --symbols "checked foo" --hit "foo()" --evidence "renamed upstream"
check_eq "R4: exit 0" 0 "$RC"
check_line "R4: stdout" "$OUT" "## Round 1 — result: hit"
check_line "R4: result hit" "$REPORT" "result: hit"
check_no_line "R4: not result clean" "$REPORT" "result: clean"
check_line "R4: bullet" "$REPORT" "- R4: foo() — renamed upstream"
check_line "R4: mechanical clean" "$REPORT" "- mechanical: scan clean"
check_line "R4: symbols text" "$REPORT" "- symbols: checked foo"

echo "== --hit usage errors write nothing =="
setup_case
rec --symbols "s" --hit "foo"
check_eq "hit w/o evidence: exit 1" 1 "$RC"
[ ! -e "$REPORT" ] && pass "hit w/o evidence: nothing written" || fail "hit w/o evidence: nothing written"
rec --symbols "s" --evidence "why"
check_eq "evidence w/o hit: exit 1" 1 "$RC"
[ ! -e "$REPORT" ] && pass "evidence w/o hit: nothing written" || fail "evidence w/o hit: nothing written"
rec
check_eq "missing --symbols: exit 1" 1 "$RC"
[ ! -e "$REPORT" ] && pass "missing --symbols: nothing written" || fail "missing --symbols: nothing written"

echo "== existing report untouched on usage error =="
setup_case
rec --symbols "ok"
before="$(cksum <"$REPORT")"
rec --symbols "s" --hit "foo"
check_eq "existing report: exit 1" 1 "$RC"
check_eq "existing report: unchanged" "$before" "$(cksum <"$REPORT")"

echo "== unresolvable ref =="
setup_case
REF=no-such-ref rec --symbols "s"
rc_ref=$RC
check_eq "bad ref: exit 1" 1 "$rc_ref"
[ ! -e "$REPORT" ] && pass "bad ref: nothing written" || fail "bad ref: nothing written"

echo "== mechanical R1 hit =="
setup_case "apps/x/src/a.ts" "const a = 3"
rec --symbols "ignored"
check_eq "R1: exit 0" 0 "$RC"
check_line "R1: stdout" "$OUT" "## Round 1 — result: hit"
check_line "R1: result hit" "$REPORT" "result: hit"
check_line "R1: bullet" "$REPORT" "- R1: apps/x/src/a.ts — changed on both sides of the race window"
check_line "R1: mechanical" "$REPORT" "- mechanical: scan hit R1"
check_line "R1: symbols not reached" "$REPORT" "- symbols: not reached"

echo "== mechanical hit ignores --hit =="
setup_case "apps/x/src/a.ts" "const a = 3"
rec --symbols "ignored" --hit "foo" --evidence "bar"
check_eq "R1+hit: exit 0" 0 "$RC"
check_line "R1+hit: result hit" "$REPORT" "result: hit"
check_line "R1+hit: R1 bullet" "$REPORT" "- R1: apps/x/src/a.ts — changed on both sides of the race window"
check_eq "R1+hit: no R4 bullet" 0 "$(grep -c -e '^- R4:' "$REPORT")"
check_eq "R1+hit: single bullet" 1 "$(grep -c -e '^- R[0-9]:' "$REPORT")"
check_line "R1+hit: symbols not reached" "$REPORT" "- symbols: not reached"

echo "== mechanical R2 hit =="
setup_case "package.json" "{}"
rec --symbols "x"
check_eq "R2: exit 0" 0 "$RC"
check_line "R2: bullet" "$REPORT" "- R2: package.json — incoming change to shared config or a code directory"
check_line "R2: mechanical" "$REPORT" "- mechanical: scan hit R2"
check_line "R2: symbols not reached" "$REPORT" "- symbols: not reached"
check_line "R2: result hit" "$REPORT" "result: hit"

echo "== mechanical R3 hit =="
setup_case "lib/widget.ts" "export const w = 1"
rec --symbols "x"
check_eq "R3: exit 0" 0 "$RC"
check_line "R3: bullet" "$REPORT" "- R3: lib/widget.ts — referenced by apps/x/src/a.ts"
check_line "R3: mechanical" "$REPORT" "- mechanical: scan hit R3"
check_line "R3: symbols not reached" "$REPORT" "- symbols: not reached"

echo "== ineligible =="
setup_case
REF="$FX_B0"
rec --symbols "x"
check_eq "ineligible: exit 0" 0 "$RC"
check_line "ineligible: stdout" "$OUT" "## Round 1 — result: ineligible"
check_line "ineligible: result" "$REPORT" "result: ineligible"
check_line "ineligible: bullet" "$REPORT" "- INELIGIBLE: scan — incoming base equals anchor base"
check_line "ineligible: mechanical" "$REPORT" "- mechanical: scan ineligible"
check_line "ineligible: symbols not reached" "$REPORT" "- symbols: not reached"
check_line "ineligible: anchor-base recorded" "$REPORT" "anchor-base: $FX_B0"
check_line "ineligible: incoming-base recorded" "$REPORT" "incoming-base: $FX_B0"
check_line "ineligible: overlap none" "$REPORT" "changelog-overlap: none"

echo "== ineligible with --hit never clean or R4 =="
setup_case
REF="$FX_B0"
rec --symbols "x" --hit "foo" --evidence "bar"
check_eq "ineligible+hit: exit 0" 0 "$RC"
check_line "ineligible+hit: result ineligible" "$REPORT" "result: ineligible"
check_eq "ineligible+hit: no R4" 0 "$(grep -c -e '^- R4:' "$REPORT")"
check_no_line "ineligible+hit: not clean" "$REPORT" "result: clean"

echo "== failing review anchors: never clean =="
setup_case
write_review "$REVIEW" rejected blocked "$FX_B0" "$FX_H"
rec --symbols "x"
check_eq "rejected review: exit 0" 0 "$RC"
check_line "rejected review: ineligible" "$REPORT" "result: ineligible"
check_line "rejected review: bullet" "$REPORT" "- INELIGIBLE: scan — no anchored passing review round"
check_line "rejected review: anchor-base none" "$REPORT" "anchor-base: none"
setup_case
write_review "$REVIEW" ready proceed "$FX_B0" "$FX_H"
rm -f "$REVIEW"
rec --symbols "x" --hit "foo" --evidence "bar"
check_eq "missing review: exit 0" 0 "$RC"
check_no_line "missing review: not clean" "$REPORT" "result: clean"
check_line "missing review: ineligible" "$REPORT" "result: ineligible"

echo "== no argument combination yields clean unless scan clean =="
for scenario in r1 r2 r3 inel; do
  case "$scenario" in
    r1) setup_case "apps/x/src/a.ts" "const a = 3" ;;
    r2) setup_case "package.json" "{}" ;;
    r3) setup_case "lib/widget.ts" "export const w = 1" ;;
    inel) setup_case; REF="$FX_B0" ;;
  esac
  for variant in plain withhit; do
    rm -f "$REPORT"
    if [ "$variant" = plain ]; then rec --symbols "none"; else rec --symbols "none" --hit "p" --evidence "e"; fi
    if has_line "$REPORT" "result: clean"; then
      fail "never clean: $scenario/$variant"
    else
      pass "never clean: $scenario/$variant"
    fi
    check_eq "never clean: $scenario/$variant exit 0" 0 "$RC"
  done
done

echo
echo "Summary: $TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
