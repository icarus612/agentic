# Plan: save what was asked for but not finished

> [!WARNING]
> **This plan edits a script in the hooks folder.**
> - **1.2** `agent-agnostic/hooks/plan-lifecycle.sh`: its `check` accepts one more file name in `proposals/`. It is a helper that agents call, not a hook that runs by itself. Wording alone is not enough: today `check` fails on the new file, and then `push-pr` refuses to finish any PR.

## Phase syllabus

- [ ] Phase 1: Check and save unfinished items
  - [ ] 1.1: Script that checks unfinished items
  - [ ] 1.2: Let the layout check accept the standing file
  - [ ] 1.3: Wire the check and the save into the workflow   (after: 1.1, 1.2)

## Goal & scope

**Goal.** When a run reaches the PR gate, everything the user asked for that was not finished is already saved in a file that outlives the run. `review-pr` checks this and stops the PR if something is missing.

**Where an item goes:**

| The item | Its home |
|---|---|
| Has no plan of any kind | One standing file for the whole repo: `<plans-dir>/proposals/unfinished-items.md` |
| Already has some plan, even a partial one | Its own proposal in `<plans-dir>/proposals/` |
| Comes from a run with no plan (`document`, `analyze`, `prove`) | The known-issues page, or the run's own report or proof if only that may change |

"Has some plan" means one of two things: a proposal already covers it, or a subphase with a file scope and acceptance criteria covers it in the plan that dropped it.

Most items come up after the plan is approved, so most will be lines in the list.

**How it works, in order:**

1. **During the run (new).** The user asks for something that this run will not do. The orchestrator messages the planner at once, and the planner saves it on the spot.
2. **Document stage, recording.** The documenter records the run, as today, and marks unfinished spec rows `dropped`. New: it then runs the script from 1.1 and returns what is not saved yet.
3. **Document stage, saving (new).** The planner saves what is still missing and takes finished entries off the standing file. The stage is done only when the script passes.
4. `push-pr --stage update` commits and pushes it all together.
5. **PR gate.** `review-pr` only checks. It runs the script again, and also looks for what a script cannot see. A gap blocks and goes back to the saving step in the document stage.

**In:** one new script, one small change to `plan-lifecycle.sh check`, their tests, one sentence in the `plan-format` rule, and wording in four workflow files.

**Out:**
- Items from runs that are already closed. Nothing is backfilled.
- `ship: chat` runs. They have no PR gate.
- Wired hooks, guards and settings.
- Asks that come after `finalize` has archived the plan. The plan is closed then, so they start a new run, as today.
- A script check for entries a run took from the list. That stays a written rule.

**Start condition.** PR #16 (`feature/antigravity-port`) merges first. Then `main` is merged into this branch through a builder lane, and only then is a builder for this plan started. Everything below was read on `feature/antigravity-port` at `73769a6`. From there to `6aeed71` only docs and that run's plan records changed. If any file in a file scope changes later, the planner checks this plan again first.

## Stack & MAJOR versions

- Bash scripts and Markdown. There is no package manifest for this part of the repo.
- Tests are plain `tests/*.test.sh` files, each run with `bash`.

## Conventions to enforce

- Shared files under `agent-agnostic/` use neutral tool terms: "the question wizard", "message the planner", "spawn the `<name>` agent". `tests/neutral-wording.test.sh` checks this.
- No new `CLAUDE_*` name anywhere under `agent-agnostic/`. The same test compares the full set.
- Paths are written `~/.claude/...`, never `$HOME/...`.
- The always-on rules total 63,926 bytes, and the test allows 66,000. This plan adds one sentence, at most 300 bytes.
- A script used by one skill lives in that skill's `scripts/` folder, as `review-plan/scripts/validate-plan.sh` does.
- Few code comments. Plain, short wording.
- Edit the repo only, never `~/.claude/`.
- Builders run no test files. They list them as `skipped:`, and the orchestrator runs them.
- No attribution trailers of any kind in commits or PR text.
- If a guard denies a command, stop and report it. Never reword around it.

## What the code does today

All read on `feature/antigravity-port`.

1. **`review-pr` cannot write a proposal.** It is a fork, and a role the guards do not know counts as the orchestrator. That role may write only `*-review.md` and `sync-report.md` under the plans dir (`scope-writes.sh`, `orchestrator|*` case). `parent-tree-guard.sh` applies the same rule to shell writes.
2. **The planner can write anything under the plans dir,** so also the standing file. Its writes are recorded as allowed, so the orchestrator's later commands are not flagged.
3. **The documenter cannot write the standing file.** Checked again: under the plans dir it may write only files named `plan.md` or `spec.md`. It can write all of the docs root. So known issues stays the home for runs with no plan.
4. **A dropped item is easy to lose.** `review-pr` step 3 accepts a `dropped` row if a Rounds row gives a reason. `plan-lifecycle.sh archive` accepts `met` and `dropped`. Nothing asks where the work went.
5. **`plan-lifecycle.sh check` refuses the name.** In `proposals/` it accepts only `<slug>-MM-DD-YY.md` and its siblings, so `unfinished-items.md` gives `FAIL: unrecognized filename`. `push-pr --stage finalize` runs `check` and stops on a `FAIL:`. The other subcommands do not need a change. `adopt` refuses a name with no date. `promote` would accept the file, but nothing gives it one that was not just approved as a plan, and the rule will say the list is never promoted. `check` skips dotfiles, so a `.gitattributes` there passes (tried).
6. **`validate-plan.sh` runs only on a file it is given.** It is never run on the standing file, which is not a plan and has no spec.
7. **An unreviewed proposal cannot slip into a build.** `adopt` refuses a plan with no recorded approval.
8. **Saving before the gate causes no loop.** The gate reviews committed work. `finalize` refuses a last round that did not pass, a branch behind its base, and a moved base with no clean race round. `verify-run-scope.sh` allows the plans and docs dirs.
9. **The gate already has a route to the planner.** `next: plan-wrong` means "message the warm planner the report path", with at most 3 rounds.
10. **`mark-spec.sh` keeps the quote.** It writes `<ID> dropped: <reason>` unchanged into the Rounds row. It refuses a reason that contains a `|`. A trial also showed that it changes a backslash code: `\n` became a line break and broke the row.
11. **A builder lane cannot edit the list.** `scope-writes.sh` refused an Edit of it in a lane (tried). After a merge that stopped on a conflict, `parent-tree-guard.sh` also flagged it. So the list must merge with no hand work.
12. **A list line written during the build fits in.** `push-pr --stage update` runs after every lane merge and commits only the files the caller lists. `verify-run-scope.sh` allows the plans dir. One catch: after a lane is cleaned up, `build-dispatch.md` step 5 stops the schedule if the parent worktree has any uncommitted file. So the line must be in a push before that check.

## Merge trial

Done in throwaway repos with git 2.34.1. A file `.gitattributes` beside the list holds one line: `unfinished-items.md merge=union`. Union is built into git and keeps the lines of both sides.

**With entries of several lines, union did damage.** Two added entries lost the blank line between them. When both ended in the same line, one entry lost that line. When one side replaced the last entry and the other added one, an entry came out with another entry's text under its heading.

**With one line per entry, every entry stayed whole in all 12 trials,** and none stopped on a conflict:

| What the two sides did | Result |
|---|---|
| Both add at the end | Both kept |
| Both create the list for the first time | Both kept |
| One removes a middle entry, the other adds | Right: removed and added |
| One removes the **last** entry, the other adds | The removed entry **comes back**, whichever side merges |
| One replaces the last entry, the other adds | Both new ones kept, and the removed one comes back |
| Each removes a different entry, next to each other | Both come back |
| Each removes a different entry, further apart | Right: both removed |

So the only fault is that a removed entry can come back. Nothing is ever lost.

**In a lane.** I ran the guards from `feature/antigravity-port` on a lane's merge commit. With the line in place the merge finished by itself, and `parent-tree-guard.sh` passed. `scope-writes.sh` sees only file tools, so it plays no part. `verify-scope.sh` passed when the exit report named the list, and failed when it did not, as for any file the base brings in. Without the line the merge stopped on a conflict that the lane may not fix.

**On GitHub.** Not tried, so nothing here relies on it. The base-sync lane merges locally, before `finalize`. If `main` moves after that, GitHub may show a conflict, and a new base sync clears it.

**Other projects.** The line sits in `proposals/`, not the repo root, so the planner may write it. It adds the file together with the list, in any project. No setup step is needed. If the line is missing, git gives a plain conflict, the lane stops, and the user fixes it by hand.

## Phase 1: Check and save unfinished items

### 1.1: Script that checks unfinished items

- **File scope:** `agent-agnostic/skills/review-pr/scripts/check-unfinished.sh` (new, executable), `tests/check-unfinished.test.sh` (new).
- **Specs:** S6, S7
- **Pattern to follow:** `agent-agnostic/skills/review-plan/scripts/validate-plan.sh` for layout, `FAIL:`/`OK:` lines, exit codes and table reading. `tests/validate-plan.test.sh` for the test.
- **Usage:** `check-unfinished.sh <plan-dir> [<known-issues-file>]`. The plan id is the folder's name. Proposals are in `<plan-dir>/../proposals/`. The script only reads.
- **Dropped rows.** For each row in the `## Specs` table of `<plan-dir>/spec.md` whose status is `dropped`, with or without backticks:
  - **Saved:** a line contains `Saved from: <plan-id> <ID>`, with no letter or digit right after it. It may be in any `proposals/*.md` file, the standing file included, or in the known-issues file. Print `SAVED: <ID> <file>`.
  - **Declined:** a Change cell under `## Rounds` contains `<ID> dropped: declined: "<words>"`, and those words are in the spec's Ask of record. Runs of spaces and line breaks count as one space. Print `DECLINED: <ID>`.
  - **Neither:** print `FAIL: <ID> was dropped but is not saved anywhere` and what would fix it.
  - A row that is not `dropped` is skipped. `archive` already refuses one that is not `met`.
- **Ending:** `OK: <n> dropped, <n> saved, <n> declined` and exit 0, or exit 1 after any `FAIL:`. A folder with no `spec.md` prints `INFO: no spec.md, check by hand` and exits 0. A missing folder, or a spec with no `S<n>` rows, prints `FAIL:` and exits 1, so a broken read never looks clean.
- **Acceptance, each one a test case:**
  - No dropped row: exit 0, counts are 0.
  - Dropped and saved: exit 0 for each of the standing file, a proposal and the known-issues file.
  - Dropped and saved nowhere: exit 1, and the row is named.
  - Two dropped rows with one saved: exit 1, and only the other is named.
  - `S1` is not satisfied by a line for `S10`, nor by a line for another plan id.
  - A quote that is in the Ask of record passes. A quote that is not fails.
  - A plain reason with no `declined:` fails.
  - No `spec.md`, a missing folder, and a spec with no rows behave as above.
  - The folder is unchanged after a run.
- **Test oracle:** `new contract tests`.

### 1.2: Let the layout check accept the standing file

- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh`, `tests/plan-lifecycle.test.sh`.
- **Specs:** S3, S9
- **Pattern to follow:** `check_root_entries` in the same script, which accepts `README.md` by its exact name.
- **Change:** `check_proposals_contents` skips the exact name `unfinished-items.md`. Nothing else in the script changes.
- **Acceptance:**
  - A plans dir with `proposals/unfinished-items.md` passes `check`.
  - These still fail: `unfinished-items.spec.md`, `unfinished-items.txt`, `other-list.md` in `proposals/`, and `unfinished-items.md` at the plans dir root.
  - A dotfile in `proposals/`, such as `.gitattributes`, passes `check`. That is so today, and the case keeps it so.
- **Test oracle:** `new contract tests` for these cases, `existing suite` for the rest.

### 1.3: Wire the check and the save into the workflow

- **File scope:** `agent-agnostic/skills/review-pr/SKILL.md`, `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/agents/planner.md`, `agent-agnostic/skills/document-local/SKILL.md`, `agent-agnostic/rules/plan-format.md`, `tests/review-gates-spec.test.sh`.
- **Specs:** S1, S2, S3, S4, S5, S7, S8, S9, S10, S11, S12
- **Pattern to follow:** how `review-plan/SKILL.md` step 2 names its own script, and how `review-pr` step 3 handles `verify-run-scope.sh`.

**`review-pr/SKILL.md`.** Extend step 3. Do not add or renumber steps.
- With a run dir in the args, run `scripts/check-unfinished.sh <plan-dir> <docs-root>/known-issues.md`. Quote its last line in the round. Each `FAIL:` is a blocking finding.
- Then look for what the script cannot see:
  - an entry in the Ask of record that no spec row covers. Read each entry added after the plan was approved: it is done in this run, saved, or clearly declined;
  - a row that Rounds shows was narrowed, where the part cut was asked for;
  - a subphase marked dropped or partial, a `Not planned: S<n>` line, or a finding left open by a review, when it leaves something asked for undone.
- Add `### Unfinished items` to the round: one plain bullet per item with its file, or `- none`. The bullets carry no `[blocking]` tag, because `validate-report.sh` counts those. A missing item also gets a normal finding.
- For a missing file, `next` is `plan-wrong`, unless another finding needs a different code.
- How to tell the two kinds apart: an item counts as asked for if it traces to the user's words in the Ask of record, or to a spec row or ticket line made from them. It is declined only if the user's words clearly say no to it. "Not now", "ship without it", a blocked step or running out of rounds is not a no. If unsure, it is saved.
- If the branch changed `unfinished-items.md`, or the plan took entries from it, check two things. Each line the diff adds must be this run's own. Each entry the plan says it took must be gone from the file as it is at HEAD. The diff alone does not show an entry that came back. Such an entry is a blocking finding, sent to the saving step.
- Never list an idea that only a reviewer, planner or builder raised, or a cause the user did not pick in a diagnose run.
- With no run dir (a standalone review), list the items in the report only. They do not block, and nothing else is written.
- The note "Read-only toward the repo and the PR" stays as it is.

**`dae/SKILL.md`, the "plan is amendable at ANY stage" bullet.** Add a few sentences there:
- If the user asks for something that this run will not do, message the planner at once, handing over the ask as a path like any other ask. In one step it adds the words to the Ask of record and saves the item, as **Save unfinished items** says. This alone needs no new plan review.
- If it is unclear whether the user wants it in this run or later, ask through the question wizard.
- List the files the planner changed in the next `push-pr --stage update`, before the check for uncommitted files in the parent worktree.
- If the item is done in this run after all, the planner removes its line.

**`dae/SKILL.md`, Shared stages.** One new bullet in Shared stages, between Ship and Base sync, named **Save unfinished items**. It opens by saying that this is the last part of Record, the document stage. Ship gets a pointer to it. This file holds the whole flow; the others only point to it.
- When: as soon as the documenter returns its list, before `push-pr --stage update`. Record is not done until the script passes.
- Message the planner with the plan path, the documenter's list, and any asked-for item you know was put off. Spawn one if none is warm. Then run the script again. The planner's files go in the list that `push-pr --stage update` commits, with `proposals/.gitattributes` when the planner created it.
- Which home: the table in Goal & scope, with its meaning of "has some plan". If the user said a known issue is enough, the documenter adds the entry there with the `Saved from:` line.
- A run with no plan has no planner. The documenter adds the entry to `known-issues.md`. If only a report or proof may change (`analyze`, `prove`), it states the open part in that document.
- If the gate still finds a gap, come back to this step, not to the whole of Record. Send the report path to the same writer, push, and run only `review-pr` again as a new round. This holds whichever `next` code the round carries. The cap of 3 stays.
- Saving an item does not change the plan or spec, so `review-plan` and `review-code` are not repeated.

**`agents/planner.md`.** One new invariant, **Unfinished items**. It gives only names and shapes, and points to the `dae` skill for when and why.
- Save an item as soon as you are told of it. Return every file you changed, dotfiles included.
- First search `proposals/`. If an entry or proposal already covers the item, add the `Saved from:` line there and stop.
- **An entry in `unfinished-items.md`.** If the file is missing, create it with the title `# Unfinished items`, and beside it a `.gitattributes` holding `unfinished-items.md merge=union`. Add the entry as the last line. Each entry is one line and is never wrapped, so that a merge cannot mix two of them:

  ```markdown
  - **<date asked, MM-DD-YY>, <short name>.** Asked: "<the user's words>" Missing: <what is not done>. Stopped: <why>. Saved from: <plan-id> <ID>
  ```

  An ask with no spec row uses `Saved from: <plan-id> ask <MM-DD-YY>`.
- **A proposal,** `<item-slug>-MM-DD-YY.md` with its `.spec.md`. Carry the old subphase over: its file scope, acceptance criteria and what is already known, plus the spec row set to `open` and the user's dated words. Do no new planning. Goal & scope says why it stopped and holds the `Saved from:` line. Items that share a subphase share a proposal. Run `validate-plan.sh` on it.
- **Taking entries.** When an ask names entries in the file, copy their dated words into the new spec, above the new ask, and name the entries in Goal & scope. At the saving step, remove each one: it is finished, or it now has a plan and moves to its own proposal.
- **Taking a proposal.** When the ask is the path of a saved proposal, fill in that same file and keep its name. Add the new ask below the old ones.

**`document-local/SKILL.md`.** In step 2, where a spec is set to `dropped`:
- If the user clearly said no, the reason starts with `declined: "<their exact words from the Ask of record>"`. Otherwise give the plain reason. `mark-spec.sh` copies the reason unchanged but refuses a `|` and changes backslash codes, so quote one line of the user's words that has neither.
- After the statuses and the Rounds row, run `check-unfinished.sh` from the installed `review-pr` skill folder. Return its `FAIL:` lines in the report, and any other asked-for item the exit reports show as unfinished. Do not write under `proposals/`; the guards refuse it.
- In a run with no plan, or when told to save an item in `known-issues.md`, first check that it is not there already. Then add the entry, ending with `Saved from: <plan-id> <ID>`. If only a report or proof may change, state the open part there instead. A run with no plan writes `Saved from: <branch>, asked <MM-DD-YY>`; no script reads that one.

**`rules/plan-format.md`.** One sentence in the Proposal bullet: `proposals/` also holds one file that is not a plan, `unfinished-items.md`, a dated list of things asked for but neither finished nor planned; it has no spec and is never promoted.

- **Acceptance:**
  - Each point above is in the named file, once. The flow is in `dae/SKILL.md` only.
  - `tests/review-gates-spec.test.sh` gets a G8 group. `review-pr` names `check-unfinished.sh`, `### Unfinished items` and the standalone case. `dae/SKILL.md` has **Save unfinished items** before the PR gate bullet, names the script and `proposals/.gitattributes`, and points to it from the "amendable at ANY stage" bullet. `review-pr` names HEAD for the list check. `planner.md` names `unfinished-items.md`, `Saved from:` and `merge=union`. `document-local/SKILL.md` names `declined:` and `check-unfinished.sh`. `plan-format.md` names `unfinished-items.md` and says it is never promoted. Each check has a control that fails when the text is removed, as G5 does.
  - One merge case in the same group, in a temporary repo: it takes the attribute line from `planner.md`, two branches each add an entry, and the merge exits 0 with both lines whole. With the line removed, the merge stops.
- **Test oracle:** `new contract tests` for G8, `existing suite` for the rest.
- **Tests the orchestrator runs after the merge-back:** `check-unfinished`, `plan-lifecycle`, `review-gates-spec`, `neutral-wording`, `plan-format-rule`, `dae-spec-wiring`, `test-scope-wiring`, `mark-spec`, `spec-format`, `push-pr-gate-refusal`, `push-pr-plan-archive`, `validate-plan`, `agent-headers`. `push-pr-confirmation` also names an edited file; it is one of the 13 that run only in `tests/run-isolated.sh`.

## Lanes

One lane. 1.1 and 1.2 are small, and 1.3 needs both, so splitting them would save nothing.

## How the standing file stays useful

- **Picking up.** Start a run and name the entries, for example "do the 12-15-26 and 12-20-26 entries in `proposals/unfinished-items.md`". One run can take several.
- **Leaving.** A taken entry is removed in that run's own PR, and `review-pr` checks that. So it leaves `main` only when the work lands. If the run is abandoned, the entry is still on `main`.
- **No longer wanted.** The user deletes the block.
- **Two open PRs that both change it.** They merge by themselves. See the merge trial, with its one fault: a removed entry can come back.

## Worked example: the Antigravity run

That run dropped S8 and subphase 7.3, one full live build on Antigravity. The user's words were "ok lets just search for the outdated mentions and get this pr ready to be merged in".

| Question | Answer under this plan |
|---|---|
| Was it asked for? | Yes. S8 comes from "ok make a plan to fix all of this", 12-15-26. |
| Did the user say no to it? | Not clearly. They wanted the PR ready. So it is saved. |
| What does the script say? | `FAIL: S8 was dropped but is not saved anywhere` |
| Does it have some plan? | Yes. 7.3 has a file scope, steps and acceptance criteria. So it gets its own proposal. |
| Who writes it, and what is in it? | The planner, as `antigravity-live-build-12-16-26.md` and its spec. 7.3 is carried over, with what 7.2 did show live, why it stopped, and `Saved from: antigravity-port-fixes-12-15-26 S8`. |
| And if it had been only a sentence in the ask? | Then it would be one line in the standing file, starting `- **12-15-26, full live Antigravity build.**`. |

For that real run, the user chose "No, known issue is enough (Recommended)". This change does not apply to it, so its known issue needs no `Saved from:` line.

## Risks, open questions, decision points

### Decisions for the user

None are open.

### Settled by the user

- **The plan:** "approve". The answer on who writes the list came with it and is built in here.
- **The script edit in 1.2:** "authorize".
- **The cut-off sentence:** "Yes (Recommended)". Things with no plan go in the one list. Things that already have some plan get their own file, with that plan copied in.
- **Who writes the list, and when:** "Planner, right away (Recommended)". The option read: "Items go on the list the day you ask. The document phase and review-pr then check that nothing was missed." The user had first said: "remember these are items that usually come in post plan".
- **One file per run or per item:** neither. The user asked for "a single file period". The full answer is in the spec.
- **Dropped without a clear no:** "Yes, save it (Recommended)".
- **A proposal for the Antigravity build now:** "No, known issue is enough (Recommended)".
- **An unsaved item stops the PR.** The ask itself says "making sure". This was settled from the ask, not asked again.

### Settled here, with the reason

- **Reading of "prefered over docs".** The proposals folder is the first choice. Known issues is the fallback.
- **The list is in `proposals/`, with a one-name change to `check`.** The other choices were worse. A dated name such as `unfinished-items-12-16-26.md` passes today, but it looks like a plan with no spec, and its name differs in every repo. The plans dir root refuses loose files too. The docs root is closed to the planner.
- **The saving belongs in the document stage, and `review-pr` checks.** The user asked "Which is better?". That stage runs on every PR and already marks what was dropped. If the review wrote the file itself, two guard scripts would have to be loosened, and it would be approving its own work.
- **A small script, not only wording.** A reviewer can skip a sentence. The script covers dropped spec rows. It cannot judge the rest, so the review does.

### Risks

- **The script sees only dropped rows.** Asks that come up during the run rest on two things: the orchestrator passing them on at once, and `review-pr` reading the later entries in the Ask of record. A script check was left out on purpose. It would need a label on those entries, and the planner writes the label and the list line in the same step. If that step is skipped, both are missing and the check passes.
- **An ask that never became a spec row** depends on the same reading. `review-plan` already compares the two before building.
- **A wrong "declined".** The script proves that the user wrote the quoted words, not that they mean no. The reviewer judges that.
- **A removed entry can come back in a merge.** `review-pr` looks for it, and it always runs after such a merge. A base sync comes before the gate, and the quick race check counts a file changed on both sides as a hit, so a full review follows. That also means the second of two such PRs never gets the quick check. If the reviewer misses it, the list holds a finished item until someone deletes the line.
- **The list and the proposals can pile up.** Nothing removes an item that nobody takes. The user deletes it.
- **A possible permission question.** The new script is not on Claude's allow list. Neither is `validate-plan.sh`, which is run the same way today. On Antigravity, a script in a skill folder is not on the helper list either.

### Assumptions not yet verified

- PR #16 merges without further changes to the files named here.
- A fork that runs `review-pr` reaches the guards as an unknown role, and so counts as the orchestrator. This comes from the guard code and `dae/SKILL.md`, not from a live run.
- How GitHub's own merge treats `merge=union`.
- Nothing here was run live on Antigravity.

## Skill mapping

| Work | Who |
|---|---|
| Merge `main` into this branch after PR #16 | a base-sync `builder` lane |
| 1.1, 1.2, 1.3 | one `builder` lane, with `coder` and `contract-tester` |
| Running the tests | the orchestrator |
| Docs (`docs/pipeline.md`) and changelog | `documenter`, at Record |
| Gates | `review-plan`, `review-code`, `review-pr` |

## Post-landing checks

- After the merge and `sync-install.sh`, confirm that `~/.claude/skills/review-pr/scripts/check-unfinished.sh` is there and can be run, and that the installed `plan-lifecycle.sh check` accepts `proposals/unfinished-items.md`. If not, it becomes a new ask.
- In the next run that drops a spec row, confirm that the item is saved in the document stage, before the first `review-pr` round, that the round lists it, and that no new permission question appeared. A failure becomes a known issue.
