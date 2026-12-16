# Spec: antigravity-port-fixes

### Ask of record

**12-15-26 - original question**

I need some help. recenly we made a pr using goolge antigravity to get the current /dae skill working for agy/antigravity. i want to know 3 things. 1. does it work, 2. will it not break anything in claude code (the main way i use dae) 3. what are the items in agent agnostic that are actually claude specific? what is needed to properly segrigate claude items from agnostic ones?

**12-15-26 - the ask for this plan, after reading the audit**

ok make a plan to fix all of this. do it on pr #9 though (not a new pr)

**12-15-26 - appended, mid-build, answer to the updated plan decision D1**

Both (Recommended)

**12-15-26 - appended, mid-build, answer on the amended plan**

approve

**12-16-26 - appended, mid-build, PR #9 merged early**

I accidentally just merged it pr#9 so you will need to make a new pr. Whats the problem?

**12-16-26 - appended, mid-build, answer to opening a new draft PR**

Approve

**12-16-26 - appended, mid-build, answer on the test box after its third review**

One last fix (Recommended)

**12-16-26 - appended, mid-build, answer on the live guard (first item) and the test runner (second item)**

Approved for the second explain the fist better

**12-16-26 - appended, mid-build, answer to the guard-only question, after the guard's full test passed**

Approve

**12-16-26 - appended, mid-build, answer to "Which agentic PR should merge first: PR #16, or the art approval guard your BMH session is building?"**

PR #16 first (Recommended)

**12-16-26 - appended, mid-build, said after the orchestrator reported that the live build 7.3 was waiting for the user**

ok lets just search for the outdated mentions and get this pr ready to be merged in

## Specs

"Item n" is the numbering of the audit answer the user had read when asking for "all of this".

| ID | Spec | Status |
|----|------|--------|
| S1 | Item 1. Every rule file that installs to Antigravity starts with frontmatter holding a trigger Antigravity accepts (`always_on`, or `glob` with `globs:`), and the Claude install still gets the same rule text. | `met` |
| S2 | Item 1. Each rule file is at most 24,000 bytes, and the `always_on` set together stays under an estimated 20,000 tokens. | `met` |
| S3 | Items 1 and 4. A live Antigravity session started on this branch's install logs no "Invalid rule trigger" line and no skill parse failure, and can repeat a fact found only in a global rule. | `met` |
| S4 | Item 2. On Antigravity, a skill marked `context: fork` runs in a new subagent conversation, shown by a review's report being written by a conversation other than the orchestrator's. | `met` |
| S5 | Item 3. A registered Antigravity worker keeps its role whichever folder its session sits in: a shell write from its lane into the parent's product files is denied before it runs, including when the command reaches the lane with `cd <lane> && ...`, and its own lane writes still work. | `met` |
| S6 | Item 4. `ts-async-errors`, `python-data-structs`, `go-table-tests` and `godot-safe-signals` have valid skill frontmatter (`name` and `description`). | `met` |
| S7 | Item 5. After this PR, an outdated installed `sync-install.sh` hands over to the repo copy, and a range sync installs any source file the install is missing, so a range sync can no longer leave either tool without its guards. The one landing that still starts from the old copy has a written, rehearsed recovery. | `met` |
| S8 | Item 6. One full live `/dae` build runs on Antigravity from this branch before PR #16 merges, through plan, build, the review gates and `push-pr`, and its result is recorded. | `dropped` |
| S9 | Item 7. The five Claude-only hooks live in `agent-specific/claude/hooks/`, not `agent-agnostic/hooks/`. A Claude sync installs all five at the same `~/.claude/hooks/` paths as today, and an Antigravity sync installs none of them. | `met` |
| S10 | Item 8. Tests, docs, repo guides and Antigravity's `hooks.json` name the new locations, and no reference to an old path is left outside history. | `met` |
| S11 | Item 9. Shared rules, skills and agents use neutral terms for tool names, and each tool has one translation file that defines every term. Install paths keep their `~/.claude/...` text, so every command on Claude's permission list is still written exactly as listed, and Antigravity's file translates the paths. | `met` |
| S12 | Item 10. No `CLAUDE_*` setting name is renamed or removed. | `met` |
| S13 | Item 11. `branch-squash-guard.sh` denies a force push, and a direct push to the base, `main` or `dev`, whichever git global options come before `push`, and also when the push sits in a subshell, a command substitution, a wrapper such as `env` or `timeout`, or `bash -c` text. Feature-branch pushes written the same ways stay allowed. Proven with a Claude payload and an Antigravity payload. | `met` |
| S14 | Item 11. `agy-permissions.sh` asks before any `git push`, including `cd X && git push` and `git -C X push`, and still allows ordinary read-only commands without asking. | `met` |
| S15 | Item 12. A chat-only run's marker in the main checkout never blocks a lane's writes, and the run removes its own marker when it ends. Guards for real runs deny everything they deny today. | `met` |
| S16 | Item 13. A chat-only run can use the Write tool inside its own notes folder while the checkout is on `main`. Every other write on `main` stays denied. | `met` |
| S17 | Claude Code does not regress: every Claude hook still installs and is wired, `agent-specific/claude/settings.json` is unchanged, and each changed shared guard passes its existing suite plus new Claude-payload cases. | `met` |
| S18 | All of this lands from branch `feature/antigravity-port`: the part already merged in PR #9 (`c84e0c5`), and everything else in one follow-up PR, #16. | `met` |
| S19 | Needed to move one hook for item 7 and to run the tests for items 2, 3, 7, 11 and 12. `lane-artifact-shell-guard.sh` allows one exact `git mv`, written with absolute paths, of the repo's own copy of the confirmation recorder, and still denies everything else it denies today, including any shell write to a real confirmation record, run file, lane binding or installed recorder hook. The blocked repo tests run only through `tests/run-isolated.sh`, at the SHA-256 the user approved. Its own test shows that a test inside cannot write the checkout, the shared `.git`, or any file or socket the caller left open (number 255 included), and can reach no outside socket, named pipe, network or process. It also cannot read, add or change any key in the caller's user or session keyring, because the runner blocks the kernel's key calls, `AF_ALG` sockets and `io_uring_setup`, and refuses to start if that block cannot be set up. No process inside shows the caller's environment. The box is there to stop a test from changing things, reaching the network or forging an approval. It is not a vault for secrets: what a test can still read is listed in the plan. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-15-26 | S11 changed after plan review round 1. Old value: "Item 9. Shared rules, skills and agents use neutral terms for tool names and install paths, and each tool has one translation file that defines every term." | Neutral paths could cause new permission prompts in Claude. Plan decision D4 puts this to the user. |
| 12-15-26 | S19 added after plan review round 1. | The plan no longer works around the live shell guard; it corrects the guard's two false alarms. |
| 12-15-26 | Plan review round 2: nine smaller findings folded into the plan. | Passed with 0 blocking. No spec row changed. |
| 12-15-26 | S19 changed after the security review of 1.2. Old value: "Needed to move one hook for item 7 and to run the tests for items 2, 3, 7, 11 and 12. `lane-artifact-shell-guard.sh` allows a plain `git mv` of the repo's own copy of the confirmation recorder, and allows a repo test file to run when the disk is read-only to it. It still denies everything it denies today, including any shell write to a real confirmation record, run file, lane binding or installed recorder hook." | The guard code for tests could be made to fail open, and the box let a test reach outside sockets. The guard now allows only the move. Plan decision D1 goes back to the user. |
| 12-15-26 | S5 changed after the live probe in 1.1. Old value: "Item 3. A registered Antigravity worker keeps its role inside its lane folder: a shell write from the lane into the parent's product files is denied before it runs, and its own lane writes still work." | Antigravity no longer sends a folder with each command; the model writes `cd <folder> && ...` instead. |
| 12-15-26 | S19 changed after plan review round 3. Old value of its last sentence: "The blocked repo tests run only through `tests/run-isolated.sh`, where a test can change nothing outside its box and can reach no outside socket, network or process." | The box let through files and sockets the caller had left open, and nothing fixed the runner's version. Both are now covered. |
| 12-15-26 | S13 changed after a further round on 2.1. Old value: "Item 11. `branch-squash-guard.sh` denies a force push, and a direct push to the base, `main` or `dev`, whichever git global options come before `push`. Feature-branch pushes written the same ways stay allowed. Proven with a Claude payload and an Antigravity payload." | A push inside a subshell, substitution, wrapper or `bash -c` also slipped past. |
| 12-15-26 | Plan review round 4: smaller findings folded into the plan, and D1 recorded as answered. | Passed with 0 blocking. No spec row changed. |
| 12-16-26 | S18 changed. Old value: "All of this lands on branch `feature/antigravity-port` in PR #9, with no new PR." | PR #9 was merged early by accident. The user approved a new draft PR, #16. |
| 12-16-26 | S8 changed. Old value of the changed words: "from this branch before merge". | It now names the merge that counts, PR #16. |
| 12-16-26 | S19 changed after the second cold review of 1.2. Old value of its last sentence: "Its own test shows that a test inside cannot write the checkout, the shared `.git`, or a file or socket the caller left open, and can reach no outside socket, network or process." | The review failed both the guard and the runner. It got out through open file 255, the kernel keyring and a named pipe. |
| 12-16-26 | S18 changed after plan review round 5. Old value of its last sentence, now removed: "Neither install is synced from `main` until PR #16 has merged." | The user did not ask for this rule. It is the plan's own safety decision, and it stays in the plan. |
| 12-16-26 | S19 changed after plan review round 5. Old value of its last sentence: "It also cannot read or add keys in the caller's kernel keyring, or the user is told that it can before approving the runner." | A new session keyring would have left the user keyring open. The runner now blocks the key calls themselves. |
| 12-16-26 | Third cold review of 1.2: the guard passed, the runner failed. The user was offered "One last fix": close both leaks, then one short check of just those fixes, and if that finds another serious hole, the box is dropped instead of tried again. The other two options were to drop the box and run the 13 tests themselves, or to drop the box and the tests. | The user picked "One last fix (Recommended)". |
| 12-16-26 | S19 changed after the third cold review. Old value, part one: "allows a plain `git mv` of the repo's own copy of the confirmation recorder". Old value of its last sentence: "It also cannot read, add or change any key in the caller's user or session keyring, because the runner blocks the kernel's key calls and refuses to start if that block cannot be set up." | A test could read the caller's environment, and could use a stored key through an `AF_ALG` socket. The row now also says what the box is for. |
| 12-16-26 | S8 dropped: the user said on 12-16-26 to get the PR ready to be merged while the live build (7.3) was still waiting for them. The orchestrator read that as going ahead without it. The one session started was closed 24 seconds after it received the prompt, before the agent did anything, so no stage of a full build was tested. | dropped |
| 12-16-26 | Record pass (8.1): docs, known issues and changelog written; syllabus ticked, 7.3 dropped. Specs met from exit reports, progress log and live checks 7.2. S10 and S17 left open. | S1-S7, S9, S11-S16, S18, S19 met; S8 stays dropped; S10 and S17 open |
| 12-16-26 | Record pass follow-up: orchestrator's git grep at dea3be3 for the five old hook paths hits only MOVE_FROM and guard tests that use the old path as input (control at 5b783ea hits docs and four tests); settings.json diff 5b783ea..HEAD empty, 7.1 rehearsal, 47 of 47 test files. S5 live evidence: worker.out case B, the cd <lane> write to the parent, refused. | S10 and S17 met |
