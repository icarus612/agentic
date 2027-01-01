#!/usr/bin/env bash
# cleanup-merged-contract.test.sh: contract tests for the cleanup-merged SKILL.md text.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$REPO_ROOT/agent-agnostic/skills/cleanup-merged/SKILL.md"

PASS=0
FAIL=0
SCRATCH=()
trap 'for d in "${SCRATCH[@]:-}"; do [ -n "$d" ] && rm -rf "$d"; done' EXIT

pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; FAIL=$((FAIL + 1)); }
scratch() { local d; d=$(mktemp -d); SCRATCH+=("$d"); printf '%s' "$d"; }

has() { grep -qF -- "$1" "$2"; }

check_has() {
  local id="$1" needle="$2" file="${3:-$SKILL}"
  if [ -f "$file" ] && has "$needle" "$file"; then
    pass "$id: contains '$needle'"
  else
    fail "$id: contains '$needle'" "missing"
  fi
}

# Lines containing "git push origin --delete" that lack every allowed hand-off word.
bad_push_delete_lines() {
  grep -F -- 'git push origin --delete' "$1" | grep -v -E 'remote-delete-pending|caller|hand|pending'
}

# Lines matching a negative needle, printed for failure diagnostics.
frontmatter() {
  awk 'NR == 1 && $0 == "---" { infm = 1; next } infm && $0 == "---" { exit } infm { print }' "$1"
}

# 00: file exists
if [ -f "$SKILL" ]; then pass "00: SKILL.md exists"; else fail "00: SKILL.md exists" "missing $SKILL"; fi

# 01: config var and resolver
check_has "01a" "CLAUDE_GH_AUTO_DELETE"
check_has "01b" "resolve-config.sh CLAUDE_GH_AUTO_DELETE --default false"

# 02: remote existence check
check_has "02a" "ls-remote"
check_has "02b" "git ls-remote --heads origin"

# 03: pending hand-off
check_has "03a" "remote-delete-pending: <branch>"
check_has "03b" "question wizard"
if [ -f "$SKILL" ] && grep -F 'remote-delete-pending' "$SKILL" | grep -qF 'git push origin --delete'; then
  pass "03c: pending hand-off carries the exact delete command"
elif [ -f "$SKILL" ] && grep -A3 -F 'remote-delete-pending' "$SKILL" | grep -qF 'git push origin --delete'; then
  pass "03c: pending hand-off carries the exact delete command"
else
  fail "03c: pending hand-off carries the exact delete command" "no 'git push origin --delete' near remote-delete-pending"
fi

# 04: no instruction line runs the remote delete directly
ctl=$(scratch)
printf '%s\n' 'Run git push origin --delete feature/x now.' 'Return remote-delete-pending with git push origin --delete feature/x.' > "$ctl/ctl.md"
if [ "$(bad_push_delete_lines "$ctl/ctl.md" | wc -l)" -eq 1 ]; then
  pass "04a: control: filter flags a bare push-delete line"
else
  fail "04a: control: filter flags a bare push-delete line" "filter broken"
fi
if [ -f "$SKILL" ] && grep -qF 'git push origin --delete' "$SKILL"; then
  pass "04b: control: SKILL.md mentions git push origin --delete at all"
else
  fail "04b: control: SKILL.md mentions git push origin --delete at all" "string absent, so 04c would be vacuous"
fi
if [ -f "$SKILL" ]; then
  bad=$(bad_push_delete_lines "$SKILL")
  if [ -z "$bad" ]; then
    pass "04c: every push-delete line is a hand-off/pending mention"
  else
    fail "04c: every push-delete line is a hand-off/pending mention" "$bad"
  fi
else
  fail "04c: every push-delete line is a hand-off/pending mention" "missing file"
fi

# 05: local branch deletion
check_has "05a" "git branch -d"
if [ -f "$SKILL" ] && grep -qE -- '(^|[^A-Za-z-])-D([^A-Za-z]|$)' "$SKILL"; then
  pass "05b: mentions -D"
else
  fail "05b: mentions -D" "missing"
fi
printf '%s\n' 'Safe deletes only: `-d` not `-D`.' > "$ctl/c2.md"
if has "Safe deletes only" "$ctl/c2.md"; then
  pass "05c: control: phrase grep hits a file containing it"
else
  fail "05c: control: phrase grep hits a file containing it" "grep broken"
fi
if [ -f "$SKILL" ] && ! has "Safe deletes only" "$SKILL"; then
  pass "05d: 'Safe deletes only' removed"
else
  fail "05d: 'Safe deletes only' removed" "still present or missing file"
fi
if [ -f "$SKILL" ] && ! grep -qF '`-d` not `-D`' "$SKILL"; then
  pass "05e: '-d not -D' contradiction removed"
else
  fail "05e: '-d not -D' contradiction removed" "still present or missing file"
fi

# 06: post-landing checks
check_has "06a" "Post-landing checks"
check_has "06b" "completed/"
if [ -f "$SKILL" ] && grep -F 'Post-landing checks' "$SKILL" | grep -qF '##'; then
  pass "06c: names the '## Post-landing checks' section"
else
  fail "06c: names the '## Post-landing checks' section" "no line with '## Post-landing checks'"
fi
if [ -f "$SKILL" ] && grep -iE 'post-landing checks' "$SKILL" | grep -qiE 'list|user|each'; then
  pass "06d: lists checks to the user"
else
  fail "06d: lists checks to the user" "no list/user/each wording on a Post-landing checks line"
fi

# 07: frontmatter
if [ -f "$SKILL" ]; then
  fm=$(frontmatter "$SKILL")
  if printf '%s\n' "$fm" | grep -qE '^context:[[:space:]]*fork[[:space:]]*$'; then
    pass "07a: frontmatter context: fork"
  else
    fail "07a: frontmatter context: fork" "not found"
  fi
  if printf '%s\n' "$fm" | grep -qE '^domain:[[:space:]]*universal[[:space:]]*$'; then
    pass "07b: frontmatter domain: universal"
  else
    fail "07b: frontmatter domain: universal" "not found"
  fi
else
  fail "07a: frontmatter context: fork" "missing file"
  fail "07b: frontmatter domain: universal" "missing file"
fi

check_has "08a: positive control, remote-delete-pending" "remote-delete-pending"
step3b="$ctl/step3b.md"
awk 'index($0, "3b. **Read the status page section.**") == 1 { f = 1; print; next }
     f && (/^[0-9]+[a-z]?\. / || /^## /) { f = 0 } f' "$SKILL" > "$step3b"
check_has "08b: step 3b reads the section" '`Status page` section' "$step3b"
check_has "08b: from the progress log" 'progress-log.md' "$step3b"
check_has "08b: hand-back with page id and run name" 'status-tab-remove-pending: <page id> <run-name>' "$step3b"
check_has "08b: caller uses the status-page skill" 'status-page' "$step3b"
check_has "08b: with a recently done line" 'recently done' "$step3b"

step_read=$(grep -nE '^3b\. \*\*Read the status page section\.\*\*' "$SKILL" | head -1 | cut -d: -f1)
step_prune=$(grep -nE '^4\. \*\*Prune worktree' "$SKILL" | head -1 | cut -d: -f1)
if [ -n "$step_read" ] && [ -n "$step_prune" ] && [ "$step_read" -lt "$step_prune" ]; then
  pass "08c: section is read before step 4"
else
  fail "08c: section is read before step 4" "read=$step_read prune=$step_prune"
fi
check_has "08d: the page stays" "The page itself stays." "$step3b"

ledger=$(grep -E '^8\. ' "$SKILL")
if printf '%s' "$ledger" | grep -qF 'status-tab-remove-pending'; then
  pass "08e: ledger names the hand-back"
else
  fail "08e: ledger names the hand-back" "step 8 lacks it"
fi
handoff="$ctl/handoff.md"
awk '/^#+ / { f = /Hand-off/ } f' "$SKILL" > "$handoff"
check_has "08e: Hand-off returns it" 'status-tab-remove-pending: <page id> <run-name>' "$handoff"

printf 'progress-page-delete-pending\n' > "$ctl/old.md"
if grep -rqF -- 'progress-page-delete-pending' "$ctl"; then
  pass "08f: control: recursive grep hits the old name"
else
  fail "08f: control: recursive grep hits the old name" "grep broken"
fi
left=$(grep -rnF -- 'progress-page-delete-pending' "$REPO_ROOT/agent-agnostic/skills")
rc=$?
if [ "$rc" -eq 1 ]; then
  pass "08f: old name gone from skills"
else
  fail "08f: old name gone from skills" "rc=$rc $left"
fi

echo "---"
echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
