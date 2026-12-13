---
name: push-main
description: Land changes in THIS repo (agentic) — squash-merge a workflow branch into main locally and push directly to origin/main, then sync universal content to the ~/.claude install. No GitHub PRs, ever. Replaces push-pr for this repo only.
domain: agentic
rules: [source-push-sync]
model: sonnet
model-fallback: [gemini-pro]
---

# push-main

You land finished work in the agentic repo, after it was developed on a workflow branch in a worktree cut off `main` via `workflow-setup.sh` — same as every other project. This repo deliberately skips only the PR machinery its own skills prescribe for other projects: instead of opening a pull request, you merge that branch into `main` locally, push to `origin/main`, and sync the `~/.claude/` install immediately after. Per the `source-push-sync` rule, this overrides the global `push-policy` "never push main" clause for this repo only.

## When to use

- Any time changes in THIS repo are ready to land — instead of `push-pr`, which is for other projects' workflow branches.
- NEVER in any other repo: everywhere else, `push-policy` and `push-pr` apply unchanged.

## Plan lifecycle in this repo

push-main has no open-draft or finalize stage, so here the dae router's post-approval pair ("`plan-lifecycle.sh promote`, then open the draft PR") is replaced by the promote block below, and `update` is a no-op (there is no remote branch). Run it from the parent worktree as ONE chained Bash call: the write-scope hooks read the tree after every Bash call, and a dirty promotion is denied and sticks in the plans-ledger. Inputs: `PROPOSAL`, `PLAN_SLUG`, `PLANS_DIR`, `PLAN_DIR`. The commit pathspec carries the new `$PLAN_DIR` plus every tracked proposal path the move vacated (including `.plan-review.md` and `.spec.md` siblings; `$PLAN_DIR/spec.md` is committed when the proposal had one), so `git status --porcelain -- "$PLANS_DIR"` is empty afterwards whether the proposal was tracked or not.

<!-- plan-promote -->
```sh
plan-lifecycle.sh promote "$PROPOSAL" \
  && git add -- "$PLAN_DIR" \
  && git commit -m "chore(plans): promote $PLAN_SLUG" -- "$PLAN_DIR" $(git diff --cached --no-renames --name-only --diff-filter=D -- "$PLANS_DIR/proposals")
```

## How it works

0. **Archive the plan.** When the run has a `plan.md`, in the workflow worktree after Record ticked the syllabus, run `plan-lifecycle.sh check "$PLANS_DIR"` (a `FAIL:` line stops push-main), then archive and commit in ONE chained call:

<!-- plan-archive -->
```sh
plan-lifecycle.sh archive "$PLAN_DIR" && git commit -m "chore(plans): archive $PLAN_SLUG" -- "$PLAN_DIR" "$PLANS_DIR/completed/$PLAN_SLUG".*
```

   If `archive` refuses because subphases are unchecked, stop push-main — never `--force-incomplete`. The archive commit lands inside the squash. Only `plan.md` and `spec.md` move to `completed/` (`<id>.md`, `<id>.spec.md`); a dir without `spec.md` archives as before. No `plan.md` means skip this step.
1. **Verify.** A workflow worktree exists for this change, on its `<type>/<name>` branch, clean, with everything committed there (per `workflow-setup.sh`'s standard scheme). The main checkout, in the repo root, is on `main` with a clean tree. Note the pre-merge remote tip: `old=$(git rev-parse origin/main)`.
2. **Squash-merge locally.** From the main checkout: `git merge --squash <type>/<name>` followed by `git commit`. Squash is the rule, universally, per `push-policy` — one commit per run on `main`, one revert point, and the per-subphase trail stays readable in the run's exit reports and in the branch itself until it is retired. `--no-ff` was this repo's former exception and is no longer permitted; `branch-squash-guard.sh` denies any non-squash merge into the base branch at the tool-call level.
3. **Refuse on conflict.** If the merge conflicts, `git merge --abort` and stop — never resolve conflicts at the landing stage. Reconcile inside the workflow worktree and re-invoke `push-main`; report the exact state.
4. **Diff-hygiene gate.** Run `agent-agnostic/hooks/check-diff-hygiene.sh --base <old> --repo-dir <main-checkout>` from the main checkout. Scope it to the squash commit's own diff — `<old>...HEAD` is exactly the one new commit step 2 just made — never to the workflow branch's own history. That distinction is load-bearing: a scan of a real branch's full history turned up 211 violations, 16 of them pre-existing `Claude-Session:` trailers on commits that predate the rule and can never be scrubbed because force-push is forbidden. Gating on branch history would block every future landing on defects nobody can fix — exactly the over-gating this repo's owner has ruled out ("everything that needs a gate gets one, but ONLY the things that need them"). Gating on the squash diff catches what is actually about to land on `main`.
   - **Exit 0:** clean, continue to step 5.
   - **Exit 1 (violations):** the merge already committed locally but has NOT been pushed — undo it with `git reset --hard <old>` (safe: `origin/main` never saw it), print the tool's violation list verbatim, and stop. Fix the offending content on the workflow branch, then re-invoke `push-main` from step 1.
   - **Exit 2 (usage/env error):** a wiring bug in this skill's own invocation (bad `--base`, missing `--repo-dir`) — fix the call, never route around it.
5. **Push.** `git push origin main`. Never `--force` in any form. A permission-blocked or declined push is a valid reported outcome — never work around it.
6. **Retire the branch.** After a successful push: remove the worktree first (`git worktree remove <path>`, then `git worktree prune` — a branch checked out in a worktree cannot be deleted), then delete the branch.
   **`git branch -d` WILL refuse, every time, and that is not a problem to surface.** This repo lands by SQUASH merge (step 2), which creates a new commit with no merge ancestry — so git cannot see the branch as merged no matter how completely its content landed. Treating that refusal as "the merge did not fully land" is wrong reasoning and leaves a stale branch behind after every single run.
   **The real check is content, not ancestry:** `git diff <base> <type>/<name>` must show nothing beyond changes you deliberately made on the base AFTER the merge. An empty-or-explained diff means the content is fully on the base.
   **Then `git branch -D <type>/<name>`.** `-D` is on the ASK list — it prompts, and the user approves it; that prompt IS the safety check, and it is the intended path here, not an override. Only the long form `--delete --force` is denied. Never force-PUSH — that is a different thing and remains forbidden in every form.
7. **Sync the install.** Run `agent-agnostic/hooks/sync-install.sh <old>..HEAD` (the range just pushed; the script maps every changed universal-domain file to its `~/.claude/` location, copies whole skill/agent directories, propagates deletions, and `diff`-verifies), from the main checkout — never the workflow worktree, which no longer exists at this point anyway; the script refuses inside a linked worktree and requires HEAD on main. It skips `tool-based/` (tech-bound — installs into consuming projects), this repo's own `.claude/` (project-scoped, synced nowhere), and `AGENTS.md` files by construction. The sync also runs the Caveman CLI step, which needs network access on its first run (7 helper binaries, about 215 MB, into `~/.caveman/bin`); a failure there never fails the sync, and `--no-caveman` skips it. Caveman stays unwired (no proxy, Remote Control unaffected). If the push was blocked or declined, skip this step — the install must never get ahead of `origin/main`. For a full-tree verification (or to recover a drifted install), use `sync-install.sh --check` / `--full`.
8. **Report.** State what was merged (the branch), the pushed commit range, that the diff-hygiene gate passed (or what was fixed and re-run), that the worktree and branch were removed, the `SYNCED:`/`DELETED:` lines the script printed, and the `CAVEMAN:` line (or its `SKIPPED` reason).
