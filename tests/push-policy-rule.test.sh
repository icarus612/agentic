#!/usr/bin/env bash
# Contract test: push-policy rule is base-branch-resolved, not hard-coded to dev.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RULE="$REPO_ROOT/agent-agnostic/rules/push-policy.md"
CONTROL="$REPO_ROOT/agent-agnostic/rules/verify-dont-assume.md"

PASS=0; FAIL=0

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

fm() { awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$1"; }
body() { awk 'NR==1 && $0=="---"{f=1;next} f&&$0=="---"{f=0;next} !f{print}' "$1"; }

echo "push-policy rule contract"

fm "$CONTROL" | grep -qx 'domain: universal' \
  && ok "control: frontmatter grep hits a known file" \
  || bad "control: frontmatter grep hits a known file" "grep is broken"
printf 'push to dev now\n' | grep -qiw 'dev' \
  && ok "control: word grep for dev hits a known string" \
  || bad "control: word grep for dev hits a known string"
printf 'the universal integration branch\n' | grep -qi 'universal integration branch' \
  && ok "control: phrase grep hits a known string" \
  || bad "control: phrase grep hits a known string"

if [ ! -f "$RULE" ]; then
  bad "rule file exists" "missing: $RULE"
else
  ok "rule file exists"
  front=$(fm "$RULE")
  text=$(body "$RULE")
  all=$(cat "$RULE")

  printf '%s\n' "$front" | grep -qx 'name: push-policy' && ok "name: push-policy" || bad "name: push-policy" "$front"
  printf '%s\n' "$front" | grep -qx 'domain: universal' && ok "domain: universal" || bad "domain: universal" "$front"
  desc=$(printf '%s\n' "$front" | awk '/^description:/{f=1} f&&/^[a-z-]+:/&&!/^description:/{exit} f{print}')
  printf '%s\n' "$desc" | grep -qi 'integration branch' && printf '%s\n' "$desc" | grep -q 'CLAUDE_BASE_BRANCH' \
    && ok "description names integration branch resolved via CLAUDE_BASE_BRANCH" \
    || bad "description names integration branch resolved via CLAUDE_BASE_BRANCH" "$desc"

  printf '%s\n' "$text" | grep -q 'CLAUDE_BASE_BRANCH' && ok "body names CLAUDE_BASE_BRANCH" || bad "body names CLAUDE_BASE_BRANCH"
  printf '%s\n' "$text" | grep -qi 'integration branch' && ok "body names the integration branch" || bad "body names the integration branch"
  printf '%s\n' "$all" | grep -qi 'universal integration branch' \
    && bad "phrase 'universal integration branch' absent" "$(printf '%s\n' "$all" | grep -ni 'universal integration branch')" \
    || ok "phrase 'universal integration branch' absent"

  printf '%s\n' "$text" | grep -qi 'squash' && ok "keeps squash" || bad "keeps squash"
  printf '%s\n' "$text" | grep -qiE 'never (commit|write)|no direct commit' && ok "keeps never-commit-on-integration-branch" || bad "keeps never-commit-on-integration-branch"
  printf '%s\n' "$text" | grep -q 'push-pr' && printf '%s\n' "$text" | grep -qi 'sole publisher' \
    && ok "keeps push-pr sole publisher" || bad "keeps push-pr sole publisher"
  printf '%s\n' "$text" | grep -qi 'force-push' && printf '%s\n' "$text" | grep -qiE 'forbidden|never' \
    && ok "keeps force-push forbidden" || bad "keeps force-push forbidden"
  printf '%s\n' "$text" | grep -qiE 'builder.*never push|never push.*builder' \
    && ok "keeps builders never push" || bad "keeps builders never push"

  printf '%s\n' "$text" | grep -q 'branch-squash-guard' && ok "names branch-squash-guard enforcement" || bad "names branch-squash-guard enforcement"
  printf '%s\n' "$text" | grep -qE '<type>/<name>' && ok "names <type>/<name> branch route" || bad "names <type>/<name> branch route"

  mergebullet=$(printf '%s\n' "$text" | grep -iE 'merge commit' | head -1)
  [ -n "$mergebullet" ] && ok "merge-commit clause present" || bad "merge-commit clause present"
  if [ -n "$mergebullet" ]; then
    printf '%s\n' "$mergebullet" | grep -qi 'main' && printf '%s\n' "$mergebullet" | grep -qiE 'not .*main|separate|only when|only if|unless|differs|other than' \
      && ok "merge-commit clause is conditional on resolved base not main / separate main" \
      || bad "merge-commit clause is conditional on resolved base not main / separate main" "$mergebullet"
    printf '%s\n' "$mergebullet" | grep -qi 'CLAUDE_BASE_BRANCH\|resolved' \
      && ok "merge-commit clause refers to resolved base" || bad "merge-commit clause refers to resolved base" "$mergebullet"
  fi

  nopush=$(printf '%s\n' "$text" | grep -iE 'directly' | grep -iE 'push' | head -1)
  [ -n "$nopush" ] && ok "no-direct-push clause present" || bad "no-direct-push clause present"
  if [ -n "$nopush" ]; then
    printf '%s\n' "$nopush" | grep -qw 'main' && printf '%s\n' "$nopush" | grep -qw 'dev' \
      && ok "no-direct-push clause names main and dev" || bad "no-direct-push clause names main and dev" "$nopush"
    printf '%s\n' "$nopush" | grep -qiE 'resolved|CLAUDE_BASE_BRANCH|base' \
      && ok "no-direct-push clause covers the resolved base" || bad "no-direct-push clause covers the resolved base" "$nopush"
    printf '%s\n' "$nopush" | grep -qiE 'PR|pull request' \
      && ok "no-direct-push clause routes through PR" || bad "no-direct-push clause routes through PR" "$nopush"
  fi

  devlines=$(printf '%s\n' "$all" | grep -nwi 'dev')
  [ -n "$devlines" ] && ok "control: dev word grep hits in the rule (dev bullets exist)" || bad "control: dev word grep hits in the rule" "no dev mention at all; expected conditional and no-direct-push bullets"
  stray=""
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    printf '%s\n' "$line" | grep -qwi 'dev' || continue
    if printf '%s\n' "$line" | grep -qiE 'merge commit' || { [ "$line" = "$nopush" ]; }; then
      continue
    fi
    stray="$stray
$line"
  done < <(printf '%s\n' "$all")
  [ -z "$stray" ] && ok "dev appears only in the merge-commit and no-direct-push bullets" \
    || bad "dev appears only in the merge-commit and no-direct-push bullets" "$stray"

  printf '%s\n' "$front" | grep -qwi 'dev' \
    && bad "frontmatter does not mention dev" "$(printf '%s\n' "$front" | grep -nwi dev)" \
    || ok "frontmatter does not mention dev"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
