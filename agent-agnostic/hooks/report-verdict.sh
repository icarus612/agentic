#!/usr/bin/env bash
# report-verdict.sh — append a new, enum-enforced verdict round to a review report.
#
# SYNOPSIS
#   report-verdict.sh <report-file> <verdict> <next> <blocking> <non-blocking> \
#                     [--base-sha <sha> --head-sha <sha>]
#
# DESCRIPTION
#   Invoked by the review gates (review-plan, review-code, review-pr) to open
#   a '## Round <n>' section: the ONLY way a verdict enters a report, so the
#   status vocabulary is enforced at write time, not by prose. Creates the
#   file (with a title line) if absent; round number is derived by counting
#   existing rounds. The reviewer appends its '### Findings' /
#   '### Open questions' sections after this header; validate-report.sh then
#   cross-checks the counts.
#
#   <verdict>  ready | tentative | rejected
#   <next>     proceed | impl-wrong | plan-wrong | map-wrong | needs-input
#   <blocking>, <non-blocking>  finding counts (non-negative integers)
#   --base-sha/--head-sha  40-hex anchors, both or neither; added as header lines
#
#   Enforced here:
#     - ready/tentative  -> next must be 'proceed', blocking must be 0
#     - rejected         -> next must be a kickback code or 'needs-input';
#                           unless needs-input, blocking must be >= 1
#
# EXIT CODES
#   0 - round appended (prints the new round heading)
#   1 - usage error or contract violation (nothing written)
set -uo pipefail

err() { echo "report-verdict: $*" >&2; exit 1; }

usage="usage: report-verdict.sh <report-file> <verdict> <next> <blocking> <non-blocking> [--base-sha <sha> --head-sha <sha>]"
file="${1:-}"; verdict="${2:-}"; next="${3:-}"; blocking="${4:-}"; nonblocking="${5:-}"
[ -n "$file" ] && [ -n "$verdict" ] && [ -n "$next" ] && [ -n "$blocking" ] && [ -n "$nonblocking" ] \
  || err "$usage"
[ "$#" -gt 5 ] && shift 5 || shift "$#"

base_sha=""; head_sha=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --base-sha|--head-sha)
      [ "$#" -ge 2 ] || err "$1 requires a value"
      case "$2" in --*) err "$1 requires a value, got '$2'" ;; esac
      if [ "$1" = "--base-sha" ]; then base_sha="$2"; else head_sha="$2"; fi
      shift 2 ;;
    *) err "unknown argument '$1'. $usage" ;;
  esac
done
if [ -n "$base_sha" ] || [ -n "$head_sha" ]; then
  [ -n "$base_sha" ] && [ -n "$head_sha" ] || err "--base-sha and --head-sha must be given together"
  printf '%s' "$base_sha" | grep -qE '^[0-9a-f]{40}$' || err "--base-sha must be 40 lowercase hex characters, got '$base_sha'"
  printf '%s' "$head_sha" | grep -qE '^[0-9a-f]{40}$' || err "--head-sha must be 40 lowercase hex characters, got '$head_sha'"
fi

case "$verdict" in ready|tentative|rejected) : ;;
  *) err "invalid verdict '$verdict' (must be: ready | tentative | rejected)" ;; esac
case "$next" in proceed|impl-wrong|plan-wrong|map-wrong|needs-input) : ;;
  *) err "invalid next '$next' (must be: proceed | impl-wrong | plan-wrong | map-wrong | needs-input)" ;; esac
case "$blocking" in ''|*[!0-9]*) err "blocking must be a non-negative integer, got '$blocking'" ;; esac
case "$nonblocking" in ''|*[!0-9]*) err "non-blocking must be a non-negative integer, got '$nonblocking'" ;; esac

if [ "$verdict" != "rejected" ]; then
  [ "$next" = "proceed" ] || err "verdict '$verdict' requires next 'proceed', got '$next'"
  [ "$blocking" -eq 0 ] || err "verdict '$verdict' requires 0 blocking findings, got $blocking"
else
  [ "$next" != "proceed" ] || err "verdict 'rejected' requires a kickback code or 'needs-input', not 'proceed'"
  if [ "$next" != "needs-input" ]; then
    [ "$blocking" -ge 1 ] || err "verdict 'rejected' with next '$next' requires >= 1 blocking finding"
  fi
fi

if [ ! -f "$file" ]; then
  printf '# %s\n' "$(basename "$file" .md)" > "$file" || err "cannot create $file"
fi

round=$(( $(grep -cE '^## Round [0-9]+' "$file") + 1 ))
{
  printf '\n## Round %s — %s\n\n' "$round" "$(date +%m-%d-%y)"
  printf '```\nverdict: %s\nnext: %s\nblocking: %s\nnon-blocking: %s\n' \
    "$verdict" "$next" "$blocking" "$nonblocking"
  [ -z "$base_sha" ] || printf 'base: %s\nhead: %s\n' "$base_sha" "$head_sha"
  printf '```\n'
}>> "$file" || err "append failed"

echo "## Round $round — verdict: $verdict, next: $next"
