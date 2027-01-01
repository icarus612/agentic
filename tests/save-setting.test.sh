#!/usr/bin/env bash
# Contract test: save-setting.sh writes one allowed env.<name> into the main checkout's settings.local.json.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/skills/dae/scripts/save-setting.sh"
RESOLVE="$REPO_ROOT/agent-agnostic/hooks/resolve-config.sh"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }

TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT

export HOME="$TMP/home"
mkdir -p "$HOME"
export GIT_CONFIG_NOSYSTEM=1 GIT_CEILING_DIRECTORIES="$TMP"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE

N=0
new_repo() {
  N=$((N+1)); R="$TMP/repo$N"; L="$R/.claude/settings.local.json"
  git init -q -b main "$R"
  printf '.claude/settings.local.json\n' > "$R/.gitignore"
  git -C "$R" add .gitignore
  git -C "$R" commit -qm init
}

put_local() { mkdir -p "$R/.claude"; printf '%s\n' "$1" > "$L"; }

run_in() {
  local dir="$1"; shift
  (cd "$dir" && "$SCRIPT" "$@") >"$TMP/out" 2>"$TMP/err"
  RC=$?
}
run() { run_in "$R" "$@"; }

jget() {
  python3 -I -c 'import json,sys
d = json.load(open(sys.argv[1]))
for k in sys.argv[2:]:
    d = d[k]
print(d if isinstance(d, str) else json.dumps(d, sort_keys=True))' "$@" 2>/dev/null
}

snapshot() { (cd "$R" && find . -path ./.git -prune -o -print | LC_ALL=C sort && find . -path ./.git -prune -o -type f -exec cksum {} + | LC_ALL=C sort); }

saves() { # label name value
  run "$2" "$3"
  check "$1: exit 0" "$RC" "0"
  check "$1: value stored as given" "$(jget "$L" env "$2")" "$3"
}

refused() { # label args...
  local label="$1" before after; shift
  before=$(snapshot)
  run "$@"
  after=$(snapshot)
  if [ "$RC" -ne 0 ] && [ "$RC" -ne 126 ] && [ "$RC" -ne 127 ]; then ok "$label: exits non-zero"
  else bad "$label: exits non-zero" "rc=$RC"; fi
  [ -s "$TMP/err" ] && ok "$label: says why on stderr" || bad "$label: says why on stderr" "stderr empty"
  check "$label: nothing written or created" "$after" "$before"
}

echo "save-setting contract"

[ -f "$SCRIPT" ] && ok "script exists" || bad "script exists" "$SCRIPT"
[ -x "$SCRIPT" ] && ok "script is executable" || bad "script is executable" "$SCRIPT"

new_repo
saves "control" CLAUDE_STATUS_PAGE true
check "control: ignored by the repo's own .gitignore" "$(git -C "$R" check-ignore .claude/settings.local.json)" ".claude/settings.local.json"

GOOD=(
  "CLAUDE_STATUS_PAGE true" "CLAUDE_STATUS_PAGE false"
  "CLAUDE_GH_AUTO_DELETE true" "CLAUDE_GH_AUTO_DELETE false"
  "CLAUDE_DOCS_DIR documentation"
  "CLAUDE_PROJECT_PLANS_DIR plans/here"
  "CLAUDE_WORKFLOWS_DIR .trees"
  "CLAUDE_DOCS_PUBLISH confluence:SPACE"
)
for pair in "${GOOD[@]}"; do
  new_repo
  saves "good $pair" "${pair%% *}" "${pair#* }"
  check "good ${pair%% *}: the JSON value is a string" \
    "$(python3 -I -c 'import json,sys; print(type(json.load(open(sys.argv[1]))["env"][sys.argv[2]]).__name__)' "$L" "${pair%% *}" 2>/dev/null)" "str"
done

new_repo
put_local '{"env":{"KEEP":"1"}}'
for v in yes True TRUE 1 'true '; do
  refused "CLAUDE_STATUS_PAGE '$v'" CLAUDE_STATUS_PAGE "$v"
  refused "CLAUDE_GH_AUTO_DELETE '$v'" CLAUDE_GH_AUTO_DELETE "$v"
done
for name in CLAUDE_DOCS_DIR CLAUDE_PROJECT_PLANS_DIR CLAUDE_WORKFLOWS_DIR; do
  refused "$name web address" "$name" "https://example.invalid/docs"
  refused "$name publish scheme" "$name" "confluence:SPACE"
done
refused "CLAUDE_DOCS_PUBLISH plain word" CLAUDE_DOCS_PUBLISH docs
refused "CLAUDE_DOCS_PUBLISH unknown scheme" CLAUDE_DOCS_PUBLISH "wiki:SPACE"

for pair in "CLAUDE_STATUS_PAGE true" "CLAUDE_GH_AUTO_DELETE true" "CLAUDE_DOCS_DIR documentation" \
            "CLAUDE_PROJECT_PLANS_DIR plans" "CLAUDE_WORKFLOWS_DIR .trees" "CLAUDE_DOCS_PUBLISH confluence:SPACE"; do
  name="${pair%% *}"; good="${pair#* }"
  refused "$name empty value" "$name" ""
  refused "$name newline" "$name" "$good"$'\n'"x"
  refused "$name trailing newline" "$name" "$good"$'\n'
  refused "$name carriage return" "$name" "$good"$'\r'
done

for name in CLAUDE_BASE_BRANCH CLAUDE_HOTFIX_MAIN_AUTHORIZED CLAUDE_SCRATCH_DIR CLAUDE_OTHER PATH; do
  refused "name $name" "$name" true
done

refused "no arguments"
refused "one argument" CLAUDE_STATUS_PAGE
refused "three arguments" CLAUDE_STATUS_PAGE true extra

new_repo
refused "bad value with no .claude/" CLAUDE_STATUS_PAGE maybe
[ ! -e "$R/.claude" ] && ok "refusal creates no .claude/" || bad "refusal creates no .claude/" "exists"

new_repo
put_local '{"permissions":{"allow":["Bash(ls:*)"],"deny":[]},"model":"x","n":3,"flag":false,"nil":null,"env":{"OTHER":"kept","CLAUDE_STATUS_PAGE":"false"}}'
cp "$L" "$TMP/orig.json"
run CLAUDE_STATUS_PAGE true
check "merge: exit 0" "$RC" "0"
check "merge: only env.CLAUDE_STATUS_PAGE differs" \
  "$(python3 -I -c 'import json,sys
a = json.load(open(sys.argv[1])); b = json.load(open(sys.argv[2]))
a["env"]["CLAUDE_STATUS_PAGE"] = "true"
print("same" if a == b else "differs")' "$TMP/orig.json" "$L" 2>/dev/null)" "same"

notice() { cat "$TMP/out" "$TMP/err" | grep -cF 'hides the env blocks'; }

new_repo
run CLAUDE_STATUS_PAGE true
check "notice: printed when the file is new" "$(( $(notice) > 0 ))" "1"
run CLAUDE_GH_AUTO_DELETE true
check "notice: second write exits 0" "$RC" "0"
check "notice: absent once env exists" "$(notice)" "0"
check "second write keeps the first value" "$(jget "$L" env CLAUDE_STATUS_PAGE)" "true"

new_repo
put_local '{"model":"x"}'
run CLAUDE_STATUS_PAGE true
check "notice: printed when an existing file gets its first env" "$(( $(notice) > 0 ))" "1"
check "first env: other key kept" "$(jget "$L" model)" "x"

new_repo
put_local '{"env":{}}'
run CLAUDE_STATUS_PAGE true
check "notice: absent when env is already there but empty (exit 0)" "$RC" "0"
check "notice: absent when env is already there but empty" "$(notice)" "0"

new_repo
put_local '{"env":{"KEEP":"1"}}'
chmod 640 "$L"
run CLAUDE_STATUS_PAGE true
check "mode: write succeeded" "$(jget "$L" env CLAUDE_STATUS_PAGE)" "true"
check "mode: existing file mode kept" "$(stat -c %a "$L")" "640"
check "mode: no temporary file left beside it" "$(ls -A "$R/.claude")" "settings.local.json"

for body in 'not json {' '' '[]' '"text"' '{"env":[]}' '{"env":"x"}' '{"env":null}'; do
  new_repo
  put_local "$body"
  refused "bad file '$body'" CLAUDE_STATUS_PAGE true
done

new_repo
mkdir -p "$R/.claude"
printf '{"env":{}}\n' > "$TMP/target$N.json"
ln -s "$TMP/target$N.json" "$L"
refused "symlinked file" CLAUDE_STATUS_PAGE true
check "symlinked file: target untouched" "$(cat "$TMP/target$N.json")" '{"env":{}}'
[ -L "$L" ] && ok "symlinked file: still a symlink" || bad "symlinked file: still a symlink" "replaced"

new_repo
: > "$R/.gitignore"
refused "file not ignored" CLAUDE_STATUS_PAGE true

new_repo
put_local '{"env":{}}'
git -C "$R" add -f .claude/settings.local.json
git -C "$R" commit -qm tracked
refused "tracked file" CLAUDE_STATUS_PAGE true

R="$TMP/nogit"; L="$R/.claude/settings.local.json"
mkdir -p "$R"
printf '.claude/settings.local.json\n' > "$R/.gitignore"
refused "no git repo" CLAUDE_STATUS_PAGE true

new_repo
git -C "$R" worktree add -q -b feature/x "$TMP/wt$N"
WT="$TMP/wt$N"
run_in "$WT" CLAUDE_STATUS_PAGE true
check "from a linked worktree: exit 0" "$RC" "0"
check "from a linked worktree: written in the main checkout" "$(jget "$L" env CLAUDE_STATUS_PAGE)" "true"
[ ! -e "$WT/.claude" ] && ok "from a linked worktree: nothing written there" || bad "from a linked worktree: nothing written there" "$WT/.claude exists"
refused "CLAUDE_WORKFLOWS_DIR with a linked worktree" CLAUDE_WORKFLOWS_DIR .trees
saves "CLAUDE_DOCS_DIR with a linked worktree" CLAUDE_DOCS_DIR documentation
WTBEFORE=$(find "$WT" -type f -exec cksum {} + | LC_ALL=C sort)
run_in "$WT" CLAUDE_WORKFLOWS_DIR .trees
check "CLAUDE_WORKFLOWS_DIR from inside the worktree: refused" "$(( RC != 0 && RC != 126 && RC != 127 ))" "1"
check "CLAUDE_WORKFLOWS_DIR from inside the worktree: worktree unchanged" "$(find "$WT" -type f -exec cksum {} + | LC_ALL=C sort)" "$WTBEFORE"
git -C "$R" worktree remove --force "$WT"
saves "CLAUDE_WORKFLOWS_DIR once the worktree is gone" CLAUDE_WORKFLOWS_DIR .trees

new_repo
mkdir -p "$R/.claude"
printf '{"env":{"CLAUDE_STATUS_PAGE":"false"}}\n' > "$R/.claude/settings.json"
git -C "$R" add .claude/settings.json
git -C "$R" commit -qm pushed
git -C "$R" worktree add -q -b feature/y "$TMP/wt$N"
WT="$TMP/wt$N"
run CLAUDE_STATUS_PAGE true
check "over pushed false: exit 0" "$RC" "0"
check "over pushed false: no other file changed" "$(git -C "$R" status --porcelain)" ""
V=$("$RESOLVE" CLAUDE_STATUS_PAGE --default unset --root "$R" 2>"$TMP/src")
check "main root: value" "$V" "true"
grep -qF "(source: $R/.claude/settings.local.json)" "$TMP/src" && ok "main root: source is the local file" || bad "main root: source is the local file" "$(cat "$TMP/src")"
V=$("$RESOLVE" CLAUDE_STATUS_PAGE --default unset --root "$WT" 2>"$TMP/src")
check "worktree root: value" "$V" "false"
grep -qF "(source: $WT/.claude/settings.json)" "$TMP/src" && ok "worktree root: source is its tracked file" || bad "worktree root: source is its tracked file" "$(cat "$TMP/src")"

new_repo
mkdir -p "$HOME/.claude"
printf '{"env":{"CLAUDE_STATUS_PAGE":"true"}}\n' > "$HOME/.claude/settings.json"
V=$("$RESOLVE" CLAUDE_STATUS_PAGE --default unset --root "$R" 2>"$TMP/src")
check "home only: value" "$V" "true"
grep -qF "(source: $HOME/.claude/settings.json)" "$TMP/src" && ok "home only: source is the home file" || bad "home only: source is the home file" "$(cat "$TMP/src")"
HBEFORE=$(cksum "$HOME/.claude/settings.json")
run CLAUDE_STATUS_PAGE false
check "home file: write exits 0" "$RC" "0"
check "home file: untouched" "$(cksum "$HOME/.claude/settings.json")" "$HBEFORE"

tree() { find "$@" -print | LC_ALL=C sort; find "$@" -type f -exec cksum {} + | LC_ALL=C sort; }

not_a_tree() { # label checkout entry watched-dirs...
  local label="$1" dir="$2" entry="$3" before after; shift 3
  check "$label control: first worktree entry" \
    "$(git -C "$dir" worktree list --porcelain | head -n 1)" "worktree $entry"
  check "$label control: entry is not a work tree" \
    "$(git -C "$entry" rev-parse --is-inside-work-tree 2>/dev/null)" "false"
  check "$label control: settings file is ignored" \
    "$(git -C "$dir" check-ignore .claude/settings.local.json)" ".claude/settings.local.json"
  before=$(tree "$@")
  run_in "$dir" CLAUDE_STATUS_PAGE true
  after=$(tree "$@")
  check "$label: exit 1" "$RC" "1"
  check "$label: stderr message" "$(cat "$TMP/err")" \
    "save-setting: $entry is not a work tree (a submodule, separate git dir or bare repo), so a value saved there would never be read"
  check "$label: nothing written or created" "$after" "$before"
}

new_repo; SUBSRC="$R"
new_repo; SUPER="$R"
git -C "$SUPER" -c protocol.file.allow=always submodule --quiet add "$SUBSRC" sub
git -C "$SUPER" commit -qm submodule
not_a_tree "A1 submodule" "$SUPER/sub" "$SUPER/.git/modules/sub" "$SUPER"

SUBWT="$TMP/subwt"
git -C "$SUPER/sub" worktree add -q -b feature/s "$SUBWT"
not_a_tree "A2 linked worktree of a submodule" "$SUBWT" "$SUPER/.git/modules/sub" "$SUPER" "$SUBWT"

SEP="$TMP/separate"; SEPGIT="$TMP/separate.git"
git init -q -b main --separate-git-dir "$SEPGIT" "$SEP"
printf '.claude/settings.local.json\n' > "$SEP/.gitignore"
git -C "$SEP" add .gitignore
git -C "$SEP" commit -qm init
not_a_tree "A3 separate git dir" "$SEP" "$SEPGIT" "$SEP" "$SEPGIT"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
