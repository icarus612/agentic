#!/usr/bin/env bash
# Contract test for sync-install.sh: hand-over from an outdated copy, gap filling,
# and surviving a self-replace. Every fixture is a throwaway mktemp -d.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/sync-install.sh"
RAN="REPO-COPY-RAN"

PASS=0; FAIL=0; SCRATCH=()
cleanup() { local d; for d in "${SCRATCH[@]:-}"; do [ -n "$d" ] && rm -rf "$d"; done; }
trap cleanup EXIT

ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1" "missing '$3' in: $2" ;; esac; }
lacks(){ case "$2" in *"$3"*) bad "$1" "unexpected '$3' in: $2" ;; *) ok "$1" ;; esac; }

tmpdir() { local d; d=$(mktemp -d); SCRATCH+=("$d"); echo "$d"; }
git_() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }

OLD="$(tmpdir)/sync-install.sh"
cp "$SCRIPT" "$OLD"
NEW_SRC="$(tmpdir)/sync-install.sh"
sed "/^set -uo pipefail/a echo $RAN >&2" "$SCRIPT" > "$NEW_SRC"

make_repo() {
  local d; d=$(tmpdir)
  mkdir -p "$d/agent-agnostic/hooks" "$d/agent-agnostic/rules" "$d/agent-agnostic/skills/s1" "$d/agent-agnostic/skills/s2" \
           "$d/agent-specific/antigravity/rules"
  cp "$NEW_SRC" "$d/agent-agnostic/hooks/sync-install.sh"
  chmod +x "$d/agent-agnostic/hooks/sync-install.sh"
  echo a > "$d/agent-agnostic/rules/a.md"
  echo s > "$d/agent-agnostic/skills/s1/SKILL.md"
  echo s > "$d/agent-agnostic/skills/s2/SKILL.md"
  echo g > "$d/agent-specific/antigravity/rules/g.md"
  git -C "$d" -c init.defaultBranch=main init -q
  git_ "$d" add -A >/dev/null
  git_ "$d" commit -qm one >/dev/null
  echo b > "$d/agent-agnostic/rules/b.md"
  echo extra > "$d/agent-agnostic/skills/s1/extra.sh"
  git_ "$d" add -A >/dev/null
  git_ "$d" commit -qm two >/dev/null
  echo "$d"
}

run() { # <repo> <script> args... ; sets OUT ERR RC
  local repo="$1" script="$2"; shift 2
  local e; e=$(mktemp); SCRATCH+=("$e")
  OUT=$(cd "$repo" && HOME="$HOME_PIN" bash "$script" "$@" 2>"$e"); RC=$?
  ERR=$(cat "$e")
}

HOME_PIN=$(tmpdir)

echo "== --check path (session start)"
R=$(make_repo)
H1=$(tmpdir); H2=$(tmpdir)
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --check --no-caveman --home "$H1"; o1="$OUT"; r1=$RC
run "$R" "$OLD" --check --no-caveman --home "$H2"; o2="$OUT"; r2=$RC; e2="$ERR"
check "old copy --check: same exit code as repo copy" "$r2" "$r1"
check "old copy --check: same report as repo copy" "$o2" "$o1"
has "old copy --check: handed over" "$e2" "$RAN"
check "--check wrote nothing to the home" "$(find "$H2" -type f | wc -l | tr -d ' ')" "0"

echo "== feature branch"
RF=$(make_repo); git_ "$RF" checkout -qb feature/x
run "$RF" "$OLD" --check --no-caveman --home "$(tmpdir)"
check "feature branch: exit 1" "$RC" "1"
has "feature branch: today's message" "$ERR" "on branch 'feature/x' — sync only from main"
lacks "feature branch: no hand-over" "$ERR" "$RAN"

echo "== dirty or marked"
RD=$(make_repo); echo "# local edit" >> "$RD/agent-agnostic/hooks/sync-install.sh"
run "$RD" "$OLD" --check --no-caveman --home "$(tmpdir)"
lacks "uncommitted edit to repo copy: no hand-over" "$ERR" "$RAN"
RU=$(make_repo); git_ "$RU" rm -q --cached agent-agnostic/hooks/sync-install.sh
run "$RU" "$OLD" --check --no-caveman --home "$(tmpdir)"
lacks "untracked repo copy: no hand-over" "$ERR" "$RAN"
RM=$(make_repo)
OUT=$(cd "$RM" && SYNC_INSTALL_HANDED_OVER=1 HOME="$HOME_PIN" bash "$OLD" --check --no-caveman --home "$(tmpdir)" 2>&1 >/dev/null)
lacks "marker set: no hand-over" "$OUT" "$RAN"
run "$RM" "$RM/agent-agnostic/hooks/sync-install.sh" --check --no-caveman --home "$(tmpdir)"
check "repo copy run directly: runs once" "$(printf '%s\n' "$ERR" | grep -c "$RAN")" "1"
run "$RM" "$OLD" --check --no-caveman --home "$(tmpdir)"
check "hand-over runs the repo copy once" "$(printf '%s\n' "$ERR" | grep -c "$RAN")" "1"

echo "== range mode: old copy gives the same install"
for t in --claude --agy; do
  R=$(make_repo); base=$(git -C "$R" rev-parse HEAD~1); ha=$(tmpdir); hb=$(tmpdir)
  run "$R" "$R/agent-agnostic/hooks/sync-install.sh" "$base..HEAD" "$t" --no-caveman --home "$ha"
  run "$R" "$OLD" "$base..HEAD" "$t" --no-caveman --home "$hb"
  check "$t: exit 0" "$RC" "0"
  check "$t: same install tree" "$(diff -r "$ha" "$hb" >/dev/null && echo same)" "same"
done

echo "== fill gaps"
R=$(make_repo); H=$(tmpdir); mkdir -p "$H/rules"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --claude --no-caveman --home "$H"
rm "$H/rules/a.md" "$H/skills/s2/SKILL.md"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
has "missing rule restored" "$OUT" "RESTORED (claude): rules/a.md"
has "missing file inside a skill restores the skill" "$OUT" "RESTORED (claude): skills/s2"
check "restored rule content" "$(cat "$H/rules/a.md")" "a"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
lacks "clean install: no RESTORED" "$OUT" "RESTORED"

echo "== deletions in range"
R=$(make_repo); H=$(tmpdir)
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --claude --no-caveman --home "$H"
git_ "$R" rm -q agent-agnostic/rules/a.md; git_ "$R" commit -qm del >/dev/null
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
has "deleted source reported" "$OUT" "DELETED (claude): rules/a.md"
check "deleted file gone from install" "$([ -e "$H/rules/a.md" ] && echo present || echo gone)" "gone"

echo "== self-replace"
R=$(make_repo); H=$(tmpdir); mkdir -p "$H/hooks"
cp "$OLD" "$H/hooks/sync-install.sh"
run "$R" "$H/hooks/sync-install.sh" --claude --no-caveman --home "$H"
check "installed old copy replaces itself: exit 0" "$RC" "0"
check "installed copy now equals repo copy" "$(cmp -s "$H/hooks/sync-install.sh" "$R/agent-agnostic/hooks/sync-install.sh" && echo same)" "same"
R=$(make_repo); H=$(tmpdir); mkdir -p "$H/hooks"
cp "$OLD" "$H/hooks/sync-install.sh"
OUT=$(cd "$R" && SYNC_INSTALL_HANDED_OVER=1 HOME="$HOME_PIN" bash "$H/hooks/sync-install.sh" --claude --no-caveman --home "$H" 2>&1); RC=$?
check "no hand-over, replacing itself: exit 0" "$RC" "0"
lacks "no hand-over, replacing itself: no shell errors" "$OUT" "syntax error"
check "no hand-over: installed copy replaced" "$(cmp -s "$H/hooks/sync-install.sh" "$R/agent-agnostic/hooks/sync-install.sh" && echo same)" "same"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
