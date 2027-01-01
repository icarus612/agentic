#!/usr/bin/env bash
# Contract test for sync-install.sh hand-over, gap filling and self-replace.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/sync-install.sh"
RAN="REPO-COPY-RAN"

REAL_HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
[ -n "$REAL_HOME" ] || { echo "ABORT: cannot tell the real home" >&2; exit 99; }
REAL_HOME=$(readlink -m "$REAL_HOME")
guard() {
  local p r
  for p in "$@"; do
    r=$(readlink -m "$p")
    case "$r" in "$REAL_HOME"|"$REAL_HOME/.claude"|"$REAL_HOME/.claude/"*) echo "ABORT: real home: $p" >&2; exit 99 ;; esac
  done
}
guard_homes() { local prev="" a; for a in "$@"; do [ "$prev" = --home ] && guard "$a"; prev="$a"; done; }

TOP=$(mktemp -d) || exit 99
export TMPDIR="$TOP" HOME="$TOP/home" XDG_CONFIG_HOME="$TOP/home/.config" PYTHONDONTWRITEBYTECODE=1
guard "$TOP" "$HOME"
mkdir -p "$HOME"

PASS=0; FAIL=0; SCRATCH=("$TOP")
cleanup() { local d; for d in "${SCRATCH[@]:-}"; do [ -n "$d" ] && rm -rf "$d"; done; }
trap cleanup EXIT

ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1" "missing '$3' in: $2" ;; esac; }
lacks(){ case "$2" in *"$3"*) bad "$1" "unexpected '$3' in: $2" ;; *) ok "$1" ;; esac; }

tmpdir() { local d; d=$(mktemp -d); SCRATCH+=("$d"); echo "$d"; }
git_() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }

clone_new() { # <dir> ; <dir>/repo is an empty clone of the bare <dir>/origin.git
  git -c init.defaultBranch=main init -q --bare "$1/origin.git"
  git clone -q "$1/origin.git" "$1/repo" 2>/dev/null
  git -C "$1/repo" symbolic-ref HEAD refs/heads/main
}
push_() { git_ "$1" push -q origin main 2>/dev/null; }
add_lock() {
  mkdir -p "$1/agent-specific/claude/hooks"
  cp "$REPO_ROOT/agent-specific/claude/hooks/install-lock.py" "$1/agent-specific/claude/hooks/install-lock.py"
  chmod +x "$1/agent-specific/claude/hooks/install-lock.py"
}

OLD="$(tmpdir)/sync-install.sh"
cp "$SCRIPT" "$OLD"
NEW_SRC="$(tmpdir)/sync-install.sh"
sed "/^set -uo pipefail/a echo $RAN >&2" "$SCRIPT" > "$NEW_SRC"

make_repo() {
  local d; d=$(tmpdir); clone_new "$d"; d="$d/repo"
  add_lock "$d"
  mkdir -p "$d/agent-agnostic/hooks" "$d/agent-agnostic/rules" "$d/agent-agnostic/skills/s1" "$d/agent-agnostic/skills/s2" \
           "$d/agent-specific/antigravity/rules"
  cp "$NEW_SRC" "$d/agent-agnostic/hooks/sync-install.sh"
  chmod +x "$d/agent-agnostic/hooks/sync-install.sh"
  echo a > "$d/agent-agnostic/rules/a.md"
  echo s > "$d/agent-agnostic/skills/s1/SKILL.md"
  echo s > "$d/agent-agnostic/skills/s2/SKILL.md"
  echo g > "$d/agent-specific/antigravity/rules/g.md"
  git_ "$d" add -A >/dev/null
  git_ "$d" commit -qm one >/dev/null
  echo b > "$d/agent-agnostic/rules/b.md"
  echo extra > "$d/agent-agnostic/skills/s1/extra.sh"
  git_ "$d" add -A >/dev/null
  git_ "$d" commit -qm two >/dev/null
  push_ "$d"
  echo "$d"
}

run() { # <repo> <script> args... ; sets OUT ERR RC
  local repo="$1" script="$2"; shift 2
  local e; e=$(mktemp); SCRATCH+=("$e")
  guard "$HOME_PIN"; guard_homes "$@"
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
rm -rf "$H/install-lock"
rm "$H/rules/a.md" "$H/skills/s2/SKILL.md"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
has "missing rule restored" "$OUT" "RESTORED (claude): rules/a.md"
has "missing file inside a skill restores the skill" "$OUT" "RESTORED (claude): skills/s2"
check "restored rule content" "$(cat "$H/rules/a.md")" "a"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
lacks "clean install: no RESTORED" "$OUT" "RESTORED"

echo "== fill gaps with the lock"
R=$(make_repo); H=$(tmpdir)
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --claude --no-caveman --home "$H"
rm "$H/rules/a.md" "$H/skills/s2/SKILL.md"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
check "locked install: exit 0" "$RC" "0"
check "locked install: missing rule is back" "$(cat "$H/rules/a.md" 2>/dev/null)" "a"
check "locked install: missing skill file is back" "$(cat "$H/skills/s2/SKILL.md" 2>/dev/null)" "s"

echo "== deletions in range"
R=$(make_repo); H=$(tmpdir)
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --claude --no-caveman --home "$H"
git_ "$R" rm -q agent-agnostic/rules/a.md; git_ "$R" commit -qm del >/dev/null; push_ "$R"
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

echo "== five hooks move into agent-specific/claude/hooks"
MOVED="claude-install-drift.sh confirm-check.sh confirm-record.sh lane-bind-on-launch.sh prose-question-guard.sh"
make_move_repo() {
  local d f; d=$(tmpdir); clone_new "$d"; d="$d/repo"
  add_lock "$d"
  mkdir -p "$d/agent-agnostic/hooks" "$d/agent-agnostic/rules" "$d/agent-specific/claude/hooks"
  cp "$NEW_SRC" "$d/agent-agnostic/hooks/sync-install.sh"
  chmod +x "$d/agent-agnostic/hooks/sync-install.sh"
  echo a > "$d/agent-agnostic/rules/a.md"
  for f in $MOVED; do printf '#!/usr/bin/env bash\necho %s\n' "$f" > "$d/agent-agnostic/hooks/$f"; chmod +x "$d/agent-agnostic/hooks/$f"; done
  git_ "$d" add -A >/dev/null
  git_ "$d" commit -qm before >/dev/null
  for f in $MOVED; do git_ "$d" mv "agent-agnostic/hooks/$f" "agent-specific/claude/hooks/$f"; done
  git_ "$d" commit -qm moved >/dev/null
  push_ "$d"
  echo "$d"
}
plant_stale() { # <home> <repo>
  local f
  mkdir -p "$1/hooks"
  for f in $MOVED; do { git -C "$2" show "HEAD~1:agent-agnostic/hooks/$f"; echo "# stale"; } > "$1/hooks/$f"; chmod -x "$1/hooks/$f"; done
}

R=$(make_move_repo); H=$(tmpdir)
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --claude --no-caveman --home "$H"
rm -rf "$H/install-lock"
plant_stale "$H" "$R"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --claude --no-caveman --home "$H"
check "claude range over the move: exit 0" "$RC" "0"
for f in $MOVED; do
  check "claude: $f identical to agent-specific source" "$(cmp -s "$H/hooks/$f" "$R/agent-specific/claude/hooks/$f" && echo same)" "same"
  check "claude: $f executable" "$([ -x "$H/hooks/$f" ] && echo yes)" "yes"
done
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --check --claude --no-caveman --home "$H"
check "claude --check clean: exit 0" "$RC" "0"
has "claude --check clean: message" "$OUT" "clean"

R=$(make_move_repo); H=$(tmpdir)
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --agy --no-caveman --home "$H"
plant_stale "$H" "$R"
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" HEAD~1..HEAD --agy --no-caveman --home "$H"
check "agy range over the move: exit 0" "$RC" "0"
for f in $MOVED; do
  check "agy: $f removed" "$([ -e "$H/hooks/$f" ] && echo present || echo gone)" "gone"
done
run "$R" "$R/agent-agnostic/hooks/sync-install.sh" --check --agy --no-caveman --home "$H"
check "agy --check clean: exit 0" "$RC" "0"
has "agy --check clean: message" "$OUT" "clean"

echo "== registered scripts exist in the flat layouts"
source "$REPO_ROOT/tests/lib/flat-hooks.sh"
FC=$(flat_hooks claude); SCRATCH+=("$FC")
FA=$(flat_hooks agy); SCRATCH+=("$FA")
missing=""
for tok in $(jq -r '.. | .command? // empty' "$REPO_ROOT/agent-specific/claude/settings.json"); do
  case "$tok" in "~/.claude/hooks/"*) [ -f "$FC/${tok#"~/.claude/hooks/"}" ] || missing="$missing $tok" ;; esac
done
check "settings.json scripts all exist in flat claude layout" "$missing" ""
missing=""
for tok in $(jq -r '.. | .command? // empty' "$REPO_ROOT/agent-specific/antigravity/hooks.json"); do
  case "$tok" in "~/.gemini/config/hooks/"*) [ -f "$FA/${tok#"~/.gemini/config/hooks/"}" ] || missing="$missing $tok" ;; esac
done
check "antigravity hooks.json scripts all exist in flat agy layout" "$missing" ""

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
