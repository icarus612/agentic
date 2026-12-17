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

WANT_FM=$'---\nname: pixel-art\ndescription: Make pixel art (still or animated) at 16x16, 32x32, or 64x64 with a hard cap on base colors and a role-structured palette (primary, secondary, tertiary, a contrasting accent for each, neutrals, optional aux). Invoke as /pixel-art, or when asked for pixel art, a sprite, a sprite animation, or 16/32/64 px art. Draw a sprite file by hand or pixelate a supplied image. Not part of the dae workflow. Also handles pixelart studio requests (Redraw, Ask agent).\ndomain: universal\nrules: [verify-dont-assume, model-policy, spec-format, no-unrequested-art]\nmodel: sonnet\nmodel-fallback: [gemini-pro]\n---'

frontmatter_ok() { [ "$(sed -n 1,8p "$1")" = "$WANT_FM" ]; }

spec_has_guard() { section '## 1. Spec' | grep -qF -- 'branch-squash-guard'; }
look_has_mark() { section '## 7. Look' | grep -qF -- 'mark-spec.sh'; }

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
sed 's/branch-squash-guard//g' "$SKILL" > "$mut"
if (SKILL="$mut"; spec_has_guard); then bad "PA0 mutation: section check passed on mutated copy"; else ok "PA0 mutation: section check fails when token is removed"; fi

# PA0 mutation control: PA3' (branch-first token)
sed 's/branch first//g' "$SKILL" > "$mut"
if (SKILL="$mut"; section '## 1. Spec' | grep -qF -- 'branch first'); then bad "PA0 mutation: PA3' check passed on mutated copy"; else ok "PA0 mutation: PA3' check fails when token is removed"; fi

# PA0 mutation control: PA5 (mark-spec.sh)
sed 's/mark-spec\.sh//g' "$SKILL" > "$mut"
if (SKILL="$mut"; look_has_mark); then bad "PA0 mutation: PA5 check passed on mutated copy"; else ok "PA0 mutation: PA5 check fails when token is removed"; fi

# PA1 headings
expected=$'## 0. Install\n## 1. Spec\n## 2. Brief\n## 3. Palette by role\n## 4. Make\n## 5. Validate\n## 6. Render\n## 7. Look\n## 8. Export'
actual="$(grep '^## [0-9]' "$SKILL")"
if [ "$actual" = "$expected" ]; then ok "PA1 nine step headings in order"; else bad "PA1 step headings: got: $actual"; fi

# PA2 frontmatter
if frontmatter_ok "$SKILL"; then ok "PA2 frontmatter lines 1-8 match"; else bad "PA2 frontmatter lines 1-8 differ"; fi

# PA3 Spec section
spec="$(section '## 1. Spec')"
if [ -z "$spec" ]; then bad "PA3 Spec section found"; else ok "PA3 Spec section found"; fi
for s in './pixel-art/<job>/spec.md' 'spec-format' 'before any drawing' 'branch-squash-guard' 'branch first'; do
  check_sec "PA3' Spec section contains: $s" "$spec" "$s"
done
if has_in "$spec" '| ID | Spec | Status |'; then bad "PA3' Spec section has no status table"; else ok "PA3' Spec section has no status table"; fi

# PA4' file-wide absences
for s in '.artifacts/pixel-art' 'XDG_CACHE_HOME' 'git check-ignore' 'progress-log.md' 'spec of record'; do
  check_lacks "PA4' file lacks $s" "$s"
done

# PA5 Brief
brief="$(section '## 2. Brief')"
check_sec "PA5 Brief contains \`## Specs\`" "$brief" '`## Specs`'

# PA6 Look
look="$(section '## 7. Look')"
for s in 'every spec' 'every frame' 'PNG' 'Rounds row' '`met`' 'recheck all specs' 'return to 5' 'mark-spec.sh' '`dropped`' 'withdraw'; do
  check_sec "PA5/PA6 Look contains: $s" "$look" "$s"
done
check_lacks "PA6 file lacks return to 4" 'return to 4'

# PA8 studio and colour tools
studio="$(section '## Studio')"
palette="$(section '## 3. Palette by role')"
make="$(section '## 4. Make')"
render="$(section '## 6. Render')"
install="$(section '## 0. Install')"
check_has "PA8 intro names .pixelart/project.json" '.pixelart/project.json'
check_has "PA8 first-line no-unrequested-art stays" 'Run this only when the user asked to draw that exact thing.'
for s in '--agy' '--claude' 'Never run it to check the install' '.pixelart/requests/<id>/request.md' 'block.json' 'never a bare `pixelart reply`' '--fail "reason"' 'Never edit the sprite file' 'dated Ask of record' 'Clean, Swap, Fork and Make variant'; do
  check_sec "PA8 Studio contains: $s" "$studio" "$s"
done
check_sec "PA8 Install names pixelart --help" "$install" 'pixelart --help'
for s in '"mode": "ramps"' '"exact"' 'Keep every `exact` entry' 'or `ramps` for imported art'; do
  check_sec "PA8 Palette contains: $s" "$palette" "$s"
done
for s in '--mode roles|fixed|ramps' '--snap' 'original/`' '--out' 'Swap or Fork'; do
  check_sec "PA8 Make contains: $s" "$make" "$s"
done
check_sec "PA8 Render names original/ and --out" "$render" '`original/`'
check_sec "PA8 Render names --out <the sprite's folder>" "$render" "--out <the sprite's folder>"
check_sec "PA8 Make shows goo/blue variant" "$make" 'goo/blue/'
check_sec "PA8 Make quantize --out names literal default" "$make" 'the literal `./pixel-art/<name>/`'
check_sec "PA3 Spec names the Redraw exception" "$spec" 'Redraw'

sed 's/--snap//g' "$SKILL" > "$mut"
if (SKILL="$mut"; section '## 4. Make' | grep -qF -- '--snap'); then bad "PA8 mutation: Make check passed on mutated copy"; else ok "PA8 mutation: Make check fails when token is removed"; fi
sed 's/block\.json//g' "$SKILL" > "$mut"
if (SKILL="$mut"; section '## Studio' | grep -qF -- 'block.json'); then bad "PA8 mutation: Studio check passed on mutated copy"; else ok "PA8 mutation: Studio check fails when token is removed"; fi
sed 's/exact//g' "$SKILL" > "$mut"
if (SKILL="$mut"; section '## 3. Palette by role' | grep -qF -- '"exact"'); then bad "PA8 mutation: Palette check passed on mutated copy"; else ok "PA8 mutation: Palette check fails when token is removed"; fi
sed 's/\.pixelart\/project\.json//g' "$SKILL" > "$mut"
if has "$mut" '.pixelart/project.json'; then bad "PA8 mutation: file-wide check passed on mutated copy"; else ok "PA8 mutation: file-wide check fails when token is removed"; fi

# PA7 length
lines="$(wc -l < "$SKILL")"
if [ "$lines" -le 200 ]; then ok "PA7 line count $lines <= 200"; else bad "PA7 line count $lines > 200"; fi

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
