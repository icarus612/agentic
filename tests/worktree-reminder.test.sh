#!/usr/bin/env bash
# Contract test: worktree-reminder SessionStart hook.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$REPO_ROOT/agent-agnostic/hooks/worktree-reminder.sh"

PASS=0; FAIL=0
SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

mkrepo() {
  local dir=$1 base=$2 extra=${3:-}
  mkdir -p "$dir/.claude"
  git -C "$dir" init -q -b main
  git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
  [ -n "$extra" ] && git -C "$dir" branch "$extra"
  if [ -n "$base" ]; then
    printf '{"env":{"CLAUDE_BASE_BRANCH":"%s"}}\n' "$base" > "$dir/.claude/settings.json"
  fi
}

EMPTY_HOME=$(mktemp -d)
trap 'rm -rf "$SANDBOX" "$EMPTY_HOME"' EXIT

run_hook() {
  local dir=$1 payload=$2
  ( cd "$dir" && printf '%s' "$payload" \
    | env -u CLAUDE_BASE_BRANCH -u CLAUDE_PROJECT_DIR HOME="$EMPTY_HOME" bash "$HOOK" 2>/dev/null )
}

ctx() { python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])'; }

echo "worktree-reminder hook contract"

if [ ! -f "$HOOK" ]; then
  bad "hook exists" "missing: $HOOK"
  printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
  exit 1
fi

printf '{"a":"b"}' | python3 -c 'import json,sys; json.load(sys.stdin)' \
  && ok "control: json parse check accepts valid json" \
  || bad "control: json parse check accepts valid json"
if printf 'not json' | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null; then
  bad "control: json parse check rejects invalid json"
else
  ok "control: json parse check rejects invalid json"
fi

A="$SANDBOX/a"; mkrepo "$A" main
B="$SANDBOX/b"; mkrepo "$B" develop develop
C="$SANDBOX/c"; mkrepo "$C" ""
N="$SANDBOX/nogit"; mkdir -p "$N"

out_a=$(run_hook "$A" '{"source":"startup"}'); rc=$?
[ "$rc" -eq 0 ] && ok "startup in git repo exits 0" || bad "startup in git repo exits 0" "rc=$rc"
[ -n "$out_a" ] && ok "positive control: startup prints output" || bad "positive control: startup prints output"

if printf '%s' "$out_a" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null; then
  ok "output parses as JSON"
  event=$(printf '%s' "$out_a" | python3 -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["hookEventName"])')
  [ "$event" = "SessionStart" ] && ok "hookEventName is SessionStart" || bad "hookEventName is SessionStart" "$event"
  text_a=$(printf '%s' "$out_a" | ctx)
else
  bad "output parses as JSON" "$out_a"
  text_a=""
fi

printf '%s' "$text_a" | grep -q 'main' && ok "main fixture: context names main" || bad "main fixture: context names main" "$text_a"
printf '%s' "$text_a" | grep -qF '`dev`' && bad "main fixture: no hard-coded \`dev\`" "$text_a" || ok "main fixture: no hard-coded \`dev\`"
printf '%s' "$text_a" | grep -qi 'universal integration branch' \
  && bad "main fixture: no 'universal integration branch'" "$text_a" \
  || ok "main fixture: no 'universal integration branch'"
printf '%s' "$text_a" | grep -qi 'never push' && ok "context contains 'never push'" || bad "context contains 'never push'" "$text_a"
printf '%s' "$text_a" | grep -qi 'directly' && ok "context contains 'directly'" || bad "context contains 'directly'" "$text_a"
printf '%s' "$text_a" | grep -qi 'squash' && ok "context mentions squash-merge" || bad "context mentions squash-merge" "$text_a"
printf '%s' "$text_a" | grep -q 'push-pr' && ok "context mentions push-pr" || bad "context mentions push-pr" "$text_a"

out_b=$(run_hook "$B" '{"source":"startup"}')
text_b=$(printf '%s' "$out_b" | ctx 2>/dev/null)
printf '%s' "$text_b" | grep -q 'develop' && ok "develop fixture: context names develop" || bad "develop fixture: context names develop" "$text_b"
printf '%s' "$text_b" | grep -qF '`dev`' && bad "develop fixture: no hard-coded \`dev\`" "$text_b" || ok "develop fixture: no hard-coded \`dev\`"

out_c=$(run_hook "$C" '{"source":"startup"}')
text_c=$(printf '%s' "$out_c" | ctx 2>/dev/null)
printf '%s' "$text_c" | grep -q 'main' && ok "no settings, main exists: context names main" || bad "no settings, main exists: context names main" "$text_c"
printf '%s' "$text_c" | grep -qF '`dev`' && bad "no settings: no hard-coded \`dev\`" "$text_c" || ok "no settings: no hard-coded \`dev\`"

out_r=$(run_hook "$A" '{"source":"resume"}'); rc=$?
[ -z "$out_r" ] && ok "source=resume prints nothing" || bad "source=resume prints nothing" "$out_r"
[ "$rc" -eq 0 ] && ok "source=resume exits 0" || bad "source=resume exits 0" "rc=$rc"

out_n=$(run_hook "$N" '{"source":"startup"}'); rc=$?
[ -z "$out_n" ] && ok "not in a git repo prints nothing" || bad "not in a git repo prints nothing" "$out_n"
[ "$rc" -eq 0 ] && ok "not in a git repo exits 0" || bad "not in a git repo exits 0" "rc=$rc"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
