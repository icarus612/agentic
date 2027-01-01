# Keep a builder in its own lane

Saved, not planned. This file keeps the ask safe until its own run plans it.

## Phase syllabus
- [ ] Phase 1: The lane lock
  - [ ] 1.1: A builder and its helpers can change only their own lane

## Goal & scope

**Goal.** A builder, and the coder and tester it starts, can change only that builder's own lane. The main session does the merge into the parent branch, as today. The user's words are in the sibling spec.

**Why it stopped.** It is the second half of an ask that came in during plan review. The first half is in `rule-file-lock-12-30-26`: helper agents can't push, and the GitHub tools that write to branches are off. This half needs its own design. It is its own PR (user, 12-31-26: "Own small PR, right after (Recommended)").

**Order.** After `rule-file-lock-12-30-26`, which is built (`project-plans/completed/rule-file-lock-12-30-26.md` once its PR is finished). `enforcement-table-01-01-27` comes first: it makes agentic plans, this one included, name the code that holds each promise (user, 12-31-26: "Yes, its own tiny PR next (Recommended)").

Saved from: rule-file-lock-12-30-26 S13

**Known so far** (read in the code on 12-31-26; the last point again on 01-01-27, after the lock was built)
- `scope-writes.sh` does not hold a builder to its own lane. For the edit tools it only asks "is this some lane's folder?" and then allows the write, apart from plans, docs and changelogs (`:87`, `:176-181`, `:216-247`). Any lane passes, also one of another run.
- It does check the owner for a lane's contract, exit report and notes (`:145-174`): `<run-dir>/lanes/<lane-id>.agent` must hold the writer's `agent_id`. The same file could answer "is this my lane?" for product files. That makes the builder's part a small change.
- The coder and tester are the hard part. They have their own `agent_id`, and nothing ties it to a lane. `lane-bind-on-launch.sh:17` skips every launch made by a subagent.
- A possible way, a guess: when a builder starts a helper, the hook input holds the builder's `agent_id` and the new helper's id. So the helper could be recorded on the builder's lane. For a helper the builder waits for, that input comes only after the helper is done, which is too late.
- The record for a builder also comes a moment after its launch. Today's message tells it to try again.
- Commits: `branch-squash-guard.sh` already reads which folder a `git commit` or `git merge` works in. Since the lock it also reads `agent_id` and `agent_type`, but uses them only for pushes. Nothing stops a builder from committing in another lane.

**What would still depend on the closed shell.** A copy command or a script can still change a file in another lane. `parent-tree-guard.sh` looks at the result only in the run's parent folder and the lane the command runs in.

**Out.** Pushes and the GitHub tools, which are in `rule-file-lock-12-30-26`, and the closed shell.

## Stack & MAJOR versions

- As in `rule-file-lock-12-30-26`. Check again when planning.

## Conventions to enforce

- Use only facts the harness gives: `agent_type`, `agent_id`, and the lane record. Never what an agent says about itself.
- New scripts are Python, standard library only. No new guard that reads command text.
- Edit this repo only, never `~/.claude/`.

## Phase 1: The lane lock

### 1.1: A builder and its helpers can change only their own lane
- **Specs:** S1, S2, S3, S4
- **File scope:** not decided. Still needs planning.
- **Pattern to follow:** not decided. See "Known so far".
- **Acceptance:** only what the ask fixes: a builder's change in another lane, or in another run, is refused; the same for its coder and tester; work in its own lane is not disturbed; the main session's merge still works. The rest needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

## Risks, open questions, decision points

To settle when planning:
1. **How is a coder or tester tied to its builder's lane?** See "Known so far".
2. **What happens to an agent with no lane record?** Refusing is safer, but it can stop a helper whose record comes late.
3. **The closed shell replaces `scope-writes.sh`** (`closed-shell-12-30-26.md`). Plan the two against each other, so this is not built twice.

## Skill mapping

- `planner`: the questions above, then the plan. The rest follows from the plan.
