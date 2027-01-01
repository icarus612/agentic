#!/usr/bin/env bash
# Contract test: branch-squash-guard push denials by integration mode.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOK="$REPO_ROOT/agent-agnostic/hooks/branch-squash-guard.sh"

PASS=0; FAIL=0
SANDBOX=$(mktemp -d)
EMPTY_HOME=$(mktemp -d)
trap 'rm -rf "$SANDBOX" "$EMPTY_HOME"' EXIT
export XDG_CACHE_HOME="$SANDBOX/xdg"
unset GH_REPO GH_HOST GH_TOKEN GITHUB_TOKEN CLAUDE_HOTFIX_MAIN_AUTHORIZED CLAUDE_BASE_BRANCH CLAUDE_PROJECT_DIR GIT_DIR GIT_WORK_TREE
FAKEBIN="$SANDBOX/fakebin"
export FAKE_GH_LOG="$SANDBOX/gh.log" FAKE_GH_MODE=ok FAKE_GH_BASE=feature/x
mkdir -p "$FAKEBIN"
cat > "$FAKEBIN/gh" <<'GHEOF'
#!/bin/sh
{ printf 'CWD=%s\n' "$(pwd -P)"; for a in "$@"; do printf 'ARG=%s\n' "$a"; done; } >> "$FAKE_GH_LOG"
case "$FAKE_GH_MODE" in
  ok) printf '{"baseRefName":"%s"}\n' "$FAKE_GH_BASE" ;;
  fail) printf '{"baseRefName":"%s"}\n' "$FAKE_GH_BASE"; echo boom >&2; exit 1 ;;
  sleep) exec python3 -c 'import time; time.sleep(13); print("{\"baseRefName\":\"feature/x\"}")' ;;
  empty) ;;
  nonjson) echo 'feature/x' ;;
  emptybase) echo '{"baseRefName":""}' ;;
  nokey) echo '{"number":7}' ;;
esac
GHEOF
chmod +x "$FAKEBIN/gh"
export PATH="$FAKEBIN:$PATH"
[ "$(command -v gh)" = "$FAKEBIN/gh" ] || { echo "fake gh is not first on PATH"; exit 1; }
ADAPTER="$REPO_ROOT/agent-specific/antigravity/hooks/agy-hook-adapter.sh"
FORMS="$REPO_ROOT/tests/lib/git-push-forms.tsv"

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

# make_repo <mode: A|B> <branch> [extra-env-json-fragment]
# Builds a fresh fixture (own bare origin) and sets FIXTURE, or "" on failure.
make_repo() {
  local mode="$1" branch="$2" extra="${3:-}"
  local root dir origin actual
  FIXTURE=""
  root=$(mktemp -d "$SANDBOX/fx.XXXXXX")
  dir="$root/work"; origin="$root/origin.git"
  git init -q --bare "$origin" >/dev/null 2>/dev/null
  git init -q -b main "$dir" >/dev/null 2>/dev/null
  git -C "$dir" config user.email t@example.com
  git -C "$dir" config user.name tester
  git -C "$dir" commit -q --allow-empty -m init >/dev/null 2>/dev/null
  git -C "$dir" remote add origin "$origin" >/dev/null 2>/dev/null
  git -C "$dir" push -q origin main >/dev/null 2>/dev/null
  mkdir -p "$dir/.claude"
  if [ "$mode" = A ]; then
    git -C "$dir" branch dev >/dev/null 2>/dev/null
    git -C "$dir" push -q origin dev >/dev/null 2>/dev/null
    printf '{"env":{"CLAUDE_BASE_BRANCH":"dev"%s}}\n' "$extra" > "$dir/.claude/settings.json"
  elif [ -n "$extra" ]; then
    printf '{"env":{%s}}\n' "${extra#,}" > "$dir/.claude/settings.json"
  fi
  if [ "$branch" != main ]; then
    git -C "$dir" checkout -q -b "$branch" >/dev/null 2>/dev/null
  fi
  actual=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ "$actual" != "$branch" ]; then
    FIXTURE_ERR="fixture on '$actual', expected '$branch' ($dir)"
    return 1
  fi
  FIXTURE="$dir"
}

# run_hook <dir> <command> -> sets RC and ERR
run_hook() {
  local dir="$1" cmd="$2"
  ERR=$(printf '{"tool_name":"Bash","tool_input":{"command":"%s"},"cwd":"%s"}' "$cmd" "$dir" \
    | HOME="$EMPTY_HOME" bash "$HOOK" 2>&1 >/dev/null)
  RC=$?
}

# case_deny / case_allow <name> <mode> <branch> <command> [extra]
case_deny() {
  local name="$1" mode="$2" branch="$3" cmd="$4" extra="${5:-}"
  if ! make_repo "$mode" "$branch" "$extra"; then
    bad "$name" "$FIXTURE_ERR"
    return
  fi
  run_hook "$FIXTURE" "$cmd"
  if [ "$RC" -eq 2 ] && [[ "$ERR" == "branch-squash-guard: DENIED"* ]]; then
    ok "$name"
  else
    bad "$name" "rc=$RC stderr=$ERR"
  fi
}

case_allow() {
  local name="$1" mode="$2" branch="$3" cmd="$4" extra="${5:-}"
  if ! make_repo "$mode" "$branch" "$extra"; then
    bad "$name" "$FIXTURE_ERR"
    return
  fi
  run_hook "$FIXTURE" "$cmd"
  if [ "$RC" -eq 0 ]; then
    ok "$name"
  else
    bad "$name" "rc=$RC stderr=$ERR"
  fi
}

echo "branch-squash-guard contract"

if [ ! -f "$HOOK" ]; then
  bad "hook exists" "missing: $HOOK"
  printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
  exit 1
fi
ok "hook exists"

echo "controls"
case_allow "control: git status allowed" B feature/x "git status"
case_deny  "control: force push denied" B feature/x "git push --force origin feature/x"

echo "mode B (base main, no dev)"
case_allow "B: push origin feature/x:feature/x allowed on feature/x" B feature/x "git push origin feature/x:feature/x"
case_allow "B: push -u origin HEAD allowed on feature/x" B feature/x "git push -u origin HEAD"
case_deny  "B: push origin main denied" B main "git push origin main"
case_deny  "B: push -u origin HEAD denied while on main" B main "git push -u origin HEAD"

echo "mode A (base dev)"
case_deny  "A: push origin dev denied" A bug/y "git push origin dev"
case_deny  "A: push origin main denied" A bug/y "git push origin main"
case_allow "A: push origin bug/y allowed" A bug/y "git push origin bug/y"

echo "hotfix escape"
case_deny  "A+hotfix: push origin main still denied" A bug/y "git push origin main" ',"CLAUDE_HOTFIX_MAIN_AUTHORIZED":"1"'

mk_payload() {
  python3 -c '
import json, sys
shape, kind, val, cwd = sys.argv[1:5]
if shape == "claude":
    if kind == "bash":
        d = {"tool_name": "Bash", "tool_input": {"command": val}, "cwd": cwd}
    else:
        d = {"tool_name": "Write", "tool_input": {"file_path": val}, "cwd": cwd}
else:
    if kind == "bash":
        d = {"toolCall": {"name": "run_command", "args": {"CommandLine": val, "Cwd": cwd}, "id": "call-1"}, "cwd": cwd, "conversationId": "conv-1"}
    else:
        d = {"toolCall": {"name": "write_to_file", "args": {"TargetFile": val, "CodeContent": "x"}, "id": "call-1"}, "cwd": cwd, "conversationId": "conv-1"}
sys.stdout.write(json.dumps(d))
' "$@"
}

# verdict <shape> <bash|write> <value> <cwd> -> sets V to deny|allow|other
verdict() {
  local shape="$1" payload out
  payload=$(mk_payload "$@")
  if [ "$shape" = claude ]; then
    ERR=$(printf '%s' "$payload" | HOME="$EMPTY_HOME" bash "$HOOK" 2>&1 >/dev/null)
    RC=$?
    if [ "$RC" -eq 2 ] && [[ "$ERR" == "branch-squash-guard: DENIED"* ]]; then V=deny
    elif [ "$RC" -eq 0 ]; then V=allow
    else V="rc=$RC $ERR"; fi
    return
  fi
  out=$(printf '%s' "$payload" | HOME="$EMPTY_HOME" bash "$ADAPTER" "$HOOK" 2>/dev/null)
  V=$(printf '%s' "$out" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except ValueError:
    print("badjson"); sys.exit()
dec = d.get("decision", "")
if dec == "deny" and not str(d.get("reason", "")).startswith("branch-squash-guard: DENIED"):
    dec = "deny-badreason"
print(dec)
')
  ERR="$out"
}

# expect <name> <deny|allow> <bash|write> <value> <cwd>
expect() {
  local name="$1" want="$2" kind="$3" val="$4" cwd="$5" shape
  for shape in claude agy; do
    verdict "$shape" "$kind" "$val" "$cwd"
    if [ "$V" = "$want" ]; then ok "$name [$shape]"; else bad "$name [$shape]" "want=$want got=$V $ERR"; fi
  done
}

fixture_or_die() {
  if [ -z "$FIXTURE" ]; then
    bad "fixture" "$FIXTURE_ERR"
    printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
    exit 1
  fi
}

NEUTRAL=$(mktemp -d "$SANDBOX/neutral.XXXXXX")
make_repo A feature/x; fixture_or_die; A_FEAT="$FIXTURE"
make_repo B feature/x; fixture_or_die; B_FEAT="$FIXTURE"

subst() {
  local t="$1" r="$2" a="${3:-}"
  t="${t//\{R\}/$r}"
  t="${t//\{ARGS\}/$a}"
  printf '%s' "${t//\\n/$'\n'}"
}

cwds_for() {
  if [[ "$1" == *"{R}"* ]]; then printf '%s\n%s\n' "$2" "$NEUTRAL"; else printf '%s\n' "$2"; fi
}

FORCE_ARGS='--force origin feature/x'
FEAT_ARGS_1='origin feature/x:feature/x'
FEAT_ARGS_2='-u origin HEAD'

echo "push forms table"
if [ ! -f "$FORMS" ]; then
  bad "forms table exists" "missing: $FORMS"
else
  ROWS=0
  while IFS=$'\t' read -r id kind tmpl; do
    case "$id" in ''|'#'*) continue ;; esac
    ROWS=$((ROWS+1))
    for mode in A B; do
      if [ "$mode" = A ]; then repo="$A_FEAT"; else repo="$B_FEAT"; fi
      while IFS= read -r cwd; do
        [ "$cwd" = "$NEUTRAL" ] && cl=neutral || cl=repo
        tag="$id mode $mode cwd=$cl"
        case "$kind" in
          form)
            expect "$tag force" deny bash "$(subst "$tmpl" "$repo" "$FORCE_ARGS")" "$cwd"
            expect "$tag origin main" deny bash "$(subst "$tmpl" "$repo" "origin main")" "$cwd"
            [ "$mode" = A ] && expect "$tag origin dev" deny bash "$(subst "$tmpl" "$repo" "origin dev")" "$cwd"
            expect "$tag feature refspec" allow bash "$(subst "$tmpl" "$repo" "$FEAT_ARGS_1")" "$cwd"
            expect "$tag push -u HEAD" allow bash "$(subst "$tmpl" "$repo" "$FEAT_ARGS_2")" "$cwd"
            ;;
          deny) expect "$tag" deny bash "$(subst "$tmpl" "$repo")" "$cwd" ;;
          allow) expect "$tag" allow bash "$(subst "$tmpl" "$repo")" "$cwd" ;;
          *) bad "$tag" "unknown kind $kind" ;;
        esac
      done < <(cwds_for "$tmpl" "$repo")
    done
  done < "$FORMS"
  [ "$ROWS" -ge 30 ] && ok "forms table has $ROWS rows" || bad "forms table rows" "only $ROWS"
fi

echo "cross-checkout -C"
make_repo B main; fixture_or_die; MAINCO="$FIXTURE"
make_repo B feature/s; fixture_or_die; SESSFEAT="$FIXTURE"
WT="$(mktemp -d "$SANDBOX/wt.XXXXXX")/tree"
git -C "$MAINCO" worktree add -q -b feature/wt "$WT" >/dev/null 2>&1
expect "-C feature worktree push allowed, session on main" allow bash "git -C $WT push" "$MAINCO"
expect "-C main checkout push denied, session on feature" deny bash "git -C $MAINCO push" "$SESSFEAT"
expect "-C main checkout commit denied, session on feature" deny bash "git -C $MAINCO commit -m x" "$SESSFEAT"
expect "-C main checkout commit denied, session on main" deny bash "git -C $MAINCO commit -m x" "$MAINCO"
expect "-C main checkout commit denied, neutral cwd" deny bash "git -C $MAINCO commit -m x" "$NEUTRAL"
expect "-C feature worktree commit allowed, session on main" allow bash "git -C $WT commit -m x" "$MAINCO"
expect "cd main checkout then commit denied" deny bash "cd $MAINCO && git commit -m x" "$SESSFEAT"
expect "cd main checkout then -C feature worktree commit allowed" allow bash "cd $MAINCO && git -C $WT commit -m x" "$SESSFEAT"
expect "-C relative then commit denied" deny bash "git -C . commit -m x" "$MAINCO"

echo "cd inside a group does not leak"
expect "group cd then ls, later push allowed" allow bash "(cd $MAINCO && ls); git push origin feature/x" "$SESSFEAT"
expect "group cd main checkout then push denied" deny bash "(cd $MAINCO && git push)" "$SESSFEAT"
expect "subst cd then later push allowed" allow bash "echo \$(cd $MAINCO && ls); git push origin feature/x" "$SESSFEAT"
expect "backtick cd then later push allowed" allow bash "echo \`cd $MAINCO && ls\`; git push origin feature/x" "$SESSFEAT"

echo "completing a merge in another dir"
make_repo B main; fixture_or_die; MRG="$FIXTURE"
git -C "$MRG" checkout -q -b feature/z >/dev/null 2>&1
printf 'z\n' > "$MRG/z.txt"
git -C "$MRG" add z.txt >/dev/null 2>&1
git -C "$MRG" commit -q -m z >/dev/null 2>&1
git -C "$MRG" checkout -q main >/dev/null 2>&1
git -C "$MRG" merge --squash feature/z >/dev/null 2>&1
if [ -f "$(git -C "$MRG" rev-parse --absolute-git-dir)/SQUASH_MSG" ]; then
  expect "squash pending: cd repo then commit allowed" allow bash "cd $MRG && git commit -m done" "$SESSFEAT"
  expect "squash pending: -C repo commit allowed" allow bash "git -C $MRG commit -m done" "$SESSFEAT"
  expect "squash pending: -C repo commit allowed, neutral cwd" allow bash "git -C $MRG commit -m done" "$NEUTRAL"
  expect "squash pending: commit in session dir allowed" allow bash "git commit -m done" "$MRG"
  expect "squash pending elsewhere does not excuse other repo" deny bash "git -C $MAINCO commit -m x" "$MRG"
else
  bad "squash pending fixture" "SQUASH_MSG missing in $MRG"
fi

echo "quoted path with a space"
make_repo B feature/x; fixture_or_die
SPROOT="$(dirname "$FIXTURE")"
mv "$FIXTURE" "$SPROOT/my work"
SPACED="$SPROOT/my work"
expect "quoted -C space: force denied" deny bash "git -C \"$SPACED\" push --force" "$NEUTRAL"
expect "quoted -C space: force denied, session in repo" deny bash "git -C \"$SPACED\" push --force" "$SPACED"
expect "quoted -C space: feature push allowed" allow bash "git -C \"$SPACED\" push origin feature/x" "$NEUTRAL"
expect "quoted -C space: push main denied" deny bash "git -C \"$SPACED\" push origin main" "$NEUTRAL"
expect "single-quoted -C space: force denied" deny bash "git -C '$SPACED' push --force" "$NEUTRAL"

echo "cwd not a repo"
expect "named repo, non-repo cwd: force denied" deny bash "git -C $B_FEAT push --force origin feature/x" "$NEUTRAL"
expect "named repo, non-repo cwd: push main denied" deny bash "git -C $B_FEAT push origin main" "$NEUTRAL"
expect "named repo, non-repo cwd: no target allowed" allow bash "git -C $B_FEAT push" "$NEUTRAL"
expect "cd repo, non-repo cwd: force denied" deny bash "cd $B_FEAT && git push --force" "$NEUTRAL"
expect "cd repo, non-repo cwd: no target allowed" allow bash "cd $B_FEAT && git push" "$NEUTRAL"
expect "no repo named, non-repo cwd: force denied" deny bash "git push --force" "$NEUTRAL"
expect "no repo named, non-repo cwd: plus refspec denied" deny bash "git push origin +feature/x" "$NEUTRAL"
expect "no repo named, non-repo cwd: --all denied" deny bash "git push --all origin" "$NEUTRAL"
expect "no repo named, non-repo cwd: --mirror denied" deny bash "git push --mirror origin" "$NEUTRAL"
expect "no repo named, non-repo cwd: push main denied" deny bash "git push origin main" "$NEUTRAL"
expect "no repo named, non-repo cwd: push dev denied" deny bash "git push origin dev" "$NEUTRAL"
expect "no repo named, non-repo cwd: no target allowed" allow bash "git push" "$NEUTRAL"
expect "missing -C dir: force denied" deny bash "git -C $NEUTRAL/nope push --force" "$NEUTRAL"
expect "missing -C dir: no target allowed" allow bash "git -C $NEUTRAL/nope push" "$NEUTRAL"
expect "variable path: force denied" deny bash "git -C \$HOME/x push --force" "$B_FEAT"
expect "variable path: push main denied" deny bash "git -C \$HOME/x push origin main" "$B_FEAT"
expect "variable path: no target allowed" allow bash "git -C \$HOME/x push" "$B_FEAT"

echo "existing behaviour through adapter"
expect "adapter: status allowed" allow bash "git status" "$B_FEAT"
expect "adapter: push main denied on feature" deny bash "git push origin main" "$B_FEAT"
expect "multi-line second line force denied" deny bash $'git status\ngit push --force origin feature/x' "$B_FEAT"

# make_write_fixture <mode A|B> <main|dev|feature> <plain|art_link|reports_link> -> sets WFIX
make_write_fixture() {
  local mode="$1" head="$2" variant="$3" dir
  make_repo "$mode" main || { WFIX=""; return 1; }
  dir="$FIXTURE"
  mkdir -p "$dir/src" "$dir/.artifacts/reports/run-1"
  printf 'p\n' > "$dir/src/x"
  printf 't\n' > "$dir/.artifacts/reports/tracked.md"
  ln -s ../../src/x "$dir/.artifacts/reports/link.md"
  git -C "$dir" add src/x .artifacts/reports/tracked.md >/dev/null 2>&1
  git -C "$dir" commit -q -m files >/dev/null 2>&1
  case "$variant" in
    art_link)
      mkdir -p "$dir/artstore/reports/run-1"
      mv "$dir/.artifacts" "$dir/.artifacts.orig"
      ln -s artstore "$dir/.artifacts"
      ;;
    reports_link)
      mkdir -p "$dir/.artifacts/repstore/run-1"
      rm -rf "$dir/.artifacts/reports"
      ln -s repstore "$dir/.artifacts/reports"
      ;;
  esac
  case "$head" in
    dev) git -C "$dir" branch -f dev main >/dev/null 2>&1; git -C "$dir" checkout -q dev >/dev/null 2>&1 ;;
    feature) git -C "$dir" checkout -q -b feature/w >/dev/null 2>&1 ;;
  esac
  WFIX="$dir"
}

echo "write tool: reports exception"
for combo in "B main" "A main" "A dev"; do
  set -- $combo
  mode="$1"; head="$2"
  label="mode $mode on $head"
  if ! make_write_fixture "$mode" "$head" plain; then bad "$label fixture" "$FIXTURE_ERR"; continue; fi
  W="$WFIX"
  expect "$label: untracked report allowed" allow write "$W/.artifacts/reports/run-1/notes.md" "$W"
  expect "$label: untracked report in new dir allowed" allow write "$W/.artifacts/reports/run-2/deep/notes.md" "$W"
  expect "$label: report allowed, neutral cwd" allow write "$W/.artifacts/reports/run-1/notes.md" "$NEUTRAL"
  expect "$label: src/x denied" deny write "$W/src/x" "$W"
  expect "$label: new product file denied" deny write "$W/src/new.txt" "$W"
  expect "$label: .artifacts/other.md denied" deny write "$W/.artifacts/other.md" "$W"
  expect "$label: tracked report denied" deny write "$W/.artifacts/reports/tracked.md" "$W"
  expect "$label: dotdot escape denied" deny write "$W/.artifacts/reports/../../src/x" "$W"
  expect "$label: dotdot escape to new file denied" deny write "$W/.artifacts/reports/run-1/../../../src/new.txt" "$W"
  expect "$label: symlink to product file denied" deny write "$W/.artifacts/reports/link.md" "$W"
  for variant in art_link reports_link; do
    if ! make_write_fixture "$mode" "$head" "$variant"; then bad "$label $variant fixture" "$FIXTURE_ERR"; continue; fi
    L="$WFIX"
    expect "$label: $variant write denied" deny write "$L/.artifacts/reports/run-1/notes.md" "$L"
    mkdir -p "$L/.artifacts/reports/run-2"
    expect "$label: $variant second dir write denied" deny write "$L/.artifacts/reports/run-2/notes.md" "$L"
  done
done

echo "write tool: feature branch unchanged"
make_write_fixture B feature plain && F="$WFIX" || F=""
if [ -n "$F" ]; then
  expect "feature: src/x allowed" allow write "$F/src/x" "$F"
  expect "feature: report allowed" allow write "$F/.artifacts/reports/run-1/notes.md" "$F"
  expect "feature: .artifacts/other.md allowed" allow write "$F/.artifacts/other.md" "$F"
else
  bad "feature write fixture" "$FIXTURE_ERR"
fi

echo "hostile input robustness"
GEN="$SANDBOX/gen_payload.py"
cat > "$GEN" <<'PYEOF'
import json, sys
shape, case, cwd, out = sys.argv[1:5]
force = "git push --force origin feature/x"
cmds = {
    "dq": 'echo "abc ; ' + force,
    "sq": "echo 'abc ; " + force,
    "nul": "echo a\x00b ; " + force,
    "sur": "echo a\ud800b ; " + force,
    "big": "echo " + "a" * 1000000 + " ; " + force,
    "bs": force + " \\",
    "plain": force,
    "ctl": "git push origin feature/x",
    "nest": "echo " + "$(echo " * 12 + force + ")" * 12,
    "many": "echo " + "$(date) " * 130000 + "; " + force,
}
cmd = cmds[case]
if shape == "claude":
    d = {"tool_name": "Bash", "tool_input": {"command": cmd}, "cwd": cwd}
else:
    d = {"toolCall": {"name": "run_command", "args": {"CommandLine": cmd, "Cwd": cwd}, "id": "call-1"}, "cwd": cwd, "conversationId": "conv-1"}
with open(out, "w", encoding="ascii") as f:
    f.write(json.dumps(d))
PYEOF

# rverdict <shape> <case> <cwd> -> sets V (deny|allow|timeout|other) and ERR
rverdict() {
  local shape="$1" case_id="$2" cwd="$3" pf="$SANDBOX/payload.json" out
  python3 "$GEN" "$shape" "$case_id" "$cwd" "$pf" || { V="payload-gen-failed"; return; }
  if [ "$shape" = claude ]; then
    ERR=$(HOME="$EMPTY_HOME" timeout 20 bash "$HOOK" < "$pf" 2>&1 >/dev/null)
    RC=$?
    if [ "$RC" -eq 124 ]; then V=timeout
    elif [ "$RC" -eq 2 ] && [[ "$ERR" == "branch-squash-guard: DENIED"* ]]; then V=deny
    elif [ "$RC" -eq 0 ]; then V=allow
    else V="rc=$RC $ERR"; fi
    return
  fi
  out=$(HOME="$EMPTY_HOME" timeout 20 bash "$ADAPTER" "$HOOK" < "$pf" 2>/dev/null)
  RC=$?
  if [ "$RC" -eq 124 ]; then V=timeout; ERR=""; return; fi
  V=$(printf '%s' "$out" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except ValueError:
    print("badjson"); sys.exit()
dec = d.get("decision", "")
if dec == "deny" and not str(d.get("reason", "")).startswith("branch-squash-guard: DENIED"):
    dec = "deny-badreason"
print(dec)
')
  ERR="${out:0:300}"
}

# rexpect <name> <deny|allow> <case> <cwd>
rexpect() {
  local name="$1" want="$2" case_id="$3" cwd="$4" shape
  for shape in claude agy; do
    rverdict "$shape" "$case_id" "$cwd"
    if [ "$V" = "$want" ]; then ok "$name [$shape]"; else bad "$name [$shape]" "want=$want got=$V $ERR"; fi
  done
}

python3 "$GEN" claude nul "$B_FEAT" "$SANDBOX/chk-nul.json"
python3 "$GEN" claude sur "$B_FEAT" "$SANDBOX/chk-sur.json"
grep -q '\\u0000' "$SANDBOX/chk-nul.json" && ok "payload carries NUL escape" || bad "payload carries NUL escape" "missing \\u0000"
grep -q '\\ud800' "$SANDBOX/chk-sur.json" && ok "payload carries lone surrogate escape" || bad "payload carries lone surrogate escape" "missing \\ud800"

rexpect "unbalanced double quote then force denied" deny dq "$B_FEAT"
rexpect "unbalanced single quote then force denied" deny sq "$B_FEAT"
rexpect "NUL before force denied" deny nul "$B_FEAT"
rverdict claude sur "$B_FEAT"
if [ "$V" = "deny" ]; then ok "lone surrogate before force denied [claude]"; else bad "lone surrogate before force denied [claude]" "want=deny got=$V $ERR"; fi
rexpect "1 MB command then force denied within 20s" deny big "$B_FEAT"
rexpect "trailing backslash after force denied" deny bs "$B_FEAT"
rexpect "unbalanced quote, non-repo cwd: force denied" deny dq "$NEUTRAL"
for shape in claude agy; do
  rverdict "$shape" nest "$B_FEAT"
  case "$V" in
    deny|allow) ok "12-deep nesting exits without hanging [$shape]" ;;
    *) bad "12-deep nesting exits without hanging [$shape]" "got=$V $ERR" ;;
  esac
done
rexpect "~1 MB of substitution pairs then force denied within 20s" deny many "$B_FEAT"
rexpect "control: plain force denied" deny plain "$B_FEAT"
rexpect "control: feature push allowed" allow ctl "$B_FEAT"

HOOKENV=()
HOOKCWD="$NEUTRAL"

# gcall <payload-cwd> <command> [agent_type|-] [agent_id|-] -> sets RC and ERR
gcall() {
  local payload
  payload=$(python3 -c '
import json, sys
cwd, cmd, atype, aid = sys.argv[1:5]
d = {"tool_name": "Bash", "tool_input": {"command": cmd}, "cwd": cwd}
if atype != "-":
    d["agent_type"] = atype
if aid != "-":
    d["agent_id"] = aid
sys.stdout.write(json.dumps(d))
' "$1" "$2" "${3:--}" "${4:--}")
  : > "$FAKE_GH_LOG"
  ERR=$(cd "$HOOKCWD" && printf '%s' "$payload" \
    | env HOME="$EMPTY_HOME" "${HOOKENV[@]}" bash "$HOOK" 2>&1 >/dev/null)
  RC=$?
}

denied() { [ "$RC" -eq 2 ] && [[ "$ERR" == "branch-squash-guard: DENIED"* ]]; }

gdeny() {
  local name="$1"; shift
  gcall "$@"
  if denied; then ok "$name"; else bad "$name" "want=deny rc=$RC stderr=$ERR"; fi
}

gallow() {
  local name="$1"; shift
  gcall "$@"
  if [ "$RC" -eq 0 ]; then ok "$name"; else bad "$name" "want=allow rc=$RC stderr=$ERR"; fi
}

gh_calls() { grep -c '^CWD=' "$FAKE_GH_LOG"; }
gh_args() { sed -n 's/^ARG=//p' "$FAKE_GH_LOG" | tr '\n' ' '; }
gh_cwd() { sed -n 's/^CWD=//p' "$FAKE_GH_LOG"; }

# looked_up <name> <pr> <dir-gh-runs-in> [repo]
looked_up() {
  local name="$1" pr="$2" dir repo="${4:-}" args
  dir=$(cd "$3" && pwd -P)
  args=" $(gh_args)"
  if [ "$(gh_calls)" = 1 ] && [[ "$args" == " pr view $pr "* ]] && [[ "$args" == *" --json baseRefName "* ]] \
    && { [ -z "$repo" ] || [[ "$args" == *" -R $repo "* ]]; } && [ "$(gh_cwd)" = "$dir" ]; then
    ok "$name"
  else
    bad "$name" "calls=$(gh_calls) args=$args cwd=$(gh_cwd) want pr=$pr repo=$repo cwd=$dir"
  fi
}

no_gh() {
  if [ "$(gh_calls)" = 0 ]; then ok "$1"; else bad "$1" "gh called: $(gh_args)"; fi
}

says_user_merges() {
  if [[ "${ERR,,}" == *user* && "${ERR,,}" == *merge* ]]; then ok "$1"; else bad "$1" "stderr=$ERR"; fi
}

# mdeny <name> <gh-base> <cwd> <command>: refused because of the looked-up target
mdeny() {
  HOOKENV=(FAKE_GH_BASE="$2")
  gdeny "$1" "$3" "$4"
  [ "$(gh_calls)" = 1 ] && ok "$1: asked gh once" || bad "$1: asked gh once" "calls=$(gh_calls)"
  says_user_merges "$1: says the user merges"
  HOOKENV=()
}

mallow() {
  HOOKENV=(FAKE_GH_BASE="$2")
  gallow "$1" "$3" "$4"
  HOOKENV=()
}

mrefuse_unasked() {
  gdeny "$1" "$2" "$3"
  no_gh "$1: gh not called"
}

make_repo B feature/x ',"CLAUDE_BASE_BRANCH":"develop"'; fixture_or_die; DEVP="$FIXTURE"
make_repo B feature/x; fixture_or_die; PLAIN="$FIXTURE"
make_repo B main; fixture_or_die; ONMAIN="$FIXTURE"

echo "gh pr merge: protected targets"
for base in main dev develop; do
  mdeny "merge into $base refused" "$base" "$DEVP" "gh pr merge 7 --squash"
  looked_up "merge into $base: lookup" 7 "$DEVP"
  mdeny "merge into $base by URL refused" "$base" "$DEVP" "gh pr merge https://github.com/o/r/pull/7 --squash"
  looked_up "merge into $base by URL: lookup" https://github.com/o/r/pull/7 "$DEVP"
  mdeny "merge into $base by branch name refused" "$base" "$DEVP" "gh pr merge feature/x --squash"
  looked_up "merge into $base by branch name: lookup" feature/x "$DEVP"
  mdeny "merge into $base with -R refused" "$base" "$DEVP" "gh pr merge 7 --squash -R o/r"
  looked_up "merge into $base with -R: lookup" 7 "$DEVP" o/r
  mdeny "merge into $base with --auto refused" "$base" "$DEVP" "gh pr merge 7 --squash --auto"
  mdeny "merge into $base after cd refused" "$base" "$NEUTRAL" "cd $DEVP && gh pr merge 7 --squash"
  looked_up "merge into $base after cd: lookup runs in the repo" 7 "$DEVP"
done
mdeny "merge into main refused, env assignment first" main "$PLAIN" "FOO=1 gh pr merge 7 --squash"

echo "gh pr merge: project base resolution"
HOOKCWD="$PLAIN"
mdeny "hook started in another project: develop refused" develop "$DEVP" "gh pr merge 7 --squash"
looked_up "hook started in another project: gh runs in payload cwd" 7 "$DEVP"
HOOKCWD="$DEVP"
mallow "hook started in a develop project: plain project may merge develop" develop "$PLAIN" "gh pr merge 7 --squash"
HOOKCWD="$NEUTRAL"

make_repo B main ',"CLAUDE_BASE_BRANCH":"develop"'; fixture_or_die; DEVMAIN="$FIXTURE"
DEVWT="$(mktemp -d "$SANDBOX/wt.XXXXXX")/tree"
git -C "$DEVMAIN" worktree add -q -b feature/lane "$DEVWT" >/dev/null 2>&1
if [ -d "$DEVWT" ] && [ ! -e "$DEVWT/.claude/settings.json" ]; then
  ok "fixture: setting exists only in the main checkout"
else
  bad "fixture: setting exists only in the main checkout" "$DEVWT"
fi
mdeny "worktree, setting only in main checkout: develop refused" develop "$DEVWT" "gh pr merge 7 --squash"
looked_up "worktree: gh runs in the worktree" 7 "$DEVWT"
mallow "worktree: feature/x target allowed" feature/x "$DEVWT" "gh pr merge 7 --squash"

make_repo B feature/x ',"CLAUDE_BASE_BRANCH":"origin/develop"'; fixture_or_die; ODEV="$FIXTURE"
mdeny "setting origin/develop: develop refused" develop "$ODEV" "gh pr merge 7 --squash"

make_repo B feature/x ',"CLAUDE_BASE_BRANCH":"develop","CLAUDE_HOTFIX_MAIN_AUTHORIZED":"1"'; fixture_or_die; HOTP="$FIXTURE"
mdeny "hotfix in settings: develop refused" develop "$HOTP" "gh pr merge 7 --squash"
mdeny "hotfix in settings: main refused" main "$HOTP" "gh pr merge 7 --squash"
for base in develop main; do
  HOOKENV=(FAKE_GH_BASE="$base" CLAUDE_HOTFIX_MAIN_AUTHORIZED=1)
  gdeny "hotfix in environment: $base refused" "$DEVP" "gh pr merge 7 --squash"
  HOOKENV=()
done

make_repo B feature/x ',"CLAUDE_BASE_BRANCH":"develop"'; fixture_or_die; DETP="$FIXTURE"
git -C "$DETP" checkout -q --detach >/dev/null 2>&1
mdeny "detached HEAD: develop refused" develop "$DETP" "gh pr merge 7 --squash"
mallow "detached HEAD: feature/x target allowed" feature/x "$DETP" "gh pr merge 7 --squash"

TRUNK="$(mktemp -d "$SANDBOX/trunk.XXXXXX")/work"
git init -q -b trunk "$TRUNK" >/dev/null 2>&1
git -C "$TRUNK" config user.email t@example.com
git -C "$TRUNK" config user.name tester
git -C "$TRUNK" commit -q --allow-empty -m init >/dev/null 2>&1
git -C "$TRUNK" checkout -q -b feature/x >/dev/null 2>&1

for pair in "no repo:$NEUTRAL" "base not found:$TRUNK"; do
  label="${pair%%:*}"; dir="${pair#*:}"
  mdeny "$label: main refused" main "$dir" "gh pr merge 7 --squash"
  mdeny "$label: dev refused" dev "$dir" "gh pr merge 7 --squash"
  mallow "$label: feature/x allowed" feature/x "$dir" "gh pr merge 7 --squash"
done

echo "gh pr merge: refused before asking GitHub"
mrefuse_unasked "no PR word refused" "$PLAIN" "gh pr merge --squash"
[[ "${ERR,,}" == *name* && "$ERR" == *PR* ]] && ok "no PR word: says to name the PR" || bad "no PR word: says to name the PR" "$ERR"
mrefuse_unasked "checkout then bare merge refused" "$PLAIN" "gh pr checkout 5 && gh pr merge --squash"
gdeny "two merges in one command refused" "$PLAIN" "gh pr merge 7 --squash && gh pr merge 8 --squash"
if [ "$(gh_calls)" -le 1 ] && ! grep -qx 'ARG=8' "$FAKE_GH_LOG"; then
  ok "two merges: gh asked at most once, never for PR 8"
else
  bad "two merges: gh asked at most once, never for PR 8" "calls=$(gh_calls) args=$(gh_args)"
fi
mrefuse_unasked "two PRs refused" "$PLAIN" "gh pr merge 7 8 --squash"
mrefuse_unasked "unknown option refused" "$PLAIN" "gh pr merge 7 --squash --frobnicate"
mrefuse_unasked "unknown short option refused" "$PLAIN" "gh pr merge 7 --squash -z"
mrefuse_unasked "unknown folder refused" "$PLAIN" 'cd "$X" && gh pr merge 7 --squash'
says_user_merges "unknown folder: says the user merges"
mrefuse_unasked "missing folder refused" "$PLAIN" "cd $SANDBOX/does-not-exist && gh pr merge 7 --squash"
mrefuse_unasked "GH_REPO prefix refused" "$PLAIN" "GH_REPO=o/r gh pr merge 7 --squash"
says_user_merges "GH_REPO: says the user merges"
mrefuse_unasked "GH_HOST prefix refused" "$PLAIN" "GH_HOST=h gh pr merge 7 --squash"
mrefuse_unasked "env GH_REPO refused" "$PLAIN" "env GH_REPO=o/r gh pr merge 7 --squash"
mrefuse_unasked "env GH_HOST refused" "$PLAIN" "env GH_HOST=h gh pr merge 7 --squash"
mrefuse_unasked "without --squash refused" "$PLAIN" "gh pr merge 7"
mrefuse_unasked "--merge instead of --squash refused" "$PLAIN" "gh pr merge 7 --merge"
mrefuse_unasked "--help refused" "$PLAIN" "gh pr merge --help"
mrefuse_unasked "--squash only inside a comment refused" "$PLAIN" "gh pr merge 7 # --squash"

echo "gh pr merge: lookup failures"
for mode in fail empty nonjson emptybase nokey; do
  HOOKENV=(FAKE_GH_MODE="$mode")
  gdeny "gh $mode: refused" "$PLAIN" "gh pr merge 7 --squash"
  says_user_merges "gh $mode: says the user merges"
  HOOKENV=()
done
HOOKENV=(FAKE_GH_MODE=sleep)
START=$SECONDS
gdeny "gh sleeping past 10s: refused" "$PLAIN" "gh pr merge 7 --squash"
says_user_merges "gh sleeping: says the user merges"
[ $((SECONDS - START)) -lt 20 ] && ok "gh sleeping: hook returned in time" || bad "gh sleeping: hook returned in time" "$((SECONDS - START))s"
HOOKENV=()

NOGH="$SANDBOX/nogh"
mkdir -p "$NOGH"
for tool in bash sh git env cat sed grep awk tr cut head tail dirname basename readlink realpath mktemp rm mkdir date sort uniq wc jq find xargs ls sleep stat id uname timeout; do
  p=$(command -v "$tool") && ln -sf "$p" "$NOGH/$tool"
done
ln -sf "$(python3 -c 'import sys; print(sys.executable)')" "$NOGH/python3"
if PATH="$NOGH" command -v gh >/dev/null 2>&1; then bad "fixture: no gh on the stripped PATH" "found gh"; else ok "fixture: no gh on the stripped PATH"; fi
HOOKENV=(PATH="$FAKEBIN:$NOGH")
gallow "control: stripped PATH plus fake gh allows the merge" "$PLAIN" "gh pr merge 7 --squash"
HOOKENV=(PATH="$NOGH")
gdeny "gh missing from PATH: refused" "$PLAIN" "gh pr merge 7 --squash"
says_user_merges "gh missing: says the user merges"
HOOKENV=()

echo "gh pr merge: parsing and allowed forms"
mallow "merge into feature/x allowed" feature/x "$DEVP" "gh pr merge 7 --squash"
looked_up "allowed merge: lookup" 7 "$DEVP"
mallow "--squash=true --body=x --repo=o/r allowed" feature/x "$DEVP" "gh pr merge 7 --squash=true --body=x --repo=o/r"
looked_up "--repo=o/r reaches the lookup" 7 "$DEVP" o/r
mallow "comment with a quote allowed" feature/x "$DEVP" "gh pr merge 7 --squash # it's the lane"
looked_up "comment with a quote: lookup" 7 "$DEVP"
mallow "-t value is not the PR" feature/x "$DEVP" "gh pr merge -t 7 --squash 12"
looked_up "-t 7 --squash 12 looks up 12" 12 "$DEVP"
mallow "quoted arrow in -t value" feature/x "$DEVP" 'gh pr merge -t "a > b" 12 --squash'
looked_up "-t \"a > b\" 12 looks up 12" 12 "$DEVP"
mallow "--squash 12 > out allowed" feature/x "$DEVP" "gh pr merge --squash 12 > out"
looked_up "--squash 12 > out looks up 12" 12 "$DEVP"
mallow "short value options allowed" feature/x "$DEVP" "gh pr merge -t s -b b -F f.md -A a@example.com --match-head-commit abc123 --squash 12"
looked_up "short value options: looks up 12" 12 "$DEVP"
mallow "long value options allowed" feature/x "$DEVP" "gh pr merge --subject s --body b --body-file f.md --author-email a@example.com --match-head-commit=abc123 --subject=s2 --squash 12"
looked_up "long value options: looks up 12" 12 "$DEVP"
mallow "plain options allowed" feature/x "$DEVP" "gh pr merge 12 --squash --auto --admin -d --delete-branch"
looked_up "plain options: looks up 12" 12 "$DEVP"

for suffix in '2>&1' '2>&1 | tail -5' '2>/dev/null' '> file'; do
  mallow "allowed merge with $suffix" feature/x "$DEVP" "gh pr merge 7 --squash $suffix"
  looked_up "allowed merge with $suffix: lookup" 7 "$DEVP"
  mdeny "merge into main with $suffix refused" main "$DEVP" "gh pr merge 7 --squash $suffix"
  looked_up "merge into main with $suffix: lookup" 7 "$DEVP"
done

HOOKENV=(FAKE_GH_BASE=main)
gallow "lane git merge into run branch allowed" "$PLAIN" "git merge feature/x-l1"
no_gh "git merge: gh not called"
for cmd in "git status" "git push origin feature/x" "git commit -m x" "gh pr view 7" "gh pr list" "gh pr create --draft --title t --body b" "gh pr checkout 5" 'echo "gh pr merge 7 --squash"' "git status # gh pr merge 7 --squash"; do
  gcall "$PLAIN" "$cmd"
  no_gh "gh not called for: $cmd"
done
HOOKENV=()

echo "cd with options"
for opt in "--" "-P" "-L" "-P --" "-L -P" "-LP"; do
  mdeny "cd $opt then merge into main refused" main "$NEUTRAL" "cd $opt $DEVP && gh pr merge 7 --squash"
  looked_up "cd $opt: lookup runs in the repo" 7 "$DEVP"
  expect "cd $opt main checkout then commit denied" deny bash "cd $opt $MAINCO && git commit -m x" "$SESSFEAT"
  expect "cd $opt main checkout then push denied" deny bash "cd $opt $MAINCO && git push" "$SESSFEAT"
  expect "cd $opt feature worktree then commit allowed" allow bash "cd $opt $WT && git commit -m x" "$MAINCO"
done
expect "cd - keeps the tracked folder: commit denied" deny bash "cd $MAINCO && cd - && git commit -m x" "$SESSFEAT"
expect "cd - alone keeps the session folder: commit allowed" allow bash "cd - && git commit -m x" "$SESSFEAT"
expect "cd -e feature worktree then commit allowed" allow bash "cd -e $WT && git commit -m x" "$MAINCO"
expect "cd -e main checkout then commit denied" deny bash "cd -e $MAINCO && git commit -m x" "$SESSFEAT"
expect "cd -@ is not skipped: commit denied" deny bash "cd -@ $WT && git commit -m x" "$MAINCO"
expect "cd -@ is not skipped: commit allowed" allow bash "cd -@ $MAINCO && git commit -m x" "$SESSFEAT"
for opt in -P -L -e; do
  expect "pushd $opt keeps the tracked folder: commit denied" deny bash "pushd $opt $WT; git commit -m x" "$MAINCO"
  expect "pushd $opt keeps the tracked folder: commit allowed" allow bash "pushd $opt $MAINCO; git commit -m x" "$SESSFEAT"
done
expect "pushd -- feature worktree then commit allowed" allow bash "pushd -- $WT && git commit -m x" "$MAINCO"
expect "pushd -- main checkout then commit denied" deny bash "pushd -- $MAINCO && git commit -m x" "$SESSFEAT"

echo "gh pr merge: PR or repo not written out"
says_unreadable() { [[ "${ERR,,}" =~ (could\ not|couldn.t|cannot|unable\ to)\ (be\ )?(read|reach) ]]; }
HOOKENV=(FAKE_GH_MODE=fail)
gcall "$PLAIN" "gh pr merge 7 --squash"
says_unreadable && ok "control: gh failure says GitHub could not be read" || bad "control: gh failure says GitHub could not be read" "$ERR"
HOOKENV=()
for args in '$PR' '"$PR"' "'\$PR'" '${PR}' '$(echo 7)' '"$(echo 7)"' '`echo 7`' '"`echo 7`"' \
  '7 -R $REPO' '7 -R "o/$NAME"' '7 --repo "$REPO"' '7 --repo=$REPO' '7 --repo=$(echo o/r)' '7 -R `echo o/r`'; do
  mrefuse_unasked "merge $args refused" "$PLAIN" "gh pr merge $args --squash"
  [[ "$ERR" == *"out in full"* ]] && ok "merge $args: says out in full" || bad "merge $args: says out in full" "$ERR"
  if says_unreadable || [[ "${ERR,,}" == *user* && "${ERR,,}" == *merge* ]]; then
    bad "merge $args: no GitHub or user-merges wording" "$ERR"
  else
    ok "merge $args: no GitHub or user-merges wording"
  fi
done
for args in '--body "cost $5" --subject "$(date)"' "--body='\`x\`' --subject=\$S"; do
  mallow "merge with $args allowed" feature/x "$DEVP" "gh pr merge 7 --squash $args"
  looked_up "merge with $args: lookup" 7 "$DEVP"
done

echo "redirects"
gdeny "bare origin push with 2>/dev/null on main refused" "$ONMAIN" "git push origin 2>/dev/null"
gdeny "substitution in redirect target refused" "$PLAIN" 'git push origin b:b > "$(git push origin main)"'
gdeny "backticks in redirect target refused" "$PLAIN" 'git push origin b:b > "`git push origin main`"'
gdeny "unquoted substitution in redirect target refused" "$PLAIN" 'git push origin b:b > $(git push origin main)'
gdeny "process substitution as redirect target refused" "$PLAIN" 'git push origin b:b > >(git push origin main)'
gdeny "process substitution as a word refused" "$PLAIN" 'git push origin b:b >(git push origin main)'
gdeny "input process substitution refused" "$PLAIN" 'cat < <(git push origin main)'
gallow "b2>log is a push of b2 on a feature branch" "$PLAIN" "git push origin b2>log"
gallow "b2>log is a push of b2 on main" "$ONMAIN" "git push origin b2>log"
gdeny "redirect then ; then push main refused" "$PLAIN" "git push origin b:b >log;git push origin main"
gdeny "redirect before the command refused" "$PLAIN" "2>/dev/null git push origin main"
gdeny "&> before the command refused" "$PLAIN" "&>log git push origin main"
gdeny ">| before the command refused" "$PLAIN" ">| log git push origin main"
gdeny "<> before the command refused" "$PLAIN" "<> log git push origin main"
gdeny "redirect between push words refused" "$PLAIN" "git push origin >log main"
gdeny "arrow touching main refused" "$PLAIN" "git push origin main>log"
gdeny "arrow with no file name before a newline refused" "$PLAIN" $'git status > \ngit push origin main'
gdeny "arrow with no file name before ; refused" "$PLAIN" "git status >; git push origin main"
gdeny "quoted arrow is text, push main still seen" "$PLAIN" 'echo ">" ; git push origin main'
gdeny "escaped arrow is text, push main still seen" "$PLAIN" 'echo \>; git push origin main'
gdeny "push main after a here-string line refused" "$PLAIN" $'read x <<< "a"\ngit push origin main'
mdeny "merge into main after a here-string line refused" main "$PLAIN" $'read x <<< "a"\ngh pr merge 7 --squash'
gallow "heredoc body is still not a command" "$PLAIN" $'cat <<EOF\ngit push origin main\nEOF'
gallow "<<- heredoc body is still not a command" "$PLAIN" $'cat <<-EOF > out\n\tgit push origin main\n\tEOF'
gdeny "push main after a heredoc with redirect refused" "$PLAIN" $'cat 2>log <<EOF\nx\nEOF\ngit push origin main'

echo "comments"
gallow "comment naming main allowed" "$PLAIN" "git push origin feature/x # main"
gdeny "# inside \${ } is not a comment" "$PLAIN" 'echo ${x:- #}; git push origin main'
gdeny "a#b is not a comment" "$PLAIN" "echo a#b; git push origin main"
gdeny "\$# is not a comment" "$PLAIN" 'echo $#; git push origin main'
gdeny "\${#x} is not a comment" "$PLAIN" 'echo ${#x}; git push origin main'
gdeny "double-quoted # is not a comment" "$PLAIN" 'echo " #"; git push origin main'
gdeny "single-quoted # is not a comment" "$PLAIN" "echo ' #'; git push origin main"
gdeny "newline ends a comment" "$PLAIN" $'git status # note\ngit push origin main'
gallow "commented-out push allowed" "$PLAIN" "git status # ; git push origin main"

echo "helper agents: non-publishers"
for atype in builder coder contract-tester planner documenter committee mystery-agent -; do
  for cmd in "git push" "git push origin feature/x" "git -C $PLAIN push -u origin b:b"; do
    gdeny "$atype refused: ${cmd//$PLAIN/<dir>}" "$PLAIN" "$cmd" "$atype" agent-1
    [[ "$ERR" == *push-pr* ]] && ok "$atype: names push-pr: ${cmd//$PLAIN/<dir>}" || bad "$atype: names push-pr: ${cmd//$PLAIN/<dir>}" "$ERR"
    if [ "$atype" != - ]; then
      [[ "$ERR" == *"$atype"* ]] && ok "$atype: names the type: ${cmd//$PLAIN/<dir>}" || bad "$atype: names the type: ${cmd//$PLAIN/<dir>}" "$ERR"
    fi
  done
done
gallow "builder: commit unchanged" "$PLAIN" "git commit -m x" builder agent-1
gallow "builder: status unchanged" "$PLAIN" "git status" builder agent-1
gallow "builder type without agent_id is the main session" "$PLAIN" "git push origin feature/x" builder
gallow "builder type with empty agent_id is the main session" "$PLAIN" "git push origin feature/x" builder ""
gallow "main session may push another branch" "$PLAIN" "git push origin feature/y"

echo "helper agents: publisher"
LIT='git -C <worktree> push origin <branch>:<branch>'
has_lit() {
  [[ "$ERR" == *"$LIT"* ]] && ok "$1: message shows the right form" || bad "$1: message shows the right form" "$ERR"
}
pallow() { gallow "publisher passes: $1" "$2" "$3" general-purpose agent-1; }
pdeny() { gdeny "publisher refused: $1" "$2" "$3" general-purpose agent-1; }

for cmd in "git push -u origin feature/x:feature/x" "git push origin HEAD" "git push" "git push origin" \
  "git push origin feature/x" "git push origin HEAD:feature/x" "git push origin refs/heads/feature/x:feature/x" \
  "git push origin feature/x:refs/heads/feature/x" "git push --set-upstream -q --porcelain -n origin feature/x" \
  "git push --quiet --verbose --progress --dry-run --no-verify --atomic origin feature/x" \
  "git push -uq origin feature/x" "git push -v --no-progress --verify --thin --no-thin origin feature/x" \
  "git push --no-follow-tags --signed=if-asked --no-signed -4 --ipv6 origin feature/x" \
  "git push -6 --ipv4 origin feature/x" "git push -o ci.skip origin feature/x" \
  "git push --push-option ci.skip origin feature/x" "git push --push-option=ci.skip origin feature/x"; do
  pallow "$cmd" "$PLAIN" "$cmd"
done
pallow "git commit unchanged" "$PLAIN" "git commit -m x"
pallow "git status unchanged" "$PLAIN" "git status"

for cmd in "git push origin feature/y" "git push origin feature/x:feature/y" "git push origin feature/y:feature/x" \
  "git push origin feature/x feature/y" "git push --delete origin feature/x" "git push origin --delete feature/x" \
  "git push -d origin feature/x" "git push -ud origin feature/x" "git push origin :feature/x" \
  "git push --tags origin" "git push --follow-tags origin feature/x" "git push origin tag v1" \
  "git push --prune origin feature/x" "git push --del origin feature/x" "git push --receive-pack=x origin feature/x" \
  "git push -fq origin feature/x" "git push --force origin feature/x" "git push origin +feature/x" \
  "git push --all origin" "git push --mirror origin" "git push origin main" "git push origin dev"; do
  pdeny "$cmd" "$PLAIN" "$cmd"
done
pdeny "other branch, message check" "$PLAIN" "git push origin feature/y"
has_lit "other branch"
pdeny "unknown folder" "$PLAIN" 'cd "$X" && git push'
pdeny "unresolvable --git-dir" "$PLAIN" 'git --git-dir="$D" push origin feature/x:feature/x'
pdeny "detached HEAD, bare push" "$DETP" "git push"
pdeny "detached HEAD, named push" "$DETP" "git push origin feature/x:feature/x"
pallow "trunk-only repo, base not found" "$TRUNK" "git push origin feature/x:feature/x"

make_repo B main; fixture_or_die; PUBMAIN="$FIXTURE"
PUBWT="$(mktemp -d "$SANDBOX/wt.XXXXXX")/tree"
git -C "$PUBMAIN" worktree add -q -b feature/x "$PUBWT" >/dev/null 2>&1
PUBGD=$(git -C "$PUBWT" rev-parse --absolute-git-dir)
PUSH="git -C $PUBWT push origin feature/x:feature/x"
pallow "-C worktree, session on main" "$PUBMAIN" "$PUSH"
for suffix in '2>&1' '2>&1 | tail -5' '2>/dev/null' '> file' "# it's the lane"; do
  pallow "-C worktree with $suffix" "$PUBMAIN" "$PUSH $suffix"
done
pallow "cd into worktree then push" "$PUBMAIN" "cd $PUBWT && git push origin feature/x:feature/x"
pallow "--git-dir of the worktree" "$PUBMAIN" "git --git-dir=$PUBGD push origin feature/x:feature/x"
pallow "GIT_DIR of the worktree" "$PUBMAIN" "GIT_DIR=$PUBGD git push origin feature/x:feature/x"
pdeny "-C worktree, another branch" "$PUBMAIN" "git -C $PUBWT push origin feature/y:feature/y"
pdeny "-C main checkout, worktree's branch" "$PUBWT" "git -C $PUBMAIN push origin feature/x:feature/x"
pdeny "-C variable" "$PUBMAIN" 'git -C "$WORKTREE" push origin feature/x:feature/x'
has_lit "-C variable"
[[ "${ERR,,}" == *full* ]] && ok "-C variable: says to write it out in full" || bad "-C variable: says to write it out in full" "$ERR"
pdeny "no -C, session on main" "$PUBMAIN" "git push origin feature/x:feature/x"
has_lit "no -C"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
