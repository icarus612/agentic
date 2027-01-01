# Agentic plans must name the code that holds each promise

Saved, not planned. This file keeps the ask safe until its own run plans it.

> [!WARNING]
> This step may edit a script in a `hooks/` folder. The exact files are not planned yet.
> - 1.1: `agent-agnostic/hooks/plan-lifecycle.sh`, if the refusal happens at approval

## Phase syllabus
- [ ] Phase 1: The check
  - [ ] 1.1: A script refuses an agentic plan that leaves out the code behind a promise

## Goal & scope

**Goal.** Code over context: a promise is held by code, not by text an agent can skip. A script refuses an agentic plan that does not say, for each promise, which code holds it. Example: a plan says "agents never delete a branch" and names no hook or block for it. The user approves it, and the script refuses to start the work until that is filled in. The user's words are in the sibling spec.

**Code** means a hook, a block in the settings, a script that refuses, or GitHub's own protection. A promise that only written text holds must be marked as text only, with the reason no code can hold it. It must not pass as enforced.

**Why it stopped.** It came up while `rule-file-lock-12-30-26` was being planned. It is its own tiny PR (user, 12-31-26: "Yes, its own tiny PR next (Recommended)").

**Order.** Right after `rule-file-lock-12-30-26`, which is built (`project-plans/completed/rule-file-lock-12-30-26.md` once its PR is finished), and before `lane-lock-12-31-26` and the other saved agentic plans.

Saved from: rule-file-lock-12-30-26 ask 12-31-26

**What it can't judge.** It only sees that something is written for each promise it finds. Whether a promise is missing, or whether the named hook works, stays with the reviewers and the tests.

**Known so far** (read in the code on 12-31-26)
- `validate-plan.sh` in the `review-plan` skill checks a plan's structure. It is the likely home.
- Only the plan review runs it. `plan-lifecycle.sh promote`, the step at the user's approval, does not. To refuse at approval, `promote` has to run it too.
- `rule-file-lock-12-30-26` has such a table, under "What holds each promise": what must hold, the code that holds it, and the text that backs it up. Lines without code say "text only" and why. It can be the pattern.
- Evidence from building the lock: "only docs may be links" in the source folders was first going to be written down. It became a refusal instead: `sync-install.sh` installs nothing if a link there is not named `README.md`. So asking "which code holds this?" can turn a sentence into code.
- `validate-plan.sh` checks plans in every project, and the user asked only about agentic.

**Out.** Plans in other projects. Any judgement on whether a named hook works.

## Stack & MAJOR versions

- As in `rule-file-lock-12-30-26`. Check again when planning.

## Conventions to enforce

- Code over context (user, 01-01-27). It holds for this plan too.
- Edit this repo only, never `~/.claude/`.

## Phase 1: The check

### 1.1: A script refuses an agentic plan that leaves out the code behind a promise
- **Specs:** S1, S2
- **File scope:** not decided. Likely `agent-agnostic/skills/review-plan/scripts/validate-plan.sh`, and `agent-agnostic/hooks/plan-lifecycle.sh` for the refusal at approval.
- **Pattern to follow:** the existing checks in `validate-plan.sh`.
- **Acceptance:** only what the ask fixes: an agentic plan with nothing written for a promise is refused before work starts; a line that names only a rule file or other text, without the mark and a reason, is refused; a filled-in plan passes; plans in other projects are not affected. The rest needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

## Risks, open questions, decision points

To settle when planning:
1. **How does the script know a plan is an agentic one?**
2. **Do the saved, not yet planned files need the table?** They have no promises worked out yet.

## Skill mapping

- `planner`: the questions above, then the plan. The rest follows from the plan.
