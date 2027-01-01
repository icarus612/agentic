#!/usr/bin/env bash
# Contract test: hook registrations in agent-specific/claude/settings.json (timeouts, if-scoping, script syntax).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETTINGS="$REPO_ROOT/agent-specific/claude/settings.json"
HOOKS_DIR="$REPO_ROOT/agent-agnostic/hooks"
SMART_TEST="$HOOKS_DIR/smart-test.sh"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }

T=$'\t'
PRE_BASH="PreToolUse${T}Bash"
PRE_WRITE="PreToolUse${T}Write|Edit|MultiEdit|NotebookEdit"
POST_WRITE="PostToolUse${T}Write|Edit|MultiEdit"
POST_BASH="PostToolUse${T}Bash"
POST_AGENT="PostToolUse${T}Agent"
PRE_AGENT="PreToolUse${T}Agent"
PRE_MONITOR="PreToolUse${T}Monitor"
PRE_ASK="PreToolUse${T}AskUserQuestion"
POST_ASK="PostToolUse${T}AskUserQuestion"
STOP="Stop${T}-"
H="~/.claude/hooks"
W="$H/guard-run.sh"

# group<TAB>command<TAB>timeout
TABLE="\
${PRE_BASH}${T}${W} ${H}/no-attribution-guard.sh${T}30
${PRE_BASH}${T}${W} ${H}/pr-ready-hygiene-guard.sh${T}120
${PRE_BASH}${T}${W} ${H}/art-approval-guard.sh${T}120
${PRE_BASH}${T}${W} ${H}/branch-squash-guard.sh${T}30
${PRE_BASH}${T}${W} ${H}/lane-artifact-shell-guard.sh${T}30
${PRE_BASH}${T}${W} ${H}/look-only-shell-guard.sh${T}30
${PRE_BASH}${T}${W} ${H}/pgrep-loop-guard.sh${T}30
${PRE_MONITOR}${T}${W} ${H}/pgrep-loop-guard.sh${T}30
${PRE_WRITE}${T}${W} ${H}/branch-squash-guard.sh${T}30
${PRE_WRITE}${T}${W} ${H}/scope-writes.sh${T}30
${PRE_WRITE}${T}${W} ${H}/art-approval-guard.sh${T}30
${PRE_AGENT}${T}${W} ${H}/builder-launch-guard.sh${T}30
${PRE_ASK}${T}${H}/plan-gate-warning.sh${T}30
${POST_WRITE}${T}${H}/smart-lint.sh${T}300
${POST_WRITE}${T}${H}/smart-test.sh${T}660
${POST_WRITE}${T}${H}/parent-tree-guard.sh${T}60
${POST_WRITE}${T}${H}/guard-audit.sh${T}30
${POST_BASH}${T}${H}/parent-tree-guard.sh${T}60
${POST_BASH}${T}${H}/dae-run-record.sh${T}30
${POST_BASH}${T}${H}/guard-audit.sh${T}30
${POST_AGENT}${T}${H}/lane-bind-on-launch.sh${T}30
${POST_AGENT}${T}${H}/guard-audit.sh${T}30
${POST_ASK}${T}${H}/confirm-record.sh${T}30
${POST_ASK}${T}${H}/art-approval-record.sh${T}300
${STOP}${T}${H}/ntfy-notifier.sh notification${T}30
${STOP}${T}${H}/parent-tree-guard.sh${T}60
${STOP}${T}${H}/workflow-diff-check.sh${T}600
${STOP}${T}${H}/prose-question-guard.sh${T}30
${STOP}${T}${H}/guard-audit.sh${T}30
${STOP}${T}${H}/install-lock.py check${T}30"

# group<TAB>expected handler count
COUNTS="\
${PRE_BASH}${T}7
${PRE_MONITOR}${T}1
${PRE_WRITE}${T}3
${PRE_AGENT}${T}1
${PRE_ASK}${T}1
${POST_WRITE}${T}4
${POST_BASH}${T}3
${POST_AGENT}${T}2
${POST_ASK}${T}2
${STOP}${T}6"

echo "hook registrations contract"

# --- 1: settings.json parses ------------------------------------------------
if [ ! -f "$SETTINGS" ]; then
  bad "settings.json exists" "missing: $SETTINGS"
  echo
  echo "$PASS passed, $FAIL failed"
  exit 1
fi
if jq . "$SETTINGS" >/dev/null 2>&1; then ok "1 settings.json parses with jq"
else
  bad "1 settings.json parses with jq" "jq failed"
  echo
  echo "$PASS passed, $FAIL failed"
  exit 1
fi

# event, matcher, command, timeout-kind, timeout, has-if, if
HANDLERS=$(jq -r '
  .hooks | to_entries[]
  | select(.key | IN("PreToolUse","PostToolUse","PostToolUseFailure","Stop"))
  | .key as $e | .value[] | (if (.matcher // "") == "" then "-" else .matcher end) as $m | .hooks[]
  | [ $e, $m, (.command // "-"),
      (if (.timeout|type) == "number" and (.timeout == (.timeout|floor)) then "int" else "notint" end),
      (.timeout | tostring),
      (has("if") | tostring),
      (.if // "-") ]
  | @tsv' "$SETTINGS")

sel() { awk -F'\t' -v e="$1" -v m="$2" -v c="$3" '$1==e && $2==m && $3==c' <<<"$HANDLERS"; }
sel_group() { awk -F'\t' -v e="$1" -v m="$2" '$1==e && $2==m' <<<"$HANDLERS"; }
count_lines() { [ -z "$1" ] && echo 0 || printf '%s\n' "$1" | wc -l | tr -d ' '; }

# --- 2: timeouts per (event, matcher, command) and per-group counts ----------
while IFS="$T" read -r ev mt cmd want; do
  rows=$(sel "$ev" "$mt" "$cmd")
  n=$(count_lines "$rows")
  label="2 [$ev/$mt] $cmd timeout=$want"
  if [ "$n" -lt 1 ]; then bad "$label" "no such handler"; continue; fi
  wrong=$(printf '%s\n' "$rows" | awk -F'\t' -v w="$want" '!($4=="int" && $5==w)')
  if [ -z "$wrong" ]; then ok "$label"; else bad "$label" "got: $(printf '%s\n' "$wrong" | cut -f4,5 | tr '\n' ';')"; fi
done <<<"$TABLE"

while IFS="$T" read -r ev mt want; do
  got=$(count_lines "$(sel_group "$ev" "$mt")")
  check "2 handler count [$ev/$mt]" "$got" "$want"
done <<<"$COUNTS"

total_want=$(awk -F'\t' '{s+=$3} END{print s}' <<<"$COUNTS")
check "2 no handlers outside the table groups" "$(count_lines "$HANDLERS")" "$total_want"

# --- 3: smart-test timeout covers modes x (test timeout + kill grace) --------
if [ ! -f "$SMART_TEST" ]; then
  bad "3 smart-test.sh exists" "missing: $SMART_TEST"
else
  t_def=$(grep -o 'CLAUDE_HOOKS_TEST_TIMEOUT:-[0-9]*' "$SMART_TEST" | head -1 | sed 's/.*:-//')
  g_def=$(grep -o 'CLAUDE_HOOKS_TEST_KILL_GRACE:-[0-9]*' "$SMART_TEST" | head -1 | sed 's/.*:-//')
  m_def=$(grep -o 'CLAUDE_HOOKS_TEST_MODES:-[A-Za-z,_-]*' "$SMART_TEST" | head -1 | sed 's/.*:-//')
  check "3 smart-test default TEST_TIMEOUT found" "$t_def" "300"
  check "3 smart-test default KILL_GRACE found" "$g_def" "3"
  check "3 smart-test default MODES found" "$m_def" "focused"
  if [ -n "$t_def" ] && [ -n "$g_def" ] && [ -n "$m_def" ]; then
    modes=$(awk -F, '{print NF}' <<<"$m_def")
    need=$((modes * (t_def + g_def)))
    st=$(sel_group PostToolUse "Write|Edit|MultiEdit" | awk -F'\t' '$3 ~ /smart-test\.sh$/ {print $5}' | head -1)
    if [ -n "$st" ] && [ "$st" -gt "$need" ] 2>/dev/null; then ok "3 smart-test timeout $st > $need"
    else bad "3 smart-test timeout $st > $need" "timeout must exceed modes($modes) x ($t_def + $g_def)"; fi
  fi
fi

# --- 4: no Stop handler has an if --------------------------------------------
stop_if=$(awk -F'\t' '$1=="Stop" && $6=="true"' <<<"$HANDLERS")
check "4 no Stop handler has an if" "$(count_lines "$stop_if")" "0"

# --- 5: unscoped rows are exactly one handler with no if ---------------------
unscoped() {
  local ev="$1" mt="$2" cmd="$3" rows n noif
  rows=$(sel "$ev" "$mt" "$cmd"); n=$(count_lines "$rows")
  noif=$(printf '%s\n' "$rows" | awk -F'\t' '$6=="false"' | grep -c .)
  if [ "$n" = "1" ] && [ "$noif" = "1" ]; then ok "5 unscoped [$ev/$mt] $cmd"
  else bad "5 unscoped [$ev/$mt] $cmd" "handlers=$n without-if=$noif"; fi
}
unscoped PreToolUse Bash "$W $H/no-attribution-guard.sh"
unscoped PreToolUse Bash "$W $H/pr-ready-hygiene-guard.sh"
unscoped PreToolUse Bash "$W $H/art-approval-guard.sh"
unscoped PreToolUse Bash "$W $H/branch-squash-guard.sh"
unscoped PreToolUse Bash "$W $H/lane-artifact-shell-guard.sh"
unscoped PreToolUse Bash "$W $H/look-only-shell-guard.sh"
unscoped PreToolUse Bash "$W $H/pgrep-loop-guard.sh"
unscoped PreToolUse Monitor "$W $H/pgrep-loop-guard.sh"
unscoped PreToolUse "Write|Edit|MultiEdit|NotebookEdit" "$W $H/scope-writes.sh"
unscoped PreToolUse "Write|Edit|MultiEdit|NotebookEdit" "$W $H/art-approval-guard.sh"
unscoped PreToolUse "Write|Edit|MultiEdit|NotebookEdit" "$W $H/branch-squash-guard.sh"
unscoped PostToolUse "Write|Edit|MultiEdit" "$H/smart-lint.sh"
unscoped PostToolUse "Write|Edit|MultiEdit" "$H/smart-test.sh"
unscoped PostToolUse "Write|Edit|MultiEdit" "$H/parent-tree-guard.sh"
unscoped PostToolUse "Write|Edit|MultiEdit" "$H/guard-audit.sh"
unscoped PostToolUse Bash "$H/parent-tree-guard.sh"
unscoped PostToolUse Bash "$H/dae-run-record.sh"
unscoped PostToolUse Bash "$H/guard-audit.sh"
unscoped Stop - "$H/parent-tree-guard.sh"
unscoped Stop - "$H/prose-question-guard.sh"
unscoped Stop - "$H/guard-audit.sh"
unscoped Stop - "$H/install-lock.py check"
unscoped PostToolUse Agent "$H/lane-bind-on-launch.sh"
unscoped PostToolUse Agent "$H/guard-audit.sh"
unscoped PreToolUse Agent "$W $H/builder-launch-guard.sh"
unscoped PreToolUse AskUserQuestion "$H/plan-gate-warning.sh"
unscoped PostToolUse AskUserQuestion "$H/confirm-record.sh"
unscoped PostToolUse AskUserQuestion "$H/art-approval-record.sh"

onfail=$(jq -r '.hooks.PreToolUse[] | select(.matcher=="Bash") | .hooks[] | select(.command | endswith("look-only-shell-guard.sh")) | .onFailure' "$SETTINGS")
check "5 look-only-shell-guard blocks on failure" "$onfail" "block"
onfail_other=$(jq -r '[.hooks[][]?.hooks[]? | select(has("onFailure")) | .command | select(endswith("look-only-shell-guard.sh") | not)] | length' "$SETTINGS")
check "5 no other handler sets onFailure" "$onfail_other" "0"

# --- 5b: SessionStart --------------------------------------------------------
check "5b SessionStart has one matcher block" "$(jq -r '.hooks.SessionStart | length' "$SETTINGS")" "1"
check "5b SessionStart matcher is empty" "$(jq -c '[.hooks.SessionStart[]?.matcher]' "$SETTINGS")" '[""]'
check "5b SessionStart holds exactly the two command handlers" \
      "$(jq -c '[.hooks.SessionStart[]?.hooks[]? | [.type, .command]] | sort' "$SETTINGS")" \
      "[[\"command\",\"$H/install-lock.py check\"],[\"command\",\"$H/worktree-reminder.sh\"]]"
check "5b SessionStart install-lock.py check: timeout 30, no if" \
      "$(jq -c --arg c "$H/install-lock.py check" '[.hooks.SessionStart[]?.hooks[]? | select(.command == $c) | [.timeout, has("if")]]' "$SETTINGS")" \
      '[[30,false]]'
check "5b no hook command contains sync-install" \
      "$(jq -r '[.hooks[][]?.hooks[]? | select((.command // "") | contains("sync-install"))] | length' "$SETTINGS")" "0"

# --- 6: no allow-workflow-cleanup entry --------------------------------------
cleanup=$(jq -r '[.hooks[][]?.hooks[]? | select((.command // "") | contains("allow-workflow-cleanup"))] | length' "$SETTINGS")
check "6 no allow-workflow-cleanup entry" "$cleanup" "0"

# --- 7: no if values ---------------------------------------------------------
all_ifs=$(jq -r '[.hooks[][]?.hooks[]? | select(has("if"))] | length' "$SETTINGS")
check "7 no handler has an if value" "$all_ifs" "0"

# --- 8: every referenced hook script exists and parses -----------------------
scripts=$(awk -F'\t' '{
  split($3, w, " ")
  s = w[1]
  if (s ~ /guard-run\.sh$/) s = w[2]
  print s
  if (w[1] ~ /guard-run\.sh$/) print w[1]
}' <<<"$HANDLERS" | sort -u)
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
FLAT=$(flat_hooks claude) || { bad "8 flat claude layout" "flat_hooks failed"; FLAT=""; }
trap 'rm -rf "$FLAT"' EXIT
for s in $scripts; do
  rel="${s#"~/.claude/hooks/"}"
  f="$FLAT/$rel"
  if [ ! -f "$f" ]; then bad "8 hook script exists: $rel" "missing: $f"; continue; fi
  ok "8 hook script exists: $rel"
  if [[ "$rel" == *.py ]]; then
    if err=$(python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read(), sys.argv[1])' "$f" 2>&1); then ok "8 python parse: $rel"; else bad "8 python parse: $rel" "$err"; fi
  elif err=$(bash -n "$f" 2>&1); then ok "8 bash -n: $rel"; else bad "8 bash -n: $rel" "$err"; fi
done

# --- 9: permissions ----------------------------------------------------------
ALLOW=$(jq -r '.permissions.allow[]' "$SETTINGS")
ASK=$(jq -r '.permissions.ask[]' "$SETTINGS")
DENY=$(jq -r '.permissions.deny[]' "$SETTINGS")
count_exact() { printf '%s\n' "$1" | grep -Fxc -- "$2"; }

for e in \
  'Bash(godot4 --headless:*)' \
  'Bash(godot4 --version)' \
  'Bash(GODOT_BIN=godot4 libs/scripts/run_tests.sh:*)' \
  'Bash(python3 -m pytest:*)' \
  'Bash(~/.claude/hooks/workflow-setup.sh:*)' \
  'Bash(~/.claude/hooks/validate-report.sh:*)' \
  'Bash(~/.claude/hooks/verify-scope.sh:*)' \
  'Bash(~/.claude/hooks/verify-run-scope.sh:*)' \
  'Bash(~/.claude/hooks/check-diff-hygiene.sh:*)' \
  'Bash(~/.claude/hooks/progress-log.sh:*)'; do
  check "9 allow has exactly once: $e" "$(count_exact "$ALLOW" "$e")" "1"
done

for p in \
  'Bash(git push origin --delete:*)' \
  'Bash(git push origin -d:*)' \
  'Bash(git push --delete:*)' \
  'Bash(git push -d:*)'; do
  check "9 ask has: $p" "$(count_exact "$ASK" "$p")" "1"
  check "9 deny lacks: $p" "$(count_exact "$DENY" "$p")" "0"
done

check "9 allow has exactly once: remove-lane.py" \
      "$(count_exact "$ALLOW" 'Bash(~/.claude/hooks/remove-lane.py:*)')" "1"
check "9 ask keeps: Bash(git worktree remove:*)" \
      "$(count_exact "$ASK" 'Bash(git worktree remove:*)')" "1"

DENY_WANT="\
Bash(git clean -f:*)
Bash(git clean -fd:*)
Bash(git push --force:*)
Bash(git push --force-with-lease:*)
Bash(git push -f:*)
Bash(git branch --delete --force:*)
Bash(git config:*)
Bash(git remote:*)
Bash(git tag -d:*)
Bash(git tag --delete:*)
Bash(git rebase --abort:*)
Bash(git reflog expire:*)
Bash(git gc --prune:*)
Bash(git filter-branch:*)
Bash(git reset --mixed HEAD~:*)
Bash(git reset --soft HEAD~:*)
Bash(git submodule deinit:*)
Bash(git rm --cached:*)
Bash(git update-ref -d:*)
Bash(sed -i:*)
Bash(sed --in-place:*)
Bash(awk -i:*)
Bash(awk --in-place:*)
Edit(~/.claude/rules/**)
Edit(~/.claude/skills/**)
Edit(~/.claude/hooks/**)
Edit(~/.claude/agents/**)
Edit(~/.claude/commands/**)
Edit(~/.claude/CLAUDE.md)
Edit(~/.claude/settings.json)
Edit(~/.claude/settings.local.json)
Edit(~/.claude/art-approvals/**)
Edit(~/.claude/projects/**/*.jsonl)
Edit(~/.claude/install-lock/**)
mcp__github__merge_pull_request
mcp__ccd_pr__set_auto_merge
mcp__github__push_files
mcp__github__create_or_update_file
mcp__github__delete_file
mcp__github__create_branch
mcp__github__update_pull_request_branch"
check "9 deny is the expected list" "$DENY" "$DENY_WANT"

for t in create_pull_request update_pull_request create_repository fork_repository; do
  check "9 deny lacks: mcp__github__$t" "$(count_exact "$DENY" "mcp__github__$t")" "0"
done

glob_re() {
  local g="$1" re='' c
  while [ -n "$g" ]; do
    case "$g" in
      '**/'*) re+='(.*/)?'; g="${g:3}" ;;
      '**'*) re+='.*'; g="${g:2}" ;;
      '*'*) re+='[^/]*'; g="${g:1}" ;;
      *) c="${g:0:1}"; g="${g:1}"
         if [[ "$c" == [A-Za-z0-9/_~-] ]]; then re+="$c"; else re+="\\$c"; fi ;;
    esac
  done
  printf '^%s$' "$re"
}
edit_matches() {
  local path="$1" rule body re
  while IFS= read -r rule; do
    [[ "$rule" == 'Edit('*')' ]] || continue
    body="${rule#Edit(}"; body="${body%)}"
    re=$(glob_re "$body")
    [[ "$path" =~ $re ]] && printf '%s\n' "$rule"
  done <<<"$2"
}

check "9 control: * stays within one segment" \
      "$(edit_matches '~/.claude/projects/p/x.jsonl' 'Edit(~/.claude/*)')" ""

for p in \
  '~/.claude/rules/a.md' \
  '~/.claude/projects/p/x.jsonl' \
  '~/.claude/projects/p/sub/x.jsonl' \
  '~/.claude/CLAUDE.md'; do
  if [ -n "$(edit_matches "$p" "$DENY")" ]; then ok "9 an Edit deny matches: $p"
  else bad "9 an Edit deny matches: $p" "no Edit deny line matches"; fi
done

for p in \
  '~/.claude/projects/p/memory/note.md' \
  '~/.claude/projects/-home-u-repos-x/memory/MEMORY.md' \
  '~/.claude/projects/p/memory/sub/note.md' \
  '~/.claude/plans/a.md' \
  '~/.claude/plans/sub/a.md' \
  '~/.claude/jobs/j1/state.json' \
  '~/.claude/plugins/p/hooks/x.sh'; do
  check "9 no Edit deny matches: $p" "$(edit_matches "$p" "$DENY")" ""
done

matching_rules() {
  local cmd="$1" rule body
  while IFS= read -r rule; do
    [[ "$rule" == 'Bash('*')' ]] || { [ "$rule" = Bash ] && printf '%s\n' "$rule"; continue; }
    body="${rule#Bash(}"; body="${body%)}"
    if [[ "$body" == *':*' ]]; then
      [[ "$cmd" == "${body%:\*}"* ]] && printf '%s\n' "$rule"
    else
      [[ "$cmd" == $body ]] && printf '%s\n' "$rule"
    fi
  done <<<"$2"
}

LANE_CMD='~/.claude/hooks/remove-lane.py /repo/.workflows/job-l1'
check "9 control: prefix rule is matched" \
      "$(matching_rules "$LANE_CMD" 'Bash(~/.claude/hooks/:*)')" 'Bash(~/.claude/hooks/:*)'
check "9 control: unrelated rule is not matched" \
      "$(matching_rules "$LANE_CMD" 'Bash(git push:*)')" ""
check "9 no ask entry matches remove-lane.py" "$(matching_rules "$LANE_CMD" "$ASK")" ""
check "9 no deny entry matches remove-lane.py" "$(matching_rules "$LANE_CMD" "$DENY")" ""

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
