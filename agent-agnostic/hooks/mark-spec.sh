#!/usr/bin/env bash
# Usage: mark-spec.sh status <spec> <id> <open|met|pick|dropped <reason>> | round <spec> <change> <result>
set -uo pipefail

err() { echo "mark-spec: $*" >&2; exit 1; }

tmp1=""; tmp2=""
trap 'rm -f "$tmp1" "$tmp2"' EXIT

no_pipe() { case "$1" in *'|'*) err "'|' is not allowed in $2" ;; esac; }

# set_status <in> <out> <id> <cell>; prints the new row on stdout
set_status() {
  awk -v id="$3" -v cell="$4" '
    function section(l) { return l ~ /^##[ \t]/ }
    {
      if (section($0)) { insp = ($0 ~ /^##[ \t]+Specs[ \t]*$/); hdr = 0 }
      else if (insp && $0 ~ /^\|/) {
        if (!hdr) { hdr = 1; if ($0 !~ /\|[ \t]*Status[ \t]*\|?[ \t]*$/) { print "NOSTATUS" > "/dev/stderr"; bad = 1 } }
        else if (index($0, "| " id " |") == 1) {
          n++
          if (!match($0, / \| [^|]*\|[ \t]*$/)) { bad = 1 }
          else { $0 = substr($0, 1, RSTART) "| " cell " |"; row = $0 }
        }
      }
      print
    }
    END {
      if (bad) exit 2
      if (n != 1) exit 3
      print row > "/dev/stderr"
    }' "$1" > "$2" 2> "$2.err"
  rc=$?
  msg=$(cat "$2.err"); rm -f "$2.err"
  case $rc in
    0) printf '%s\n' "$msg" ;;
    2) return 2 ;;
    *) return 3 ;;
  esac
}

# add_round <in> <out> <row>
add_round() {
  awk -v row="$3" '
    { lines[NR] = $0
      if ($0 ~ /^##[ \t]/) { inr = ($0 ~ /^##[ \t]+Rounds[ \t]*$/); if (inr) found = 1 }
      else if (inr && $0 ~ /^\|/) last = NR }
    END {
      if (!found || !last) exit 2
      for (i = 1; i <= NR; i++) { print lines[i]; if (i == last) print row }
    }' "$1" > "$2"
}

cmd="${1:-}"
today=$(date +%m-%d-%y)

case "$cmd" in
  status)
    spec="${2:-}"; id="${3:-}"; state="${4:-}"; reason="${5:-}"
    [ -n "$spec" ] && [ -n "$id" ] && [ -n "$state" ] \
      || err "usage: mark-spec.sh status <spec> <id> <open|met|pick|dropped <reason>>"
    [ -f "$spec" ] || err "spec file not found: $spec"
    no_pipe "$id" "id"
    case "$state" in
      open) cell='`open`' ;;
      met) cell='`met`' ;;
      pick) cell='`OPEN, user to pick`' ;;
      dropped)
        [ -n "$reason" ] || err "dropped requires a reason"
        no_pipe "$reason" "reason"
        cell='`dropped`' ;;
      *) err "invalid state '$state' (must be one of: open, met, pick, dropped)" ;;
    esac
    tmp1=$(mktemp) || err "mktemp failed"
    out=$(set_status "$spec" "$tmp1" "$id" "$cell" 2>&1); rc=$?
    case $rc in
      0) ;;
      2) err "Specs table missing or lacks a Status column in $spec" ;;
      *) err "expected exactly 1 Specs row for '$id' in $spec" ;;
    esac
    if [ "$state" = dropped ]; then
      tmp2=$(mktemp) || err "mktemp failed"
      add_round "$tmp1" "$tmp2" "| $today | $id dropped: $reason | dropped |" \
        || err "no Rounds table in $spec"
      mv "$tmp2" "$spec" || err "write failed"
      tmp2=""
    else
      mv "$tmp1" "$spec" || err "write failed"
      tmp1=""
    fi
    printf '%s\n' "$out"
    ;;
  round)
    spec="${2:-}"; change="${3:-}"; result="${4:-}"
    [ -n "$spec" ] && [ -n "$change" ] && [ -n "$result" ] \
      || err "usage: mark-spec.sh round <spec> <change> <result>"
    [ -f "$spec" ] || err "spec file not found: $spec"
    no_pipe "$change" "change"
    no_pipe "$result" "result"
    tmp1=$(mktemp) || err "mktemp failed"
    row="| $today | $change | $result |"
    add_round "$spec" "$tmp1" "$row" || err "no Rounds table in $spec"
    mv "$tmp1" "$spec" || err "write failed"
    tmp1=""
    printf '%s\n' "$row"
    ;;
  *) err "usage: mark-spec.sh <status|round> ..." ;;
esac
