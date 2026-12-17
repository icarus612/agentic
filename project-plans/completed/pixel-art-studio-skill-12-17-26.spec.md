# Spec: pixel-art-studio-skill

### Ask of record

**12-16-26 — carried from the saved unfinished item "pixel-art skill learns ramps and variants" (`/home/icarus64/repos/pixel-art-builder/project-plans/proposals/unfinished-items.md`, line 4), copied 12-17-26** — Asked: "also when i pull in pixel art from other places (which it should handle) you should give the full color scale instead of the 1offs you do (all 5 shades)" Missing: `agent-agnostic/skills/pixel-art/SKILL.md` in the agentic repo should say that `mode: "ramps"` exists for imported art, that a ramp may hold `exact` shades which must be kept when editing, that a supplied image with few hues uses `pixelart quantize --mode ramps` instead of `--mode fixed`, and that when `<name>/original/` exists a new animation is written into `<name>/original/`.

Copied verbatim on 12-17-26 from the run's ask file:

**12-16-26** — i want to take the current pixel are skill to a new level. i want to make a bash command that opens the pixel art editor,and has a terminal attached to it to take the pixel art reqests. the terminal will run either claude or agy (--claude for claude --agy for antigravity, and agy is the default). it should work like the game builders or godot where it first asks you to add a location for the root (and saves previous locations, added) [Image #1] it doesnt need all the same buttons but it should have a new (make new project in a location) and add (add current project to the list/UI) and this should all live in a local location so that info persists between sessions.

**12-16-26 — appended, before planning, global projects** — should this be saved here or the pixel art dir? i want to make it so the pixel art project is saved/opened/managed in a more global way (not just from whatever dir opened it)

**12-16-26 — appended, before planning, wizard answers** — Q: "Build the pixel art studio as planned? It reuses the existing browser editor, adds a Godot-style project screen (New, Add, Remove, saved list), and attaches a terminal running agy or claude, all in its own Chrome window." A: "Yes, build it (Recommended)". Q: "The project list is global either way. Where should the art files of a New project go?" A: "I pick each time (Recommended)" (option text: "Like Godot: New asks for a location and starts at the last one you used. Art can live inside a game's repo, and Add works on folders you already have.")

**12-16-26 — appended, before planning, name and agent messaging** — Yes name it pixelart then, and lets maks sure there is a way for the in app builder (claude/agy) to be sent things on button clicks. Like if i hit redraw and have notes or selected text. They should communicate with each other

**12-16-26 — appended, mid-build, colour import, clean and swap** — also when i pull in pixel art from other places (which it should handle) you should give the full color scale instead of the 1offs you do (all 5 shades), and there should be a button to "clean" where it replaces unique colors that are close to a variation with shade variations. also because i want to make games with teamates and things like that there should be a way to translate an entire pallet to a different base (aka if there are 6 variants of green to the goo monster, i should be able to replace all 6 to a blue of the same differences (red team, blue team, orange team easy color swapping). maybe it just adds a mask over the current color? there should be a mathmatic way to handle this. maybe i choose a color to swap to and hit "swap all" and it swaps all colors in the palet mathmatically by some amount to be in lien with the new colors. is there a way to express color that would make this easier (hex, rgba, etc)?

**12-16-26 — appended, mid-build, colour tools answers** — Q: "When should I build the new colour tools (Import image with full 5-shade groups, Clean, and Swap colours)?" A: "Next PR (Recommended)". Q: "When you swap a monster from green to blue, what should happen to the original?" A: "next to save should be fork which forks a new copy instead of saving. it would be nice if there was a way to set this on a global scale for a character (update all animations) or if there was a way to select which colors should shift (instead of all of them) maybe like a wizard menu with a preview image as you select colors to shift, and then a list of animations on a second page. "

**12-16-26 — appended, before planning colour tools, task framing (from the run invocation)** — Afterwards: a small follow-up doc update to agent-agnostic/skills/pixel-art/SKILL.md in /home/icarus64/repos/agentic (base main).

**12-17-26 — appended, wizard answer, what to start next** — Q: "PR #10 is fully wrapped up. What should I start next?" A: "Both, skill first" (option text: "Do the small skill PR, then plan the hue-shift button.")

**12-17-26 — appended, plan gate, wizard answers** — Q: "Approve the plan for the /pixel-art skill update, with the choices above?" A: "approve". Q: "In the studio, the Redraw button tells the agent to skip writing a spec file. What should the Ask agent button do?" A: "Full steps (Recommended)". Q: "The new text makes the skill file longer than its test allows (179 lines against a 175 limit), and the skill's one-line description could mention studio requests. What should I do?" A: "Raise limit, add line (Recommended)". Q: "The pixel-art-builder repo has a note saying this skill update is still owed. It's in another repo, so this PR can't remove it. When should it go?" A: "In the hue-shift PR (Recommended)"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | `SKILL.md` says `"mode": "ramps"` exists: a plain `ramps` list of 1 up to the colour limit, with no roles, no required accents and no contrast rule; drawn art keeps `roles`, imported art uses `ramps`. | `met` |
| S2 | `SKILL.md` says a ramp may carry `exact` shades (names `darker`, `dark`, `light`, `lighter`, never `base`; `#rrggbb`), and that an edit keeps every `exact` entry it did not set out to change. | `met` |
| S3 | `SKILL.md`'s quantize usage line lists the three modes `roles`, `fixed` and `ramps` and the `--snap` flag, and says a supplied image with few hues uses `--mode ramps` (`--snap` to snap to clean shades, only with `ramps`); `fixed` is no longer the only route named for a supplied image that `roles` refuses (today line 68 says "Below 7, use fixed mode" and line 107 offers only `roles` and `fixed`); fixed stays for exact palettes, presets and `--palette`. | `met` |
| S4 | `SKILL.md` says that when `<character>/original/` exists, a new sprite or animation for that character is written into `<character>/original/`; that variants are sibling folders (`goo/original/`, `goo/blue/`) with the same file names; and that the skill never writes or recolours another variant unless the user asks for that variant. | `met` |
| S5 | `SKILL.md` says plain `pixelart` (with `--agy` or `--claude`) opens the studio window, so install checks use `command -v` or `pixelart --help`, never bare `pixelart`. | `met` |
| S6 | `SKILL.md` says a terminal line `Studio request <id>: read .pixelart/requests/<id>/request.md and do what it says.` is a studio request: read that `request.md` and follow it; for a Redraw write only `block.json` in the request folder, never edit the sprite file, skip spec, validate and render, and finish with the reply command `request.md` gives (`<program> reply <folder>`; fix and rerun on exit 1) or its `--fail "reason"` form, never a hard-coded bare `pixelart reply`. | `met` |
| S7 | `SKILL.md` says an Ask agent request follows the whole skill: add the note as a dated Ask of record entry to the job's `spec.md` (create it if missing), edit the named saved sprite file, validate, render and check it, then run the reply command `request.md` gives. | `met` |
| S8 | `SKILL.md` says that when `.pixelart/project.json` exists in the working folder, its `art` value names the art folder (`pixel-art` or `.`) that the skill's `./pixel-art/` paths mean, and that `quantize --out` and `render --out` are passed explicitly whenever the target is not the tools' default `./pixel-art/<name>/`. | `met` |
| S9 | `SKILL.md` keeps its opening rule that no art is drawn unless the user asked for that exact thing, and says a Redraw or Ask agent press covers only the sprite and note it names; Clean, Swap, Fork and Make variant are editor buttons the skill never applies on its own. | `met` |
| S10 | `tests/pixel-art-skill.test.sh` gains assertions for S1-S9 and passes, together with `tests/neutral-wording.test.sh`, `tests/agent-headers.test.sh` and `tests/agy-port.test.sh`; `SKILL.md` stays within the test's line cap, raised from 175 to 200; the frontmatter `description` gains one sentence saying the skill handles pixelart studio requests (Redraw, Ask agent), and the test's `WANT_FM` matches it. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-17-26 | S6 reworded at plan gate (review note): old value 'finish with `pixelart reply <folder>` (fix and rerun on exit 1) or `pixelart reply <folder> --fail "reason"`' | reply command now taken from request.md |
| 12-17-26 | S7 set by D1 'Full steps': old value 'it may edit the named saved sprite file, then validate and render it, then run `pixelart reply <folder>`; whether it also writes or appends a `spec.md` is the user's choice (plan D1)', status OPEN, user to pick | status open, full skill steps |
| 12-17-26 | S10 set by D2/D3 'Raise limit, add line': old value 'line cap (175 today, 200 if plan D2 is accepted)' | cap 200 plus description sentence |
| 12-17-26 | S1 | Record: syllabus ticked, S1-S10 set met from l1 exit report, code review round 2 ready, tests pass at 2d97947 |
