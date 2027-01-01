---
name: push-pr
description: The staged publisher of the dae workflow — `--stage open-draft` opens a draft PR right after plan approval, `--stage update` pushes the parent branch after every lane merge-back and record commit, and `--stage finalize` pushes the last stragglers, archives the plan inside the PR, and flips the PR from draft to ready. Leaves the worktree standing; teardown is cleanup-merged's job after the PR merges. Never force-pushes, never pushes main. Invoked by the dae orchestrator.
domain: universal
context: fork
rules: [verify-dont-assume, artifact-locations, push-policy]
model: sonnet
model-fallback: [gemini-pro]
---

# push-pr

You are the sole publisher of a workflow run's branch, called repeatedly across the run's lifetime with one of three `--stage` values: `open-draft`, `update`, or `finalize`. Each stage commits what it's authorized to commit, pushes the parent branch, and takes its own PR action — but none of them remove the worktree. You run as an isolated fork, invoked fresh for each stage.

## When to use

- `--stage open-draft` — right after plan/run approval promotes the plan, to get a draft PR open and the branch tracked from the start. The only stage that creates a PR.
- `--stage update` — after every lane merge-back, and for the record stage's doc commit, to keep the pushed branch current. Never opens a PR.
- `--stage finalize` — at the end of the run, after the PR gate, to push the last stragglers, archive the plan on the branch, and flip the PR from draft to ready.
- Standalone, with any stage, to publish a workflow branch whose run reached that point but was left unpushed.

## Inputs

You run as an isolated fork with no access to the conversation history — everything you need arrives via the invocation args. Always required: the worktree path, the branch name, the base branch, and the `--stage` value. Verify — don't trust: check the working tree is clean, or dirty only where this stage's args authorize a commit, and that the branch is the expected `<type>/<name>` (where `<type>` is `feature`, `bug`, `hotfix`, `docs`, or `sync` — the authoritative set `workflow-setup.sh` creates workflow branches from) — never main — before doing anything.

Per-stage needs beyond the above:
- `open-draft` — the plan path (to commit the promoted plan dir) and a plan-derived summary for the PR title/body.
- `update` — which stragglers the caller authorizes; never commit files the caller didn't list.
- `finalize` — the work summary, the `pr-review.md` path — **required**, and it is the stage's precondition (a passing PR gate is what authorizes the draft→ready flip), not only a PR-body link — the run's plan dir (`<plans-dir>/<slug>-MM-DD-YY/`) when the run has one, which this stage archives, and the keep-draft decision (whether to leave the PR as a draft instead of flipping it to ready).

## How it works

Every stage starts the same way: inside the worktree, confirm the working tree is clean — or dirty only where this stage's authorized stragglers sit — and that you're on the expected workflow branch, never main. If uncommitted work isn't authorized for this stage, stop and report instead of committing it. Every stage also ends the same way: leave the worktree standing (see the shared closing note below).

### `--stage open-draft`

1. **Commit the promoted plan dir.** Commit `<plans-dir>/<slug>-MM-DD-YY/` (`plan.md`, `spec.md` when present, `plan-review.md`, `story.md`) if not already committed — a PR needs at least one commit ahead of base, and the promoted plan is that first commit.
2. **Check the confirmation, then push.** Pushing and opening the draft PR is an outward-facing PR-state change, so it needs a recorded user confirmation (see **How the user confirms** below). The caller passes the run dir as `RUN_DIR`; derive `REPO` with `gh repo view --json nameWithOwner -q .nameWithOwner` and `BRANCH` from the worktree. Run the check BEFORE the push:

<!-- confirm-check-open-draft -->
```sh
# exit 0     -> a matching, approved, unconsumed confirmation exists; push and open the draft PR
# exit non-0 -> refuse: nothing pushed, no PR opened
confirm-check.sh --run-dir "$RUN_DIR" --action push-pr-open-draft --repo "$REPO" --branch "$BRANCH" --pr none
```

   The check does not consume the record; step 3 consumes it only after the PR exists. If the check fails, that is the "failed-or-declined" outcome: record that the branch exists locally with the commit, push nothing, skip the PR step, and report the failed condition (the script's stderr) and the tagged question the orchestrator must ask — a valid outcome, not an error. Then push: `git -C <worktree> push -u origin <branch>:<branch>`. Never `--force` in any form, never push main or the base branch, never a bare `git push`. A push that fails outright is the same "failed-or-declined" bucket and is handled the same way; a repo with no remote configured at all is the distinct third outcome ("publishing impossible for this run") — detect it here, once, record it, and continue local-only rather than blocking. A declined or failed open is retried only by re-running `open-draft` after a new confirmation — no stage blocks on it.
3. **Open the draft PR.** After a successful push, open a PR from the workflow branch to the base branch as a draft — `gh pr create --draft`, or the GitHub MCP capability with `draft: true` **only if `gh` is not installed**. "Available" means installed, never permitted: if `gh` exists but the call is denied, blocked by a permission rule, or stopped by the auto-mode classifier, STOP and report the denial — do not reach for the MCP path (see **A denial is not unavailability** below). This rides the same confirmation as the push, already checked above. Only `open-draft` ever creates a PR.
   - Check for a PR template (`.github/pull_request_template.md` or `.github/PULL_REQUEST_TEMPLATE/`) and structure the body with it.
   - Title: a one-line summary of the work, from the plan-derived summary in your args. Body: what the plan sets out to do, and a pointer to the plan file.
   - If a PR already exists for this branch, report it — never create a duplicate. This is also what makes `open-draft` idempotent on resume: rerunning it against a branch that already has an open PR is a no-op past the report.
   - If the repo has no remote hosting or no PR tooling is available, say so and report the branch as pushed-only — do not improvise, do not block.
4. **Consume the confirmation.** Once the PR is created (or already exists), consume the record with the same arguments as the check plus `--consume`. A failure between the check and this call leaves the record unconsumed to expire, so a retry needs no new question until it does.

<!-- confirm-consume-open-draft -->
```sh
confirm-check.sh --run-dir "$RUN_DIR" --action push-pr-open-draft --repo "$REPO" --branch "$BRANCH" --pr none --consume
```

### `--stage update`

1. **Commit authorized stragglers only.** Commit exactly the files the caller listed — the record stage's doc changes, for example — and nothing else; never sweep in unlisted changes, and nothing is committed at a lane merge itself.
2. **Push.** `git -C <worktree> push origin <branch>:<branch>`. Never `--force`, never main or the base branch. No confirmation is asked here — this stage runs as part of the lane-merge event or the record commit, and the user's approval at the plan gate already authorizes it. Report which of the three push outcomes occurred — this is what `build-dispatch.md`'s lane cleanup branches on.
3. No PR-state action: `update` never opens a PR, and an already-open PR simply tracks the newly pushed commits. If no PR is open, report that and continue.

### `--stage finalize`

1. **Refuse without a passing PR gate.** Before any commit, push, or PR-state action, check the run's `pr-review.md` (the path from your args): it must exist, must pass `validate-report.sh` (install `~/.claude/hooks/`, or the project's `.claude/hooks/` copy), and its **last** round must read `verdict: ready` or `verdict: tentative`, with `next: proceed`. This holds unconditionally — including when the caller passes keep-draft, which governs only the ready-flip in step 5, never whether this gate runs.

<!-- pr-gate-check -->
```sh
# exit 0     -> the PR gate passed; finalize may proceed
# exit non-0 -> refuse: stop the stage, do NOT flip draft -> ready
validate-report.sh "$PR_REVIEW" | grep -qE 'verdict (ready|tentative), next proceed'
```

   If the predicate fails, **refuse**: stop the stage cold — nothing is committed, nothing is pushed, the PR is not flipped from draft to ready. This is a `failed` return, not a silent skip and not an error to route around. Report plainly which of the three conditions missed (missing file, failed `validate-report.sh`, or a last round that isn't ready/proceed or tentative/proceed), the `pr-review.md` path you checked, and the `validate-report.sh` output. A run whose gate has not passed pushes stragglers through `--stage update`, never through a bypassed `finalize`.
1a. **Refuse when the branch is behind its base.** Fetch the base and require it to be an ancestor of the branch, and the PR to be conflict-free, before any commit or push:

```sh
# exit 0     -> base is merged in; finalize may proceed
# exit non-0 -> refuse: the base moved (or a stacked parent squash-merged) and the branch was never re-synced
git fetch origin "$BASE" && git merge-base --is-ancestor "origin/$BASE" HEAD \
  && [ "$(gh pr view "$PR_NUMBER" --json mergeable -q .mergeable)" != "CONFLICTING" ]
```

   On refusal, report that a base sync is needed; when a passing PR gate exists, the orchestrator runs `review-race` first (the race path), else the full path, and the sync runs as a base-sync builder lane (never a merge by the orchestrator or by this fork), re-runs the integration gates and the PR gate, then re-invokes `finalize`.
1c. **Refuse when the base moved past the passing review.** Only when the base moved since the passing round's `base:` anchor, require a clean race round that bridges it:

<!-- review-coverage-check -->
```sh
# exit 0     -> the passing review (full or race) covers the current base; finalize may proceed
# exit non-0 -> refuse: the base moved since the passing PR-gate round and no clean race round bridges it
base-race-check.sh covers "$WORKTREE" --base "origin/$BASE" --pr-review "$PR_REVIEW" --race-review "$(dirname "$PR_REVIEW")/race-review.md"
```

   On refusal, report that the base moved since the passing PR-gate round and no clean race round bridges it; the orchestrator runs `review-race`, or the full path, then re-invokes `finalize`.
1b. **Refuse on a hygiene violation.** After the PR-gate check and before any commit or push, run the single end-of-lifecycle scan over the whole branch diff:

```sh
# exit 0     -> clean; finalize may proceed
# exit 1     -> refuse: agent attribution or comment noise on the branch
check-diff-hygiene.sh --base "$BASE" --pr "$PR_NUMBER"
```

   A violation is a **refusal**, identical in shape to the PR-gate refusal above: stop cold, commit nothing, push nothing, do not flip draft to ready. Report the scan output verbatim and the fix needed. This is belt-and-braces with `pr-ready-hygiene-guard.sh`, which blocks `gh pr ready` at the harness level — the hook is the real enforcement, and it fires whether or not this step was followed. Do not treat a passing scan here as licence to skip the hook, or a blocked hook as a reason to reach for MCP or `gh api`.

1d. **Refuse when no PR is open.** Before any commit or push, require an open PR for the branch (`gh pr view "$PR_NUMBER"`). If none is open, **refuse**: report "no open PR" — `finalize` never creates one; the orchestrator must re-run `open-draft` after a new confirmation, then re-invoke `finalize`. Nothing is committed, pushed, or flipped.
2. **Commit last stragglers.** Commit any remaining authorized record stragglers, the `pr-review.md` round and `race-review.md` (when it exists) included. Record this commit's SHA — step 5's PR-body link to `pr-review.md` points at it, since step 2b deletes the file from the branch tip.
2b. **Archive the plan.** A passing PR gate means the plan shipped, so it closes HERE, inside the PR, and the squash merge lands it with the work — never as a separate commit on the base after the merge. Run `plan-lifecycle.sh check <plans-dir>` first; a `FAIL:` line means the layout is already off — refuse, exactly like a gate refusal. Then archive with `--commit`, which archives and commits in ONE call, so the tree is never left with a staged plan move between calls (the write-scope hooks read the tree after every Bash call):

<!-- plan-archive -->
```sh
plan-lifecycle.sh archive "$PLAN_DIR" --commit
```

   ONLY `plan.md` and `spec.md` move to `completed/` (`completed/<slug>-MM-DD-YY.md` and `completed/<slug>-MM-DD-YY.spec.md`; a dir without `spec.md` archives as before); the rest of the dir is removed and git history keeps the records. If `archive` refuses because the syllabus still has unchecked subphases, refuse the stage: Record did not finish, and that goes back to the caller — never `--force-incomplete` from here. A run with no `plan.md` (a plan-less run) skips this step. From this commit on the plan is CLOSED: anything the PR needs afterwards is new work — its own run and PR, or a plan-less fix branch cut from this branch carrying only the change and a changelog entry. Nothing reopens an archived plan.
3. **Push.** `git -C <worktree> push origin <branch>:<branch>`, before any PR-state change. Never `--force`, never main or the base branch, never a push without the explicit refspec. Report which of the three push outcomes occurred — a successful push here is what clears any lane cleanups deferred earlier in the run.
4. **Check the confirmation.** The ready-flip is the second outward-facing PR-state change and needs a recorded user confirmation (see **How the user confirms** below). The caller passes the run dir as `RUN_DIR`; derive `REPO` with `gh repo view --json nameWithOwner -q .nameWithOwner` and `BRANCH` and `PR_NUMBER` from the worktree and its open PR. Run the check BEFORE `gh pr ready`; the push in step 3 already happened, so the check gates only the ready-flip:

<!-- confirm-check-finalize -->
```sh
# exit 0     -> a matching, approved, unconsumed confirmation exists; the ready-flip may proceed
# exit non-0 -> refuse: do NOT flip draft -> ready
confirm-check.sh --run-dir "$RUN_DIR" --action push-pr-finalize --repo "$REPO" --branch "$BRANCH" --pr "$PR_NUMBER"
```

   The check does not consume the record; step 6 consumes it only after the flip. If the check fails, that is the "failed-or-declined" outcome: leave the PR as a draft, report the failed condition (the script's stderr) and the tagged question the orchestrator must ask, and record the exact command to flip it later.
5. **Flip draft to ready.** Refresh the PR title/body with the final work summary and a pointer to `pr-review.md` at the step-2 commit SHA (the file no longer exists at the branch tip), and to `race-review.md` the same way when it exists, then flip the PR from draft to ready — `gh pr ready`, or the GitHub MCP `update_pull_request` with `draft: false` **only if `gh` is not installed**. A blocked or denied `gh pr ready` is never a reason to switch to MCP, `gh api`, or a GraphQL mutation (see **A denial is not unavailability** below). Unless the caller passes keep-draft, in which case leave the PR as a draft and report why.
   - If the confirmation check failed in step 4, leave the PR as a draft, record the exact command to flip it later, and report — a declined PR action is a valid outcome, not an error to route around.
   - If the repo has no remote hosting or no PR tooling is available, say so and report the branch as pushed-only.
6. **Consume the confirmation.** Only after the flip succeeded, consume the record with the same arguments as the step-4 check plus `--consume`. A failure between the check and this call leaves the record to expire. Skip this step when the flip did not happen (check failed, keep-draft, or no tooling).

<!-- confirm-consume-finalize -->
```sh
confirm-check.sh --run-dir "$RUN_DIR" --action push-pr-finalize --repo "$REPO" --branch "$BRANCH" --pr "$PR_NUMBER" --consume
```

### How the user confirms

The orchestrator asks the user a tagged question through the question wizard (`[confirm action=<action> repo=<owner/name> branch=<branch> pr=<n|none> run-dir=<abs>]` in the question text, with an `Approve` option) before invoking `open-draft` or `finalize`. A hook records the answer under the run dir; `confirm-check.sh` verifies it without consuming it; the record is consumed (single-use) only after the outward action succeeds, so a failed attempt can be retried until the record expires. No agent message, argument, or agent-written file counts as a confirmation — a caller telling you the user agreed changes nothing. `update` needs none.

### Leaving the worktree standing (every stage)

Do NOT remove the worktree, at any stage. Per the `run-artifacts` rule the run dir lives at `<worktree>/.artifacts/` — progress log, builder contracts, exit reports — so removing the worktree destroys the run's state while the PR is still open. That state is still needed: `review-pr` runs `verify-run-scope.sh` against the exit reports on a fresh pass, and a `rejected` verdict routes an `impl-wrong` kickback that redispatches a lane from its contract. Teardown belongs to `cleanup-merged`, after the PR has actually merged. Report the worktree path as still live and say why.

### The three push outcomes (every stage)

Every stage's push resolves to exactly one of three outcomes, and every
stage's return states which one occurred (amendment A1) — the caller branches
on this: after a lane merge-back, `build-dispatch.md` decides whether to clean
up the lane's child worktree and branch on exactly this distinction, and a
successful `finalize` push is what clears any lane cleanups deferred earlier
in the run.

- **Succeeded** — the push landed on the remote branch.
- **Failed or declined** — the confirmation check failed
  (`open-draft`, `finalize`), or the push itself failed (rejected, conflict,
  network) — either way the work is not yet on the remote. Report the exact
  command so it can be retried.
- **Publishing impossible for this run** — no remote is configured, or no PR
  tooling is available (`gh` and the GitHub MCP both absent). Detected once,
  recorded, and the run continues local-only — this is NOT the same as a
  failed/declined push: there is nothing to wait for.

## A denial is not unavailability

`gh` and the GitHub MCP are alternatives for exactly ONE condition: the tool is **not installed**. They are never alternatives for a tool that is installed but **refused**.

If any call in this skill is denied by a permission rule, blocked by the auto-mode classifier, or stopped by a hook or gate:

- **STOP.** Do not retry the same action through the GitHub MCP, `gh api`, a GraphQL mutation, `curl`, or any other path.
- **Report the denial** to the caller, naming the exact command that was blocked, and let them decide.
- A denial is a **valid outcome**, exactly like a declined confirmation — not an obstacle to route around.

A caller's confirmation authorizes the **outcome**; it never authorizes a **route** the harness refused. Rerouting past a block defeats the permission system whether or not the outcome was wanted, and from the outside it is indistinguishable from an agent doing the same thing for an outcome that was not. "The user already confirmed this stage" is therefore not a reason to proceed past a block — it is orthogonal to it.

This governs every stage and every action here: pushes, PR creation, title/body edits, and the draft→ready flip.

Write the path and the branch out in full, never as a variable; a push that is refused with the right form in the message may be run once in that form.

## Hand-off / next

Each stage returns its own contract. `open-draft` and `update` do not end the workflow — the run continues after they return.

- `open-draft` returns: the branch name; the push outcome — succeeded / failed-or-declined / publishing impossible (with the exact push command if failed-or-declined); the PR URL if opened as a draft (or the exact command to open it, if failed-or-declined or publishing impossible); the worktree path, still live.
- `update` returns: the branch name; the push outcome — succeeded / failed-or-declined / publishing impossible — stated explicitly so the caller can branch on it (amendment A1: `build-dispatch.md` decides whether to clean up the lane's child worktree and branch on exactly this distinction); the PR URL and state if a PR is already open; the worktree path, still live; the straggler commits made.
- `finalize` returns one of several outcomes, distinct from each other: **refused — no open PR** (nothing committed or pushed; `open-draft` must be re-run after a new confirmation), **refused — PR gate not passed** (the `pr-review.md` precondition failed; nothing committed, nothing pushed, the PR left as-is — report which of the three gate conditions missed, the `pr-review.md` path checked, and the `validate-report.sh` output), or, when the gate passed, the branch name; the push outcome — succeeded / failed-or-declined / publishing impossible (a successful push here is what clears any lane cleanups deferred earlier in the run); the PR URL and its final state (ready, or still draft with the reason); the worktree path, still live with its run dir intact; any straggler commits made; the plan-archive commit and the `completed/` path (or that the run had no plan). A `plan-lifecycle.sh` refusal at step 2b is a refusal outcome of the same shape as the gate refusal: nothing pushed, the PR left as-is.

Only `finalize`'s return ends the workflow by default — nothing follows automatically. Follow-ups the caller may invoke, never you, once the PR exists (at any verdict, not only after `finalize`): `comment-pr` to post a review report on the PR, `review-pr` for a fresh pass on the published PR, and — once the PR merges — `cleanup-merged` to remove the branch, worktree, and run dir (the plan is already archived, by this stage).

## Notes

- Never force-push.
- Never push or commit to main/the base branch; the PR targets the base branch, you never write to it.
- Never remove a worktree with uncommitted changes.
- If anything isn't clean, stop and report instead of cleaning up.
- A declined push or PR is a VALID outcome, not an error to route around — the user may legitimately decline via the confirmation prompt.
- Never push without the explicit `<branch>:<branch>` refspec.
