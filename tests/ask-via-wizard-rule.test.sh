#!/usr/bin/env bash
# Contract test: ask-via-wizard rule and its sync into a home.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RULE="$REPO_ROOT/agent-agnostic/rules/ask-via-wizard.md"
CONTROL="$REPO_ROOT/agent-agnostic/rules/verify-dont-assume.md"
CLAUDE_RT="$REPO_ROOT/agent-specific/claude/rules/claude-runtime.md"

PASS=0; FAIL=0
SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

fm() { awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$1"; }

echo "ask-via-wizard rule contract"

fm "$CONTROL" | grep -qx 'domain: universal' \
  && ok "control: frontmatter grep hits verify-dont-assume.md" \
  || bad "control: frontmatter grep hits verify-dont-assume.md" "grep is broken"
printf 'see agent-agnostic/x and agent-specific/y\n' | grep -qE 'agent-agnostic/|agent-specific/' \
  && ok "control: path grep hits a known string" \
  || bad "control: path grep hits a known string"

if [ ! -f "$RULE" ]; then
  bad "rule file exists" "missing: $RULE"
else
  ok "rule file exists"
  head -1 "$RULE" | grep -qx -- '---' && ok "starts with frontmatter fence" || bad "starts with frontmatter fence"
  front=$(fm "$RULE")
  printf '%s\n' "$front" | grep -qx 'name: ask-via-wizard' && ok "name: ask-via-wizard" || bad "name: ask-via-wizard" "$front"
  printf '%s\n' "$front" | grep -qx 'domain: universal' && ok "domain: universal" || bad "domain: universal" "$front"
  printf '%s\n' "$front" | grep -qE '^description:[[:space:]]*[^[:space:]>|]' \
    && ok "description non-empty" \
    || { printf '%s\n' "$front" | grep -qE '^description:[[:space:]]*[>|]' && printf '%s\n' "$front" | grep -A1 '^description:' | tail -1 | grep -q '[^[:space:]]' \
         && ok "description non-empty (block)" || bad "description non-empty" "$front"; }

  grep -qi 'question wizard' "$RULE" && ok "names the question wizard" || bad "names the question wizard"
  grep -q 'AskUserQuestion' "$CLAUDE_RT" 2>/dev/null && ok "claude-runtime.md names AskUserQuestion" || bad "claude-runtime.md names AskUserQuestion"
  grep -qiE 'equivalent' "$RULE" && grep -qiE 'structured' "$RULE" \
    && ok "names fallback to harness-equivalent structured-question tool" \
    || bad "names fallback to harness-equivalent structured-question tool" "need 'equivalent' and 'structured'"

  grep -qE 'agent-agnostic/|agent-specific/' "$RULE" \
    && bad "no agent-agnostic/ or agent-specific/ paths" "$(grep -nE 'agent-agnostic/|agent-specific/' "$RULE")" \
    || ok "no agent-agnostic/ or agent-specific/ paths"
fi

copy="$SANDBOX/repo"; home="$SANDBOX/home"
REAL_HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
[ -n "$REAL_HOME" ] || { echo "ABORT: cannot tell the real home" >&2; exit 99; }
export HOME="$SANDBOX/user-home" XDG_CONFIG_HOME="$SANDBOX/user-home/.config" PYTHONDONTWRITEBYTECODE=1
for p in "$HOME" "$home"; do
  case "$(readlink -m "$p")" in "$(readlink -m "$REAL_HOME")"|"$(readlink -m "$REAL_HOME")/.claude"|"$(readlink -m "$REAL_HOME")/.claude/"*)
    echo "ABORT: real home: $p" >&2; exit 99 ;; esac
done
mkdir -p "$HOME" "$home"
git -c init.defaultBranch=main init -q --bare "$SANDBOX/origin.git"
git clone -q "$SANDBOX/origin.git" "$copy" 2>/dev/null
git -C "$copy" symbolic-ref HEAD refs/heads/main
( cd "$REPO_ROOT" && tar --exclude=./.git --exclude=./.workflows --exclude=./node_modules --exclude=__pycache__ -cf - . ) | ( cd "$copy" && tar -xf - )
git -C "$copy" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
git -C "$copy" -c user.email=t@t -c user.name=t commit -qm init >/dev/null 2>&1
git -C "$copy" push -q origin main >/dev/null 2>&1

out=$( cd "$copy" && bash agent-agnostic/hooks/sync-install.sh --claude --home "$home" --full 2>&1 ); rc=$?
[ "$rc" -eq 0 ] && ok "full sync exits 0" || bad "full sync exits 0" "rc=$rc: $out"

if [ -f "$home/rules/ask-via-wizard.md" ] && [ -f "$RULE" ] && cmp -s "$RULE" "$home/rules/ask-via-wizard.md"; then
  ok "synced rules/ask-via-wizard.md is byte-identical to source"
else
  bad "synced rules/ask-via-wizard.md is byte-identical to source" "$(ls "$home/rules" 2>&1 | head -20)"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
