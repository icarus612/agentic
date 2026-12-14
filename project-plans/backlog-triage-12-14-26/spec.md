# Spec: backlog-triage — one agentic run for every YES item of the 12-13-26 backlog triage

### Ask of record

Copied verbatim on 12-14-26 from the "Ask of record (verbatim)" and "Appended 12-14-26" sections of the run's ask file, `/home/icarus64/.cache/dae/asks/backlog-triage-12-13-26.md`. Each entry keeps the date it was given. The ask file's per-item decision table (items 0-26) is the user's wizard decisions and is cited by the plan; its "Handoff from another session" section is not the user's words except where the 12-14-26 allow-rules entry adopts it.

**12-13-26** — "go over a list of known issues and requests made that are not completed and lets go over them and create a plan for the ones i deem necicary"

**12-13-26 — appended** — "sorry there should have been several new bugs and requests added. can you make sure to grab those too? also what repos use fancy rules to avoid PR's to dev/main? lets remove those rules on those repos and any skills/hooks/rules associated with those oddballs it should just be agentic and daedalus-mono?"

**12-13-26 — appended** — "why does push policy have them as per repo? is there not a way to bypass it in push policy based on what the claude var is set to?"

**12-13-26 — appended** — "I want to go through each of the items in a wizard and give them each a yes or no individually."

**12-13-26 — item 0 answer** — "yes but there should be a no push to main or dev directly skill. all things should go through bug/feature style prs"

**12-13-26 — item 7 answers** — "only public/dev daedalus branches can have protect on so that doesnt work for some of these projects." / "yes but do auto delete for dev daedalus repos (and have there be some sort of has_auto_delete var so asking only happens when auto_delete cant be set."

**12-13-26 — item 8 answer** — "yes but make it a clear warning with yellow text and big title text"

**12-13-26 — item 23 answer** — "double check they are actually fixed then yes remove"

**12-13-26 — run A landing** — "PR into main (Recommended)" (run A lands as a PR into agentic main, push-main waived for that run)

**12-14-26 — grouping** — "One big agentic run" (A+B+C in one agentic plan and PR into main; D daedalus-mono, E mythic-made, F pixel-art-builder stay separate later runs).

**12-14-26 — allow rules** — "Does agentic have any agent specific rules? And if these are saved globally then i probably want them in agentic" — decision: copy ALL the handoff allow rules (godot4 included) into agentic `agent-specific/claude/settings.json` (source of the global ~/.claude/settings.json).

**12-14-26 — appended, plan gate round 3 decisions (wizard)** — Guard-hook edits: "Authorize all". DP-1: "Rule + hook block (Recommended)". DP-4: "Move to ask". DP-6: "Also colour in terminal". DP-11: "Keep it". DP-2, DP-3, DP-5, DP-7, DP-8, DP-9, DP-10: "Accept defaults".

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | Item 0. `push-policy` names the branch resolved through the `CLAUDE_BASE_BRANCH` chain as the integration branch and PR target. It no longer states that `dev` is the universal integration branch. The dev-to-main merge-commit clause applies only to a repo where the resolved base is not `main` and a separate `main` exists. It states that nothing is pushed directly to `main`, `dev` or the resolved base: all work lands through a feature/bug/hotfix/docs/sync branch PR. | `open` |
| S2 | Item 0. `branch-squash-guard.sh` denies a `git push` whose destination is the resolved base branch, `main` or `dev`, in a repo with a `dev` branch and in one without, and allows a push of any other branch. `worktree-reminder.sh` names the resolved base branch, not a hard-coded `dev`. | `open` |
| S3 | Item 0. The `push-main` skill (`.claude/skills/push-main/`, also reached through the `.agents` symlink) and `tests/push-main-plan-lifecycle.test.sh` are deleted. `.claude/rules/source-push-sync.md` says agentic lands by PR into `main` through `push-pr`, and that after the merge `sync-install.sh <range>` runs from the main checkout. No file outside `project-plans/` and `docs/changelog` tells an agent to push agentic's `main` directly or says agentic uses no PRs. | `open` |
| S4 | Item 1. `confirm-record.sh` writes a record for a main-session `AskUserQuestion` payload whose `tool_input` carries an `answers` key, as long as the other existing conditions hold. `confirm-check.sh` refuses a record whose `tool_use_id`, in the real session transcript, belongs to a `tool_use` whose original model input already carried `answers` (a model-filled answer). | `open` |
| S5 | Item 3. Every value-taking flag of `plan-lifecycle.sh` and `workflow-setup.sh`, given as the last token with no value, exits non-zero with a usage error instead of looping. A test bounds each case with `timeout`. | `open` |
| S6 | Item 4. Without `--parent`, `workflow-setup.sh` fetches `origin/<base>` and cuts the new branch from `origin/<base>`. The local `<base>` ref is not moved. With no `origin` remote, or when the fetch fails, it prints a warning and cuts from the best ref it has: `origin/<base>` if present, else local `<base>`. | `open` |
| S7 | Item 5. `workflow-setup.sh --parent <type>/<name>` without `--type` names the child `<type>/<child-name>`, taking the type from the parent branch. An explicit `--type` that differs from the parent's type is a usage error. | `open` |
| S8 | Item 6. `plan-format` defines an optional `## Post-landing checks` section that sits outside the syllabus and the Specs table. The planner guidance puts any check that can only pass after landing and install there, never in a syllabus subphase. `cleanup-merged` lists the merged plan's post-landing checks to the user after a confirmed merge. | `open` |
| S9 | Item 7. `cleanup-merged` never runs a remote branch delete itself. When `CLAUDE_GH_AUTO_DELETE` resolves true for the repo, it checks with `git ls-remote` that the remote branch is gone and asks nothing. Otherwise it hands the delete back to the main session, which asks the user through `AskUserQuestion` before running it. | `open` |
| S10 | Item 8. The planner puts a guard-hook authorization warning before the syllabus of any plan whose subphase file scope includes a hook script. The warning is a big heading plus a yellow GitHub-style `> [!WARNING]` alert listing those subphases. `validate-plan.sh` fails such a plan when the warning is missing or names a subphase that does not exist. The dae plan gate shows the warning first and asks for authorization of those edits as its own question before `approve`. When that tagged gate question is asked, a `PreToolUse` hook on `AskUserQuestion` (`plan-gate-warning.sh`) prints a yellow ANSI terminal warning as a hook `systemMessage` naming those subphases, and never blocks. | `open` |
| S11 | Item 9. `push-pr` consumes the `open-draft` confirmation only after the push and `gh pr create --draft` succeed, and the `finalize` confirmation only after `gh pr ready` succeeds. `builder.md` tells builders to prove a red run with a temporary WIP commit and never with a bare `git stash`. | `open` |
| S12 | Item 10. `plan-lifecycle.sh promote`, `archive` and `supersede` accept `--commit`, which commits exactly the paths that subcommand moved or removed, in the same call. The dae promote steps (`build.md`, `live.md`, `diagnose.md`) and `push-pr` finalize's archive step use it. `supersede` of a proposal also removes its known record siblings (`.plan-review.md`, `.story.md`). | `open` |
| S13 | Item 11. `lane-artifact-shell-guard.sh` allows `2>&1`, `>&2`, `1>&2` and a redirect whose `$VAR` target does not name a lane artifact or a progress log under `.artifacts/`. It still denies a redirect onto a lane artifact or `.artifacts/progress-log.md`, literal or through a `$VAR` path that ends in one. | `open` |
| S14 | Item 12. `pr-ready-hygiene-guard.sh` exits 0 without parsing for a command that has no `gh` (or `$VAR`/backtick in the `gh` position) followed by `pr` and `ready` as separate tokens, including commands and heredocs that only say "already" or "ready". Every currently blocked real flip is still scanned or blocked. | `open` |
| S15 | Item 14. `smart-test.sh` classifies an extensionless file by its shebang (python, node, bash/sh) and applies the same test requirement as the matching extension. | `open` |
| S16 | Items 14 and 15. When a Bash command runs a script file by path (`bash f`, `sh f`, `python3 f`, `node f`, `./f`) or feeds an interpreter a heredoc or a `-c`/`-e` one-liner, `pr-ready-hygiene-guard.sh` applies its flip detection to that script text, and `lane-artifact-shell-guard.sh` denies it when the text names `progress-log.md` or a lane artifact path. | `open` |
| S17 | Item 13. `validate-report.sh --kind exit` accepts a `## Files touched` section whose only bullet is `- none`. `verify-scope.sh` and `verify-run-scope.sh` read that report as claiming zero files. A missing section still fails. | `open` |
| S18 | Item 16. `smart-lint.sh` runs `shellcheck` on a written `*.sh` file at the severity set by `CLAUDE_HOOKS_SHELLCHECK_SEVERITY` (default `error`) when `shellcheck` is on the PATH, and when it is absent prints one install hint without failing. | `open` |
| S19 | Item 17. A check runs `install-caveman.sh` against a copy of the machine's real installed caveman state (no network) and observes that setup is reported as already done and `caveman setup` is not called. | `open` |
| S20 | Item 18. `workflow-dev-server.sh` handles quoted paths with spaces and `bash -c "…"` wrappers in pre-remove parsing, prints a message when the orphan sweep kills a server, does not write the `opened` marker for an opener that dies after the 0.2 s check, and has tests for the no-free-port and missing-`setsid` messages. `resolve-config.sh` decodes `\uXXXX` escapes in `env` values. | `open` |
| S21 | Item 18 F2. `agent-specific/antigravity/hooks.json` wires `workflow-dev-server.sh` through `agy-hook-adapter.sh` for `run_command`, and a test shows an adapted payload reaches the hook's command parsing. | `open` |
| S22 | Item 19. `scope-writes.sh`, `parent-tree-guard.sh` and `smart-test.sh` take the acting role from the hook payload's harness-supplied `agent_type`. No hook reads `.artifacts/dae-role`; `workflow-setup.sh` has no `--set-role` and seeds no `dae-role`; no dae skill file tells the orchestrator to flip a role. The path rules per role do not change. | `open` |
| S23 | Item 19. Deleting a run's `.artifacts/progress-log.md` does not turn off `scope-writes.sh` or `parent-tree-guard.sh` inside that run's parent or lane worktree, and an ordinary linked worktree that is not a dae run still gets no opinion. | `open` |
| S24 | Item 20. `--worktree none` is gone from the dae skill files, the hooks and the tests. Neither `resolve_role` copy accepts a main-checkout `builder`. The `ship: chat` scratch-dir behavior and its tests are unchanged. | `open` |
| S25 | Items 19, 20, 21 and 24. `agent-identity-write-scope-09-26-26`, `none-mode-parent-08-28-26` and `deep-analysis-skill-08-18-26` (with its `.plan-review.md`) are removed with `plan-lifecycle.sh supersede --by` this plan. Afterwards `proposals/` holds no plan without a spec sibling. | `open` |
| S26 | Item 22. The parked `pixel-art-review` run's progress-log Ask of record and its untracked proposal are copied verbatim into a pixel-art-builder follow-up ask file under `~/.cache/dae/asks/` before its worktree is removed. The worktree and the `feature/pixel-art-review` branch are then removed. | `open` |
| S27 | Item 23. Each of the five "fixed, awaiting removal" entries in `docs/known-issues.md` is checked against code and its test, and removed only if the check passes. An entry that fails the check stays, with its status updated to say what is still open. | `open` |
| S28 | Item 25. Before a lane's child worktree is removed, the orchestrator stops that lane's builder by its bound agent id. `scope-writes.sh` denies a Write-family call by a `builder`, `coder` or `contract-tester` whose target is not inside a lane worktree. | `open` |
| S29 | Item 26. Every guard registered under `PreToolUse` runs through a wrapper that stamps when it starts and when it finishes, keyed by tool-use id. An audit run after the tool call reports to the user any guard that started and did not finish for that call. | `open` |
| S30 | Handoff item 1. `builder.md`, `coder.md` and `contract-tester.md` require: the Bash tool's `timeout` parameter instead of a `timeout N` prefix, no `cd` chains (absolute paths or `git -C`), the Monitor tool instead of sleep or until loops, no variable-assignment preambles, Write/Edit instead of `cat >`, and a scratch-file script instead of `python3 - <<EOF`. `builder.md` gives every packet a disjoint file set and keeps shared files in a single packet. | `open` |
| S31 | 12-14-26 allow rules. `agent-specific/claude/settings.json` `permissions.allow` contains the ten handoff entries verbatim: the two `godot4` entries, the `GODOT_BIN=godot4 libs/scripts/run_tests.sh` entry, `python3 -m pytest`, and the six `~/.claude/hooks/` script entries. | `open` |
| S33 | Item 18. When the installed Claude Code has a `PostToolUseFailure` hook event, `workflow-dev-server.sh` runs its registry sweep on it for Bash, so a failing Bash call no longer waits for the next successful one. | `open` |
| S32 | The run's docs are current: `docs/known-issues.md` drops or updates the entry for every item this run fixes, and `docs/changelog` has one dated section for the run. The full `tests/*.test.sh` suite passes, and `check-diff-hygiene.sh` passes on the branch diff. | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-14-26 | Plan gate round 1: S20 was mis-derived as one row holding a clause that depends on an unverified hook event (A3). The `PostToolUseFailure` clause moved to new row S33. Old S20 text: "... handles quoted paths with spaces and `bash -c "…"` wrappers in pre-remove parsing, runs its sweep on `PostToolUseFailure` as well, prints a message when the orphan sweep kills a server, ..." | S20 edited, S33 added, both `open` |
| 12-14-26 | Plan gate round 3: the user changed DP-6 ("Also colour in terminal"). S10 gained the terminal-colour clause. Old S10 ended: "... The dae plan gate shows the warning first and asks for authorization of those edits as its own question before `approve`." | S10 edited, `open` |
