# `pixel-art`: a standalone skill for small, color-limited sprites and animations

### Ask of record

**11-29-26** — i want to create a skill that uses a dae like structure (probaby?) not as part of dae that can be used for making pixel art. it should be able to make 16 32 and 64 and we should be able to make animations. my thought was something that made a regular image then pixilated it down, but it could also be something that writes to a python matrix. one thing i have noticed with other pixil art made by ai is that it chooses way to many colors. i would love something that could inforce color limits or something like that. maybe we build both as they have slightly different use cases it could be one single thing we can use bash python and golang (but stick to python and golang)

**11-29-26 — appended, re-invoked during planning, language changed from "and" to "or"** — i want to create a skill that uses a dae like structure (probaby?) not as part of dae that can be used for making pixel art. it should be able to make 16 32 and 64 and we should be able to make animations. my thought was something that made a regular image then pixilated it down, but it could also be something that writes to a python matrix. one thing i have noticed with other pixil art made by ai is that it chooses way to many colors. i would love something that could inforce color limits or something like that. maybe we build both as they have slightly different use cases it could be one single thing we can use bash python and golang (but stick to python or golang)

**11-29-26 — appended, at the plan gate, colour-limit answer** — it should use 1/4 size + 4 as a default and the limit is the size, aka: 64x64 maxes at 64 colors. what it should really use is shades. it should use a hasl or whatever it is called (or whichever works best for this) and each color should be able to use 5 hues (light, lighter, base, dark, darker)

**11-29-26 — appended, at plan gate round 2, shade counting** — Only base colours count

**11-29-26 — appended, at plan gate round 2, palette roles** — there should always be some form of primary, secondary, tricary, primary base, secondary base, tricary base (base colors stick out well against their main), and 1-2 forms of base/white/black. and then like 3-6 auxiliry colors  to go with primary, secondaty and tricary, or to handle items the sprite might hold (blue fire ball in the hand of a lynch, or sword in a knights hand). this is all the colors any of them really should need and the 3 aux colors are probably not needed on the smaller sizes.

**11-29-26 — appended, mid-build, hook fix** — Add a fix to this run (Recommended) — [option text: "The planner adds one small part: run Go tests from each file's nearest go.mod, the same way smart-lint.sh does, and skip files with none. It gets its own isolated builder and lands with the pixel-art skill."]

## Phase syllabus

- [ ] Phase 1: Module foundation
  - [x] 1.1: Go module skeleton and fixed-palette package    (lane 1)
  - [x] 1.2: OKLab/OKLCH math, shade ramps, contrast and accent suggestions   (lane 1, after: 1.1)
  - [x] 1.3: Sprite source format: roles and fixed modes, parse, resolve, validate   (lane 1, after: 1.2)
- [ ] Phase 2: Engines
  - [x] 2.1: Renderer: indexed PNG frames, sprite sheet, GIF, nearest-neighbor preview   (lane 2, after: 1.3)
  - [x] 2.2: Color audit of any PNG                          (lane 5)
  - [x] 2.3: Quantizer: raster image to a role-structured or fixed sprite source   (lane 3, after: 1.3)
- [ ] Phase 3: Skill surface
  - [x] 3.1: SKILL.md with the staged procedure and palette-role teaching   (lane 4)
  - [x] 3.2: Index entries in the repo's AGENTS.md files     (lane 4, after: 3.1)
- [ ] Phase 4: Integration and verification
  - [x] 4.1: `pixelart` CLI wiring and end-to-end CLI tests   (after: 2.1, 2.2, 2.3)
  - [x] 4.2: Full verification and worked samples             (after: 3.2, 4.1)
- [ ] Phase 5: Hook fixes for nested Go modules (mid-build amendment)
  - [x] 5.1: workflow-diff-check.sh runs go test per nearest go.mod   (lane 6)
  - [x] 5.2: smart-test.sh runs a test file's owning package from its module (needs user confirmation)   (lane 7)

---

## Goal & scope

Build one new skill, `pixel-art`, that lets an agent make pixel art at 16x16, 32x32, and 64x64,
still or animated, with a **hard limit on base colors** that the agent cannot exceed, and a
**role-structured palette** (primary, secondary, tertiary, a contrasting accent for each, neutrals,
and optional auxiliaries). Each base color is a **shade ramp** of up to 5 shades (darker, dark,
base, light, lighter). **Shades do not count toward the limit; only base colors do** (gate round 2).
The tool is one tool in one language, **Go** (approved, D2). There are two ways in, and both end in
the same place:

- **Draw path (the "matrix" path):** the agent writes a sprite source file. It declares the palette
  by role, each role a ramp, plus a grid of palette keys per frame. The tool works out the real
  colors, validates the file, and refuses anything that breaks the rules.
- **Pixelate path:** the tool takes an ordinary image (or several, for animation frames), shrinks
  it, finds base colors, assigns them to roles, expands them into ramps, and maps each pixel to the
  closest shade. Its output is **the same sprite source file**, so the agent can touch it up by
  hand, and both paths go through the same validator and renderer.
- **Fixed-palette mode** is an explicit role-less alternative for exact palettes such as the
  `pico8` and `gb4` presets: a flat list of colors with no ramps (D8).

**Color limit (gate amendments 1 and 2):**
- The limit counts **base colors**: ramps in role mode, colors in fixed mode.
- Default is `size/4 + 4` base colors (16 → 8, 32 → 12, 64 → 20). Ceiling is `size` base colors
  (16, 32, 64).
- In role mode the role structure adds its own cap: 3 mains + 3 accents + 2 neutrals + 6 aux =
  **14 base colors at most** ("this is all the colors any of them really should need"). So the
  effective role-mode limit is `min(limit, 14)`. The `size` ceiling matters only in fixed mode.
- The total distinct rendered color count (bases × the shades each uses) is **reported but not
  limited**. For example, a 16-px role sprite may legitimately show up to 8 × 5 = 40 distinct
  colors. This follows directly from "only base colours count", and is stated here so the user can
  see it.
- Frames render as Go's `image.Paletted`, so a frame can only ever hold its resolved palette's
  colors. The palette limit is built into the image type itself. The agent cannot ignore it.

**"dae-like structure"** means **staged steps inside the skill's own procedure**: brief, palette by
role, draw or pixelate, validate, render, look, iterate, export. It does not use any dae machinery
(resolved, D6). Output defaults to `./pixel-art/<name>/`.

**In scope:**
- A Go module inside the skill dir: OKLab/OKLCH math, ramps, contrast and accent suggestion, fixed
  palettes and presets, the sprite format (role and fixed modes), validator, quantizer, renderer,
  color audit, and a `pixelart` CLI with subcommands `validate`, `render`, `quantize`, `check`,
  `ramp`, `accent`, `palettes`.
- Outputs: indexed PNG per frame, a horizontal sprite sheet, an animated GIF (when there is more
  than one frame), and nearest-neighbor upscaled previews.
- `SKILL.md` driving the staged procedure, including how to choose a contrasting accent per main
  color and the role budget per size.
- Index entries in `AGENTS.md` and `agent-agnostic/AGENTS.md`.
- Go tests for the color math, ramps, the role and limit rules, quantization, and the CLI.

**Out of scope (each is a possible follow-up, not a hidden subphase):**
- Generating the "regular image" itself (D7).
- Hand-overriding one generated shade with an exact hex value. To get exact colors, use fixed
  mode.
- Animated GIF input, non-square canvases, sizes other than 16/32/64, layers, and editing tools.
- An Antigravity port (D9).
- Any coupling to dae: no run dir, no progress log, no hooks, no `report-verdict.sh`.
- Project docs. Writing the docs is the record stage's job (`documenter` → `document-local`).

**Mid-build amendment (11-29-26, hook fix): Phase 5.** Two universal hooks break on a Go
module nested below the repo root, which is exactly the layout this skill introduces
(`agent-agnostic/skills/pixel-art/go.mod`):
- `agent-agnostic/hooks/workflow-diff-check.sh` (the global Stop hook) runs `go test ./<dir>`
  from the repo root, in its block headed "Go: go test on the packages of changed files"
  (lines 100–107). For a nested module this always fails with "go: cannot find main module", so
  it blocks every stop of this run. **5.1 fixes it. The user explicitly approved this fix.**
- `agent-agnostic/hooks/smart-test.sh`, on a single `*_test.go` edit, runs `go test <file>` as
  `command-line-arguments` from the hook's own working directory (`run_go_tests`, lines 404–415).
  That fails for any test that imports a sibling package: "package pixelart/internal/palette is
  not in std", or "cannot find main module" from the repo root. Lane 1 found this while checking
  A4 (`.artifacts/reports/l1-exit.md`).
  **5.2 is a proposed fix. It needs the user's confirmation before it is dispatched**, because the
  user approved only the workflow-diff-check fix.

Both hooks are universal (`agent-agnostic/hooks/`). They install to `~/.claude/hooks/` through the
same `push-main` → `sync-install.sh` landing as the skill. **Until that sync, the INSTALLED Stop
hook (`~/.claude/hooks/workflow-diff-check.sh`) is still the broken copy.** So merging 5.1 into
the branch does not by itself stop the blocking during this run. Phase 5 changes no pixel-art
file and no lane 2/3 subphase.

**Landing (repo-specific, `.claude/rules/source-push-sync.md`):** this repo uses no PRs. The run
lands through the **`push-main`** skill: a local squash of `feature/pixel-art-skill` into `main`,
then a push with confirmation, then **`agent-agnostic/hooks/sync-install.sh <pushed-range>`**, which
installs into `~/.claude/skills/pixel-art/`. `push-pr` is not used. `sync-install.sh` copies
`agent-agnostic/skills/<name>/**` as a whole directory (lines 13, 127) and skips only `AGENTS.md`
and `.gitkeep` (line 123), so the Go source, `go.mod`, and `testdata/` install along with
`SKILL.md`.

## Stack & MAJOR versions

There is no manifest yet: this plan creates the first `go.mod` in the repo (`find . -name go.mod`
returned nothing). Verified on this machine 11-29-26:

| Tool | Version | How verified |
|---|---|---|
| Go | **go1.27.4 linux/amd64** | `go version` |
| gofmt | ships with Go (`/usr/bin/gofmt`) | `which gofmt` |
| golangci-lint | **not installed** | `which golangci-lint` printed nothing; `smart-lint.sh` falls back to `go vet` (lines 404–417, 451–464) |
| Python / Pillow / uv | 3.11.7 / 10.3.0 (pyenv global only) / present | recorded only as the basis for D2; not used |

Go stdlib facts the design depends on:
- `png.Encode` of an `*image.Paletted` writes an **indexed** PNG. A scratch program round-tripped
  a 2-color paletted image back as `*image.Paletted` with `len(Palette) == 2`.
- `gif.GIF{Image []*image.Paletted; Delay []int /*1/100 s*/; LoopCount; Disposal []byte; Config;
  BackgroundIndex}` + `gif.EncodeAll` (`go doc image/gif.GIF`).
- PNG, JPEG, and GIF decoders are in the stdlib. There is **no stdlib resize**, so downscaling is
  written here (2.3).
- `color.Palette.Index` and `draw.FloydSteinberg` match by RGB distance (`go doc`). **The plan uses
  neither.** Nearest-color matching and dithering are done in OKLab, so that dithering can skip
  transparent cells.
- OKLab needs only `math`. The reference values used in 1.2 (`#ff0000` → L 0.6280, C 0.2577,
  h 29.23°; white L 1, C 0; black L 0) were reproduced by a scratch program on 11-29-26 and
  **independently confirmed by the round-2 gate** against the W3C CSS WG
  `css-color-4/conversions.js` matrices. The builder transcribes the matrices from that source,
  not from memory.

**`go.mod`:** `module pixelart`, `go 1.22`. 1.22 is the floor for range-over-int and per-iteration
loop variables, and it is below the installed 1.27, so no toolchain download is triggered.
**No `require` lines: stdlib only.**

## Conventions to enforce

- **Go (`~/.claude/CLAUDE.md`):** no `interface{}`/`any`; concrete structs for JSON. No
  `time.Sleep`. No custom error hierarchies: errors are `fmt.Errorf("…: %w", err)` /
  `errors.Join`, and validation problems are a plain value type
  `Problem{Frame, Row, Col int; Msg string}`. No versioned names, no TODOs, early returns,
  meaningful names, concrete constructors, godoc on every exported symbol, and table-driven tests.
  Layout is `cmd/` + `internal/`.
- **Lint/format gate:** `gofmt` and `go vet ./...` must be clean, and hook failures block.
- **`minimal-code-comments`:** tests are not exempt; godoc on exported symbols is required.
- **`optional-inputs-are-not-dead-code`:** optional flags and fields (`--dither`, `--resample`,
  `--scale`, `step`, `hue_shift`, `aux`, a second neutral) stay even when no sample uses them.
- **Skill frontmatter** (pattern: `agent-agnostic/skills/orchestrate/SKILL.md`): `name`,
  `description`, `domain: universal`, `rules`, `model: sonnet`, `model-fallback: [gemini-pro]`
  (`model-policy`). No `context: fork`.
- **No repo-layout references** in the skill (root `AGENTS.md`). `SKILL.md` finds its code through
  the skill base directory.
- **No bash for tool logic** (the ask). The `go build` line in `SKILL.md` invokes the tool; it is
  not tool logic.
- **No dae coupling** (the ask).

## Pinned interface (shared by every lane)

### Color limit

- `DefaultMaxColors(size) = size/4 + 4` (8, 12, 20). `MaxColorsCeiling(size) = size` (16, 32, 64).
  `RoleModeCap = 14`.
- **`max_colors` is optional** (planner decision, D4). It defaults from the size; if present, it
  must be in `2..size`.
- **Base count**: in role mode, the number of ramps across all role slots; in fixed mode, the
  number of colors. Rule: base count ≤ `max_colors` in effect. In role mode, additionally
  `max_colors ≥ 7` (the required minimum, see R1). Shades never count.
- `validate` and `render` always print three things: the limit in effect and its source
  (`default`/`file`), the base count, and the **total distinct rendered colors**.

### Shade ramps (D10, D11)

A ramp is declared by a base color plus the shades it uses (any subset of the five, at least one).
Generation happens in OKLCH, with base = (L₀, C₀, h₀).
- **The base shade is the declared hex exactly.** It is not regenerated or clamped.
- **Lightness:** generated shades target L₀ ± s and L₀ ± 2s, where `s` = `step` (default 0.12,
  allowed 0.04–0.20). Generated shades must lie in [0.10, 0.96]. On each side, headroom
  h = (0.96 − L₀) above, or (L₀ − 0.10) below. If h < 2s, that side's step shrinks to h/2.
  If h ≤ 0, that side has **no** shades.
- **Availability rule (round-2 finding 1):** a ramp emits only the shades that stay distinct.
  Working outward from the base, a generated shade is **available** only if its final 8-bit hex
  differs from the base and from every shade already emitted on that ramp. An unavailable shade has
  no color, and declaring a key for it is a validation problem (R4). So `#000000` (L 0) has exactly
  {base, light, lighter}, and `#ffffff` (L 1) has exactly {darker, dark, base}. The same rule
  covers any base whose rounding collapses a shade.
- **Hue shift:** each step toward dark rotates toward 265°; each step toward light rotates toward
  85°. The rotation is `hue_shift` degrees per step (default 6, allowed 0–20), along the shorter
  arc, never past the target. Skipped when C₀ < 0.02.
- **Chroma:** dark/light = C₀·0.90, darker/lighter = C₀·0.75. Out-of-gamut results are fixed by
  chroma bisection at fixed L and h, then rounded to `#RRGGBB`.
- Generation is a pure function of (base, step, hue_shift).

### Contrast and accents (D13, D15)

- `Contrast(a, b)` = Euclidean distance in OKLab between two base colors. Black vs white = 1.0.
- `MinAccentContrast = 0.20`. Each role accent's base must be at least this far from its main's
  base (R3).
- `SuggestAccents(main)` returns 3 candidates, in a fixed order, each with its contrast value.
  **Every candidate is guaranteed to pass: contrast ≥ `MinAccentContrast` against the main,
  measured on the final rounded hex.** Construction:
  1. **Seeds.**
     - Chromatic main (C₀ ≥ 0.02): the complement (h₀ + 180°) and the two split complements
       (h₀ + 150°, h₀ − 150°), each at C = C₀ and L = 1.10 − L₀ (L mirrored around 0.55), clamped
       to [0.10, 0.96].
     - Near-gray main (C₀ < 0.02): hues 85°, 265°, and 25°, at C = 0.10 and the same mirrored L.
  2. **Fallback (round-3 finding 1).** Applied to any seed whose contrast is below 0.20:
     - (a) Raise its chroma to max(C, 0.12) at fixed L and h, gamut-map, round, and re-check.
     - (b) If it still fails, move its L toward the **far end** in steps of 0.02, gamut-mapping,
       rounding, and re-checking after each step, until it passes. The far end is 0.96 if
       L₀ < 0.55, else 0.10.
  3. **Why this terminates.** OKLab distance ≥ |ΔL|. The far end is always at least 0.41 in L
     away from any L₀, and gamut mapping keeps L. So step (b) always reaches a passing color by the
     far end at the latest.
  4. A seed that already passes is returned unchanged.
  5. If two candidates round to the same hex, the later one takes one more 0.02 L step toward the
     far end, repeated until it is distinct.
  6. The result is deterministic.

### Sprite source file (`*.sprite.json`), D3

**Role mode** (the default for the draw path):

```json
{
  "name": "knight",
  "size": 16,
  "mode": "roles",
  "max_colors": 8,
  "roles": {
    "primary":          {"base": "#5a6988", "keys": {"darker": "a", "dark": "b", "base": "c", "light": "d"}},
    "primary_accent":   {"base": "#e4a672", "keys": {"base": "e", "light": "f"}},
    "secondary":        {"base": "#b13e53", "keys": {"dark": "g", "base": "h"}},
    "secondary_accent": {"base": "#38b764", "keys": {"base": "i"}},
    "tertiary":         {"base": "#8b5a2b", "keys": {"base": "j"}},
    "tertiary_accent":  {"base": "#73eff7", "keys": {"base": "l"}},
    "neutrals": [
      {"name": "outline", "base": "#000000", "keys": {"base": "k", "light": "m"}}
    ],
    "aux": []
  },
  "frames": [{"duration_ms": 150, "rows": ["....kkkkkkkk....", "..."]}]
}
```

Every ramp object takes optional `name`, `step`, and `hue_shift`, and a required `keys` object with
any of the five shade names. `keys` is a struct with five optional string fields, not a map.

**Fixed mode** (role-less; for presets and exact palettes):

```json
{"name": "gbslime", "size": 16, "mode": "fixed", "colors": [{"key": "0", "color": "#0f380f"}], "frames": [{"duration_ms": 150, "rows": ["0000000000000000", "..."]}]}
```

Both examples are abbreviated: the `rows` arrays are cut short and the fixed palette lists one color. They are not fixtures.

**Key alphabet:** a key is one printable ASCII character from 0x21–0x7E, except `.` (transparent),
`"`, and `\`, which makes 91 keys. That covers the role-mode maximum of 14 × 5 = 70 shade keys and
the fixed-mode maximum of 64 colors. Auto-assignment (quantize) order is `0-9`, `A-Z`, `a-z`, then
the remaining punctuation in ASCII order.

**Palette order** (what `ToPaletted` and every output use): index 0 = transparent. In role mode:
primary, primary_accent, secondary, secondary_accent, tertiary, tertiary_accent, neutrals in order,
aux in order, each with its declared shades darker → lighter. In fixed mode: declared order.

### Validation rules

The validator reports **all** problems in one pass.

Common:
1. `size` ∈ {16, 32, 64}.
2. `mode` is present and ∈ {`roles`, `fixed`}. Fields belonging to the other mode are a problem
   (`DisallowUnknownFields` plus a mode check).
3. If `max_colors` is present, it is in `2..size`. Base count ≤ limit in effect.
4. Keys are from the key alphabet and unique across the palette.
5. Every hex is `#RRGGBB`. `step` and `hue_shift` are within their ranges.
6. **All resolved rendered colors are distinct across the whole palette** (every shade of every
   ramp, or every fixed color). The message names both keys.
7. At least 1 frame. Exactly `size` rows of exactly `size` characters each.
8. Every character is a declared key or `.`, reported with frame, row, and column.
9. `duration_ms` is in 20..10000.
10. Warning (exit 0): a declared shade or color that no frame uses.

Role mode:
- **R1 (D14):** `primary`, `secondary`, `tertiary`, `primary_accent`, `secondary_accent`, and
  `tertiary_accent` are each required (exactly one ramp each). `neutrals` holds 1–2 ramps.
  `aux` holds 0–6 ramps at every size. So the base count is 7–14, and a limit in effect below 7
  is a problem that names the minimum and points to `mode: fixed`.
- **R2:** base count ≤ `min(limit, 14)`.
- **R3 (D15):** `Contrast(main.base, accent.base)` ≥ 0.20 for each of the 3 pairs. The message
  prints the value and points at `pixelart accent <main>`.
- **R4:** every declared shade key belongs to an **available** shade of its ramp (the availability
  rule). The message names the base and the side that ran out of headroom.
- **R5:** warning if a neutral's base has C > 0.06 ("neutral looks colored").
- **R6 (D16):** warning if `aux` is non-empty at size 16 ("aux colors are rarely needed at 16 px").
  This is not an error.

Fixed mode:
- **F1:** 1 ≤ len(`colors`) ≤ limit. There are no ramps and no shades.

### CLI (`pixelart`)

Exit codes everywhere: 0 ok, 1 rule violation or invalid input, 2 usage error.
- `validate <file>`: exit 0 when valid (warnings and the three counts go to stderr). Exit 1 with
  one line per problem.
- `render <file> [--out <dir>] [--scale N] [--no-gif] [--no-sheet]`: validates first and
  **refuses** an invalid sprite before creating any file or directory. There is no bypass. `--out`
  defaults to `./pixel-art/<name>/`. Writes `<name>-f<NN>.png` per frame, `<name>-sheet.png`,
  `<name>.gif` (2+ frames, looping forever), and an `@<N>x` copy of each. Default N = 512/size;
  `--scale` takes 1..64.
- `quantize <img>... --size 16|32|64 [--mode roles|fixed] [--colors N] [--palette <preset|file>]
  [--dither none|fs] [--resample box|nearest] [--alpha-threshold 0..255] [--duration-ms D]
  [--name S] [--out <file>]`:
  - Each image is one frame, sharing one palette.
  - `--colors` is the **base** budget (default `DefaultMaxColors`, must be ≤ size). In role mode,
    a value below 7 is a usage error (exit 2) whose message points to `--mode fixed`.
  - `--palette` implies `--mode fixed`. Default mode is `roles`.
  - `--out` defaults to `./pixel-art/<name>/<name>.sprite.json`.
  - Output always passes `validate`.
- `check <file.png> [--max-colors N] [--sprite <file>]`: prints the distinct opaque color count.
  `--max-colors` fails (exit 1) if the count is > N. `--sprite` fails if any opaque pixel's color is
  not in that sprite's resolved palette. With neither flag it only reports (exit 0).
- `ramp <#RRGGBB> [--step S] [--hue-shift D]`: prints the 5 shades (name, hex, OKLCH), with
  unavailable shades shown as `-`.
- `accent <#RRGGBB>`: prints `SuggestAccents` with contrast values.
- `palettes`: lists the built-in fixed presets.

### Package boundaries

| Package | Owns |
|---|---|
| `internal/palette` | hex parse/format, fixed `Palette`, presets (embedded), palette files; OKLab/OKLCH, gamut mapping, `Nearest`, `GenerateRamp` (with availability), `Contrast`, `SuggestAccents` |
| `internal/sprite` | file types for both modes, JSON load/save, limit functions, palette resolution and ordering, `Validate` returning `[]Problem` + warnings + counts, `ToPaletted` |
| `internal/render` | frame PNG, sheet, GIF, nearest-neighbor upscale |
| `internal/audit` | distinct-color count and palette membership over an `image.Image` (stdlib only, no project imports) |
| `internal/quantize` | crop, resample, alpha mask, neutral/chromatic split, grouping, role assignment, ramp fitting, fixed mode, OKLab dithering, building a `sprite.Sprite` |
| `cmd/pixelart` | flags and dispatch only |

Paths below are relative to **`agent-agnostic/skills/pixel-art/`**, written `<skill>/`.

---

## Phase 1: Module foundation

**1.1: Go module skeleton and fixed-palette package**
- **File scope:** `<skill>/go.mod`, `<skill>/internal/palette/palette.go`,
  `<skill>/internal/palette/presets.go`, `<skill>/internal/palette/presets/pico8.hex`,
  `<skill>/internal/palette/presets/gb4.hex`, `<skill>/internal/palette/palette_test.go`.
- **Pattern to follow:** standard `internal/` layout (`~/.claude/CLAUDE.md`); `embed` for presets.
  A `.hex` file is one `#RRGGBB`/`RRGGBB` per line; blank lines and `;` comment lines are ignored.
- **Acceptance criteria:** `ParseColor` accepts `#a1B2c3` and `a1b2c3` and rejects `#abc`,
  `#gggggg`, and an empty string, each with a wrapped error. `Load`/`Preset` reject duplicate
  colors. `Preset("pico8")` has 16 entries and `Preset("gb4")` has 4. An unknown preset error names
  the known presets. `go.mod` is exactly `module pixelart` + `go 1.22`.
  **A4 (round-3 finding 6):** on the lane's first `.go` edit, the builder runs `smart-test.sh` (the
  installed hook, as wired) once against that file, to exercise its nested-module path. The exit
  report records the command and outcome. A failure is a hook issue to report, not to route
  around.
- **Test approach:** table-driven.
- **Test oracle:** new contract tests.

**1.2: OKLab/OKLCH math, shade ramps, contrast and accent suggestions**
- **File scope:** `<skill>/internal/palette/oklab.go`, `<skill>/internal/palette/ramp.go`,
  `<skill>/internal/palette/accent.go`, `<skill>/internal/palette/oklab_test.go`,
  `<skill>/internal/palette/ramp_test.go`, `<skill>/internal/palette/accent_test.go`.
- **Pattern to follow:** matrices transcribed from W3C `css-color-4/conversions.js` (see Stack).
  Ramp, availability, contrast, and accent rules exactly as pinned above.
- **Acceptance criteria:**
  - Conversion: `#ffffff` → L 1.000, C 0.000. `#000000` → L 0.000. `#ff0000` → L 0.628 ± 0.002,
    C 0.258 ± 0.002, h 29.2° ± 0.5°. sRGB → OKLab → sRGB returns the same 8-bit value for every
    color of a 16-levels-per-channel grid.
  - `Nearest` uses OKLab distance, with ties broken by lowest index.
  - **Ramp grid (fixed per round-2 finding 1):** for every base on the 64-color grid
    (4 levels/channel), the available shades are pairwise distinct, their L strictly increases
    darker → lighter, the base shade equals the input hex, and every shade is in gamut.
    `#000000` yields **exactly** {base, light, lighter}. `#ffffff` yields **exactly**
    {darker, dark, base}. Every base with L₀ in [0.18, 0.88] (≥ 0.08 headroom per side) yields all
    5 at default step.
  - Hue moves toward 265° on the dark side and 85° on the light side, never past the target. Gray
    bases have no hue change. `hue_shift` 0 gives pure lightness. Out-of-range `step`/`hue_shift`
    return an error. Same inputs give identical output.
  - `Contrast(#000000, #ffffff)` = 1.000 ± 0.001, and `Contrast(x, x)` = 0.
  - **`SuggestAccents`** (per the pinned construction):
    - For every base on the 64-color grid **and** for `#5a6988`, `#000055`, `#550000`,
      `#ffff55`, and `#aaffff` (the muted and extreme bases round 3 found failing the seed-only
      rule), it returns exactly 3 in-gamut, pairwise-distinct candidates, each with contrast ≥ 0.20
      measured on its returned hex.
    - For `#5a6988` (L ≈ 0.52, C ≈ 0.053), the seeds alone score about 0.10–0.12, so the test
      asserts the fallback ran: each returned candidate differs from its seed.
    - For a saturated base whose complement seed already passes (`#ff0000`), the complement is
      returned unchanged.
    - Output is deterministic.
- **Test approach:** table-driven, plus generated grids.
- **Test oracle:** new contract tests.

**1.3: Sprite source format: roles and fixed modes, parse, resolve, validate**
- **File scope:** `<skill>/internal/sprite/sprite.go`, `<skill>/internal/sprite/validate.go`,
  `<skill>/internal/sprite/sprite_test.go`, `<skill>/internal/sprite/validate_test.go`,
  `<skill>/internal/sprite/testdata/*.sprite.json`.
- **Pattern to follow:** "Pinned interface → Sprite source file / Validation rules" as written.
  `encoding/json` with `DisallowUnknownFields`. Role slots are pointer fields so a missing slot is
  detectable. Ramp colors come from 1.2.
- **Acceptance criteria:**
  - Each of rules 1–9, R1–R4, and F1 has a fixture that triggers exactly that problem, with
    frame/row/col where they apply. Rule 10, R5, and R6 produce warnings, not problems. A file
    breaking several rules reports all of them.
  - **Counting cases (bases count, shades do not):**
    - 16 px, role mode, no `max_colors`: 7 ramps all using 5 shades passes (7 bases ≤ 8, and
      35 rendered colors is reported). 9 ramps fails (default 8).
    - 32 px, no `max_colors`, 12 ramps passes; 13 fails.
    - 64 px, no `max_colors`, 14 ramps passes (role cap 14 < default 20). 15 is impossible in role
      mode: R1's aux maximum of 6 fires.
    - 64 px, fixed mode, `max_colors: 64` with 64 colors passes; 65 fails.
    - 16 px, role mode, `max_colors: 6` fails, naming the minimum of 7.
  - Missing `tertiary_accent` fails R1. An accent at contrast 0.10 from its main fails R3 with the
    value printed. A `#000000` neutral declaring a `dark` key fails R4. Two ramps whose shades
    collide fail rule 6.
  - The reported total distinct rendered colors equals `len(ToPaletted palette) − 1`.
  - `ToPaletted` follows "Palette order", and its pixels match the rows. `Save`/`Load` round-trips,
    and `Save` output is deterministic.
- **Test approach:** table-driven over fixtures, plus a round-trip test.
- **Test oracle:** new contract tests.

## Phase 2: Engines

**2.1: Renderer: indexed PNG frames, sprite sheet, GIF, nearest-neighbor preview**
- **File scope:** `<skill>/internal/render/render.go`, `<skill>/internal/render/render_test.go`.
- **Pattern to follow:** stdlib `image/png`, `image/gif` (`EncodeAll`, global palette in
  `Config.ColorModel`, `DisposalBackground`, `BackgroundIndex` 0 = transparent, `LoopCount` 0),
  and `sprite.ToPaletted`. Upscaling copies each index into an N×N block with the same palette.
- **Acceptance criteria:**
  - (a) Frame PNGs decode as `*image.Paletted` at size×size, with `len(Palette)` = rendered color
    count + 1.
  - (b) The sheet is (size·frames)×size, with frame i at x = i·size.
  - (c) The GIF has the same frame count, `Delay[i] = round(duration_ms/10)`, `LoopCount` 0, and
    every palette length ≤ rendered count + 1.
  - (d) Every N×N upscale block is one index equal to its source pixel.
  - (e) Render functions take an already validated sprite; the refusal lives in 4.1.
  - (f) Two renders are byte-identical.
- **Test approach:** render 1.3's fixtures into `t.TempDir()`, decode, and assert.
- **Test oracle:** new contract tests.

**2.2: Color audit of any PNG**
- **File scope:** `<skill>/internal/audit/audit.go`, `<skill>/internal/audit/audit_test.go`.
- **Pattern to follow:** plain functions over `image.Image` using `color.NRGBAModel`. **Imports the
  stdlib only, no other package of this module.** That is why it is its own lane with no `after:`
  edge (round-2 finding 3): it can genuinely start immediately, in parallel with lane 1.
- **Acceptance criteria:**
  - `CountColors(img, alphaThreshold)` counts the distinct opaque RGB colors and ignores pixels
    below the threshold. It works on paletted and `*image.NRGBA` images alike. A 40-entry palette
    whose pixels use 3 colors counts 3.
  - `OutsidePalette(img, allowed []color.NRGBA, alphaThreshold)` returns the coordinates of opaque
    pixels whose color is not in `allowed` (empty when all are members).
  - **No `go.mod` in the diff (round-3 finding 5).** The lane's child worktree is cut before 1.1's
    `go.mod` exists. The builder may create a temporary `go.mod` (and `go.sum`, if any) at
    `<skill>/` to run its tests, but **must delete both before writing the exit report**. The
    lane's committed diff and its exit report's file list contain **only**
    `<skill>/internal/audit/audit.go` and `<skill>/internal/audit/audit_test.go`.
    `git status --porcelain` in the child worktree shows no `go.mod`/`go.sum` at exit.
- **Test approach:** table-driven over images built in the test.
- **Test oracle:** new contract tests.

**2.3: Quantizer: raster image to a role-structured or fixed sprite source**
- **File scope:** `<skill>/internal/quantize/quantize.go`, `<skill>/internal/quantize/resample.go`,
  `<skill>/internal/quantize/roles.go`, `<skill>/internal/quantize/fixed.go`,
  `<skill>/internal/quantize/dither.go`, `<skill>/internal/quantize/quantize_test.go`,
  `<skill>/internal/quantize/roles_test.go`, `<skill>/internal/quantize/dither_test.go`.
- **Pattern to follow:** D17. Color math comes from 1.2, types from 1.3. The output is **checked by
  `sprite.Validate` before it is returned**. An invalid result is a bug and returns an error.
- **Shared steps:**
  1. Center-crop to a square, then resample to `size` (`box` = alpha-weighted average, `nearest` =
     block center).
  2. **Alpha mask:** a cell with alpha below the threshold is transparent. The mask is final.
  3. Convert the opaque cells, pooled across all frames, to OKLab. Frames share one palette.
- **Role mode (default):**
  1. Split cells into neutral (C < 0.05) and chromatic.
  2. **Neutrals:**
     - Use 2 neutral groups (median cut on L) if the budget is ≥ 8 and the neutral pixels span
       ΔL ≥ 0.3. Otherwise use 1.
     - If there are no neutral pixels, generate one neutral at L 0.15, C 0.
  3. **Chromatic groups (round-3 finding 2).** Median cut always returns exactly k boxes, so
     "distinguishable" is defined by an explicit merge rule:
     - (a) Median cut on the (a, b) plane into k = 12 boxes, or fewer if there are fewer distinct
       (a, b) points.
     - (b) **Merge:** repeatedly merge the two groups whose pixel-weighted (a, b) centroids are
       closest, while that distance is < `HueMergeDistance` = 0.06. After this, every pair of
       remaining groups is ≥ 0.06 apart in (a, b). That is the definition of "distinguishable".
     - (c) **Fit:** while the group count exceeds slots = min(budget − neutrals, 12), merge the
       closest pair regardless of distance.
     - (d) If fewer than 3 groups remain, **exit 1** with a message recommending `--mode fixed` or
       the draw path.
     - Tie-breaks everywhere: lower group index first.
  4. **Roles:**
     - **Mains:** primary, secondary, and tertiary are the 3 largest groups by pixel count. Ties go
       to the smaller centroid hue angle.
     - **Accents:** for each main in that order, the accent is the largest unassigned group with
       `Contrast` ≥ 0.20. If no such group exists, use the first `SuggestAccents` candidate. It is
       generated, carries no pixels, and has only its `base` key declared, which gives a warning.
     - **Aux:** the remaining groups become aux, capped at 6.
     - **Over budget:** if generated accents push the base count over the budget, drop the
       least-covered aux until it fits, and remap their cells.
  5. **Ramps:**
     - For each group: `step` = clamp((L₉₀ − L₁₀)/4, 0.04, 0.20), `hue_shift` 6.
     - The base is the group's mean (a, b) at its median L.
     - Expand the base into its ramp, keeping only available shades.
  6. **Mapping:**
     - Map each opaque cell to the nearest available shade in OKLab, across all ramps.
     - Declare only the shades in use. A generated filler keeps its `base` key.
- **Fixed mode** (`--mode fixed` or `--palette`):
  - With `--palette`, map each cell to the nearest preset or file color. Then repeatedly drop the
    least-used color and remap its cells until the count is ≤ budget.
  - Without `--palette`, run median cut in OKLab into ≤ budget colors.
  - Emit the result as `colors`.
- **Dithering:**
  - `--dither fs` is Floyd–Steinberg in OKLab, run after the palette is final.
  - The only candidates are the opaque palette colors; **transparent is never a candidate**.
    Transparent cells neither receive nor pass on error.
- **Acceptance criteria:**
  - **Budget enforcement:** for every input (gradient, noise, multi-hue, half-transparent,
    non-square, multi-frame) and size, base count ≤ budget (default `size/4+4`). `--colors` > size
    is a usage error. In role mode, `--colors` < 7 is a usage error (round-3 finding 3) whose
    message points to `--mode fixed`.
  - **Satisfiability:** with any budget ≥ 7, the role-mode steps always fit. Neutrals are 2 only
    when the budget is ≥ 8, and dropping every aux leaves neutrals + 6 ≤ budget. Tested at budget 7
    and 8 with an input that forces generated accents.
  - **Role structure:** every role-mode output has all 6 role slots, 1–2 neutrals, ≤ 6 aux, and
    every accent pair at ≥ 0.20.
  - Multiple frames share one palette.
  - **Three-block fixture (round-3 finding 2).**
    - Setup: a 32×32 opaque image of 3 equal vertical blocks, built in OKLCH at hues 30°, 150°,
      and 260° with C = 0.08. Each block holds 5 horizontal bands at L 0.40, 0.48, 0.56, 0.64, and
      0.72. The test asserts every fixture color is in gamut before using it.
    - Run at the default budget of 12.
    - **Groups:** after merging, exactly 3 chromatic groups remain.
    - **Mains:** primary, secondary, and tertiary are those 3 groups (block areas are equal, so the
      hue tie-break orders them 30°, 150°, 260°). Each main's base hue is within ±10° of its block
      hue, and each main declares ≥ 4 shades in use.
    - **Accents:** no unassigned group remains, so all 3 accents are generated `SuggestAccents`
      candidates, each with a warning and contrast ≥ 0.20.
    - **Neutral:** one generated neutral, since there are no neutral pixels.
    - **Base count:** 7.
  - **Black/white case (round-2 finding 1):** a flat black-and-white 2-color input:
    - in role mode, exits 1 with the `--mode fixed` advice (no chromatic groups);
    - in fixed mode with default budget, gives exactly 2 colors, `#000000` and `#ffffff`.
    - A colored image with black outlines puts black in a neutral whose ramp declares only
      available shades (no `dark`/`darker`).
  - **Opaque/transparent preservation:** in both dither modes, the output's transparent set
    equals the step-2 mask exactly.
  - `--palette pico8` at 16 px uses ≤ 8 colors, all pico8 members.
  - `--palette gb4` uses ≤ 4.
  - Key auto-assignment follows the alphabet order.
  - Output is deterministic.
- **Test approach:** table-driven over generated images. Every output is asserted through
  `sprite.Validate`, plus role, count, and mask checks.
- **Test oracle:** new contract tests.

## Phase 3: Skill surface

**3.1: SKILL.md with the staged procedure and palette-role teaching**
- **File scope:** `agent-agnostic/skills/pixel-art/SKILL.md`.
- **Pattern to follow:** `agent-agnostic/skills/orchestrate/SKILL.md` frontmatter. The description
  is user-facing: it names `/pixel-art`, the triggers (pixel art, sprite, sprite animation,
  16/32/64 px), and "not part of the dae workflow". Stages:
  0. **Build:** `go build -C <skill base dir> -o "${XDG_CACHE_HOME:-$HOME/.cache}/pixel-art/pixelart" ./cmd/pixelart`.
     Run it every time, since it is incremental. Stop and tell the user if Go is missing.
  1. **Brief:** subject, size, frames, and any held item. The base budget is `size/4+4`.
  2. **Palette by role.** This teaches:
     - **Mains by area:** primary = the largest material (a knight's armor), secondary = the next
       (a cape), tertiary = the third (a belt, hair).
     - **One accent per main that sticks out against it:** take the complementary or
       split-complementary hue, or the same hue with a big lightness jump. Run
       `pixelart accent <main>` and pick a candidate. The validator rejects contrast below 0.20.
     - **Neutrals:** 1–2, typically a near-black outline and/or a near-white highlight. Black can
       only go lighter and white only darker.
     - **Aux** only for held items or effects (a blue fireball, a sword). Skip aux at 16 px.
     - **Budget table:** 16 px: 6 + 1–2 neutrals = 7–8, aux 0. 32 px: up to 12, so up to 4 aux.
       64 px: role cap 14, so up to 6 aux.
     - **Shades are free:** preview each ramp with `pixelart ramp`, and use as many of the 5 shades
       as reads well.
     - **Fixed mode** is for presets (`pico8`, `gb4`) or exact palettes only.
  3. **Make:** draw (write the role-mode `.sprite.json`) or pixelate (`quantize` on a supplied
     image; the agent cannot generate one itself).
  4. **Validate:** fix every problem. Never raise `max_colors` or drop a role to get past an error
     without the user agreeing.
  5. **Render:** to `./pixel-art/<name>/` by default.
  6. **Look:** Read the `@Nx` PNG, judge silhouette, contrast, shading, and animation, then iterate.
  7. **Export:** report the paths and run `pixelart check <png> --sprite <file>`.
  Keep it terse (`minimal-code-comments`).
- **Acceptance criteria:**
  - Every command, flag, field, and role name in `SKILL.md` exists in the Pinned interface.
  - It does not reference repo paths or dae terms.
  - Frontmatter has all six fields.
  - It states that only base colors count and that shades are free.
- **Test approach:** checked in 4.2 against the built binary.
- **Test oracle:** equivalence check (SKILL.md vs the CLI's real behavior, at 4.2).

**3.2: Index entries in the repo's AGENTS.md files**
- **File scope:** `AGENTS.md` (the `agent-agnostic/skills/` line of the tree),
  `agent-agnostic/AGENTS.md` (a `pixel-art` row in "Entry points" next to `orchestrate`).
- **Pattern to follow:** the `orchestrate` row.
- **Acceptance criteria:** both files name `pixel-art` once as a user-invoked, non-dae entry point.
  Nothing else changes.
- **Test approach:** `git diff` shows only those lines.
- **Test oracle:** equivalence check (index entries vs the skill that exists).

## Phase 4: Integration and verification

**4.1: `pixelart` CLI wiring and end-to-end CLI tests**
- **File scope:** `<skill>/cmd/pixelart/main.go`, `<skill>/cmd/pixelart/main_test.go`.
- **Pattern to follow:** stdlib `flag`, one `FlagSet` per subcommand, dispatch only. `check
  --sprite` loads and validates the sprite, then passes its resolved palette to
  `audit.OutsidePalette`.
- **Acceptance criteria:**
  - Every subcommand, flag, default, output path, and exit code matches "Pinned interface → CLI".
  - `render` on an invalid sprite creates no files or directories and exits 1.
  - `render` without `--out` writes under `./pixel-art/<name>/`.
  - `validate` prints the limit and its source, the base count, and the rendered-color count.
  - The chain `quantize` → `validate` → `render` succeeds on a generated multi-hue image, and
    `check --sprite` passes on every native PNG produced.
  - `check` on a PNG with one off-palette pixel and `--sprite` exits 1 and prints its coordinate.
  - `ramp #000000` shows `dark` and `darker` as `-`.
  - `accent #5a6988` prints 3 candidates, each with contrast ≥ 0.20 (the fallback-adjusted ones
    from 1.2).
  - `quantize --mode roles --colors 6` exits 2 with a message naming `--mode fixed`.
  - A bad subcommand or flag exits 2.
  - **Audit tests in the real module (round-3 finding 5):** `go test ./internal/audit/...` passes
    when run from `<skill>/` against 1.1's committed `go.mod`, and no other `go.mod` exists under
    `<skill>/`.
- **Test approach:** `TestMain` builds the binary once into a temp dir. Each case runs it as a
  subprocess with its working directory set to `t.TempDir()`, table-driven.
- **Test oracle:** new contract tests.

**4.2: Full verification and worked samples**
- **File scope:** none in the product tree. Samples go to the scratch or run dir.
- **Pattern to follow:** CLAUDE.md "Reality Checkpoints".
- **Acceptance criteria:**
  - In `<skill>/`: `gofmt -l .` prints nothing, and `go vet ./...` and `go test ./...` pass.
  - The `SKILL.md` stage-0 line builds the binary.
  - Walking the stages produces three samples, each of which validates, renders, and passes
    `check --sprite`:
    - (a) a hand-drawn 16x16 2-frame role sprite with 3 mains + 3 accents + 1 neutral = 7 bases;
    - (b) a 32x32 role-mode pixelation of a generated multi-hue image within 12 bases, with and
      without `--dither fs`;
    - (c) a 16x16 fixed-mode `--palette gb4` sprite.
  - Every documented command is accepted (closes 3.1).
  - A 16-px role sprite with 9 bases, and one missing `tertiary_accent`, are each rejected by
    `validate` and `render`.
- **Test approach:** run the suite plus the walkthrough, with outputs listed in the exit report.
- **Test oracle:** existing suite (1.1–4.1 tests) plus a manual end-to-end check.

---

## Phase 5: Hook fixes for nested Go modules (mid-build amendment)

**5.1: workflow-diff-check.sh runs go test per nearest go.mod**
- **File scope:** `agent-agnostic/hooks/workflow-diff-check.sh` (the Go block only, lines
  100–107, plus one small helper defined beside it), and a new
  `tests/workflow-diff-check-go-modules.test.sh`.
- **Pattern to follow:**
  - The module lookup copies `find_nearest_manifest` in `agent-agnostic/hooks/smart-lint.sh`
    (lines 217–233): walk up from the file's directory to the first `go.mod`. Add one bound:
    **stop at the repo root `$root` (inclusive) and never look above it.** A missing directory
    (for example, a deleted file's) starts the walk at its nearest existing ancestor.
  - Hooks are standalone scripts, so the helper is defined inside `workflow-diff-check.sh`, not
    sourced from `smart-lint.sh`.
  - The test copies the harness of the existing `tests/workflow-diff-check.test.sh`: scratch repos
    via `mktemp`, the untracked `.artifacts/progress-log.md` parent-worktree marker, the payload on
    stdin, `PASS:`/`FAIL:` lines, and totals.
- **Required behavior:**
  1. Group the changed `.go` files by nearest `go.mod` directory.
  2. For each module, collect the unique package dirs **relative to the module dir** (`./x/y`, or
     `.` for the module root) and run `go test <pkgs>` with that module dir as the working
     directory, in a subshell so the hook's own working directory is unchanged.
  3. A failure calls `add_fail "go test (<module dir>)" "<last 30 lines>"`. Modules are tested in
     sorted order and every failing module is reported.
  4. A `.go` file with no `go.mod` between its directory and `$root` is **skipped silently**. If
     that leaves nothing to run, the Go block does nothing (the hook's "never blocks for
     infrastructure reasons" contract, in its header). Skipping `go` when it is not installed
     stays as today.
  5. **Root module:** when the nearest `go.mod` is `$root/go.mod`, the result is byte-for-byte
     today's behavior: one `go test ./<dir> …` run from `$root` with the same sorted package list,
     and on failure the same label `go test ($root)`.
- **Acceptance criteria.** The new test passes all of these:
  - (a) A nested module whose changed package's tests pass → exit 0, no block.
  - (b) A nested module with a failing test → exit 2. Stderr names the module dir and shows the
    failing test's output.
  - (c) A `.go` file with no `go.mod` anywhere up to the root → exit 0, and stderr has no
    "cannot find main module".
  - (d) A root `go.mod` with a passing change → exit 0. With a failing change → exit 2, with label
    `go test (<root>)`, as today.
  - (e) Two nested modules changed, one failing → exit 2, and only the failing module is named.
  - (f) A changed file in the module-root package → tested as `.`, passes.
  - (g) A `go.mod` above the repo root (the scratch repo created inside a dir that has a
    `go.mod`) is ignored, so it is treated as (c).
  - The existing `tests/workflow-diff-check.test.sh` still passes unchanged, and `bash -n` on the
    hook exits 0.
- **Test approach:** a fixture-based shell test over scratch git repos, each holding tiny Go
  modules (one stdlib-only package with a `_test.go`) and committed on a base branch, with the
  change made on top, per the existing harness. Skip with a clear `SKIP` line if `go` is not on
  PATH.
- **Test oracle:** new contract tests, plus the existing suite (`tests/workflow-diff-check.test.sh`).

**5.2: smart-test.sh runs a test file's owning package from its module (needs user confirmation)**
- **Needs user confirmation.** The user approved only 5.1. The orchestrator must get explicit user
  confirmation before dispatching lane 7. If the user declines, mark this `- [dropped]`.
- **File scope:** `agent-agnostic/hooks/smart-test.sh` (`run_go_tests`, the "If this IS a test
  file" branch, lines 404–415) and a new `tests/smart-test-go-nested-module.test.sh`.
- **Pattern to follow:** `smart-lint.sh`'s `find_nearest_manifest` and its module-dir `go vet`
  (line 445 onward). The test copies the harness of `tests/smart-test-related.test.sh` (the
  `SMART_TEST_SCRIPT` override, scratch dirs, `PASS:`/`FAIL:`).
- **Proposed behavior:**
  - On a `*_test.go` edit, find the nearest `go.mod` above the file and run `$GO_TEST_CMD
    ./<pkg-dir relative to module>` (or `.`) from that module dir through the existing
    `run_contained`, instead of `$GO_TEST_CMD <file>`.
  - With no `go.mod` above the file, keep today's direct-file run, since a standalone test file
    still works that way.
  - Messages keep today's wording, naming the file.
- **Acceptance criteria:**
  - (a) Editing a `_test.go` in a nested module that imports a sibling package of the same module
    → tests run and pass, with no "is not in std" and no "cannot find main module", whatever the
    hook's working directory is (repo root or module dir).
  - (b) The same setup with a failing test → the hook reports failure, as today.
  - (c) A `_test.go` with no `go.mod` above it → today's behavior, unchanged.
  - (d) The non-test-file path (`focused`/`package` modes) is untouched. The existing
    `tests/smart-test-*.test.sh` still pass.
- **Test approach:** a fixture-based shell test with a scratch dir holding a nested module of two
  packages, where one package's test imports the other, driven with a PostToolUse payload on
  stdin. Skip if `go` is not on PATH.
- **Test oracle:** new contract tests, plus the existing suite (`tests/smart-test-*.test.sh`).

## Risks, open questions, decision points

### Resolved at the gate (11-29-26)

The user approved the plan after gate round 3, with the final edits below and no further gate
round. Every former decision point is settled. None remains open.

- **D1 Placement: approved.** `agent-agnostic/skills/pixel-art/`, `domain: universal`.
- **D2 Language: approved, Go.** Stdlib-only, zero dependencies.
- **D6 Structure: resolved.** Stages live in `SKILL.md` with no dae machinery. Output defaults to
  `./pixel-art/<name>/`.
- **D4 Counting: set by the user (rounds 1–2), with the details below approved.**
  - The limit counts **base colors only**, and shades are free. Default `size/4+4`, ceiling `size`.
  - `max_colors` is optional and defaults from the size. The limit and its source are always
    printed.
  - Total rendered colors are reported, not limited.
  - **The 14-base role cap is kept (user decision).** In role mode, the 64-px default of 20 and
    ceiling of 64 therefore apply only in fixed mode.
  - In role mode, a limit below 7 is an error that points to fixed mode: a validation problem in a
    file, and a usage error for `quantize --colors`.
- **D13 Accent reading: approved as written.** The user's literal wording was *"primary base,
  secondary base, tricary base (base colors stick out well against their main)"*. It is read as a
  **contrasting accent** paired with each main, named `primary_accent`, `secondary_accent`, and
  `tertiary_accent` in the format.
- **D14 Roles required: approved as written.** All six main and accent slots are required, plus
  1–2 neutrals. Minimal or monochrome art uses fixed mode.
- **D15 Accent contrast: approved, hard error (user decision).** An accent below OKLab distance
  0.20 from its main is an error, not a warning. `pixelart accent` always offers passing
  candidates (the pinned fallback guarantees it).
- **D16 Aux: approved (user decision).** 0–6 aux at every size, with a **warning, not an error**,
  when any aux is used at 16 px.
- **D17 Pixelate role filling: approved as written.** Hue groups are found by median cut plus the
  pinned merge rule. The 3 largest groups are the mains. Each accent is the largest remaining group
  that passes the contrast threshold, else a generated `SuggestAccents` candidate, with a warning.
  The rest become aux, and the least-covered aux are dropped to fit the budget. Neutrals come from
  low-chroma pixels, and one is generated if there are none. Fewer than 3 groups exits 1 with
  advice to use `--mode fixed`.
- **D8 Presets: approved.** `pico8` and `gb4` live only in role-less `mode: fixed`. `gb4` (4) fits
  every default. `pico8` (16) needs `max_colors: 16` at 16 px, or `quantize` trims it to the 8
  most-used.
- **D10 Color space: approved, OKLCH/OKLab.**
- **D11 Ramp shaping: approved.** Step 0.12 L, hue shift 6°/step toward cool for darks and warm
  for lights, chroma ×0.90/×0.75 at the ends, all per-ramp overridable.
- **D3, D5, D7, D9:** stand as pinned, with the plan approved:
  - D3: JSON format with key-character rows.
  - D5: frame PNGs + sprite sheet + GIF, with previews about 512 px.
  - D7: raster input is supplied, since the agent cannot generate it.
  - D9: no Antigravity port.

### Assumptions (unverified; the review gate should challenge them)
- **A1:** the harness gives the agent the skill base directory. The fallback is
  `~/.claude/skills/pixel-art`, stated in `SKILL.md`. The builder confirms.
- **A2:** installing a Go module under `~/.claude/skills/` has no side effects (a first for this
  install).
- **A3:** center-crop over letterbox for non-square input.
- **A4:** `smart-test.sh`'s nested-module path was not read to the end (rounds 1–3). **Required
  action (round-3 finding 6):** lane 1's builder runs `smart-test.sh` on its first `.go` edit and
  records the outcome in its exit report (see 1.1 acceptance).
- **A6:** neutral threshold C < 0.05 (quantize split), and R5's warning at C > 0.06. These are
  judgment values, to be tuned on the 4.2 samples.

### Risks
- **Required roles at 16 px use 7 of 8 bases**, so 16-px sprites are always tight. This is
  intended by the ask. Shades are free, which relieves it.
- **Generated filler accents in pixelate output** add palette entries no pixel uses. They are
  flagged as warnings, and the user can delete them only by switching mode (D14/D17 trade-off).
- **The 0.20 contrast threshold is fixed by the gate (D15).** If the 4.2 samples show it is badly
  calibrated, changing it is a new ask, not a builder decision.
- **Box downscaling blurs line art.** `--resample nearest` is there for crisp sources.

## Lanes

Five lanes. Lane 1 runs first (palette → OKLab → sprite). Lanes 2 and 3 start after 1.3. Lane 4
(prose) and lane 5 (audit, stdlib-only) are independent from the start. 4.1 and 4.2 are serial
integration at the end.

| Lane | Subphases | File scope (disjoint) |
|---|---|---|
| 1 | 1.1, 1.2, 1.3 | `<skill>/go.mod`, `<skill>/internal/palette/**`, `<skill>/internal/sprite/**` |
| 2 | 2.1 | `<skill>/internal/render/**` |
| 3 | 2.3 | `<skill>/internal/quantize/**` |
| 4 | 3.1, 3.2 | `<skill>/SKILL.md`, `AGENTS.md`, `agent-agnostic/AGENTS.md` |
| 5 | 2.2 | `<skill>/internal/audit/**` |
| (integration, serial) | 4.1, 4.2 | `<skill>/cmd/pixelart/**` |
| 6 | 5.1 | `agent-agnostic/hooks/workflow-diff-check.sh`, `tests/workflow-diff-check-go-modules.test.sh` |
| 7 | 5.2 (needs user confirmation) | `agent-agnostic/hooks/smart-test.sh`, `tests/smart-test-go-nested-module.test.sh` |

Shared touchpoint: `go.mod`, owned by 1.1 only. The module is stdlib-only, so it never changes
afterwards. Lane 5 compiles against `go.mod`: if lane 5 merges first, `go.mod` is not on the
branch yet. **Rule (2.2 acceptance):** lane 5 may use a temporary `go.mod` but deletes it before
its exit report, so its diff holds only the two `internal/audit` files. 4.1's acceptance re-runs
`go test ./internal/audit/...` inside the real module. Lanes 2 and 3 import `palette`/`sprite` but never edit them; a needed
change goes back as a plan amendment.

Lanes 6 and 7 (mid-build amendment) have no `after:` edge to any pixel-art subphase or to each
other. Their file scopes are disjoint from every other lane and from each other. Neither edits
`go.mod`, `settings.json`, or any shared index. Each runs in its own child worktree off the parent
branch.

## Skill mapping

- **Planning / gates:** `planner` → `review-plan` → `review-code`.
- **Build:** one `builder` per lane (`coder` ‖ `contract-tester` per packet), against the declared
  oracles. 4.1 and 4.2 go to one builder after lanes 2, 3, and 5 merge.
- **Record:** `documenter` → `document-local`. The docs page carries the counting rule, the roles,
  the ramp model, and fixed mode.
- **Landing:** **`push-main`** (local squash into `main`, push with confirmation), then
  **`sync-install.sh <pushed-range>`**. `push-pr` does not apply in this repo. The sync installs
  the skill to `~/.claude/skills/pixel-art/` and the Phase 5 hooks to
  `~/.claude/hooks/workflow-diff-check.sh` (and `smart-test.sh`, if 5.2 ships). `sync-install.sh`
  maps `agent-agnostic/hooks/*` → `hooks/` (line 128). After the sync, a `diff` of each source hook
  against its install proves they landed.
- **Phase 5 build:** one `builder` for lane 6. Lane 7 gets a builder only after user
  confirmation.
- **Runtime:** the `pixel-art` skill (`/pixel-art`).
