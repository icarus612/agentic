#!/usr/bin/env bash
# check-unfinished.sh — every spec dropped in a plan's spec.md must be saved or declined.
#
# SYNOPSIS
#   check-unfinished.sh <plan-dir> [<known-issues-file>]
#
# For each '## Specs' row with status `dropped`:
#   SAVED     a line 'Saved from: <plan-id> <ID>' in <plan-dir>/../proposals/*.md
#             or in the known-issues file (ID must not be followed by a letter/digit)
#   DECLINED  a '## Rounds' Change cell with '<ID> dropped: declined: "<words>"'
#             where <words> occur in the spec's Ask of record
#   otherwise FAIL.
#
# EXIT CODES
#   0 - all dropped specs accounted for (or no spec.md: INFO, check by hand)
#   1 - FAIL lines, or usage/read error
set -uo pipefail

plan_dir="${1:-}"
known="${2:-}"
[ -n "$plan_dir" ] || { echo "usage: check-unfinished.sh <plan-dir> [<known-issues-file>]" >&2; exit 1; }
[ -d "$plan_dir" ] || { echo "FAIL: plan dir not found: $plan_dir"; exit 1; }

spec="$plan_dir/spec.md"
if [ ! -f "$spec" ]; then
  echo "INFO: no spec.md, check by hand"
  exit 0
fi

plan_id=$(basename "$plan_dir")
proposals="$plan_dir/../proposals"
spec_text=$(cat "$spec")
fail=0
say_fail() { echo "FAIL: $*"; fail=1; }

table_head() { grep -m1 -E '^[[:space:]]*\|' | tr -d ' \t' | tr '[:upper:]' '[:lower:]'; }
table_rows() { awk '/^[ \t]*\|/ { if (!h) { h=1; next } if ($0 ~ /^[ \t]*\|[ \t:|-]*$/) next; print }'; }
section() { printf '%s\n' "$spec_text" | awk -v want="## $1" '$0 ~ "^" want "([ \t]|$)" {f=1;next} /^## /{if(f)exit} f'; }

specs_sec=$(section Specs)
rounds_sec=$(section Rounds)

if [ "$(printf '%s\n' "$specs_sec" | table_head)" != "|id|spec|status|" ]; then
  say_fail "spec has no '## Specs' table with header '| ID | Spec | Status |'"
  exit 1
fi

rows=$(printf '%s\n' "$specs_sec" | table_rows | awk -F'|' '{
  id=$2; st=$4
  gsub(/^[ \t]+|[ \t]+$/, "", id); gsub(/^[ \t]+|[ \t]+$/, "", st)
  if (length(st) >= 2 && st ~ /^`.*`$/) st = substr(st, 2, length(st) - 2)
  if (id ~ /^S[0-9]+$/) print id "@@" st
}')
if [ -z "$rows" ]; then
  say_fail "spec '## Specs' table has no S<n> rows"
  exit 1
fi

ask_match=$(printf '%s\n' "$spec_text" | grep -inE '^#{3,6}[[:space:]]+.*ask of record' | head -1 || true)
ask=""
if [ -n "$ask_match" ]; then
  ask_lineno="${ask_match%%:*}"
  ask_level=$(printf '%s\n' "${ask_match#*:}" | grep -oE '^#{3,6}' | awk '{print length}')
  ask=$(printf '%s\n' "$spec_text" | awk -v start="$ask_lineno" -v lvl="$ask_level" '
    NR <= start { next }
    match($0, /^#+[ \t]/) { if ((RLENGTH - 1) <= lvl) exit; next }
    { print }
  ' | tr '\n' ' ' | tr -s ' \t' ' ')
fi

round_changes=$(printf '%s\n' "$rounds_sec" | table_rows | awk -F'|' '{print $3}')
# shellcheck disable=SC2016
plan_re=$(printf '%s' "$plan_id" | sed 's/[][\.*^$()+?{|]/\\&/g')

saved_files=()
if [ -d "$proposals" ]; then
  for f in "$proposals"/*.md; do
    [ -f "$f" ] && saved_files+=("$f")
  done
fi
[ -n "$known" ] && [ -f "$known" ] && saved_files+=("$known")

find_saved() {
  local f
  for f in "${saved_files[@]+"${saved_files[@]}"}"; do
    if grep -qE "Saved from: ${plan_re} ${1}([^A-Za-z0-9]|\$)" "$f"; then
      echo "$f"
      return 0
    fi
  done
  return 1
}

is_declined() {
  local line words re
  re="(^|[^0-9A-Za-z])${1} dropped: declined: \"([^\"]*)\""
  while IFS= read -r line; do
    [[ "$line" =~ $re ]] || continue
    words=$(printf '%s' "${BASH_REMATCH[2]}" | tr -s ' \t' ' ')
    words="${words# }"; words="${words% }"
    [ -n "$words" ] || continue
    [[ "$ask" == *"$words"* ]] && return 0
  done <<< "$round_changes"
  return 1
}

n_dropped=0; n_saved=0; n_declined=0
while IFS= read -r row; do
  id="${row%%@@*}"; st="${row#*@@}"
  [ "$st" = "dropped" ] || continue
  n_dropped=$((n_dropped + 1))
  if saved_in=$(find_saved "$id"); then
    echo "SAVED: $id $saved_in"
    n_saved=$((n_saved + 1))
  elif is_declined "$id"; then
    echo "DECLINED: $id"
    n_declined=$((n_declined + 1))
  else
    say_fail "$id was dropped but is not saved anywhere"
    echo "  hint: add 'Saved from: $plan_id $id' to a proposals/ file or the known-issues file, or give the Rounds reason '$id dropped: declined: \"<exact words from the Ask of record>\"'"
  fi
done <<< "$rows"

[ "$fail" = 0 ] || exit 1
echo "OK: $n_dropped dropped, $n_saved saved, $n_declined declined"
