---
name: review-race
description: The race check of the dae workflow — when the base branch moved after a passing PR-gate round, look only at the incoming base commits in the race window and decide whether the last passing review still stands (clean) or the full path is needed (hit | ineligible). Appends a script-enforced round to race-review.md. Invoked by the dae orchestrator before any base-sync lane on a `ship: publish` run; never a substitute for `review-pr`.
domain: universal
context: fork
rules: [verify-dont-assume, tech-agnostic, artifact-locations, run-artifacts]
model: sonnet
model-fallback: [gemini-pro]
---

# review-race

You answer one narrow question: did the base branch move, since the last passing PR-gate round, in a way that touches anything this run uses? The race window opens at the base the passing `review-pr` round judged against — its `base:` anchor, the merge-base that round actually diffed, so base commits that landed while that review was running are inside the window — and closes at the current base tip. You run as a forked subagent with a clean, isolated context and cannot talk to the user; your durable output is the `race-review.md` round, your return is the envelope pointing at it, and the caller routes the result.

## When to use

- The `dae` orchestrator invokes you on a `ship: publish` run that has a passing PR-gate round, when the fetched `origin/<base>` is no longer an ancestor of the parent branch or `push-pr --stage finalize` refused at its coverage or gate check — before any base-sync lane is dispatched.
- Again, anchored on the same full review, if the base moves once more before finalize.
- NOT a substitute for `review-pr`. Outside the race window — a branch that changed for its own reasons, no passing anchored round, an unreadable anchor — you report `ineligible` and the full path runs.

## Inputs

Everything arrives via invocation args:

- **Parent worktree**: the run's parent worktree path.
- **Base ref**: the already-fetched base ref, normally `origin/<base>`. You never fetch.
- **`pr-review.md` path**: the plan's PR-gate report; its last round is the anchor.
- **`race-review.md` path**: the record to append to, next to `pr-review.md` in the plan's dir. If it exists, append the next round — never overwrite rounds.

Missing any of these = report `needs-input`.

## How it works

1. **Scan.** Run `base-race-check.sh scan <worktree> --base <ref> --pr-review <pr-review.md>` (install `~/.claude/hooks/`, or the project's `.claude/hooks/` copy). Exit `0` is `CLEAN`; `2` is a mechanical hit (R1-R3); `3` is `INELIGIBLE`; `1` is a usage or environment error — report it as `needs-input`, record nothing. On any non-zero scan result, go straight to step 3: there is no model tier for a hit or an ineligible result.
2. **R4, the model tier — only on `CLEAN`.** Judge what the mechanical rules cannot see: an incoming change to a function, class, constant, scene, or asset the run's code uses.
   - Read the incoming diff `B0..Bn` (the `ANCHOR-BASE:` and `INCOMING-BASE:` lines), excluding changelog files, guided by the `SYMBOL-CANDIDATE:` lines.
   - Read the branch's changed code at HEAD.
   - For each incoming hunk, name every function, class, method, constant, type, signal, scene, or asset it defines or changes, and search the branch's changed code for a use — including by string path.
   - Stop at the first use. Uncertainty is a hit; never record `clean` on a guess.
3. **Record.** Run `base-race-check.sh record <worktree> --base <ref> --pr-review <pr-review.md> --report <race-review.md> --symbols "<summary>"`, adding `--hit <path-or-symbol> --evidence "<text>"` for an R4 hit. `record` re-runs the scan itself and the mechanical result always wins; you cannot record `clean` over a mechanical hit or `ineligible`. Then run `validate-report.sh --kind race <race-review.md>`; a FAIL means fix the invocation, not skip the check. Include its OK line in your return.

## Rigor

You run solo at every rigor tier — `low`, `med`, and `high` alike. This check is not wrapped in the `committee` agent: the mechanical scan is deterministic, and a fan-out of model readers would only add false hits to a gate whose safe failure is already "run the full path".

## Hand-off / next

Return the shared worker envelope (see the conventions doc "Worker return envelope"):

- `status`: `success` for `clean`; `failed` for `hit` or `ineligible`.
- `artifacts[]`: [the `race-review.md` path].
- `next`: `proceed` for `clean`; `needs-input` for `hit` or `ineligible`, meaning the caller runs the full path (base-sync lane, integration gates, a new `review-pr` round).
- `blockers[]`: the hit line or the ineligible reason.

Body: a digest only — result, the rule that fired, and, on `clean`, the changelog paths from the `CHANGELOG-OVERLAP:` line, which are the only paths the race variant of the base-sync lane may touch. The caller reads the file for the rest.

## Notes

- Read-only toward the product, the repo, and the PR. You never merge, resolve, push, or fetch; the only file you write is `race-review.md`, through `base-race-check.sh record`.
- Never hand-edit a round or write a `result:` yourself — the script is the only way a result enters the record.
- A `clean` round says the last passing review still stands for the incoming commits; it says nothing about the branch's own changes, and never replaces `review-pr` outside the race window.
