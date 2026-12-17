# code-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
base: d97e1ca4402990fb05df372c1be8fd1b281cf0fb
head: a3e21cc6e4d12d8efc3f0225df09e7bdf1b14b58
```

### Findings

- [non-blocking] `agent-agnostic/skills/pixel-art/SKILL.md:14` vs `:125`. Line 14 says `./pixel-art/` means the project's art folder. Line 125 says pass `--out` when the target is not `./pixel-art/<name>/`. The tools' default is the literal `./pixel-art/<name>/` (main.go:332), so with `art: "."` a reader could think the default already fits. Say "the literal `./pixel-art/<name>/`" in line 125.
- [non-blocking] `SKILL.md:57` still says "always ... no exception" for `spec.md`. The `## Studio` section (line 24) exempts Redraw, and it comes first, so a reader meets the exception before the rule. Optional: add "except a studio Redraw" in step 1.
- [non-blocking] `SKILL.md:127` says variants are sibling folders but gives no example. S4 names `goo/original/` and `goo/blue/`. Not a correctness issue.

### Verified

- Every command, flag, field and path checked against pixel-art-builder `dev` at 5782b79 (read only): quantize usage line and `--snap` ramps-only (main.go:41,264-265); `"mode": "ramps"` (sprite.go:29); `exact` names and `#rrggbb` (sprite.go:54, editor.md "Colour groups"); studio line `Studio request <id>: read .pixelart/requests/<id>/request.md and do what it says.` (store.go:122); Redraw and Ask text, quoted reply program, `--fail "reason"` (instructions.go); marker `.pixelart/project.json`, `art` = `pixel-art` or `.` (studio.md); `/pixel-art ` typed unsent (studio.md:123); `original/` and flat-files note (editor.md); default outs (main.go:220,332).
- Specs S1-S10 each have matching text and a check in `tests/pixel-art-skill.test.sh` (PA8, four mutation controls, cap 200, `WANT_FM`). Frontmatter differs from main only by the appended sentence. Nine numbered headings kept; first-line no-unrequested-art text kept.
- Stale-text sweep: the `fixed` hits (lines 81, 83, 114, 122, 125) all name `ramps` for imported art or concern exact palettes, presets or `--palette`. Other repo mentions (AGENTS.md, agent-agnostic/AGENTS.md, docs/architecture.md, antigravity docs) stay accurate.
- No `claude`/`agy`-only tool words added; neutral-wording passes.
- Tests: `ran: tests pixel-art-skill, neutral-wording, agent-headers, agy-port @ a3e21cc -> pass (60/69/53/744)` is the progress-log record; a3e21cc is HEAD, so the diff is empty and I cited it. I re-ran pixel-art-skill (60/0), neutral-wording (69/0), agent-headers (53/0). I did not re-run agy-port: a shell guard blocked the command (false match on the "progress log" guard), so I relied on the cited record. `check-diff-hygiene.sh --base origin/main`: OK.
- SKILL.md is 161 lines (cap 200). The plan expected about 179.

### Open questions

- None. R1 and R2 (real Redraw on agy/claude) stay as the plan's post-landing checks; not verifiable here.

## Round 2 — 12-17-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 0
```

### Findings

- None. Round 1 notes 1-3 are fixed in aed9f33 (SKILL.md lines 14, 57, 125, 127, 143 now name the literal `./pixel-art/<name>/` default, the studio Redraw exception, and the `goo/original/` and `goo/blue/` example). The render step got the same literal-default wording; accurate per main.go:220,332.

### Verified

- Diff a3e21cc..HEAD touches only SKILL.md (10 lines) and `tests/pixel-art-skill.test.sh` (3 new checks). No regression: SKILL.md is 161 lines (cap 200).
- Re-ran at HEAD 2d97947: pixel-art-skill 63/0, neutral-wording 69/0. `check-diff-hygiene.sh --base origin/main`: OK. The earlier green record (a3e21cc) covers the rest; the new diff since it is the two files above, so agent-headers and agy-port are not reached by it.

### Open questions

- None. R1 and R2 stay as post-landing checks.
