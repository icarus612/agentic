#!/usr/bin/env bash
# resolve-scratch-marker.test.sh
#
# SYNOPSIS
#   bash tests/resolve-scratch-marker.test.sh
#
# DESCRIPTION
#   Blind contract test for the `ship: chat` marker behavior of
#   agent-agnostic/hooks/resolve-scratch.sh (contracts/l1.md, Packet 5, 5.1):
#   when resolve-scratch.sh resolves an in-repo scratch dir (rung 1 or rung
#   2 -- i.e. whenever a repo_root was actually resolved), it must ALSO seed
#   <repo_root>/.artifacts/progress-log.md (idempotent, never overwritten)
#   so a chat run's writes are structurally confined by scope-writes.sh's
#   absent-role fallback -- but it must NEVER write
#   <repo_root>/.artifacts/dae-role (per Packet 5's documented rationale:
#   marking role=orchestrator would wrongly restrict the chat run to
#   *-review.md/sync-report.md only, which would block its own scratch-dir
#   writes; leaving the role file absent lands on the permissive
#   artifacts_root/plans_root/docs_root fallback, which correctly covers the
#   chat run's own .artifacts/reports/<slug>-<runid>/ subtree).
#
#   Written from contracts/l1.md's Packet 5 "### Tests" list ALONE. This
#   suite NEVER reads agent-agnostic/hooks/resolve-scratch.sh's source -- no
#   cat, grep, sed, head, or read against it. The only interactions with
#   that file are: invoking it as a black box, and the case-00 `bash -n`
#   sanity precondition, which runs it through the parser without inspecting
#   its logic. The one exception to "never read implementation source" is
#   case 06, which shells out to the ALREADY-LANDED, DIFFERENT sibling hook
#   agent-agnostic/hooks/scope-writes.sh as a black-box tool (per the
#   dispatch instructions) -- its source is likewise never read here.
#
#   All fixtures are throwaway `mktemp -d` directories, tracked and removed
#   in a trap. HOME is always pinned to a fixture; CLAUDE_SCRATCH_DIR and
#   XDG_CACHE_HOME are always explicitly unset before invocation so no case
#   can accidentally pick up the developer's real config. --root is always
#   passed explicitly, pointed at an empty settings fixture (never the real
#   repo), so rung 1 (the configured var) never resolves and every case
#   below genuinely exercises rung 2 (in a git repo) or rung 3 (not a git
#   repo), per the shape the contract's own cases describe.
#
# EXIT CODES
#   0  every case passed
#   1  at least one case failed (or the bash -n sanity precondition failed)
#
# Runnable with no arguments from any working directory.

set -uo pipefail

# ---------------------------------------------------------------------------
# Locate the scripts relative to this file's own location.
# ---------------------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/resolve-scratch.sh"
SCOPE_SCRIPT="$REPO_ROOT/agent-agnostic/hooks/scope-writes.sh"

# ---------------------------------------------------------------------------
# Bookkeeping
# ---------------------------------------------------------------------------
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

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

# blank_root -- an empty fixture with no .claude/settings.json, used
# wherever a case must prove rung 1 (the configured var) does not fire.
blank_root() { new_scratch; }

# ---------------------------------------------------------------------------
# Git fixture helper -- pins author identity and disables gpgsign so a host
# with commit signing configured cannot break fixture construction. Matches
# tests/resolve-scratch.test.sh's own convention exactly.
# ---------------------------------------------------------------------------
gitc() {
  local repo="$1"
  shift
  git -C "$repo" -c user.email=t@example.invalid -c user.name=t -c commit.gpgsign=false "$@"
}

init_git_repo() {
  local repo="$1"
  git init -q -b main "$repo"
  printf '# fixture\n' >"$repo/README.md"
  gitc "$repo" add -A
  gitc "$repo" commit -q -m "initial"
}

# ---------------------------------------------------------------------------
# Invocation helper for resolve-scratch.sh.
#   run_rs <cwd> <home> <root> -- <args...>
# --root is always passed explicitly (a fixture, never the real repo), HOME
# is always pinned, CLAUDE_SCRATCH_DIR/XDG_CACHE_HOME are always explicitly
# unset first so nothing leaks in from this test-runner's own environment.
# ---------------------------------------------------------------------------
OUT=""
ERR=""
CODE=0
run_rs() {
  local dir="$1" home="$2" root="$3"
  shift 3
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  ( cd "$dir" && unset CLAUDE_SCRATCH_DIR XDG_CACHE_HOME && HOME="$home" exec "$SCRIPT" --root "$root" "$@" ) \
    </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# field <text> <prefix-ending-in-": "> -- first line starting with the
# prefix, prefix stripped. Used to extract the SCRATCHDIR: value.
field() {
  printf '%s\n' "$1" | grep -m1 -- "^${2}" | sed "s/^${2}//"
}

ctx() { printf 'code=%s out=[%s] err=[%s]' "$CODE" "$OUT" "$ERR"; }

# ---------------------------------------------------------------------------
# scope-writes.sh invocation helper (case 06 only) -- the real, already-
# landed sibling hook, used strictly as a black-box tool per the dispatch
# instructions. Same JSON shape tests/scope-writes.test.sh uses.
# ---------------------------------------------------------------------------
SCOPE_OUT=""
SCOPE_ERR=""
SCOPE_CODE=0
run_scope() {
  local stdin_content="$1"
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  printf '%s' "$stdin_content" | "$SCOPE_SCRIPT" >"$out_f" 2>"$err_f"
  SCOPE_CODE=$?
  SCOPE_OUT=$(cat "$out_f")
  SCOPE_ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# ===========================================================================
# Case 00: bash -n sanity precondition (contract Packet 5 test item 1) --
# must run first; nothing else can be trusted if the script does not parse.
# ===========================================================================
SYN_ERR_FILE=$(mktemp)
if bash -n "$SCRIPT" 2>"$SYN_ERR_FILE"; then
  pass "00: bash -n resolve-scratch.sh exits 0"
else
  fail "00: bash -n resolve-scratch.sh exits 0" "syntax error: $(cat "$SYN_ERR_FILE")"
  rm -f "$SYN_ERR_FILE"
  echo "sanity failed: nothing else can be trusted, stopping."
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
rm -f "$SYN_ERR_FILE"

# ===========================================================================
# Case 01 (contract test item 2): fresh git repo, single call ->
# .artifacts/progress-log.md exists, .artifacts/dae-role does NOT.
# ===========================================================================
repo01=$(new_scratch)
init_git_repo "$repo01"
home01=$(new_scratch)
root01=$(blank_root)
run_rs "$repo01" "$home01" "$root01" --slug test-run --runid run01
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ -f "$repo01/.artifacts/progress-log.md" ] || bad="$bad progress-log-missing"
[ -s "$repo01/.artifacts/progress-log.md" ] || bad="$bad progress-log-empty"
[ ! -e "$repo01/.artifacts/dae-role" ] || bad="$bad dae-role-unexpectedly-created"
if [ -z "$bad" ]; then
  pass "01: fresh git repo, --slug test-run -> .artifacts/progress-log.md exists (non-empty), .artifacts/dae-role absent (5.1)"
else
  fail "01: fresh git repo, --slug test-run -> .artifacts/progress-log.md exists (non-empty), .artifacts/dae-role absent (5.1)" "$bad; $(ctx)"
fi

# ===========================================================================
# Case 02 (contract test item 3): second call, different --runid, same
# repo -> the first call's progress-log.md content is byte-identical
# (idempotent -- no clobbering across concurrent/sequential chat runs).
# ===========================================================================
repo02=$(new_scratch)
init_git_repo "$repo02"
home02=$(new_scratch)
root02=$(blank_root)
run_rs "$repo02" "$home02" "$root02" --slug test-run --runid run02a
bad=""
[ "$CODE" -eq 0 ] || bad="$bad first-call-exit=$CODE"
[ -f "$repo02/.artifacts/progress-log.md" ] || bad="$bad first-call-missing-log"
content_before=$(cat "$repo02/.artifacts/progress-log.md" 2>/dev/null)
run_rs "$repo02" "$home02" "$root02" --slug test-run --runid run02b
[ "$CODE" -eq 0 ] || bad="$bad second-call-exit=$CODE"
content_after=$(cat "$repo02/.artifacts/progress-log.md" 2>/dev/null)
[ "$content_before" = "$content_after" ] || bad="$bad content-changed:before=[$content_before]after=[$content_after]"
[ ! -e "$repo02/.artifacts/dae-role" ] || bad="$bad dae-role-unexpectedly-created"
if [ -z "$bad" ]; then
  pass "02: second call with a different --runid, same repo -> progress-log.md content unchanged, idempotent (5.1)"
else
  fail "02: second call with a different --runid, same repo -> progress-log.md content unchanged, idempotent (5.1)" "$bad; $(ctx)"
fi

# ===========================================================================
# Case 03 (contract test item 4): positive control -- custom content seeded
# into progress-log.md BEFORE calling resolve-scratch.sh survives untouched.
# This is the genuine "only if absent" proof: unlike case 02 (which shows
# the script does not clobber its OWN prior output), this shows it does not
# clobber content it never wrote at all -- e.g. a repo root that happens to
# already be a real dae parent worktree's real progress log.
# ===========================================================================
repo03=$(new_scratch)
init_git_repo "$repo03"
home03=$(new_scratch)
root03=$(blank_root)
mkdir -p "$repo03/.artifacts"
custom_content="# Pre-existing real dae parent worktree log
- Branch: \`bug/some-other-run\`
CUSTOM-MARKER-$$"
printf '%s\n' "$custom_content" >"$repo03/.artifacts/progress-log.md"
run_rs "$repo03" "$home03" "$root03" --slug test-run --runid run03
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
content_after03=$(cat "$repo03/.artifacts/progress-log.md" 2>/dev/null)
expected03=$(printf '%s\n' "$custom_content")
[ "$content_after03" = "$expected03" ] || bad="$bad content-clobbered:expected=[$expected03]got=[$content_after03]"
[ ! -e "$repo03/.artifacts/dae-role" ] || bad="$bad dae-role-unexpectedly-created"
if [ -z "$bad" ]; then
  pass "03: positive control -- pre-seeded custom progress-log.md content survives the call untouched (5.1)"
else
  fail "03: positive control -- pre-seeded custom progress-log.md content survives the call untouched (5.1)" "$bad; $(ctx)"
fi

# ===========================================================================
# Case 04 (contract test item 5): outside any git repo, HOME pinned to an
# empty scratch dir (so the rung-3 cache-dir fallback is itself a scratch
# path) -> no .artifacts marker is created anywhere (no product tree, no
# marker). Positive control: case 01 above (a genuine in-repo call) DOES
# create the marker, proving the mechanism itself works and this is not a
# vacuous "nothing happens because the script is broken" result.
# ===========================================================================
cwd04=$(new_scratch)
home04=$(new_scratch)
root04=$(blank_root)
run_rs "$cwd04" "$home04" "$root04" --slug test-run --runid run04
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
sd04="$(field "$OUT" 'SCRATCHDIR: ')"
[ -n "$sd04" ] || bad="$bad empty-scratchdir-output"
[ -d "$sd04" ] || bad="$bad scratchdir-not-created:[$sd04]"
[ ! -d "$cwd04/.artifacts" ] || bad="$bad artifacts-under-cwd"
find_out04=$(find "$home04" -type d -name '.artifacts' 2>/dev/null)
[ -z "$find_out04" ] || bad="$bad artifacts-under-home:[$find_out04]"
# Positive control cross-check: case 01's in-repo fixture DID get a marker.
[ -f "$repo01/.artifacts/progress-log.md" ] || bad="$bad positive-control-broken:case01-marker-missing"
if [ -z "$bad" ]; then
  pass "04: outside any git repo -> no .artifacts marker created anywhere (rung 3), cf. case 01's positive control (5.1)"
else
  fail "04: outside any git repo -> no .artifacts marker created anywhere (rung 3), cf. case 01's positive control (5.1)" "$bad; $(ctx)"
fi

# ===========================================================================
# Case 05 (contract test item 6): end-to-end regression guard -- after
# resolve-scratch.sh has marked a repo (progress-log.md present, dae-role
# absent), feed the REAL scope-writes.sh a Write payload targeting the
# scratch report path -> exit 0 (allowed via the absent-role artifacts_root
# fallback). Feed it a Write targeting an arbitrary product file at the
# repo root -> exit 2 (denied) -- a marked-but-roleless chat run must stay
# confined to .artifacts/plans/docs, not get a free pass for having no role.
# ===========================================================================
repo05=$(new_scratch)
init_git_repo "$repo05"
home05=$(new_scratch)
root05=$(blank_root)
run_rs "$repo05" "$home05" "$root05" --slug e2e-slug --runid run05
bad=""
[ "$CODE" -eq 0 ] || bad="$bad resolve-scratch-exit=$CODE"
sd05="$(field "$OUT" 'SCRATCHDIR: ')"
[ -n "$sd05" ] || bad="$bad empty-scratchdir-output"
[ -f "$repo05/.artifacts/progress-log.md" ] || bad="$bad marker-missing"
[ ! -e "$repo05/.artifacts/dae-role" ] || bad="$bad dae-role-unexpectedly-present"

allow_target="$sd05/report.md"
deny_target="$repo05/some-product-file.go"

allow_payload=$(printf '{"tool_name": "Write", "file_path": "%s"}' "$allow_target")
run_scope "$allow_payload"
if [ "$SCOPE_CODE" -ne 0 ]; then
  bad="$bad allow-case-exit=$SCOPE_CODE(out=[$SCOPE_OUT]err=[$SCOPE_ERR])"
fi

deny_payload=$(printf '{"tool_name": "Write", "file_path": "%s"}' "$deny_target")
run_scope "$deny_payload"
if [ "$SCOPE_CODE" -ne 2 ]; then
  bad="$bad deny-case-exit=$SCOPE_CODE(out=[$SCOPE_OUT]err=[$SCOPE_ERR])"
elif ! printf '%s\n' "$SCOPE_ERR" | grep -qF -- "$deny_target"; then
  bad="$bad deny-case-stderr-missing-path:err=[$SCOPE_ERR]"
fi

if [ -z "$bad" ]; then
  pass "05: e2e -- scope-writes.sh allows the scratch report path (exit 0), denies an arbitrary product file (exit 2) after resolve-scratch.sh marks (5.1)"
else
  fail "05: e2e -- scope-writes.sh allows the scratch report path (exit 0), denies an arbitrary product file (exit 2) after resolve-scratch.sh marks (5.1)" "$bad"
fi

run_release() {
  local home="$1" folder="$2"
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  ( cd "$home" && unset CLAUDE_SCRATCH_DIR XDG_CACHE_HOME && HOME="$home" exec "$SCRIPT" --release "$folder" ) \
    </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

MARKER_LINE='# Chat/report scratch marker'

# Case 06: one run, release -> marker and .live gone, report folder kept.
repo06=$(new_scratch)
init_git_repo "$repo06"
home06=$(new_scratch)
root06=$(blank_root)
run_rs "$repo06" "$home06" "$root06" --slug rel --runid r06
sd06="$(field "$OUT" 'SCRATCHDIR: ')"
bad=""
[ -e "$sd06/.live" ] || bad="$bad live-not-created"
[ "$(head -n1 "$repo06/.artifacts/progress-log.md" 2>/dev/null)" = "$MARKER_LINE" ] || bad="$bad marker-first-line-wrong"
printf 'keep\n' >"$sd06/report.md"
run_release "$home06" "$sd06"
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ ! -e "$sd06/.live" ] || bad="$bad live-remains"
[ ! -e "$repo06/.artifacts/progress-log.md" ] || bad="$bad marker-remains"
[ -f "$sd06/report.md" ] || bad="$bad report-removed"
if [ -z "$bad" ]; then
  pass "06: release after one run removes .live and the marker, keeps the report"
else
  fail "06: release after one run removes .live and the marker, keeps the report" "$bad; $(ctx)"
fi

# Case 07: two runs -> first release keeps marker, second removes it.
repo07=$(new_scratch)
init_git_repo "$repo07"
home07=$(new_scratch)
root07=$(blank_root)
run_rs "$repo07" "$home07" "$root07" --slug rel --runid r07a
sd07a="$(field "$OUT" 'SCRATCHDIR: ')"
run_rs "$repo07" "$home07" "$root07" --slug rel --runid r07b
sd07b="$(field "$OUT" 'SCRATCHDIR: ')"
bad=""
run_release "$home07" "$sd07a"
[ "$CODE" -eq 0 ] || bad="$bad first-exit=$CODE"
[ -f "$repo07/.artifacts/progress-log.md" ] || bad="$bad marker-removed-too-early"
[ -d "$sd07a" ] || bad="$bad first-folder-removed"
run_release "$home07" "$sd07b"
[ "$CODE" -eq 0 ] || bad="$bad second-exit=$CODE"
[ ! -e "$repo07/.artifacts/progress-log.md" ] || bad="$bad marker-remains-after-last"
[ -d "$sd07b" ] || bad="$bad second-folder-removed"
if [ -z "$bad" ]; then
  pass "07: two runs -> first release keeps the marker, second removes it"
else
  fail "07: two runs -> first release keeps the marker, second removes it" "$bad"
fi

# Case 08: a real progress log is never changed or removed.
repo08=$(new_scratch)
init_git_repo "$repo08"
home08=$(new_scratch)
root08=$(blank_root)
mkdir -p "$repo08/.artifacts"
printf '# Real dae log\nCUSTOM-%s\n' "$$" >"$repo08/.artifacts/progress-log.md"
before08=$(cat "$repo08/.artifacts/progress-log.md")
run_rs "$repo08" "$home08" "$root08" --slug rel --runid r08
sd08="$(field "$OUT" 'SCRATCHDIR: ')"
run_release "$home08" "$sd08"
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ -f "$repo08/.artifacts/progress-log.md" ] || bad="$bad real-log-removed"
[ "$(cat "$repo08/.artifacts/progress-log.md" 2>/dev/null)" = "$before08" ] || bad="$bad real-log-changed"
[ ! -e "$sd08/.live" ] || bad="$bad live-remains"
if [ -z "$bad" ]; then
  pass "08: release leaves a real progress log untouched"
else
  fail "08: release leaves a real progress log untouched" "$bad; $(ctx)"
fi

# Case 09: leftover pre-change marker (no .live anywhere) is removed by next release.
repo09=$(new_scratch)
init_git_repo "$repo09"
home09=$(new_scratch)
mkdir -p "$repo09/.artifacts/reports/old-x"
printf '%s\n' "$MARKER_LINE" >"$repo09/.artifacts/progress-log.md"
run_release "$home09" "$repo09/.artifacts/reports/old-x"
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ ! -e "$repo09/.artifacts/progress-log.md" ] || bad="$bad leftover-marker-remains"
[ -d "$repo09/.artifacts/reports/old-x" ] || bad="$bad folder-removed"
if [ -z "$bad" ]; then
  pass "09: leftover marker with no .live anywhere is removed by the next release"
else
  fail "09: leftover marker with no .live anywhere is removed by the next release" "$bad; $(ctx)"
fi

# Case 10: release twice -> exit 0, nothing more changes.
repo10=$(new_scratch)
init_git_repo "$repo10"
home10=$(new_scratch)
root10=$(blank_root)
run_rs "$repo10" "$home10" "$root10" --slug rel --runid r10a
sd10a="$(field "$OUT" 'SCRATCHDIR: ')"
run_rs "$repo10" "$home10" "$root10" --slug rel --runid r10b
sd10b="$(field "$OUT" 'SCRATCHDIR: ')"
run_release "$home10" "$sd10a"
run_release "$home10" "$sd10a"
bad=""
[ "$CODE" -eq 0 ] || bad="$bad repeat-exit=$CODE"
[ -e "$sd10b/.live" ] || bad="$bad other-live-removed"
[ -f "$repo10/.artifacts/progress-log.md" ] || bad="$bad marker-removed-by-repeat"
if [ -z "$bad" ]; then
  pass "10: releasing the same folder twice exits 0 and changes nothing further"
else
  fail "10: releasing the same folder twice exits 0 and changes nothing further" "$bad; $(ctx)"
fi

# Case 11: folder outside the repo / nonexistent / not under .artifacts/reports -> exit 0, nothing changes.
repo11=$(new_scratch)
init_git_repo "$repo11"
home11=$(new_scratch)
root11=$(blank_root)
run_rs "$repo11" "$home11" "$root11" --slug rel --runid r11
sd11="$(field "$OUT" 'SCRATCHDIR: ')"
outside11=$(new_scratch)
touch "$outside11/.live"
mkdir -p "$repo11/elsewhere"
touch "$repo11/elsewhere/.live"
bad=""
run_release "$home11" "$outside11"
[ "$CODE" -eq 0 ] || bad="$bad outside-exit=$CODE"
[ -e "$outside11/.live" ] || bad="$bad outside-live-removed"
run_release "$home11" "$outside11/does-not-exist"
[ "$CODE" -eq 0 ] || bad="$bad missing-exit=$CODE"
run_release "$home11" "$repo11/elsewhere"
[ "$CODE" -eq 0 ] || bad="$bad notreports-exit=$CODE"
[ -e "$repo11/elsewhere/.live" ] || bad="$bad notreports-live-removed"
[ -e "$sd11/.live" ] || bad="$bad real-live-removed"
[ -f "$repo11/.artifacts/progress-log.md" ] || bad="$bad marker-removed"
if [ -z "$bad" ]; then
  pass "11: release of outside, nonexistent, or non-reports folders exits 0 and changes nothing"
else
  fail "11: release of outside, nonexistent, or non-reports folders exits 0 and changes nothing" "$bad"
fi

# Case 12: a symlinked progress log is never removed.
repo12=$(new_scratch)
init_git_repo "$repo12"
home12=$(new_scratch)
root12=$(blank_root)
run_rs "$repo12" "$home12" "$root12" --slug rel --runid r12
sd12="$(field "$OUT" 'SCRATCHDIR: ')"
target12=$(new_scratch)
printf '%s\n' "$MARKER_LINE" >"$target12/real.md"
rm -f "$repo12/.artifacts/progress-log.md"
ln -s "$target12/real.md" "$repo12/.artifacts/progress-log.md"
run_release "$home12" "$sd12"
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ -L "$repo12/.artifacts/progress-log.md" ] || bad="$bad symlink-removed"
[ -f "$target12/real.md" ] || bad="$bad target-removed"
if [ -z "$bad" ]; then
  pass "12: release refuses to remove a symlinked progress log"
else
  fail "12: release refuses to remove a symlinked progress log" "$bad; $(ctx)"
fi

BASELINE_NAME=scratch-baseline

# Case 13: baseline lists pre-seed dirt; second call leaves it byte-identical.
repo13=$(new_scratch)
init_git_repo "$repo13"
printf 'base\n' >"$repo13/tracked.txt"
printf '.artifacts/\n' >"$repo13/.gitignore"
gitc "$repo13" add -A
gitc "$repo13" commit -q -m "more"
mkdir -p "$repo13/art"
printf 'png-v1\n' >"$repo13/art/hero.png"
printf 'changed\n' >"$repo13/tracked.txt"
home13=$(new_scratch)
root13=$(blank_root)
run_rs "$repo13" "$home13" "$root13" --slug base --runid r13a
bad=""
bl13="$repo13/.artifacts/$BASELINE_NAME"
[ -f "$bl13" ] || bad="$bad baseline-missing"
hero_hash13=$(sha256sum "$repo13/art/hero.png" | cut -d' ' -f1)
tracked_hash13=$(sha256sum "$repo13/tracked.txt" | cut -d' ' -f1)
grep -qF "$hero_hash13 $repo13/art/hero.png" "$bl13" 2>/dev/null || bad="$bad untracked-line-missing"
grep -qF "$tracked_hash13 $repo13/tracked.txt" "$bl13" 2>/dev/null || bad="$bad modified-tracked-line-missing"
before13=$(sha256sum "$bl13" 2>/dev/null)
printf 'later\n' >"$repo13/other-new.txt"
run_rs "$repo13" "$home13" "$root13" --slug base --runid r13b
[ "$CODE" -eq 0 ] || bad="$bad second-exit=$CODE"
[ "$(sha256sum "$bl13" 2>/dev/null)" = "$before13" ] || bad="$bad baseline-changed"
if [ -z "$bad" ]; then
  pass "13: baseline lists pre-seed dirt with sha256 lines; second call leaves it byte-identical"
else
  fail "13: baseline lists pre-seed dirt with sha256 lines; second call leaves it byte-identical" "$bad; $(ctx)"
fi

# Case 14: one run then release removes marker and baseline.
repo14=$(new_scratch)
init_git_repo "$repo14"
home14=$(new_scratch)
root14=$(blank_root)
printf 'x\n' >"$repo14/dirty.txt"
run_rs "$repo14" "$home14" "$root14" --slug rel --runid r14
sd14="$(field "$OUT" 'SCRATCHDIR: ')"
bad=""
[ -f "$repo14/.artifacts/$BASELINE_NAME" ] || bad="$bad baseline-not-created"
run_release "$home14" "$sd14"
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ ! -e "$repo14/.artifacts/progress-log.md" ] || bad="$bad marker-remains"
[ ! -e "$repo14/.artifacts/$BASELINE_NAME" ] || bad="$bad baseline-remains"
if [ -z "$bad" ]; then
  pass "14: one run then release removes both marker and baseline"
else
  fail "14: one run then release removes both marker and baseline" "$bad; $(ctx)"
fi

# Case 15: two runs -> first release keeps both, second removes both.
repo15=$(new_scratch)
init_git_repo "$repo15"
home15=$(new_scratch)
root15=$(blank_root)
printf 'x\n' >"$repo15/dirty.txt"
run_rs "$repo15" "$home15" "$root15" --slug rel --runid r15a
sd15a="$(field "$OUT" 'SCRATCHDIR: ')"
run_rs "$repo15" "$home15" "$root15" --slug rel --runid r15b
sd15b="$(field "$OUT" 'SCRATCHDIR: ')"
bad=""
run_release "$home15" "$sd15a"
[ -f "$repo15/.artifacts/progress-log.md" ] || bad="$bad marker-removed-early"
[ -f "$repo15/.artifacts/$BASELINE_NAME" ] || bad="$bad baseline-removed-early"
run_release "$home15" "$sd15b"
[ ! -e "$repo15/.artifacts/progress-log.md" ] || bad="$bad marker-remains"
[ ! -e "$repo15/.artifacts/$BASELINE_NAME" ] || bad="$bad baseline-remains"
if [ -z "$bad" ]; then
  pass "15: two runs -> first release keeps marker and baseline, second removes both"
else
  fail "15: two runs -> first release keeps marker and baseline, second removes both" "$bad; $(ctx)"
fi

# Case 16: outside a git repo no baseline is written.
cwd16=$(new_scratch)
home16=$(new_scratch)
root16=$(blank_root)
run_rs "$cwd16" "$home16" "$root16" --slug nogit --runid r16
bad=""
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
found16=$(find "$cwd16" "$home16" -name "$BASELINE_NAME" 2>/dev/null)
[ -z "$found16" ] || bad="$bad baseline-written:[$found16]"
if [ -z "$bad" ]; then
  pass "16: outside a git repo no scratch-baseline is written"
else
  fail "16: outside a git repo no scratch-baseline is written" "$bad; $(ctx)"
fi

# Case 17: marker has exactly one baseline-sha256 line matching the baseline; first line unchanged.
repo17=$(new_scratch)
init_git_repo "$repo17"
printf '.artifacts/\n' >"$repo17/.gitignore"
gitc "$repo17" add -A
gitc "$repo17" commit -q -m "ignore"
printf 'x\n' >"$repo17/dirty.txt"
home17=$(new_scratch)
root17=$(blank_root)
run_rs "$repo17" "$home17" "$root17" --slug base --runid r17
bad=""
m17="$repo17/.artifacts/progress-log.md"
bl17="$repo17/.artifacts/$BASELINE_NAME"
[ "$(head -n1 "$m17" 2>/dev/null)" = "$MARKER_LINE" ] || bad="$bad first-line-wrong"
[ "$(grep -c '^baseline-sha256: ' "$m17" 2>/dev/null)" = "1" ] || bad="$bad hash-line-count"
want17=$(sha256sum "$bl17" 2>/dev/null | cut -d' ' -f1)
got17=$(grep '^baseline-sha256: ' "$m17" 2>/dev/null | sed 's/^baseline-sha256: //')
{ [ -n "$want17" ] && [ "$got17" = "$want17" ]; } || bad="$bad hash-mismatch:want=[$want17]got=[$got17]"
if [ -z "$bad" ]; then
  pass "17: marker carries a baseline-sha256 line equal to the baseline's sha256"
else
  fail "17: marker carries a baseline-sha256 line equal to the baseline's sha256" "$bad; $(ctx)"
fi

# Case 18: a stale baseline with no marker is replaced at seed.
repo18=$(new_scratch)
init_git_repo "$repo18"
printf '.artifacts/\n' >"$repo18/.gitignore"
gitc "$repo18" add -A
gitc "$repo18" commit -q -m "ignore"
mkdir -p "$repo18/.artifacts"
printf 'deadbeef /stale/path-STALE18\n' >"$repo18/.artifacts/$BASELINE_NAME"
printf 'fresh\n' >"$repo18/fresh.txt"
home18=$(new_scratch)
root18=$(blank_root)
run_rs "$repo18" "$home18" "$root18" --slug base --runid r18
bad=""
bl18="$repo18/.artifacts/$BASELINE_NAME"
[ "$CODE" -eq 0 ] || bad="$bad exit=$CODE"
[ -f "$bl18" ] || bad="$bad baseline-missing"
grep -qF "STALE18" "$bl18" 2>/dev/null && bad="$bad stale-line-kept"
grep -qF "$repo18/fresh.txt" "$bl18" 2>/dev/null || bad="$bad fresh-line-missing"
if [ -z "$bad" ]; then
  pass "18: stale scratch-baseline with no marker is replaced at seed"
else
  fail "18: stale scratch-baseline with no marker is replaced at seed" "$bad; $(ctx)"
fi

# Case 19: a tracked file deleted at seed time gets no baseline line.
repo19=$(new_scratch)
init_git_repo "$repo19"
printf '.artifacts/\n' >"$repo19/.gitignore"
printf 'two\n' >"$repo19/gone.txt"
gitc "$repo19" add -A
gitc "$repo19" commit -q -m "more"
rm "$repo19/gone.txt"
printf 'x\n' >"$repo19/dirty.txt"
home19=$(new_scratch)
root19=$(blank_root)
run_rs "$repo19" "$home19" "$root19" --slug base --runid r19
bad=""
bl19="$repo19/.artifacts/$BASELINE_NAME"
[ -f "$bl19" ] || bad="$bad baseline-missing"
grep -qF "$repo19/gone.txt" "$bl19" 2>/dev/null && bad="$bad deleted-file-listed"
grep -qE '(^| )absent( |$)' "$bl19" 2>/dev/null && bad="$bad absent-line-written"
grep -qF "$repo19/dirty.txt" "$bl19" 2>/dev/null || bad="$bad untracked-line-missing"
if [ -z "$bad" ]; then
  pass "19: deleted tracked file at seed is not written to the baseline"
else
  fail "19: deleted tracked file at seed is not written to the baseline" "$bad; $(ctx)"
fi

# ---------------------------------------------------------------------------
# Tail
# ---------------------------------------------------------------------------
echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
