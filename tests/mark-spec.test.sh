#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/mark-spec.sh.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/mark-spec.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

OUT=""
ERR=""
RC=0
run() {
  OUT=$(bash "$SCRIPT" "$@" 2>"$WORK/stderr")
  RC=$?
  ERR=$(cat "$WORK/stderr")
}

has() { printf '%s\n' "$1" | grep -qF -- "$2"; }

TODAY=$(date +%m-%d-%y)
N=0

make_fixture() {
  N=$((N + 1))
  local f="$WORK/spec$N.md"
  cat >"$f" <<'EOF'
# Spec: demo

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | first thing | `open` |
| S10 | tenth thing | `open` |
| S2 | second thing | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 01-01-26 | initial | ok |

## Notes

trailing text
EOF
  printf '%s' "$f"
}

make_bare_fixture() {
  N=$((N + 1))
  local f="$WORK/spec$N.md"
  cat >"$f" <<'EOF'
## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | first thing | open |
| S2 | second thing | met |

## Rounds

| Date | Change | Result |
|------|--------|--------|
EOF
  printf '%s' "$f"
}

difflines() { diff "$1" "$2" | grep -c '^[<>]'; }

echo "== M0 positive control =="
F=$(make_fixture)
cp "$F" "$WORK/orig0"
run status "$F" S1 met
if [ "$RC" -eq 0 ] && grep -qF -- '| S1 | first thing | `met` |' "$F"; then
  pass "M0 status S1 met rewrites row"
else
  fail "M0 status S1 met rewrites row" "rc=$RC err=$ERR"
fi
if has "$OUT" 'S1'; then pass "M0 stdout names changed line"; else fail "M0 stdout names changed line" "out=$OUT"; fi

echo "== M1 status states =="
for pair in "open:\`open\`" "met:\`met\`" "pick:\`OPEN, user to pick\`"; do
  state=${pair%%:*}
  cell=${pair#*:}
  if [ "$state" = open ]; then row=S2; name="second thing"; else row=S1; name="first thing"; fi
  F=$(make_fixture)
  cp "$F" "$WORK/before"
  run status "$F" "$row" "$state"
  d=$(difflines "$WORK/before" "$F")
  if [ "$RC" -eq 0 ] && [ "$d" -eq 2 ] && grep -qF -- "| $row | $name | $cell |" "$F"; then
    pass "M1 $state: one line changed, cell $cell"
  else
    fail "M1 $state" "rc=$RC difflines=$d err=$ERR"
  fi
done

F=$(make_bare_fixture)
run status "$F" S1 met
if [ "$RC" -eq 0 ] && grep -qF -- '| S1 | first thing | `met` |' "$F" && grep -qF -- '| S2 | second thing | met |' "$F"; then
  pass "M1 bare status cell rewritten, other bare row untouched"
else
  fail "M1 bare status cell" "rc=$RC err=$ERR"
fi
F=$(make_bare_fixture)
run status "$F" S2 pick
if [ "$RC" -eq 0 ] && grep -qF -- '| S2 | second thing | `OPEN, user to pick` |' "$F"; then
  pass "M1 bare fixture pick backticked"
else
  fail "M1 bare fixture pick" "rc=$RC"
fi

echo "== M1b dropped =="
F=$(make_fixture)
cp "$F" "$WORK/before"
run status "$F" S1 dropped
if [ "$RC" -eq 1 ] && [ -n "$ERR" ] && cmp -s "$WORK/before" "$F"; then
  pass "M1b dropped without reason: exit 1, unchanged"
else
  fail "M1b dropped without reason" "rc=$RC"
fi
run status "$F" S1 dropped ""
if [ "$RC" -eq 1 ] && cmp -s "$WORK/before" "$F"; then
  pass "M1b dropped empty reason: exit 1, unchanged"
else
  fail "M1b dropped empty reason" "rc=$RC"
fi
run status "$F" S1 dropped "no longer needed"
if [ "$RC" -eq 0 ] \
  && grep -qF -- '| S1 | first thing | `dropped` |' "$F" \
  && grep -qF -- "| $TODAY | S1 dropped: no longer needed | dropped |" "$F"; then
  pass "M1b dropped with reason: row and Rounds entry"
else
  fail "M1b dropped with reason" "rc=$RC err=$ERR"
fi
added=$(diff "$WORK/before" "$F" | grep -c '^>' || true)
named=$(grep -cF -- 'S1 dropped:' "$F")
if [ "$added" -eq 2 ] && [ "$named" -eq 1 ]; then
  pass "M1b exactly one Rounds row added"
else
  fail "M1b exactly one Rounds row added" "added=$added named=$named"
fi

echo "== M2 round =="
F=$(make_fixture)
run round "$F" "did a thing" "passed"
ROW="| $TODAY | did a thing | passed |"
if [ "$RC" -eq 0 ] && grep -qF -- "$ROW" "$F"; then
  pass "M2 round row present"
else
  fail "M2 round row present" "rc=$RC err=$ERR"
fi
if has "$OUT" "$ROW"; then pass "M2 stdout prints added line"; else fail "M2 stdout prints added line" "out=$OUT"; fi
lr=$(grep -nF -- '| 01-01-26 | initial | ok |' "$F" | cut -d: -f1)
ln=$(grep -nF -- "$ROW" "$F" | cut -d: -f1)
nh=$(grep -nF -- '## Notes' "$F" | cut -d: -f1)
if [ -n "$lr" ] && [ -n "$ln" ] && [ -n "$nh" ] && [ "$ln" -gt "$lr" ] && [ "$ln" -lt "$nh" ]; then
  pass "M2 row after last Rounds row, before next heading"
else
  fail "M2 row placement" "last=$lr new=$ln heading=$nh"
fi
if [ "$(difflines "$WORK/orig0" "$F")" -gt 0 ] && grep -qF -- 'trailing text' "$F"; then
  pass "M2 trailing content preserved"
else
  fail "M2 trailing content preserved" ""
fi

echo "== M3 errors =="
expect_err() {
  local label=$1 file=$2
  shift 2
  cp "$file" "$WORK/snap" 2>/dev/null
  run "$@"
  if [ "$RC" -eq 1 ] && [ -n "$ERR" ] && cmp -s "$WORK/snap" "$file"; then
    pass "M3 $label"
  else
    fail "M3 $label" "rc=$RC err=$ERR"
  fi
}

F=$(make_fixture)
expect_err "unknown id S99" "$F" status "$F" S99 met
expect_err "invalid state" "$F" status "$F" S1 bogus
expect_err "round pipe in change" "$F" round "$F" "a|b" ok
expect_err "round pipe in result" "$F" round "$F" ok "a|b"
expect_err "dropped pipe in reason" "$F" status "$F" S1 dropped "a|b"
expect_err "no args usage" "$F"
expect_err "status missing args" "$F" status "$F" S1
expect_err "round missing args" "$F" round "$F" onlychange

run status "$WORK/does-not-exist.md" S1 met
if [ "$RC" -eq 1 ] && [ -n "$ERR" ]; then pass "M3 missing file"; else fail "M3 missing file" "rc=$RC"; fi

N=$((N + 1))
F="$WORK/dup.md"
cat >"$F" <<'EOF'
## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | a | `open` |
| S1 | b | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
EOF
expect_err "duplicate id" "$F" status "$F" S1 met

F="$WORK/norounds.md"
cat >"$F" <<'EOF'
## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | a | `open` |
EOF
expect_err "round with no Rounds table" "$F" round "$F" c r

F="$WORK/nostatus.md"
cat >"$F" <<'EOF'
## Specs

| ID | Spec |
|----|------|
| S1 | a |

## Rounds

| Date | Change | Result |
|------|--------|--------|
EOF
expect_err "Specs table lacking Status column" "$F" status "$F" S1 met

echo "== M3 S1 vs S10 =="
F=$(make_fixture)
run status "$F" S10 pick
if [ "$RC" -eq 0 ] \
  && grep -qF -- '| S10 | tenth thing | `OPEN, user to pick` |' "$F" \
  && grep -qF -- '| S1 | first thing | `open` |' "$F"; then
  pass "M3 S10 changes only S10"
else
  fail "M3 S10 changes only S10" "rc=$RC"
fi
F=$(make_fixture)
run status "$F" S1 met
if [ "$RC" -eq 0 ] && grep -qF -- '| S10 | tenth thing | `open` |' "$F"; then
  pass "M3 S1 leaves S10 untouched"
else
  fail "M3 S1 leaves S10 untouched" "rc=$RC"
fi

echo "== M4 mutation control =="
F=$(make_fixture)
sed -e 's/| ID | Spec | Status |/| ID | Spec |/' -e 's/ | `open` |$/ |/; s/ | `met` |$/ |/' "$F" >"$WORK/mut.md"
cp "$WORK/mut.md" "$WORK/mut.snap"
run status "$WORK/mut.md" S1 met
if [ "$RC" -eq 1 ] && cmp -s "$WORK/mut.snap" "$WORK/mut.md"; then
  pass "M4 status column removed makes status fail"
else
  fail "M4 status column removed" "rc=$RC"
fi
echo "== DL docs wiring =="
DOC_AGENT="$REPO_ROOT/agent-agnostic/agents/documenter.md"
DOC_SKILL="$REPO_ROOT/agent-agnostic/skills/document-local/SKILL.md"

check_token() {
  local label="$1" file="$2" token="$3" mut
  if grep -qF -- "$token" "$file"; then
    pass "$label contains $token"
  else
    fail "$label contains $token" "missing in $file"
  fi
  N=$((N + 1))
  mut="$WORK/dl-mut$N.md"
  sed "s/$token//g" "$file" >"$mut"
  if grep -qF -- "$token" "$mut"; then
    fail "$label mutation control ($token)" "token survived removal"
  else
    pass "$label mutation control ($token) fails the check once removed"
  fi
}

check_token "DL1 documenter.md" "$DOC_AGENT" "spec.md"
check_token "DL2 document-local SKILL.md" "$DOC_SKILL" "mark-spec.sh status"
check_token "DL3 document-local SKILL.md" "$DOC_SKILL" "mark-spec.sh round"


echo
echo "Passed: $TOTAL_PASS  Failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
