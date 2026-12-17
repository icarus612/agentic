# Spec: base-sync-docs-conflicts

### Ask of record

**12-16-26** — the user's answer "Start it now (Recommended)" to this question: "The [name removed: public repo] session sent me the bug that has PR #19 stuck: when main and a branch both changed the changelog, no helper is allowed to fix the conflict. I checked the code and it's real. Start a /dae bugfix run for it now? My suggested fix: a builder may edit a docs file only while that exact file is in conflict in a merge, and everything else under docs stays blocked. It loosens two safety guards, so you'd still approve the plan and those guard edits first."

**12-16-26 — plan gate** — the user's wizard answers:
- "Authorize the guard-hook edits in subphases 1.2 and 1.3? ..." -> "authorize"
- "Approve the plan for the docs-conflict fix? ... The unrelated setup-script error message is left out, since nobody asked for it." -> "approve"
- "Who may edit the conflicted docs file during the merge?" -> "Builder and its coder (Recommended)"
- "When should that permission end?" -> "At the merge commit (Recommended)"
- "Should conflicts in the plans folder (project-plans) be opened up the same way?" -> "No, docs only (Recommended)"

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | In a lane worktree, while a merge of the run's base is running, a `builder` Edit or Write to a docs file that is in conflict in that merge is allowed by `scope-writes.sh`. | `met` |
| S2 | Every other lane write under the docs root is still denied by `scope-writes.sh`: no merge running, the file is not in conflict, only another file is in conflict, the file merged cleanly, a new file, or the merge commit is already made. | `met` |
| S3 | In the lane, `parent-tree-guard.sh` does not flag the conflict file in any step, whichever role runs the shell command: during the conflict, after the edit, after `git add` or `git rm`, and after the merge commit. | `met` |
| S4 | During that merge, `parent-tree-guard.sh` does not flag docs or plans files the merge itself brought in and nobody changed, and still flags any docs file that was changed or created and was never in conflict. | `met` |
| S5 | Both guards decide from git's own merge state, not from a flag file, and only for a merge of `origin/<base>` of the run. A merge of any other branch, or a faked conflict entry with no merge running, opens nothing. The hole that stays open is written in known issues: a clean `git merge --no-commit` of the real base plus a forged conflict entry opens any docs file. | `met` |
| S6 | Only `builder` and `coder` may write the conflict file with Edit or Write. `scope-writes.sh` still denies it to `documenter`, `planner`, `committee`, `contract-tester` and a payload with no `agent_type`. Both guards judge writes to the run's parent worktree as before. | `met` |
| S7 | The same allow and deny results hold through the Antigravity adapter for both guards. | `met` |
| S8 | The base-sync instructions say how a lane settles a docs conflict, that a docs line made stale but not in conflict stays blocked for the lane, and that the `documenter` corrects it in the parent worktree after merge-back. | `met` |
| S9 | A conflict under the plans root is still denied in a lane by both guards. | `met` |
| S10 | The user approves the plan and the named guard edits before any guard is edited. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-16-26 | Plan review round 1. S3 was silent on which role runs the shell command. S5 did not name the hole that stays open. S6 was: "Only the roles chosen at the plan gate get the exception. `documenter`, `planner`, `committee`, `contract-tester` and a payload with no `agent_type` get the same answer at a lane root as before, and writes to the run's parent worktree are judged as before." | S3, S5 and S6 reworded so that S3 and S6 agree; all stay `open` |
| 12-16-26 | Plan gate answers. S6 said "Only the roles chosen at the plan gate may write the conflict file with Edit or Write." | S6 names `builder` and `coder`; stays `open` |
| 12-16-26 | Record pass after review-code round 2 | S1-S10 met: tests 106/0 plus 18 related tests @ 54c6d52; S10 = user's authorize and approve on 12-16-26 |
