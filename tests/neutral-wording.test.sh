#!/usr/bin/env bash
# Contract test: shared text is tool-neutral; translation files carry the tool names.

set -uo pipefail

REPO_ROOT="${NEUTRAL_WORDING_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
RULE_MAX=24000
ALWAYS_MAX=66000
CLAUDE_RT_REL="agent-specific/claude/rules/claude-runtime.md"
AG_RT_REL="agent-specific/antigravity/rules/antigravity-runtime.md"

# file|fixed-substring; a hit line in a file ending with <file> containing <substring> is allowed
EXCEPTIONS=()

FORBIDDEN=('AskUserQuestion' 'SendMessage' 'TaskStop' 'Skill tool' 'Agent tool' 'Agent-tool' '`Agent`' 'subagent_type' 'run_in_background' 'includeCoAuthoredBy' 'prose-question-guard')

BASE_PATHS=(
  '~/.claude/hooks/'
  '~/.claude/hooks/resolve-config.sh'
  '~/.claude/settings.json'
  '~/.claude/hooks/workflow-setup.sh'
  '~/.claude/skills/review-plan/scripts/validate-plan.sh'
  '~/.claude/hooks/resolve-type.sh'
  '~/.claude/hooks/no-attribution-guard.sh'
  '~/.claude/agents/planner/'
)

BASE_NAMES="CLAUDE_BASE_BRANCH CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL CLAUDE_DOCS_DIR CLAUDE_DOCS_PUBLISH CLAUDE_GH_AUTO_DELETE CLAUDE_HOOK_PAYLOAD CLAUDE_HOOKS_ CLAUDE_HOOKS_DEBUG CLAUDE_HOOKS_ENABLED CLAUDE_HOOKS_ENABLE_RACE CLAUDE_HOOKS_ERROR_COUNT CLAUDE_HOOKS_ERRORS CLAUDE_HOOKS_FAIL_FAST CLAUDE_HOOKS_GO_COMPLEXITY_THRESHOLD CLAUDE_HOOKS_GO_ENABLED CLAUDE_HOOKS_GO_FORBIDDEN_PATTERNS CLAUDE_HOOKS_JS_ENABLED CLAUDE_HOOKS_MAX_FILES CLAUDE_HOOKS_NIX_ENABLED CLAUDE_HOOKS_NTFY_CONFIG CLAUDE_HOOKS_NTFY_ENABLED CLAUDE_HOOKS_PRUNE_EXTRA CLAUDE_HOOKS_PYTHON_ENABLED CLAUDE_HOOKS_RUST_ENABLED CLAUDE_HOOKS_SHELLCHECK_SEVERITY CLAUDE_HOOKS_SHELL_ENABLED CLAUDE_HOOKS_SHOW_TIMING CLAUDE_HOOKS_SUMMARY CLAUDE_HOOKS_TEST_KILL_GRACE CLAUDE_HOOKS_TEST_MODES CLAUDE_HOOKS_TEST_ON_EDIT CLAUDE_HOOKS_TEST_TIMEOUT CLAUDE_HOOKS_TEST_VERBOSE CLAUDE_HOTFIX_MAIN_AUTHORIZED CLAUDE_PROJECT_PLANS_DIR CLAUDE_SCRATCH_DIR CLAUDE_WORKFLOWS_DIR"

PASS=0; FAIL=0
SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

shared_files() {
  local root="$1"
  find "$root/agent-agnostic/rules" "$root/agent-agnostic/agents" "$root/agent-agnostic/skills" \
    \( -path '*/skills/caveman' -o -path '*/skills/megacave' -o -path '*/skills/ultracave' \) -prune -o \
    -type f -name '*.md' -print 2>/dev/null | sort
}

forbidden_hits() {
  local root="$1" f term line file
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    for term in "${FORBIDDEN[@]}"; do
      grep -nF -- "$term" "$f" | sed "s|^|$f:|"
    done
    grep -n 'confirm-record' "$f" | grep 'PostToolUse' | sed "s|^|$f:|"
  done < <(shared_files "$root") | sort -u | while IFS= read -r line; do
    allowed=0
    for ex in "${EXCEPTIONS[@]:-}"; do
      [ -n "$ex" ] || continue
      file="${ex%%|*}"; sub="${ex#*|}"
      case "$line" in
        *"$file":*) case "$line" in *"$sub"*) allowed=1 ;; esac ;;
      esac
    done
    [ "$allowed" -eq 1 ] || printf '%s\n' "$line"
  done
}

bad_home_hits() {
  local root="$1" f
  {
    shared_files "$root"
    [ -f "$root/$CLAUDE_RT_REL" ] && printf '%s\n' "$root/$CLAUDE_RT_REL"
  } | while IFS= read -r f; do
    grep -nE '\$HOME/\.claude/hooks|\$\{HOME\}/\.claude/hooks|/home/[^/]+/\.claude/hooks' "$f" | sed "s|^|$f:|"
  done
}

path_check() {
  local root="$1" p x rt missing="" f
  rt="$root/$CLAUDE_RT_REL"
  local blob
  blob=$( { shared_files "$root"; [ -f "$rt" ] && printf '%s\n' "$rt"; } | while IFS= read -r f; do cat "$f"; done )
  for p in "${BASE_PATHS[@]}"; do
    grep -qF -- "$p" <<<"$blob" || missing="$missing [$p]"
  done
  while IFS= read -r x; do
    [ -n "$x" ] || continue
    grep -qF -- "~/.claude/hooks/$x" "$rt" 2>/dev/null || missing="$missing [~/.claude/hooks/$x not in claude-runtime.md]"
  done < <(grep -oE 'Bash\(~/\.claude/hooks/[^:)]+' "$root/agent-specific/claude/settings.json" 2>/dev/null | sed 's|^Bash(~/\.claude/hooks/||')
  local homes
  homes=$(bad_home_hits "$root")
  [ -n "$homes" ] && missing="$missing home-style paths: $homes"
  [ -n "$missing" ] && { printf '%s\n' "$missing"; return 1; }
  return 0
}

claude_names() {
  grep -rhoE 'CLAUDE_[A-Z0-9_]+' "$1/agent-agnostic" 2>/dev/null | sort -u
}

fm_trigger() { awk 'NR==1&&$0!="---"{exit} NR>1&&$0=="---"{exit} NR>1&&/^trigger:/{sub(/^trigger:[ \t]*/,"");print;exit}' "$1"; }

echo "neutral wording contract"

echo "forbidden terms"
mkdir -p "$SANDBOX/ctl/agent-agnostic/rules" "$SANDBOX/ctl/agent-agnostic/agents" "$SANDBOX/ctl/agent-agnostic/skills/caveman"
for t in "${FORBIDDEN[@]}"; do
  printf 'use %s here\n' "$t" > "$SANDBOX/ctl/agent-agnostic/rules/c.md"
  [ -n "$(forbidden_hits "$SANDBOX/ctl")" ] && ok "control: flags $t" || bad "control: flags $t" "not flagged"
done
printf 'confirm-record is the PostToolUse hook\n' > "$SANDBOX/ctl/agent-agnostic/rules/c.md"
[ -n "$(forbidden_hits "$SANDBOX/ctl")" ] && ok "control: flags confirm-record with PostToolUse" || bad "control: flags confirm-record with PostToolUse"
printf 'AskUserQuestion\n' > "$SANDBOX/ctl/agent-agnostic/skills/caveman/SKILL.md"
rm "$SANDBOX/ctl/agent-agnostic/rules/c.md"
[ -z "$(forbidden_hits "$SANDBOX/ctl")" ] && ok "control: caveman skill is skipped" || bad "control: caveman skill is skipped"
printf 'neutral text only\n' > "$SANDBOX/ctl/agent-agnostic/agents/a.md"
[ -z "$(forbidden_hits "$SANDBOX/ctl")" ] && ok "control: neutral text is not flagged" || bad "control: neutral text is not flagged"
[ -n "$(shared_files "$REPO_ROOT")" ] && ok "control: scan finds shared files in the repo" || bad "control: scan finds shared files in the repo"

hits=$(forbidden_hits "$REPO_ROOT")
[ -z "$hits" ] && ok "no forbidden term in shared rules, agents, skills" || bad "no forbidden term in shared rules, agents, skills" "$hits"

echo "translation files"
CRT="$REPO_ROOT/$CLAUDE_RT_REL"; ART="$REPO_ROOT/$AG_RT_REL"
check_terms() {
  local file="$1" label="$2" re
  [ -f "$file" ] || { bad "$label exists" "missing $file"; return; }
  ok "$label exists"
  grep -qi 'question wizard' "$file" && ok "$label: question wizard row" || bad "$label: question wizard row"
  grep -qiE 'spawn' "$file" && ok "$label: spawn row" || bad "$label: spawn row"
  grep -qiE 'message' "$file" && ok "$label: message row" || bad "$label: message row"
  grep -qiE 'stop' "$file" && ok "$label: stop row" || bad "$label: stop row"
  grep -qiE 'invoke.*skill' "$file" && ok "$label: invoke skill row" || bad "$label: invoke skill row"
}
check_terms "$CRT" "claude-runtime.md"
check_terms "$ART" "antigravity-runtime.md"
for n in AskUserQuestion Agent subagent_type SendMessage TaskStop Skill; do
  grep -qF -- "$n" "$CRT" 2>/dev/null && ok "claude-runtime.md names $n" || bad "claude-runtime.md names $n"
done
grep -qF '`Agent`' "$CRT" 2>/dev/null && ok "claude-runtime.md names backticked Agent" || bad "claude-runtime.md names backticked Agent"
for n in ask_question define_subagent invoke_subagent send_message manage_subagents read_file; do
  grep -qF -- "$n" "$ART" 2>/dev/null && ok "antigravity-runtime.md names $n" || bad "antigravity-runtime.md names $n"
done
grep -qF -- 'spawn ... in the background' "$CRT" 2>/dev/null && grep -qF -- 'run_in_background: true' "$CRT" 2>/dev/null \
  && ok "claude-runtime.md maps the background launch to run_in_background: true" \
  || bad "claude-runtime.md maps the background launch to run_in_background: true"
grep -qF -- 'spawn ... in the background' "$ART" 2>/dev/null && grep -qF -- 'invoke_subagent' "$ART" 2>/dev/null \
  && ok "antigravity-runtime.md defines the background launch" \
  || bad "antigravity-runtime.md defines the background launch"
grep -qF -- 'includeCoAuthoredBy' "$CRT" 2>/dev/null && grep -qF -- 'not a default' "$CRT" 2>/dev/null \
  && ok "claude-runtime.md keeps the includeCoAuthoredBy preference sentence" \
  || bad "claude-runtime.md keeps the includeCoAuthoredBy preference sentence"
printf 'a ask_question row\n' > "$SANDBOX/t.md"
grep -qF -- 'ask_question' "$SANDBOX/t.md" && ok "control: name grep hits a known string" || bad "control: name grep hits a known string"

echo "no new prompts for Claude"
mkdir -p "$SANDBOX/pc/agent-agnostic/rules" "$SANDBOX/pc/agent-agnostic/agents" "$SANDBOX/pc/agent-agnostic/skills" "$SANDBOX/pc/agent-specific/claude/rules"
printf '%s\n' '$HOME/.claude/hooks/x.sh' > "$SANDBOX/pc/agent-agnostic/rules/h.md"
[ -n "$(bad_home_hits "$SANDBOX/pc")" ] && ok "control: flags \$HOME/.claude/hooks" || bad "control: flags \$HOME/.claude/hooks"
printf '%s\n' '${HOME}/.claude/hooks/x.sh' > "$SANDBOX/pc/agent-agnostic/rules/h.md"
[ -n "$(bad_home_hits "$SANDBOX/pc")" ] && ok "control: flags \${HOME}/.claude/hooks" || bad "control: flags \${HOME}/.claude/hooks"
printf '%s\n' '/home/someone/.claude/hooks/x.sh' > "$SANDBOX/pc/agent-agnostic/rules/h.md"
[ -n "$(bad_home_hits "$SANDBOX/pc")" ] && ok "control: flags /home/<user>/.claude/hooks" || bad "control: flags /home/<user>/.claude/hooks"
printf '%s\n' '~/.claude/hooks/x.sh' > "$SANDBOX/pc/agent-agnostic/rules/h.md"
[ -z "$(bad_home_hits "$SANDBOX/pc")" ] && ok "control: tilde path is not flagged" || bad "control: tilde path is not flagged"
path_check "$SANDBOX/pc" >/dev/null && bad "control: path check fails on an empty tree" "passed" || ok "control: path check fails on an empty tree"
grep -qE 'Bash\(~/\.claude/hooks/[^:)]+' "$REPO_ROOT/agent-specific/claude/settings.json" \
  && ok "control: settings.json has Bash(~/.claude/hooks/...) entries" || bad "control: settings.json has Bash(~/.claude/hooks/...) entries"

for x in workflow-setup.sh validate-report.sh verify-scope.sh verify-run-scope.sh check-diff-hygiene.sh progress-log.sh; do
  grep -qF -- "~/.claude/hooks/$x" "$CRT" 2>/dev/null && ok "claude-runtime.md lists ~/.claude/hooks/$x" || bad "claude-runtime.md lists ~/.claude/hooks/$x"
done

res=$(path_check "$REPO_ROOT"); rc=$?
[ "$rc" -eq 0 ] && ok "baseline paths, allowed commands and path style hold" || bad "baseline paths, allowed commands and path style hold" "$res"

mut="$SANDBOX/mut"
mkdir -p "$mut/agent-specific/claude"
cp -r "$REPO_ROOT/agent-agnostic" "$mut/agent-agnostic"
cp -r "$REPO_ROOT/agent-specific/claude/rules" "$mut/agent-specific/claude/rules" 2>/dev/null
cp "$REPO_ROOT/agent-specific/claude/settings.json" "$mut/agent-specific/claude/settings.json"
changed=0
while IFS= read -r f; do
  if grep -qF '~/.claude/hooks/progress-log.sh' "$f"; then
    sed 's|~/\.claude/hooks/progress-log\.sh|$HOME/.claude/hooks/progress-log.sh|' "$f" > "$f.new" && mv "$f.new" "$f"
    changed=1
    break
  fi
done < <({ shared_files "$mut"; printf '%s\n' "$mut/$CLAUDE_RT_REL"; } | sort -u)
[ "$changed" -eq 1 ] && ok "mutation: found a progress-log.sh path to rewrite" || bad "mutation: found a progress-log.sh path to rewrite" "none in shared files or claude-runtime.md"
if path_check "$mut" >/dev/null 2>&1; then
  bad "mutation: \$HOME rewrite is reported as failure" "path check still passed"
else
  ok "mutation: \$HOME rewrite is reported as failure"
fi

echo "CLAUDE_ names"
printf 'x CLAUDE_FOO_BAR y\n' > "$SANDBOX/ctl/agent-agnostic/rules/n.md"
claude_names "$SANDBOX/ctl" | grep -qx 'CLAUDE_FOO_BAR' && ok "control: name extraction hits a known name" || bad "control: name extraction hits a known name"
base_sorted=$(printf '%s\n' $BASE_NAMES | sort -u)
[ "$(printf '%s\n' "$base_sorted" | wc -l)" -eq 37 ] && ok "baseline holds 37 names" || bad "baseline holds 37 names"
now=$(claude_names "$REPO_ROOT")
[ "$now" = "$base_sorted" ] && ok "CLAUDE_* set in agent-agnostic/ equals the baseline" \
  || bad "CLAUDE_* set in agent-agnostic/ equals the baseline" "$(diff <(printf '%s\n' "$base_sorted") <(printf '%s\n' "$now") | head -20)"

echo "triggers and sizes"
for rel in "$CLAUDE_RT_REL" "$AG_RT_REL"; do
  f="$REPO_ROOT/$rel"
  [ "$(fm_trigger "$f")" = "always_on" ] && ok "$rel: trigger always_on" || bad "$rel: trigger always_on" "got '$(fm_trigger "$f")'"
  sz=$(wc -c < "$f" 2>/dev/null || echo 999999)
  [ "$sz" -le "$RULE_MAX" ] && ok "$rel: $sz bytes, at most $RULE_MAX" || bad "$rel: at most $RULE_MAX bytes" "$sz"
done
total=0
for f in "$REPO_ROOT"/agent-agnostic/rules/*.md "$REPO_ROOT"/agent-specific/antigravity/rules/*.md "$REPO_ROOT"/agent-specific/claude/rules/*.md; do
  [ -f "$f" ] || continue
  [ "$(fm_trigger "$f")" = "always_on" ] && total=$((total + $(wc -c < "$f")))
done
[ "$total" -gt 0 ] && [ "$total" -le "$ALWAYS_MAX" ] && ok "always_on rules total $total bytes, at most $ALWAYS_MAX" || bad "always_on rules total at most $ALWAYS_MAX bytes" "total=$total"
printf -- '---\ntrigger: always_on\n---\n' > "$SANDBOX/t2.md"
[ "$(fm_trigger "$SANDBOX/t2.md")" = "always_on" ] && ok "control: trigger parser reads always_on" || bad "control: trigger parser reads always_on"

echo
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
