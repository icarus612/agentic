# plan-bugfix: the stop check uses the wrong base, plus four small fixes

> [!WARNING]
> These subphases edit guard hook scripts:
> - 1.2 edits `agent-agnostic/hooks/workflow-diff-check.sh`
> - 1.3 edits `agent-agnostic/hooks/workflow-diff-check.sh`
> - 2.2 edits `agent-agnostic/hooks/scope-writes.sh`. It refuses more; no role gains a write.
> - 2.4 edits `agent-agnostic/hooks/check-diff-hygiene.sh`. The guard `pr-ready-hygiene-guard.sh` runs it, so it can block marking a PR ready.
> - 3.2 edits `agent-agnostic/hooks/scope-writes.sh`

## Phase syllabus
- [ ] Phase 1: Stop check
  - [x] 1.1: Failing tests for the wrong base                         (lane 1, after: 3.1)
  - [x] 1.2: Compare with the run's real base                         (lane 1, after: 1.1)
  - [x] 1.3: Skip the tests for a look-only run                       (lane 1, after: 1.2)
- [ ] Phase 2: CHANGELOG false flag
  - [x] 2.1: Failing tests for "changelogs live in docs"              (lane 2, after: 3.1)
  - [x] 2.2: Refuse a builder any changelog                           (lane 2, after: 2.1)
  - [x] 2.3: Write the rule where agents read it                      (lane 2, after: 2.2)
  - [x] 2.4: Reject real changelogs and doc items outside docs        (lane 2, after: 2.3)
  - [x] 2.5: Say who moves a rejected file, and show the warnings     (lane 2, after: 2.4)
- [ ] Phase 3: PR 34 review items
  - [x] 3.1: Base sync with merged PR 34                              (lane 3)
  - [x] 3.2: Main session may write the live-run ask files            (lane 4, after: 2.2, 3.1)
  - [x] 3.3: Plan check names the read-back's real place              (lane 4, after: 3.1)
  - [x] 3.4: Saved test-rules item says what "older" means            (after: 3.1)

## Goal & scope

Fix two hook bugs and the three items left over from the PR 34 review, in one small PR.

**Causes, read from the code at `08cd789`:**

1. **Stop check.** `agent-agnostic/hooks/workflow-diff-check.sh:64-66` picks `origin/main`, else `main`. Nothing reads the run's base or `CLAUDE_BASE_BRANCH`. Line 73 then diffs that merge-base against the working tree, so on a `dev` repo every file that differs between `main` and `dev` counts as this run's change. The installed copy has the same checksum as the repo copy.
2. **CHANGELOG flag.** `agent-agnostic/hooks/verify-run-scope.sh` accepts everything under the docs root, and links into it, with no claim. The docs step claims nothing, so only a real changelog outside the docs root is flagged `UNCLAIMED`. By the user's words of 12-29-26 such a file is in the wrong place: "changelogs live in docs. you may LINK TO THEM, but all changelogs live in docs." No text read by agents says that about changelogs today. So the fix is the rule, not a new exception in the script.
3. **Live-run ask file.** `live.md:21,39` tells the main session to write `<run-dir>/asks/<n>.md`. The orchestrator branch of `agent-agnostic/hooks/scope-writes.sh:291-316` does not allow it.
4. **Read-back place.** On `main` at `85bcc11`, `review-plan/SKILL.md:46` says "the spec's read-back"; `planner.md` puts it in the questions file.
5. **Saved item.** On `main` at `85bcc11`, the "piece 6: test rules" line of `unfinished-items.md` says "only older tests" without the user's meaning of "older".

**In:** S1 to S13, S16 to S21.

Not planned: S14 — the main session messages the running sessions itself; no build step can. Done 12-29-26: the user's rule was sent word for word to six open sessions (run's progress log, "Open questions"). The user asked for it on 12-29-26 ("make that clear to all agetns currently working in dae games or any monorepo"). Sessions started after this lands read the rule from `doc-format`.

Not planned: S15 — declined by the user, 12-29-26: "No claim needed (current guess) (Recommended)". Only the documenter may write the docs root, and the PR check already accepts everything there.

**Out:**
- Moving the game repo's changelogs. That repo's docs step does it, following the new rule.
- The three failing tests in the game repo (another session owns them).
- A skip when nothing is uncommitted (user 12-29-26: "No (current guess) (Recommended)").
- Faster or narrower test picking inside the stop check. With the right base the list is the run's own diff.
- The other findings of the PR 34 review. The user's answer names three items.
- Where ask files live for run types other than `live`.
- Antigravity.

**Order.** 3.1, the base sync, runs first; every other subphase starts from the synced branch. PR 34 is merged (`85bcc11`, 12-29-26), so nothing waits on the user. Lanes 1 and 2 then run at the same time. This also settles the size test: the run's branch at `08cd789` still has a total size limit on the always-read rules that the new `doc-format` bullet would break, and PR 34 removed it (user 12-29-26: "Delete both now (Recommended)"). It stays one PR (user 12-29-26: "No, keep it as one PR").

**Taken from the saved list,** both on `main` after 3.1: "PR gate flags record-stage CHANGELOG writes as unclaimed" (12-27-26) and "the stop check compares against main, not the repo's real base" (12-29-26).

## Stack & versions

- Bash hook scripts and Bash test files (`*.test.sh`), no package manifest in this repo. Hook scripts use no `jq`. `scope-writes.sh` and `workflow-diff-check.sh` source `dae-run-detect.sh`, which uses `declare -gA` (Bash 4.2 or later).
- Skills and rules are Markdown.

## Conventions to enforce

- Edit this repo only, never `~/.claude/` (`source-push-sync`).
- No attribution trailers of any kind: no `Co-Authored-By`, no `Claude-Session`, no session URL, in any commit or the PR.
- Few code comments; reasons go in the docs (`minimal-code-comments`).
- Existing test cases stay as they are. If one has to change, stop and report it; the user decides.
- Test fixtures set `HOME` to a scratch folder. The user's real `~/.claude/settings.json` sets `CLAUDE_BASE_BRANCH` to `dev`, so a test that reads it gives a different result on another machine.
- Never reword a command to get past a guard, and write no probe scripts against guards. If a guard refuses a test run, use `tests/run-isolated.sh` as its header describes, or stop and report.
- Neutral wording in shared text (`tests/neutral-wording.test.sh` checks it).
- This repo has no affected-only test command. Each subphase names its tests; run those and no others.

## Phase 1: Stop check

### 1.1 Failing tests for the wrong base
- File scope: `tests/workflow-diff-check-base.test.sh` (new)
- Specs: S1, S2, S3
- Pattern: helpers and the fake `vitest` in `tests/workflow-diff-check.test.sh:38-108`; the real linked worktree setup in its case 07.
- Reproduction: a repo with `main`, and `dev` ahead of it by a changed `.js` file; `CLAUDE_BASE_BRANCH` set to `dev` in the main checkout's `.claude/settings.json`; a fake always-failing `vitest`; a run worktree `.workflows/<name>` on `bug/<name>` cut from `dev`, with one committed docs file. Send `{"cwd": "<worktree>"}`. Expected: exit `0`, no test run. Today: exit `2`, because the `dev` file counts as this run's change.
- Cases:
  - a. The reproduction above.
  - b. Main checkout on `dev` with the `.artifacts/progress-log.md` marker and a clean tree: exit `0`, no test run.
  - c. Same as a, plus the run commits its own `.js` change: exit `2`, and the test runner received only that file.
  - d. Same as c, but the change is uncommitted: exit `2`.
  - e. The run's progress log says ``- Base: `rel` `` while settings say `dev`: the check compares with `rel`.
  - f. A remote exists and local `dev` is behind `origin/dev`: the check compares with `origin/dev`.
  - g. The base name does not exist in the repo: committed files are not listed, uncommitted ones still are.
- Acceptance: a, b, e and f fail on the unfixed hook for the stated reason; c and d exit `2` there and act as controls (c's "only that file" part also fails).
- Test oracle: `new contract tests`. This file is the regression test.

### 1.2 Compare with the run's real base
- File scope: `agent-agnostic/hooks/workflow-diff-check.sh`
- Specs: S1, S2, S3
- Pattern: `dae_base_merge_running` in `agent-agnostic/hooks/dae-run-detect.sh:64-80` already looks up a run's base in this order.
- Change: replace lines 64-66.
  1. Read the `- Base:` line from the header of the found parent's `.artifacts/progress-log.md` (`find_parent_worktree` already prints that parent; its output is thrown away today).
  2. If there is none, call `resolve-config.sh CLAUDE_BASE_BRANCH --base-branch-default --root <main checkout>`. The main checkout is the parent folder of the common git dir, as in `workflow-setup.sh`.
  3. Use `origin/<base>` if it exists, else `<base>`, else no base (only uncommitted files are checked). No fall-back to a fixed `main`.
- Acceptance: all 1.1 cases pass. The hook still never blocks because of a setup problem.
- Tests: `tests/workflow-diff-check-base.test.sh`, `tests/workflow-diff-check.test.sh`, `tests/workflow-diff-check-go-modules.test.sh`.
- Test oracle: `existing suite`, plus 1.1.

### 1.3 Skip the tests for a look-only run
- User 12-29-26: "Skip only for look-only runs (current guess) (Recommended)".
- File scope: `agent-agnostic/hooks/workflow-diff-check.sh`, `tests/workflow-diff-check-base.test.sh`
- Specs: S4
- Pattern: `scope-writes.sh:182-187` reads the session's run record with `dae_run_read` and `dae_run_get MODE`.
- Change: read `session_id` from the payload. If that session's run record says `MODE=look-only`, exit `0` before listing files. No record, or a building record: check as normal.
- Acceptance, with new cases written first and seen failing: a look-only record with a failing uncommitted code file exits `0` and runs no test; the same tree with a building record exits `2`; the same tree with no record, or another session's record, exits `2`.
- These cases set `XDG_RUNTIME_DIR` to a scratch folder too, because the run records live in `${XDG_RUNTIME_DIR:-/tmp}/dae-run` (`dae-run-detect.sh:177-178`).
- Tests: the same three files as 1.2.
- Test oracle: `new contract tests`.

## Phase 2: CHANGELOG false flag

**What the guards do today, read from the code:**
- A builder, coder or contract-tester is already refused every file under the docs root (`scope-writes.sh:222-236`; `parent-tree-guard.sh:171-179` for shell writes). That covers `docs/changelog`.
- The merge-conflict exception already exists, for builder and coder: `scope-writes.sh:228-231` and `dae_merge_conflict_path` in `dae-run-detect.sh`, added in #20 (`9af633e`). It is how a base-sync lane can Edit `docs/changelog`. `tests/base-sync-docs-conflict.test.sh` tests it on exactly that file.
- **Missing:** in its lane a builder may still write a real changelog outside the docs root. That is what one game run did to get around the false flag.

**No `CLAUDE_CHANGELOG` setting.** With every changelog under the docs root, the docs root is the stated place, and any number of changelogs works with nothing to set up. This gives what the user picked in Q4 (several changelogs) in a simpler way.

### 2.1 Failing tests for "changelogs live in docs"
- File scope: `tests/changelog-in-docs.test.sh` (new)
- Specs: S5, S6, S7, S11, S12, S13
- Pattern: `tests/verify-run-scope-docs-symlink.test.sh` for the PR check; `tests/base-sync-docs-conflict.test.sh` for the lane and base-merge fixture.
- Reproduction: in a lane worktree, a builder Write to a real `games/one/CHANGELOG.md`. Expected: refused, exit `2`. Today: allowed.
- Cases that fail today:
  - Builder and coder, Write and Edit, on `games/one/CHANGELOG.md`, `CHANGELOG`, `changelog.txt` and `CHANGELOG.markdown`: refused.
  - `doc-format` and `document-local` contain the rule (text checks).
- Cases that pass today and must stay so:
  - PR check: `docs/changelog` and `docs/games/one/CHANGELOG.md` changed, no claim: `OK:`.
  - PR check: a real `games/one/CHANGELOG.md` moved to `docs/games/one/CHANGELOG.md` and replaced by a link: `OK:`.
  - PR check: a real `games/one/CHANGELOG.md` changed, no claim: `UNCLAIMED`, exit `1`.
  - Builder and coder on `docs/changelog` and `docs/games/one/CHANGELOG.md` in a lane, no merge running: refused.
  - A builder's Write through a link that points to a changelog in the docs root: refused.
  - Builder on `docs/games/one/CHANGELOG.md` listed in conflict during a base merge: allowed.
  - Documenter: Write to a changelog in the docs root allowed; Write to a real one outside it refused. After the documenter does the move-and-link by shell, `parent-tree-guard.sh` blames neither it nor the orchestrator's next command.
  - Builder on `src/changelog.ts` and `src/changelog/page.md`: allowed.
- Acceptance: each case behaves on the unfixed code as listed. If a "passes today" case fails, stop and send it back to the planner.
- Test oracle: `new contract tests`. This file is the regression test.

### 2.2 Refuse a builder any changelog
- File scope: `agent-agnostic/hooks/scope-writes.sh`
- Specs: S11, S13
- Pattern: the builder branch, `scope-writes.sh:217-238`. Keep its conflict exception first and its refusal message style.
- Change: in the builder branch, treat a file outside the docs root named `changelog`, with no extension or with `.md`, `.markdown`, `.txt`, `.rst`, `.adoc` or `.asciidoc` (any letter case), like a docs file. Any other extension, such as `changelog.ts`, is code and stays allowed. A changelog file is refused, except when `dae_merge_conflict_path` says it is in conflict, for builder and coder. The message says that changelogs live in the docs root and only the docs agent writes them.
- Acceptance: the builder and coder cases of 2.1 pass; no existing case changes.
- Tests: `tests/changelog-in-docs.test.sh`, `tests/scope-writes.test.sh`, `tests/scope-writes-run-record.test.sh`, `tests/base-sync-docs-conflict.test.sh`.
- Test oracle: `existing suite`, plus 2.1.

### 2.3 Write the rule where agents read it
- File scope: `agent-agnostic/rules/doc-format.md`, `agent-agnostic/skills/document-local/SKILL.md`
- Specs: S5, S6, S12
- **Always-on rule edit:** `doc-format.md` is read by every agent in every session. One bullet is added, nothing else.
- Pattern: the "Symlink, never copy" bullet of `doc-format.md` and step 5 of `document-local`.
- Change:
  - `doc-format.md`, new bullet: "**Changelogs live in the docs root.** All of them: the project-wide one at `<docs root>/changelog`, one per app or package in its mirrored folder. Anywhere else, only a symlink to it. Only the documenter writes them; a builder touches one only to settle a merge conflict."
  - `document-local` step 5: a real changelog found outside the docs root is moved into its mirrored docs folder and replaced by a link, like a README.
  - `document-local` step 6: the `docs/changelog` option also covers a project's own changelog in its mirrored docs folder.
- Acceptance: the text checks of 2.1 pass.
- Tests: `tests/changelog-in-docs.test.sh`, `tests/review-gates-spec.test.sh`, `tests/neutral-wording.test.sh`.
- Test oracle: `new contract tests`.

### 2.4 Reject real changelogs and doc items outside docs
- User 12-29-26: "we should make sureto reject nonlinked changelogs and doc items that live outside of the root docs though."
- User 12-29-26, on files already in a repo: "a but warn when b". So: reject only when a run adds or changes one, and warn when one is merely there.
- **A README in a skill folder does not count.** The question the user answered (Q7, 12-29-26) says skill files are "never counted in any option", and a README in a skill's folder is part of that skill. In this repo three READMEs do count: `agent-agnostic/hooks/`, `scripts/` and `tool-based/confluence/ci/`.
- **Today, read from the code:** nothing rejects these as such. `scope-writes.sh` and `parent-tree-guard.sh` refuse them to the documenter and the orchestrator as out-of-scope writes, but let a builder write them in its lane. `verify-run-scope.sh` passes them once a builder claims them. `check-diff-hygiene.sh` looks only at attribution and comments. `doc-format.md` states the link rule in text only.
- **Why this script:** `check-diff-hygiene.sh` reads the committed branch diff, so it sees shell writes and every author. It already runs when a builder finishes (`builder.md`, exit report), at finalize (`push-pr/SKILL.md` step 1b) and in the hook on `gh pr ready` (`pr-ready-hygiene-guard.sh:505`), always with everything on, so the calls stay as they are. What a builder does with a hit is 2.5.
- File scope: `agent-agnostic/hooks/check-diff-hygiene.sh`, `tests/docs-outside-root.test.sh` (new)
- Specs: S16, S17, S18, S19, S20
- Pattern: the `comments` scope in the same script and its `vendored_roots` helper; fixtures in `tests/check-diff-hygiene.test.sh`.
- Change:
  1. Add a `docs` scope, included in `all`. For each file the branch adds or changes that is a real file at `HEAD` (not a link) and outside the docs root (`resolve-config.sh CLAUDE_DOCS_DIR --default /docs`), report `DOC OUTSIDE DOCS ROOT: <path>` if it is a changelog (same names as 2.2) or a doc item (S17). The message says that a builder takes the change out of its lane and hands the text to the docs agent (2.5), and that only the docs agent moves it and leaves a link.
  2. Skip third-party paths, as the comment checks do, the plans dir, every file in a skill folder (one that holds a `SKILL.md`, and its subfolders), and any file identical to the copy on the repo's integration base (`resolve-config.sh CLAUDE_BASE_BRANCH --base-branch-default`, its `origin/` copy if there is one), so a base-sync lane is not blamed for files that came in from the base. If that base does not exist, only `--base` counts.
  3. Warn about the rest: list every such real file tracked at `HEAD` that step 1 did not reject, same names and same skips (a file skipped only for matching the base is listed). Print `WARNING: real doc file outside the docs root (not blocking): <path>`, one line per file, every file named. Print it on a pass, on a failure, and when the branch has no changes to scan. It never changes the exit code.
- Acceptance, with the cases written first and the rejecting ones seen failing:
  - Rejected: a new real `games/one/CHANGELOG.md`; a changed one; a new `apps/web/README.md`; a new `apps/web/docs/setup.md`; a docs link replaced by a real file.
  - Passes: a link to the docs copy; the same files under the docs root; a move into docs that leaves a link; a deleted real file; a real file on the base that the branch does not touch; the top `README.md`; `AGENTS.md`, `CLAUDE.md`, `skills/x/SKILL.md`, `rules/x.md`; `skills/x/README.md` beside a `SKILL.md`; `src/changelog.ts`; `src/routes/docs/page.svelte`; a vendored `README.md` and `CHANGELOG.md`; a real file a base merge brought in unchanged.
  - Warns, exit `0`: one untouched real `apps/web/README.md` gives one line naming it; 12 such files give 12 lines, each naming its file; the file a base merge brought in is listed. No warning for links, vendored files, the top `README.md` or a clean repo. With one rejected and one untouched file: exit `1`, and both lines print.
  - Existing cases stay unchanged.
- Tests: `tests/docs-outside-root.test.sh`, `tests/check-diff-hygiene.test.sh`, `tests/pr-ready-hygiene-guard.test.sh`, `tests/caveman-vendored.test.sh`, `tests/neutral-wording.test.sh`.
- Test oracle: `new contract tests`.
- Shipped: only a file name with no extension or a text extension counts as a changelog or README, so `readme.ts` stays code. The integration base comes from the run's `- Base:` line, else the resolved base with the main checkout as root (code gate round 1, finding 2).

### 2.5 Say who moves a rejected file, and show the warnings
- **Settled, not a pick.** The option the user chose ("a but warn when b", 12-29-26) reads "that run must move the file into docs and leave a link", and the user said "the document our own owns that" about the changelog. The guards let only the docs agent write the docs root (`scope-writes.sh:222-236`). So the builder steps aside and the docs agent moves the file later in the same run. When a file is rejected (Q8) does not change.
- File scope: `agent-agnostic/agents/builder.md`, `agent-agnostic/agents/documenter.md`, `agent-agnostic/skills/dae/build.md`, `agent-agnostic/skills/review-code/SKILL.md`, `agent-agnostic/skills/document-local/SKILL.md`, `agent-agnostic/skills/review-pr/SKILL.md`, `agent-agnostic/skills/comment-pr/scripts/render-pr-comment.sh`, `tests/docs-outside-root-handoff.test.sh` (new)
- Specs: S18, S20, S21
- Pattern: the base-sync lane's docs lines, which the lane names in its exit report and the documenter then fixes (`build-dispatch.md`, "Base-sync lane"); the "Open questions" block of `render-pr-comment.sh`.
- Change:
  1. `builder.md`, exit report: on `DOC OUTSIDE DOCS ROOT`, save the wanted full text with the Write tool as a note in `<run-dir>/notes/<lane-id>/`, take the change out of the lane (remove a new file; restore a changed one to the parent branch's version), commit, and scan again. List each file under `## Docs to move` in the exit report as `- <path> -> <note path>`. With that done the lane may report `success`. A criterion met by the moved text is shown in `## Evidence` by quoting the note; a test that needs the text at its real path goes under `## Tests` as `- skipped: <test> -> waits for the docs agent's move`. The PR review already runs tests over what changed since the last green run, so it covers the moved file.
  2. `build.md` stage 4 and `review-code/SKILL.md` step 3, one sentence each: a file listed under `## Docs to move` counts as delivered when its note holds the planned text. Judge the note; never send the lane back because the file itself is unchanged.
  3. `documenter.md`, one line in its write-scope bullet: moving a file listed under `## Docs to move` into the docs root and leaving a link at the old path is also yours.
  4. `document-local` steps 2 and 5: read `## Docs to move` in every merged lane's exit report. Put each note's text in the mirrored docs file, remove the real file and leave a link at the old path. If that docs file already exists with other text, merge the two, lose nothing, and name the merge in the report. In a `docs` folder next to code that already holds real files, link the moved page only; otherwise link the folder. Name each move in the report.
  5. `review-pr/SKILL.md` step 3: run `check-diff-hygiene.sh --base <base> --scope docs`. Each rejected file is a blocking finding. A `## Docs to move` path that does not lead into the docs root through a link (its own or its folder's) at `HEAD` is a blocking finding too. The warning lines go into the round under `### Doc files outside the docs root` as plain bullets with no tag, so they change no count and no verdict. The review's return repeats them for the user.
  6. `render-pr-comment.sh`: print that section, so the PR comment shows the warnings. Today it prints only the findings and the open questions. The hook on `gh pr ready` also drops the script's output on a pass (`pr-ready-hygiene-guard.sh:510-514`), so the review report and its comment are where the user sees them.
- Acceptance, with new cases written first and seen failing where they can:
  - Whole path in a fixture: a lane changes a real `apps/web/README.md` and the scan exits `1`; with the change taken out the scan exits `0`; after the move and link in the parent, the scan exits `0` and `verify-run-scope.sh` prints `OK:` with no claim for the moved file.
  - The same path for a new `apps/web/docs/setup.md` with no `apps/web/docs` before (folder link), and for a changed page in an `apps/web/docs` that holds other real files (link for that page only).
  - An exit report with a `## Docs to move` section passes `validate-report.sh --kind exit`.
  - `render-pr-comment.sh` prints the warning section when the round has it, and its output is unchanged when it does not.
  - Text checks: `builder.md`, `documenter.md`, `build.md`, `review-code`, `document-local` and `review-pr` each name `## Docs to move`; `build.md` and `review-code` say it counts as delivered; `document-local` says to merge with an existing page.
- Tests: `tests/docs-outside-root-handoff.test.sh`, `tests/docs-outside-root.test.sh`, `tests/changelog-in-docs.test.sh`, `tests/review-gates-spec.test.sh`, `tests/build-dispatch-verify-scope.test.sh`, `tests/test-scope-wiring.test.sh`, `tests/dae-spec-wiring.test.sh`, `tests/mark-spec.test.sh`, `tests/neutral-wording.test.sh`.
- Test oracle: `new contract tests`.
- Shipped: the `review-pr` scan passes `--repo-dir <checkout of the reviewed branch>`; with no checkout the round says the scan was not run (code gate round 1, finding 1).

## Phase 3: PR 34 review items

### 3.1 Base sync with merged PR 34
- Runs first, before every other subphase. PR 34 is on `main` as `85bcc11` (12-29-26); the run's branch is still at `08cd789`.
- File scope: the files the merge of `origin/main` brings in. No other edit.
- Specs: S8, S9, S10 (it brings in the text those three change)
- Pattern: "Base-sync lane" in `agent-agnostic/skills/dae/build-dispatch.md`. Its exit report lists every incoming file and says which were conflict resolutions.
- Acceptance: `origin/main` is an ancestor of the parent branch; `review-plan/SKILL.md` contains "the spec's read-back" and `unfinished-items.md` contains "only older tests". If either text differs in the merged form, stop and send it back to the planner.
- Conflicts: none expected. The branch has no product change of its own yet.
- Tests: `tests/planner-asks.test.sh`, `tests/dae-asking.test.sh`, `tests/review-plan-four-checks.test.sh`, `tests/check-unfinished.test.sh`, `tests/plan-lifecycle.test.sh`.
- Test oracle: `existing suite`.

### 3.2 Main session may write the live-run ask files
- File scope: `agent-agnostic/hooks/scope-writes.sh`, `tests/scope-writes.test.sh`, `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/AGENTS.md`, `agent-agnostic/rules/run-artifacts.md`
- Specs: S8
- Pattern: the explore-map exception in the orchestrator branch, `scope-writes.sh:298-302`; its test cases 38 to 42. For "main session only", `confirm-record.sh:20` treats a payload with an `agent_id` as a subagent.
- Change: in the orchestrator branch, allow exactly `<parent>/.artifacts/asks/<number>.md`, and only when the payload has no `agent_id`. The files hold the user's words, so no subagent gets to write them. Name the path in the deny message, in `SKILL.md`'s "Your writes are harness-scoped" list and in `AGENTS.md`'s matching list. In `run-artifacts.md` (also an always-on rule), add `asks/<n>.md` to the run dir's contents, one line.
- Runs after 2.2, because both edit `scope-writes.sh`.
- Acceptance, with new cases added first and seen failing: main session Write and Edit on `asks/1.md` and `asks/12.md` are allowed. Still refused: `asks/notes.md`, `asks/sub/1.md`, `asks/1.txt`, the same path with an `agent_id`, and the same path from a builder, planner, documenter or committee member. Existing cases stay unchanged.
- Tests: `tests/scope-writes.test.sh`, `tests/scope-writes-run-record.test.sh`, `tests/dae-asking.test.sh`, `tests/neutral-wording.test.sh`.
- Test oracle: `new contract tests`.

### 3.3 Plan check names the read-back's real place
- File scope: `agent-agnostic/skills/review-plan/SKILL.md`, `tests/review-plan-four-checks.test.sh`
- Specs: S9
- Pattern: the wording in `agent-agnostic/agents/planner.md`, "Questions file" and "Read-back" bullets.
- Change: replace "the spec's read-back being confirmed" with the read-back in the plan's questions file being confirmed, naming `proposals/<plan-id>.questions.md` before approval and `questions.md` in the plan's dir after.
- Acceptance: the new test lines (the file is named; "the spec's read-back" is gone) fail before the edit and pass after it.
- Tests: `tests/review-plan-four-checks.test.sh`, `tests/neutral-wording.test.sh`.
- Test oracle: `new contract tests`.

### 3.4 Saved test-rules item says what "older" means
- Done by the planner, not a builder: `scope-writes.sh` refuses the plans dir to a builder. No exit report; the documenter ticks it from the commit.
- File scope: `project-plans/proposals/unfinished-items.md`
- Specs: S10
- Source: the user's typed answer of 12-28-26, `project-plans/completed/dae-simplify-12-20-26.spec.md:206` on `main`.
- Change: in the "piece 6: test rules" line, after "only older tests", add: ("older" means, user 12-28-26: "tests from current base branch (we branch off dev not main most of the time)"). The entry stays one line.
- Acceptance: a search for the quoted words finds exactly that one line; no other line of the file changes.
- Tests: `tests/check-unfinished.test.sh`.
- Test oracle: `existing suite`.
- Shipped at commit `4234742`, which also saved the test-picker item the user asked for at the plan gate.

## Risks, open questions, decision points

**Settled by the user, 12-29-26:** the stop check skips tests only for look-only runs; no skip on a clean tree; one PR; every changelog lives in the docs root, with only links elsewhere; a project may have several; builders are refused a changelog except to settle a merge conflict; the documenter writes no claim for a changelog. Doc items are README files in project folders and pages in any other docs folder. A real changelog or doc item outside docs is rejected when a builder finishes, at the PR review and before a PR is marked ready, but only if the run adds or changes it; one that is merely there gets a warning.

**Open questions for the user:** none.

**Tell the user at the plan gate:**
- No changelog setting is built. The user picked "Yes, the setting can name several"; after the later answer "all changelogs live in docs", several changelogs work with no setting (reason in Phase 2).
- When a builder's work needs a README changed, the docs agent makes that change near the end of the run, and the file moves into docs then (2.5).

**Build choice:** the changelog name list in 2.2 (text extensions only, so `changelog.ts` stays code).

**Not verified:**
- **Where the game CHANGELOG files live.** The read-only look at the game repo was refused, so this comes from the saved report only. Today's guards should have refused such a file to the docs agent (`scope-writes.sh:274-290`, `parent-tree-guard.sh:189-198`), so how it got written is unknown. If they are real files outside the docs root, the flag stops there once that repo's docs step has moved them into docs and left links.
- **The failing cases were not run.** A guard refused the planner's run of the existing tests (it took the test command for a write to the progress log). The causes come from reading the code. 1.1 and 2.1 must be seen failing first.
- **The reports' numbers** (60,400 files, about 57,000 tests) were not re-measured.

**Risks:**
- 2.2 judges the Write and Edit tools only. A changelog written by shell is caught by 2.4 when the builder finishes.
- 2.4 does not check files when a PR is marked ready from a machine with no checkout of the branch: that mode checks attribution only, as today.
- After this lands, the next run that changes `agent-agnostic/hooks/README.md`, `scripts/README.md` or `tool-based/confluence/ci/README.md` in this repo must move that file into docs and leave a link. `agent-agnostic/hooks/` gets installed, so check then that the link does not break the install.
- A run started with its own `--base` is covered by reading the run's `- Base:` line first (case e).
- 1.3 depends on the stop payload carrying the same `session_id` as the run record. If it does not, the check runs as normal.

## Skill mapping

- Lanes 1, 2 and 4: `builder`, with `contract-tester` for test files and `coder` for scripts and text. Lanes 1 and 2 can run at the same time; their files do not overlap. Lane 4 needs 2.2, so it starts when lane 2 is merged.
- Lane 3: `builder`, base-sync lane, first.
- 3.4: `planner`.
- Record: `documenter`. Update `docs/known-issues.md` (the two entries that say the stop check assumes `main`, audit M2; the "ask-file writes" open question from PR 34, for the live path only), `docs/pipeline.md` (the hook list, the `scope-writes.sh` rules) and `docs/changelog`.
- Saving step: `planner` removes both taken entries (the CHANGELOG flag and the stop check's base) from `unfinished-items.md`.
- Gates: `review-plan`, `review-code`, `review-pr`.

## Post-landing checks

- After merge and `sync-install.sh`: in a repo based on `dev`, stop a session in the main checkout on `dev` with a clean tree. It must end with no test run. A failure is a new ask.
- In the next look-only run, stop once and confirm no test block. A failure becomes a known-issues entry.
- In the next live run, confirm the main session can write `<run-dir>/asks/1.md`. A failure is a new ask.
- In the next run after install that changes a README inside a project folder, confirm the builder's final check names it, the docs agent moves it and leaves a link, and the PR comment lists any other such files. A failure is a new ask.
- In the next game run that updates a changelog, confirm it is written under the docs root and the PR check has no `UNCLAIMED` line for it. A failure is a new ask.
