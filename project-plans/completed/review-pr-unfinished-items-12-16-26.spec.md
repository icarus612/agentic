# Spec: review-pr-unfinished-items

### Ask of record

**12-16-26** — 'as a new /dae run' followed by this pasted text: 'lets make a part of the review-pr skill making sure that any items that were not complete, but asked for get saved in the known-issues/docs/project-plans/preposals(prefered over docs)'

**12-16-26 — appended, plan gate, answer on the plan**

approve

**12-16-26 — appended, plan gate, answer to "one file per run, or one per item"**

What about a single file period? Each item is dated for when it was asked for, that way a new run can choose several items. Usually proposals are  less fleshed out. Or maybe for everything that doesn’t have any sort of plan at all goes into this file but if it’s already got some sort of plan even if it’s just partial.

**12-16-26 — appended, plan gate, answer to "should something dropped without a clear no be saved"**

Yes, save it (Recommended)

**12-16-26 — appended, plan gate, answer to "should the missing Antigravity live build also get a proposal now"**

No, known issue is enough (Recommended)

**12-16-26 — appended, plan gate, on where the saving happens**

Also maybe this goes in the document phase instead?  Which is better?

**12-16-26 — appended, plan gate, answer on the guard-hook edit in 1.2**

authorize

**12-16-26 — appended, plan gate, answer to "did I read the cut-off sentence right"**

Yes (Recommended)

**12-16-26 — appended, plan gate, first answer to "who writes the list"**

Explain the pros and cons of each, remember these are items that usually come in post plan

**12-16-26 — appended, plan gate, answer to "who writes the list", after the explanation**

Planner, right away (Recommended)

**12-16-26 — appended, plan gate, second answer on the plan**

approve

**12-16-26 — appended, mid-build, items for the next run**

you should have gotten some changes from another agent for fixes to make in your next pr/run also add to those fixes to flip the 2 lines in our footer (usage first then model and branch under it)

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | In a dae run, `review-pr` lists every item the user asked for that the run did not finish, with the file each one is saved in. An item with no saved file is a blocking finding. | `met` |
| S2 | When the run has a plan, an unfinished item with no plan of any kind goes into one standing file for the whole repo, `<plans-dir>/proposals/unfinished-items.md`. An item that already has some plan, even a partial one, gets or keeps its own proposal. When the run has no plan, the item goes to the known-issues page, or into the run's own report or proof if only that file may change. | `met` |
| S3 | An entry in the standing file is one line. It holds the date it was asked for, the user's words, what is missing, why it stopped, and `Saved from:`. `plan-lifecycle.sh check` accepts the file. A proposal saved this way has its spec sibling and passes `validate-plan.sh`. | `met` |
| S4 | Unfinished items that are not saved yet are saved in the document stage, as part of recording the run, and pushed before the first PR gate round. `review-pr` only checks. A gap it finds goes back to that stage's saving step, and then only the gate runs again. | `met` |
| S5 | These are not saved: an item the user clearly said no to, backed by their own words in the Ask of record, and a reviewer's idea that nobody asked for. | `met` |
| S6 | A script fails when a dropped spec row has neither a saved file nor a quoted no from the user, and names the row. | `met` |
| S7 | An item that the standing file or a proposal already covers is linked there, not saved a second time. | `met` |
| S8 | A standalone review, including one of someone else's PR, lists unfinished items in its report only. It does not block on a missing file and writes nothing new. | `met` |
| S9 | No wired hook and no settings file changes. The only script changed under `hooks/` is `plan-lifecycle.sh`, whose `check` accepts one more file name and still refuses every other name it refuses today. The existing tests for the edited files still pass. | `met` |
| S10 | A new run can take several entries from the standing file. The written rules say that it removes the ones it finishes in its own PR and moves the ones it gives a plan, and `review-pr` checks that. | `met` |
| S11 | When two PRs each add an entry to the standing file, a local merge needs no hand work and keeps every entry whole. | `met` |
| S12 | When the user asks mid-run for something that will not be part of this run, the planner saves it at once, in the same step that adds the words to the Ask of record. If it is unclear whether it belongs in this run, the orchestrator asks. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-16-26 | Plan review round 1. | Passed with 0 blocking. No spec row changed. |
| 12-16-26 | S2 changed after the user's answer on files. Old value: "The saved file is a proposal in `<plans-dir>/proposals/` when the run has a plan. When it has none, it is the known-issues page in the docs root, or the run's own report or proof if only that file may change." | One standing file for items with no plan. |
| 12-16-26 | S3 changed. Old value: "A proposal saved this way has its spec sibling, passes `validate-plan.sh`, and passes `plan-lifecycle.sh check`." | Covers the standing file too. |
| 12-16-26 | S6 changed. Old value: "A script fails when a dropped spec row has neither a saved file nor a quoted no from the user, and names the row." | Also catches an entry that should have left the file. |
| 12-16-26 | S7 changed. Old value: "An item that a proposal already covers is linked to that proposal, not saved a second time." | Covers the standing file too. |
| 12-16-26 | S9 changed. Old value: "No hook script and no settings file changes, and the existing tests for the edited files still pass." | `plan-lifecycle.sh check` refuses the standing file's name today. |
| 12-16-26 | S10 added. | The standing file must not go stale. |
| 12-16-26 | S4 changed after the user asked whether this belongs in the document phase. Old value: "Unfinished items are saved and pushed before the first PR gate round. One that the gate finds missing goes to the planner, or to the documenter in a run with no plan, and then only the gate runs again." | The document stage owns the saving. The user still has to approve this in the amended plan. |
| 12-16-26 | Plan review round 2: 1 blocking finding. A builder lane cannot solve a conflict under the plans dir. | The list now merges by itself. See S3 and S11. |
| 12-16-26 | S3 changed. Old value: "An entry in the standing file holds the date it was asked for, the user's words, what is missing, why it stopped, and its `Saved from:` line. `plan-lifecycle.sh check` accepts the file. A proposal saved this way has its spec sibling and passes `validate-plan.sh`." | One line per entry cannot be mixed up by a merge. |
| 12-16-26 | S6 changed. Old value: "A script fails when a dropped spec row has neither a saved file nor a quoted no from the user, or when an entry this run took from the standing file is still in it. It names the row or entry." | The check for taken entries is cut from the script. The user never asked for it. |
| 12-16-26 | S10 changed. Old value: "A new run can take several entries from the standing file. Each one it took has left the file before the PR gate passes: removed if finished, moved to its own proposal if not." | Kept in words only. |
| 12-16-26 | S11 added after plan review round 2. | Proven in a merge trial. |
| 12-16-26 | Plan review round 3. | Passed with 0 blocking. Three small fixes folded into the plan. |
| 12-16-26 | S4 changed. Old value: "Unfinished items are saved in the document stage, as part of recording the run, and pushed before the first PR gate round. `review-pr` only checks. A gap it finds goes back to that stage's saving step, and then only the gate runs again." | Late asks are now saved earlier, see S12. |
| 12-16-26 | S12 added. | The user pointed out that these items usually come up after the plan, and chose "Planner, right away (Recommended)". |
| 12-16-26 | Record pass: subphases 1.1, 1.2, 1.3 shipped as planned (lane l1, plus a test rework); base-sync lane l2 had no subphases. | S1-S12 met; code gate round 1 passed with 0 blocking. The PR gate has not run yet. |
