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

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
