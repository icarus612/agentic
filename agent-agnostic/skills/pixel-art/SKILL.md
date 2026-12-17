---
name: pixel-art
description: Make pixel art (still or animated) at 16x16, 32x32, or 64x64 with a hard cap on base colors and a role-structured palette (primary, secondary, tertiary, a contrasting accent for each, neutrals, optional aux). Invoke as /pixel-art, or when asked for pixel art, a sprite, a sprite animation, or 16/32/64 px art. Draw a sprite file by hand or pixelate a supplied image. Not part of the dae workflow. Also handles pixelart studio requests (Redraw, Ask agent).
domain: universal
rules: [verify-dont-assume, model-policy, spec-format, no-unrequested-art]
model: sonnet
model-fallback: [gemini-pro]
---

# pixel-art

Run this only when the user asked to draw that exact thing. To make an existing image smaller or larger, scale the named file; never redraw it (`no-unrequested-art`).

Staged procedure. A Go tool, `pixelart`, from the private repo `icarus612/pixel-art-builder`, validates and renders; you write the sprite file or hand it an image. Only **base colors** count toward the limit. **Shades are free.** `./pixel-art/` below means the project's art folder: the `art` value of `.pixelart/project.json` when that file exists (`pixel-art` or `.`). The tool's own default output is the literal `./pixel-art/<name>/`, whatever the art folder is.

## Studio

Plain `pixelart` (`--agy` by default, or `--claude`) opens the studio window. Never run it to check the install.

The studio runs the agent in the project folder. **New art request** types `/pixel-art ` into the input; the user finishes the line.

A line `Studio request <id>: read .pixelart/requests/<id>/request.md and do what it says.` is a studio request. Read that `request.md` and follow it. Run the reply command it gives (it may be a quoted program path), never a bare `pixelart reply`. On exit 1, fix and rerun; if you cannot do it, use its `--fail "reason"` form.

- **Redraw:** write only `block.json` in that folder. Never edit the sprite file. No `spec.md`, validate or render.
- **Ask agent:** follow the whole skill. Add the note to the job's `spec.md` as a dated Ask of record entry (create the file if missing), edit the saved sprite, validate, render and look, then reply.

A press covers only the sprite and note it names. Clean, Swap, Fork and Make variant are the user's buttons; never do their work unasked.

## 0. Install

If `command -v pixelart` finds it, use it. Check an install with `pixelart --help`, never bare `pixelart`. Otherwise look in the Go install dir: `$(go env GOBIN)/pixelart`, or `$(go env GOPATH)/bin/pixelart` when GOBIN is empty.

If neither exists, install only then:

```
GOPRIVATE=github.com/icarus612/* go install github.com/icarus612/pixel-art-builder/cmd/pixelart@main
```

`@main` is the release (no version tags).

Stop and tell the user if `go` is missing or older than 1.22, or if the install fails fetching the private module. Do not retry. Name both fixes:

```
gh auth setup-git
```

```
git config --global url."git@github.com:".insteadOf https://github.com/
```

The skill never changes git config. To update, rerun the install line.

Below, `pixelart` means that binary (the resolved path).

## 1. Spec

Every art job writes `spec.md` before any drawing or pixelating (before step 4), always except the studio Redraw press (see the studio section), at `./pixel-art/<job>/spec.md`, per the `spec-format` rule (location, Ask of record, Specs, Rounds). `<job>` = sprite name, or a slug for a batch over many sprites.

If `branch-squash-guard` denies the write, stop and tell the user to branch first. Never write the file another way.

## 2. Brief

Fix: subject, size (16, 32, or 64), frame count, any held item. Record each as a spec row in `## Specs`, with the color budget. Base-color budget = `size/4 + 4` (16: 8, 32: 12, 64: 20). `max_colors` is optional in the file (allowed 2..size); it defaults from size.

## 3. Palette by role

A palette is 6 mains/accents + neutrals + aux. Each is one **ramp**: a base hex plus up to 5 shades (`darker`, `dark`, `base`, `light`, `lighter`). The base shade is your hex exactly; the others are generated.

- **Mains by area:** `primary` = largest material (a knight's armor), `secondary` = next (a cape), `tertiary` = third (a belt, hair).
- **One accent per main** (`primary_accent`, `secondary_accent`, `tertiary_accent`) that sticks out against it: complementary or split-complementary hue, or the same hue with a big lightness jump. Run `pixelart accent <#RRGGBB of the main>` and pick a candidate. Contrast below 0.20 is rejected.
- **Neutrals:** 1-2 ramps, typically a near-black outline and/or a near-white highlight. Black can only go lighter, white only darker (a shade that would collide has no color; declaring a key for it is an error).
- **Aux:** 0-6 ramps, only for held items or effects (a blue fireball, a sword). Skip aux at 16 px (warning).
- **Budget (base colors):**

| Size | Mains + accents | Neutrals | Aux | Total |
|---|---|---|---|---|
| 16 | 6 | 1-2 | 0 | 7-8 |
| 32 | 6 | 1-2 | up to 4 | up to 12 |
| 64 | 6 | 1-2 | up to 6 | role cap 14 |

- **Role mode never exceeds 14 base colors** and needs a limit of at least 7. Below 7, use fixed mode, or `ramps` for imported art.
- **Shades are free:** preview a ramp with `pixelart ramp <#RRGGBB> [--step S] [--hue-shift D]` (unavailable shades print `-`; `step` 0.04-0.20, `hue_shift` 0-20) and use as many of the 5 as reads well. The total rendered color count is reported, not limited.
- **Fixed mode** (`"mode": "fixed"`) is for exact palettes or presets (`pico8`, `gb4`) only: a flat list of colors, no ramps, count 1..limit. `pixelart palettes` lists presets.
- **Ramps mode** (`"mode": "ramps"`, `"ramps": [...]`) is for imported art: 1 up to the limit, no roles, no required accents, no contrast rule. Drawn art keeps roles.
- **Exact shades:** `"exact": {"dark": "#2f7d4f"}` on a ramp (`darker|dark|light|lighter`, never `base`) is used as written; the others are generated. Keep every `exact` entry you were not asked to change. Editing a base that has exact shades moves the whole group.

## 4. Make

**Draw:** write `./pixel-art/<name>/<name>.sprite.json` in role mode:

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
    "neutrals": [{"name": "outline", "base": "#000000", "keys": {"base": "k", "light": "m"}}],
    "aux": []
  },
  "frames": [{"duration_ms": 150, "rows": ["....kkkkkkkk....", "..."]}]
}
```

Abbreviated: `rows` must hold exactly `size` strings of exactly `size` characters. Ramp objects take optional `name`, `step`, `hue_shift` and a required `keys`. Fixed mode:

```json
{"name": "gbslime", "size": 16, "mode": "fixed", "colors": [{"key": "0", "color": "#0f380f"}], "frames": [{"duration_ms": 150, "rows": ["0000000000000000", "..."]}]}
```

Rules: a key is one printable ASCII character 0x21-0x7E except `.`, `"`, `\`; `.` is transparent; keys are unique; `duration_ms` is 20..10000; hex is `#RRGGBB`; at least 1 frame.

**Pixelate** (you cannot generate an image yourself; the user must supply one):

```
pixelart quantize <img>... --size 16|32|64 [--mode roles|fixed|ramps] [--snap] [--colors N] [--palette <preset|file>] [--dither none|fs] [--resample box|nearest] [--alpha-threshold 0..255] [--duration-ms D] [--name S] [--out <file>]
```

Each image is one frame; all share one palette. `--colors` is the base budget (default size/4+4, at most size; role mode needs 7 or more). `--palette` implies fixed mode; default mode is `roles`. For an image with few hues, where `roles` fails, use `--mode ramps`; `--snap` (ramps only) snaps to clean shades. Output is the same sprite file, so touch it up by hand. Pass `--out <the sprite's folder>` whenever the project's art folder is `.` or the target is under `original/`, since the default is the literal `./pixel-art/<name>/`.

**Variants:** if `<character>/original/` exists, write the new sprite into it. Variants are sibling folders with the same file names (for example `goo/original/` and `goo/blue/`). Never write or recolour another variant unless asked; the user makes variants with Swap or Fork in the editor.

## 5. Validate

```
pixelart validate <file>
```

Exit 0 valid (warnings plus limit in effect, base count, and total rendered colors on stderr); exit 1 one line per problem; exit 2 usage error. Fix every problem. Never raise `max_colors` or drop a role to get past an error without the user agreeing.

## 6. Render

```
pixelart render <file> [--out <dir>] [--scale N] [--no-gif] [--no-sheet]
```

Refuses an invalid sprite; there is no bypass. Default out is the literal `./pixel-art/<name>/` and ignores the sprite's own folder, so pass `--out <the sprite's folder>` for a sprite elsewhere, such as under `original/`, or when the project's art folder is `.`. Writes `<name>-f<NN>.png` per frame, `<name>-sheet.png`, `<name>.gif` (2+ frames), and an `@<N>x` upscaled copy of each (default N = 512/size, `--scale` 1..64).

## 7. Look

After every render, check every spec against every frame, measured from the rendered PNG pixels (the `<name>-f<NN>.png` files), not from intent or the sprite file. Set each Status and add a Rounds row with `mark-spec.sh`. A spec the user withdraws is set `dropped` with `mark-spec.sh status ... dropped <reason>`, which writes the Rounds row giving the reason.

Read the `@<N>x` PNG (and the sheet). Judge silhouette, contrast, shading, and animation. Edit the sprite file and return to 5. Any change made for one spec: recheck all specs. Iterate until it reads well. Show the user only when every checkable spec is `met`.

## 8. Export

Report the output paths, then:

```
pixelart check <png> --sprite <file> [--max-colors N]
```

Prints the distinct opaque color count; exit 1 if over `--max-colors` or if any opaque pixel is outside the sprite's palette.

Before a commit, the user approves the exact image and `.sprite.json` files, as `no-unrequested-art` describes. `art-approval-guard.sh` blocks the commit otherwise.
