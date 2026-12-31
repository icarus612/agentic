# Checksum lock on the always-read rule files

Saved, not planned. This file keeps the ask safe until its own run plans it.

## Phase syllabus
- [ ] Phase 1: The lock
  - [ ] 1.1: Lock the always-read rule files by checksum

## Goal & scope

**Goal.** The always-read rule files cannot change, longer or shorter, without the user's permission. The user's words are in the sibling spec.

**Why it stopped.** The first hook-rebuild PR left it out on purpose. The user gave it its own place on 12-30-26: "Its own small PR right after PR 1 (Recommended)". So this is the next PR of the hook rebuild. It does not depend on the closed shell.

Saved from: hook-rebuild-12-29-26 S11

It takes over the line "12-29-26, always-read rule files locked by checksum" of `unfinished-items.md`, whose own source was: Saved from: dae-simplify-12-20-26 ask 12-29-26

**Known so far.**
- It replaces the two size checks on these files. The dae-simplify run deleted both (12-29-26: "Delete both now (Recommended)"). Nothing guards the files today.
- `tests/agent-headers.test.sh:45,65,73` still add up an `ALWAYS total` that no check reads. `docs/known-issues.md` says to drop those three lines or leave them for this piece.
- The source rule files are in `agent-agnostic/rules/` (18 files) and `agent-specific/claude/rules/` (`claude-runtime.md`). `sync-install.sh` copies them to `~/.claude/rules/`.
- One change with permission has already happened: on 12-29-26 the user allowed one line in `claude-runtime.md`, answering a question that named the file and the change.

**Out.** The approval tied to the code version, and the closed shell. Each has its own proposal: `version-tied-approval-12-30-26.md` and `closed-shell-12-30-26.md`.

## Stack & MAJOR versions

- No manifest or lockfile. Python 3.11.7 and GNU bash 5.1.16 on this machine, as recorded in the hook-rebuild plan. Check again when planning.

## Conventions to enforce

- New scripts are Python (user, 12-23-26 and 12-28-26) and use the standard library only.
- Edit this repo only, never `~/.claude/`.

## Phase 1: The lock

### 1.1: Lock the always-read rule files by checksum
- **Specs:** S1
- **File scope:** not decided. Still needs planning.
- **Pattern to follow:** not decided. A guess: the art approval already ties a user's yes to a file's checksum, so it may be a model.
- **Acceptance:** only what the ask fixes: a change that makes a locked file longer, and one that makes it shorter, are both stopped without the user's permission, and a change the user allowed goes through. The rest needs planning.
- **Test oracle:** new contract tests
- **Test approach:** still needs planning.

## Risks, open questions, decision points

Open, to settle with the user before a draft:
1. **Which files count as always-read?** The two rules folders above are a guess. Not checked: whether the user's own `~/.claude/CLAUDE.md` and this repo's `.claude/rules/` should count.
2. **How does the user give permission for a change, and where is it recorded?** Never decided.
3. **Where is a change stopped:** when the file is written, at commit, at the PR, or at the install sync? Never decided.

## Skill mapping

- `planner`: the questions above, then the plan. The rest follows from the plan.
