#!/usr/bin/env bash
# Contract test: test-scope wiring across builder, dae, review-code, review-pr prose.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
A="$ROOT/agent-agnostic"
BUILDER="$A/agents/builder.md"
DISPATCH="$A/skills/dae/build-dispatch.md"
BUILD="$A/skills/dae/build.md"
DAE="$A/skills/dae/SKILL.md"
DIAG="$A/skills/dae/diagnose.md"
LIVE="$A/skills/dae/live.md"
RCODE="$A/skills/review-code/SKILL.md"
RPR="$A/skills/review-pr/SKILL.md"

PASS=0
FAIL=0
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }

# has <label> <file> <ERE>  (case-sensitive)
has() {
  if [ ! -f "$2" ]; then fail "$1 (missing file $2)"; return; fi
  if grep -Eq -e "$3" "$2"; then pass "$1"; else fail "$1 (pattern: $3)"; fi
}

# hasi: case-insensitive
hasi() {
  if [ ! -f "$2" ]; then fail "$1 (missing file $2)"; return; fi
  if grep -Eiq -e "$3" "$2"; then pass "$1"; else fail "$1 (pattern: $3)"; fi
}

count_at_least() {
  local label="$1" file="$2" pat="$3" min="$4" n
  if [ ! -f "$file" ]; then fail "$label (missing file $file)"; return; fi
  n=$(grep -Ec -e "$pat" "$file")
  if [ "$n" -ge "$min" ]; then pass "$label ($n)"; else fail "$label (found $n, need $min)"; fi
}

RCRD_PAT='review-code.{0,200}run dir|run dir.{0,200}review-code'
rcrd_match() { tr '\n' ' ' <"$1" | grep -Eiq -e "$RCRD_PAT"; }
rcrd() {
  if [ ! -f "$2" ]; then fail "$1 (missing file $2)"; return; fi
  if rcrd_match "$2"; then pass "$1"; else fail "$1 (no review-code near run dir)"; fi
}
printf 'invoke review-code\nwith the run dir path\n' >"$SCRATCH/rcrd-pos.md"
printf 'review-code only\n\n\n\n%0300d\nrun\n' 0 >"$SCRATCH/rcrd-neg.md"
if rcrd_match "$SCRATCH/rcrd-pos.md"; then pass "control: wrapped review-code/run dir matched"; else fail "control: wrapped review-code/run dir"; fi
if rcrd_match "$SCRATCH/rcrd-neg.md"; then fail "control: rcrd matched non-sample"; else pass "control: rcrd rejects non-sample"; fi

FS_PAT='full (test )?suite'
OK_PAT='never|no |not|only|n'"'"'t|nor |without'

# bad_fullsuite_lines <file>: lines mentioning full suite lacking negation wording
bad_fullsuite_lines() {
  grep -Ei -e "$FS_PAT" "$1" | grep -Eiv -e "$OK_PAT"
}

# positive control: detector must flag a bad line and spare a good one
CTRL="$SCRATCH/ctrl.md"
printf 'Run the full suite after merge.\nNever run the full suite.\nThe full test suite is for CI only.\n' >"$CTRL"
ctrl_out=$(bad_fullsuite_lines "$CTRL")
if [ "$ctrl_out" = "Run the full suite after merge." ]; then
  pass "control: full-suite detector flags only the unguarded line"
else
  fail "control: full-suite detector (got: $ctrl_out)"
fi
grep -Eq -e 'ran: .* @ .* -> (pass|fail)' <<<"- ran: cmd @ abc123 -> pass" \
  && pass "control: ran-shape pattern matches sample" || fail "control: ran-shape pattern"
if grep -Eq -e 'ran: .* @ .* -> (pass|fail)' <<<"nothing here"; then
  fail "control: ran-shape pattern matched a non-sample"
else
  pass "control: ran-shape pattern rejects non-sample"
fi

no_fullsuite() {
  local label="$1" file="$2" bad
  if [ ! -f "$file" ]; then fail "$label (missing file $file)"; return; fi
  bad=$(bad_fullsuite_lines "$file")
  if [ -z "$bad" ]; then pass "$label"; else fail "$label (unguarded: $(head -n1 <<<"$bad"))"; fi
}

for f in "$BUILDER" "$DISPATCH" "$BUILD" "$DAE" "$DIAG" "$LIVE" "$RCODE" "$RPR"; do
  [ -f "$f" ] && pass "exists: ${f#"$ROOT"/}" || fail "exists: ${f#"$ROOT"/}"
done

# P1 builder
has  "builder: names test-scope" "$BUILDER" 'test-scope'
has  "builder: changed-file set" "$BUILDER" 'changed-file set'
has  "builder: affected-only" "$BUILDER" 'affected-only'
has  "builder: needs-input for missing test command" "$BUILDER" 'needs-input'
hasi "builder: needs-input tied to missing command" "$BUILDER" 'missing.*command|no test command|test command.*(missing|absent|not)'
has  "builder: ## Tests section" "$BUILDER" '## Tests'
has  "builder: ran line shape" "$BUILDER" 'ran: <command> @ <commit sha> -> pass\|fail'
has  "builder: skipped line shape" "$BUILDER" 'skipped: <suite or path> -> <reason>'
has  "builder: bullet form of ran" "$BUILDER" '`- ran: '
has  "builder: validate-report exit checks Tests" "$BUILDER" 'validate-report\.sh --kind exit'
if grep -Eiq -e 'runs exactly once, at the orchestrator' "$BUILDER"; then
  fail "builder: old 'full suite runs exactly once' wording removed"
else
  pass "builder: old 'full suite runs exactly once' wording removed"
fi
no_fullsuite "builder: no full-suite instruction" "$BUILDER"
if grep -Eiq -e 'running all tests' "$BUILDER"; then
  fail "builder: verification duty no longer says 'running all tests'"
else
  pass "builder: verification duty no longer says 'running all tests'"
fi
has  "builder: verification duty names affected tests" "$BUILDER" 'running the affected tests'
hasi "builder: lane skips the production build" "$BUILDER" '(does not run|do not run|never runs?|not run|skips?).{0,40}production build'
hasi "builder: build runs once on merged parent at integration pass" "$BUILDER" 'build runs once.{0,40}merged parent.{0,40}integration pass'
hasi "builder: names build-config exception" "$BUILDER" '(unless|except|exception).{0,60}build[- ]config'

# P2 build-dispatch
has  "dispatch: names test-scope" "$DISPATCH" 'test-scope'
has  "dispatch: Test command progress-log key" "$DISPATCH" '"Test command"'
has  "dispatch: progress-log.sh --set" "$DISPATCH" 'progress-log\.sh --set'
hasi "dispatch: resume reads back, no re-ask" "$DISPATCH" 'resume|read (it )?back'
hasi "dispatch: wizard option selector" "$DISPATCH" 'selector'
hasi "dispatch: wizard option changed-file set test files" "$DISPATCH" 'test files.*changed-file set|changed-file set.*test files'
hasi "dispatch: wizard option full suite this run only" "$DISPATCH" 'full suite.*this run only|this run only.*full suite'
hasi "dispatch: base-sync changed-file set" "$DISPATCH" 'base-sync|base sync'
hasi "dispatch: base-sync incoming base changed files" "$DISPATCH" 'incoming base'
hasi "dispatch: base-sync conflict-resolution files" "$DISPATCH" 'conflict-resolution|conflict resolution'
hasi "dispatch: recorded command handed to builders" "$DISPATCH" 'hand|pass'
no_fullsuite "dispatch: no full-suite instruction" "$DISPATCH"
if grep -Eq -e 'full suite runs once, at' "$DISPATCH"; then
  fail "dispatch: old parenthetical removed"
else
  pass "dispatch: old parenthetical removed"
fi

# 2.1 base-sync docs conflicts (section text joined onto one line)
BSEC="$SCRATCH/base-sync-section.txt"
sed -n '/^#\{1,6\} .*Base-sync lane/,$p' "$DISPATCH" 2>/dev/null | tr '\n' ' ' >"$BSEC"
if grep -Eq -e '^#{1,6} Base-sync lane[[:space:]]*$' "$DISPATCH"; then
  pass "2.1: section heading is exactly 'Base-sync lane'"
else
  fail "2.1: section heading is exactly 'Base-sync lane'"
fi
hasi "2.1: rule 1 plain git merge origin/<base> in the lane" "$BSEC" 'plain `?git merge origin/<base>`?'
hasi "2.1: rule 2 docs file changed only if git lists it in conflict" "$BSEC" 'docs.{0,120}(only|solely).{0,120}(in conflict|conflict)|(only|solely).{0,120}in conflict'
hasi "2.1: rule 2 finished before the merge commit" "$BSEC" 'before the merge commit'
hasi "2.1: rule 2 guards close again at the merge commit" "$BSEC" 'guards?.{0,80}clos'
hasi "2.1: plans-folder conflict stays blocked, lane reports it" "$BSEC" 'plans folder.{0,80}blocked.{0,80}reports'
hasi "2.1: rule 3 exit report lists every file the lane adds to the parent" "$BSEC" 'every file the lane adds to the parent'
hasi "2.1: rule 3 incoming files and conflict resolutions identified" "$BSEC" 'incoming.{0,200}conflict resolution|conflict resolution.{0,200}incoming'
hasi "2.1: rule 3 race variant unchanged" "$BSEC" 'race variant.{0,80}unchanged|unchanged.{0,80}race'
hasi "2.1: rule 4 wrong docs line in non-conflict file stays blocked" "$BSEC" 'not in conflict.{0,200}blocked|blocked.{0,200}not in conflict'
hasi "2.1: rule 4 lane names it in its exit report" "$BSEC" '(names?|lists?|reports?|flags?).{0,60}exit report'
hasi "2.1: rule 5 orchestrator sends documenter to parent worktree" "$BSEC" 'documenter.{0,200}parent worktree|parent worktree.{0,200}documenter'
hasi "2.1: rule 5 after merge-back, before integration gates" "$BSEC" 'merge-back.{0,200}integration gates?|integration gates?.{0,200}merge-back'
hasi "2.1: rule 5 committed as a record commit" "$BSEC" 'record commit'
hasi "2.1: rule 6 race path commit invalidates the passed review" "$BSEC" 'invalidat.{0,80}(passed|passing)? ?review|review.{0,80}invalidat'
hasi "2.1: rule 6 take the full path instead" "$BSEC" 'full path'

# Old-name search: grep exit 0 = found, 1 = none, 2 = error.
grep -rq -e 'Base-sync lane' "$A"
ctrl_rc=$?
if [ "$ctrl_rc" -eq 0 ]; then
  pass "2.1: control: search under agent-agnostic can hit 'Base-sync lane'"
else
  fail "2.1: control: search under agent-agnostic can hit 'Base-sync lane' (rc=$ctrl_rc)"
fi
grep -rq -e 'Base-sync lane — race variant' "$A"
old_rc=$?
if [ "$old_rc" -eq 1 ]; then
  pass "2.1: old name 'Base-sync lane — race variant' appears nowhere under agent-agnostic"
else
  fail "2.1: old name 'Base-sync lane — race variant' appears nowhere under agent-agnostic (rc=$old_rc)"
fi

dae_bullet=$(grep -Ei -e 'base sync' "$DAE" | grep -e 'Base-sync lane' | grep -v -e 'race variant')
if [ -n "$dae_bullet" ]; then
  pass "2.1: SKILL.md Base sync bullet points to the 'Base-sync lane' section"
else
  fail "2.1: SKILL.md Base sync bullet points to the 'Base-sync lane' section"
fi

# P3 build.md
has  "build: names test-scope" "$BUILD" 'test-scope'
has  "build: integration pass uses merge-base" "$BUILD" 'merge-base'
has  "build: verify-run-scope.sh kept" "$BUILD" 'verify-run-scope\.sh'
has  "build: progress-log.sh --append" "$BUILD" 'progress-log\.sh --append'
has  "build: Tests section of progress log" "$BUILD" 'Tests'
has  "build: ran line shape" "$BUILD" 'ran:'
has  "build: skipped line shape" "$BUILD" 'skipped:'
rcrd "build: review-code invoked with run dir" "$BUILD"
if grep -Eiq -e 'ONLY full-suite' "$BUILD"; then
  fail "build: 'ONLY full-suite run' wording removed"
else
  pass "build: 'ONLY full-suite run' wording removed"
fi
no_fullsuite "build: no full-suite instruction" "$BUILD"
hasi "build: production build run once here on the merged parent" "$BUILD" 'production build, run it once here on the merged parent'
hasi "build: names production build" "$BUILD" 'production build'
hasi "build: build runs once" "$BUILD" 'once'
hasi "build: build runs on merged parent" "$BUILD" 'merged parent'

# P3 diagnose
has  "diagnose: affected-only integration pass as build.md stage 4" "$DIAG" 'affected-only'
hasi "diagnose: refers to build.md stage 4" "$DIAG" 'build\.md.*stage 4'
rcrd "diagnose: review-code invoked with run dir" "$DIAG"
no_fullsuite "diagnose: no full-suite instruction" "$DIAG"

# P3 live
has  "live: affected-only" "$LIVE" 'affected-only'
rcrd "live: review-code invoked with run dir" "$LIVE"
no_fullsuite "live: no full-suite instruction" "$LIVE"

# P3 SKILL.md
has  "dae: names test-scope" "$DAE" 'test-scope'
has  "dae: affected-only" "$DAE" 'affected-only'
hasi "dae: incoming base changed files" "$DAE" 'incoming'
hasi "dae: conflict-resolution files" "$DAE" 'conflict-resolution|conflict resolution'
hasi "dae: race window incoming files" "$DAE" 'race window'
hasi "dae: changelog resolutions" "$DAE" 'changelog resolution'
hasi "dae: recorded in progress log" "$DAE" 'progress log'
no_fullsuite "dae: no full-suite instruction" "$DAE"

# P4 review-code
has  "review-code: names test-scope" "$RCODE" 'test-scope'
hasi "review-code: run dir input" "$RCODE" 'run dir'
has  "review-code: reads progress log Tests section" "$RCODE" 'Tests'
has  "review-code: reads exit reports" "$RCODE" 'exit\.md'
has  "review-code: reuse merge-base --is-ancestor" "$RCODE" 'merge-base --is-ancestor'
has  "review-code: reuse git diff --name-only" "$RCODE" 'git diff --name-only'
hasi "review-code: standalone affected-only over branch diff" "$RCODE" 'affected-only'
hasi "review-code: states records cited" "$RCODE" 'cit(e|ed|ing)'
no_fullsuite "review-code: no full-suite instruction" "$RCODE"

# P4 review-pr
has  "review-pr: names test-scope" "$RPR" 'test-scope'
has  "review-pr: reuse merge-base --is-ancestor" "$RPR" 'merge-base --is-ancestor'
has  "review-pr: reuse git diff --name-only" "$RPR" 'git diff --name-only'
hasi "review-pr: run dir" "$RPR" 'run dir'
hasi "review-pr: states records cited" "$RPR" 'cit(e|ed|ing)'
no_fullsuite "review-pr: no full-suite instruction" "$RPR"

# review-code invoked with run dir at three dae sites
n=0
for f in "$BUILD" "$DIAG" "$LIVE"; do
  rcrd_match "$f" && n=$((n + 1))
done
if [ "$n" -eq 3 ]; then pass "run dir passed at all three review-code invocations (build, diagnose, live)"; else fail "run dir passed at review-code invocations ($n/3)"; fi

# installed content must not carry repo paths
for f in "$BUILDER" "$DISPATCH" "$BUILD" "$DAE" "$DIAG" "$LIVE" "$RCODE" "$RPR"; do
  if grep -Eq -e 'agent-agnostic/' "$f"; then
    fail "no repo path in ${f#"$ROOT"/}"
  else
    pass "no repo path in ${f#"$ROOT"/}"
  fi
done

echo
echo "Total: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
