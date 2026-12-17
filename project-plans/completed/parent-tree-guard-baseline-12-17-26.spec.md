# Spec: parent-tree-guard-baseline

### Ask of record

**12-17-26 — wizard answer, hero images blocked by the guard** — Q: "A safety guard keeps blocking because of the untracked pixel-art/hero images (10 files, from yesterday at 21:16) in your main agentic folder. I didn't make or change them. What should I do with them?" A: "Is there a global pixel art location where it gets installed move them there, there should be a workbench or something where you can work on stuff and save it without choosing a new save location and it just gets saved in the global pixel art installation"

**12-17-26 — appended, user message** — Actually fix that real quick

**12-17-26 — appended, wizard answer** — Q: "Which one should I fix quickly?" (options: "The guard false alarm" — "Fix the guard that treats the main agentic folder as a run folder and blocks on your untracked images. Small agentic-repo PR."; "The workbench"; "Both") A: "Both as 2 separate pr’s guard first"

**12-17-26 — appended, plan gate** — the user's wizard answers:
- Plan approval: "approve"
- Guard-hook edits in 2.1 and 2.2, first asked: "Explain"
- Asked again: "Explain better"
- Asked again: "A busy sign? What was the guard for and how did it flag it. Give me a detailed fucking explaination"
- Asked again: "But how did pixel art images get in magenta number one and number two how did they get into a place that the current run could see? If all your work is done inside of a workflow the only way it would see that is if those images are committed on your workflow. (Or worktree or whatever its called)"
- Correction to the previous answer: "Agentic not megenta"
- Final answer on the guard-hook edits: "authorize"
- D1, owner scoping: "Shouldnt main be blocked though? You always do features unless you are talking about a bug/stibility issue that needs fixing now or something?" (the follow-up save/drop question was skipped)

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | After `resolve-scratch.sh` seeds the scratch marker in a repo's main checkout, an untracked file or a tracked-file change that already existed at the seed, and is unchanged since, does not make `parent-tree-guard.sh` exit 2 from that checkout, for a Bash PostToolUse payload or a Stop payload. | `met` |
| S2 | A change made after the seed outside `.artifacts/` is still denied (exit 2, path named on stderr): a new untracked file, a newly modified tracked file, and a further edit to a file that was already dirty at the seed. | `met` |
| S3 | A baseline file that is newer than the marker, or a symlink, is ignored: the guard then judges every dirty path as before this change. | `met` |
| S4 | `resolve-scratch.sh --release` removes the baseline when it removes the marker, and keeps it when another run is still live. A marker that already exists is never given a new baseline. | `met` |
| S5 | The guard's, resolve-scratch's, and the Antigravity port's existing tests stay green, and the new regression cases fail before the fix and pass after it. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-17-26 | S1-S5 | Record: baseline seed, guard skip, sha256 binding after review round 1 rework |
