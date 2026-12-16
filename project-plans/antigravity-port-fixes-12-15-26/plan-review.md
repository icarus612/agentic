# antigravity-port-fixes-12-15-26.plan-review

## Round 1 — 12-15-26

```
verdict: rejected
next: plan-wrong
blocking: 2
non-blocking: 6
```

Structural: validate-plan.sh OK (18 subphases). plan-lifecycle.sh check refused the proposal path (it wants a plan dir); not a plan defect.
Coverage: all 13 audit items map to a subphase. Lane file scopes checked by hand: shared files (hooks.json, antigravity-runtime.md, agy-port.test.sh) pass between lanes only behind `after:` edges. No collision found.

### Findings

- [blocking] 6.2 and D6-A (recommended) can regress Claude's permission prompts. `agent-specific/claude/settings.json` allowlists literal strings: `Bash(~/.claude/hooks/progress-log.sh:*)`, `workflow-setup.sh`, `validate-report.sh`, `verify-scope.sh`, `verify-run-scope.sh`, `check-diff-hygiene.sh` (lines 74-79) and `Read(~/.claude/hooks/**)` (line 45). Allowlists match the command string. If shared skills say `<hooks-dir>/progress-log.sh` and a model expands it to `$HOME/.claude/hooks/...` or an absolute path, every such call prompts; an unexpanded `<hooks-dir>` is a shell error. The plan keeps literal text only for the push-pr marked blocks. Required: claude-runtime.md defines `<hooks-dir>` as the literal tilde form `~/.claude/hooks`, and 6.2 gets an acceptance check that each allowlisted command prefix is still what the shared text tells Claude to write. Otherwise D6-B (tool names neutral, paths stay) is the safe default and the recommendation should flip.
- [blocking] D1-A and D2-A are recommended as ways around a live guard. Facts 14 and 15 show `lane-artifact-shell-guard.sh` refuses the commands. A script that keeps the record hook's name out of the command string, and a `for f in ...; do bash "$f"; done` loop the guard cannot see into, are both routes around that guard. A plan-gate approval is not a permission-system grant, and the plan's own convention says not to rephrase around a denial. The effect is harmless (a file move, test runs), but it should not be the recommended default. Safer: D1-B (user runs the one `git mv`; the user's memory says not to hand chores, so they must choose knowingly) or D1-C. For D2: B, or a separate small PR that narrows the guard's false positive on test files. If the user picks A, scope it to the exact five paths and the exact 13 test files, not "the repo's own test files". The plan also never shows the guard reads script bodies, so A may not even work (untested).
- [non-blocking] D5-A is safe for dae: no skill, agent or hook script in the repo runs `git -C <main> commit/merge/push` in a command the guard sees. `workflow-setup.sh` and `plan-lifecycle.sh` call git inside scripts, which hooks do not inspect.
- [non-blocking] Neither D1 nor D2 edits a guard. 2.2 is the one loosening (Write on `main` under `.artifacts/reports/`); its listed denials cover tracked files, `..` and symlinks. Add a case for `.artifacts/reports` itself being a symlink.
- [non-blocking] 5.1 hand-over: Claude's SessionStart runs `cd ~/repos/agentic && ~/.claude/hooks/sync-install.sh --check || true` (settings.json line 132). With hand-over, every Claude session start execs the repo copy whenever it differs, even with the repo on a half-edited feature branch. It cannot block (stderr, `|| true`), but add an env guard against re-exec loops, hand over only when the repo copy is the base branch's or newer, and a test that `--check` through the old copy exits as before.
- [non-blocking] 6.1 on Claude: fact 8 was observed only for `name` and `domain`. A new `trigger:` key, and a new header on three rules that start with `# ...`, are not shown to be ignored by Claude Code. Quote any `description:` that contains a colon. Add a Claude-side probe in the throwaway HOME before merge, not only the post-landing check.
- [non-blocking] Hook move and sync mapping (the main regression worry) holds up in source. `sync-install.sh` has no `agent-specific/claude/hooks` arm today (install_path lines 124-136, source_of 149-157), so 5.2 must add it to both and does. A range sync maps both sides of a rename, so Claude gets all five at the same `~/.claude/hooks/` paths. settings.json names 4 of the 5 by `~/.claude/hooks/` path (unchanged); `confirm-check.sh` is called from push-pr. `lane-bind-on-launch.sh` finds `lane-bind.sh` via its own dirname (line 5, 88), so flat install is fine and 5.2's flat-layout test helper is needed. Every test and doc file naming the five is covered by 5.2, 6.3 or 8.1. The caveman test hashes only the rule body, so the header edit is safe.
- [non-blocking] Verified: the push guard today compares only `toks[1]` to `push` (lines 336-344), as the plan says; `agy-permissions.sh` matches `"$cmd" == "git push"*`; the installed sync script is byte-identical to `5b783ea`'s; the 17 rules total 57,121 bytes. Not re-run: facts 4, 5, 13, 14, 15. Not verifiable here: Antigravity internals (facts 6, 10, 11; 1.1 tests them) and 8.1's "status line is two rows" claim. Wording test should state that hook scripts' own messages (which print `~/.claude/hooks`) are exempt.

### Open questions

- Does `lane-artifact-shell-guard.sh` inspect script bodies or only the command string? This decides whether D1-A can work at all.
- If the literal-tilde translation cannot be shown safe for the allowlist, will the user take D6-B?

## Round 2 — 12-15-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 9
```

Structural: validate-plan.sh OK (20 subphases). Not re-run: plan-lifecycle.sh check (proposal path, same as round 1).

Round 1 closure: both blockers are resolved. The 6.2 allowlist risk is closed by D4-A (paths stay literal `~/.claude/hooks/...`, claude-runtime.md must contain each of the six allowlisted commands verbatim, a test checks it). D1-A and D2-A as ways around a live guard are gone; the plan now fixes the guard instead and forbids rephrasing around a denial. The round 1 non-blocking items are folded in (the `.artifacts/reports` symlink case in 2.2, hand-over guards in 5.1, Claude probe in 1.1, wording-test exemption for hook messages). All 13 audit items still map to a subphase (checked against S1-S19). Claude side: settings.json untouched, the five hooks keep their `~/.claude/hooks/` install paths, and lane file scopes pass behind `after:` edges (checked 1.2/1.3, 3.x, 4.x, 5.x, 6.x against each other).

Checked this round: the fact 15 count is right (13 of 77 test files are refused today by plain `bash tests/<file>`; the same 13 as the plan). The live guard refused my own review commands for merely naming the recorder, which confirms fact 14. `bwrap` 0.6.1 works here: the exact option set ran, a write under the home folder gave "Read-only file system", `/tmp` was writable. The installed guard is byte-identical to the branch copy and to `5b783ea`. Not run on purpose: any of the 13 tests under bwrap before 1.3, since the plan itself forbids that route.

### Findings

- [non-blocking] 1.2 Change 2 holds up. A fully read-only root makes the text of the test irrelevant, which is the right design. Residual: `--unshare-all` removes the network but not filesystem Unix sockets, and a read-only mount does not stop `connect()`. One such socket exists under the home folder (`~/.config/copyq/.copyq_s`); `/run` and `/tmp` are hidden. Nothing there can write an approval record, so this is not a forging route; say so in the docs 8.1 writes. Also require the match to resolve the script with realpath and to reject `$`, `~`, `..` and a non-absolute path.
- [non-blocking] 1.2 Change 1 (`git mv`). It cannot forge a record or run anything; it renames a tracked file whose name ends `hooks/` plus the recorder's name, and the path checks (same checkout, not `~/.claude` or `~/.gemini`, no `.artifacts` or approvals folder, destination absent) keep the installed hook out of reach. Two things to pin in the acceptance list. (a) The allowed shape must still go through the lane-agent parent-write check, so a builder cannot move the file inside the parent worktree; "no existing refusal is removed" does not say whether the new shape returns before that check. (b) The new test file `tests/lane-artifact-shell-guard-repo-work.test.sh` is run with plain `bash`, and the guard scans a script body for `.artifacts/(lanes|notes|approvals folder ...)`. The refusal cases for "a `.artifacts` or approvals folder in the path" would put that text in the file and the guard would refuse the run; build those paths from variables.
- [non-blocking] 1.3 authorization. D1 is a real, disclosed question and the user's answer is their own, so this is honest. But D1 is answered at the plan gate, before the reviewed diff exists. Add a second, tagged question at install time that shows the reviewed diff and the file hashes, and make the copy conditional on that answer. This also fits `source-push-sync`: the install is otherwise sync-only, and 1.3 is a deliberate, user-approved exception. Also: say that the staging file beside the old one is removed on every path, that the executable mode is kept, and compare against the merge-base copy of the guard rather than a literal `5b783ea` in case main moves before 1.3.
- [non-blocking] 1.3 rollback and failure mode. Sound: backup first, atomic rename, restore on failure or abandonment. One gap: the guard's wrapper turns any Python error into exit 0, so a broken new guard fails open instead of locking sessions out. Step 5 would catch it, but the window before it is unguarded. Add two live controls straight after the rename: a forged-approval command is still refused, and plain `bash tests/scope-writes.test.sh` is still refused. Roll back on either failing. Other Claude sessions on this machine (several are active) see the new guard immediately; D1 already says so.
- [non-blocking] The stated bootstrap gap is accurate. Before 1.3 nothing in the 13 can run, the guard's main test file cannot be run in 1.2, `bash -n` on the guard is refused, and `sed -i` on any file naming the recorder is refused (use the Edit tool). Lanes 2, 3 (after 1.1) and 4 wait for 1.3 as drawn. D1-B is described honestly, including that S9 returns to the user.
- [non-blocking] 4.2 reads `tests/lib/git-push-forms.tsv`, which lane 1 creates, with no `after: 2.1`. The inline-list fallback exists, but "switch to the table in 7.1" is an edit to `tests/agy-port.test.sh`, and 7.1 says its file scope is none. Either add `(after: 2.1)` to 4.2 (lane 1 is independent and short) or give 7.1 that file.
- [non-blocking] 1.1 step 5 says `claude -p` "writes nothing to the live install", but a Claude session writes its transcript under `~/.claude/projects`. Use `--no-session-persistence` or state the exception; the plan otherwise forbids touching the live `~/.claude`.
- [non-blocking] 6.1 starts after 1.1 only, and its `agent-headers.test.sh` checks the Antigravity runtime rule that lane 3 edits in 4.3. Have the test skip a missing `trigger` on that one file until 4.3 merges, or order it after 4.3.
- [non-blocking] D2-D4 review (not decided here). D2-A: safe if the temporary home is deleted afterwards; say so. D3-A: creates a private repo on the user's account and lets an Antigravity agent push to it; name the exact repo and the delete step in the question (the Post-landing list has the delete). D4-A is safe; D4-B is correctly flagged as able to add prompts. No recommendation is unsafe.

### Open questions

- Do the 13 test files pass under the read-only form? Only an unblocked one (`tests/branch-squash-guard.test.sh`) was tried, per the plan. 1.3 step 5 and 7.1 test it; if any need a write outside `/tmp`, the plan says to fix the test.
- Will `agy` accept a sign-in under a temporary `HOME` (D2)? Unverified; 1.1 tests it first.
