#!/usr/bin/env bash
# Contract test: in-place sed/awk are denied (not asked); plain sed/awk stay allowed.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETTINGS="$REPO_ROOT/agent-specific/claude/settings.json"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

count_in() { jq -r --arg l "$2" --arg e "$3" '[(.permissions[$l] // [])[] | select(. == $e)] | length' "$1"; }

echo "settings permissions contract"

if jq . "$SETTINGS" >/dev/null 2>&1; then ok "settings.json parses with jq"
else bad "settings.json parses with jq" "jq failed"; echo "$PASS passed, $FAIL failed"; exit 1; fi

SCRATCH="$TMP/scratch.json"
printf '%s\n' '{"permissions":{"allow":["Bash(sed:*)"],"ask":["Bash(sed -i:*)"],"deny":["Bash(awk -i:*)"]}}' > "$SCRATCH"
check "control: scratch deny has Bash(awk -i:*) once" "$(count_in "$SCRATCH" deny 'Bash(awk -i:*)')" "1"
check "control: scratch ask has Bash(sed -i:*) once" "$(count_in "$SCRATCH" ask 'Bash(sed -i:*)')" "1"
check "control: scratch deny lacks Bash(sed -i:*)" "$(count_in "$SCRATCH" deny 'Bash(sed -i:*)')" "0"
check "control: scratch missing entry counts 0" "$(count_in "$SCRATCH" allow 'Bash(nope:*)')" "0"

for e in 'Bash(sed -i:*)' 'Bash(sed --in-place:*)' 'Bash(awk -i:*)' 'Bash(awk --in-place:*)'; do
  check "deny has exactly once: $e" "$(count_in "$SETTINGS" deny "$e")" "1"
  check "ask lacks: $e" "$(count_in "$SETTINGS" ask "$e")" "0"
  check "allow lacks: $e" "$(count_in "$SETTINGS" allow "$e")" "0"
done

for e in 'Bash(sed:*)' 'Bash(awk:*)'; do
  check "allow keeps exactly once: $e" "$(count_in "$SETTINGS" allow "$e")" "1"
  check "deny lacks: $e" "$(count_in "$SETTINGS" deny "$e")" "0"
done

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
