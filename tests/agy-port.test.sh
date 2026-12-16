#!/usr/bin/env bash
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGY_DIR="$REPO_ROOT/agent-specific/antigravity"
AGY_HOOKS="$AGY_DIR/hooks"
COMMON_HOOKS="$REPO_ROOT/agent-agnostic/hooks"
HOOKS_JSON="$AGY_DIR/hooks.json"
ADAPTER="$AGY_HOOKS/agy-hook-adapter.sh"
PERMS="$AGY_HOOKS/agy-permissions.sh"
CONFIRM="$AGY_HOOKS/agy-confirm-check.sh"
REGISTER="$AGY_HOOKS/agy-agent-register.sh"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check_eq() { [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
check_has() { [[ "$2" == *"$3"* ]] && ok "$1" || bad "$1" "expected substring '$3' in '$2'"; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "antigravity port contract"

[ ! -e "$COMMON_HOOKS/agy-hook-adapter.sh" ] && ok "agy-hook-adapter.sh removed from agent-agnostic/hooks" || bad "agy-hook-adapter.sh removed from agent-agnostic/hooks" "still present"
[ ! -e "$COMMON_HOOKS/agy-permissions.sh" ] && ok "agy-permissions.sh removed from agent-agnostic/hooks" || bad "agy-permissions.sh removed from agent-agnostic/hooks" "still present"

for f in agy-hook-adapter.sh agy-permissions.sh agy-confirm-check.sh agy-agent-register.sh agy-session-check.sh; do
  p="$AGY_HOOKS/$f"
  [ -x "$p" ] && ok "executable: $f" || bad "executable: $f" "missing or not +x"
  if err=$(bash -n "$p" 2>&1); then ok "bash -n: $f"; else bad "bash -n: $f" "$err"; fi
done

jq . "$HOOKS_JSON" >/dev/null 2>&1 && ok "hooks.json parses" || bad "hooks.json parses" "invalid json"

write_matcher=$(jq -r '."write-guards".PreToolUse[0].matcher' "$HOOKS_JSON")
check_has "write-guards matches write_file" "$write_matcher" "write_file"
check_has "write-guards matches edit_file" "$write_matcher" "edit_file"

post_write_matcher=$(jq -r '."post-write-checks".PostToolUse[0].matcher' "$HOOKS_JSON")
check_has "post-write-checks matches write_file" "$post_write_matcher" "write_file"
check_has "post-write-checks matches edit_file" "$post_write_matcher" "edit_file"

ss_count=$(jq -r '."session-start".SessionStart | length' "$HOOKS_JSON")
check_eq "session-start wired on SessionStart" "$ss_count" "2"

smart_test_to=$(jq -r '."post-write-checks".PostToolUse[0].hooks[] | select(.command | contains("smart-test.sh")) | .timeout' "$HOOKS_JSON")
check_eq "smart-test timeout is 660" "$smart_test_to" "660"

diff_check_to=$(jq -r '."stop-checks".Stop[] | select(.command | contains("workflow-diff-check.sh")) | .timeout' "$HOOKS_JSON")
check_eq "workflow-diff-check timeout is 600" "$diff_check_to" "600"

all_cmds=$(jq -r '
  to_entries[].value | to_entries[] | .value[]
  | if has("hooks") then .hooks[].command else .command end
' "$HOOKS_JSON")
while IFS= read -r cmd; do
  [ -z "$cmd" ] && continue
  for tok in $cmd; do
    case "$tok" in
      "~/.gemini/config/hooks/"*)
        base="${tok#"~/.gemini/config/hooks/"}"
        if [ -f "$AGY_HOOKS/$base" ] || [ -f "$COMMON_HOOKS/$base" ]; then
          ok "hooks.json script exists: $base"
        else
          bad "hooks.json script exists: $base" "not in antigravity/hooks or agent-agnostic/hooks"
        fi
        ;;
    esac
  done
done <<< "$all_cmds"

ECHO_HOOK="$TMP/echo-hook.sh"
cat > "$ECHO_HOOK" <<'SH'
#!/usr/bin/env bash
cat > "$1"
printf '%s\n' "$PWD" > "$2"
[ -n "${3:-}" ] && printf '%s\n' "$3" > "$3.flag" || true
exit "${MOCK_RC:-0}"
SH
chmod +x "$ECHO_HOOK"

WORK_CWD="$TMP/work-dir"
mkdir -p "$WORK_CWD/.artifacts/lanes"
: > "$WORK_CWD/.artifacts/progress-log.md"

"$REGISTER" --run-dir "$WORK_CWD/.artifacts" --id "conv-builder-1" --type "builder" --lane "l1"
check_eq "agy-agent-register creates lane binding" "$(cat "$WORK_CWD/.artifacts/lanes/l1.agent")" "conv-builder-1"

CAPTURE="$TMP/captured.json"
CWD_OUT="$TMP/cwd.txt"
TRANSCRIPT="$TMP/transcript.jsonl"
: > "$TRANSCRIPT"

res_write=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$ECHO_HOOK" "$CAPTURE" "$CWD_OUT" <<EOF
{
  "hookEventName": "PreToolUse",
  "conversationId": "conv-builder-1",
  "transcriptPath": "$TRANSCRIPT",
  "cwd": "$WORK_CWD",
  "toolCall": {
    "id": "call-1",
    "name": "write_file",
    "args": {"Path": "$WORK_CWD/foo.py", "Content": "x = 1"}
  }
}
EOF
)
check_eq "adapter PreToolUse allow" "$(printf '%s' "$res_write" | jq -r '.decision')" "allow"
check_eq "adapter maps write_file -> Write" "$(jq -r '.tool_name' "$CAPTURE")" "Write"
check_eq "adapter maps Path -> tool_input.file_path" "$(jq -r '.tool_input.file_path' "$CAPTURE")" "$WORK_CWD/foo.py"
check_eq "adapter resolves registered agent_type" "$(jq -r '.agent_type' "$CAPTURE")" "builder"
check_eq "adapter runs wrapped hook in cwd" "$(cat "$CWD_OUT")" "$WORK_CWD"
[ -f "$WORK_CWD/.artifacts/confirmations/.agy-session.json" ] && ok "adapter records session transcript for run-dir" || bad "adapter records session transcript for run-dir" "missing .agy-session.json"

DENY_HOOK="$TMP/deny-hook.sh"
cat > "$DENY_HOOK" <<'SH'
#!/usr/bin/env bash
echo "blocked: on main branch" >&2
exit 2
SH
chmod +x "$DENY_HOOK"

res_deny=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$DENY_HOOK" <<EOF
{"hookEventName":"PreToolUse","cwd":"$WORK_CWD","toolCall":{"name":"run_command","args":{"CommandLine":"git commit"}}}
EOF
)
check_eq "adapter PreToolUse exit 2 -> deny" "$(printf '%s' "$res_deny" | jq -r '.decision')" "deny"
check_has "adapter PreToolUse carries stderr in reason" "$(printf '%s' "$res_deny" | jq -r '.reason')" "blocked: on main branch"

res_post_ok=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$ECHO_HOOK" "$CAPTURE" "$CWD_OUT" <<EOF
{"hookEventName":"PostToolUse","cwd":"$WORK_CWD","toolCall":{"name":"edit_file","args":{"Path":"$WORK_CWD/a.py"}}}
EOF
)
check_eq "adapter PostToolUse exit 0 -> empty protojson" "$res_post_ok" "{}"
check_eq "adapter maps edit_file -> Edit" "$(jq -r '.tool_name' "$CAPTURE")" "Edit"

res_post_fail=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$DENY_HOOK" <<EOF
{"hookEventName":"PostToolUse","cwd":"$WORK_CWD","toolCall":{"name":"write_file","args":{"Path":"$WORK_CWD/a.py"}}}
EOF
)
check_has "adapter PostToolUse exit 2 -> overwriteResult" "$(printf '%s' "$res_post_fail" | jq -r '.overwriteResult')" "blocked: on main branch"
check_eq "adapter PostToolUse has no decision key" "$(printf '%s' "$res_post_fail" | jq -r 'has("decision")')" "false"

STOP_BLOCK_HOOK="$TMP/stop-block.sh"
cat > "$STOP_BLOCK_HOOK" <<'SH'
#!/usr/bin/env bash
cat > "$1"
echo '{"decision":"block","reason":"uncommitted changes remain"}'
SH
chmod +x "$STOP_BLOCK_HOOK"

res_stop=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$STOP_BLOCK_HOOK" "$CAPTURE" <<EOF
{"hookEventName":"Stop","cwd":"$WORK_CWD","continuationActive":true}
EOF
)
check_eq "adapter Stop block -> continue" "$(printf '%s' "$res_stop" | jq -r '.decision')" "continue"
check_eq "adapter Stop forwards reason" "$(printf '%s' "$res_stop" | jq -r '.reason')" "uncommitted changes remain"
check_eq "adapter maps continuationActive -> stop_hook_active" "$(jq -r '.stop_hook_active' "$CAPTURE")" "true"

SS_HOOK="$TMP/ss-hook.sh"
cat > "$SS_HOOK" <<'SH'
#!/usr/bin/env bash
echo '{"hookSpecificOutput":{"additionalContext":"use a worktree"}}'
SH
chmod +x "$SS_HOOK"

res_ss=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$SS_HOOK" <<EOF
{"hookEventName":"SessionStart","cwd":"$WORK_CWD"}
EOF
)
check_eq "adapter SessionStart uses systemMessage" "$(printf '%s' "$res_ss" | jq -r '.injectSteps[0].systemMessage.systemMessage')" "use a worktree"
check_eq "adapter SessionStart has no ephemeralMessage" "$(printf '%s' "$res_ss" | jq -r '.injectSteps[0] | has("ephemeralMessage")')" "false"

p_deny=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"git push --force origin main"}},"cwd":"%s"}' "$WORK_CWD" | "$PERMS")
check_eq "agy-permissions denies git push --force on run_command" "$(printf '%s' "$p_deny" | jq -r '.decision')" "deny"

p_ask=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"git push origin feat"}},"cwd":"%s"}' "$WORK_CWD" | "$PERMS")
check_eq "agy-permissions asks git push on run_command" "$(printf '%s' "$p_ask" | jq -r '.decision')" "ask"

p_del=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"git push origin --delete feature/old"}},"cwd":"%s"}' "$WORK_CWD" | "$PERMS")
check_eq "agy-permissions asks git push origin --delete" "$(printf '%s' "$p_del" | jq -r '.decision')" "ask"

p_allow=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"git status"}},"cwd":"%s"}' "$WORK_CWD" | "$PERMS")
check_eq "agy-permissions allows git status on run_command" "$(printf '%s' "$p_allow" | jq -r '.decision')" "allow"

p_wt=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"rm tmp.txt"}},"cwd":"%s/repos/foo/.workflows/bar"}' "$HOME" | "$PERMS")
check_eq "agy-permissions allows relative rm in .workflows using top-level cwd" "$(printf '%s' "$p_wt" | jq -r '.decision')" "allow"

MAIN_REPO="$TMP/main-repo"
git init -q -b main "$MAIN_REPO"
git -C "$MAIN_REPO" config user.email "t@example.com"
git -C "$MAIN_REPO" config user.name "Test"
echo "hi" > "$MAIN_REPO/a.txt"
git -C "$MAIN_REPO" add a.txt && git -C "$MAIN_REPO" commit -q -m "init"

res_bsg=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$COMMON_HOOKS/branch-squash-guard.sh" <<EOF
{"hookEventName":"PreToolUse","cwd":"$MAIN_REPO","toolCall":{"name":"write_file","args":{"Path":"$MAIN_REPO/a.txt","Content":"change"}}}
EOF
)
check_eq "e2e adapter + branch-squash-guard blocks write_file on main" "$(printf '%s' "$res_bsg" | jq -r '.decision')" "deny"

RUN_DIR="$TMP/confirm-run/.artifacts"
mkdir -p "$RUN_DIR/confirmations"
TAG="[confirm action=open-draft repo=owner/repo branch=feature/x pr=new run-dir=$RUN_DIR]"
T_OK="$TMP/confirm-ok.jsonl"
python3 - "$T_OK" "$TAG" <<'PY'
import json, sys
path, tag = sys.argv[1:3]
q_json = json.dumps([{"question": f"Open draft PR? {tag}", "options": ["Approve", "Cancel"], "is_multi_select": False}])
rows = [
    {"step_index": 10, "type": "PLANNER_RESPONSE", "status": "DONE", "tool_calls": [{"name": "ask_question", "args": {"questions": q_json}}]},
    {"step_index": 11, "type": "GENERIC", "status": "DONE", "created_at": "2026-12-14T03:00:00Z", "content": "Created At: 2026-12-13T22:00:00-05:00\nCompleted At: 2026-12-13T22:00:10-05:00\nDuration: 10s\nA1: Approve"},
]
with open(path, "w", encoding="utf-8") as fh:
    for r in rows:
        fh.write(json.dumps(r) + "\n")
PY

CONFIRM_NOW=1797217250
AGY_CONFIRM_NOW="$CONFIRM_NOW" "$CONFIRM" --run-dir "$RUN_DIR" --action open-draft --repo owner/repo --branch feature/x --pr new --transcript "$T_OK" --consume
check_eq "agy-confirm-check approves valid ask_question response" "$?" "0"

AGY_CONFIRM_NOW="$CONFIRM_NOW" "$CONFIRM" --run-dir "$RUN_DIR" --action open-draft --repo owner/repo --branch feature/x --pr new --transcript "$T_OK" 2>/dev/null
check_eq "agy-confirm-check rejects already-consumed confirmation" "$?" "1"

AGY_CONFIRM_NOW=$((CONFIRM_NOW + 5000)) "$CONFIRM" --run-dir "$RUN_DIR" --action open-draft --repo owner/repo --branch feature/x --pr new --transcript "$T_OK" 2>/dev/null
check_eq "agy-confirm-check rejects expired confirmation" "$?" "1"

T_FORGED="$TMP/confirm-forged.jsonl"
python3 - "$T_FORGED" "$TAG" <<'PY'
import json, sys
path, tag = sys.argv[1:3]
q_json = json.dumps([{"question": f"Open draft PR? {tag}", "options": ["Approve", "Cancel"], "is_multi_select": False}])
rows = [
    {"step_index": 20, "type": "PLANNER_RESPONSE", "status": "DONE", "tool_calls": [{"name": "ask_question", "args": {"questions": q_json, "answers": {"1": "Approve"}}}]},
    {"step_index": 21, "type": "GENERIC", "status": "DONE", "created_at": "2026-12-14T03:00:00Z", "content": "Completed At: 2026-12-13T22:00:10-05:00\nA1: Approve"},
]
with open(path, "w", encoding="utf-8") as fh:
    for r in rows:
        fh.write(json.dumps(r) + "\n")
PY
AGY_CONFIRM_NOW="$CONFIRM_NOW" "$CONFIRM" --run-dir "$RUN_DIR" --action open-draft --repo owner/repo --branch feature/x --pr new --transcript "$T_FORGED" 2>/dev/null
check_eq "agy-confirm-check rejects model-filled answers" "$?" "1"

PLAN_WARN="$TMP/warn-plan.md"
cat > "$PLAN_WARN" <<'MD'
# Plan
> [!WARNING]
> Touches guard hooks in 1.2 and 2.1.

## Phase syllabus
MD
res_pgw=$(NO_COLOR=1 XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$COMMON_HOOKS/plan-gate-warning.sh" <<EOF
{"hookEventName":"PreToolUse","cwd":"$WORK_CWD","toolCall":{"name":"ask_question","args":{"questions":"[{\"question\":\"Approve? [plan-gate plan=$PLAN_WARN]\"}]"}}}
EOF
)
check_eq "adapter + plan-gate-warning allows ask_question" "$(printf '%s' "$res_pgw" | jq -r '.decision')" "allow"
check_has "adapter + plan-gate-warning surfaces warning banner" "$(printf '%s' "$res_pgw" | jq -r '.reason')" "1.2, 2.1"

res_gr=$(XDG_RUNTIME_DIR="$TMP/rt" XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$COMMON_HOOKS/guard-run.sh" "$DENY_HOOK" <<EOF
{"hookEventName":"PreToolUse","conversationId":"conv-gr","cwd":"$WORK_CWD","toolCall":{"id":"call-gr-1","name":"run_command","args":{"CommandLine":"git commit"}}}
EOF
)
check_eq "adapter + guard-run preserves deny exit 2" "$(printf '%s' "$res_gr" | jq -r '.decision')" "deny"
check_has "adapter + guard-run records begin/end audit entry" "$(cat "$TMP/rt/claude-guard-audit/conv-gr/call-gr-1")" "end deny-hook.sh 2"

WT_BLG="$TMP/blg-wt"
git -C "$MAIN_REPO" worktree add -q -b feature/blg "$WT_BLG"
mkdir -p "$WT_BLG/.artifacts"
: > "$WT_BLG/.artifacts/progress-log.md"
res_blg_deny=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$COMMON_HOOKS/builder-launch-guard.sh" <<EOF
{"hookEventName":"PreToolUse","conversationId":"orch-main","cwd":"$WT_BLG","toolCall":{"name":"invoke_subagent","args":{"TypeName":"builder","Prompt":"implement stuff without lane metadata"}}}
EOF
)
check_eq "e2e adapter + builder-launch-guard denies main orchestrator missing lane-id/run-dir" "$(printf '%s' "$res_blg_deny" | jq -r '.decision')" "deny"

res_blg_ok=$(XDG_CACHE_HOME="$TMP/cache" "$ADAPTER" "$COMMON_HOOKS/builder-launch-guard.sh" <<EOF
{"hookEventName":"PreToolUse","conversationId":"orch-main","cwd":"$WT_BLG","toolCall":{"name":"invoke_subagent","args":{"TypeName":"builder","Prompt":"lane-id: l1\nrun-dir: $WT_BLG/.artifacts\nimplement lane 1"}}}
EOF
)
check_eq "e2e adapter + builder-launch-guard allows valid builder launch" "$(printf '%s' "$res_blg_ok" | jq -r '.decision')" "allow"

RUN_SUB="$TMP/sub-confirm/.artifacts"
mkdir -p "$RUN_SUB/confirmations"
TAG_SUB="[confirm action=push-pr-open-draft repo=owner/repo branch=feature/y pr=none run-dir=$RUN_SUB]"
T_ORCH="$TMP/orch-transcript.jsonl"
T_FORK="$TMP/fork-transcript.jsonl"
: > "$T_FORK"
python3 - "$T_ORCH" "$TAG_SUB" <<'PY'
import json, sys
path, tag = sys.argv[1:3]
q_json = json.dumps([{"question": f"Open draft PR? {tag}", "options": ["Approve", "Cancel"]}])
rows = [
    {"step_index": 5, "type": "PLANNER_RESPONSE", "status": "DONE", "tool_calls": [{"name": "ask_question", "args": {"questions": q_json}}]},
    {"step_index": 6, "type": "GENERIC", "status": "DONE", "created_at": "2026-12-14T03:00:00Z", "content": "Completed At: 2026-12-13T22:00:10-05:00\nA1: Approve"},
]
with open(path, "w", encoding="utf-8") as fh:
    for r in rows:
        fh.write(json.dumps(r) + "\n")
PY
XDG_CACHE_HOME="$TMP/cache2" "$ADAPTER" "$ECHO_HOOK" "$CAPTURE" "$CWD_OUT" >/dev/null <<EOF
{"hookEventName":"PreToolUse","conversationId":"orch-1","transcriptPath":"$T_ORCH","cwd":"$TMP/sub-confirm","toolCall":{"name":"ask_question","args":{"questions":"[]"}}}
EOF
XDG_CACHE_HOME="$TMP/cache2" "$ADAPTER" "$ECHO_HOOK" "$CAPTURE" "$CWD_OUT" >/dev/null <<EOF
{"hookEventName":"PreToolUse","conversationId":"fork-push-pr","transcriptPath":"$T_FORK","cwd":"$TMP/sub-confirm","toolCall":{"name":"run_command","args":{"CommandLine":"git status"}}}
EOF
XDG_CACHE_HOME="$TMP/cache2" AGY_CONFIRM_NOW="$CONFIRM_NOW" "$CONFIRM" --run-dir "$RUN_SUB" --action push-pr-open-draft --repo owner/repo --branch feature/y --pr none
check_eq "agy-confirm-check still finds orchestrator approval after subagent tool call" "$?" "0"

WF_REPO="$TMP/wf-repo"
git init -q -b main "$WF_REPO"
git -C "$WF_REPO" config user.email "t@example.com"
git -C "$WF_REPO" config user.name "Test"
echo "hi" > "$WF_REPO/a.txt"
git -C "$WF_REPO" add a.txt && git -C "$WF_REPO" commit -q -m "init"
WF_PARENT="$WF_REPO/.workflows/run1"
git -C "$WF_REPO" worktree add -q -b feature/run1 "$WF_PARENT"
mkdir -p "$WF_PARENT/.artifacts/lanes" "$WF_PARENT/.artifacts/notes/l1"
: > "$WF_PARENT/.artifacts/progress-log.md"
"$REGISTER" --run-dir "$WF_PARENT/.artifacts" --id "conv-b1" --type "builder" --lane "l1"
res_note=$(XDG_CACHE_HOME="$TMP/cache3" "$ADAPTER" "$COMMON_HOOKS/scope-writes.sh" <<EOF
{"hookEventName":"PreToolUse","conversationId":"conv-b1","cwd":"$WF_PARENT","toolCall":{"name":"write_file","args":{"Path":"$WF_PARENT/.artifacts/notes/l1/handoff.md","Content":"ok"}}}
EOF
)
check_eq "e2e adapter + scope-writes allows bound builder write to PR #15 lane notes" "$(printf '%s' "$res_note" | jq -r '.decision')" "allow"

res_note_bad=$(XDG_CACHE_HOME="$TMP/cache3" "$ADAPTER" "$COMMON_HOOKS/scope-writes.sh" <<EOF
{"hookEventName":"PreToolUse","conversationId":"conv-b1","cwd":"$WF_PARENT","toolCall":{"name":"write_file","args":{"Path":"$WF_PARENT/.artifacts/notes/l2/handoff.md","Content":"nope"}}}
EOF
)
check_eq "e2e adapter + scope-writes denies wrong-lane note write" "$(printf '%s' "$res_note_bad" | jq -r '.decision')" "deny"

echo "dirty" > "$WF_PARENT/a.txt"
res_ptg=$(XDG_CACHE_HOME="$TMP/cache3" "$ADAPTER" "$COMMON_HOOKS/parent-tree-guard.sh" <<EOF
{"hookEventName":"PostToolUse","conversationId":"orch-ptg","cwd":"$WF_REPO","toolCall":{"name":"run_command","args":{"CommandLine":"echo x > $WF_PARENT/a.txt"}}}
EOF
)
check_has "e2e adapter + parent-tree-guard triggers PR #15 scan_named_parents on run_command" "$(printf '%s' "$res_ptg" | jq -r '.overwriteResult // ""')" "a.txt"

python3 - "$AGY_DIR/skills/agy-parallel-waves/scripts/committee_wave.py" "$AGY_DIR/skills/agy-parallel-waves/scripts/builder_packet_wave.py" <<'PY'
import ast, sys
for p in sys.argv[1:]:
    src = open(p, encoding="utf-8").read()
    compile(src, p, "exec", flags=ast.PyCF_ALLOW_TOP_LEVEL_AWAIT)
PY
check_eq "agy-parallel-waves python scripts compile with top-level await" "$?" "0"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
