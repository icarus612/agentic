---
name: push-policy
description: Claude must strictly follow the enterprise standard — branch from the integration branch (resolved through CLAUDE_BASE_BRANCH), PR into it, squash into it. Nothing is pushed directly to a protected branch. Builder agents never push.
domain: universal
trigger: always_on
---

# Push policy

The global enterprise standard dictates that all work revolves around the integration branch, resolved through `CLAUDE_BASE_BRANCH` (see `artifact-locations`):

- **Integration Branch**: the integration branch is whatever `CLAUDE_BASE_BRANCH` resolves to for the repo. You must ALWAYS branch from it and open remote PRs (GitHub) into it.
- **Squash Only**: PRs into the integration branch must always be squash-merged.
- **Separate `main` merges are never squashed**: only when the resolved base is not `main` and a separate `main` exists, a PR from the base (or a sync branch cut from it) into `main` must merge with a merge commit, never squash or rebase. Squashing it leaves `main` with no record of the base's history, so every later base → main PR conflicts on every file both sides touched. The user merges base → main themselves. Never open one unless asked. GitHub enforces both merge methods through the rulesets in `tool-based/github/ci/rulesets/`.
- **No Direct Commits**: Never commit or write-tool edit directly on the integration branch. Always use a branch.
- **No Direct Push**: Nothing is ever pushed directly to `main`, `dev`, or the resolved base. Every change lands through a `<type>/<name>` branch and its PR. `branch-squash-guard.sh` enforces this.
- **Pushing**: Builder agents should never push. The `push-pr` skill is the sole publisher across the whole run: it opens the PR as a draft right after plan approval, pushes the parent branch again after every lane merge-back and record commit, and flips the PR from draft to ready at the end.
- **Permissions**: A conversational confirmation is required before `push-pr --stage open-draft` and `push-pr --stage finalize` — the two outward-facing PR-state changes (opening the draft PR, marking it ready). `push-pr --stage update`, run as part of a lane merge-back or the record commit, asks nothing conversationally: the user's approval at the plan gate already authorizes it. That carve-out is scoped exactly to the run's own parent branch through `push-pr --stage update` — every other push, in every other context, still requires explicit confirmation first, and none of this is autonomous or silent.
- **Force-push**: Force-pushing in any form is strictly forbidden.
