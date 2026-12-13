#!/usr/bin/env bash
# base-race-check.sh scan|record|covers|lane-merge (plan base-race-quick-check D3-D6); exit 0 ok, 1 usage/FAIL, scan 2 hit 3 ineligible
set -uo pipefail

err() { echo "base-race-check: $*" >&2; exit 1; }

hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

sub="${1:-}"
case "$sub" in
  scan|record|covers|lane-merge) shift ;;
  *) err "usage: base-race-check.sh scan|record|covers|lane-merge <worktree> [flags]" ;;
esac
wt="${1:-}"
[ -n "$wt" ] || err "$sub: worktree path required"
shift
[ -d "$wt" ] || err "worktree not found: $wt"
wt=$(cd "$wt" && pwd)

ref="" prreview="" report="" symbols="" hitarg="" evidence="" racereview="" parent=""
have_symbols=0 have_hit=0 have_evidence=0
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || err "$sub: flag $1 needs a value"
  case "$1" in
    --base) ref="$2" ;;
    --pr-review) prreview="$2" ;;
    --report) report="$2" ;;
    --symbols) symbols="$2"; have_symbols=1 ;;
    --hit) hitarg="$2"; have_hit=1 ;;
    --evidence) evidence="$2"; have_evidence=1 ;;
    --race-review) racereview="$2" ;;
    --parent) parent="$2" ;;
    *) err "$sub: unknown flag $1" ;;
  esac
  shift 2
done

g() { git -C "$wt" "$@"; }

normalize() { sed -E 's/^\.?\///; s/\/+$//'; }

plans=$("$hookdir/resolve-config.sh" CLAUDE_PROJECT_PLANS_DIR --default /project-plans/ --root "$wt" 2>/dev/null || echo /project-plans/)
plans="${plans#"$wt"}"
plans=$(printf '%s' "$plans" | normalize)
docs_err=$(mktemp)
docs=$("$hookdir/resolve-config.sh" CLAUDE_DOCS_DIR --default /docs --root "$wt" --expect path 2>"$docs_err")
if [ $? -ne 0 ]; then
  if grep -qF -e 'must be a local path' "$docs_err"; then
    cat "$docs_err" >&2
    rm -f "$docs_err"
    err "CLAUDE_DOCS_DIR was rejected by resolve-config.sh"
  fi
  docs=/docs
fi
rm -f "$docs_err"
docs="${docs#"$wt"}"
docs=$(printf '%s' "$docs" | normalize)

HEX40='^[0-9a-f]{40}$'

under() { [ -n "$2" ] && { [ "$1" = "$2" ] || [[ "$1" == "$2"/* ]]; }; }
is_plans() { under "$1" "$plans"; }
is_docs() { under "$1" "$docs"; }
is_changelog() {
  local b
  b=$(basename -- "$1" | tr '[:upper:]' '[:lower:]')
  [[ "$b" =~ ^changelog(\.[^./]+)?$ ]]
}
trim() { sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'; }

# Fails (prints nothing) when any path name contains a newline; NULs become \001 so the raw stream fits a variable.
paths() {
  local raw
  raw=$(g diff --no-renames --name-only -z "$1" "$2" 2>/dev/null | tr '\0' '\001')
  [[ "$raw" != *$'\n'* ]] || return 1
  printf '%s' "$raw" | tr '\001' '\n' | sed '/^$/d' | sort -u
}
blob() { g rev-parse --verify -q "$1:$2" 2>/dev/null || echo absent; }
in_set() { printf '%s\n' "$2" | grep -qFx -e "$1"; }

last_header() {
  [ -f "$1" ] || return 1
  local ln
  ln=$(grep -n -e '^## Round [0-9]' "$1" | tail -n 1 | cut -d: -f1)
  [ -n "$ln" ] || return 1
  tail -n +"$ln" "$1" | awk '/^```/{n++;next} n==1'
}
hkey() { printf '%s\n' "$1" | grep -m1 -e "^$2:" | sed -E "s/^$2:[[:space:]]*//" | trim; }

resolve_ref() {
  [ -n "$ref" ] || err "$sub: --base required"
  Bn=$(g rev-parse --verify -q "$ref^{commit}") || err "$sub: cannot resolve base ref: $ref"
}

tree_ok() {
  local H="$1" B0="$2" Bm="$3" p a b mb all
  a=$(paths "$H" HEAD) || return 1
  b=$(paths "$Bm" HEAD) || return 1
  mb=$(paths "$B0" "$Bm") || return 1
  all=$(printf '%s\n%s\n' "$a" "$b" | sed '/^$/d' | sort -u)
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" && continue
    is_plans "$p" && continue
    if in_set "$p" "$mb"; then
      [ "$(blob HEAD "$p")" = "$(blob "$Bm" "$p")" ] || return 1
    else
      [ "$(blob HEAD "$p")" = "$(blob "$H" "$p")" ] || return 1
    fi
  done <<<"$all"
  return 0
}

scan_run() {
  local B0="none" H="none" overlap="none" hdr verdict next b h
  local anchored=0
  if [ -f "$prreview" ] && hdr=$(last_header "$prreview"); then
    verdict=$(hkey "$hdr" verdict); next=$(hkey "$hdr" next)
    b=$(hkey "$hdr" base); h=$(hkey "$hdr" head)
    if { [ "$verdict" = ready ] || [ "$verdict" = tentative ]; } && [ "$next" = proceed ] \
      && [[ "$b" =~ $HEX40 ]] && [[ "$h" =~ $HEX40 ]]; then
      anchored=1; B0="$b"; H="$h"
    fi
  fi

  local Bc="" In="" ancestor=0 hvalid=0 nlfail=0
  if [ "$anchored" = 1 ]; then
    git -C "$wt" merge-base --is-ancestor "$B0" "$Bn" 2>/dev/null && ancestor=1
    g cat-file -e "$H^{commit}" 2>/dev/null && hvalid=1
    if [ "$ancestor" = 1 ] && [ "$hvalid" = 1 ]; then
      Bc=$(paths "$B0" "$H") && In=$(paths "$B0" "$Bn") || nlfail=1
      local ov
      ov=$(comm -12 <(printf '%s\n' "$Bc") <(printf '%s\n' "$In") | while IFS= read -r p; do
        [ -n "$p" ] && is_changelog "$p" && printf '%s\n' "$p"
      done | paste -sd, -)
      [ -n "$ov" ] && overlap="$ov"
    fi
  fi
  printf 'ANCHOR-BASE: %s\nANCHOR-HEAD: %s\nINCOMING-BASE: %s\nCHANGELOG-OVERLAP: %s\n' "$B0" "$H" "$Bn" "$overlap"

  if [ "$nlfail" = 1 ]; then echo "INELIGIBLE: path name contains a newline"; return 3; fi
  if [ "$anchored" = 0 ]; then echo "INELIGIBLE: no anchored passing review round"; return 3; fi
  if [ "$Bn" = "$B0" ]; then echo "INELIGIBLE: incoming base equals anchor base"; return 3; fi
  if [ "$ancestor" = 0 ]; then echo "INELIGIBLE: anchor base is not an ancestor of incoming base"; return 3; fi

  local Bm bridged=0 outside p hp
  Bm=$(g merge-base HEAD "$Bn" 2>/dev/null || true)
  if [ "$hvalid" = 1 ]; then
    hp=$(paths "$H" HEAD) || { echo "INELIGIBLE: path name contains a newline"; return 3; }
    outside=0
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      is_plans "$p" || { outside=1; break; }
    done <<<"$hp"
    if [ "$outside" = 0 ]; then bridged=1
    elif [ -n "$Bm" ] && [ "$Bm" != "$B0" ] && tree_ok "$H" "$B0" "$Bm"; then bridged=1; fi
  fi
  if [ "$bridged" = 0 ]; then echo "INELIGIBLE: branch changed since reviewed head"; return 3; fi
  if [ "$overlap" = none ]; then echo "INELIGIBLE: no changelog overlap"; return 3; fi

  while IFS= read -r p; do
    [ -n "$p" ] || continue
    if in_set "$p" "$In" && ! is_changelog "$p"; then echo "HIT: R1 $p"; return 2; fi
  done <<<"$Bc"

  local code="" d dirs="" dn
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" && continue
    is_plans "$p" && continue
    is_docs "$p" && continue
    code+="$p"$'\n'
    dn=$(dirname -- "$p")
    while [ "$dn" != "." ] && [ "$dn" != "/" ]; do
      dirs+="$dn"$'\n'
      dn=$(dirname -- "$dn")
    done
  done <<<"$Bc"
  dirs=$(printf '%s' "$dirs" | sort -u)

  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" && continue
    is_plans "$p" && continue
    if [[ "${p%%/*}" == .* ]] || [[ "$p" != */* ]]; then echo "HIT: R2 $p"; return 2; fi
    if [ -n "$dirs" ] && printf '%s\n' "$dirs" | grep -qFx -e "$(dirname -- "$p")"; then
      echo "HIT: R2 $p"; return 2
    fi
  done <<<"$In"

  declare -A content=()
  local cp tok base stem
  while IFS= read -r cp; do
    [ -n "$cp" ] || continue
    content["$cp"]=$(g show "HEAD:$cp" 2>/dev/null | tr -d '\0') || true
  done <<<"$code"
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" && continue
    is_plans "$p" && continue
    base=$(basename -- "$p")
    stem="${base%.*}"
    [ -n "$stem" ] || stem="$base"
    for tok in "$p" "$base" "$stem"; do
      [ -n "$tok" ] || continue
      for cp in "${!content[@]}"; do
        [ -n "${content[$cp]}" ] || continue
        if printf '%s\n' "${content[$cp]}" | grep -Fw -q -e "$tok"; then
          echo "HIT: R3 $p referenced-by $cp"; return 2
        fi
      done
    done
  done <<<"$In"

  echo CLEAN
  local line text
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" && continue
    is_plans "$p" && continue
    while IFS= read -r line; do
      text=$(printf '%s' "$line" | sed -E 's/^@@[^@]*@@//' | trim)
      echo "SYMBOL-CANDIDATE: $p $text"
    done < <(g diff -U0 --no-renames "$B0" "$Bn" -- ":(literal)$p" | grep -e '^@@')
  done <<<"$In"
  return 0
}

do_scan() {
  [ -n "$prreview" ] || err "scan: --pr-review required"
  resolve_ref
  scan_run
  exit $?
}

do_record() {
  [ -n "$prreview" ] || err "record: --pr-review required"
  [ -n "$report" ] || err "record: --report required"
  [ "$have_symbols" = 1 ] || err "record: --symbols required"
  [ "$have_hit" = "$have_evidence" ] || err "record: --hit and --evidence must be given together"
  resolve_ref
  local out rc
  out=$(scan_run)
  rc=$?
  [ "$rc" -le 3 ] && [ "$rc" -ne 1 ] || err "record: scan failed"

  local abase ahead ibase overlap result bullet mech sym rule rpath reason
  abase=$(printf '%s\n' "$out" | sed -n 's/^ANCHOR-BASE: //p')
  ahead=$(printf '%s\n' "$out" | sed -n 's/^ANCHOR-HEAD: //p')
  ibase=$(printf '%s\n' "$out" | sed -n 's/^INCOMING-BASE: //p')
  overlap=$(printf '%s\n' "$out" | sed -n 's/^CHANGELOG-OVERLAP: //p')
  case "$rc" in
    0)
      sym="$symbols"; mech="scan clean"
      if [ "$have_hit" = 1 ]; then result=hit; bullet="- R4: $hitarg — $evidence"
      else result=clean; bullet=""; fi ;;
    2)
      result=hit; sym="not reached"
      local hl
      hl=$(printf '%s\n' "$out" | grep -m1 -e '^HIT: ')
      rule=$(printf '%s' "$hl" | awk '{print $2}')
      rpath=$(printf '%s' "$hl" | awk '{print $3}')
      mech="scan hit $rule"
      case "$rule" in
        R1) bullet="- R1: $rpath — changed on both sides of the race window" ;;
        R2) bullet="- R2: $rpath — incoming change to shared config or a code directory" ;;
        R3) bullet="- R3: $rpath — referenced by $(printf '%s' "$hl" | awk '{print $5}')" ;;
      esac ;;
    3)
      result=ineligible; sym="not reached"; mech="scan ineligible"
      reason=$(printf '%s\n' "$out" | grep -m1 -e '^INELIGIBLE: ' | sed 's/^INELIGIBLE: //')
      bullet="- INELIGIBLE: scan — $reason" ;;
  esac

  local n=1 title
  if [ -f "$report" ]; then
    n=$(( $(grep -c -e '^## Round [0-9]' "$report") + 1 ))
  else
    title=$(basename -- "$report"); title="${title%.md}"
    printf '# %s\n' "$title" >"$report" || err "record: cannot write $report"
  fi
  {
    printf '\n## Round %s — %s\n\n' "$n" "$(date +%m-%d-%y)"
    printf '```\n'
    printf 'result: %s\nanchor-base: %s\nanchor-head: %s\nincoming-base: %s\nchangelog-overlap: %s\n' \
      "$result" "$abase" "$ahead" "$ibase" "$overlap"
    printf '```\n\n### Hit\n'
    if [ -n "$bullet" ]; then printf '%s\n\n' "$bullet"; else printf '\n'; fi
    printf '### Checked\n- mechanical: %s\n- symbols: %s\n' "$mech" "$sym"
  } >>"$report" || err "record: cannot write $report"
  echo "## Round $n — result: $result"
  exit 0
}

do_covers() {
  [ -n "$prreview" ] || err "covers: --pr-review required"
  resolve_ref
  local Bm hdr verdict next b h
  Bm=$(g merge-base HEAD "$Bn" 2>/dev/null) || err "covers: no merge base between HEAD and $ref"
  if ! hdr=$(last_header "$prreview"); then echo "NOT-COVERED: no passing review round"; exit 1; fi
  verdict=$(hkey "$hdr" verdict); next=$(hkey "$hdr" next)
  if { [ "$verdict" != ready ] && [ "$verdict" != tentative ]; } || [ "$next" != proceed ]; then
    echo "NOT-COVERED: no passing review round"; exit 1
  fi
  b=$(hkey "$hdr" base); h=$(hkey "$hdr" head)
  if [ -z "$b" ] && [ -z "$h" ]; then echo "COVERED: legacy round, coverage not checked"; exit 0; fi
  if ! [[ "$b" =~ $HEX40 ]] || ! [[ "$h" =~ $HEX40 ]]; then
    echo "NOT-COVERED: malformed review anchors"; exit 1
  fi
  if [ "$Bm" = "$b" ]; then echo "COVERED: base unmoved since the review"; exit 0; fi
  if [ -n "$racereview" ] && [ -f "$racereview" ] && hdr=$(last_header "$racereview"); then
    if [ "$(hkey "$hdr" result)" = clean ] \
      && [ "$(hkey "$hdr" anchor-base)" = "$b" ] \
      && [ "$(hkey "$hdr" anchor-head)" = "$h" ] \
      && [ "$(hkey "$hdr" incoming-base)" = "$Bm" ] \
      && tree_ok "$h" "$b" "$Bm"; then
      echo "COVERED: race"; exit 0
    fi
  fi
  echo "NOT-COVERED: base moved since the passing round and no clean race round bridges it"
  exit 1
}

do_lane_merge() {
  [ -n "$parent" ] || err "lane-merge: --parent required"
  [ -n "$report" ] || err "lane-merge: --report required"
  [ -f "$report" ] || err "lane-merge: report file not found: $report"
  resolve_ref
  local P Bm M X
  P=$(g rev-parse --verify -q "$parent^{commit}") || err "lane-merge: cannot resolve parent: $parent"
  Bm="$Bn"
  M=$(g rev-parse --verify -q HEAD) || err "lane-merge: no HEAD in $wt"

  local dirty=0 line p
  while IFS= read -r line; do
    p="${line:3}"
    [[ "$p" =~ (^|/)\.artifacts(/|$) ]] && continue
    echo "UNCOMMITTED: $p"; dirty=1
  done < <(g -c core.quotepath=false status --porcelain 2>/dev/null)
  [ "$dirty" = 0 ] || exit 1

  local fails=0
  fail() { echo "FAIL: $*"; fails=$((fails + 1)); }
  nl_fail() { echo "FAIL: path name contains a newline"; exit 1; }
  g merge-base --is-ancestor "$Bm" "$M" 2>/dev/null || fail "base $Bm is not an ancestor of the merge commit"
  g merge-base --is-ancestor "$P" "$M" 2>/dev/null || fail "parent $P is not an ancestor of the merge commit"
  X=$(g merge-base "$P" "$Bm" 2>/dev/null) || err "lane-merge: no merge base between parent and base"

  local pm bm_set xb all xp
  pm=$(paths "$P" "$M") || nl_fail
  bm_set=$(paths "$Bm" "$M") || nl_fail
  all=$(printf '%s\n%s\n' "$pm" "$bm_set" | sed '/^$/d' | sort -u)
  xb=$(paths "$X" "$Bm") || nl_fail
  xp=$(paths "$X" "$P") || nl_fail
  local C=() cl_claims
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    if is_changelog "$p"; then
      local bM; bM=$(blob "$M" "$p")
      if [ "$bM" != "$(blob "$P" "$p")" ] && [ "$bM" != "$(blob "$Bm" "$p")" ]; then C+=("$p"); fi
      continue
    fi
    if in_set "$p" "$xb"; then
      [ "$(blob "$M" "$p")" = "$(blob "$Bm" "$p")" ] || fail "non-changelog path $p matches neither side"
    else
      [ "$(blob "$M" "$p")" = "$(blob "$P" "$p")" ] || fail "non-changelog path $p matches neither side"
    fi
  done <<<"$all"

  cl_claims=$(claims_from_report "$report" "$wt" 2>/dev/null | sort -u)
  for p in "${C[@]+"${C[@]}"}"; do
    in_set "$p" "$cl_claims" || fail "UNREPORTED changelog resolution $p"
  done
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" || fail "claim outside changelog scope $p"
  done <<<"$cl_claims"

  local cnt L added
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    is_changelog "$p" || continue
    added=$(g diff --no-renames "$X" "$P" -- ":(literal)$p" | grep -e '^+' | grep -v -e '^+++' | sed 's/^+//' | grep -v -e '^[[:space:]]*$' | sort | uniq -c)
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      line="${line#"${line%%[![:space:]]*}"}"
      cnt="${line%% *}"; L="${line#* }"
      local have=0
      if [ "$(blob "$M" "$p")" != absent ]; then
        have=$(g show "$M:$p" | grep -cxF -e "$L")
      fi
      [ "$have" -ge "$cnt" ] || fail "branch changelog entry dropped $p: $L"
    done <<<"$added"
  done <<<"$xp"

  [ "$fails" = 0 ] || exit 1
  echo "OK: race merge verified (${#C[@]} changelog resolutions)"
  exit 0
}

claims_from_report() {
  local rpt="$1" root="$2" resolved_root
  resolved_root=$(realpath -m -- "$root" 2>/dev/null || printf '%s' "$root")
  awk '/^## Files touched/{f=1;next} /^## /{f=0} f' "$rpt" \
    | grep -E '^[[:space:]]*[-*][[:space:]]+\S' \
    | while IFS= read -r line; do
        remainder=$(printf '%s' "$line" | sed -E 's/^[[:space:]]*[-*][[:space:]]+//')
        backticks=$(printf '%s' "$remainder" | grep -oE '`[^`]+`')
        bt_count=$(printf '%s\n' "$backticks" | sed '/^$/d' | wc -l | tr -d ' ')
        if [ "$bt_count" -ge 1 ]; then
          token=$(printf '%s\n' "$backticks" | head -n1)
          token="${token#\`}"
          token="${token%\`}"
        else
          token=$(printf '%s' "$remainder" | awk '{print $1}')
          token="${token%,}"; token="${token%;}"; token="${token%:}"
        fi
        tlen=${#token}
        if [ "$tlen" -ge 2 ]; then
          first_c="${token:0:1}"; last_c="${token: -1}"
          if { [ "$first_c" = "'" ] && [ "$last_c" = "'" ]; } || { [ "$first_c" = '"' ] && [ "$last_c" = '"' ]; }; then
            token="${token:1:tlen-2}"
          fi
        fi
        case "$token" in
          ./*) token="${token#./}" ;;
        esac
        case "$token" in
          /*)
            resolved_token=$(realpath -m -- "$token" 2>/dev/null || printf '%s' "$token")
            case "$resolved_token" in
              "$resolved_root") token="" ;;
              "$resolved_root"/*) token="${resolved_token#"$resolved_root"/}" ;;
              *) token="$resolved_token" ;;
            esac
            ;;
        esac
        [ -n "$token" ] || continue
        printf '%s\n' "$token"
      done
}

case "$sub" in
  scan) do_scan ;;
  record) do_record ;;
  covers) do_covers ;;
  lane-merge) do_lane_merge ;;
esac
