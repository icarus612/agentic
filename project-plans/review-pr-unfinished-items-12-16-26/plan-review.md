# review-pr-unfinished-items-12-16-26.plan-review

## Round 1 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 4
```

### Findings

- [non-blocking] Structure: validate-plan.sh and plan-lifecycle.sh check both OK. Guards verified on feature/antigravity-port: scope-writes.sh planner case allows the whole plans dir (lines 200-221); parent-tree-guard.sh planner and documenter use credit mode (line 412), so a planner-written proposals/ file is allowed. Documenter may write only plan.md/spec.md under the plans dir (lines 235-250), so it cannot write a proposal, and the plan correctly routes proposals to the planner. The orchestrator/unknown role (including a review-pr fork) may write only *-review.md and sync-report.md (252-275), so review-pr cannot write a proposal; the plan's premise holds.
- [non-blocking] Ordering verified: dae Ship bullet (line 130) already commits the record via push-pr --stage update before the PR gate; push-pr update commits only caller-listed files (SKILL.md line 62), so the plan's "planner files go in the list" is workable. Saving before the first round invalidates no passing round. Finalize archives only plan.md/spec.md, so a followups proposal survives into the PR.
- [non-blocking] Worked example gap: the Antigravity run's plan 8.1 has its documenter add a known-issues entry, but check-unfinished.sh accepts only an exact line "Saved from: <plan-id> S8". That run's entry must use that line or the script would FAIL on it; the plan does not say so. Applies only if that run is checked by the script, which the plan says it is not.
- [non-blocking] Unverified: mark-spec.sh was not read, so it is UNCERTAIN whether it writes a Rounds Change cell containing quotes and `declined: "<words>"` unchanged. The builder should confirm before 1.1 tests rely on that format.

### Open questions

- Should the "Saved from:" line format be shown in a no-plan known-issues entry example in document-local, so documenter output and the script match exactly? (Answerable by the planner.)
- Size: 1.2 touches six files; the dae and planner texts each restate the follow-up flow. Cheap trim: keep the full flow only in dae and have planner.md state just file name, shape and the Saved from line.

## Round 2 — 12-16-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 6
```

### Findings

- [blocking] Wrong assumption. Plan "Assumptions not yet verified" says "A builder lane can solve a conflict under the plans dir", and Risks says the conflict "is solved in a builder lane". The code says the opposite. scope-writes.sh builder case denies Write/Edit under the plans root and the docs root; parent-tree-guard.sh `role_allows` builder returns 1 for the same roots, so a conflicted `proposals/unfinished-items.md` left in a base-sync lane cannot be hand-edited there. The plan's own sentence in Risks even names the refusal, so the two lines contradict. Result for a real second PR: both PRs append at the end (and a taken-entry removal sits next to the end too), git reports a conflict, the lane cannot write the file, and `finalize` refuses a branch behind base or with PR conflicts. So the second PR stops until the user resolves it by hand. The changelog (docs root) has the same limit today, so it is not new, but it is not "solved". Fix: state it as a known stop that goes to the user, delete the "can solve" assumption, and optionally name the cheap mitigation: a `merge=union` line in the repo `.gitattributes` for that one path (not a hook or settings file, so S9 holds). Union would resurrect a removed entry on a remove-vs-append clash, which the Took-from check then fails loudly. Not tested here; a hand fix by the lane would be rewording around the guard, so none was tried.
- [non-blocking] (1) Verified: on feature/antigravity-port `check_proposals_contents` takes `unfinished-items.md` (`*.md`), fails `PLAN_ID_RE` (needs `-MM-DD-YY`), is not `*.spec`, matches no KNOWN_KINDS, so it prints `FAIL: unrecognized filename in proposals/`. `finalize` runs `check <plans-dir>`, so the refusal is real. Change in 1.2 is the smallest possible: one exact-name skip in that one function. Other callers: `check <plan-dir>` only scans plan-dir contents; `check_multi_state` would list the id `unfinished-items` in one state only, harmless; `locate` would report it as a proposal, harmless; `adopt` refuses it (PLAN_ID_RE at line 601). The listed refusals (`.spec.md`, `.txt`, other name, plans-dir root) all still fail by the same code. Gap: `promote` has no plan-id check (it only needs a file under proposals/), so `promote proposals/unfinished-items.md` would move the list to `unfinished-items/plan.md` and then `check` would fail at the root. No caller does this; the plan-format sentence says "never promoted". Fine to leave, or add one acceptance case.
- [non-blocking] (3) Verified by reading the plan: the script finds taken entries only through `Took from list:` lines the planner wrote in plan.md, then checks the exact `Saved from:` line is gone from the list. It can tell removal of the line, not removal of the whole block, and it cannot see a run that took entries without declaring them. A trimmed block that keeps its other lines passes. Acceptable for a mechanical check; say so in Risks (the reviewer judges the rest). Ordering is right: at gate time the plan sits at `<plans>/<slug>/` so `../proposals/` is the right path. The `Saved from:` match is exact, so a hand-reworded line in an entry would pass as "gone"; low risk.
- [non-blocking] (4) Writers verified: planner may write anything under the plans root (scope-writes planner case; parent-tree-guard credits it), so it can create, append to and edit the list and write proposals. Documenter: docs root fully, plans root only `plan.md`/`spec.md`, so it cannot touch the list, and the plan routes it to known-issues only. `review-pr` fork counts as orchestrator: `*-review.md` and `sync-report.md` only, so it only reads, matching S4. Builder: denied plans/docs roots. No guard change needed.
- [non-blocking] (5) Size. 1.2 is minimal. The biggest optional piece is S10's taken-entry machinery (the `Took from list:` lines plus the second half of the script, plus its tests), which the user did not ask for in words; it prevents a stale list. The `agent-agnostic/AGENTS.md` row and the G8 temp-dir sample test are the other cuttable items. Not blocking; flag for the user if they want the smaller plan.
- [non-blocking] (6) Risk to Claude Code: low. The only shared-code change is one exact-name skip in an install-wide helper; no wired hook or settings file; the 300-byte rule sentence is inside the 66,000 cap per the plan's own numbers (not re-measured). The new script is not on the allow list, so a permission prompt is possible; the plan already says so. Carry-over from round 1: mark-spec.sh quote handling is now covered by plan point 10; the Antigravity example needs its `Saved from:` line only if that run were checked, which the plan says it is not.
- [non-blocking] Structure: `validate-plan.sh` OK (3 subphases). `plan-lifecycle.sh check` of the plans dir OK. (`check <file>` takes a dir only, so the plan-file form errors on usage; the dir-wide form passed.)

### Open questions

- Does the user want the `.gitattributes` `merge=union` line for the list (small, but a new file outside the plan's scope), or accept that a second PR touching the list stops for a hand fix?

## Round 3 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] Round 2 finding resolved. Read the orchestrator's trial repo history (base has `proposals/.gitattributes` plus a 4-line list; branches x, y, z, rm, n1, n2). Both-append merges keep both entries; removing the last entry (`rm`, drops B) against an append brings B back; the control commit that deletes `.gitattributes` is the one that stops on a conflict. That matches plan "Merge trial" and S11. The plan no longer claims a lane can fix a conflict, and the fault (a removed entry can return, nothing lost) is stated in the plan and in Risks. I did not re-run the merges or check the plan's "12 trials" count; only the orchestrator's repo was read.
- [non-blocking] Folder check accepts `.gitattributes`. `check_proposals_contents` (plan-lifecycle.sh line 872) loops over `"$proposals_dir"/*`. The script has no `dotglob`, `nullglob` or `shopt` (grep, zero hits; control: the loop at line 875 is the one in question). Bash `*` skips dotfiles, so `.gitattributes` is never seen. Same evidence as the existing `proposals/.gitkeep`, which passed `check` in rounds 1 and 2. The 1.2 acceptance list does not include a `.gitattributes` case, so add one ("a dotfile in `proposals/` passes `check`") so a later glob change cannot break it silently.
- [non-blocking] Consistency. S3, S6, S10, S11 match 1.1 and 1.3: the script no longer checks taken entries (Out list, S6 Rounds row, 1.1 agree); S10 stays written-rule plus `review-pr`; S11 is proven by the G8 merge case, which can fail (control without the line stops). S9 holds: `.gitattributes` is neither a hook nor settings. Race-check claim in Risks verified: `base-race-check.sh` R1 is "changed on both sides" (line 265).
- [non-blocking] The taken-entry check must read the list file itself, not only the branch diff. After a merge resurrects a removed entry, the branch file equals base for that line, so a diff against base shows nothing. 1.3 says "each entry the plan says it took must be gone", which is right; make it say "read the file at HEAD".
- [non-blocking] `.gitattributes` must reach the commit. `push-pr --stage update` commits only caller-listed files, and a dotfile is easy to omit. Say in dae "Save unfinished items" that the planner's list includes `proposals/.gitattributes` when it was created.

### Decisions check

- D1 and D2 are fair and clear: each has a recommended option, a plain reason, and D2's B states its full cost (two guards, new tests, four more files of wording). No leading wording found.

### Open questions

- none
