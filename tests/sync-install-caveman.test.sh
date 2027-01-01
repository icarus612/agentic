#!/usr/bin/env bash
# Contract test for the Caveman step of sync-install.sh (stub helper, sandboxed HOME): bash tests/sync-install-caveman.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/sync-install.sh"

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
contains() { case "$3" in *"$2"*) ok "$1" ;; *) bad "$1" "missing '$2' in: $3" ;; esac; }

# Globals set by fixture: REPO, SBX (HOME), MARKER, RC, OUT
fixture() {
  SBX=$(mktemp -d); SCRATCH+=("$SBX")
  REPO="$SBX/repo"; MARKER="$SBX/marker"; mkdir -p "$SBX/home"
  git -c init.defaultBranch=main init -q --bare "$SBX/origin.git"
  git clone -q "$SBX/origin.git" "$REPO" 2>/dev/null
  git -C "$REPO" symbolic-ref HEAD refs/heads/main
  mkdir -p "$REPO/agent-agnostic/rules" "$REPO/agent-agnostic/hooks" "$REPO/agent-specific/claude/hooks"
  cp "$REPO_ROOT/agent-specific/claude/hooks/install-lock.py" "$REPO/agent-specific/claude/hooks/install-lock.py"
  echo '# x' > "$REPO/agent-agnostic/rules/x.md"
  echo '{"tui":"repo-value"}' > "$REPO/agent-specific/claude/settings.json"
  cp "$SCRIPT" "$REPO/agent-agnostic/hooks/sync-install.sh"
  cat > "$REPO/agent-agnostic/hooks/install-caveman.sh" <<'EOF'
#!/usr/bin/env bash
echo ran >> "$STUB_MARKER"
[ -n "${STUB_SKIP_LINE:-}" ] && echo "$STUB_SKIP_LINE"
exit "${STUB_EXIT:-0}"
EOF
  push_source init
}

push_source() {
  git -C "$REPO" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
  git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm "$1" >/dev/null 2>&1
  git -C "$REPO" push -q origin main >/dev/null 2>&1
}

run() {
  guard "$SBX/home"; guard_homes "$@"
  OUT=$( cd "$REPO" && HOME="$SBX/home" STUB_MARKER="$MARKER" bash agent-agnostic/hooks/sync-install.sh "$@" 2>&1 )
  RC=$?
}

runs() { [ -f "$MARKER" ] && wc -l < "$MARKER" | tr -d ' ' || echo 0; }

echo "caveman step contract"

fixture
run --claude --full --home "$SBX/home/alt"
check "C1 --home: stub never runs" "$(runs)" "0"
check "C1 --home: exit 0" "$RC" "0"

fixture
run --claude --full --no-caveman
check "C2 --no-caveman: stub never runs" "$(runs)" "0"
check "C2 --no-caveman: exit 0" "$RC" "0"

fixture
run --claude --full --no-caveman
run --claude --check
check "C3 --check: stub never runs" "$(runs)" "0"

fixture
run --claude --full
check "C4 positive control: stub ran exactly once" "$(runs)" "1"
check "C4 exit 0" "$RC" "0"

fixture
STUB_EXIT=3 STUB_SKIP_LINE='install-caveman: SKIPPED — x (y)' run --claude --full
check "C5 exit 3: sync exit 0" "$RC" "0"
contains "C5 exit 3: SKIPPED line passes through" "install-caveman: SKIPPED — x (y)" "$OUT"
check "C5 exit 3: ran once" "$(runs)" "1"

fixture
STUB_EXIT=1 run --claude --full
check "C6 exit 1: sync exit 0" "$RC" "0"
contains "C6 exit 1: failure reported" "sync-install: caveman step failed (exit 1)" "$OUT"
check "C6 exit 1: ran once" "$(runs)" "1"

fixture
run --agy --full
check "C7 agy only: stub never runs" "$(runs)" "0"

fixture
STUB_EXIT=5 run --claude --full
check "C8 exit 5: sync exit 0" "$RC" "0"
contains "C8 exit 5: failure reported" "sync-install: caveman step failed (exit 5)" "$OUT"

fixture
rm -f "$REPO/agent-agnostic/hooks/install-caveman.sh"
push_source no-helper
run --claude --full
check "C9 missing helper: sync exit 0" "$RC" "0"
contains "C9 missing helper: failure reported" "sync-install: caveman step failed" "$OUT"

fixture
cat > "$REPO/agent-agnostic/hooks/install-caveman.sh" <<'EOF'
#!/usr/bin/env bash
lock="$HOME/.claude/install-lock/lock"
[ -f "$lock" ] && flock -n "$lock" true && echo free >> "$STUB_MARKER"
exit 0
EOF
push_source lock-probe
run --claude --full
check "C10 the install lock is free during the caveman step" "$(cat "$MARKER" 2>/dev/null)" "free"

echo
echo "passed: $PASS   failed: $FAIL"
[ "$FAIL" -eq 0 ]
