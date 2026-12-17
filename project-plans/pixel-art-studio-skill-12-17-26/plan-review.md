# pixel-art-studio-skill-12-17-26.plan-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] S7 is `OPEN, user to pick` and D1-D4 are human decisions; they need the user's picks at the gate before dispatch. Recommended A on each is sound: D2 arithmetic checks out (144 + ~35 = 179 > 175, PA7 at tests/pixel-art-skill.test.sh:118).
- [non-blocking] The S8 intro line sits before `## Studio`, outside every section the test's `section()` helper can slice (it starts at a heading prefix and stops at the next `## <digit>` heading). The new check for it must be file-wide (`check_has`), not `check_sec`. The plan says "each `check_sec` scoped to the section named above"; the 1.1 builder should apply that only to Studio and numbered steps.
- [non-blocking] The Studio-section line says to "never run plain `pixelart`" but the studio's own request.md gives the reply command as a possibly shell-quoted program path (`internal/request/instructions.go`, `ShellQuote(p.ReplyProgram)`). The skill should say "run the reply command the request.md gives" rather than hard-code a bare `pixelart reply`, or the builder should word it so both hold. Spec S6 wording uses bare `pixelart reply`, so this is a wording note only.

### Verified

- Structural: `validate-plan.sh` OK (2 subphases). `plan-lifecycle.sh check` was given a plan FILE and printed its usage line (it needs a plan directory); that is a caller-side call mismatch, not a plan fault, and proposals have no dir to check.
- Spec Ask of record matches the ask file byte for byte (diff of the copied entries: identical). Nothing missing, extra, or inverted: S1-S9 map to the saved unfinished item (ramps, exact, quantize ramps, original/) plus the studio facts; S10 is the test spec. Each spec is cited by 1.1 or 2.1.
- Single lane, serial: both subphases share SKILL.md and the test file; no parallelism lost.
- SKILL.md baseline: 144 lines; headings `## 0.`-`## 8.` as claimed; `fixed` hits at lines 68, 70, 99, 107, 110 (positive control for 2.1 holds); line 68 "Below 7, use fixed mode", line 107 usage line `[--mode roles|fixed]` exactly as the plan says.
- Tests run in the worktree: pixel-art-skill 32/0, neutral-wording 69/0, agent-headers 53/0 (agy-port not rerun; plan's 744/0 not checked). `WANT_FM` and PA7 match F2.
- pixel-art-builder `dev` = 5782b79. Confirmed from source: usage text lists `--mode roles|fixed|ramps`, `--snap`, `reply <folder> [--fail]`, `pixelart [--agy|--claude]` (main.go:35-45, 264-265); no-arg `pixelart` starts the studio (`cmdStudio`); render default `./pixel-art/<name>` (main.go:218-220); quantize default `./pixel-art/<name>/<name>.sprite.json` (main.go:330-333); PasteLine text exact (store.go:122); Ask and Redraw request.md wording as F11 states (instructions.go:60-110); `ModeRamps`, `RampDef.Exact` (sprite.go:29,54); docs/editor.md lines 106-114 for ramps/exact; "Characters and variants" for original/ and "not in original yet"; studio.md marker JSON, `/pixel-art ` unsent paste, PATH note; known-issues "A real Redraw"; unfinished-items.md line 4 is the saved item.
- Out-of-scope claims: AGENTS.md:12, agent-agnostic/AGENTS.md:107, docs/architecture.md:82-85 name the skill and tool only, so the new text does not make them wrong.

### Open questions

- None blocking. User picks needed: D1 (Ask and spec.md; A recommended), D2 (cap 200; A), D3 (description sentence; A), D4 (who removes unfinished-items line 4; A).
