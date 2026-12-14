#!/usr/bin/env bash
# validate-plan.sh — structural (schema) checks for a plan and its spec sibling.
#
# SYNOPSIS
#   validate-plan.sh <plan-file>
#
# CHECKS
#   1-5  Plan: syllabus first; phases have subphases; checkbox <-> detail
#        block 1:1 ('**N.M:' or '### N.M'); (after:) targets real; graph acyclic.
#   6    Spec sibling exists: proposals/<id>.md -> <id>.spec.md,
#        <dir>/plan.md -> <dir>/spec.md, other <x>.md -> <x>.spec.md.
#        Missing => one FAIL, spec-dependent checks skipped.
#   7    Spec has an Ask of record (heading level 3-6, non-empty body) above
#        '## Specs'.
#   8    '## Specs' table (ID | Spec | Status): >=1 row, IDs S<n> unique, status
#        in open|met|dropped|OPEN, user to pick (one backtick pair allowed);
#        '## Rounds' header present; each 'dropped' ID named in a Rounds row.
#   9    The plan carries no Ask of record heading (it lives in spec.md).
#   10   Every detail block has a 'Specs:' line citing existing IDs.
#   11   Every spec ID is cited by a block or named on a 'Not planned:' line.
#   12   A detail block whose 'File scope' names a hooks/*.sh|py|json or a
#        settings(.local).json path requires a pre-syllabus '> [!WARNING]'
#        block listing that subphase; every listed ID must be in the syllabus.
#   Lane scope disjointness and ask/spec/plan faithfulness are the
#   reviewer's (INFO lines).
#
# EXIT CODES
#   0 - valid (INFO lines may still print)
#   1 - violations ('FAIL:' lines), or usage/read error
set -uo pipefail

plan="${1:-}"
[ -n "$plan" ] || { echo "usage: validate-plan.sh <plan-file>" >&2; exit 1; }
[ -f "$plan" ] || { echo "FAIL: plan file not found: $plan" >&2; exit 1; }

fail=0
say_fail() { echo "FAIL: $*"; fail=1; }

# --- 1. syllabus is the first section --------------------------------------
first_heading=$(grep -m1 -E '^## ' "$plan" || true)
case "$first_heading" in
  "## Phase syllabus"*) : ;;
  *) say_fail "first '## ' section must be '## Phase syllabus' (found: '${first_heading:-none}')" ;;
esac

# --- syllabus block = from the heading to the next '## ' -------------------
syllabus=$(awk '/^## Phase syllabus/{f=1;next} /^## /{if(f)exit} f' "$plan")
[ -n "$syllabus" ] || say_fail "empty or missing Phase syllabus section"

# --- 2. every phase bullet has >=1 subphase checkbox -----------------------
echo "$syllabus" | awk '
  /^- \[/ { if (phase != "" && subs == 0) printf "FAIL: phase with no subphase checkboxes: %s\n", phase
            phase=$0; subs=0; next }
  /^  +- \[/ { subs++ }
  END { if (phase != "" && subs == 0) printf "FAIL: phase with no subphase checkboxes: %s\n", phase }
' | while IFS= read -r line; do echo "$line"; done
# re-detect failure from subshell output
if echo "$syllabus" | awk '
  /^- \[/ { if (phase != "" && subs == 0) bad=1; phase=$0; subs=0; next }
  /^  +- \[/ { subs++ }
  END { if (phase != "" && subs == 0) bad=1; exit bad?0:1 }
'; then fail=1; fi

# --- collect syllabus subphase IDs (e.g. '1.1', '10.2') --------------------
syl_ids=$(echo "$syllabus" | grep -oE '^\s+- \[[^]]*\]\s+[0-9]+\.[0-9]+:' \
  | grep -oE '[0-9]+\.[0-9]+' | sort -u)
[ -n "$syl_ids" ] || say_fail "no '<phase>.<subphase>:' checkbox entries found in the syllabus"

# --- collect detail-block IDs (below the syllabus) --------------------------
# A detail block opens with its subphase id in either of the two markups the
# plans in the wild use: a bold lead-in ('**N.M:') or a markdown heading
# ('### N.M — Title'). plan-format fixes the ID, not the markup, so accept
# both — matching only one of them fails every plan written in the other.
# The trailing class stops '1.1' from also matching '1.10'.
detail_open='^(\*\*|#{2,6}[[:space:]]+)'
detail_close='([[:space:]]|:|$)'

# --- 3. 1:1 checkbox <-> detail block --------------------------------------
detail_ids=$(awk '/^## Phase syllabus/{f=1;next} /^## /{f=0} !f' "$plan" \
  | grep -oE "${detail_open}[0-9]+\.[0-9]+${detail_close}" \
  | grep -oE '[0-9]+\.[0-9]+' | sort -u)

for id in $syl_ids; do
  echo "$detail_ids" | grep -qx "$id" \
    || say_fail "syllabus subphase $id has no detail block ('**$id:' or '### $id ...')"
done
for id in $detail_ids; do
  echo "$syl_ids" | grep -qx "$id" || say_fail "detail block $id has no syllabus checkbox"
done
for id in $syl_ids; do
  n=$(grep -cE "${detail_open}${id//./\\.}${detail_close}" "$plan")
  [ "$n" -le 1 ] || say_fail "subphase $id has $n detail blocks (must be exactly 1)"
done

# --- 4. (after:) targets are real IDs --------------------------------------
edges=""  # "from to" pairs
while IFS= read -r line; do
  id=$(echo "$line" | grep -oE '[0-9]+\.[0-9]+:' | head -1 | tr -d ':')
  afters=$(echo "$line" | grep -oE '\(after:[^)]*\)' | grep -oE '[0-9]+\.[0-9]+' || true)
  for a in $afters; do
    echo "$syl_ids" | grep -qx "$a" || say_fail "subphase $id depends on nonexistent ID $a"
    edges="$edges$id $a\n"
  done
done < <(echo "$syllabus" | grep -E '^\s+- \[')

# --- 5. acyclic dependency graph -------------------------------------------
if [ -n "$edges" ]; then
  if ! printf '%b' "$edges" | awk '
    NF==2 { adj[$1] = adj[$1] " " $2; nodes[$1]=1; nodes[$2]=1 }
    function visit(n,   i, k, parts) {
      if (state[n] == 1) { return 1 }         # back-edge: cycle
      if (state[n] == 2) { return 0 }
      state[n] = 1
      split(adj[n], parts, " ")
      for (i in parts) { k = parts[i]; if (k != "" && visit(k)) return 1 }
      state[n] = 2; return 0
    }
    END { for (n in nodes) if (visit(n)) { print "cycle involving " n; exit 1 } }
  ' >/dev/null; then
    say_fail "dependency graph has a cycle in its (after:) edges"
  fi
fi

# --- 6. spec sibling --------------------------------------------------------
plan_dir=$(dirname "$plan")
plan_base=$(basename "$plan")
if [ "$plan_base" = "plan.md" ]; then
  spec="$plan_dir/spec.md"
else
  spec="$plan_dir/${plan_base%.md}.spec.md"
fi

# --- 9. no Ask of record in the plan ---------------------------------------
if grep -iE '^#{1,6}[[:space:]]+.*ask of record' "$plan" >/dev/null; then
  say_fail "plan contains an Ask of record heading — the ask lives in spec.md ($spec), not the plan"
fi

if [ ! -f "$spec" ]; then
  say_fail "spec file not found: expected $spec"
else
  spec_text=$(cat "$spec")
  spec_pre=$(printf '%s\n' "$spec_text" | awk '/^## Specs/{exit} {print}')

  # --- 7. spec Ask of record -----------------------------------------------
  ask_match=$(printf '%s\n' "$spec_pre" | grep -inE '^#{3,6}[[:space:]]+.*ask of record' | head -1 || true)
  if [ -z "$ask_match" ]; then
    say_fail "spec has no Ask of record section — a heading (### through ######) containing \"ask of record\" must appear above '## Specs'"
  else
    ask_lineno="${ask_match%%:*}"
    ask_level=$(printf '%s\n' "${ask_match#*:}" | grep -oE '^#{3,6}' | awk '{print length}')
    ask_body=$(printf '%s\n' "$spec_pre" | awk -v start="$ask_lineno" -v lvl="$ask_level" '
      NR <= start { next }
      match($0, /^#+[ \t]/) { if ((RLENGTH - 1) <= lvl) exit; next }
      /^[ \t]*$/ { next }
      { print }
    ')
    [ -n "$ask_body" ] || say_fail "spec Ask of record section is empty — it must carry the verbatim ask text"
  fi

  # --- 8. Specs / Rounds tables --------------------------------------------
  table_head() { grep -m1 -E '^[[:space:]]*\|' | tr -d ' \t' | tr 'A-Z' 'a-z'; }
  table_rows() { awk '/^[ \t]*\|/ { if (!h) { h=1; next } if ($0 ~ /^[ \t]*\|[ \t:|-]*$/) next; print }'; }
  section() { printf '%s\n' "$spec_text" | awk -v want="## $1" '$0 ~ "^" want "([ \t]|$)" {f=1;next} /^## /{if(f)exit} f'; }

  specs_sec=$(section Specs)
  rounds_sec=$(section Rounds)
  spec_ids=""
  spec_ok=0
  dropped_ids=""

  if [ "$(printf '%s\n' "$specs_sec" | table_head)" != "|id|spec|status|" ]; then
    say_fail "spec has no '## Specs' table with header '| ID | Spec | Status |'"
  else
    rows=$(printf '%s\n' "$specs_sec" | table_rows | awk -F'|' '{
      id=$2; st=$4
      gsub(/^[ \t]+|[ \t]+$/, "", id); gsub(/^[ \t]+|[ \t]+$/, "", st)
      if (length(st) >= 2 && st ~ /^`.*`$/) st = substr(st, 2, length(st) - 2)
      print id "@@" st
    }')
    if [ -z "$rows" ]; then
      say_fail "spec '## Specs' table has no data rows"
    else
      spec_ok=1
      while IFS= read -r row; do
        id="${row%%@@*}"; st="${row#*@@}"
        if ! printf '%s\n' "$id" | grep -qxE 'S[0-9]+'; then
          say_fail "spec ID '$id' is not of the form S<n>"
          continue
        fi
        if printf '%s\n' "$spec_ids" | grep -qxF "$id"; then
          say_fail "spec ID $id appears more than once"
          continue
        fi
        spec_ids="$spec_ids$id"$'\n'
        case "$st" in
          open|met|"OPEN, user to pick") : ;;
          dropped) dropped_ids="$dropped_ids$id"$'\n' ;;
          *) say_fail "spec $id has invalid status '$st' (open | met | dropped | OPEN, user to pick)" ;;
        esac
      done <<< "$rows"
    fi
  fi

  if [ "$(printf '%s\n' "$rounds_sec" | table_head)" != "|date|change|result|" ]; then
    say_fail "spec has no '## Rounds' table with header '| Date | Change | Result |'"
  fi
  round_changes=$(printf '%s\n' "$rounds_sec" | table_rows | awk -F'|' '{print $3}')
  for id in $dropped_ids; do
    printf '%s\n' "$round_changes" | grep -qE "(^|[^0-9A-Za-z])${id}([^0-9]|\$)" \
      || say_fail "spec $id is dropped but no Rounds row names $id in its Change cell"
  done

  # --- 10. citations; 11. coverage -----------------------------------------
  blocks=$(awk '
    function flush() { if (cur != "") print cur "@@" ids; cur = ""; ids = "" }
    /^## Phase syllabus/ { flush(); insyl = 1; next }
    /^## / { flush(); insyl = 0 }
    insyl { next }
    /^(\*\*|#+[ \t]+)[0-9]+\.[0-9]+([ \t:]|$)/ {
      flush(); line = $0; sub(/^(\*\*|#+[ \t]+)/, "", line)
      match(line, /^[0-9]+\.[0-9]+/); cur = substr(line, 1, RLENGTH); next
    }
    cur != "" && match($0, /Specs(\*\*)?:/) {
      rest = substr($0, RSTART + RLENGTH)
      while (match(rest, /S[0-9]+/)) { ids = ids " " substr(rest, RSTART, RLENGTH); rest = substr(rest, RSTART + RLENGTH) }
    }
    END { flush() }
  ' "$plan")
  cited=""
  while IFS= read -r blk; do
    [ -n "$blk" ] || continue
    bid="${blk%%@@*}"; bids="${blk#*@@}"
    if [ -z "${bids// /}" ]; then
      say_fail "subphase $bid has no 'Specs:' line citing at least one spec ID"
      continue
    fi
    for c in $bids; do
      cited="$cited$c"$'\n'
      if [ "$spec_ok" = 1 ] && ! printf '%s\n' "$spec_ids" | grep -qxF "$c"; then
        say_fail "subphase $bid cites $c, which is not in the spec table"
      fi
    done
  done <<< "$blocks"

  if [ "$spec_ok" = 1 ]; then
    not_planned=$(grep -F 'Not planned:' "$plan" | grep -oE 'S[0-9]+' || true)
    for id in $spec_ids; do
      printf '%s\n%s\n' "$cited" "$not_planned" | grep -qxF "$id" \
        || say_fail "spec $id is neither cited by a detail block nor named on a 'Not planned:' line"
    done
  fi
fi

# --- 12. guard-hook warning block ------------------------------------------
hook_ids=$(awk '
  /^## Phase syllabus/ { insyl = 1; next }
  /^## / { insyl = 0 }
  insyl { next }
  /^(\*\*|#+[ \t]+)[0-9]+\.[0-9]+([ \t:]|$)/ {
    line = $0; sub(/^(\*\*|#+[ \t]+)/, "", line)
    match(line, /^[0-9]+\.[0-9]+/); cur = substr(line, 1, RLENGTH); next
  }
  cur != "" && tolower($0) ~ /^[ \t]*[-*][ \t]+(\*\*)?(file scope|files)/ { print cur "@@" $0 }
' "$plan" | grep -E '@@.*((^|/)hooks/[^ ]+\.(sh|py|json)|settings(\.local)?\.json)' \
  | sed 's/@@.*//' | sort -u)
pre_syllabus=$(awk '/^## Phase syllabus/{exit} {print}' "$plan")
warn_block=$(printf '%s\n' "$pre_syllabus" | grep -E '^>' || true)
if printf '%s\n' "$warn_block" | grep -qF '[!WARNING]'; then
  warn_ids=$(printf '%s\n' "$warn_block" | grep -oE '[0-9]+\.[0-9]+' | sort -u)
  for id in $warn_ids; do
    echo "$syl_ids" | grep -qx "$id" \
      || say_fail "guard-hook warning lists subphase $id, which is not in the syllabus"
  done
  for id in $hook_ids; do
    echo "$warn_ids" | grep -qx "$id" \
      || say_fail "subphase $id edits a hook or settings file but is not listed in the pre-syllabus [!WARNING] block"
  done
elif [ -n "$hook_ids" ]; then
  say_fail "plan edits hook or settings files (subphases: $(echo $hook_ids)) but has no pre-syllabus '> [!WARNING]' block"
fi

echo "INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks."
echo "INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's."
if [ "$fail" = 0 ]; then
  echo "OK: plan is structurally valid ($(echo "$syl_ids" | wc -l | tr -d ' ') subphases)"
fi
exit "$fail"
