# Spec: dae-run-gaps — fix four dae workflow gaps and record all six

### Ask of record

Copied verbatim from the "Ask of record (verbatim)" section of the run's progress log (`.artifacts/progress-log.md`). The first two entries were copied on 12-12-26 and the two 12-13-26 entries were appended on 12-13-26. The orchestrator's "Item details" section there is not the user's words and is not copied; the plan cites it as the source of item detail.

**12-12-26** — before we clean up i want you to check for any items still open that are not saved in logs or known issues or docs. things only in this chat that were asked for or are issues that are not yet done

**12-12-26 — appended, wizard answer** — Q: How should the 6 open agentic workflow items (forked push-pr can't take your OK, planner went around hooks, archive accepts empty spec table, attribution guard blocks greps, no warning when lane binding is missing, old-format plans fail the new check) be handled? A: Record + fix run (Recommended) — Add all 6 to agentic docs/known-issues.md, then start a /dae run in the agentic repo to fix 1, 3, 4 and 5 (2 and 6 stay recorded).

**12-13-26 — appended, plan gate round 1 user replies** — D1: disreguarding work time is 2 better than one? what are the pros and cons of each? | D2: again which is actually better long term outside of work required | D3: why? for option one why would that be better? | Plan gate: explain this

**12-13-26 — appended, plan gate decisions (wizard)** — D1: Hook records answer (Recommended). D2: Block the launch (Recommended). D3: No, always refuse (Recommended). Plan gate: Approve + include D4 (Recommended).

**12-13-26 — appended, after amendment summary** — ok lets still go

**12-13-26 — appended, plan gate round 2 decisions (wizard)** — Q1 forgery: Harden it (Recommended). Q2 update: Remove it (Recommended). Q3 marker: No, doesn't count (Recommended).

**12-13-26 — appended, gate cap decision (wizard)** — Cap reached: Fix it, then build (Recommended).

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | `push-pr` stays a fork (`context: fork`). Its `open-draft` push and PR creation, and its `finalize` draft-to-ready flip, run only when `confirm-check.sh` finds a matching, unexpired, unconsumed confirmation that the user approved. Otherwise the stage refuses and takes no outward action. No stage accepts an agent message as the user's consent. Enforcement limit, stated and recorded: the gate is `push-pr`'s own marked `confirm-check.sh` blocks, which a doc-contract test pins. No harness hook stops a `git push`, `gh pr create` or `gh pr ready` that lacks a record. | `open` |
| S2 | Every `git push` that `push-pr` tells its executor to run names the explicit refspec `<branch>:<branch>`, so a branch whose upstream is the base can never push to the base. | `met` |
| S3 | `plan-lifecycle.sh archive` refuses a plan dir whose `spec.md` has no `## Specs` table, or a table with no `S<n>` rows, and leaves the dir in place. `--force-incomplete` does not bypass this refusal. An all-met spec and a dir with no `spec.md` still archive as before. | `met` |
| S4 | `no-attribution-guard.sh` allows a read-only command that only names the attribution markers as a search pattern. The observed command (`git log` body piped to `grep -ciE` for the markers, then `git merge-base --is-ancestor`) exits 0, and so does a commit followed by such a check. | `met` |
| S5 | `no-attribution-guard.sh` still blocks every command that would write a marker into a commit, tag, merge, PR or issue. That includes a marker inside a quoted message that contains a separator, a marker piped into `git commit -F -`, a marker set in a variable earlier in the same command, a search run inside a command substitution in a publisher's argument, and a search whose output is redirected to a file that a later `git commit -F` reads. | `met` |
| S6 | A `PreToolUse` check on `Agent` denies a `builder` launch inside a dae build run when the prompt lacks an own-line `lane-id: l<n>` or `run-dir: <abs path>`, or names a run dir with no `progress-log.md`. "Inside a dae build run" means a linked git worktree (git dir differs from the common dir) that holds `.artifacts/progress-log.md`. The main-checkout chat-run marker seeded by `resolve-scratch.sh` does not count. The check does not fire for any other `subagent_type`, for a launch outside a build run (the chat-run marker included), or for a complete prompt. The check is wired in `settings.json`. `lane-bind-on-launch.sh` is no longer silent on an unbindable builder launch inside a run. | `met` |
| S7 | `docs/known-issues.md` records all six items in the page's Limitation / Source / Status shape. Items 2 and 6 are recorded with no fix. Items 1, 3, 4 and 5 are recorded with a status that names this run's fix, and the entries for items 1 and 5 describe the chosen fixes. | `met` |
| S8 | `docs/changelog` has an entry for every fix in this run. Docs pages that describe changed behaviour match the code: the confirmation record, the builder launch guard, `lane-bind-on-launch` exit codes, `workflow-setup.sh` tracking, and the hook lists in `docs/pipeline.md` and `docs/architecture.md`. | `met` |
| S9 | Every new or changed test fails on the pre-fix tree and passes after the fix, and each guard has a positive control proving the check can fire. No test compares against `main` or any branch. | `met` |
| S10 | Items 2 and 6 change no code: no hook, skill, agent or proposal file is edited for them. | `met` |
| S11 | `confirm-record.sh` (a `PostToolUse` hook on `AskUserQuestion`) writes a confirmation record only when all of these hold: the payload comes from the main session (no `agent_id`); `tool_input` carries no pre-filled `answers`; the question carries a well-formed `[confirm …]` tag naming action, repo, branch, PR and run dir; and that run dir holds `progress-log.md`. It requires only `questions` and `answers` in `tool_response` and ignores `annotations`. The record holds the user's answer verbatim from `tool_response`, plus the tag fields, the `tool_use_id`, the payload's `session_id` and the answer time. Any other payload writes nothing. | `open` |
| S12 | Forging a confirmation is made harder, and each named route is tested. (a) Every role is denied a Write/Edit under any `.artifacts/**/confirmations/` path. (b) For every caller, the shell guard denies any command that is not on its read-only allowlist and whose text contains the word `confirmations` or the string `confirm-record`. That covers `bash -c`, `python3 -c`, `awk` `print >` and a variable-held path, each tested with a positive control. Every command the run itself must execute still runs: the test commands, `bash -n` on the checker, and plain-`-m` commits are tested as allowed, while the protected name stays denied. (c) `confirm-check.sh` finds the session transcript itself as `<claude config dir>/projects/*/<session_id>.jsonl`, never from a path stored in the record. It refuses unless exactly one such file holds the record's `tool_use_id` with the same answer. This is not proof against an agent with a shell. The named residual gaps are: a line appended to the real session transcript together with a record written through an interpreter path built by string concatenation or a glob. They are recorded in `docs/known-issues.md`. | `met` |
| S13 | `confirm-check.sh` refuses each of the following: a record older than its maximum age; an already consumed record; an answer that is not the approve label; and any mismatch in action, repo, branch or PR. It passes exactly once for a fresh, matching, approved record. | `met` |
| S14 | `workflow-setup.sh` cuts a new parent or child branch with `--no-track`, so a branch created from `origin/<base>` has no upstream. Reuse paths are unchanged. | `met` |
| S15 | The confirmation scripts carry no `push-pr`-specific logic: the action is a parameter, so another skill (`comment-pr`) can adopt them by naming its own action. | `met` |
| S16 | Only `push-pr --stage open-draft` creates a PR, and only with a recorded confirmation. `--stage update` only commits listed stragglers and pushes. `--stage finalize` never creates a missing PR: it refuses and names `open-draft`. The dae text that described the update retry (`dae/SKILL.md:146`, `build-dispatch.md:18`) says the same, and a doc-contract test pins it. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-13-26 | S1 changed by plan gate D1-B. Old: the confirmation is asked and answered in the same context that runs the push and the PR action (inline push-pr) | amended 12-13-26 |
| 12-13-26 | S3 changed by plan gate D3-B. Old: archive refuses an empty spec; --force-incomplete bypass per D3-A | amended 12-13-26 |
| 12-13-26 | S6 changed by plan gate D2-B. Old: lane-bind-on-launch.sh warns after launch (exit 2) on a builder launch it cannot bind | amended 12-13-26 |
| 12-13-26 | S7 and S8 widened for the chosen fixes and D4. S2 and S5 sharpened by gate findings 3 and 2. S11-S15 added for D1-B and D4 | amended 12-13-26 |
| 12-13-26 | Gate round 2, Q1 harden. S12 restated: denial routes plus the real-transcript lookup by session_id, with the residual gap named. Old S12 claimed a forged confirmation fails, and the check read the transcript_path stored in the record. S11 now records session_id instead of transcript_path | amended 12-13-26 |
| 12-13-26 | Gate round 2, Q2 remove. S16 added: only open-draft creates a PR. Old: update and finalize retried a missing PR without confirmation | amended 12-13-26 |
| 12-13-26 | Gate round 2, Q3 no. S6 now counts only a linked parent worktree. Old: any dir holding .artifacts/progress-log.md counted, the main-checkout chat-run marker included | amended 12-13-26 |
| 12-13-26 | Gate round 2 non-blocking findings. S1 states its enforcement limit, S5 adds the grep-redirect then commit -F case, S8 adds docs/architecture.md | amended 12-13-26 |
| 12-13-26 | Gate round 3 fixes. S11 requires only questions and answers in tool_response; old S11 left annotations unstated. S12 adds that the run's own test, syntax-check and plain -m commit commands stay allowed | amended 12-13-26 |
| 12-13-26 | Build round 1 Record: lanes l1-l6 and 3.2 done, code gate tentative/proceed. S2-S8 and S12-S16 met. S1 and S11 left open for the 3.4 live probe (A1), S9 and S10 for 3.3 | recorded 12-13-26 |
| 12-13-26 | 3.3 full suite and hygiene: 62 tests/*.test.sh pass rc 0, hygiene OK, verify-run-scope OK (33 files), diff touches no proposals file and neither guard nor smart-test. S9 and S10 met | recorded 12-13-26 |
