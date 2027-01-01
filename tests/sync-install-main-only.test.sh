#!/usr/bin/env bash
# Contract test: sync-install.sh installs only origin/main, under the install lock.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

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

TOP=$(mktemp -d) || exit 99
trap 'chmod -R u+w "$TOP" 2>/dev/null; rm -rf "$TOP"' EXIT
export TMPDIR="$TOP" HOME="$TOP/home" XDG_CONFIG_HOME="$TOP/home/.config" PYTHONDONTWRITEBYTECODE=1
guard "$TOP" "$HOME"
mkdir -p "$HOME"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
has()  { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1" "missing '$3' in: $2" ;; esac; }
there(){ [ -e "$2" ] && ok "$1" || bad "$1" "missing: $2"; }
gone() { [ ! -e "$2" ] && [ ! -L "$2" ] && ok "$1" || bad "$1" "present: $2"; }

git_() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }
push_all() { git_ "$1" add -A >/dev/null && git_ "$1" commit -qm "$2" >/dev/null && git_ "$1" push -q origin main 2>/dev/null; }

settings_src() { # <tui>
  printf '{\n  "permissions": {"allow": ["Bash(pnpm:*)"], "deny": ["Bash(rm:*)"]},\n  "tui": "%s"\n}\n' "$1"
}

# sets BASE REPO ORIGIN H
fixture() {
  BASE=$(mktemp -d); ORIGIN="$BASE/origin.git"; REPO="$BASE/repo"; H="$BASE/claude-home"
  guard "$H"
  git -c init.defaultBranch=main init -q --bare "$ORIGIN"
  git clone -q "$ORIGIN" "$REPO" 2>/dev/null
  git -C "$REPO" symbolic-ref HEAD refs/heads/main
  mkdir -p "$REPO/agent-agnostic/hooks" "$REPO/agent-agnostic/rules" "$REPO/agent-agnostic/skills/s1" \
           "$REPO/agent-specific/claude/hooks" "$REPO/agent-specific/antigravity/rules" "$REPO/docs"
  cp "$REPO_ROOT/agent-agnostic/hooks/sync-install.sh" "$REPO/agent-agnostic/hooks/sync-install.sh"
  cp "$REPO_ROOT/agent-specific/claude/hooks/install-lock.py" "$REPO/agent-specific/claude/hooks/install-lock.py"
  chmod +x "$REPO/agent-agnostic/hooks/sync-install.sh" "$REPO/agent-specific/claude/hooks/install-lock.py"
  echo a-v1 > "$REPO/agent-agnostic/rules/a.md"
  echo b-v1 > "$REPO/agent-agnostic/rules/b.md"
  echo s-v1 > "$REPO/agent-agnostic/skills/s1/SKILL.md"
  echo g-v1 > "$REPO/agent-specific/antigravity/rules/g.md"
  settings_src repo-value > "$REPO/agent-specific/claude/settings.json"
  echo note > "$REPO/docs/notes.md"
  echo '*.ignored' > "$REPO/.gitignore"
  push_all "$REPO" one
}

run() { # [sync args...] ; sets OUT ERR RC
  local e="$BASE/stderr"
  guard "$HOME" "$H"
  OUT=$(cd "$REPO" && timeout -k 5 "${RUN_TIMEOUT:-120}" bash agent-agnostic/hooks/sync-install.sh "$@" --no-caveman --home "$H" 2>"$e"); RC=$?
  ERR=$(cat "$e")
}

lock_check() { # <event> ; sets COUT
  guard "$HOME" "$H"
  COUT=$(printf '{"hook_event_name":"%s"}' "$1" | timeout 60 python3 "$REPO/agent-specific/claude/hooks/install-lock.py" --home "$H" check 2>&1)
}

jget() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2]))' "$1" "$2" 2>&1; }

jedit() { python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));exec(sys.argv[2]);json.dump(d,open(p,"w"),indent=2)' "$1" "$2"; }

snap() { # installed files only, notes folder left out
  ( cd "$1" && find . -path ./install-lock -prune -o -printf '%p %y %m\n' | sort &&
    find . -path ./install-lock -prune -o -type f -exec sha256sum {} + | sort )
}

refused() { # <label> <target flag> ; home must not exist before or after
  run "$2"
  [ "$RC" -ne 0 ] && ok "$1: refused" || bad "$1: refused" "exit 0: $OUT $ERR"
  gone "$1: nothing written to the home" "$H"
  gone "$1: nothing written under HOME" "$HOME/.claude"
}

control() { # <label>
  run --claude
  check "$1 control: clean checkout installs (exit)" "$RC" "0"
  check "$1 control: rule installed" "$(cat "$H/rules/a.md" 2>/dev/null)" "$(cat "$REPO/agent-agnostic/rules/a.md")"
}

echo "== refusals"
fixture
cp "$REPO/agent-agnostic/rules/a.md" "$BASE/keep"
echo local-edit >> "$REPO/agent-agnostic/rules/a.md"
refused "uncommitted edit" --claude
has "uncommitted edit: names the file" "$ERR" "a.md"
cp "$BASE/keep" "$REPO/agent-agnostic/rules/a.md"
control "uncommitted edit"

fixture
cp "$REPO/agent-specific/claude/settings.json" "$BASE/keep"
settings_src local-edit > "$REPO/agent-specific/claude/settings.json"
git_ "$REPO" add agent-specific/claude/settings.json
refused "staged edit in agent-specific" --claude
has "staged edit: names the file" "$ERR" "settings.json"
cp "$BASE/keep" "$REPO/agent-specific/claude/settings.json"
git_ "$REPO" add agent-specific/claude/settings.json
control "staged edit"

fixture
echo new > "$REPO/agent-agnostic/rules/untracked-one.md"
refused "untracked file" --claude
has "untracked file: names the file" "$ERR" "untracked-one.md"
rm "$REPO/agent-agnostic/rules/untracked-one.md"
control "untracked file"

fixture
echo x > "$REPO/agent-specific/claude/hooks/left.ignored"
check "ignored fixture: git really ignores it" "$(git -C "$REPO" status --porcelain)" ""
refused "ignored file" --claude
has "ignored file: names the file" "$ERR" "left.ignored"
rm "$REPO/agent-specific/claude/hooks/left.ignored"
control "ignored file"

fixture
echo a-v2 > "$REPO/agent-agnostic/rules/a.md"
git_ "$REPO" commit -qam unpushed
refused "unpushed commit" --claude
git_ "$REPO" push -q origin main 2>/dev/null
control "unpushed commit"

fixture
git clone -q "$ORIGIN" "$BASE/other" 2>/dev/null
echo a-v2 > "$BASE/other/agent-agnostic/rules/a.md"
push_all "$BASE/other" elsewhere
refused "behind origin (not yet fetched)" --claude
git_ "$REPO" pull -q --ff-only origin main >/dev/null 2>&1
control "behind origin"
check "behind origin control: newer rule installed" "$(cat "$H/rules/a.md" 2>/dev/null)" "a-v2"

fixture
mv "$ORIGIN" "$ORIGIN.away"
refused "unreachable origin" --claude
has "unreachable origin: says origin" "$ERR" "origin"
mv "$ORIGIN.away" "$ORIGIN"
control "unreachable origin"

fixture
run nosuchref..HEAD --claude
[ "$RC" -ne 0 ] && ok "bad range: refused" || bad "bad range: refused" "$OUT"
gone "bad range: nothing written to the home" "$H"
control "bad range"

fixture
echo local-edit >> "$REPO/agent-specific/antigravity/rules/g.md"
refused "antigravity target, uncommitted edit" --agy
git_ "$REPO" checkout -q -- agent-specific/antigravity/rules/g.md
run --agy
check "antigravity control: clean checkout installs" "$RC" "0"
there "antigravity control: rule installed" "$H/rules/a.md"
gone "antigravity target gets no install lock" "$H/install-lock"

for which in folder lockfile; do
  fixture
  mkdir -p "$H" "$BASE/elsewhere"
  if [ "$which" = folder ]; then
    ln -s "$BASE/elsewhere" "$H/install-lock"
  else
    mkdir -m 700 "$H/install-lock"; : > "$BASE/elsewhere/target"; ln -s "$BASE/elsewhere/target" "$H/install-lock/lock"
  fi
  before=$(snap "$H"; find "$BASE/elsewhere" -printf '%P %s\n' | sort)
  run --claude
  [ "$RC" -ne 0 ] && ok "linked $which: refused" || bad "linked $which: refused" "$OUT"
  check "linked $which: nothing written" "$(snap "$H"; find "$BASE/elsewhere" -printf '%P %s\n' | sort)" "$before"
  rm -rf "$H"
  control "linked $which"
done

echo "== what does not stop an install"
fixture
echo more >> "$REPO/docs/notes.md"
echo loose > "$REPO/loose.txt"
echo x > "$REPO/docs/left.ignored"
run --claude
check "edits outside the source folders: exit 0" "$RC" "0"
there "edits outside the source folders: installed" "$H/rules/a.md"

echo "== clean checkout"
fixture
run --claude
check "clean install: exit 0" "$RC" "0"
check "clean install: rule" "$(cat "$H/rules/a.md" 2>/dev/null)" "a-v1"
check "clean install: settings" "$(jget "$H/settings.json" 'd["tui"]')" "repo-value"
check "install-lock folder is 0700" "$(stat -c %a "$H/install-lock" 2>/dev/null)" "700"
gone "clean install: no unfinished" "$H/install-lock/unfinished"
check "record names HEAD" "$(jget "$H/install-lock/record.json" 'd["commit"]')" "$(git -C "$REPO" rev-parse HEAD)"
lock_check SessionStart
check "check right after install prints nothing (session start)" "$COUT" ""
lock_check Stop
check "check right after install prints nothing (end of turn)" "$COUT" ""
echo tampered > "$H/rules/a.md"
lock_check Stop
has "positive control: check does report a changed rule" "$COUT" "a.md"

echo "== range runs hand over the whole list"
fixture
run --claude
echo more >> "$REPO/docs/notes.md"; push_all "$REPO" docs-only
run HEAD~1..HEAD --claude
check "no changed units: exit 0" "$RC" "0"
check "no changed units: record moves to HEAD" "$(jget "$H/install-lock/record.json" 'd["commit"]')" "$(git -C "$REPO" rev-parse HEAD)"
check "no changed units: record holds every file" \
  "$(jget "$H/install-lock/record.json" 'all(k in d["files"] for k in ("rules/a.md","rules/b.md","skills/s1/SKILL.md","hooks/install-lock.py","settings.json"))')" "True"

echo "== a failing finish"
fixture
mv "$REPO/agent-specific/claude/hooks/install-lock.py" "$REPO/agent-specific/claude/hooks/install-lock-real.py"
cat > "$REPO/agent-specific/claude/hooks/install-lock.py" <<'EOF'
import os, runpy, sys
sys.dont_write_bytecode = True
if "finish" in sys.argv:
    sys.exit(1)
runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "install-lock-real.py"), run_name="__main__")
EOF
push_all "$REPO" stub
run --claude
there "failing finish: copies had run" "$H/rules/a.md"
check "failing finish: sync exits 1" "$RC" "1"

echo "== a sync that fails halfway"
if [ "$(id -u)" = 0 ]; then
  bad "halfway failure" "cannot be induced as root"
else
  fixture
  run --claude
  echo a-v2 > "$REPO/agent-agnostic/rules/a.md"
  mkdir -p "$REPO/agent-agnostic/agents"; echo x-v1 > "$REPO/agent-agnostic/agents/x.md"
  push_all "$REPO" two
  mkdir -p "$H/agents"; chmod 555 "$H/agents"
  run --claude
  [ "$RC" -ne 0 ] && ok "halfway: sync fails" || bad "halfway: sync fails" "$OUT"
  there "halfway: unfinished left" "$H/install-lock/unfinished"
  cp "$REPO/agent-agnostic/rules/a.md" "$H/rules/a.md"
  lock_check SessionStart
  has "halfway: session start says broke off" "$COUT" "broke off"
  lock_check Stop
  check "halfway: nothing old put over new" "$(cat "$H/rules/a.md")" "a-v2"
  chmod 755 "$H/agents"
  run --claude
  check "halfway: second sync exit 0" "$RC" "0"
  gone "halfway: unfinished cleared" "$H/install-lock/unfinished"
  check "halfway: file arrives" "$(cat "$H/agents/x.md" 2>/dev/null)" "x-v1"
  lock_check SessionStart
  check "halfway: check quiet afterwards" "$COUT" ""
fi

echo "== damaged settings.json with a last good copy"
for state in finished broke-off; do
  fixture
  run --claude
  jedit "$H/settings.json" 'd["model"]="opus"; d["permissions"]["allow"].append("Bash(mine:*)")'
  lock_check Stop
  there "$state: last good copy saved" "$H/install-lock/own/settings.json"
  [ "$state" = broke-off ] && : > "$H/install-lock/unfinished"
  printf '{"perm-DAMAGED' > "$H/settings.json"
  run --claude
  check "$state: install goes through" "$RC" "0"
  check "$state: user's model kept" "$(jget "$H/settings.json" 'd.get("model")')" "opus"
  check "$state: user's allow kept" "$(jget "$H/settings.json" '"Bash(mine:*)" in d["permissions"]["allow"]')" "True"
  has "$state: damaged file kept aside" "$(cat "$H"/install-lock/changed/*/settings.json 2>/dev/null)" "DAMAGED"
  gone "$state: no unfinished" "$H/install-lock/unfinished"
done

echo "== damaged or missing settings.json without a last good copy"
fixture
run --claude
rm -rf "$H/install-lock/own"
echo a-v2 > "$REPO/agent-agnostic/rules/a.md"; push_all "$REPO" two
cp "$H/settings.json" "$BASE/good.json"
printf '{"perm-DAMAGED' > "$H/settings.json"
before=$(snap "$H")
run --claude
[ "$RC" -ne 0 ] && ok "no good copy: refused" || bad "no good copy: refused" "$OUT"
check "no good copy: no installed file changed" "$(snap "$H")" "$before"
cp "$BASE/good.json" "$H/settings.json"
run --claude
check "no good copy control: repaired file installs" "$RC" "0"
check "no good copy control: new rule arrives" "$(cat "$H/rules/a.md")" "a-v2"
rm -rf "$H/install-lock/own"; rm "$H/settings.json"
run --claude
check "missing without a copy: exit 0" "$RC" "0"
check "missing without a copy: made from agentic's" "$(jget "$H/settings.json" 'd["tui"]')" "repo-value"

echo "== a deleted rule, no range"
fixture
run --claude
there "deleted rule control: installed first" "$H/rules/b.md"
git_ "$REPO" rm -q agent-agnostic/rules/b.md; push_all "$REPO" del
run --claude
check "deleted rule: exit 0" "$RC" "0"
gone "deleted rule: gone from rules/" "$H/rules/b.md"
there "deleted rule: other rule stays" "$H/rules/a.md"

echo "== settings changed in a commit older than the range"
fixture
run --claude
chmod 640 "$H/settings.json"
settings_src newer-value > "$REPO/agent-specific/claude/settings.json"; push_all "$REPO" settings
echo a-v2 > "$REPO/agent-agnostic/rules/a.md"; push_all "$REPO" rule
run HEAD~1..HEAD --claude
check "older settings change: exit 0" "$RC" "0"
check "older settings change: arrives" "$(jget "$H/settings.json" 'd["tui"]')" "newer-value"
check "merged settings keeps the installed mode" "$(stat -c %a "$H/settings.json")" "640"

echo "== a commit with no settings.json"
for mode in range full; do
  fixture
  run --claude
  jedit "$H/settings.json" 'd["model"]="opus"'
  cp "$H/settings.json" "$BASE/before.json"
  git_ "$REPO" rm -q agent-specific/claude/settings.json; push_all "$REPO" nosettings
  if [ "$mode" = range ]; then run HEAD~1..HEAD --claude; else run --claude; fi
  check "no source ($mode): exit 0" "$RC" "0"
  check "no source ($mode): installed settings stay" "$(cmp -s "$BASE/before.json" "$H/settings.json" && echo same)" "same"
done

echo "== --check stays offline and writes nothing"
fixture
run --claude
mv "$ORIGIN" "$ORIGIN.away"
settings_src edited-value > "$REPO/agent-specific/claude/settings.json"
echo a-edit > "$REPO/agent-agnostic/rules/a.md"
before=$(find "$H" -printf '%P %y %m %s %T@\n' | sort)
run --claude --check
has "--check: reports the edited settings" "$OUT $ERR" "STALE (claude): settings.json"
check "--check: writes nothing" "$(find "$H" -printf '%P %y %m %s %T@\n' | sort)" "$before"

echo "== a linked source file"
link_readme() {
  echo readme-v1 > "$REPO/docs/README.md"
  ln -s ../../docs/README.md "$REPO/agent-agnostic/hooks/README.md"
  push_all "$REPO" link
}
listed() { jget "$H/install-lock/record.json" '"hooks/README.md" in d["files"]'; }
installed() { # <label> <content>
  [ -f "$H/hooks/README.md" ] && [ ! -L "$H/hooks/README.md" ] && ok "$1: regular file" || bad "$1: regular file" "missing or a link"
  check "$1: target's content" "$(cat "$H/hooks/README.md" 2>/dev/null)" "$2"
  check "$1: in the record" "$(listed)" "True"
}
no_links() { check "$1: no link in the home" "$(find "$H" -type l)" ""; }
not_aside() { check "$1: not moved aside" "$(find "$H/install-lock" -path '*/changed/*' -name 'README.md*' 2>/dev/null)" ""; }

fixture
link_readme
run --claude
check "linked, full sync: exit 0" "$RC" "0"
installed "linked, full sync" "readme-v1"
no_links "linked, after finish"
lock_check SessionStart
check "linked: check prints nothing (session start)" "$COUT" ""
lock_check Stop
check "linked: check prints nothing (end of turn)" "$COUT" ""
no_links "linked, after check"
run --claude --check
check "linked: --check exit 0" "$RC" "0"
case "$OUT $ERR" in *STALE*) bad "linked: --check clean" "$OUT $ERR" ;; *) ok "linked: --check clean" ;; esac
run --claude
check "linked, second sync: exit 0" "$RC" "0"
installed "linked, second sync" "readme-v1"
not_aside "linked, second sync"

echo readme-v2 > "$REPO/docs/README.md"; push_all "$REPO" target-only
run --claude --check
has "linked: --check reports a changed target" "$OUT $ERR" "STALE"
has "linked: --check names it" "$OUT $ERR" "README.md"
run HEAD~1..HEAD --claude
check "target-only commit, ranged: exit 0" "$RC" "0"
installed "target-only commit, ranged" "readme-v2"
check "target-only commit, ranged: record names HEAD" "$(jget "$H/install-lock/record.json" 'd["commit"]')" "$(git -C "$REPO" rev-parse HEAD)"
not_aside "target-only commit, ranged"
no_links "linked, after ranged sync"
lock_check Stop
check "target-only commit, ranged: check prints nothing" "$COUT" ""

readme_aside() { # <label> <content>
  [ -n "$(find "$H/install-lock" -type f -path '*/changed/*/hooks/README.md' -exec grep -lxF -- "$2" {} + 2>/dev/null)" ] &&
    ok "$1: changed copy kept" || bad "$1: changed copy kept" "no kept copy holding $2"
}
told_put_back() { # <label> <output>
  has "$1: says put back" "${2,,}" "put back"
  has "$1: names the file" "$2" "hooks/README.md"
  has "$1: names the kept-copy folder" "$2" "install-lock/changed"
}

echo tampered > "$H/hooks/README.md"
run --claude --check
has "linked: --check reports an edited installed copy" "$OUT $ERR" "STALE"
has "linked: --check names the edited copy" "$OUT $ERR" "README.md"
lock_check Stop
no_links "linked, check over an edited copy"
installed "edited, end of turn" "readme-v2"
told_put_back "edited, end of turn" "$COUT"
readme_aside "edited, end of turn" tampered
lock_check Stop
check "edited, end of turn: then quiet" "$COUT" ""
rm -f "$H/hooks/README.md"
lock_check Stop
no_links "linked, check over a deleted copy"
installed "deleted" "readme-v2"
has "deleted: told" "$COUT" "hooks/README.md"

lock_check SessionStart
lock_check SessionStart
check "linked: nothing left to tell" "$COUT" ""
echo tampered-at-start > "$H/hooks/README.md"
lock_check SessionStart
installed "edited, session start" "readme-v2"
told_put_back "edited, session start" "$COUT"
readme_aside "edited, session start" tampered-at-start

chmod 755 "$H/hooks/README.md"
lock_check Stop
[ ! -x "$H/hooks/README.md" ] && ok "added can-run flag: removed" || bad "added can-run flag: removed"
has "added can-run flag: told" "$COUT" "hooks/README.md"

echo tampered-before-install > "$H/hooks/README.md"
run --claude
check "edited, next install: exit 0" "$RC" "0"
installed "edited, next install" "readme-v2"
told_put_back "edited, next install" "$OUT $ERR"
readme_aside "edited, next install" tampered-before-install

fixture
link_readme
run --claude
echo readme-v2 > "$REPO/docs/README.md"; push_all "$REPO" target-pushed
lock_check Stop
check "target pushed, not installed: end of turn quiet" "$COUT" ""
installed "target pushed, not installed" "readme-v1"
echo tampered > "$H/hooks/README.md"
lock_check Stop
installed "target pushed, then edited: installed version back" "readme-v1"
echo readme-uncommitted > "$REPO/docs/README.md"
lock_check Stop
check "uncommitted target: quiet" "$COUT" ""
installed "uncommitted target" "readme-v1"
echo tampered > "$H/hooks/README.md"
lock_check SessionStart
installed "uncommitted target, then edited: installed version back" "readme-v1"

fixture
link_readme
run --claude
blob=$(git -C "$REPO" rev-parse HEAD:agent-agnostic/hooks/README.md)
there "unreadable link fixture: blob is loose" "$REPO/.git/objects/${blob:0:2}/${blob:2}"
rm -f "$REPO/.git/objects/${blob:0:2}/${blob:2}"
git -C "$REPO" cat-file -e "$blob" 2>/dev/null && bad "unreadable link fixture: git cannot read it" || ok "unreadable link fixture: git cannot read it"
echo tampered > "$H/hooks/README.md"
echo tampered > "$H/rules/a.md"
lock_check Stop
has "unreadable link: names the README" "$COUT" "README.md"
check "unreadable link: other file still put back" "$(cat "$H/rules/a.md")" "a-v1"
no_links "unreadable link"

for kind in relative absolute; do
  for state in edited deleted; do
    label="outside link ($kind, $state)"
    fixture
    link_readme
    run --claude
    echo OUTSIDE-MARKER > "$BASE/outside.txt"
    if [ "$kind" = relative ]; then target=../../../outside.txt; else target="$BASE/outside.txt"; fi
    ln -sfn "$target" "$REPO/agent-agnostic/hooks/README.md"
    push_all "$REPO" outside-link
    check "$label fixture: link leads outside" "$(cat "$REPO/agent-agnostic/hooks/README.md")" "OUTSIDE-MARKER"
    jedit "$H/install-lock/record.json" "d['commit']='$(git -C "$REPO" rev-parse HEAD)'"
    if [ "$state" = edited ]; then echo tampered > "$H/hooks/README.md"; else rm "$H/hooks/README.md"; fi
    echo tampered > "$H/rules/a.md"
    lock_check Stop
    check "$label control: the check ran" "$(cat "$H/rules/a.md")" "a-v1"
    if [ "$state" = edited ]; then
      check "$label: nothing written for it" "$(cat "$H/hooks/README.md" 2>/dev/null)" "tampered"
    else
      gone "$label: nothing written for it" "$H/hooks/README.md"
    fi
    check "$label: outside text not in the home" "$(grep -rl OUTSIDE-MARKER "$H")" ""
    case "$COUT" in *OUTSIDE-MARKER*) bad "$label: outside text not in the output" "$COUT" ;; *) ok "$label: outside text not in the output" ;; esac
    no_links "$label"
  done
done

fixture
run --claude
link_readme
run HEAD~1..HEAD --claude
check "link added, ranged: exit 0" "$RC" "0"
installed "link added, ranged" "readme-v1"

fixture
link_readme
echo local-edit >> "$REPO/docs/README.md"
refused "linked target uncommitted" --claude
has "linked target uncommitted: names the file" "$ERR" "README.md"
git_ "$REPO" checkout -q -- docs/README.md
echo loose >> "$REPO/docs/notes.md"
run --claude
check "linked target control: unrelated docs edit installs" "$RC" "0"
installed "linked target control" "readme-v1"
before=$(snap "$H")
echo local-edit >> "$REPO/docs/README.md"
git_ "$REPO" add docs/README.md
run --claude
[ "$RC" -ne 0 ] && ok "linked target staged: refused" || bad "linked target staged: refused" "$OUT"
check "linked target staged: nothing written" "$(snap "$H")" "$before"

fixture
link_readme
ln -s ../../docs/nowhere.md "$REPO/agent-agnostic/rules/README.md"
push_all "$REPO" broken
run --claude
check "broken README.md link: exit 0" "$RC" "0"
gone "broken README.md link: not installed" "$H/rules/README.md"
check "broken README.md link: not in the record" "$(jget "$H/install-lock/record.json" '"rules/README.md" in d["files"]')" "False"
check "broken link control: good link listed" "$(listed)" "True"

echo "== a link not named README.md"
add_link() { # <path in repo> <link text>
  mkdir -p "$REPO/docs/skilldir" "$(dirname "$REPO/$1")"
  echo dir-v1 > "$REPO/docs/skilldir/SKILL.md"
  ln -s "$2" "$REPO/$1"
  push_all "$REPO" add-link
  check "$1 fixture: committed as a link" "$(git -C "$REPO" ls-files -s -- "$1" | cut -c1-6)" "120000"
}
drop_link() { rm "$REPO/$1"; push_all "$REPO" drop-link; }

while read -r flag path target label <&3; do
  fixture
  add_link "$path" "$target"
  refused "$label ($flag)" "$flag"
  has "$label ($flag): names the link" "$ERR" "${path##*/}"
  drop_link "$path"
  run "$flag"
  check "$label ($flag) control: link removed, installs (exit)" "$RC" "0"
  there "$label ($flag) control: rule installed" "$H/rules/a.md"
done 3<<'EOF'
--claude agent-agnostic/rules/linked-rule.md ../../docs/notes.md linked rule
--claude agent-agnostic/hooks/linked-hook.sh ../../docs/notes.md linked hook
--claude agent-agnostic/skills/s1/linked-extra.md ../../../docs/notes.md linked file inside a skill
--claude agent-agnostic/hooks/broken.md ../../docs/nowhere.md broken link
--claude agent-agnostic/skills/linked-dir ../../docs/skilldir linked directory
--claude agent-specific/claude/hooks/linked-claude.py ../../../docs/notes.md linked claude hook
--claude agent-specific/antigravity/rules/linked-agy.md ../../../docs/notes.md linked antigravity rule
--agy agent-specific/antigravity/rules/linked-agy.md ../../../docs/notes.md linked antigravity rule
--agy agent-agnostic/rules/linked-rule.md ../../docs/notes.md linked shared rule
EOF

fixture
link_readme
run --claude
check "installed home: first install" "$RC" "0"
echo a-v2 > "$REPO/agent-agnostic/rules/a.md"
add_link agent-agnostic/rules/linked-rule.md ../../docs/notes.md
before=$(snap "$H")
record=$(cat "$H/install-lock/record.json")
run --claude --check
has "installed home: --check still reports the changed rule" "$OUT $ERR" "STALE"
for range in "" HEAD~1..HEAD; do
  run ${range:+"$range"} --claude
  label="installed home${range:+, ranged}"
  [ "$RC" -ne 0 ] && ok "$label: refused" || bad "$label: refused" "exit 0: $OUT $ERR"
  has "$label: names the link" "$ERR" "linked-rule.md"
  check "$label: no installed file changed" "$(snap "$H")" "$before"
  check "$label: record unchanged" "$(cat "$H/install-lock/record.json")" "$record"
  gone "$label: no unfinished" "$H/install-lock/unfinished"
done
drop_link agent-agnostic/rules/linked-rule.md
run --claude
check "installed home control: link removed, installs (exit)" "$RC" "0"
check "installed home control: new rule arrives" "$(cat "$H/rules/a.md" 2>/dev/null)" "a-v2"

UNITS=(skills/s1 agents/planner)
unit_fixture() {
  fixture
  mkdir -p "$REPO/agent-agnostic/agents/planner" "$REPO/agent-agnostic/skills/s1/scripts" "$REPO/agent-agnostic/skills/s2"
  echo p-v1 > "$REPO/agent-agnostic/agents/planner/plan.md"
  echo run-v1 > "$REPO/agent-agnostic/skills/s1/scripts/run.sh"
  echo s2-v1 > "$REPO/agent-agnostic/skills/s2/SKILL.md"
  mkdir -p "$BASE/extdir"; echo ext > "$BASE/ext.txt"; echo in-dir > "$BASE/extdir/in.txt"
  push_all "$REPO" units
}
sync_as() { # <range|full>
  if [ "$1" = range ]; then run HEAD~1..HEAD --claude; else run --claude; fi
}
plant() { # <unit>
  local u="$H/$1"
  guard "$u"
  mkdir -p "$u/own/deeper" "$u/scripts"
  echo mine > "$u/mine.txt"; echo deep > "$u/own/deeper/deep.txt"; echo side > "$u/scripts/mine.sh"
  ln -s "$BASE/ext.txt" "$u/filelink"; ln -s "$BASE/extdir" "$u/dirlink"; ln -s "$BASE/nowhere" "$u/dangling"
}
user_file() { # <label> <path> <content>
  [ -f "$2" ] && [ ! -L "$2" ] && [ "$(cat "$2")" = "$3" ] && ok "$1" || bad "$1" "not the user's file: $2"
}
user_link() { # <label> <path> <target>
  [ -L "$2" ] && [ "$(readlink "$2")" = "$3" ] && ok "$1" || bad "$1" "not the user's link: $2"
}
intact() { # <label> <unit>
  local u="$H/$2"
  user_file "$1 $2: user file" "$u/mine.txt" mine
  user_file "$1 $2: file in user's subfolder" "$u/own/deeper/deep.txt" deep
  user_file "$1 $2: file beside agentic's in a subfolder" "$u/scripts/mine.sh" side
  user_link "$1 $2: file link" "$u/filelink" "$BASE/ext.txt"
  user_link "$1 $2: folder link" "$u/dirlink" "$BASE/extdir"
  user_link "$1 $2: dangling link" "$u/dangling" "$BASE/nowhere"
  check "$1 $2: link targets untouched" "$(cat "$BASE/ext.txt") $(find "$BASE/extdir" -type f -printf '%P ')$(cat "$BASE/extdir/in.txt")" "ext in.txt in-dir"
  gone "$1 $2: dangling target not created" "$BASE/nowhere"
}
USER_ONLY='dangling
dirlink
filelink
mine.txt
own/deeper/deep.txt
scripts/mine.sh'
only_user() { check "$1 $2: holds only the user's files" "$(find "$H/$2" ! -type d -printf '%P\n' 2>/dev/null | LC_ALL=C sort)" "$USER_ONLY"; }
kept() { cat "$H"/install-lock/changed/*/"$1" 2>/dev/null; }
copies() { find "$H/install-lock/changed" ! -type d 2>/dev/null; }

echo "== folder units: the user's files stay"
for mode in range full; do
  unit_fixture
  for u in "${UNITS[@]}"; do plant "$u"; done
  run --claude
  check "first install ($mode run follows): exit 0" "$RC" "0"
  for u in "${UNITS[@]}"; do intact "first install" "$u"; done
  check "first install: skill arrives" "$(cat "$H/skills/s1/SKILL.md" 2>/dev/null)" "s-v1"
  check "first install: agent file arrives" "$(cat "$H/agents/planner/plan.md" 2>/dev/null)" "p-v1"
  echo s-v2 > "$REPO/agent-agnostic/skills/s1/SKILL.md"
  echo p-v2 > "$REPO/agent-agnostic/agents/planner/plan.md"
  push_all "$REPO" update
  sync_as "$mode"
  check "later install ($mode): exit 0" "$RC" "0"
  for u in "${UNITS[@]}"; do intact "later install ($mode)" "$u"; done
  check "later install ($mode): new skill content" "$(cat "$H/skills/s1/SKILL.md" 2>/dev/null)" "s-v2"
  check "later install ($mode): new agent content" "$(cat "$H/agents/planner/plan.md" 2>/dev/null)" "p-v2"

  git_ "$REPO" rm -rq agent-agnostic/skills/s1 agent-agnostic/agents/planner; push_all "$REPO" drop-units
  sync_as "$mode"
  check "unit deleted ($mode): exit 0" "$RC" "0"
  for u in "${UNITS[@]}"; do
    intact "unit deleted ($mode)" "$u"
    only_user "unit deleted ($mode)" "$u"
  done
done

echo "== folder units: the user's file where agentic's goes"
unit_fixture
mkdir -p "$H/skills/s1" "$H/agents/planner"
echo mine-skill > "$H/skills/s1/SKILL.md"
ln -s "$BASE/ext.txt" "$H/agents/planner/plan.md"
run --claude
check "clash, no record: exit 0" "$RC" "0"
user_file "clash, no record: agentic's skill installed" "$H/skills/s1/SKILL.md" s-v1
user_file "clash, no record: agentic's agent file installed over a link" "$H/agents/planner/plan.md" p-v1
check "clash, no record: user's skill kept" "$(kept skills/s1/SKILL.md)" "mine-skill"
check "clash, no record: user's link kept" "$(kept agents/planner/plan.md)" "ext"
check "clash, no record: link target untouched" "$(cat "$BASE/ext.txt")" "ext"
has "clash, no record: says so" "$OUT $ERR" "kept a copy of"

for mode in range full; do
  unit_fixture
  mkdir -p "$H/skills/s1" "$H/agents/planner"
  echo mine-extra > "$H/skills/s1/extra.md"; echo mine-agent > "$H/agents/planner/extra.md"
  run --claude
  check "clash later ($mode): first install" "$RC" "0"
  user_file "clash later ($mode): user's skill file there first" "$H/skills/s1/extra.md" mine-extra
  user_file "clash later ($mode): user's agent file there first" "$H/agents/planner/extra.md" mine-agent
  echo theirs > "$REPO/agent-agnostic/skills/s1/extra.md"
  echo theirs > "$REPO/agent-agnostic/agents/planner/extra.md"
  push_all "$REPO" clash
  sync_as "$mode"
  check "clash later ($mode): exit 0" "$RC" "0"
  user_file "clash later ($mode): agentic's skill file installed" "$H/skills/s1/extra.md" theirs
  user_file "clash later ($mode): agentic's agent file installed" "$H/agents/planner/extra.md" theirs
  check "clash later ($mode): user's skill file kept" "$(kept skills/s1/extra.md)" "mine-extra"
  check "clash later ($mode): user's agent file kept" "$(kept agents/planner/extra.md)" "mine-agent"
  has "clash later ($mode): says so" "$OUT $ERR" "kept a copy of"
done

echo "== folder units: a file agentic deleted"
for mode in range full; do
  unit_fixture
  echo old > "$REPO/agent-agnostic/skills/s1/scripts/old.sh"
  echo old > "$REPO/agent-agnostic/agents/planner/old.md"
  push_all "$REPO" with-old
  mkdir -p "$H/skills/s1" "$H/agents/planner"
  echo mine > "$H/skills/s1/mine.txt"; echo mine > "$H/agents/planner/mine.txt"
  run --claude
  there "deleted file ($mode): skill file installed first" "$H/skills/s1/scripts/old.sh"
  there "deleted file ($mode): agent file installed first" "$H/agents/planner/old.md"
  git_ "$REPO" rm -q agent-agnostic/skills/s1/scripts/old.sh agent-agnostic/agents/planner/old.md; push_all "$REPO" del-old
  sync_as "$mode"
  check "deleted file ($mode): exit 0" "$RC" "0"
  gone "deleted file ($mode): skill file not left" "$H/skills/s1/scripts/old.sh"
  gone "deleted file ($mode): agent file not left" "$H/agents/planner/old.md"
  user_file "deleted file ($mode): user's skill file stays" "$H/skills/s1/mine.txt" mine
  user_file "deleted file ($mode): user's agent file stays" "$H/agents/planner/mine.txt" mine
done

echo "== folder units: carrying the user's files over fails"
if [ "$(id -u)" = 0 ]; then
  bad "carry-over failure" "cannot be induced as root"
else
  for u in "${UNITS[@]}"; do
    unit_fixture
    f=SKILL.md; v=s-v1
    [ "$u" = agents/planner ] && { f=plan.md; v=p-v1; }
    plant "$u"
    echo secret > "$H/$u/own/secret"; echo mine-main > "$H/$u/$f"
    shape() { find "$H/$u" -printf '%P %y %m %l\n' | LC_ALL=C sort; }
    chmod 000 "$H/$u/own/secret"
    before=$(shape)
    run --claude
    [ "$RC" -ne 0 ] && ok "carry fails $u: sync fails" || bad "carry fails $u: sync fails" "$OUT $ERR"
    check "carry fails $u: folder as it was" "$(shape)" "$before"
    chmod 644 "$H/$u/own/secret"
    intact "carry fails" "$u"
    user_file "carry fails $u: unreadable file content" "$H/$u/own/secret" secret
    user_file "carry fails $u: user's file at agentic's path" "$H/$u/$f" mine-main
    run --claude
    check "carry rerun $u: exit 0" "$RC" "0"
    intact "carry rerun" "$u"
    user_file "carry rerun $u: once unreadable file" "$H/$u/own/secret" secret
    user_file "carry rerun $u: agentic's installed" "$H/$u/$f" "$v"
    check "carry rerun $u: user's version kept" "$(kept "$u/$f" | sort -u)" "mine-main"
  done
fi

echo "== folder units: nothing of the user's, nothing copied"
unit_fixture
run --claude
check "no user files: exit 0" "$RC" "0"
case "$OUT $ERR" in *"kept a copy"*) bad "no user files: nothing said (first)" "$OUT $ERR" ;; *) ok "no user files: nothing said (first)" ;; esac
for mode in range full; do
  echo "s-$mode" > "$REPO/agent-agnostic/skills/s1/SKILL.md"; push_all "$REPO" "$mode"
  sync_as "$mode"
  check "no user files ($mode): exit 0" "$RC" "0"
  case "$OUT $ERR" in *"kept a copy"*) bad "no user files ($mode): nothing said" "$OUT $ERR" ;; *) ok "no user files ($mode): nothing said" ;; esac
done
check "no user files: nothing copied" "$(copies)" ""

unit_fixture
mkdir -p "$H/skills/s1" "$H/agents/planner"
echo s-v1 > "$H/skills/s1/SKILL.md"; echo p-v1 > "$H/agents/planner/plan.md"
run --claude
check "identical files: exit 0" "$RC" "0"
check "identical files: copied nowhere" "$(copies)" ""
case "$OUT $ERR" in *"kept a copy"*) bad "identical files: nothing said" "$OUT $ERR" ;; *) ok "identical files: nothing said" ;; esac

echo "== folder units: a whole unit deleted, no user file"
unit_fixture
run --claude
there "whole unit: skill installed first" "$H/skills/s2/SKILL.md"
there "whole unit: agent folder installed first" "$H/agents/planner/plan.md"
git_ "$REPO" rm -rq agent-agnostic/skills/s2 agent-agnostic/agents/planner; push_all "$REPO" drop-units
run HEAD~1..HEAD --claude
check "whole unit: exit 0" "$RC" "0"
gone "whole unit: skill folder removed" "$H/skills/s2"
gone "whole unit: agent folder removed" "$H/agents/planner"
there "whole unit: other skill stays" "$H/skills/s1/SKILL.md"

rich() {
  unit_fixture
  echo h-v1 > "$REPO/agent-agnostic/hooks/h.sh"
  echo x-v1 > "$REPO/agent-agnostic/agents/x.md"
  echo e-v1 > "$REPO/agent-agnostic/skills/s1/extra.sh"
  echo e-v1 > "$REPO/agent-agnostic/agents/planner/extra.md"
  mv "$REPO/agent-specific/claude/hooks/install-lock.py" "$REPO/agent-specific/claude/hooks/install-lock-real.py"
  cat > "$REPO/agent-specific/claude/hooks/install-lock.py" <<'EOF'
import os, runpy, sys
sys.dont_write_bytecode = True
if os.environ.get("FAILFINISH") and "finish" in sys.argv:
    sys.exit(1)
runpy.run_path(os.path.join(os.path.dirname(os.path.abspath(__file__)), "install-lock-real.py"), run_name="__main__")
EOF
  push_all "$REPO" rich
}
broke_off() { # <label>
  FAILFINISH=1 run --claude
  [ "$RC" -ne 0 ] && ok "$1: break-off fails" || bad "$1: break-off fails" "$OUT $ERR"
  there "$1: unfinished left" "$H/install-lock/unfinished"
}
start() { # <record|norecord> <label> ; leaves a broken-off install of the current source
  if [ "$1" = record ]; then
    run --claude; check "$2: first install" "$RC" "0"
    echo a-mid > "$REPO/agent-agnostic/rules/b.md"; push_all "$REPO" mid
    broke_off "$2"
  else
    broke_off "$2"
    gone "$2: no record" "$H/install-lock/record.json"
  fi
}
newver() { # <content> <installed path...>
  local v=$1 p; shift
  for p in "$@"; do echo "$v" > "$REPO/agent-agnostic/$p"; done
  push_all "$REPO" "$v"
}
said() { printf '%s\n%s\n' "$OUT" "$ERR" | grep 'kept a copy of'; }
named() { printf '%s\n%s\n' "$OUT" "$ERR" | grep 'install-lock/changed'; }
aside() { printf '%s\n%s\n' "$OUT" "$ERR" | grep 'moved aside'; }
quiet() { # <label>
  check "$1: nothing said" "$(said)" ""
  check "$1: nothing copied" "$(copies)" ""
}
scopies() { find "$H/install-lock/changed" -type f -name settings.json 2>/dev/null; }
settings_kept() { # <label> <file holding the expected bytes>
  local c hit=""
  for c in $(scopies); do cmp -s "$c" "$2" && hit=$c; done
  [ -n "$hit" ] && ok "$1: whole settings.json kept" || bad "$1: whole settings.json kept" "copies: $(scopies)"
  check "$1: copy mode 0600" "$([ -n "$hit" ] && stat -c %a "$hit")" "600"
  has "$1: settings.json named" "$(said)" "settings.json"
}
ro_changed() {
  guard "$H"
  mkdir -p -m 700 "$H/install-lock"
  mkdir -p "$H/install-lock/changed"; chmod 555 "$H/install-lock/changed"
}
rw_changed() { chmod 755 "$H/install-lock/changed"; }
failed() { [ "$RC" -ne 0 ] && [ "$RC" -ne 124 ] && ok "$1: install fails" || bad "$1: install fails" "rc=$RC $OUT $ERR"; }
no_tmp() { check "$1: no staged leftovers" "$(find "$H" -name '*.sync-tmp.*')" ""; }
EDITED="hooks/h.sh rules/a.md skills/s1/SKILL.md agents/planner/plan.md"

echo "== broke off, then a hand-edited agentic file"
for rec in record norecord; do
  for mode in full range; do
    l="broke off, edited ($rec, $mode)"
    rich
    start "$rec" "$l"
    for p in $EDITED; do echo "edit-$p" > "$H/$p"; done
    newver next $EDITED
    sync_as "$mode"
    check "$l: exit 0" "$RC" "0"
    for p in $EDITED; do
      check "$l: new version at $p" "$(cat "$H/$p" 2>/dev/null)" "next"
      check "$l: edit of $p kept" "$(kept "$p")" "edit-$p"
      has "$l: names $p" "$(said)" "$p"
    done
    has "$l: names the folder" "$(said)" "install-lock/changed/"
    gone "$l: unfinished cleared" "$H/install-lock/unfinished"
  done
done

echo "== an edited README.md whose source is a link"
for run_kind in "broke-off full" "broke-off range" "finished range"; do
  read -r state mode <<<"$run_kind"
  l="edited README ($state, $mode)"
  rich
  link_readme
  if [ "$state" = broke-off ]; then start record "$l"; else run --claude; check "$l: first install" "$RC" "0"; fi
  echo mine-readme > "$H/hooks/README.md"
  echo readme-v2 > "$REPO/docs/README.md"; push_all "$REPO" target
  sync_as "$mode"
  check "$l: exit 0" "$RC" "0"
  installed "$l" readme-v2
  check "$l: edit kept" "$(kept hooks/README.md)" "mine-readme"
  has "$l: named" "$(named)" "hooks/README.md"
done

shape_of() { find "$1" -printf '%P %y %m %s %T@ %l\n' | LC_ALL=C sort; }
link_away() { # <installed folder> <moved-to>
  guard "$H/$1"
  cp -a "$H/$1" "$2" && rm -rf "${H:?}/$1" && ln -s "$2" "$H/$1"
}

echo "== range install leaves a unit alone, the user's link sits at it"
for state in norecord broke-off; do
  l="linked unit ($state)"
  rich
  if [ "$state" = broke-off ]; then start record "$l"; else run --claude; check "$l: first install" "$RC" "0"; rm "$H/install-lock/record.json"; fi
  link_away skills/s1 "$BASE/linked-skill"
  link_away agents/planner "$BASE/linked-agent"
  before=$(shape_of "$BASE/linked-skill"; shape_of "$BASE/linked-agent")
  echo more >> "$REPO/docs/notes.md"; push_all "$REPO" docs-only
  run HEAD~1..HEAD --claude
  check "$l: exit 0" "$RC" "0"
  for u in "${UNITS[@]}"; do
    [ -d "$H/$u" ] && [ ! -L "$H/$u" ] && ok "$l: $u is a real folder" || bad "$l: $u is a real folder" "missing or a link"
    t="$BASE/linked-skill"; [ "$u" = agents/planner ] && t="$BASE/linked-agent"
    c=$(find "$H/install-lock/changed" -mindepth 2 -path "$H/install-lock/changed/*/$u" 2>/dev/null | head -n1)
    user_link "$l: link at $u kept as a link" "${c:-/nonexistent}" "$t"
    has "$l: names $u" "$(said)" "$u"
  done
  check "$l: agentic's skill" "$(cat "$H/skills/s1/SKILL.md" 2>/dev/null)" "s-v1"
  check "$l: agentic's skill script" "$(cat "$H/skills/s1/scripts/run.sh" 2>/dev/null)" "run-v1"
  check "$l: agentic's agent file" "$(cat "$H/agents/planner/plan.md" 2>/dev/null)" "p-v1"
  check "$l: link targets untouched" "$(shape_of "$BASE/linked-skill"; shape_of "$BASE/linked-agent")" "$before"
  no_tmp "$l"
done

for top in skills agents; do
  l="linked top folder $top"
  rich
  run --claude
  check "$l: first install" "$RC" "0"
  rm "$H/install-lock/record.json"
  link_away "$top" "$BASE/linked-top"
  before=$(shape_of "$BASE/linked-top")
  echo more >> "$REPO/docs/notes.md"; push_all "$REPO" docs-only
  run HEAD~1..HEAD --claude
  check "$l: exit 0" "$RC" "0"
  user_link "$l: top link stays" "$H/$top" "$BASE/linked-top"
  check "$l: target untouched" "$(shape_of "$BASE/linked-top")" "$before"
  check "$l: nothing copied" "$(copies | grep -v '/settings\.json$')" ""
  check "$l: nothing named" "$(said | grep -E 'skills|agents')" ""
done

echo "== broke off, then agentic drops the edited file"
DROPPED="hooks/h.sh rules/a.md skills/s1/extra.sh agents/planner/extra.md"
for mode in full range; do
  l="dropped after break-off ($mode)"
  rich
  start record "$l"
  for p in $DROPPED; do echo "edit-$p" > "$H/$p"; done
  for p in $DROPPED; do rm "$REPO/agent-agnostic/$p"; done
  push_all "$REPO" drop
  sync_as "$mode"
  check "$l: exit 0" "$RC" "0"
  for p in $DROPPED; do
    msg=said
    if [ "$mode" = full ]; then case "$p" in hooks/*|rules/*) msg=aside ;; esac; fi
    gone "$l: $p gone" "$H/$p"
    check "$l: edit of $p kept" "$(kept "$p")" "edit-$p"
    has "$l: names $p" "$($msg)" "$p"
  done

  l="dropped, no record ($mode)"
  rich
  start norecord "$l"
  for p in skills/s1/extra.sh agents/planner/extra.md; do echo "edit-$p" > "$H/$p"; done
  git_ "$REPO" rm -q agent-agnostic/skills/s1/extra.sh agent-agnostic/agents/planner/extra.md; push_all "$REPO" drop
  sync_as "$mode"
  check "$l: exit 0" "$RC" "0"
  for p in skills/s1/extra.sh agents/planner/extra.md; do
    user_file "$l: $p carried over" "$H/$p" "edit-$p"
  done
done

echo "== broke off, then settings.json"
hooked_src() {
  printf '{\n  "permissions": {"allow": ["Bash(pnpm:*)"], "deny": ["Bash(rm:*)"]},\n  "hooks": {"Notification": [{"hooks": [{"type": "command", "command": "echo agentic-hook"}]}]},\n  "tui": "repo-value"\n}\n' > "$REPO/agent-specific/claude/settings.json"
  push_all "$REPO" hooked
}
cmds='[h["command"] for g in d["hooks"]["Notification"] for h in g["hooks"]]'
for rec in record norecord; do
  for what in deny hook; do
    for mode in full range; do
      l="settings after break-off ($rec, $what, $mode)"
      rich
      if [ "$rec" = record ]; then run --claude; check "$l: first install" "$RC" "0"; fi
      hooked_src
      broke_off "$l"
      check "$l fixture: hook installed" "$(jget "$H/settings.json" "$cmds")" "['echo agentic-hook']"
      jedit "$H/settings.json" 'd["permissions"]["allow"].append("Bash(mine:*)")'
      if [ "$what" = deny ]; then
        jedit "$H/settings.json" 'd["permissions"]["deny"].append("Bash(hand:*)")'
      else
        jedit "$H/settings.json" 'd["hooks"]["Notification"][0]["hooks"][0]["command"]="echo hand"'
      fi
      cp "$H/settings.json" "$BASE/before.json"
      sync_as "$mode"
      check "$l: exit 0" "$RC" "0"
      settings_kept "$l" "$BASE/before.json"
      check "$l: agentic's deny" "$(jget "$H/settings.json" '"Bash(rm:*)" in d["permissions"]["deny"]')" "True"
      check "$l: agentic's hook" "$(jget "$H/settings.json" "$cmds")" "['echo agentic-hook']"
      check "$l: user's allow survives" "$(jget "$H/settings.json" '"Bash(mine:*)" in d["permissions"]["allow"]')" "True"
    done
  done
done

echo "== recorded commit cannot be read"
for mode in full range; do
  l="unreadable recorded commit ($mode)"
  rich
  run --claude
  jedit "$H/install-lock/record.json" 'd["commit"]="1234567890123456789012345678901234567890"'
  jedit "$H/settings.json" 'd["permissions"]["deny"].append("Bash(hand:*)")'
  cp "$H/settings.json" "$BASE/before.json"
  gone "$l fixture: no break-off" "$H/install-lock/unfinished"
  newver next rules/a.md
  sync_as "$mode"
  check "$l: exit 0" "$RC" "0"
  settings_kept "$l" "$BASE/before.json"
  check "$l: unedited rule copied" "$(kept rules/a.md)" "a-v1"
  has "$l: unedited rule named" "$(said)" "rules/a.md"
done

echo "== normal install copies no settings.json"
for edit in 'd["permissions"]["allow"].append("Bash(mine:*)")' 'd["model"]="opus"' 'd["tui"]="mine"'; do
  for mode in full range; do
    l="normal install ($mode, $edit)"
    rich
    run --claude
    jedit "$H/settings.json" "$edit"
    newver next rules/a.md
    sync_as "$mode"
    check "$l: exit 0" "$RC" "0"
    quiet "$l"
  done
done

echo "== settings.json copy cannot be made"
if [ "$(id -u)" = 0 ]; then
  echo "  SKIP  read-only folder has no effect as root"
else
  for state in broke-off norecord; do
    for mode in full range; do
      l="no settings copy ($state, $mode)"
      rich
      run --claude
      if [ "$state" = broke-off ]; then : > "$H/install-lock/unfinished"; else rm "$H/install-lock/record.json"; fi
      jedit "$H/settings.json" 'd["permissions"]["deny"].append("Bash(hand:*)")'
      cp "$H/settings.json" "$BASE/before.json"
      newver next $EDITED
      ro_changed
      before=$(snap "$H")
      sync_as "$mode"
      failed "$l"
      check "$l: no installed file changed" "$(snap "$H")" "$before"
      rw_changed
      sync_as "$mode"
      check "$l control: writable folder, exit 0" "$RC" "0"
      settings_kept "$l control" "$BASE/before.json"
    done
  done
fi

echo "== --check and settings repair, broke off or no record"
for rec in record norecord; do
  l="--check ($rec)"
  rich
  start "$rec" "$l"
  echo edit > "$H/rules/a.md"
  jedit "$H/settings.json" 'd["permissions"]["deny"].append("Bash(hand:*)")'
  newver next rules/a.md
  shot() { find "$H" -printf '%P %y %m %s %T@ %l\n' | LC_ALL=C sort; }
  before=$(shot)
  run --claude --check
  check "$l: writes nothing" "$(shot)" "$before"

  rm -rf "$H/install-lock/own" "$H/install-lock/changed"
  printf '{"perm-DAMAGED' > "$H/settings.json"
  before=$(snap "$H")
  run --claude
  failed "damaged settings ($rec)"
  check "damaged settings ($rec): no installed file changed" "$(snap "$H")" "$before"
  rm "$H/settings.json"
  run --claude
  check "missing settings ($rec): exit 0" "$RC" "0"
  check "missing settings ($rec): made from agentic's" "$(jget "$H/settings.json" 'd["tui"]')" "repo-value"
  check "missing settings ($rec): no settings copy" "$(scopies)" ""
done

echo "== broke off, unedited files"
for rec in record norecord; do
  for mode in full range; do
    l="unedited after break-off ($rec, $mode)"
    rich
    run --claude
    newver next $EDITED
    broke_off "$l"
    echo h-v1 > "$H/hooks/h.sh"; echo s-v1 > "$H/skills/s1/SKILL.md"
    [ "$rec" = norecord ] && { rm "$H/install-lock/record.json"; echo next > "$H/hooks/h.sh"; echo next > "$H/skills/s1/SKILL.md"; }
    cp "$H/settings.json" "$BASE/before.json"
    sync_as "$mode"
    check "$l: exit 0" "$RC" "0"
    for p in $EDITED; do check "$l: $p new" "$(cat "$H/$p" 2>/dev/null)" "next"; done
    check "$l: only settings.json copied" "$(copies | grep -v '/settings\.json$')" ""
    check "$l: no other file named" "$(said | grep -E 'rules/|hooks/|skills/|agents/')" ""
    settings_kept "$l" "$BASE/before.json"
  done
done

NAMES="rules/n.md hooks/h.sh agents/x.md skills/sn agents/planner"
inside() { case "$1" in skills/sn) echo skills/sn/SKILL.md ;; agents/planner) echo agents/planner/plan.md ;; *) echo "$1" ;; esac; }
ship_names() {
  mkdir -p "$REPO/agent-agnostic/skills/sn" "$REPO/agent-agnostic/agents/planner"
  local n; for n in $NAMES; do echo theirs > "$REPO/agent-agnostic/$(inside "$n")"; done
  push_all "$REPO" names
}
target_of() { case "$1" in filelink) echo "$BASE/ext.txt" ;; dirlink) echo "$BASE/extdir" ;; dangling) echo "$BASE/nowhere" ;; esac; }
plant_names() { # <kind>
  local n
  mkdir -p "$H/rules" "$H/hooks" "$H/agents" "$H/skills"
  mkdir -p "$BASE/extdir"; echo ext > "$BASE/ext.txt"; echo in-dir > "$BASE/extdir/in.txt"
  for n in $NAMES; do
    guard "$H/$n"
    if [ "$1" = file ]; then echo "mine-$n" > "$H/$n"; else ln -s "$(target_of "$1")" "$H/$n"; fi
  done
}
names_replaced() { # <label> <kind>
  local n c
  check "$1: exit 0" "$RC" "0"
  for n in $NAMES; do
    user_file "$1: agentic's at $n" "$H/$(inside "$n")" theirs
    [ -L "$H/$n" ] && bad "$1: $n no longer the link" || ok "$1: $n no longer the link"
    c=$(find "$H/install-lock/changed" -mindepth 2 -path "$H/install-lock/changed/*/$n" 2>/dev/null | head -n1)
    if [ "$2" = file ]; then
      check "$1: user's $n kept" "$(cat "$c" 2>/dev/null)" "mine-$n"
    else
      user_link "$1: link at $n kept as a link" "${c:-/nonexistent}" "$(target_of "$2")"
    fi
    has "$1: names $n" "$(said)" "$n"
  done
  check "$1: link targets untouched" "$(cat "$BASE/ext.txt") $(find "$BASE/extdir" -mindepth 1 -printf '%P ')$(cat "$BASE/extdir/in.txt")" "ext in.txt in-dir"
  gone "$1: dangling target not created" "$BASE/nowhere"
  no_tmp "$1"
}

echo "== the user's own file at a name agentic ships"
for kind in file filelink dangling dirlink; do
  fixture
  ship_names
  plant_names "$kind"
  run --claude
  names_replaced "own $kind, no record" "$kind"
  for mode in full range; do
    fixture
    plant_names "$kind"
    run --claude
    check "own $kind, record ($mode): first install" "$RC" "0"
    ship_names
    sync_as "$mode"
    names_replaced "own $kind, record ($mode)" "$kind"
  done
done

echo "== range install drops a name"
unlisted() { check "$1: not listed as the user's own" "$(jget "$H/install-lock/record.json" "'$2' in d.get('sourceless',[])")" "False"; }
dropped_ok() { # <label> <path> <content> [said|aside]
  check "$1: exit 0" "$RC" "0"
  gone "$1: file gone" "$H/$2"
  check "$1: copy kept" "$(kept "$2")" "$3"
  has "$1: named" "$(${4:-said})" "$2"
  no_tmp "$1"
  unlisted "$1" "$2"
}
rich
run --claude
echo mine > "$H/hooks/keepme.sh"
rm "$H/install-lock/record.json"
git_ "$REPO" rm -q agent-agnostic/hooks/h.sh; push_all "$REPO" drop
run HEAD~1..HEAD --claude
dropped_ok "range drop, no record" hooks/h.sh h-v1
has "range drop control: the record does list the user's own files" "$(cat "$H/install-lock/record.json")" "hooks/keepme.sh"

fixture
echo theirs > "$REPO/agent-agnostic/hooks/u.sh"; push_all "$REPO" add
git_ "$REPO" rm -q agent-agnostic/hooks/u.sh; push_all "$REPO" drop
mkdir -p "$H/hooks"; echo mine-u > "$H/hooks/u.sh"
run HEAD~1..HEAD --claude
dropped_ok "range drop of the user's own name" hooks/u.sh mine-u

for rec in record norecord; do
  l="range drop of a broken-off file ($rec)"
  rich
  [ "$rec" = record ] && run --claude
  newver only hooks/only.sh
  broke_off "$l"
  there "$l fixture: file installed" "$H/hooks/only.sh"
  git_ "$REPO" rm -q agent-agnostic/hooks/only.sh; push_all "$REPO" drop
  run HEAD~1..HEAD --claude
  dropped_ok "$l" hooks/only.sh only
done

for p in hooks/h.sh rules/a.md agents/x.md; do
  for kind in filelink dangling; do
    l="range drop of a name holding a $kind, $p"
    rich
    run --claude
    check "$l: first install" "$RC" "0"
    rm "$H/install-lock/record.json"
    t="$BASE/ext.txt"; [ "$kind" = dangling ] && t="$BASE/nowhere"
    guard "$H/$p"
    rm "${H:?}/$p"; ln -s "$t" "$H/$p"
    git_ "$REPO" rm -q "agent-agnostic/$p"; push_all "$REPO" drop
    run HEAD~1..HEAD --claude
    check "$l: exit 0" "$RC" "0"
    gone "$l: name gone" "$H/$p"
    c=$(find "$H/install-lock/changed" -mindepth 2 -path "$H/install-lock/changed/*/$p" 2>/dev/null | head -n1)
    user_link "$l: link kept as a link" "${c:-/nonexistent}" "$t"
    has "$l: named" "$(said)" "$p"
    check "$l: target untouched" "$(cat "$BASE/ext.txt")" "ext"
    gone "$l: dangling target not created" "$BASE/nowhere"
    no_tmp "$l"
  done
done

echo "== same content"
for mode in full range norecord; do
  l="same content ($mode)"
  fixture
  mkdir -p "$H/hooks" "$H/agents" "$REPO/agent-agnostic/agents"
  echo same > "$H/hooks/h.sh"; echo same > "$H/agents/x.md"
  if [ "$mode" != norecord ]; then run --claude; check "$l: first install" "$RC" "0"; fi
  newver same hooks/h.sh agents/x.md
  if [ "$mode" = range ]; then run HEAD~1..HEAD --claude; else run --claude; fi
  check "$l: exit 0" "$RC" "0"
  quiet "$l"

  fixture
  mkdir -p "$H/rules"
  echo same > "$BASE/same.txt"; ln -s "$BASE/same.txt" "$H/rules/n.md"
  if [ "$mode" != norecord ]; then run --claude; check "$l, link: first install" "$RC" "0"; fi
  newver same rules/n.md
  if [ "$mode" = range ]; then run HEAD~1..HEAD --claude; else run --claude; fi
  check "$l, link: exit 0" "$RC" "0"
  user_link "$l, link: kept" "$(find "$H/install-lock/changed" -path '*/rules/n.md' 2>/dev/null | head -n1)" "$BASE/same.txt"
  has "$l, link: named" "$(said)" "rules/n.md"
  check "$l, link: target untouched" "$(cat "$BASE/same.txt")" "same"
done

echo "== nothing edited, nothing said"
for mode in full range; do
  l="unedited update ($mode)"
  rich
  link_readme
  run --claude
  echo readme-v2 > "$REPO/docs/README.md"
  newver next $EDITED
  sync_as "$mode"
  check "$l: exit 0" "$RC" "0"
  check "$l: README updated" "$(cat "$H/hooks/README.md" 2>/dev/null)" "readme-v2"
  quiet "$l"
done

echo "== a named pipe at an agentic name"
put_pipe() { guard "$H/$1"; mkdir -p "$(dirname "$H/$1")"; rm -rf "${H:?}/$1"; mkfifo "$H/$1"; }
pipe_run() { # <label> <path> <full|range>
  RUN_TIMEOUT=60
  sync_as "$3"
  unset RUN_TIMEOUT
  [ "$RC" -ne 124 ] && [ "$RC" -ne 137 ] && ok "$1: does not hang" || bad "$1: does not hang" "rc=$RC"
  failed "$1"
  [ -p "$H/$2" ] && ok "$1: pipe left" || bad "$1: pipe left" "not a pipe: $H/$2"
  local unit=$2
  case "$2" in skills/*|agents/*/*|agents/planner) unit=$(echo "$2" | cut -d/ -f1,2) ;; esac
  printf '%s\n' "$ERR" | grep -qE "could not keep your files in ${unit//./\\.}( |\$)" &&
    ok "$1: says why" || bad "$1: says why" "no line 'could not keep your files in $unit' in: $ERR"
}
for p in $EDITED agents/x.md skills/s1 agents/planner; do
  rich
  put_pipe "$p"
  pipe_run "pipe, never installed, $p" "$p" full
done
for p in $EDITED agents/x.md; do
  rich
  run --claude
  : > "$H/install-lock/unfinished"
  put_pipe "$p"
  pipe_run "pipe after break-off, $p" "$p" full
done
for p in $EDITED; do
  rich
  run --claude
  rm "$H/install-lock/record.json"
  put_pipe "$p"
  newver next "$p"
  pipe_run "pipe, no record, range, $p" "$p" range
done
for p in rules/n.md hooks/h.sh agents/x.md; do
  for mode in full range; do
    fixture
    run --claude
    put_pipe "$p"
    mkdir -p "$REPO/agent-agnostic/agents"
    newver theirs "$p"
    pipe_run "pipe at a name new to the record, $p ($mode)" "$p" "$mode"
  done
done
for state in broke-off norecord; do
  fixture
  link_readme
  run --claude
  if [ "$state" = broke-off ]; then : > "$H/install-lock/unfinished"; else rm "$H/install-lock/record.json"; fi
  put_pipe hooks/README.md
  echo readme-v2 > "$REPO/docs/README.md"; push_all "$REPO" target
  pipe_run "pipe at README, range, $state" hooks/README.md range
done

echo "== a copy that cannot be made"
if [ "$(id -u)" = 0 ]; then
  echo "  SKIP  read-only folder has no effect as root"
else
  for state in norecord broke-off; do
    for p in $EDITED agents/x.md; do
      l="no copy ($state, $p)"
      rich
      if [ "$state" = broke-off ]; then run --claude; rm "$H/settings.json"; : > "$H/install-lock/unfinished"; fi
      mkdir -p "$(dirname "$H/$p")"; echo mine > "$H/$p"
      ro_changed
      run --claude
      failed "$l"
      user_file "$l: user's file as it was" "$H/$p" mine
      rw_changed
      run --claude
      check "$l control: writable folder, exit 0" "$RC" "0"
      check "$l control: copy kept" "$(kept "$p")" "mine"
    done
  done
  for kind in file filelink dangling dirlink; do
    l="no copy, own $kind"
    fixture
    ship_names
    plant_names "$kind"
    ro_changed
    run --claude
    failed "$l"
    for n in $NAMES; do
      if [ "$kind" = file ]; then user_file "$l: $n as it was" "$H/$n" "mine-$n"
      else user_link "$l: $n as it was" "$H/$n" "$(target_of "$kind")"; fi
    done
    check "$l: nothing new in the linked folder" "$(find "$BASE/extdir" -mindepth 1 -printf '%P ')" "in.txt "
    rw_changed
  done
  fixture
  ship_names
  mkdir -p "$H/hooks" "$BASE/extdir"; ln -s "$BASE/extdir" "$H/hooks/h.sh"
  ro_changed
  run --claude
  failed "no copy, folder link at a hook only"
  user_link "no copy, folder link at a hook only: link as it was" "$H/hooks/h.sh" "$BASE/extdir"
  check "no copy, folder link at a hook only: folder stays empty" "$(find "$BASE/extdir" -mindepth 1)" ""
  rw_changed
  for p in hooks/h.sh rules/a.md agents/x.md; do
    l="no copy, dropped $p"
    rich
    run --claude
    check "$l: first install" "$RC" "0"
    echo mine > "$H/$p"
    git_ "$REPO" rm -q "agent-agnostic/$p"; push_all "$REPO" drop
    ro_changed
    run HEAD~1..HEAD --claude
    failed "$l"
    user_file "$l: user's file as it was" "$H/$p" mine
    rw_changed
    run HEAD~1..HEAD --claude
    check "$l control: writable folder, exit 0" "$RC" "0"
    gone "$l control: file gone" "$H/$p"
    check "$l control: copy kept" "$(kept "$p")" "mine"
  done
fi

echo "== antigravity target as before"
fixture
mkdir -p "$H/rules" "$BASE/extdir"; echo in-dir > "$BASE/extdir/in.txt"
echo mine > "$H/rules/g.md"; ln -s "$BASE/extdir" "$H/rules/a.md"
run --agy
failed "antigravity: folder link at a new name"
has "antigravity: says verify failed" "$ERR" "verify failed"
check "antigravity: linked folder holds the staged file beside the user's" \
  "$(find "$BASE/extdir" -mindepth 1 -printf '%P\n' | sed 's/\.sync-tmp\.[0-9][0-9]*$/.sync-tmp.N/' | LC_ALL=C sort)" "$(printf 'a.md.sync-tmp.N\nin.txt')"
check "antigravity: staged file is agentic's" "$(cat "$BASE"/extdir/a.md.sync-tmp.* 2>/dev/null)" "a-v1"
check "antigravity: user's file in the folder untouched" "$(cat "$BASE/extdir/in.txt")" "in-dir"
check "antigravity: user's file replaced as before" "$(cat "$H/rules/g.md" 2>/dev/null)" "g-v1"
user_link "antigravity: folder link stays" "$H/rules/a.md" "$BASE/extdir"
gone "antigravity: no copies, no install lock" "$H/install-lock"
check "antigravity: no message" "$(said)" ""

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
