#!/usr/bin/env bash
# pixel-art-skill.test.sh: contract test for agent-agnostic/skills/pixel-art/SKILL.md
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL="$REPO_ROOT/agent-agnostic/skills/pixel-art/SKILL.md"

pass=0
fail=0

ok()  { pass=$((pass + 1)); echo "ok   - $1"; }
bad() { fail=$((fail + 1)); echo "FAIL - $1"; }

has() { grep -qF -- "$2" "$1"; }

section() {
  awk -v h="$1" '
    index($0, h) == 1 { on = 1; print; next }
    on && /^## [0-9]/ { exit }
    on { print }
  ' "$SKILL"
}

has_in() { printf '%s\n' "$1" | grep -qF -- "$2"; }

offset_in() {
  local pre
  pre="${1%%"$2"*}"
  if [ "$pre" = "$1" ]; then echo -1; else echo "${#pre}"; fi
}

check_has() {
  if has "$SKILL" "$2"; then ok "$1"; else bad "$1 (missing: $2)"; fi
}

check_sec() {
  if has_in "$2" "$3"; then ok "$1"; else bad "$1 (missing: $3)"; fi
}

check_lacks() {
  if has "$SKILL" "$2"; then bad "$1 (present: $2)"; else ok "$1"; fi
}

WANT_FM=$'---\nname: pixel-art\ndescription: Make pixel art (still or animated) at 16x16, 32x32, or 64x64 with a hard cap on base colors and a role-structured palette (primary, secondary, tertiary, a contrasting accent for each, neutrals, optional aux). Invoke as /pixel-art, or when asked for pixel art, a sprite, a sprite animation, or 16/32/64 px art. Draw a sprite file by hand or pixelate a supplied image. Not part of the dae workflow.\ndomain: universal\nrules: [verify-dont-assume, model-policy, spec-format]\nmodel: sonnet\nmodel-fallback: [gemini-pro]\n---'

frontmatter_ok() { [ "$(sed -n 1,8p "$1")" = "$WANT_FM" ]; }

spec_has_check_ignore() { section '## 1. Spec' | grep -qF -- 'git check-ignore'; }

if [ ! -f "$SKILL" ]; then
  echo "FAIL - SKILL.md not found: $SKILL"
  exit 1
fi

tmp="$(mktemp)"
mut="$(mktemp)"
trap 'rm -f "$tmp" "$mut"' EXIT

# PA0 positive control
printf 'alpha\n## 1. Spec\nbeta\n' > "$tmp"
if has "$tmp" "alpha" && ! has "$tmp" "gamma-not-here"; then
  ok "PA0 positive control"
else
  bad "PA0 positive control"
fi

# PA0 mutation control: frontmatter
sed '2d' "$SKILL" > "$mut"
if frontmatter_ok "$mut"; then bad "PA0 mutation: frontmatter check passed on mutated copy"; else ok "PA0 mutation: frontmatter check fails when a line is removed"; fi

# PA0 mutation control: section token
sed 's/git check-ignore//g' "$SKILL" > "$mut"
if (SKILL="$mut"; spec_has_check_ignore); then bad "PA0 mutation: section check passed on mutated copy"; else ok "PA0 mutation: section check fails when token is removed"; fi

# PA1 headings
expected=$'## 0. Install\n## 1. Spec\n## 2. Brief\n## 3. Palette by role\n## 4. Make\n## 5. Validate\n## 6. Render\n## 7. Look\n## 8. Export'
actual="$(grep '^## [0-9]' "$SKILL")"
if [ "$actual" = "$expected" ]; then ok "PA1 nine step headings in order"; else bad "PA1 step headings: got: $actual"; fi

# PA2 frontmatter
if frontmatter_ok "$SKILL"; then ok "PA2 frontmatter lines 1-8 match"; else bad "PA2 frontmatter lines 1-8 differ"; fi

# PA3 Spec section
spec="$(section '## 1. Spec')"
if [ -z "$spec" ]; then bad "PA3 Spec section found"; else ok "PA3 Spec section found"; fi
CACHE_PATH='${XDG_CACHE_HOME:-$HOME/.cache}/dae/pixel-art/<job>/spec.md'
for s in 'spec-format' 'before any drawing' 'git check-ignore' '.artifacts/pixel-art/<job>/spec.md' "$CACHE_PATH" 'tell the user'; do
  check_sec "PA3 Spec section contains: $s" "$spec" "$s"
done
ignore_off="$(offset_in "$spec" 'git check-ignore')"
cache_off="$(offset_in "$spec" "$CACHE_PATH")"
if [ "$ignore_off" -ge 0 ] && [ "$ignore_off" -lt "$cache_off" ]; then
  ok "PA3 order: check-ignore before cache path"
else
  bad "PA3 order: check-ignore=$ignore_off cache=$cache_off"
fi
if has_in "$spec" '| ID | Spec | Status |'; then bad "PA3 Spec section has no status table"; else ok "PA3 Spec section has no status table"; fi

# PA4 file-wide absences
check_lacks "PA4 file lacks progress-log.md" 'progress-log.md'
check_lacks "PA4 file lacks spec of record" 'spec of record'

# PA5 Brief
brief="$(section '## 2. Brief')"
check_sec "PA5 Brief contains \`## Specs\`" "$brief" '`## Specs`'

# PA6 Look
look="$(section '## 7. Look')"
for s in 'every spec' 'every frame' 'PNG' 'Rounds row' '`met`' 'recheck all specs' 'return to 5'; do
  check_sec "PA6 Look contains: $s" "$look" "$s"
done
check_lacks "PA6 file lacks return to 4" 'return to 4'

# PA7 length
lines="$(wc -l < "$SKILL")"
if [ "$lines" -le 175 ]; then ok "PA7 line count $lines <= 175"; else bad "PA7 line count $lines > 175"; fi

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
