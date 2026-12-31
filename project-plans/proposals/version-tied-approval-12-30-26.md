# Approval tied to the exact version of the code

Saved, not planned. This file keeps the ask safe until its own run plans it.

> [!WARNING]
> This subphase edits hook scripts.
> - 1.1: `agent-specific/claude/hooks/confirm-check.sh`; probably also `agent-specific/claude/hooks/confirm-record.sh`

## Phase syllabus
- [ ] Phase 1: The approval check
  - [ ] 1.1: Tie an approval to the approved commit, and refuse a used one

## Goal & scope

**Goal.** A yes from the user counts for the exact code it was given for. It has no time limit, is void when the code changes, and works once. The user's words are in the sibling spec.

**Why it stopped.** Step 6.1 of the first hook-rebuild PR kept a 15-minute limit. At the plan gate the user questioned it ("I just don’t know if a timeout is the way we should handle it.") and moved the work out on 12-30-26: "Own small PR, before the old guards go (Recommended)".

Saved from: hook-rebuild-12-29-26 S19
Saved from: hook-rebuild-12-29-26 S20

**Place in the order.** The user fixed one thing: it lands before the old guards go, so before the closing PR in `closed-shell-12-30-26.md`. Putting it right after the checksum lock is our choice, not the user's.

**Until then** approvals work as today, 15-minute limit included.

## Stack & MAJOR versions

- No manifest or lockfile. GNU bash 5.1.16 and Python 3.11.7 on this machine, as recorded in the hook-rebuild plan. Check again when planning.

## Conventions to enforce

- Tests first: each new refused case fails on today's code before the change.
- Edit this repo only, never `~/.claude/`. Write files with the Write and Edit tools: the installed guards refuse a shell command whose text names the approval record.

## Phase 1: The approval check

### 1.1: Tie an approval to the approved commit, and refuse a used one
- **Specs:** S1, S2
- **File scope:** from the old step 6.1: `agent-specific/claude/hooks/confirm-check.sh`, `tests/confirm-check.test.sh`, `tests/push-pr-confirmation.test.sh`. The version tie adds the places that use the tag format: `agent-specific/claude/hooks/confirm-record.sh`, `agent-agnostic/skills/push-pr/SKILL.md`, `agent-agnostic/skills/dae/SKILL.md`. Still needs planning.
- **Sibling session.** `agent-agnostic/skills/dae/SKILL.md` holds the tag format, and the sibling session's status-page PR edits that file. Whichever merges second takes in the other's change first.
- **Pattern to follow:** `confirm-check.sh:71-116` already finds the user's answer in Claude Code's own session log.
- **What is wrong today:** the age comes from the record's own `answered_at` (`:59-64`), and "used" only means the record file was deleted (`:117-121`). Whoever can write the record can make an old approval new again.

**Carried over from step 6.1, the "used" part.** The plan checks read it and found it sound.
- `--consume` prints one line, `confirm-check: used <tool-use id> <action>`. Claude Code writes that output to the log of whoever ran it. Every check, with or without `--consume`, first looks for that exact line in a tool result. If it is there, refuse with "already used".
- The answer is read from the log line with `toolUseResult.answers`, never from the record file.
- Search `projects/` at every depth, because agents' logs sit in `<session>/subagents/`. Read the message content, because those logs often have no `toolUseResult`.
- Pick logs by `st_ctime`, not `st_mtime`, so an old file time hides nothing. All logs together are 11 GB on this machine. Without a time limit, "logs changed since the answer" can be a much larger set than before. That cost still needs planning.
- A log that cannot be read refuses. The used line in ordinary message text does not count.
- Deleting the record on `--consume` stays.
- `push-pr` checks first and consumes after the action, so a failed attempt can be retried.

**Dropped from step 6.1.** Everything about the 900 seconds and `--max-age`: S2 has no time limit.

**New for the version tie, still to be planned.**
- `push-pr --stage finalize` makes its own commits after the user's yes: the last gate round and the plan archive. The check must allow changes to exactly those plan-record files and nothing else.
- The tag must carry the approved commit. How it looks is not decided.

- **Acceptance, carried over:**
  - A real, unused approval passes, more than once before `--consume`.
  - Refused: a record rebuilt after `--consume`, with the used line in the main log or in an agent's log; the same after the whole approvals folder is deleted; the same after the log with the used line got an old file time; a session log changed since the answer that cannot be read, also when the readable logs hold no used line.
  - A second, new approval for the same action passes after the first was used.
  - The used line quoted in ordinary message text does not count.
- **Acceptance, from S2:** the same code passes however old the yes is; any code change after the yes refuses. The detail needs planning.
- **Test oracle:** new contract tests
- **Test approach:** `tests/confirm-check.test.sh` K3a to K3e and K11c set the age through the record and will change. `tests/push-pr-confirmation.test.sh` has log fixtures too. Also run `sync-install-handover`.

## Risks, open questions, decision points

**Answered in chat, not yet confirmed by the user.** On 12-30-26 the user said the option's wording did not make sense to them, and asked: "Are we saying that any code change creates a style yes and you have to ask again?" The main session answered the same day. These are the main session's words, not the user's:

> No, not for every code change. You are asked at the same two points as today: before the draft PR opens and before the PR is marked ready. Agents can change code and push to the draft in between without asking. The rule only covers the gap between the click and the action: if the code changed in that gap, the yes is void and you are asked once more; if publishing failed and the code is unchanged, the yes still counts, with no time limit.

The planner of this PR puts this in its read-back for the user to confirm before drafting.

**Open, for the planner.**
1. Does taking in new changes from the base branch count as a code change that voids the yes? Not decided.
2. What does the tie mean for opening the draft PR, and for posting a review comment (`comment-pr`), where the action is not about a finished version of the code? Not decided.

**Known limits.** The plan checks found four that stay:
1. A command or script that edits, deletes or adds to Claude Code's logs.
2. A caller that points the check at other logs with `CLAUDE_CONFIG_DIR` or `HOME` (`confirm-check.sh:71`). The tests set `HOME`.
3. A caller that never reports the use can use the approval again. Without a time limit this lasts as long as the code is unchanged; today it ends after 15 minutes.
4. A caller that never asks the check. Only `push-pr` calls it, and `comment-pr` never does.

The closed shell takes away the free commands these need. The documenter writes all four into the docs.

Two checks at the same moment can both pass. The plan check called the effect minor.

## Skill mapping

- `planner`: the questions above, then the plan. The rest follows from the plan.
