#!/usr/bin/env bash
# Contract test: vendored Caveman skills, activation rule, and their offline sync.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS="$REPO_ROOT/agent-agnostic/skills"
RULE="$REPO_ROOT/agent-agnostic/rules/caveman-activate.md"
NAMES="caveman ultracave megacave"

PASS=0; FAIL=0
SANDBOX=$(mktemp -d)
trap 'rm -rf "$SANDBOX"' EXIT

ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }

sha() { sha256sum "$1" | cut -d' ' -f1; }
fm() { awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$1"; }
body() { awk 'c>=2{print;next} $0=="---"{c++}' "$1" | tail -n +2; }

hash_mismatches() {
  local root="$1" n line want file
  for n in $NAMES; do
    while read -r _ want file; do
      [ -f "$root/$n/$file" ] || { echo "$n/$file missing"; continue; }
      [ "$(sha "$root/$n/$file")" = "$want" ] || echo "$n/$file hash differs"
    done < <(grep -E '^sha256  [0-9a-f]{64}  [A-Za-z.]+$' "$root/$n/UPSTREAM")
  done
}

echo "caveman vendored contract"

printf 'abc\n' > "$SANDBOX/c"
[ "$(sha "$SANDBOX/c")" = "edeaaff3f1774ad2888673770c6d64097e391bc362d7d6fb34982ddf0efd18cb" ] \
  && ok "control: sha helper matches a known digest" || bad "control: sha helper matches a known digest"

for n in $NAMES; do
  d="$SKILLS/$n"
  up="$d/UPSTREAM"
  [ -f "$up" ] && ok "$n: UPSTREAM exists" || { bad "$n: UPSTREAM exists"; continue; }
  grep -qx 'tag: v5.1.0' "$up" && ok "$n: pinned tag v5.1.0" || bad "$n: pinned tag v5.1.0"
  grep -qx 'commit: 35c0b3066f039a5e49f07faec2585270da15e37f' "$up" && ok "$n: pinned commit" || bad "$n: pinned commit"

  listed=$(grep -E '^sha256  [0-9a-f]{64}  [A-Za-z.]+$' "$up" | awk '{print $3}' | grep -v '^caveman-activate' | sort | tr '\n' ' ')
  for f in LICENSE NOTICE README.md SKILL.md; do
    case " $listed" in *" $f "*) ok "$n: UPSTREAM lists $f" ;; *) bad "$n: UPSTREAM lists $f" "$listed" ;; esac
  done

  miss=$(hash_mismatches "$SKILLS" | grep "^$n/")
  [ -z "$miss" ] && ok "$n: every listed file matches its sha256" || bad "$n: every listed file matches its sha256" "$miss"

  extra=$(cd "$d" && find . -type f ! -name UPSTREAM | sed 's|^\./||' | sort | while read -r f; do
    grep -qE "^sha256  [0-9a-f]{64}  $f\$" UPSTREAM || echo "$f"; done)
  [ -z "$extra" ] && ok "$n: no unlisted files" || bad "$n: no unlisted files" "$extra"

  name=$(fm "$d/SKILL.md" | sed -n 's/^name: *//p')
  [ "$name" = "$n" ] && ok "$n: SKILL.md name equals dir name" || bad "$n: SKILL.md name equals dir name" "$name"

  hooks=$(find "$d" -type f \( -name '*.sh' -o -name 'settings*.json' -o -name 'hooks*.json' \))
  [ -z "$hooks" ] && ok "$n: no hook or settings file" || bad "$n: no hook or settings file" "$hooks"
done

if [ -f "$RULE" ]; then
  ok "rule file exists"
  front=$(fm "$RULE")
  for k in name description domain; do
    printf '%s\n' "$front" | grep -qE "^$k:[[:space:]]*[^[:space:]]" && ok "rule frontmatter has $k" || bad "rule frontmatter has $k" "$front"
  done
  printf '%s\n' "$front" | grep -qx 'name: caveman-activate' && ok "rule name: caveman-activate" || bad "rule name: caveman-activate"
  printf '%s\n' "$front" | grep -qx 'domain: universal' && ok "rule domain: universal" || bad "rule domain: universal"
  body "$RULE" > "$SANDBOX/rule.body"
  want=$(grep -E '^sha256  [0-9a-f]{64}  src/rules/caveman-activate.md$' "$SKILLS/caveman/UPSTREAM" | awk '{print $2}')
  [ -n "$want" ] && [ "$(sha "$SANDBOX/rule.body")" = "$want" ] \
    && ok "rule body matches the upstream hash recorded in caveman/UPSTREAM" \
    || bad "rule body matches the upstream hash recorded in caveman/UPSTREAM" "want=$want"
else
  bad "rule file exists" "missing: $RULE"
fi

mkdir -p "$SANDBOX/ctl"
cp -R "$SKILLS/." "$SANDBOX/ctl/"
printf 'x' >> "$SANDBOX/ctl/caveman/SKILL.md"
[ -n "$(hash_mismatches "$SANDBOX/ctl")" ] \
  && ok "positive control: a changed byte makes the hash check fail" \
  || bad "positive control: a changed byte makes the hash check fail"

mkdir -p "$SANDBOX/bin"
for t in curl gh; do
  printf '#!/bin/sh\necho "%s" >> "%s/netcalls"\nexit 1\n' "$t" "$SANDBOX" > "$SANDBOX/bin/$t"
  chmod +x "$SANDBOX/bin/$t"
done

copy="$SANDBOX/repo"; home="$SANDBOX/home"
REAL_HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
[ -n "$REAL_HOME" ] || { echo "ABORT: cannot tell the real home" >&2; exit 99; }
export HOME="$SANDBOX/user-home" XDG_CONFIG_HOME="$SANDBOX/user-home/.config" PYTHONDONTWRITEBYTECODE=1
for p in "$HOME" "$home"; do
  case "$(readlink -m "$p")" in "$(readlink -m "$REAL_HOME")"|"$(readlink -m "$REAL_HOME")/.claude"|"$(readlink -m "$REAL_HOME")/.claude/"*)
    echo "ABORT: real home: $p" >&2; exit 99 ;; esac
done
mkdir -p "$HOME" "$home"
git -c init.defaultBranch=main init -q --bare "$SANDBOX/origin.git"
git clone -q "$SANDBOX/origin.git" "$copy" 2>/dev/null
git -C "$copy" symbolic-ref HEAD refs/heads/main
( cd "$REPO_ROOT" && tar --exclude=./.git --exclude=./.workflows --exclude=./node_modules --exclude=__pycache__ -cf - . ) | ( cd "$copy" && tar -xf - )
git -C "$copy" -c user.email=t@t -c user.name=t add -A >/dev/null 2>&1
git -C "$copy" -c user.email=t@t -c user.name=t commit -qm init >/dev/null 2>&1
git -C "$copy" push -q origin main >/dev/null 2>&1

out=$( cd "$copy" && PATH="$SANDBOX/bin:$PATH" bash agent-agnostic/hooks/sync-install.sh --claude --home "$home" --full 2>&1 ); rc=$?
[ "$rc" -eq 0 ] && ok "full sync exits 0" || bad "full sync exits 0" "rc=$rc: $out"

for n in $NAMES; do
  [ -z "$(cd "$SKILLS/$n" && find . -type f | while read -r f; do cmp -s "$f" "$home/skills/$n/$f" || echo "$f"; done)" ] \
    && [ -f "$home/skills/$n/SKILL.md" ] \
    && ok "synced skills/$n matches source" || bad "synced skills/$n matches source"
done
[ -f "$home/rules/caveman-activate.md" ] && cmp -s "$RULE" "$home/rules/caveman-activate.md" \
  && ok "synced rules/caveman-activate.md is byte-identical to source" || bad "synced rules/caveman-activate.md is byte-identical to source"

chk=$( cd "$copy" && PATH="$SANDBOX/bin:$PATH" bash agent-agnostic/hooks/sync-install.sh --claude --home "$home" --check 2>&1 ); rc=$?
printf '%s\n' "$chk" | grep -qF 'CHECK (claude): clean' && [ "$rc" -eq 0 ] \
  && ok "second --check prints CHECK (claude): clean" || bad "second --check prints CHECK (claude): clean" "rc=$rc: $chk"

if [ -f "$home/settings.json" ]; then
  grep -qiE 'caveman|ANTHROPIC_BASE_URL' "$home/settings.json" \
    && bad "settings.json has no caveman hook or ANTHROPIC_BASE_URL" "$(grep -niE 'caveman|ANTHROPIC_BASE_URL' "$home/settings.json")" \
    || ok "settings.json has no caveman hook or ANTHROPIC_BASE_URL"
else
  bad "settings.json was synced" "missing"
fi

[ ! -e "$SANDBOX/netcalls" ] && ok "no curl or gh call during sync" || bad "no curl or gh call during sync" "$(cat "$SANDBOX/netcalls")"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
