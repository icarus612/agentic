# Spec: builder-speed-and-footer

### Ask of record

**12-16-26 — taken from `proposals/unfinished-items.md`, entry "12-16-26, builder speed fixes"** — "you should have gotten some changes from another agent for fixes to make in your next pr/run"

**12-16-26 — taken from `proposals/unfinished-items.md`, entry "12-16-26, status-line footer order"** — "flip the 2 lines in our footer (usage first then model and branch under it)"

**12-16-26** — "/dae --type feature do the two 12-16-26 entries in project-plans/proposals/unfinished-items.md (builder speed fixes; status-line footer order: usage first, then model and branch under it)"

**12-16-26 — earlier, mid-build of review-pr-unfinished-items (the words the entries came from)** — "you should have gotten some changes from another agent for fixes to make in your next pr/run also add to those fixes to flip the 2 lines in our footer (usage first then model and branch under it)"

**12-16-26 — the user's answer on timing** — "After #17 merges (Recommended)"

**12-16-26 — appended, plan gate, answer on the guard-hook edits in 2.1, 3.1, 3.2, 4.1** — "authorize"

**12-16-26 — appended, plan gate, answer to D1 (block in-place awk too)** — "Yes, block both (Recommended)"

**12-16-26 — appended, plan gate, answer to D2 (pgrep guard or text only)** — "Add the guard (Recommended)"

**12-16-26 — appended, plan gate, answer to D3 (Antigravity in the same run)** — "Yes, both tools (Recommended)"

**12-16-26 — appended, plan gate, answer to D4 (turbo note), option text "Installs only into projects that use turbo."** — "Small turbo-only file (Recommended)"

**12-16-26 — appended, plan gate, answer to D5 (lane checks), option text "Add guidance for turbo and pnpm workspace filters, pointing at the Vitest rule."** — "Turbo and pnpm guidance"

**12-16-26 — appended, plan gate, answer on the plan** — "approve"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | In `agent-specific/claude/settings.json`, `Bash(sed -i:*)` and `Bash(sed --in-place:*)` are in `permissions.deny` and no longer in `permissions.ask`. | `met` |
| S2 | In the same file, `Bash(awk -i:*)` and `Bash(awk --in-place:*)` are in `permissions.deny` and no longer in `permissions.ask`. | `met` |
| S3 | `builder.md`, `coder.md` and `contract-tester.md` each tell the agent to change files with Edit or Write only, and name `sed -i`, `awk -i` and `perl -i` as forbidden in-place edits. | `met` |
| S4 | The same three agent files each forbid `pgrep -f` wait loops (`while pgrep -f`, `until ! pgrep -f`, also inside Monitor) and say why: `pgrep -f` matches the loop's own shell, so the loop never ends. | `met` |
| S5 | A PreToolUse guard denies a Bash or Monitor command (and an Antigravity `run_command`) that runs `pgrep` with `-f`/`--full` inside a `while` or `until` loop, and allows a one-shot `pgrep -f`, `pgrep` without `-f` in a loop, a `for` loop, a search for the text, and a heredoc body that contains it. | `met` |
| S6 | A builder lane does not run the project's production build unless the lane changes build config; the dae integration pass runs the build once on the merged parent when the project has one. | `met` |
| S7 | Antigravity matches Claude: `agy-permissions.sh` denies `sed -i`, `sed --in-place`, `awk -i` and `awk --in-place` instead of asking. | `met` |
| S8 | `statusline.py` prints the usage row (ctx, 5h, 1w) first and the model and branch row under it, on both Claude Code and Antigravity; output with only one row is unchanged. | `met` |
| S9 | `docs/statusline.md` describes and shows the new row order. | `met` |
| S10 | A new `tool-based/turbo/` layer (`domain: turbo`) holds a rule that, in a project already using turbo, asks for the turbo version that shares the local cache across git worktrees (2.8 or later) with `cacheDir` left unset, and warns that cached outputs holding an absolute worktree path can point at another checkout. | `met` |
| S11 | Tool-based rules tell lane checks to run affected-only through the project's own tool: `turbo run typecheck lint --filter='...[<parent>]'` and a separate `turbo run test` with the same filter minus Vitest packages when `turbo.json` exists; `pnpm --filter '...[<parent>]' run <task>` (tests likewise minus Vitest packages) in a pnpm workspace without turbo; never adding turbo where it is absent and never replacing pnpm. | `met` |
| S12 | No private project names, sizes, timings or costs appear in any file, commit message, PR title or PR body of this run. | `met` |
| S13 | The new rules and `vitest-changed-tests.md` never contradict, and each says which wins when both apply: Vitest's file-level `--changed` for tests in packages that use Vitest; the workspace filter for type checks, lint, and tests in packages that do not. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-16-26 | S10 changed at the plan gate (user picked D4 "Small turbo-only file"). Old: "A note for repos that already use turbo: turbo 2.8 or later shares its local cache across git worktrees only when `cacheDir` is unset." status `OPEN, user to pick` | now `open` |
| 12-16-26 | S11 changed at the plan gate (user picked D5 "Turbo and pnpm guidance"). Old: "Lane checks run affected-only through the repo's own tool (turbo filter, pnpm workspace filter, or `vitest --changed`), reconciled with `vitest-changed-tests.md`." status `OPEN, user to pick` | now `open` |
| 12-16-26 | S13 added at the plan gate, from the D5 option text "pointing at the Vitest rule" | `open` |
| 12-16-26 | S11 reworded after plan-review round 2 (split the test run, exclude Vitest packages). Old: "Tool-based rules tell lane checks to run affected-only through the project's own tool: `turbo run test typecheck lint --filter='...[<parent>]'` when `turbo.json` exists; `pnpm --filter '...[<parent>]' run <task>` in a pnpm workspace without turbo; never adding turbo where it is absent and never replacing pnpm." | `open` |
| 12-16-26 | 12-16-26 Record pass: all subphases ticked from lane exit reports; turbo 2.8 confirmed from the release post | S1-S13 met; code gate round 1 tentative/proceed, docs/statusline.md fixed for S9 |
