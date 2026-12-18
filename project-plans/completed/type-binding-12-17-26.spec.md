# Spec: type-binding

### Ask of record

**12-17-26 — relayed from another project's session (`<other project>`), user's words verbatim** — "Send to <Agentic>, but have a check more than just map, have it checked for the same gap in any similar type. Math is just supposed to be a pre-to find set of props along our axioms if map can get past this guard I don't see what stopping anything else from getting past it."

(The relaying session's reading: "<Agentic>" = "Agentic"; "Math ... pre-to find set of props along our axioms" = "Map is just a predefined set of props along our axes".)

**12-17-26 — the relaying session's bug report, verbatim apart from redacted private names and paths** —

WHAT HAPPENED: the user invoked /dae to find an old conversation. I ran resolve-type.sh --type map (PIPELINE=report, SHIP=chat, rigor low). Then, still under that map run, I built things: I wrote and changed <other project's work>, rendered <other project's work>, and settled design decisions (<other project's work>) with the user. All writes went to the session scratchpad (`<session scratchpad>`), outside the repo. No guard fired, no spec or ask of record was made, and the decisions lived only in memory and the scratchpad.

WHY NOTHING FIRED (verified by reading the hooks):
1. scope-writes.sh is INERT (exit 0) unless a run parent worktree, lane child or marked root sits above the write target (its header; find_parent_worktree via dae-run-detect.sh). parent-tree-guard.sh shares that detection.
2. A ship: chat / rigor low report run has no worktree by design, so there is nothing to detect.
3. I never loaded report.md after resolve-type printed PIPELINE=report, so even the report scratch dir/marker was never created. Nothing checks that the middle file for the resolved pipeline was loaded.
4. Writes outside the repo (tmp, scratchpad, cache) are never checked, and Bash-run scripts (python writing files) are not intercepted by scope-writes at all.
Net: "a map run never builds" is enforced only by prose in SKILL.md/report.md. Nothing binds a session to its resolved type once resolve-type.sh exits.

ASK: check and close this gap for EVERY type, not just map. A type is a preset of axis values, so if map can get past this, any type can. In particular:
- chat-ship and report/proof pipelines (map, analyze, prove/disprove, chat mode) must not be able to build or produce artifacts beyond their report;
- any type must not be able to do work its resolved pipeline does not allow, or skip loading its middle file;
- and generally, work done under a resolved type must be checked against that type's axes, not only when a worktree exists.

**12-17-26 — user, in the agentic session, answering how to start** — "Plan it now (Recommended)"

**12-17-26 — user, in the agentic session, at the plan gate (correcting scope)** — "I guess I’m a little confused cause I never fucking said a run should stick to its type. That’s not what the fuck I said to fix."

**12-17-26 — user, in the agentic session, stating the ask** — "I said a run shouldn't be able to build willy-nilly without going through the proper channels and using the proper fucking build workflow. Map should be allowed to switch to something other but it needs to do it through the proper flow if map needs to become feature after the map is done it should be able to do that. Yes, Maps shouldn't be able to build, but maps should be able to switch and become a build, but when it does that it needs to be forced to run through the proper build workflow."

**12-17-26 — user, in the agentic session, on the plan gate** — "I need more info on this shit as I've said about 1 million fucking times before stop quoting numbers from the fucking plan and say what those fucking numbers represent on top of that I feel like dae and agentic but especially dae is getting way the fuck over complicated"

**12-17-26 — user, in the agentic session, after the plan was cut down (correcting)** — "There should be no fucking slimmer form just fucking build the fucking thing. Once it’s done, we will do a fucking audit. Why the fuck do you keep merging two fucking requests? I didn’t say slim down the plan and then do the audit. I said do the fucking full plan then we’ll fucking audit. They were two separate fucking requests stop fucking merging everything like this."

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | After `resolve-type.sh` exits 0 in a session's main conversation, the session is recorded as being in a dae run, either look-only (pipeline `report` or `proof`) or building (any other pipeline). A session with no record sees no change: every changed or new hook exits 0 with no output for it. | `met` |
| S2 | Until the session has read the middle file its resolved pipeline names (`build.md`, `live.md`, `diagnose.md` or `sync.md` by planner module, `report.md`, `document.md`, `prove.md`), it may not write a file, spawn an agent, invoke a skill other than the one it is in, or run a Bash command outside the read-only list. The denial names the file to read. | `dropped` |
| S3 | In a look-only run, a Write, Edit, MultiEdit or NotebookEdit call from the session (main conversation or subagent) is denied unless its target is inside the run's own scratch folder (chat runs), inside its own run worktree where the existing write rules decide (published runs), or the harness memory folder. This holds for targets outside any git repo, such as `/tmp` or a session scratchpad. | `met` |
| S4 | In a look-only run, a Bash command is denied before it runs unless every part of it is on a read-only list. Interpreters, build tools, package managers and redirects outside the run's folder are denied. A published look-only run may also run `git`, `gh` and the installed dae scripts. | `met` |
| S5 | A builder can be launched only for a run whose parent worktree holds an approved plan, one that `plan-lifecycle.sh` has promoted out of `proposals/`. | `met` |
| S6 | In a building run, a Write, Edit, MultiEdit or NotebookEdit call from the session is denied unless its target is inside one of the run's worktrees (parent or lane, where the existing write rules decide), the harness temp folder, or the harness memory folder. The repo's main checkout and other folders are denied. | `met` |
| S7 | A look-only run can switch to a building type at any time: a new successful `resolve-type.sh` replaces the record with no extra step, and the building rules then apply. `resolve-type.sh --end` clears a building run's record once its worktree exists. A look-only record ends only by switching or after 12 hours idle. A crashed session's record never affects another session. | `met` |
| S8 | Typing `/dae` or invoking the `dae` skill puts the session in a pending state. In it, only reads, the read-only Bash list and `resolve-type.sh` are allowed until a type resolves. | `dropped` |
| S9 | No agent can create, change or remove a record by writing a file. Only the recorder hook writes one, from the harness payload of a main-conversation Bash call that is exactly one `resolve-type.sh` invocation. Write-tool and shell calls that name the record store are denied, except read-only ones. | `met` |
| S10 | A chat run that crashed before release stops restricting the main checkout once it has been idle longer than the idle limit. Ending a chat binding releases its scratch dir mechanically, not by a prose step. | `dropped` |
| S11 | `workflow-diff-check.sh` stays inert when the only marker it finds is a main-checkout chat scratch marker. In a real run it takes its base from the run's recorded base or `CLAUDE_BASE_BRANCH`, not a hard-coded `main`. | `dropped` |
| S12 | Files already dirty before a run starts are never flagged: the main checkout's dirty files are recorded when the type resolves, and `#23`'s scratch baseline is kept. Tests start from realistic states: a dirty tree, no worktree, and writes to a scratchpad outside the repo. | `met` |
| S13 | The docs hold a table for all twelve types answering one question: can this type change files, where, and what stops it elsewhere. Every gap left open is a known-issues entry, stated without overclaiming. | `met` |
| S14 | The Antigravity port does not regress: its existing tests pass, and the binding is explicitly scoped out of it with a known-issues entry giving the reason. | `met` |
| S15 | A table-driven test runs every row of `workflows.yaml` through the real `resolve-type.sh`, the recorder and the hooks, and checks, for each row, one allowed and one denied write and shell command under that row's rules. | `met` |
| S16 | In a building run, a shell command run by the session that changes a file in the repo's main checkout, outside the run's worktrees, is flagged right after it runs, unless the file was already dirty when the type resolved. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-17-26 | S2 dropped: the user said at the plan gate they never asked for a run to stick to its type; the middle-file read lock is cut | dropped |
| 12-17-26 | S8 dropped: same scope correction; the pending state for a typed /dae is cut | dropped |
| 12-17-26 | S10 dropped: the crashed-chat-run marker fix (audit M1) is not part of the user's ask; cut to keep the change small | dropped |
| 12-17-26 | S11 dropped: the workflow-diff-check fix (audit M2) is not part of the user's ask; cut to keep the change small | dropped |
| 12-17-26 | S1 rewritten after the plan-gate scope correction; old value: After `resolve-type.sh` exits 0 in a session's main conversation, that session is bound to the printed axes. Every later checked tool call of that session, the main conversation and its subagents alike, is judged against them. A session with no binding sees no change: the guard exits 0 with no output for every tool call. | changed |
| 12-17-26 | S3 rewritten after the plan-gate scope correction; old value: Under `ship: chat` (map and analyze at chat, prove at chat), a Write, Edit, MultiEdit or NotebookEdit call is denied unless its target is inside the run's own scratch dir or the harness memory dir. This holds for targets outside any git repo, such as `/tmp` or a session scratchpad. | changed |
| 12-17-26 | S4 rewritten after the plan-gate scope correction; old value: Under `ship: chat`, a Bash command is denied before it runs unless every part of it is on a read-only list. Interpreters, build tools, package managers, git writes and redirects to anywhere but the scratch dir or `/dev/null` are denied. The scratch-dir resolver, the anchor resolver, the config resolver and the `rigor ≥ med` snapshot commands stay allowed. | changed |
| 12-17-26 | S5 rewritten after the plan-gate scope correction; old value: Agent and skill launches are judged by axis values, never by type name: `builder`, `coder` and `contract-tester` only when the run has a `code` phase; `planner` and `review-plan` only when the row names a planner module; `committee` only when some rigor phase is `med` or `high`; `documenter` and the publish skills (`push-pr`, `comment-pr`, `review-pr`, `review-race`, `cleanup-merged`) only under `ship: publish`. | changed |
| 12-17-26 | S6 rewritten after the plan-gate scope correction; old value: Under `ship: publish`, a Write, Edit, MultiEdit or NotebookEdit call is denied unless its target is inside a dae run worktree (parent or lane), the harness temp dir, or the harness memory dir. Inside a worktree the existing `scope-writes.sh` rules still decide. | changed |
| 12-17-26 | S7 rewritten after the plan-gate scope correction; old value: A binding ends in exactly these ways: `resolve-type.sh --end` ends a `ship: publish` binding; ending or switching away from a `ship: chat` binding or a pending state needs the user's answer to a tagged question-wizard prompt; any binding idle longer than the idle limit is treated as absent; a new successful `resolve-type.sh` replaces a `ship: publish` binding. A crashed session's binding never affects another session. | changed |
| 12-17-26 | S9 rewritten after the plan-gate scope correction; old value: No agent can create, change or remove a binding by writing a file. Only the recorder hook writes one, from the harness payload of a main-conversation Bash call that is exactly one `resolve-type.sh` invocation. Write-tool and shell calls that name the binding store are denied, except read-only ones. | changed |
| 12-17-26 | S12 rewritten after the plan-gate scope correction; old value: Files already dirty before a run starts are never flagged, as `#23` made true for the scratch marker. Tests start from realistic states: a dirty tree, no worktree, and writes to a scratchpad outside the repo. | changed |
| 12-17-26 | S13 rewritten after the plan-gate scope correction; old value: The docs hold a per-type table for all twelve types: what each may write and run, where, and which mechanism enforces it. Every gap that stays prose-only or unenforced is a known-issues entry, stated without overclaiming. | changed |
| 12-17-26 | S15 rewritten after the plan-gate scope correction; old value: A table-driven test runs every row of `workflows.yaml` through the real `resolve-type.sh`, the recorder and the guard, and checks each row's allowed and denied calls. | changed |
| 12-17-26 | S16 added: main-checkout shell writes in a building run | added |
| 12-17-26 | S7 rewritten in plan-review round 3 (the --end flag is cut; the record ends on worktree removal or idle expiry); old value: A look-only run can switch to a building type at any time: a new successful `resolve-type.sh` replaces the record with no extra step, and the building rules then apply. `resolve-type.sh --end` clears a building run's record once its worktree exists. A look-only record ends only by switching or after 12 hours idle. A crashed session's record never affects another session. | changed |
| 12-17-26 | S12 dropped: plan-review round 3 and the user's choice to strip extras: the main-checkout dirty-file snapshot is cut with the main-checkout shell check; #23's scratch baseline is not touched | dropped |
| 12-17-26 | S16 dropped: plan-review round 3 and the user's choice to strip extras: the main-checkout shell check is cut (it also fired on workflow-setup.sh's .gitignore append) | dropped |
| 12-17-26 | S4 rewritten in plan-review round 3 (the read-only allow list becomes a short deny list of kinds of commands); old value: In a look-only run, a Bash command is denied before it runs unless every part of it is on a read-only list. Interpreters, build tools, package managers and redirects outside the run's folder are denied. A published look-only run may also run `git`, `gh` and the installed dae scripts. | changed |
| 12-17-26 | S4 restored to its round-3 wording: the user corrected the cut-down plan ('There should be no ... slimmer form just ... build the ... thing'); old value: In a look-only run, a Bash command is denied before it runs when any part of it is one of these kinds: running code (interpreters, shell `-c`, running a script file), building or installing (build tools, package managers), the wrappers `env`, `xargs`, `eval` and `exec`, file-changing commands (`cp`, `mv`, `rm`, `mkdir`, `touch`, `tee`, `sed -i`, git commands that change state), or a redirect outside the run's folder. The installed dae scripts stay allowed, and a published look-only run may also run `git` and `gh`. The holes this short list leaves are written down as known issues. | changed |
| 12-17-26 | S7 restored to its round-3 wording (the --end flag is back), same user correction; old value: A look-only run can switch to a building type at any time: a new successful `resolve-type.sh` replaces the record with no extra step, and the building rules then apply. A building record ends when its run's worktree is removed (teardown after a dropped plan, or cleanup after the merge). Any record idle for 12 hours reads as absent. A crashed session's record never affects another session. | changed |
| 12-17-26 | S12 and S16 set back to open: the user corrected the cut-down plan and asked for the full plan | reopened |
| 12-17-26 | Ask of record redacted: on 12-17-26 the user chose 'Redact details (Recommended)' for privacy in a public repo; a personal-name token became <Agentic> and the other project's work details became <other project's work> | redacted |
| 12-17-26 | Record: syllabus ticked, docs and known issues written; specs met | met |
