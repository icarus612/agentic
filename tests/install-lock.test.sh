#!/usr/bin/env bash
# Contract test for install-lock.py; every repo, origin and home is a throwaway.

set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-specific/claude/hooks/install-lock.py"

REAL_HOME="$(getent passwd "$(id -u)" | cut -d: -f6)"
[ -n "$REAL_HOME" ] || { echo "ABORT: cannot find the real home" >&2; exit 1; }
REAL_HOME="$(realpath -m "$REAL_HOME")"
MAIN=$$
trap 'exit 1' TERM

guard() {
  local p; p=$(realpath -m "$1")
  case "$p" in
    "$REAL_HOME"|"$REAL_HOME/.claude"|"$REAL_HOME/.claude/"*)
      echo "ABORT: refusing to run against the real home: $p" >&2
      kill -TERM "$MAIN"; exit 1 ;;
  esac
}

TMP="$(mktemp -d)" || exit 1
cleanup() { chmod -R u+rwX "$TMP" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

export HOME="$TMP/fakehome"
mkdir -p "$HOME"
guard "$HOME"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

PASS=0; FAIL=0; CASES=0
ok()    { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()   { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check() { [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
has()   { [[ "${2,,}" == *"${3,,}"* ]] && ok "$1" || bad "$1" "missing '$3' in: $2"; }
hasnt() { [[ "${2,,}" != *"${3,,}"* ]] && ok "$1" || bad "$1" "unexpected '$3' in: $2"; }
quiet() { [ -z "$OUT" ] && ok "$1" || bad "$1" "expected no output, got: $OUT"; }
same()  { cmp -s "$2" "$3" && ok "$1" || bad "$1" "$2 differs from $3"; }
differ(){ cmp -s "$2" "$3" && bad "$1" "$2 still equals $3" || ok "$1"; }
there() { [ -e "$2" ] || [ -L "$2" ] && ok "$1" || bad "$1" "missing: $2"; }
gone()  { [ ! -e "$2" ] && [ ! -L "$2" ] && ok "$1" || bad "$1" "still there: $2"; }
case_() { CASES=$((CASES+1)); printf '\n[%s] %s\n' "$CASES" "$1"; }

cat > "$TMP/jedit.py" <<'PY'
import json, sys
path, code = sys.argv[1], sys.argv[2]
with open(path) as f:
    d = json.load(f)
exec(code)
with open(path, "w") as f:
    f.write(json.dumps(d, indent=2) + "\n")
PY
jedit() { python3 "$TMP/jedit.py" "$1" "$2"; }
jget()  { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(eval(sys.argv[2]))' "$1" "$2" 2>&1; }

il() { guard "$HOME"; guard "$H"; python3 "$SCRIPT" --home "$H" "$@"; }

# chk <SessionStart|Stop> : sets OUT, ERR, RC, SM (systemMessage), CTX (additionalContext)
chk() {
  guard "$HOME"; guard "$H"
  OUT=$(printf '{"hook_event_name":"%s"}' "$1" | python3 "$SCRIPT" check --home "$H" 2>"$TMP/err"); RC=$?
  ERR=$(cat "$TMP/err")
  printf '%s\n%s\n' "$OUT" "$ERR" >> "$W/outputs.log"
  [ "$RC" -eq 0 ] || bad "check exits 0 ($1)" "rc=$RC err=$ERR"
  SM=$(field systemMessage); CTX=$(field hookSpecificOutput additionalContext)
}
field() {
  [ -n "$OUT" ] || return 0
  printf '%s' "$OUT" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except ValueError:
    print("NOT-JSON"); sys.exit()
for k in sys.argv[1:]:
    d = d.get(k, {}) if isinstance(d, dict) else {}
print(d if isinstance(d, str) else "")' "$@"
}

SRC='{
  "permissions": {
    "allow": ["Bash(agentic-one:*)", "Bash(agentic-two:*)"],
    "deny": ["Read(./made-up-a)", "Bash(made-up-deny:*)"],
    "ask": ["Bash(made-up-ask:*)"],
    "defaultMode": "default"
  },
  "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "made-up-stop"}]}]},
  "tui": "repo-tui",
  "plain": "v1",
  "env": {"AGENTIC": "1"}
}'

commit_push() {
  git -C "$R" add -A && git -C "$R" commit -qm "$1" && git -C "$R" push -q origin HEAD:main
}

# new_world [nosettings] : fresh bare origin, clone R, empty home H. History: empty root, then files.
NW=0
new_world() {
  NW=$((NW+1)); W="$TMP/w$NW"; R="$W/repo"; H="$W/home"
  mkdir -p "$W" "$H"; guard "$H"
  git init -q --bare -b main "$W/origin.git"
  git clone -q "$W/origin.git" "$R" 2>/dev/null
  git -C "$R" symbolic-ref HEAD refs/heads/main
  git -C "$R" commit -q --allow-empty -m root
  EMPTY_COMMIT=$(git -C "$R" rev-parse HEAD)
  mkdir -p "$R/agent-agnostic/rules" "$R/agent-agnostic/hooks" "$R/agent-agnostic/skills/demo" \
           "$R/agent-agnostic/agents" "$R/agent-specific/claude" "$R/docs"
  printf 'alpha rule text\n' > "$R/agent-agnostic/rules/alpha.md"
  printf 'beta rule text\n'  > "$R/agent-agnostic/rules/beta.md"
  printf '#!/bin/sh\necho made-up\n' > "$R/agent-agnostic/hooks/guard.sh"
  chmod 755 "$R/agent-agnostic/hooks/guard.sh"
  printf 'demo skill\n'   > "$R/agent-agnostic/skills/demo/SKILL.md"
  printf 'folder notes\n' > "$R/agent-agnostic/skills/demo/AGENTS.md"
  printf 'made-up worker\n' > "$R/agent-agnostic/agents/worker.md"
  printf 'doc one\n' > "$R/docs/page.md"
  [ "${1:-}" = nosettings ] || printf '%s\n' "$SRC" > "$R/agent-specific/claude/settings.json"
  commit_push files
}

make_list() {
  git -C "$R" ls-files -- agent-agnostic agent-specific/claude/settings.json | while IFS= read -r p; do
    case "$p" in
      */AGENTS.md) ;;
      agent-specific/claude/settings.json) printf '%s\tsettings.json\n' "$p" ;;
      *) printf '%s\t%s\n' "$p" "${p#agent-agnostic/}" ;;
    esac
  done > "$W/list"
}
copy_install() {
  local src dst
  while IFS=$'\t' read -r src dst; do
    mkdir -p "$H/$(dirname "$dst")"; cp -p "$R/$src" "$H/$dst"
  done < "$W/list"
}
# run_finish <list-file> : begin + finish on one locked descriptor; sets IRC, IOUT
run_finish() {
  mkdir -p -m 700 "$H/install-lock"
  IOUT=$( exec 9>>"$H/install-lock/lock"
          il begin --lock-fd 9 2>&1 || exit 7
          il finish --lock-fd 9 --repo "$R" < "$1" 2>&1 ); IRC=$?
}
install_now() {
  make_list
  mkdir -p -m 700 "$H/install-lock"
  IOUT=$( exec 9>>"$H/install-lock/lock"
          il begin --lock-fd 9 2>&1 || exit 7
          copy_install
          il finish --lock-fd 9 --repo "$R" < "$W/list" 2>&1 ); IRC=$?
}
installed_world() {
  new_world "${1:-}"; install_now
  [ "$IRC" -eq 0 ] && [ -f "$H/install-lock/record.json" ] || bad "fixture install" "rc=$IRC $IOUT"
}
customize() {
  jedit "$H/settings.json" 'd["model"]="user-model"; d["tui"]="user-tui"; d["env"]["MADE_UP_TOKEN"]="sk-made-up-SECRET-123"; d["permissions"]["allow"].append("Bash(user-added:*)")'
}

kept() { # kept <path-suffix> <content-file>
  local f
  while IFS= read -r f; do cmp -s "$f" "$2" && return 0; done \
    < <(find "$H/install-lock/changed" -type f -path "*/$1" 2>/dev/null)
  return 1
}
kept_ok()  { kept "$2" "$3" && ok "$1" || bad "$1" "no kept copy of $2 matching $3"; }
n_changed(){ find "$H/install-lock/changed" \( -type f -o -type l \) 2>/dev/null | wc -l | tr -d ' '; }
n_old()    { find "$H/install-lock/own/settings-old" -type f 2>/dev/null | wc -l | tr -d ' '; }
snapshot() {
  ( cd "$H" && find . -path ./install-lock -prune -o -printf '%y %m %p %l\n' | sort
    find . -path ./install-lock -prune -o -type f -print0 | sort -z | xargs -0 -r sha256sum )
}

echo "install-lock.py contract"

case_ "a changed, deleted or mode-flipped installed file is put back, told, and the changed copy kept"
installed_world
A="$H/rules/alpha.md"; SA="$R/agent-agnostic/rules/alpha.md"
for spec in "added:alpha rule texts" "removed:alpha rule tex" "swapped:alpha rule txet"; do
  printf '%s\n' "${spec#*:}" > "$A"; cp "$A" "$W/changed-copy"
  chk Stop
  same "letter ${spec%%:*}: put back" "$A" "$SA"
  has "letter ${spec%%:*}: told put back" "$SM" "put back"
  has "letter ${spec%%:*}: names the file" "$SM" "alpha.md"
  kept_ok "letter ${spec%%:*}: changed copy kept" rules/alpha.md "$W/changed-copy"
done
rm "$H/rules/beta.md"; chk Stop
same "deleted file put back" "$H/rules/beta.md" "$R/agent-agnostic/rules/beta.md"
has "deleted file told" "$SM" "beta.md"
printf '#!/bin/sh\necho tampered\n' > "$H/hooks/guard.sh"; cp "$H/hooks/guard.sh" "$W/changed-hook"; chk Stop
same "changed hook put back" "$H/hooks/guard.sh" "$R/agent-agnostic/hooks/guard.sh"
has "changed hook told" "$SM" "guard.sh"
kept_ok "changed hook copy kept" hooks/guard.sh "$W/changed-hook"
chmod 644 "$H/hooks/guard.sh"; chk Stop
[ -x "$H/hooks/guard.sh" ] && ok "lost can-run flag restored" || bad "lost can-run flag restored"
has "lost can-run flag told" "$SM" "guard.sh"
chmod 755 "$H/rules/alpha.md"; chk Stop
[ ! -x "$A" ] && ok "gained can-run flag removed" || bad "gained can-run flag removed"
has "gained can-run flag told" "$SM" "alpha.md"

case_ "no change: no output; moved main or edited repo tree without install changes nothing"
installed_world
before=$(snapshot)
chk Stop; quiet "unchanged install, end of turn"
chk SessionStart; quiet "unchanged install, session start"
printf 'alpha newer on main\n' > "$R/agent-agnostic/rules/alpha.md"; commit_push newer
chk Stop; quiet "main moved, end of turn"
printf 'alpha uncommitted edit\n' > "$R/agent-agnostic/rules/alpha.md"
chk Stop; quiet "working tree edited, end of turn"
check "home unchanged" "$(snapshot)" "$before"

case_ "newer origin/main: one line per session start until installed; docs-only change: none"
installed_world
printf 'alpha v2\n' > "$R/agent-agnostic/rules/alpha.md"; commit_push rule-v2
git clone -q "$W/origin.git" "$W/other"
printf 'unfetched\n' > "$W/other/docs/unfetched.md"
git -C "$W/other" add -A; git -C "$W/other" commit -qm unfetched; git -C "$W/other" push -q origin HEAD:side
ref=$(git -C "$R" rev-parse refs/remotes/origin/main)
for n in 1 2; do
  chk SessionStart
  has "session start $n says not installed yet" "$CTX" "not installed yet"
  has "session start $n names the sync" "$CTX" "sync-install.sh"
done
chk Stop; quiet "none at end of turn"
check "nothing installed" "$(cat "$H/rules/alpha.md")" "alpha rule text"
check "nothing fetched" "$(git -C "$R" rev-parse refs/remotes/origin/main)" "$ref"
git -C "$R" rev-parse -q --verify refs/remotes/origin/side >/dev/null \
  && bad "no other branch fetched" || ok "no other branch fetched"
install_now
check "install of v2 succeeds" "$IRC" "0"
chk SessionStart; quiet "no line after the install"
printf 'doc two\n' > "$R/docs/page.md"; mkdir -p "$R/tests"; printf 'x\n' > "$R/tests/x.sh"
printf 'notes v2\n' > "$R/agent-agnostic/skills/demo/AGENTS.md"; commit_push docs-only
chk SessionStart; quiet "docs/tests/AGENTS.md only: no line"

case_ "new files are moved aside; synced, .trash and sourceless files are not"
new_world
mkdir -p "$H/rules" "$H/skills/synced" "$H/skills/.trash"
printf 'mine before install\n' > "$H/rules/mine.md"
install_now
check "first install succeeds" "$IRC" "0"
mkdir -p "$H/skills/newskill" "$H/agents" "$H/hooks"
printf 'n1\n' > "$H/rules/new.md"; printf 'n2\n' > "$H/skills/newskill/SKILL.md"
printf 'n3\n' > "$H/hooks/new.sh"; printf 'n4\n' > "$H/agents/new.md"
printf 's\n' > "$H/skills/synced/s.md"; printf 't\n' > "$H/skills/.trash/t.md"
printf 'k\n' > "$H/rules/.gitkeep"
cp "$H/rules/new.md" "$W/new-copy"
chk Stop
for f in rules/new.md skills/newskill/SKILL.md hooks/new.sh agents/new.md; do gone "moved aside: $f" "$H/$f"; done
has "told moved aside" "$SM" "moved aside"
has "names a moved file" "$SM" "new.md"
kept_ok "moved file kept" rules/new.md "$W/new-copy"
there "skills/synced untouched" "$H/skills/synced/s.md"
there "skills/.trash untouched" "$H/skills/.trash/t.md"
there "sourceless file untouched" "$H/rules/mine.md"
there ".gitkeep untouched" "$H/rules/.gitkeep"

case_ "a weakened safety part of settings.json is put back and told"
installed_world
S="$H/settings.json"; cp -p "$S" "$W/pristine"
put_back() { # put_back <label> <edit> <expr> <expected>
  cp "$W/pristine" "$S"; jedit "$S" "$2"; local n; n=$(n_changed)
  chk Stop
  check "$1: restored" "$(jget "$S" "$3")" "$4"
  has "$1: told" "$SM" "put back"
  [ "$(n_changed)" -gt "$n" ] && ok "$1: changed copy kept" || bad "$1: changed copy kept"
}
DENY="['Read(./made-up-a)', 'Bash(made-up-deny:*)']"
put_back "removed deny line" 'd["permissions"]["deny"].pop()' 'd["permissions"]["deny"]' "$DENY"
put_back "removed ask line" 'd["permissions"]["ask"]=[]' 'd["permissions"]["ask"]' "['Bash(made-up-ask:*)']"
put_back "added deny line" 'd["permissions"]["deny"].append("Bash(extra:*)")' 'd["permissions"]["deny"]' "$DENY"
put_back "added ask line" 'd["permissions"]["ask"].append("Bash(extra:*)")' 'd["permissions"]["ask"]' "['Bash(made-up-ask:*)']"
put_back "removed agentic allow line" 'd["permissions"]["allow"].remove("Bash(agentic-two:*)")' \
  'sorted(d["permissions"]["allow"])' "['Bash(agentic-one:*)', 'Bash(agentic-two:*)']"
put_back "changed hook entry" 'd["hooks"]["Stop"][0]["hooks"][0]["command"]="other"' \
  'd["hooks"]["Stop"][0]["hooks"][0]["command"]' "made-up-stop"
put_back "removed hook entry" 'd["hooks"]={}' 'd["hooks"]["Stop"][0]["hooks"][0]["command"]' "made-up-stop"
put_back "disableAllHooks true" 'd["disableAllHooks"]=True' '"disableAllHooks" in d' "False"
put_back "defaultMode bypassPermissions" 'd["permissions"]["defaultMode"]="bypassPermissions"' \
  'd["permissions"].get("defaultMode") == "bypassPermissions"' "False"
has "put back names the older copies" "$SM" "settings-old"

case_ "allowed settings edits are left alone with no message"
installed_world
S="$H/settings.json"; cp -p "$S" "$W/pristine"
left_alone() { # left_alone <label> <edit>
  cp "$W/pristine" "$S"; jedit "$S" "$2"; cp "$S" "$W/edited"
  chk Stop
  quiet "$1: no message"
  same "$1: file untouched" "$S" "$W/edited"
}
left_alone "added allow line" 'd["permissions"]["allow"].append("Bash(user:*)")'
left_alone "changed model" 'd["model"]="m"'
left_alone "changed tui" 'd["tui"]="u"'
left_alone "removed tui" 'del d["tui"]'
left_alone "changed ordinary key" 'd["env"]["AGENTIC"]="2"'
left_alone "removed ordinary key" 'del d["plain"]'
left_alone "another defaultMode" 'd["permissions"]["defaultMode"]="plan"'
left_alone "disableAllHooks false" 'd["disableAllHooks"]=False'
left_alone "extra hook event" 'd["hooks"]["UserOnly"]=[{"hooks":[]}]'
left_alone "reordered deny list" 'd["permissions"]["deny"].reverse()'
cp "$W/pristine" "$S"
python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));open(sys.argv[1],"w").write(json.dumps(d))' "$S"
cp "$S" "$W/edited"; chk Stop
quiet "different layout: no message"; same "different layout: file untouched" "$S" "$W/edited"
jedit "$S" 'd["permissions"]["deny"]=[]'; chk Stop
has "control: the same setup does report a removed deny" "$SM" "put back"

case_ "cut, empty, list or missing settings.json: last good copy back, damaged file kept"
installed_world
S="$H/settings.json"; customize; chk Stop
for kind in cut empty list gone; do
  case $kind in
    cut)   head -c 40 "$S" > "$W/damaged"; cp "$W/damaged" "$S" ;;
    empty) : > "$W/damaged"; : > "$S" ;;
    list)  printf '[1, 2]\n' > "$W/damaged"; cp "$W/damaged" "$S" ;;
    gone)  rm "$S" ;;
  esac
  chk Stop
  check "$kind: model back" "$(jget "$S" 'd["model"]')" "user-model"
  check "$kind: tui back" "$(jget "$S" 'd["tui"]')" "user-tui"
  check "$kind: env back" "$(jget "$S" 'd["env"]["MADE_UP_TOKEN"]')" "sk-made-up-SECRET-123"
  check "$kind: added allow back" "$(jget "$S" '"Bash(user-added:*)" in d["permissions"]["allow"]')" "True"
  has "$kind: told last good copy" "$SM" "last good copy"
  [ "$kind" = gone ] || kept_ok "$kind: damaged file kept" settings.json "$W/damaged"
done

case_ "a last good copy lacking a deny line is restored with it"
installed_world
S="$H/settings.json"; chk Stop
jedit "$H/install-lock/own/settings.json" 'd["permissions"]["deny"].pop(); d["model"]="from-copy"'
printf '{ broken' > "$S"; chk Stop
check "came from the copy" "$(jget "$S" 'd["model"]')" "from-copy"
check "deny line is there again" "$(jget "$S" '"Bash(made-up-deny:*)" in d["permissions"]["deny"]')" "True"

case_ "half-written file whole at the second read is left alone; swap_in keeps a good file"
installed_world
S="$H/settings.json"; chk Stop
cp "$S" "$W/late"; jedit "$W/late" 'd["model"]="late-model"'
printf '{ "half' > "$S"
printf '{"hook_event_name":"Stop"}' | il check > "$W/bg.out" 2>&1 &
bg=$!
sleep 0.4
cp "$W/late" "$S"
wait "$bg"; check "check exits 0" "$?" "0"
OUT=$(cat "$W/bg.out"); quiet "no message"
same "the finished file is left alone" "$S" "$W/late"
cat > "$W/swap.py" <<'PY'
import importlib.util, os, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("install_lock", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
from pathlib import Path
d = Path(sys.argv[2]); d.mkdir()
t = d / "settings.json"
t.write_bytes(b"good")
print("damaged-case", mod.swap_in(t, b"copy", b"bad"), t.read_bytes().decode())
print("missing-case", mod.swap_in(t, b"copy", None), t.read_bytes().decode())
print("match-case", mod.swap_in(t, b"copy", b"good"), t.read_bytes().decode())
t.unlink()
print("absent-case", mod.swap_in(t, b"fresh", None), t.read_bytes().decode(), oct(t.stat().st_mode & 0o777))
print("left", sorted(os.listdir(d)))
PY
guard "$W"
res=$(python3 "$W/swap.py" "$SCRIPT" "$W/swapdir" 2>&1)
has "good file kept (expected damaged bytes)" "$res" "damaged-case False good"
has "good file kept (expected missing)" "$res" "missing-case False good"
has "control: matching bytes are replaced" "$res" "match-case True copy"
has "control: missing file is created 0600" "$res" "absent-case True fresh 0o600"
has "no temp file left behind" "$res" "left ['settings.json']"

case_ "{}: safety parts back, user copy among older copies, five older copies kept"
installed_world
S="$H/settings.json"; customize; chk Stop
printf '{}\n' > "$S"; chk Stop
check "deny back" "$(jget "$S" 'd["permissions"]["deny"]')" "$DENY"
check "ask back" "$(jget "$S" 'd["permissions"]["ask"]')" "['Bash(made-up-ask:*)']"
check "agentic allow back" "$(jget "$S" '"Bash(agentic-one:*)" in d["permissions"]["allow"]')" "True"
check "hooks back" "$(jget "$S" '"Stop" in d["hooks"]')" "True"
has "told" "$SM" "put back"
found=no
for f in "$H"/install-lock/own/settings-old/*.json; do
  [ "$(jget "$f" '(d["model"], d["env"]["MADE_UP_TOKEN"], "Bash(user-added:*)" in d["permissions"]["allow"])')" \
    = "('user-model', 'sk-made-up-SECRET-123', True)" ] && found=yes
done
check "user copy is among the older copies" "$found" "yes"
for i in 1 2 3 4 5 6 7; do jedit "$S" "d['model']='m$i'"; chk Stop; done
check "five older copies" "$(n_old)" "5"

case_ "damaged file while unfinished or while git fails: copy back, nothing else changed"
for why in unfinished gitfails; do
  installed_world
  S="$H/settings.json"; customize; chk Stop
  if [ "$why" = unfinished ]; then : > "$H/install-lock/unfinished"; else mv "$R/.git" "$W/dotgit"; fi
  printf 'tampered\n' > "$H/rules/alpha.md"; printf 'n\n' > "$H/rules/new.md"
  printf '{ broken' > "$S"; chk Stop
  check "$why: copy back" "$(jget "$S" 'd["model"]')" "user-model"
  has "$why: told" "$SM" "last good copy"
  check "$why: rule not touched" "$(cat "$H/rules/alpha.md")" "tampered"
  there "$why: new file not moved" "$H/rules/new.md"
  if [ "$why" = unfinished ]; then rm "$H/install-lock/unfinished"; else mv "$W/dotgit" "$R/.git"; fi
  chk Stop
  check "$why: control, rule put back afterwards" "$(cat "$H/rules/alpha.md")" "alpha rule text"
done

case_ "no last good copy, or a damaged one: nothing changes, told"
for why in absent damaged; do
  installed_world
  S="$H/settings.json"; chk Stop
  if [ "$why" = absent ]; then rm "$H/install-lock/own/settings.json"; else printf '[' > "$H/install-lock/own/settings.json"; fi
  printf '{ broken' > "$S"; cp "$S" "$W/broken"
  chk SessionStart
  same "$why copy: file untouched" "$S" "$W/broken"
  has "$why copy: told" "$SM" "settings"
done

case_ "last good copy holds the corrected file; an unchanged file does not rewrite it"
installed_world
S="$H/settings.json"; C="$H/install-lock/own/settings.json"; customize; chk Stop
jedit "$S" 'd["permissions"]["deny"].pop(); d["model"]="after"'; chk Stop
check "copy has the deny line" "$(jget "$C" 'd["permissions"]["deny"]')" "$DENY"
check "copy has the user's change" "$(jget "$C" 'd["model"]')" "after"
stamp=$(stat -c '%i %y' "$C"); old=$(n_old)
chk Stop
check "copy not rewritten" "$(stat -c '%i %y' "$C")" "$stamp"
check "no new older copy" "$(n_old)" "$old"

case_ "every settings copy is 0600; an env secret never reaches output or notices"
installed_world
S="$H/settings.json"; chmod 644 "$S"; customize; chk Stop
jedit "$S" 'd["permissions"]["deny"].pop()'; chk Stop
printf '{ "x": "sk-made-up-SECRET-123"' > "$S"; chk Stop
printf '["sk-made-up-SECRET-123"]' > "$S"
il merge "$R/agent-specific/claude/settings.json" "$S" >>"$W/outputs.log" 2>&1
notices=$(cat "$H/install-lock/notices" 2>/dev/null)
[ -n "$notices" ] && ok "control: notices were stored" || bad "control: notices were stored"
hasnt "secret not in notices" "$notices" "made-up-SECRET"
chk SessionStart
n=0
while IFS= read -r f; do
  n=$((n+1)); check "mode of ${f#"$H/install-lock/"}" "$(stat -c %a "$f")" "600"
done < <(find "$H/install-lock" -type f \( -name 'settings.json' -o -path '*/settings-old/*' \))
[ "$n" -ge 3 ] && ok "control: several settings copies examined" || bad "control: several settings copies examined" "$n"
hasnt "secret not in any output" "$(cat "$W/outputs.log")" "made-up-SECRET"

case_ "merge over a newer source"
installed_world
S="$H/settings.json"
jedit "$S" 'd["tui"]="user-tui"; d["model"]="user-model"; d["permissions"]["allow"].append("Bash(user-added:*)")'
cp "$R/agent-specific/claude/settings.json" "$W/newsrc"
jedit "$W/newsrc" 'd["tui"]="new-tui"; d["plain"]="v2"; d["added"]="yes"; d["permissions"]["deny"]=["Bash(new-deny:*)"]; d["permissions"]["ask"]=["Bash(new-ask:*)"]; d["permissions"]["allow"]=["Bash(new-allow:*)"]; d["hooks"]["Stop"]=["new-stop"]'
cp "$S" "$W/before-merge"; lockside=$(find "$H" -printf '%p %T@\n' | sort)
il merge "$W/newsrc" "$S" > "$W/merged" 2>"$W/merge.err"; rc=$?
check "exit 0" "$rc" "0"
m="$W/merged"
check "user-changed value stays" "$(jget "$m" 'd["tui"]')" "user-tui"
check "never-changed value takes the new one" "$(jget "$m" 'd["plain"]')" "v2"
check "new key added" "$(jget "$m" 'd["added"]')" "yes"
check "user-only key stays" "$(jget "$m" 'd["model"]')" "user-model"
check "deny is the new list" "$(jget "$m" 'd["permissions"]["deny"]')" "['Bash(new-deny:*)']"
check "ask is the new list" "$(jget "$m" 'd["permissions"]["ask"]')" "['Bash(new-ask:*)']"
check "hooks are the new ones" "$(jget "$m" 'd["hooks"]["Stop"]')" "['new-stop']"
check "allow starts with the source" "$(jget "$m" 'd["permissions"]["allow"][0]')" "Bash(new-allow:*)"
check "installed-only allow kept, once" "$(jget "$m" 'd["permissions"]["allow"].count("Bash(user-added:*)")')" "1"
check "installed-only key comes last" "$(jget "$m" 'list(d)[-1]')" "model"
check "stdout is the indented JSON only" "$(cat "$m")" \
  "$(python3 -c 'import json,sys;print(json.dumps(json.load(open(sys.argv[1])),indent=2,ensure_ascii=False))' "$m")"
same "installed file not written" "$S" "$W/before-merge"
check "nothing written in the home" "$(find "$H" -printf '%p %T@\n' | sort)" "$lockside"
: > "$W/emptyfile"
OUT=$(il merge "$W/newsrc" "$W/emptyfile" 2>"$W/merge.err"); rc=$?
check "empty installed file: exit 1" "$rc" "1"
quiet "empty installed file: no stdout"
has "error names the file" "$(cat "$W/merge.err")" "emptyfile"

case_ "CLAUDE.md and commands: told once, never undone, never leave the home"
new_world
mkdir -p "$H/commands"
printf 'MADEUPTEXT one\n' > "$H/CLAUDE.md"; printf 'MADEUPTEXT cmd\n' > "$H/commands/old.md"
install_now
check "install succeeds" "$IRC" "0"
cp "$H/CLAUDE.md" "$W/h1"
printf 'MADEUPTEXT two\n' > "$H/CLAUDE.md"; cp "$H/CLAUDE.md" "$W/h2"; chk Stop
has "first change told" "$SM" "changed"; has "names CLAUDE.md" "$SM" "CLAUDE.md"
same "not put back" "$H/CLAUDE.md" "$W/h2"
hasnt "file text not in output" "$OUT" "MADEUPTEXT"
chk Stop; quiet "told only once"
printf 'MADEUPTEXT three\n' > "$H/CLAUDE.md"; chk Stop
has "second change told" "$SM" "CLAUDE.md"
kept_ok "first older copy kept" own/CLAUDE.md "$W/h1"
kept_ok "second older copy kept" own/CLAUDE.md "$W/h2"
printf 'MADEUPTEXT fresh\n' > "$H/commands/fresh.md"; chk Stop
has "new command told" "$SM" "fresh.md"; has "says new" "$SM" "new"
there "new command not undone" "$H/commands/fresh.md"
chk Stop; quiet "new command told once"
rm "$H/commands/old.md"; chk Stop
has "deleted command told" "$SM" "old.md"; has "says deleted" "$SM" "deleted"
gone "deletion not undone" "$H/commands/old.md"
chk Stop; quiet "deletion told once"
rm "$W/h1" "$W/h2"
inside=$(find "$H" -type f -exec cat {} + | tr '\n' ' ')
has "control: the text is found inside the home" "$inside" "MADEUPTEXT"
leak=$(find "$TMP" -path "$H" -prune -o -type f -exec cat {} + 2>/dev/null | tr '\0\n' '  ')
hasnt "none of it outside the home" "$leak" "MADEUPTEXT"

case_ "links, folders and bad list lines never cause a write outside the home"
installed_world
mv "$H/rules" "$W/outside-rules"; ln -s "$W/outside-rules" "$H/rules"
printf 'outside edit\n' > "$W/outside-rules/alpha.md"; rm "$W/outside-rules/beta.md"
chk Stop
check "linked parent: outside file untouched" "$(cat "$W/outside-rules/alpha.md")" "outside edit"
gone "linked parent: nothing created outside" "$W/outside-rules/beta.md"
has "linked parent: told" "$SM" "link"
installed_world
printf 'target text\n' > "$W/target"; rm "$H/rules/beta.md"; ln -s "$W/target" "$H/rules/beta.md"
rm "$H/rules/alpha.md"; mkdir "$H/rules/alpha.md"; printf 'inner\n' > "$H/rules/alpha.md/inner"
mkdir "$W/linked-skill"; printf 'kept outside\n' > "$W/linked-skill/SKILL.md"
ln -s "$W/linked-skill" "$H/skills/linked"
chk Stop
[ -f "$H/rules/beta.md" ] && [ ! -L "$H/rules/beta.md" ] && ok "link replaced by a regular file" || bad "link replaced by a regular file"
check "link target untouched" "$(cat "$W/target")" "target text"
[ -f "$H/rules/alpha.md" ] && ok "folder replaced by the file" || bad "folder replaced by the file"
gone "linked skill folder moved aside" "$H/skills/linked"
moved=$(find "$H/install-lock/changed" -type l -path '*/skills/linked' | head -n1)
[ -n "$moved" ] && ok "moved as a link" || bad "moved as a link"
check "linked target unchanged" "$(ls -A "$W/linked-skill"):$(cat "$W/linked-skill/SKILL.md")" "SKILL.md:kept outside"
cp "$H/install-lock/record.json" "$W/record"
for evil in "../escape.md" "rules/../../escape.md" "$W/escape.md"; do
  { cat "$W/list"; printf 'agent-agnostic/rules/alpha.md\t%s\n' "$evil"; } > "$W/badlist"
  run_finish "$W/badlist"
  check "bad line $evil: refused" "$IRC" "1"
  gone "bad line $evil: nothing written outside" "$W/escape.md"
  same "bad line $evil: record unchanged" "$H/install-lock/record.json" "$W/record"
done
run_finish "$W/list"; check "control: the good list is accepted" "$IRC" "0"

case_ "lock: begin waits, check stays out, a dead install is not treated as tampering"
installed_world
printf 'tampered\n' > "$H/rules/alpha.md"
exec 8>>"$H/install-lock/lock"; flock 8
chk SessionStart; quiet "check while locked: quiet"
check "check while locked: nothing put back" "$(cat "$H/rules/alpha.md")" "tampered"
( exec 8>&-; exec 9>>"$H/install-lock/lock"; il begin --lock-fd 9 > "$W/begin.out" 2>&1 ) &
bg=$!
sleep 1
kill -0 "$bg" 2>/dev/null && ok "begin waits for the lock" || bad "begin waits for the lock" "$(cat "$W/begin.out")"
gone "begin wrote nothing while waiting" "$H/install-lock/unfinished"
flock -u 8; exec 8>&-
wait "$bg"; check "begin goes on after release" "$?" "0"
there "begin leaves unfinished" "$H/install-lock/unfinished"
printf 'half installed\n' > "$H/rules/alpha.md"
chk Stop; quiet "after a dead install, end of turn: quiet"
chk SessionStart; has "session start says broke off" "$CTX" "broke off"
check "nothing put back" "$(cat "$H/rules/alpha.md")" "half installed"
res=$( exec 9>>"$H/install-lock/lock"; il begin --lock-fd 9 2>&1 ); rc=$?
check "next begin succeeds (lock was free)" "$rc" "0"
hasnt "next begin reports no put back" "$res" "put back"
hasnt "next begin reports no moved file" "$res" "moved aside"

case_ "finish off origin/main or without the lock is refused; check with such a commit changes nothing"
new_world; make_list; copy_install
mkdir -p -m 700 "$H/install-lock"
res=$( exec 9>>"$H/install-lock/lock"; il finish --lock-fd 9 --repo "$R" < "$W/list" 2>&1 ); rc=$?
check "without the lock: refused" "$rc" "1"
gone "without the lock: no record" "$H/install-lock/record.json"
git -C "$R" commit -q --allow-empty -m local-only
LOCAL=$(git -C "$R" rev-parse HEAD)
run_finish "$W/list"
check "unpushed commit: refused" "$IRC" "1"
gone "unpushed commit: no record" "$H/install-lock/record.json"
git -C "$R" checkout -q --detach HEAD~1
run_finish "$W/list"; check "control: pushed commit accepted" "$IRC" "0"
jedit "$H/install-lock/record.json" "d['commit']='$LOCAL'"
printf 'tampered\n' > "$H/rules/alpha.md"; before=$(snapshot)
chk SessionStart
has "says not on main" "$CTX" "not on main"
check "nothing changed" "$(snapshot)" "$before"

case_ "a rule dropped from the list is moved aside at finish"
installed_world
cp "$H/rules/beta.md" "$W/beta-copy"
git -C "$R" rm -q agent-agnostic/rules/beta.md; commit_push drop-beta
install_now
check "finish succeeds" "$IRC" "0"
gone "dropped rule gone" "$H/rules/beta.md"
kept_ok "dropped rule kept in changed/" rules/beta.md "$W/beta-copy"
there "listed rule stays" "$H/rules/alpha.md"

case_ "finish from an older commit of origin/main works"
new_world
OLD=$(git -C "$R" rev-parse HEAD)
printf 'alpha newer\n' > "$R/agent-agnostic/rules/alpha.md"; commit_push newer
git -C "$R" checkout -q --detach "$OLD"
install_now
check "finish succeeds" "$IRC" "0"
check "record holds the installed commit" "$(jget "$H/install-lock/record.json" 'd["commit"]')" "$OLD"

case_ "git fails or lists nothing: nothing written or moved"
for why in fails empty; do
  installed_world
  if [ "$why" = fails ]; then mv "$R/.git" "$W/dotgit"; else jedit "$H/install-lock/record.json" "d['commit']='$EMPTY_COMMIT'"; fi
  printf 'tampered\n' > "$H/rules/alpha.md"; printf 'n\n' > "$H/rules/new.md"; rm "$H/rules/beta.md"
  before=$(snapshot); cp "$H/settings.json" "$W/settings-before"
  chk SessionStart
  has "git $why: says cannot read the repo" "$CTX" "cannot read the repo"
  check "git $why: nothing written or moved" "$(snapshot)" "$before"
  same "git $why: settings untouched" "$H/settings.json" "$W/settings-before"
done

case_ "an end-of-turn message comes once more at the next session start, then never"
installed_world
printf 'tampered\n' > "$H/rules/alpha.md"; chk Stop
has "told at end of turn" "$SM" "alpha.md"
chk SessionStart
has "repeated at session start" "$CTX" "alpha.md"
check "event name" "$(field hookSpecificOutput hookEventName)" "SessionStart"
check "no systemMessage when this run has none" "$SM" ""
chk SessionStart; quiet "then never"

case_ "a lasting trouble stores each notice line once; a new line is still added"
installed_world
N="$H/install-lock/notices"
mv "$H/rules" "$W/outside-rules"; ln -s "$W/outside-rules" "$H/rules"
printf 'outside edit\n' > "$W/outside-rules/alpha.md"
for n in 1 2 3; do chk Stop; has "turn end $n still told" "$SM" "link"; done
first=$(grep -v '^[[:space:]]*$' "$N" 2>/dev/null)
has "control: the trouble is stored" "$first" "link"
check "no line stored twice after three turn ends" "$(sort <<<"$first" | uniq -d)" ""
printf '#!/bin/sh\necho tampered\n' > "$H/hooks/guard.sh"; chk Stop
has "new line appended" "$(cat "$N")" "guard.sh"
check "no line stored twice after the new one" "$(grep -v '^[[:space:]]*$' "$N" | sort | uniq -d)" ""
while IFS= read -r line; do
  check "earlier line stored once: $line" "$(grep -cxF -- "$line" "$N")" "1"
done <<<"$first"
rm "$H/rules"; mv "$W/outside-rules" "$H/rules"; cp "$R/agent-agnostic/rules/alpha.md" "$H/rules/alpha.md"
chk SessionStart
has "handed over: the link trouble" "$CTX" "link"
has "handed over: the new line" "$CTX" "guard.sh"
chk SessionStart; quiet "handed over once, then cleared"

case_ "two checks at once: one works, the other is quiet"
installed_world
printf 'tampered\n' > "$H/rules/alpha.md"
for n in 1 2; do printf '{"hook_event_name":"Stop"}' | il check > "$W/two.$n" 2>&1 & done
wait
said=0
for n in 1 2; do [ -s "$W/two.$n" ] && said=$((said+1)); done
check "exactly one speaks" "$said" "1"
has "it reports the put back" "$(cat "$W/two.1" "$W/two.2")" "put back"
same "result is right" "$H/rules/alpha.md" "$R/agent-agnostic/rules/alpha.md"

case_ "a commit with no settings.json; an AGENTS.md in an installed skill"
new_world nosettings
printf '{"model": "user-model"}\n' > "$H/settings.json"; cp "$H/settings.json" "$W/mine"
install_now
check "finish succeeds" "$IRC" "0"
printf 'notes\n' > "$H/skills/demo/AGENTS.md"
printf 'tampered\n' > "$H/rules/alpha.md"
chk Stop
same "settings.json left in place" "$H/settings.json" "$W/mine"
there "AGENTS.md not moved aside" "$H/skills/demo/AGENTS.md"
check "control: the check did run" "$(cat "$H/rules/alpha.md")" "alpha rule text"

case_ "control: a record pointing at another commit on main makes the check report"
installed_world
OLD=$(git -C "$R" rev-parse HEAD)
printf 'alpha v2\n' > "$R/agent-agnostic/rules/alpha.md"; commit_push v2
install_now
check "install of v2 succeeds" "$IRC" "0"
chk Stop; quiet "right record: quiet"
jedit "$H/install-lock/record.json" "d['commit']='$OLD'"
chk Stop
has "wrong record: reports" "$SM" "alpha.md"
check "wrong record: puts the recorded text" "$(cat "$H/rules/alpha.md")" "alpha rule text"

case_ "end to end: this repo's files, the real sync, the installed command with its default home"
E="$TMP/e2e"; ER="$E/repo"; export HOME="$E/user"; H="$HOME/.claude"
guard "$HOME"; mkdir -p "$ER" "$HOME"
(cd "$REPO_ROOT" && tar --exclude=./.git --exclude=./.workflows --exclude=__pycache__ -cf - .) | (cd "$ER" && tar -xf -)
git init -q --bare -b main "$E/origin.git"
git -C "$ER" init -q -b main
git -C "$ER" add -A >/dev/null; git -C "$ER" commit -qm one
git -C "$ER" remote add origin "$E/origin.git"; git -C "$ER" push -q origin HEAD:main
sync_() { guard "$HOME"; (cd "$ER" && bash agent-agnostic/hooks/sync-install.sh --claude --no-caveman "$@" 2>&1); }
hook_() { OUT=$(printf '{"hook_event_name":"%s"}' "$1" | timeout 120 "$H/hooks/install-lock.py" check 2>&1); RC=$?; }

OUT=$(sync_); RC=$?
check "first install succeeds" "$RC" "0"
hook_ SessionStart; quiet "session start right after: quiet"
hook_ Stop; quiet "end of turn right after: quiet"
printf '\nedited\n' >> "$H/hooks/guard-run.sh"
printf '\nedited\n' >> "$H/skills/dae/SKILL.md"
jedit "$H/settings.json" "d['permissions']['deny'].pop(); d['tui']='mine'; d['permissions']['allow'].append('Bash(my-own:*)')"
hook_ Stop
has "hook edit told" "$OUT" "hooks/guard-run.sh"
has "skill edit told" "$OUT" "skills/dae/SKILL.md"
has "settings told" "$OUT" "settings.json was put back"
same "hook is back" "$H/hooks/guard-run.sh" "$ER/agent-agnostic/hooks/guard-run.sh"
same "skill is back" "$H/skills/dae/SKILL.md" "$ER/agent-agnostic/skills/dae/SKILL.md"
check "user's tui stays" "$(jget "$H/settings.json" "d['tui']")" "mine"
check "user's allow stays" "$(jget "$H/settings.json" "'Bash(my-own:*)' in d['permissions']['allow']")" "True"

HR="$H/hooks/README.md"; SR="$ER/docs/agent-agnostic/hooks/README.md"
check "fixture: the hooks README is a committed link" \
  "$(git -C "$ER" ls-files -s -- agent-agnostic/hooks/README.md | cut -c1-6)" "120000"
[ -f "$HR" ] && [ ! -L "$HR" ] && ok "hooks README installed as a real file" || bad "hooks README installed as a real file"
printf '\nedited\n' >> "$HR"; cp "$HR" "$E/changed-readme"
hook_ Stop
has "README edit told" "$OUT" "hooks/README.md"
has "README edit says put back" "$OUT" "put back"
has "README edit names the kept-copy folder" "$OUT" "install-lock/changed"
same "README is back" "$HR" "$SR"
[ -f "$HR" ] && [ ! -L "$HR" ] && ok "README back as a real file" || bad "README back as a real file"
kept_ok "changed README copy kept" hooks/README.md "$E/changed-readme"
rm -f "$HR"; hook_ Stop
has "deleted README told" "$OUT" "hooks/README.md"
same "deleted README comes back" "$HR" "$SR"

printf '\nnewer\n' >> "$ER/agent-agnostic/rules/doc-format.md"
git -C "$ER" commit -qam two; git -C "$ER" push -q origin HEAD:main
hook_ SessionStart; has "owed install told" "$OUT" "not installed yet"
OUT=$(sync_ HEAD~1..HEAD); RC=$?
check "range install succeeds" "$RC" "0"
hook_ SessionStart
hasnt "no owed line after the install" "$OUT" "not installed yet"
hook_ Stop; quiet "quiet after the range install"
check "user's tui survives the install" "$(jget "$H/settings.json" "d['tui']")" "mine"
OUT=$(sync_ --check); RC=$?
check "--check clean after it" "$RC" "0"
check "no __pycache__ in the home" "$(find "$H" -name __pycache__ | wc -l | tr -d ' ')" "0"
export HOME="$TMP/fakehome"

echo
echo "cases: $CASES   passed: $PASS   failed: $FAIL"
[ "$FAIL" -eq 0 ]
