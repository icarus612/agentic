#!/usr/bin/env bash
# build-dispatch-verify-scope.test.sh — contract test for build-dispatch.md step 1 and verify-scope.sh.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOC="$REPO_ROOT/agent-agnostic/skills/dae/build-dispatch.md"
VS="$REPO_ROOT/agent-agnostic/hooks/verify-scope.sh"

PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ok() { PASS=$((PASS + 1)); echo "PASS: $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL: $1"; }

STEP1="$(awk '
  /^## /{ insec = ($0 ~ /^## Event-driven scheduling/) }
  insec && /^1\. \*\*Verify the lane/ { on=1 }
  on && /^2\. / { exit }
  on { print }
' "$DOC" 2>/dev/null | tr '\n' ' ' | tr -s '[:space:]' ' ')"

if [ -n "$STEP1" ] && printf '%s' "$STEP1" | grep -qF 'Verify the lane'; then
  ok "00 step-1 extraction non-empty and contains 'Verify the lane'"
else
  bad "00 step-1 extraction empty or missing 'Verify the lane'"
fi

if printf '%s' "$STEP1" | grep -qF 'verify-scope.sh <child-worktree> <parent-branch> --report <run-dir>/reports/<lane-id>-exit.md'; then
  ok "01 step 1 invokes verify-scope.sh with --report"
else
  bad "01 step 1 lacks verify-scope.sh <child-worktree> <parent-branch> --report <run-dir>/reports/<lane-id>-exit.md"
fi

if printf '%s' "$STEP1" | grep -qF 'git diff --name-only' \
  && { printf '%s' "$STEP1" | grep -qiw 'forbidden' || printf '%s' "$STEP1" | grep -qiw 'never'; }; then
  ok "02 step 1 forbids git diff --name-only feeding"
else
  bad "02 step 1 lacks 'git diff --name-only' with forbidden/never"
fi

if [ -n "$STEP1" ] && ! printf '%s' "$STEP1" | grep -qF "fed the report's"; then
  ok "03 step 1 does not contain \"fed the report's\""
else
  bad "03 step 1 contains \"fed the report's\" (or extraction empty)"
fi

FX="$TMP/fx"
PARENT="parentbr"
mkdir -p "$FX/main"
git -C "$FX/main" init -q -b "$PARENT" 2>/dev/null || { git -C "$FX/main" init -q; git -C "$FX/main" checkout -q -b "$PARENT"; }
git -C "$FX/main" config user.email t@example.com
git -C "$FX/main" config user.name tester
echo base > "$FX/main/base.txt"
git -C "$FX/main" add base.txt
git -C "$FX/main" commit -q -m base
WT="$FX/wt"
git -C "$FX/main" worktree add -q -b child "$WT" "$PARENT"
mkdir -p "$WT/lane"
echo a > "$WT/lane/x.txt"
echo b > "$WT/lane/y.txt"
git -C "$WT" add lane
git -C "$WT" commit -q -m child
REPORT="$TMP/exit.md"
printf '## Files touched\n\n- x.txt\n- y.txt\n' > "$REPORT"

git -C "$WT" diff --name-only "$PARENT"..HEAD | bash "$VS" "$WT" "$PARENT" >"$TMP/stdin.out" 2>&1
rc=$?
if [ "$rc" -eq 0 ]; then
  ok "04a diff --name-only piped on stdin exits 0"
else
  bad "04a stdin mode exit $rc: $(cat "$TMP/stdin.out")"
fi

bash "$VS" "$WT" "$PARENT" --report "$REPORT" >"$TMP/report.out" 2>&1
rc=$?
if [ "$rc" -eq 1 ] && grep -qF 'UNREPORTED:' "$TMP/report.out"; then
  ok "04b prefix-less report fails with UNREPORTED"
else
  bad "04b --report mode exit $rc: $(cat "$TMP/report.out")"
fi

BUILDER="$REPO_ROOT/agent-agnostic/agents/builder.md"
ln_of() { grep -n -F -- "$2" "$1" | head -n1 | cut -d: -f1; }
lane_ln="$(ln_of "$DOC" 'lanes/<lane-id>.agent')"
stop_ln="$(ln_of "$DOC" 'stop that agent')"
rm_ln="$(ln_of "$DOC" 'remove-lane.py <child-path>')"
por_ln="$(grep -n -F -- 'status --porcelain' "$DOC" | awk -F: -v r="${rm_ln:-0}" '$1 > r { print $1; exit }')"

if [ -n "$lane_ln" ] && [ -n "$stop_ln" ] && [ -n "$rm_ln" ] \
  && [ "$lane_ln" -lt "$rm_ln" ] && [ "$stop_ln" -lt "$rm_ln" ]; then
  ok "05a lane binding and 'stop that agent' precede remove-lane.py"
else
  bad "05a ordering lane=$lane_ln stop=$stop_ln remove=$rm_ln"
fi

if [ -n "$rm_ln" ] && [ -n "$por_ln" ] && [ "$rm_ln" -lt "$por_ln" ]; then
  ok "05b remove-lane.py precedes status --porcelain"
else
  bad "05b ordering remove=$rm_ln porcelain=$por_ln"
fi

USER_SAYS='only (when|if|after|once) the user|user says so'
REFUSAL=""
if [ -n "$rm_ln" ] && [ -n "$por_ln" ]; then
  REFUSAL="$(awk -v a="$rm_ln" -v b="$por_ln" 'NR >= a && NR < b' "$DOC" | tr '\n' ' ' | tr -s '[:space:]' ' ')"
fi
missing=""
need() { printf '%s' "$REFUSAL" | grep -qiE -- "$2" || missing="$missing [$1]"; }
need refusal 'refus'
need deferred-cleanup 'deferred cleanup'
need shown-to-user '(show|tell|report)[^.]*user'
need no-force '(never|no|not)[^.]{0,40}force|force[^.]{0,20}never'
need raw-removal 'git worktree remove'
need user-says-so "$USER_SAYS"
if [ -z "$missing" ]; then
  ok "05d refusal after the call: deferred cleanup, shown, no force, raw removal only on the user's word"
else
  bad "05d refusal text missing:$missing"
fi

ITEMS="$(awk '
  /^[[:space:]]*$/ || /^#/ || /^[[:space:]]*([0-9]+\.|[-*])[[:space:]]/ { if (buf != "") print buf; buf="" }
  !/^[[:space:]]*$/ { buf = buf " " $0 }
  END { if (buf != "") print buf }
' "$DOC" | tr -s ' ')"
RAW="$(printf '%s\n' "$ITEMS" | grep -F -- 'git worktree remove')"
UNGATED="$(printf '%s\n' "$RAW" | grep -viE -- "$USER_SAYS")"
if [ -n "$RAW" ] && [ -z "$UNGATED" ]; then
  ok "05e raw git worktree remove appears only with the user condition"
else
  bad "05e raw git worktree remove absent or without the user condition: ${UNGATED:-none found}"
fi

CALL=""
[ -n "$rm_ln" ] && CALL="$(sed -n "${rm_ln}p" "$DOC")"
missing=""
has() { printf '%s' "$CALL" | grep -qE -- "$2" || missing="$missing [$1]"; }
has branch-delete-failure '([Cc]ould not|[Cc]annot|[Ff]ail[a-z]*( to)?)[^.]{0,20}delet[^.]{0,40}branch|[Bb]ranch[- ]delet[a-z]*[^.]{0,20}fail|[Bb]ranch[^.]{0,30}(could not|cannot|was not|is not)[^.]{0,10}delet'
has 'git branch -d' 'git branch -d([^a-zA-Z-]|$)'
has never-D '[Nn]ever[^.]{0,30}-D([^a-zA-Z-]|$)'
if [ -z "$missing" ]; then
  ok "05f the call line covers a failed branch delete: git branch -d, never -D"
else
  bad "05f call line missing:$missing"
fi

if grep -qF 'still running' "$BUILDER" 2>/dev/null; then
  ok "05c builder.md exit report lists agent ids still running"
else
  bad "05c builder.md lacks 'still running'"
fi

echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
