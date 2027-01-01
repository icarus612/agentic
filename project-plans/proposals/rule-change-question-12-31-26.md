# One question before a PR that changes locked files is marked ready

Saved, not planned. This file keeps the ask safe until its own run plans it.

## Phase syllabus
- [ ] Phase 1: The question
  - [ ] 1.1: Outline of the changes in the chat, then one yes or no

## Goal & scope

**Goal.** Just before a PR is marked ready, the user gets a brief outline of everything it changes in the locked files. Then comes one yes/no question. The user's words are in the sibling spec.

**Why it stopped.** The user split the work in two: "Yes, two PRs (Recommended)" (12-31-26). This is the second one. It builds on the first, `rule-file-lock-12-30-26`, which locks `~/.claude` and is built (`project-plans/completed/rule-file-lock-12-30-26.md` once its PR is finished).

**Order.** `enforcement-table-01-01-27` comes before this one: it makes agentic plans, this one included, name the code that holds each promise (user, 12-31-26: "Yes, its own tiny PR next (Recommended)").

Saved from: rule-file-lock-12-30-26 S5

**Settled by the user**
- When: "Yes, one question then (Recommended)" (12-31-26), to asking just before the PR is marked ready, and again if the text changes after the yes. A change may sit on a branch until then: "a change can wait until a PR is made before asking" (12-31-26).
- What: "It should give me a brief outline of everything (pre message prompt) then ask a yes no message prompt" (12-31-26).
- Any changed letter counts, longer or shorter: "like what if yuu change it by making it smaller?" (12-29-26).

**The main session's reading.** Not only rule files: the outline covers rules, hooks, dae and every other locked file the PR changes. It is a short chat message, not a wall of text. The question comes right after it.

**Known so far**
- `push-pr --stage finalize` already asks the user before it marks a PR ready. The new question might be that same question with the outline before it, so the user is asked once, not twice. A guess, not settled.
- A yes tied to a checksum exists for art (`agent-specific/claude/hooks/art-approval-record.sh`). A yes for a PR step exists in `confirm-record.sh` and `confirm-check.sh`, in the same folder.
- `agent-agnostic/hooks/check-diff-hygiene.sh` runs at finalize and before a ready flip, so it is a likely home for the check. A guess.
- 5 of the last 10 merged PRs changed a rule file (counted 12-30-26).
- `version-tied-approval-12-30-26.md` ties a yes to the code version. The two overlap; plan them against each other.

**Out.** The lock on `~/.claude`, the closed shell, and the version-tied approval.

## Stack & MAJOR versions

- As in `rule-file-lock-12-30-26`. Check again when planning.

## Conventions to enforce

- New scripts are Python, standard library only. No new guard that reads command text.
- Edit this repo only, never `~/.claude/`.

## Phase 1: The question

### 1.1: Outline of the changes in the chat, then one yes or no
- **Specs:** S1, S2, S3, S4, S5
- **File scope:** not decided. Still needs planning.
- **Pattern to follow:** not decided. See "Known so far".
- **Acceptance:** only what the ask fixes: no PR that changes a locked file is marked ready without the outline and the user's yes; a change after the yes asks again; a PR that changes no locked file gets no extra question. The rest needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

## Risks, open questions, decision points

Open, to settle with the user before a draft:
1. **Does the outline replace the old and new text of a rule, or come with it?** The user first said yes to "you see the old and new text", then asked for a brief outline.
2. **Which agentic files count?** The ones copied to `~/.claude` do. Not settled: `AGENTS.md`, and agentic's own rule in `.claude/rules/`.
3. **Is it one question with today's "mark PR ready?", or a second one?**

## Skill mapping

- `planner`: the questions above, then the plan. The rest follows from the plan.
