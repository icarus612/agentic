#!/usr/bin/env bash
# Each case is a command judged under one run state: none, look-only chat (two rigors), published, building.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS="$REPO_ROOT/agent-agnostic/hooks"
SCRIPT="$HOOKS/look-only-shell-guard.sh"

TOTAL_PASS=0
TOTAL_FAIL=0
SCRATCH_ROOT=$(mktemp -d)
trap 'rm -rf "$SCRATCH_ROOT"' EXIT

export HOME="$SCRATCH_ROOT/home"
export XDG_RUNTIME_DIR="$SCRATCH_ROOT/xdg"
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"

source "$HOOKS/dae-run-detect.sh"

pass() { echo "PASS: $1"; TOTAL_PASS=$((TOTAL_PASS + 1)); }
fail() { echo "FAIL: $1 ($2)"; TOTAL_FAIL=$((TOTAL_FAIL + 1)); }

REPO="$SCRATCH_ROOT/repo"
PAD="$SCRATCH_ROOT/pad"
SCRATCHDIR="$SCRATCH_ROOT/repo/.artifacts/reports/q-1"
mkdir -p "$REPO" "$PAD" "$SCRATCHDIR"
git -C "$REPO" init -q -b main
printf 'dirty\n' >"$REPO/dirty.txt"
printf 'x\n' >"$REPO/f"

STORE=$(dae_run_store)

mk_record() {
  local sid="$1" type="$2" mode="$3" ship="$4" rigor="$5"
  printf 'TYPE=%s\nPIPELINE=x\nMODE=%s\nSHIP=%s\nRIGOR_EXPLORE=%s\nSCRATCHDIR=%s\n' \
    "$type" "$mode" "$ship" "$rigor" "$SCRATCHDIR" | dae_run_write "$sid"
}

mk_record chat map look-only chat low
mk_record chatmed map look-only chat med
mk_record pub analyze look-only publish med
mk_record bld feature building publish low

WT="$SCRATCH_ROOT/wt"
mkdir -p "$WT"
printf 'TYPE=analyze\nPIPELINE=x\nMODE=look-only\nSHIP=publish\nRIGOR_EXPLORE=med\nWORKTREE=%s\n' "$WT" | dae_run_write pubwt

ERR=""
CODE=0
run_cmd() {
  local sid="$1" cmd="$2" body err_f
  body=$(python3 -I -c 'import json,sys;print(json.dumps({"tool_name":"Bash","session_id":sys.argv[1],"cwd":sys.argv[2],"tool_input":{"command":sys.argv[3]}}))' "$sid" "${RUN_CWD:-$REPO}" "$cmd")
  err_f=$(mktemp -p "$SCRATCH_ROOT")
  printf '%s' "$body" | "$SCRIPT" >/dev/null 2>"$err_f"
  CODE=$?
  ERR=$(cat "$err_f")
  rm -f "$err_f"
}

ok() {
  run_cmd "$2" "$3"
  if [ "$CODE" -eq 0 ]; then pass "$1: $3"; else fail "$1: $3" "code=$CODE err=[$ERR]"; fi
}

no() {
  local label="$1" sid="$2" cmd="$3" needle="${4:-look-only-shell-guard}"
  run_cmd "$sid" "$cmd"
  if [ "$CODE" -ne 2 ]; then fail "$label: $cmd" "code=$CODE err=[$ERR]"; return; fi
  if ! printf '%s' "$ERR" | grep -qF -- "$needle"; then fail "$label: $cmd" "stderr lacks [$needle]: [$ERR]"; return; fi
  pass "$label: $cmd"
}

for sid in none bld; do
  ok "state $sid" "$sid" "python3 -c 'print(1)'"
  ok "state $sid" "$sid" "git commit -m x"
  ok "state $sid" "$sid" "pnpm install"
  ok "state $sid" "$sid" "cat > $PAD/x.md <<'E'
hi
E"
done
ok "unknown session id" "no-such" "python3 -c 'print(1)'"
ok "empty session id" "" "python3 -c 'print(1)'"
ok "invalid session id" "bad/../id" "python3 -c 'print(1)'"

REPORTED=(
  "cd $PAD/shift && python3 -I - <<'EOF'
print(1)
EOF"
  "python3 -c \"print(1)\""
  "cat > $PAD/x.md <<'E'
hi
E"
  "cat f | sh"
  "echo \$(python3 -c 1)"
  "echo \`python3 -c 1\`"
  "pnpm install"
  "git commit -m x"
  "cd $REPO && python3 x.py"
)
for sid in chat chatmed pub; do
  for c in "${REPORTED[@]}"; do
    case "$sid:$c" in pub:"git commit -m x") continue ;; pub:*python3*) continue ;; esac
    no "look-only $sid denies reported shape" "$sid" "$c" "this run only looks"
  done
done
no "chat deny names its type" chat "python3 -c 1" "'map'"
no "published deny names its type" pub "bash -c ls" "'analyze'"
no "deny message names the next step" chat "python3 -c 1" "resolve-scratch.sh --slug"
no "deny message names how to build" chat "python3 -c 1" "resolve-type.sh"

FLAGS=(
  "sed -i 's/a/b/' f"
  "sed -ni p f"
  "sed -Ei p f"
  "sed -i.bak p f"
  "sed --in-place p f"
  "sed p f"
  "sed -n 'w out' f"
  "sed -n 'W out' f"
  "sed -n '1e date' f"
  "sed -n 's/a/b/e' f"
  "sed -n 's/a/b/w out' f"
  "sed -n -f script.sed f"
  "git diff --output=out"
  "git log --output out"
  "git -c core.pager=sh log"
  "git show --ext-diff"
  "git show --textconv HEAD:f"
  "git grep -O less x"
  "git grep --open-files-in-pager=less x"
  "git --exec-path=/tmp log"
  "git branch tmp"
  "git branch -D x"
  "git symbolic-ref HEAD refs/heads/tmp"
  "git commit -m x"
  "git push"
  "gh pr list"
  "rg --pre cat x"
  "rg --pre-glob '*.x' y"
  "ugrep --filter='*:cat' x"
  "find . -fprint out"
  "find . -exec rm {} ;"
  "find . -delete"
  "find . -ok rm {} ;"
  "sort -o out f"
  "sort --output=out f"
  "sort --compress-program=sh f"
  "sort f --o=out"
  "sort --ou out f"
  "sort --compress=x f"
  "sort --compress-prog=x f"
  "less --log=out f"
  "date --se=now"
  "file --comp x"
  "less -o out f"
  "less --log-file=out f"
  "uniq f out"
  "tee out"
  "tee $PAD/out"
  "echo x > f"
  "echo x >> f"
  "echo x &> f"
  "echo x > $PAD/out"
  "ls > $REPO/out"
  "env git log"
  "xargs cat"
  "eval ls"
  "exec ls"
  "source x.sh"
  ". x.sh"
  "bash -c ls"
  "sh -c ls"
  "perl -e 1"
  "node -e 1"
  "ruby -e 1"
  "zsh -c ls"
  "cd $REPO && python3 x.py"
  "date -s '2020-01-01'"
  "file -C -m x"
  "GIT_EXTERNAL_DIFF=sh git diff"
  "PAGER=sh git log"
  "cat 'unterminated"
  "rm -rf x"
  "mkdir x"
  "touch x"
  "chmod +x f"
  "cp f g"
  "mv f g"
  "ls | xargs rm"
  "cat <(python3 -c 1)"
)
for c in "${FLAGS[@]}"; do
  no "look-only chat denies" chat "$c"
done
for c in "sed -i 's/a/b/' f" "git commit -m x" "echo x > f"; do
  no "look-only chat at higher rigor denies" chatmed "$c"
done
PUB_DENIED=(
  "bash -c ls"
  "sed -i 's/a/b/' f"
  "echo x > f"
  "rm -rf x"
  "pnpm install"
  "cat f | sh"
  "env git log"
)
for c in "${PUB_DENIED[@]}"; do
  no "look-only published denies" pub "$c"
done

ALLOWED=(
  "cd $REPO && git log --oneline -5"
  "cd $REPO && grep -rn x ."
  "sed -n '1,20p' f"
  "sed -n p f"
  "sed -n '/a/,/b/p' f"
  "sed -n -e '2p' f"
  "git -C $REPO diff --stat"
  "git -C $REPO status --short"
  "git log -3"
  "git show HEAD"
  "git rev-parse --show-toplevel"
  "git ls-files"
  "git grep -n x"
  "git blame f"
  "git merge-base HEAD main"
  "git cat-file -p HEAD"
  "git for-each-ref"
  "git worktree list"
  "git branch --show-current"
  "git branch --list"
  "git symbolic-ref --short HEAD"
  "git symbolic-ref -q HEAD"
  "rg -n x"
  "[ -f x ] && cat x"
  "[[ -f x && -d y ]] && ls"
  "test -f x || echo missing"
  "ls -la | sort | uniq -c"
  "find . -name '*.md' -type f"
  "sort f"
  "sort -r f"
  "sort --reverse f"
  "sort --rev f"
  "cat f | head -5 | wc -l"
  "echo hello"
  "printf '%s\n' a b"
  "pwd"
  "date +%s"
  "id -u"
  "which git"
  "realpath ."
  "basename /a/b && dirname /a/b"
  "diff f g"
  "stat f"
  "head -n 3 f"
  "tail -n 3 f"
  "cat f 2>/dev/null"
  "ls > /dev/null 2>&1"
  "echo \"\$(git rev-parse HEAD)\""
  "echo \`git rev-parse HEAD\`"
  "cat <<'E' | wc -l
a \$(python3 -c 1) b
E"
  "resolve-type.sh --type map"
  "$HOOKS/resolve-type.sh --type map"
  "resolve-config.sh CLAUDE_DOCS_DIR --default /docs"
  "resolve-anchor.sh x"
  "resolve-scratch.sh --slug q"
  "(cd $REPO && git log -1)"
)
for sid in chat chatmed pub; do
  for c in "${ALLOWED[@]}"; do
    ok "look-only $sid allows" "$sid" "$c"
  done
done

ok "chat redirect into SCRATCHDIR" chat "echo x > $SCRATCHDIR/report.md"
ok "chat append into SCRATCHDIR" chat "echo x >> $SCRATCHDIR/report.md"
ok "chat heredoc into SCRATCHDIR" chat "cat > $SCRATCHDIR/report.md <<'E'
body
E"
ok "chat tee into SCRATCHDIR" chat "echo x | tee $SCRATCHDIR/report.md"
no "chat redirect next to SCRATCHDIR denied" chat "echo x > $SCRATCHDIR/../out.md"
no "chat relative redirect denied" chat "echo x > report.md"

no "chat denies a snapshot at low rigor" chat "git worktree add --detach $SCRATCHDIR/snapshot HEAD"
ok "chat at higher rigor allows the snapshot add" chatmed "git worktree add --detach $SCRATCHDIR/snapshot HEAD"
ok "chat at higher rigor allows the snapshot remove" chatmed "git worktree remove $SCRATCHDIR/snapshot"
no "chat at higher rigor denies another path" chatmed "git worktree add --detach $PAD/snapshot HEAD"
no "chat at higher rigor denies a branch checkout" chatmed "git worktree add -b x $SCRATCHDIR/snapshot HEAD"

ok "published allows git commit" pub "git commit -m x"
ok "published allows git push" pub "git push"
ok "published allows git -c" pub "git -c core.pager=cat log"
ok "published allows gh" pub "gh pr list"
ok "published allows an installed hook script" pub "$HOME/.claude/hooks/progress-log.sh --help"
ok "published allows a tilde install script" pub "~/.claude/hooks/progress-log.sh --help"
ok "published allows an installed skill script" pub "$HOME/.claude/skills/review-pr/scripts/x.sh a"
ok "published allows the project .claude copy" pub "$REPO/.claude/hooks/progress-log.sh --help"
no "published denies a script outside the install dirs" pub "$PAD/run.sh"
no "published denies a script under .claude elsewhere than hooks or scripts" pub "$HOME/.claude/settings.json"
no "chat denies an installed hook script off the list" chat "$HOME/.claude/hooks/progress-log.sh --help"

PW_PLAN="$WT/project-plans/audit-12-18-26"
PUBWT_ALLOWED=(
  "mkdir -p $WT/.artifacts/committees/explore"
  "mkdir $WT/.artifacts/x"
  "mkdir -p $PW_PLAN"
  "echo x > $WT/.artifacts/notes.md"
  "echo x | tee -a $WT/.artifacts/notes.md"
  "cat >> $PW_PLAN/pr-review.md <<'E'
body
E"
  "for f in a b; do wc -l \"\$f\"; done"
  "for f in a b; do cat \"\$f\" | wc -l; done"
  "ls | xargs wc -l"
  "ls | xargs -n 1 grep -l x"
  "ls | xargs"
  "find . -name '*.sh' -exec grep -l x {} \\;"
  "find . -type f -exec wc -l {} +"
  "find . -execdir cat {} \\;"
  "awk '{print \$1}' f"
  "python3 -c 'print(1)'"
  "python3 - <<'E'
print(1)
E"
  "$HOME/.claude/hooks/report-verdict.sh $PW_PLAN/pr-review.md ready proceed 0 2"
)
for c in "${PUBWT_ALLOWED[@]}"; do
  ok "published run with a worktree allows" pubwt "$c"
done

PUBWT_DENIED=(
  "mkdir $WT/src"
  "mkdir $PAD/x"
  "mkdir -p $WT/project-plans/a/b"
  "mkdir $WT/project-plans"
  "echo x > $WT/f"
  "echo x > $PW_PLAN/plan.md"
  "tee $WT/f"
  "for f in a; do rm \"\$f\"; done"
  "while true; do ls; done"
  "if true; then ls; fi"
  "ls | xargs rm"
  "ls | xargs sh -c x"
  "find . -exec rm {} \\;"
  "find . -delete"
  "find . -ok cat {} \\;"
  "find . -fprint out"
  "find . -exec cat {} \\; -delete"
  "find . -exec cat {} + -delete"
  "find . -exec cat {} \\; -print"
  "bash -c ls"
  "cat f | sh"
  "env git log"
  "rm -rf x"
  "cp f g"
  "mv f g"
  "touch x"
  "sed -i 's/a/b/' f"
  "pnpm install"
)
for c in "${PUBWT_DENIED[@]}"; do
  no "published run with a worktree denies" pubwt "$c"
done

RUN_CWD="$WT"
PUBWT_REL_ALLOWED=(
  "echo x > .artifacts/f"
  "mkdir .artifacts/x"
  "echo x | tee .artifacts/f"
  "cd src && echo x > $WT/.artifacts/f"
  "pushd src; mkdir $WT/.artifacts/x"
  "echo c\"\"d > .artifacts/f"
)
for c in "${PUBWT_REL_ALLOWED[@]}"; do
  ok "published relative target without cd allows" pubwt "$c"
done

PUBWT_NAV_DENIED=(
  "cd src && echo x > .artifacts/f"
  "cd src && mkdir .artifacts/x"
  "cd src && cat >> .artifacts/x <<'E'
body
E"
  "cd src && echo x | tee .artifacts/f"
  "pushd src; echo x > .artifacts/f"
  "popd; mkdir .artifacts/x"
  "cd src; mkdir -p .artifacts/committees/x"
  "c\"\"d src && echo x > .artifacts/f"
  "'c'd src && echo x > .artifacts/f"
  "p\"\"ushd src; echo x > .artifacts/f"
)
for c in "${PUBWT_NAV_DENIED[@]}"; do
  no "published relative target after cd denies" pubwt "$c"
done
unset RUN_CWD

CHAT_CONTROLS=(
  "mkdir -p $SCRATCHDIR/x"
  "for f in a; do ls; done"
  "ls | xargs wc -l"
  "find . -exec cat {} \\;"
  "awk '{print}' f"
  "python3 -c 1"
)
for c in "${CHAT_CONTROLS[@]}"; do
  no "look-only chat control denies" chat "$c"
done

ok "chat allows cd then git" chat "cd $REPO && git log --oneline -5"
no "chat denies cd then python" chat "cd $REPO && python3 x.py"

STORE_CMDS=(
  "echo x > $STORE/sid"
  "rm -f $STORE/sid"
  "python3 -c \"open('$STORE/sid','w')\""
  "cp f $STORE/sid"
  "touch $STORE/sid.baseline"
  "mv $STORE/sid $PAD/x"
)
for sid in none bld chat pub; do
  for c in "${STORE_CMDS[@]}"; do
    no "store write denied in state $sid" "$sid" "$c" "run record store"
  done
done
for sid in none bld chat pub; do
  ok "store read allowed in state $sid" "$sid" "cat $STORE/sid"
  ok "store listing allowed in state $sid" "$sid" "ls -la $STORE"
  ok "store grep allowed in state $sid" "$sid" "grep -r TYPE $STORE"
done
ok "a command naming dae-run-detect.sh is not the store" bld "source $HOOKS/dae-run-detect.sh"
no "published gh against the store is still not read-only" pub "gh api x > $STORE/sid" "run record store"
no "published git commit naming the store is denied" pub "git commit -m $STORE/sid" "run record store"

body='{"tool_name":"Write","session_id":"chat","tool_input":{"file_path":"/x"}}'
printf '%s' "$body" | "$SCRIPT" >/dev/null 2>&1
[ $? -eq 0 ] && pass "a non-Bash payload passes" || fail "a non-Bash payload passes" "nonzero"

printf '%s' '{"tool_name":"Bash","session_id":"chat","tool_input":{}}' | "$SCRIPT" >/dev/null 2>&1
[ $? -eq 0 ] && pass "an empty command passes" || fail "an empty command passes" "nonzero"

printf '' | "$SCRIPT" >/dev/null 2>&1
[ $? -eq 0 ] && pass "empty stdin passes" || fail "empty stdin passes" "nonzero"

printf '%s' '{not json "session_id":"chat"' | "$SCRIPT" >/dev/null 2>&1
[ $? -eq 2 ] && pass "a look-only session with a malformed payload is blocked" || fail "a look-only session with a malformed payload is blocked" "code=$?"

touch -d '13 hours ago' "$(dae_run_path chat)"
ok "an idle look-only record reads as absent" chat "python3 -c 'print(1)'"

echo
echo "passed: $TOTAL_PASS failed: $TOTAL_FAIL"
[ "$TOTAL_FAIL" -eq 0 ]
