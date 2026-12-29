# Spec: art guard did not block an image commit

### Ask of record

**12-26-26** — (copied verbatim from the ask file `art-guard-miss-ask-12-26-26.md`; its sections are kept as they were marked)

# Ask: art guard did not block an image commit

Every entry in the first section is the user's own words, copied verbatim. Wizard answers are quoted as answered.

**12-26-26 — wizard answer** — Asked: "Bad news from the first real use. DG | #100 reports the art guard did NOT block a commit of 1,336 unapproved images (commit 16e7d36e7 in a daedalus-games builder worktree). No guard message, no list file. The picture script and the recorder worked afterwards, and you approved those images after the fact. I found no recorded guard timeout, and I do not yet know the cause (candidates: the 'cd folder && git commit' form, the builder subagent, the linked worktree, or the commit message). It may be an old gap or one this fix added. Start a bug run in agentic now to find and fix it?" (yes, start it now, ahead of the simplifier: a diagnose-then-fix run: reproduce the miss with the real command in a scratch repo, find the cause, fix the guard, with a test that fails before the fix; the simplifier waits again, recommended / yes, but alongside the simplifier / not now, save it): "Yes, start it now, ahead of the simplifier (Recommended)"

## Not the user's words: the report from session "DG | #100" (12-26-26)

Treat as a description to check against the code and a reproduction, not as a spec the user wrote.

From DG | #100: the art-approval guard did not block a commit of 1,336 unapproved PNGs. This is the first real run of the list form.
- Worktree: /home/icarus64/repos/money-makers/daedalus-games/.workflows/bfmh-fog-looks-l2 (a linked worktree, branch feature/bfmh-fog-looks-l2). The command ran in a builder subagent.
- Staging command: `cd <that worktree> && git add libs/assets/pixel-art/16/starter-village/spritesheets libs/assets/pixel-art/32/starter-village/spritesheets && git diff --cached --name-only | wc -l`
- Commit command: `cd <that worktree> && git commit -m "feat(assets): import Starter Village 16 and 32 px packs"`. The message may have had more lines; the logged command is cut off at the opening quote.
- Result: exit 0, commit 16e7d36e7, 2,672 files (1,336 PNG + 1,336 .import). No guard output, and ~/.cache/art-approval-lists/ was never created.
- I checked: none of the 1,330 unique shas were in the approvals store at that time.
- Since then: I ran art-preview.py --list on my own list file of absolute paths. It printed "artifact" plus 5 PNG pages, and I sent the pages. The user answered Approve art to the manifest question, and the recorder stored all 1,336. The preview script and the recorder both worked.
- Open question: did the PreToolUse guard skip because of the `cd <dir> && git commit` form, because it ran in a subagent, or because the images were staged in an earlier command? I can't run the guard script by hand to test it, since the guard blocks any command that names the store.

## Orchestrator notes (not the user's words)

- Installed guard at the time: agentic main f42eff0 (PR #31), synced 12-26-26. Whether the miss predates PR #31 is unknown; check the pre-#31 guard (134ff89) with the same reproduction.
- No art guard entry was found in any session's guard timeout log under the runtime dir (a search without a positive control; do not rely on it).
- Do not edit the daedalus-games repo. Read-only looks at it are fine.

**12-26-26 — appended, pick-the-causes gate** — **12-26-26 — wizard answers at the pick-the-causes gate** — "Authorize the guard-hook edits in subphases 1.1 and 1.2?" (authorize / strike those subphases / rework): "authorize". Which causes should be fixed, cause 1 (proven) the guard reads the number in '2>&1' as a file name so the commit goes unchecked, cause 2 (weak spot) when a commit's named files match nothing staged the guard checks nothing and the fix makes it check everything staged instead (fix both, recommended / fix cause 1 only / fix neither): "Fix both (Recommended)".

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | With unapproved images staged by an earlier command, the guard blocks (exit 2, list file written) the exact command the harness sent in the miss: `git commit -m "feat(assets): import Starter Village 16 and 32 px packs" 2>&1; echo "exit $?"; git diff --cached --name-only`, then a pipe into `wc -l` (the full text is in the guard audit log the diagnosis cites), with the payload cwd in a linked worktree. | `met` |
| S2 | The guard blocks a `git commit` with unapproved staged images when the command carries any redirect with a number in front: `2>&1`, `1>&2`, `2>/dev/null`, `2> <file>`, `>/dev/null 2>&1`, and the same after `git -C <dir>` and `cd <dir> &&`, in both a main checkout and a linked worktree. | `met` |
| S3 | `gh pr ready 2>&1` (no PR named) checks the current branch's PR, not a PR whose number is the redirect's fd number. | `met` |
| S4 | Every case in `tests/art-approval-guard.test.sh` that passed before the fix still passes (172 passed, 0 failed at f42eff0). | `met` |
| S5 | A `git commit` whose path list matches no staged file is checked against the whole staged set instead of passing unchecked. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-26-26 | S5 status: was OPEN, user to pick; now open | user picked Fix both (Recommended) at the pick-the-causes gate, 12-26-26 |
| 12-27-26 | S1 | Record pass: fd-number scanner, whole-staged-set fallback, glued-separator split, PR-number-before-redirect fix shipped at e908b58 |
