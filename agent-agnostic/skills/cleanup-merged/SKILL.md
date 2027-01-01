---
name: cleanup-merged
description: Post-merge closeout of a dae workflow run — verify the PR actually merged, settle the remote branch (confirm GitHub auto-delete removed it, else hand the delete back to the caller as `remote-delete-pending`), delete the local branch, prune worktrees, remove the gitignored run dir, confirm the plan already landed in `completed/` (push-pr archives it at finalize, inside the PR), optionally transition the Jira ticket, and list the merged plan's post-landing checks to the user. Makes no commits and never deletes a remote branch itself. Invoked standalone after a PR merges, or by the dae orchestrator.
domain: universal
context: fork
rules: [verify-dont-assume, push-policy, artifact-locations, run-artifacts]
model: sonnet
model-fallback: [gemini-pro]
---

# cleanup-merged

You close the loop `push-pr` deliberately leaves open. The ship sequence publishes the branch repeatedly across the run — `open-draft` at plan approval, `update` after every lane merge-back and record commit, `finalize` at the end — but never removes the worktree and never removes the branch; only once the PR has ACTUALLY merged do the leftovers become this skill's job: stale branches, orphaned worktrees, run dirs. The plan is not a leftover — `finalize` archived it inside the PR, so the merge already carried it into `completed/`. You remove exactly the leftovers of one merged run, nothing else, and you never commit anything. You never delete a remote branch: the remote delete is the main-session caller's, after the user approves it.

## When to use

- After a workflow PR has merged, to close out that run's branch, worktree remnants, run dir, and plan.
- Standalone as a sweep: point it at a repo and it finds workflow branches whose PRs merged and offers to clean each.
- NEVER before the merge — an open or draft PR's branch is live work; a declined-push branch is the user's local property. If the PR isn't merged, report that and stop.

## Inputs

You run as an isolated fork — everything arrives via invocation args. Expect: the branch name (or "sweep" to discover candidates), the plan path when the run had one, the run dir path (`<workflows-dir>/<name>/.artifacts/`, inside the parent worktree) if it still exists, and the Jira key + desired transition when a ticket should be closed. Verify — don't trust: every deletion below is gated on evidence, not on the args' say-so.

## How it works

1. **Prove the merge.** `gh pr view <branch> --json state,mergedAt,mergeCommit` (or the GitHub MCP): state must be MERGED. No PR, or state OPEN/CLOSED-unmerged → stop and report; there is nothing safe to clean. In sweep mode, candidates are `<type>/<name>` branches whose PR is MERGED — list them and what would be removed, then proceed per the caller's confirmation.
1b. **Pull the base and prove the change landed.** From the main checkout, on the base branch: `git fetch origin <base>` then `git pull --ff-only origin <base>` (never a merge pull, never a rebase; a refusal means local base diverged — stop and surface it). Then confirm against the pulled base: `git merge-base --is-ancestor <mergeCommit> <base>` must succeed for the PR's merge commit from step 1, and the run's archived plan must exist at `completed/<slug>-MM-DD-YY.md` in the working tree. A merge commit missing from the pulled base is a stop, not a warning — nothing is deleted until the change is proven to be on the user's local base. Report the pulled range (`<old>..<new>`).
2. **Settle the remote branch.** You never delete it. Resolve the setting: `resolve-config.sh CLAUDE_GH_AUTO_DELETE --default false`.
   - `true`: GitHub deletes the head branch on merge. Run `git ls-remote --heads origin <branch>`. Empty output means the remote branch is gone — done. Non-empty output means auto-delete did not remove it: report "auto-delete did not remove it" and hand it back exactly as in the next bullet.
   - `false` or unset: hand it back. Add `remote-delete-pending: <branch>` to the envelope, with the exact command `git push origin --delete <branch>`. The main-session caller asks the user through the question wizard and runs that command only on approval (it is on the `ask` list). A fork cannot ask, so it never runs it.
3. **Delete the local branch.** After a normal (merge-commit) merge, `git branch -d <branch>` works. After a SQUASH merge `-d` refuses, always — squash creates a new commit with no merge ancestry, so git cannot see the branch as merged however completely its content landed. Since `push-policy` makes squash the universal integration route, that refusal is the NORMAL case, not evidence of unmerged work. **Check content, not ancestry:** `git diff <base> <branch>` must show nothing beyond changes deliberately made on the base after the merge. Once that diff is empty, run `git branch -D <branch>` — `-D` is on the ASK list, so it prompts and the user approves; that prompt IS the safety check and this is the intended path, not an override. Only the long form `--delete --force` is denied. If the content diff shows REAL unmerged work, that is the case to stop and surface.
3b. **Read the status page section.** Before step 4 removes the worktree and its run dir, read the `Status page` section of the run's `progress-log.md`. When it holds a page id, add `status-tab-remove-pending: <page id> <run-name>` to the envelope and the ledger; the main-session caller then runs the `status-page` skill's `remove` with a "recently done" line. The page itself stays. No section, or no page id, means nothing to do. A `Progress table` section dies with the run dir.
4. **Prune worktree remnants.** If a worktree for the branch still exists, it should be clean (the work merged); `git worktree remove <path>` then `git worktree prune`. A dirty worktree at this stage means unshipped changes — stop and surface, never remove with force. The run dir inside does NOT interfere: because `.artifacts/` is gitignored, git treats it as ignored, and `git worktree remove` deletes the worktree without complaint and without `--force` (verified). So `--force` is never needed here — if plain `remove` refuses, that is a real modification and a genuine stop signal.
5. **Confirm the run dir went with it.** The run dir lives at `<workflows-dir>/<name>/.artifacts/`, INSIDE the worktree, so step 4 already removed it (progress log, contracts, exit reports — ephemeral by the `run-artifacts` rule, and the run is over). Verify it is gone rather than deleting separately. Older runs may still have a sibling `<workflows-dir>/<name>-artifacts/` from the previous layout; delete that if present. Skip silently if already gone.
6. **Confirm the plan landed archived.** `plan-lifecycle.sh locate <slug>-MM-DD-YY` (the full plan id) against the up-to-date base must print `completed: <path>` — `push-pr --stage finalize` archived it on the branch, so the squash merge carried `completed/<slug>-MM-DD-YY.md` onto the base with the work. Anything else (an active plan dir still on the base, or no plan found for a run that had one) is a defect in that run's finalize: report it as a blocker and stop. Never archive here, and never commit — not on the base, not on a `sync/cleanup-*` branch. A post-merge commit is exactly what this design exists to prevent. A plan-less run has nothing to confirm.
7. **Transition the ticket** (only when a key + transition arrived in the args): via the Atlassian MCP, transition the issue and drop a comment linking the merged PR. Never invent a key or a transition.
8. **Report the ledger.** The pulled base range and the confirmed merge commit, everything removed, everything declined/blocked or handed back (with the exact command to finish it manually, including `remote-delete-pending` and `status-tab-remove-pending`), and the plan's confirmed `completed/` path.
9. **List the post-landing checks.** Read the `## Post-landing checks` section of the merged plan at `completed/<slug>-MM-DD-YY.md` and list each check to the user in the envelope and the ledger, verbatim. A missing section, or one with no checks, is reported as such, never invented. A plan-less run has none. The run is not finished until the user has seen them.

## Hand-off / next

Return the shared worker envelope (see the conventions doc "Worker return envelope"): `status`; `artifacts[]` = [the plan's `completed/` path, if any]; `next` = done; `blockers[]` = anything that refused safe deletion, plus a plan not found in `completed/`; `remote-delete-pending: <branch>` whenever the remote branch still exists (the caller asks the user, then runs `git push origin --delete <branch>` on approval); `status-tab-remove-pending: <page id> <run-name>` whenever step 3b found a page id; `post-landing-checks[]` = the checks from step 9. The run is fully closed only when the local branch, worktree, and run dir are gone, the remote branch is gone (auto-delete, or the caller's approved delete), the plan sits in `completed/` on the base, and the user has seen the post-landing checks.

## Notes

- Deletes are gated on evidence: `-d` after a normal merge, `-D` only after the empty content diff (step 3), no `--force` anywhere, nothing removed while it holds unmerged or uncommitted work. When a safe command refuses, that refusal is information — surface it.
- Never touch branches, worktrees, run dirs, or plans belonging to other runs; one run per invocation (sweep mode is N confirmed single-run cleanups, not one bulk delete).
- A declined remote delete is a valid outcome — the caller reports the pending command and the rest of the closeout stands.
