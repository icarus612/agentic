#!/usr/bin/env bash
# workflow-diff-check-go-modules.test.sh: Go tests run per nearest go.mod (plan 5.1).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/workflow-diff-check.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_DIRS=()

cleanup() {
  local d
  for d in "${SCRATCH_DIRS[@]:-}"; do
    [ -n "$d" ] && [ -d "$d" ] && rm -rf "$d"
  done
}
trap cleanup EXIT

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

if ! command -v go >/dev/null 2>&1; then
  echo "SKIP: go not on PATH"
  exit 0
fi

new_scratch() {
  local d
  d=$(mktemp -d)
  SCRATCH_DIRS+=("$d")
  printf '%s' "$d"
}

# new_marked_repo <dir>: git repo on main with the parent-worktree marker.
new_marked_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git init -q -b main "$dir"
  git -C "$dir" config user.email "t@example.com"
  git -C "$dir" config user.name "t"
  printf '# fixture\n' >"$dir/README.md"
  printf '.artifacts/\n' >"$dir/.gitignore"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m baseline
  mkdir -p "$dir/.artifacts"
  printf 'progress\n' >"$dir/.artifacts/progress-log.md"
}

# write_pkg <dir> <pass|fail> [with-mod]: a stdlib-only package with one test.
write_pkg() {
  local dir="$1" mode="$2" mod="${3:-}"
  mkdir -p "$dir"
  [ -n "$mod" ] && printf 'module fixture/%s\n\ngo 1.20\n' "$mod" >"$dir/go.mod"
  printf 'package p\n\nfunc One() int { return 1 }\n' >"$dir/p.go"
  local want=1
  [ "$mode" = "fail" ] && want=2
  printf 'package p\n\nimport "testing"\n\nfunc TestOne(t *testing.T) {\n\tif One() != %s {\n\t\tt.Fatalf("GO-MODULES-FIXTURE-FAILURE got %%d", One())\n\t}\n}\n' "$want" >"$dir/p_test.go"
}

OUT=""; ERR=""; CODE=0
run_hook() {
  local dir="$1" out_f err_f
  out_f=$(mktemp); err_f=$(mktemp)
  printf '{"cwd": "%s"}' "$dir" | "$SCRIPT" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f"); ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

if ! bash -n "$SCRIPT"; then
  fail "00: bash -n hook" "syntax error"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
pass "00: bash -n hook"

caseA() {
  local l="a: nested module, passing change -> exit 0" d
  d=$(new_scratch); new_marked_repo "$d"
  write_pkg "$d/tools/m/sub" pass mod
  mv "$d/tools/m/sub/go.mod" "$d/tools/m/go.mod"
  run_hook "$d"
  [ "$CODE" -eq 0 ] && pass "$l" || fail "$l" "code=$CODE err=[$ERR]"
}
caseA

caseB() {
  local l="b: nested module, failing test -> exit 2 naming module and output" d
  d=$(new_scratch); new_marked_repo "$d"
  write_pkg "$d/tools/m" fail mod
  run_hook "$d"
  if [ "$CODE" -ne 2 ]; then fail "$l" "code=$CODE err=[$ERR]"; return; fi
  if ! printf '%s' "$ERR" | grep -qF "$d/tools/m" || ! printf '%s' "$ERR" | grep -qF "GO-MODULES-FIXTURE-FAILURE"; then
    fail "$l" "err=[$ERR]"; return
  fi
  pass "$l"
}
caseB

caseC() {
  local l="c: .go file with no go.mod -> exit 0, no 'cannot find main module'" d
  d=$(new_scratch); new_marked_repo "$d"
  write_pkg "$d/loose" fail
  run_hook "$d"
  if [ "$CODE" -ne 0 ] || printf '%s' "$ERR" | grep -qF "cannot find main module"; then
    fail "$l" "code=$CODE err=[$ERR]"; return
  fi
  pass "$l"
}
caseC

caseD() {
  local l="d: root go.mod passing -> 0; failing -> 2 labelled go test (<root>)" d
  d=$(new_scratch); new_marked_repo "$d"
  write_pkg "$d/pkg" pass
  printf 'module fixture/root\n\ngo 1.20\n' >"$d/go.mod"
  run_hook "$d"
  if [ "$CODE" -ne 0 ]; then fail "$l (pass)" "code=$CODE err=[$ERR]"; return; fi
  write_pkg "$d/pkg" fail
  run_hook "$d"
  if [ "$CODE" -ne 2 ] || ! printf '%s' "$ERR" | grep -qF "go test ($d)"; then
    fail "$l (fail)" "code=$CODE err=[$ERR]"; return
  fi
  pass "$l"
}
caseD

caseE() {
  local l="e: two nested modules, one failing -> exit 2, only failing named" d
  d=$(new_scratch); new_marked_repo "$d"
  write_pkg "$d/good" pass mod
  write_pkg "$d/bad" fail mod
  run_hook "$d"
  if [ "$CODE" -ne 2 ] || ! printf '%s' "$ERR" | grep -qF "go test ($d/bad)" \
    || printf '%s' "$ERR" | grep -qF "go test ($d/good)"; then
    fail "$l" "code=$CODE err=[$ERR]"; return
  fi
  pass "$l"
}
caseE

caseF() {
  local l="f: change in module-root package -> tested as '.', passes" d
  d=$(new_scratch); new_marked_repo "$d"
  write_pkg "$d/m" pass mod
  run_hook "$d"
  [ "$CODE" -eq 0 ] && pass "$l" || fail "$l" "code=$CODE err=[$ERR]"
}
caseF

caseG() {
  local l="g: go.mod above the repo root is ignored -> exit 0" outer d
  outer=$(new_scratch)
  printf 'module fixture/outer\n\ngo 1.20\n' >"$outer/go.mod"
  d="$outer/repo"
  new_marked_repo "$d"
  write_pkg "$d/loose" fail
  run_hook "$d"
  if [ "$CODE" -ne 0 ] || printf '%s' "$ERR" | grep -qF "cannot find main module"; then
    fail "$l" "code=$CODE err=[$ERR]"; return
  fi
  pass "$l"
}
caseG

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ]
