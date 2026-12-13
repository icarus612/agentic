#!/usr/bin/env bash
# Contract test for the Caveman step of sync-install.sh (stub helper, sandboxed HOME): bash tests/sync-install-caveman.test.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/sync-install.sh"

PASS=0; FAIL=0; SCRATCH=()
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
  mkdir -p "$REPO/agent-agnostic/rules" "$REPO/agent-agnostic/hooks" "$REPO/agent-specific/claude"
  echo '# x' > "$REPO/agent-agnostic/rules/x.md"
  echo '{"tui":"repo-value"}' > "$REPO/agent-specific/claude/settings.json"
  cp "$SCRIPT" "$REPO/agent-agnostic/hooks/sync-install.sh"
  cat > "$REPO/agent-agnostic/hooks/install-caveman.sh" <<'EOF'
#!/usr/bin/env bash
echo ran >> "$STUB_MARKER"
[ -n "${STUB_SKIP_LINE:-}" ] && echo "$STUB_SKIP_LINE"
exit "${STUB_EXIT:-0}"
EOF
  git -C "$REPO" -c init.defaultBranch=main init -q
  git -C "$REPO" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
  git -C "$REPO" -c user.email=t@t -c user.name=t commit -qm init >/dev/null 2>&1
}

run() {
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
run --claude --full
check "C9 missing helper: sync exit 0" "$RC" "0"
contains "C9 missing helper: failure reported" "sync-install: caveman step failed" "$OUT"

echo
echo "passed: $PASS   failed: $FAIL"
[ "$FAIL" -eq 0 ]
