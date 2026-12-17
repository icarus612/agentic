# pr-review

## Round 1 — 12-16-26

```
verdict: rejected
next: impl-wrong
blocking: 3
non-blocking: 5
base: 9af633eed5a1e40b2ceac9e8a7fcd65df4b18345
head: 1031caaed79e807164ee6a942d4f61a918869bbc
```

Spec: PR #19 body + agent-agnostic/rules/no-unrequested-art.md (no plan/spec file). Severity profile: none. Rigor low.
Tests: cited the progress-log record "36 affected test files pass @ da0c91d"; only docs changed since (1031caa), nothing re-run. I re-ran tests/neutral-wording.test.sh: 69 pass, always_on total 65987 of 66000 (matches).
verify-run-scope.sh: `UNCLAIMED: agent-agnostic/skills/pixel-art/SKILL.md`, `UNCLAIMED: tests/pixel-art-skill.test.sh`, then `FAIL: unclaimed product changes above - no exit report owns them (2 exit report(s) read)`. Both came in with commit 719a013, one of the first three commits that predate the exit reports. Reported as is.
Probes: placeholder text files with image extensions in scratch repos under /tmp/.../p19-review, fake HOME. Nothing drawn. Two of my own probe commands were stopped by other guards (branch-squash-guard on a scratch `push` to main; pr-ready-hygiene-guard on a command string that mentioned the ready flip), so the `gh pr create/ready` paths were NOT probed.

### Findings
- [blocking] agent-specific/claude/hooks/art-approval-guard.sh:253-259 (check_tip): with no resolvable base (no origin remote and no origin/<base> ref), `start` falls back to the empty tree, so every image already in the repo counts as new. Probe: repo with no origin, `icon.svg` committed on main, feature branch adds only b.txt, `git push origin feat` -> exit 2 "icon.svg (new image)". An existing, harmless image blocks an ordinary push. The approvals cannot be recorded for a file the agent did not touch, so the user is pushed into approving old art. Fix: with no base, compare against the branch's own fork point or skip the push check, and say so; add a test (none covers no-origin, detached HEAD, non-git folder, or missing python3).
- [blocking] agent-specific/claude/hooks/art-approval-guard.sh:590-611 (settled/git_push), documented in agent-agnostic/hooks/README.md and docs/pipeline.md: `git merge main && git push origin feat` and `bash ./build.sh && git push origin feat` exit 2 even when no image is anywhere in the repo ("run git push as its own command"). Checked on a repo with no images at all. This is the normal "run a script then push" case the task flagged. It is documented and tested (10e, 16c), so it is a design choice, but it blocks ordinary work with no image involved. Fix: do the check at the push (it looks at the tip, not the working tree) and only refuse when the tip diff cannot be read; or only refuse when the repo has any image at all.
- [blocking] verify-run-scope.sh UNCLAIMED lines quoted above (mandatory blocking category).
- [non-blocking] PR body says "Write and Edit tool calls on image files with no recorded approval" are blocked. The code (main(), lines 691-695) only denies Write/Edit on the approvals store; it never checks image writes. Rule, README and docs say it correctly. Fix the PR body before squash, since it becomes the commit message.
- [non-blocking] Store forgery is still possible by building the name in pieces: `d=art-; echo {} > ~/.claude/${d}approvals/a.json` and `cat ~/.claude/art-appr""ovals/x` both exit 0 (the NAMES_STORE match sees the raw text only). docs/known-issues.md lists "builds the approval store path in pieces", so it is disclosed, but it contradicts the goal "an agent cannot forge an approval". The forged file also needs the right sha256 name, which any agent can compute.
- [non-blocking] Not seen by the guard: `g=git; $g commit -m x`, `python3 -c "subprocess.run(['git','commit',...])"`, and a git alias (the last is documented; the first two are not in known-issues.md). A later push or PR still catches the image, so the net effect is a late block.
- [non-blocking] `git push` run in a non-git folder exits 2 ("not a git work tree"). The push would fail anyway; harmless but noisy.
- [non-blocking] Untested paths: stale origin/<base> (a merge that brings in base images before a fetch would block), shallow clone, timeout behaviour (python subprocess timeout is 90 s per call against a 120 s hook timeout, several calls can add up; `rev-list --objects <base>` runs over full history whenever an image is in the diff, which is slow on very large repos), missing python3 (fails closed with exit 2 on every matching command; the fast path avoids python for the rest).

### What worked (probed)
Commit with a staged new image blocked, also via `-a`, `-C`, `GIT_DIR=`, `cd && git commit`, `sh -c`, `--amend`, `--no-verify`, `$(...)`, linked worktree (own and via -C), rename (new path counted as new image), `mv`/`cp` of an image in the same command (refused). Commit message that merely names git push or logo.png: passes. Commits and pushes with no images, no origin, new empty repo, detached HEAD, non-git folder commit: pass. Agent writes to the store by plain redirect, cp, or running the recorder: blocked. Merge that brings base images after a fetch: passes.
Cost per Bash call (my scratch machine): about 20 ms for a command that does not match the fast-path regex (python never starts); about 120 ms when it matches (any `./`, `.sh`, `bash`, `python`, `git commit`, `git push`); the regex `\./` and `bash` match a lot of ordinary commands. Roughly 130 ms with a real push in the 4-file agentic worktree.
Wiring: settings.json entries and tests/hook-registrations.test.sh agree (Bash 120 s, file tools 30 s, recorder PostToolUse AskUserQuestion 30 s). Recorder: tag `[art-ok files=...]`, label `Approve art`, main session only, transcript check; guard prints the same tag and the README/rule/docs match the code on both. Subagent answers are ignored (`agent_id` check).
Attribution/private names: no Co-Authored-By, Claude-Session or session URL in the diff, commit messages or PR title/body (searched the diff, all commit bodies and the PR text; the hits were the existing no-attribution-trailers rule text only). Author is the repo owner's own git identity; no other private names added.

### Unfinished items
- none

### Open questions
- Is the "script or merge then push is refused" rule meant to stay? If yes, the finding above is a documented choice you may want to accept; the no-base false block is not.
