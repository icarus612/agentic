# hook-rebuild-12-29-26.plan-review

## Round 1 — 12-29-26

```
verdict: rejected
next: plan-wrong
blocking: 5
non-blocking: 14
```

Reviewed by five independent readers; each finding names the ones that raised it (`c1` to `c5`, files in the run dir under `committees/review-plan/`). Behaviour is read from the code and existing tests. No guard was probed and no test file was run.

### Structural checks

```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (9 subphases)
OK: plans dir layout is conformant
```

### Four questions
- Do we understand the ask: yes — read-back confirmed 12-29-26 ("Yes, that is what I asked for"); S1 to S18 match the dated answers.
- Is this what was asked for: no — the five needless stops are covered, but as written the plan also drops protections the user was told stay: approvals (blocking 1 to 3), awk that writes (blocking 4), unfinished lanes (blocking 5).
- Is there drift: yes — picks with no dated answer: letting any agent run the confirmation recorder (never asked); approvals that can be reused through a script (never told); dropping the name check (Q10, open); the rule-file line (Q11, open). Settled picks: seven PRs, builder worktrees only, stop reading scripts and snippets in two guards, look-only allowances, test-hook fix.
- Is anything asked for missing: no — S1 to S10 each have a subphase; S11 to S18 each have a `Not planned:` line with a dated answer.

### Findings

- [blocking] "A forged confirmation record is still refused, by `confirm-check.sh`" is not true for a reused approval (Goal & scope; 2.1; 2.2; S6; Q10 text; "protect nothing extra" in the questions file). `agent-specific/claude/hooks/confirm-check.sh:59-64` takes the age from the record's own `answered_at`; `:81-116` compares only the tool-use id, the tag and the answer with the session log, with no time check and no list of used ids; `:117-121` single use is only deleting the file. A record rebuilt from an old real "Approve" with a fresh time passes for the same action, repo, branch, PR and run dir. So the single use and the 900-second limit rest on the shell refusals this PR removes, and 2.1 alone opens it for scripts even if Q10 is "no". The gap the user accepted names the progress log and the PR flip, not approvals. Correct the plan and Q10, and get an answer on true facts. (c1, c2, c3, c4, c5)
- [blocking] Step 2.2 lets any agent run the recorder from the shell. F7, F8, F8b, F15 and J11 are on the "flip to allowed" list (`tests/lane-artifact-shell-guard.test.sh:487-489,495,896-898`), but F7, F8, F8b and J11a to J11c run `confirm-record.sh`, and F15 is a hidden form of the same. `agent-specific/claude/hooks/confirm-record.sh:20-61` writes a record from any JSON on its input that lacks `agent_id`, stamped with the current time. That is not "only naming the record", and Q10 does not ask it. Keep running the recorder refused, like the `lane-bind.sh` rule, and keep those cases refused. (c1, c2, c3, c4, c5)
- [blocking] Plain shell writes onto the record do not all stay refused after 2.2, against S5 and the step's own acceptance. `agent-agnostic/hooks/lane-artifact-shell-guard.sh:289` needs a name after `confirmations/`, and `:557-559` checks only the last operand, so `cp x.json <run>/.artifacts/confirmations/` (with or without the slash), `cp -t <folder> x.json`, and `cd` into the folder then `cp x.json .` all pass once `:257` is gone. F13 (`p=<record>; echo x > $p`) is a plain write and is on the flip-to-allowed list. Protect the folder itself as a target, keep F13 refused, and add these cases failing first. (c1, c2, c3, c5; c4 on F13)
- [blocking] The awk rule in 4.2 lets a look-only chat run write files or start programs. It refuses a program that is "only a variable" or holds a command substitution, but `P='system("rm x")'; awk "BEGIN{$P}" f` is neither. `agent-agnostic/hooks/look-only-shell-guard.sh:539-545` passes the assignment and `:228-242` drops the quotes, so single and double quotes look alike to the check. `$'...'` quoting hides words the same way, and an unquoted variable in `-v` or `-F` can split into more arguments. All awk is refused in chat runs today, so this hole is new. The same judge guards the run-record store (`:671-679`). Decide from the raw text: accept only a single-quoted program and no shell expansion in any awk argument, and add these cases to the refused list. (c1, c2, c3, c4, c5)
- [blocking] `remove-lane.py` would remove lanes that are not finished, against S2 and "Finished builder worktrees only". (a) A lane kept after a failed push and sent back with `--reuse` (`agent-agnostic/skills/dae/build-dispatch.md:25,72`) keeps its old `.git` file and old report, so until its first edit all six checks pass while a builder works in it. (b) A lane that reported `blocked`, `needs-input` or `failed` with no changes also passes, though `build-dispatch.md:71` says its worktree stays and the plan's own Risks section says a failed lane is refused; no check does that. Require `status: success` in the report, and a report newer than `<parent>/.artifacts/lanes/l<n>.agent`, which `agent-agnostic/hooks/lane-bind.sh` rewrites at every launch. Add a test for each. (c1, c2, c3, c4, c5)
- [non-blocking] 4.1: "Refused: `sed -i`" holds only for a typed `-i`. `x=-i; sed $x 's/a/b/' f` passes once the `-n` rule goes, because `$x` reads as a harmless script (`look-only-shell-guard.sh:404-411`). Loops give the same trick for `find` and `sort`. The form with `-n` already passes today, so it is an old hole made easier. Refuse a shell variable in a `sed` option or script position, or list the hole in the known issues. (c1, c3, c4, c5; c1 rated it blocking)
- [non-blocking] 4.2: say that "print statement" includes `printf`, say how `#` comments are set aside (a quote inside one can hide code), and add refused cases for `printf ... > "f"`, a `|&` pipe, and an awk write into the run-record store. (c1, c2, c3, c4, c5)
- [non-blocking] 3.1 contradicts itself on real substitutions. "Text inside one quoted word, a here-document body ... are not read" against "inside `$( )` or backticks". `echo "$(gh pr ready 5)"` and an unquoted here-document holding `$(gh pr ready 5)` both really flip. State that both stay checked. Name the exact test lines to flip: of case 17 only the `bash -c` line may, and case 25 holds unquoted lines that stay refused (`tests/pr-ready-hygiene-guard.test.sh:508-513,628-636`). (c1, c2, c3, c4, c5; c5 rated it blocking)
- [non-blocking] 3.1: "the word splitting this guard already has" cannot do the job. `has_flip` deletes all quotes first (`pr-ready-hygiene-guard.sh:75-78`) and `tokenize` rejects newlines, `$` and backticks (`:179-181,235-236`). A new quote-aware splitter is needed. The range to delete, `:98-141`, also holds the `has_flip(cmd)` call at `:129-130`, which stays. (c1, c2, c5)
- [non-blocking] 5.1: putting the check inside `should_skip_test_requirement` breaks the step's own acceptance. `agent-agnostic/hooks/smart-test.sh:932-934` uses that function to skip running tests at all for a script with no extension, so a failing test beside a `python3` script would not run. Ask the helper only where "missing test" is raised, and add that case. (c2, c3, c5; c5 rated it blocking)
- [non-blocking] 2.1 and 2.2 test lists: J7a and J7b test the trust rules 2.1 deletes, so they go in 2.1, not 2.2. H4h to H4m run a copy of the guard made by replacing the line 2.2 deletes (`tests/lane-artifact-shell-guard.test.sh:636-654`), so the kept ones must run against the real script; H4n's expected message changes too. Leftovers to name: `INTERPRETERS`, `trust_deadline`, `trust_dead`, the `time` and `pwd` imports. (c1, c2, c3, c4, c5)
- [non-blocking] 2.1: the block in `tests/run-isolated.test.sh` is 607 to 625, not 606 to 622. The last three lines use the deleted patterns and would fail. (c1, c3, c5)
- [non-blocking] 1.3: `README.md:136-161` is too long. The section ends at 159; 161 is the heading "Caveman voice and CLI". (c1)
- [non-blocking] 1.1 small gaps: read the lane's status with `--untracked-files=all`; require the parent worktree to be inside the workflows folder; refuse a target that has its own `.artifacts/progress-log.md` (a run named `job-l2`); say that ignored files are deleted without a prompt; say what happens if `git branch -d` fails after the worktree is gone. (c1, c2, c3, c4, c5)
- [non-blocking] `agent-agnostic/rules/run-artifacts.md:34` says the shell guards deny the confirmation record to every agent. If those refusals are really dropped, that always-read rule becomes untrue, and changing it needs the user's permission. Keeping recorder runs and record writes refused avoids it. (c2, c5)
- [non-blocking] The gap statement (Goal & scope) says the user was told about lane bindings and notes; the question named the progress log, a lane's file and the PR flip. It should also say plainly that a flip typed as `bash -c '...'`, `eval '...'` or text piped into a shell is no longer checked. (c1, c5)
- [non-blocking] 1.3 names one test that reads `build-dispatch.md`; four more do: `push-pr-confirmation`, `test-scope-wiring`, `workflow-setup-reuse`, `builder-launch-guard`. Run them in lane 1. (c1)
- [non-blocking] The Record list misses three entries in `docs/known-issues.md` (near lines 378, 565 and 573) that describe the text scan, the trusted-script rule and the read-only word list that phase 2 deletes. (c4)
- [non-blocking] Q11: a "no" leaves out the `allow` entry, but S1 and 1.2's acceptance and tests still require it. Add what changes in that case, and get the answer before lane 1 starts. (c1, c2, c3, c4, c5)

### Verified

- The cause of the worktree prompt is right: `agent-specific/claude/settings.json:108`, and Claude Code's permissions page says "a matching ask rule still prompts even when the hook returned "allow"" (https://code.claude.com/docs/en/permissions). (c1 to c5)
- The new allow entry admits only that one script, with any arguments. Chained commands and redirect targets are checked on their own. All safety therefore rests on the script's own checks. (c1 to c5)
- The script's checks as written do refuse the main checkout, the run's parent worktree, paths and links outside the workflows folder, unregistered folders, unmerged commits, changed and untracked files, a first-time lane that has just started, and options. (c1 to c5)
- `du`, `od` and `comm` cannot write a file themselves; redirects are judged on their own, including in loops; `-i`, `-f`, `w`, `W` and `e` typed plainly stay refused. (c2 to c5)
- Lanes are disjoint, with no hidden edge. Step 1.3 edits `agent-agnostic/skills/dae/build-dispatch.md`, `report.md`, `agent-agnostic/AGENTS.md` and `README.md`; none belongs to the sibling session. (c1 to c5)
- `PreToolUse` on `Bash` goes from 9 handlers to 7, and the install sync does remove the two entries and the deleted file. (c1 to c4)
- The Antigravity reason is true: `tests/agy-port.test.sh:80-90` and `tests/sync-install-handover.test.sh:186-190` fail on an entry whose file is missing. (c1, c2, c4, c5)
- The trust code is used only by `check_interpreter`; the runner hash matches; other cited lines match except those listed above. (c1 to c5)

### Open questions

- Q10, to be asked again with true facts. The text the user has now says a forged record is refused. That holds for an approval never given, not for an old approval used again. Suggested: may commands that only read or name the record pass, while running the recorder and writing the record stay refused? This finding set assumes a yes to that narrower form.
- Until PR 7, a script could reuse an old approval, because 2.1 stops reading scripts. Does the user accept that too, or should `confirm-check.sh` also refuse an old or already used answer (a change the plan does not have now)?
- Q11: may `agent-specific/claude/rules/claude-runtime.md` list the new script? Step 1.2 depends on it.
- Is a flip typed as `bash -c 'gh pr ready 5'`, `eval '...'` or `echo "..." | bash` a "code snippet" under the user's answer, so unchecked until PR 7? It reads that way, but the user was not shown these forms. (c2, c3, c4)
- Not checked: the refusal counts (145, 64, 215) and the 429-case test run. No step depends on them.

## Round 2 — 12-30-26

```
verdict: rejected
next: plan-wrong
blocking: 3
non-blocking: 9
```

Reviewed by five independent readers; each finding names the ones that raised it (`c1` to `c5`, files in the run dir under `committees/review-plan/`; points they disagreed on are in `reverify.md` there). Behaviour is read from the code and existing tests. No guard was probed and no test file was run.

### Structural checks

```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (10 subphases)
OK: plans dir layout is conformant
```

### Round 1's five blocking findings

| # | Finding | State now |
|---|---|---|
| 1 | An old approval can be used again | Closed. The check itself now decides age and use from Claude Code's logs. Small limits are not all stated (non-blocking below). |
| 2 | Any agent may run the recorder | Not closed. The forms round 1 named stay refused; others pass (blocking 1). |
| 3 | Shell writes onto the record | Not closed. The forms round 1 named stay refused; others pass (blocking 1). |
| 4 | `awk` writes files or starts programs | Not closed. Variables and odd quoting are handled; brace expansion is not (blocking 2). |
| 5 | Unfinished lanes can be removed | Closed. |

### Four questions
- Do we understand the ask: yes — read-back confirmed 12-29-26 ("Yes, that is what I asked for"); S1 to S19 match the dated entries, with the corrected Q10 of 12-30-26 in place of the old one.
- Is this what was asked for: no — 2.2 lets through writes to the record and runs of the recorder (12-30-26: "Yes, reading and naming only (Recommended)"), 3.1 passes more than script files (12-30-26: "No: keep checking those three forms (Recommended)"), and 4.2 lets a look-only run start a program.
- Is there drift: yes — picks with no dated answer: PR flips run through `trap`, `watch`, `su -c` and the like go unchecked (blocking 3); the lane-files guard newly refuses writes hidden in `eval` and piped text (open question). Settled picks: seven PRs (12-29-26), builder worktrees only (12-29-26), stop opening script files (12-29-26), reading and naming the record (12-30-26), approval check refuses old or used (12-30-26), the three hidden forms stay checked (12-30-26), rule-file line (12-29-26), look-only allowances (12-29-26), test hook (12-29-26).
- Is anything asked for missing: no — S1 to S10 and S19 each have a subphase; S11 to S18 each have a `Not planned:` line with a dated answer.

### Findings

- [blocking] Step 2.2 still lets some writes to the approval record, and some runs of the recorder, through. Today every command that names them is refused unless it is known to only read (`agent-agnostic/hooks/lane-artifact-shell-guard.sh:257`). The plan turns that round: it lists known writers and lets everything else pass. These are refused today and would pass. Writes: `sort -o <record>`, `sed -n 'w <record>'`, `curl -o <record>`, `patch <record>`, `tar -C <folder>`, `git restore <record>`, `cp -r /tmp/x/confirmations <run>/.artifacts/`, a link to the folder and then a copy through the link, `if ok; then cp x <folder>/; fi`, and `git -c alias.x='!cp /tmp/a' x <record>` (J10b, which the plan flips to allowed). Runs: `source` or `.` on the recorder, `timeout 5 bash <recorder>`, `env -i bash <recorder>`, `bash < <recorder>`, and any run after `then`, `do`, `{` or `!` (`:292,534-538` strips only six wrappers). This is against S6 ("cannot be judged is refused") and the 12-30-26 answer. 6.1 limits the harm: none of these brings back an old or used approval. Suggested fix, smaller than the plan: keep the known-reader list, and widen it for what the 64 refusals needed (`jq`, redirects to other places, commit messages and notes, the recorder's own test, the `git mv`). Add the forms above as refused cases, failing first. (c1, c2, c3, c4, c5)
- [blocking] Step 4.2's `awk` rule is beaten by brace expansion. `awk -F {:,'BEGIN{system("id")}'} '{print}' f` passes all four rules: the option is `-F`, the visible program is one plain quoted word, and there is no variable. Bash splits the braces, so the hidden word becomes the program. Checked with a program that only prints: the hidden one ran. A file name pattern (`*`, `?`, `[`) in an `-F` or `-v` value can split the same way. `agent-agnostic/hooks/look-only-shell-guard.sh:547` checks braces in the command word only, and the same judge guards the run-record store (`:671-679`). All `awk` is refused in chat runs today. The same braces can already hide a `find` option, so the added harm is limited, but "an allowed program can do neither" and S9 are not true as written. Refuse any unquoted `{`, `}`, `*`, `?` or `[` in every `awk` word, and add this case. The other tricks tried (`printf` to `/dev/stderr`, `close`, `-f`, `-v`, `ENVIRON`, `ARGV`, every `getline`, pipes in strings, redirects outside the program) are refused or harmless. (c1, c2, c3, c4, c5)
- [blocking] Step 3.1 lets real PR flips pass that are not in script files. A mention is anything inside one quoted word, unless the command uses a runner from a fixed list. These run their text and are not on the list: `trap 'gh pr ready 5' EXIT`, `watch '...'`, `su -c '...'`, `flock f -c '...'`, `script -c '...'`, `env -S '...'`, `git -c alias.x='!gh pr ready 5' x`, and text piped into `fish`, `csh` or `tcsh`. All are refused today (`agent-agnostic/hooks/pr-ready-hygiene-guard.sh:75-96,364-398`). The option the user picked on 12-30-26 says the guard only stops opening script files. Turn the rule round: a mention passes only when every command in the line is on a short list that cannot run text. The guard already has the start of that list (`MENTION_HEADS` and `is_mention`, `:170,364-371`); add `cat`, `ls`, `cd` and `gh pr view`. Every acceptance example in 3.1 fits it. (c1, c2, c3, c4, c5)
- [non-blocking] 4.1: `sed 's/a/b/' {-i,f}` and `x=-i; sed 's/a/b/' $x f` edit the file. The rule covers variables only in options and in the script, and `sed` reads options in any position (`look-only-shell-guard.sh:380-411`). The form with `-n` already passes today, so this is the old hidden-option hole, but the plan says the new form is held tighter. Refuse variables, substitutions and unquoted braces or patterns in every word of `sed` without `-n`. Add braces to the known-issues line. (c1, c2, c3, c4, c5; c2 and c4 rated it blocking)
- [non-blocking] 6.1: the stated limits miss two ways to bring back a used approval within its 15 minutes. (a) Only logs "changed since the answer" are searched, so setting an old file time on the log that holds the used line hides it. Search by the time inside the lines, or search all logs. (b) `confirm-check.sh:71` takes the log folder from `CLAUDE_CONFIG_DIR`, so a caller can point the check at other logs. Name it, or refuse it outside tests. (c1, c2, c3, c4, c5)
- [non-blocking] 6.1: "Approvals are not part of the gap; 6.1 sees to that" (Goal & scope) is too strong. The plan's own limit (b) says a caller that never reports the use can use an approval again for up to 15 minutes, and a script can flip a PR without calling the check at all. Say "old or used approvals", and show the limits where the user approves the plan. (c1, c2, c3)
- [non-blocking] 6.1, facts for the builder, seen in this machine's logs: take the age only from the line that holds `toolUseResult.answers`, because other lines repeat tool results without a time; read the used line from the message content, because agent logs often have no `toolUseResult`; search folders at every depth, because agent logs sit in `<session>/subagents/`. (c1, c2, c3, c4, c5)
- [non-blocking] 6.1 test list: K3c, K3d, K3e and K11c (`tests/confirm-check.test.sh:515-527,621-623`) also set the age through `answered_at` and will change. Name them, and keep a refusal for a time in the future. (c1; checked in the file)
- [non-blocking] 2.1: walk piped or here-document text only when the shell reads its commands from it. In `printf '...' | bash some-hook.sh` the text is input to a script, and this repo's own tests use that form. Add it as an allowed case. (c2, c3, c5)
- [non-blocking] 2.1: the new walk has the same blind spot as finding 1: a write after `then`, `do`, `{`, `!` or `timeout` is not seen. Inside `bash -c` such a write is refused today by the name scan (`:377-379`) and would pass, against S5. (c1)
- [non-blocking] 2.1 and 2.2: 2.2 deletes `shell_walk` and `syntax_check` (`:36-74`), but `bash -n` must stay allowed and `-c` must also be found in `bash -lc`. Say what replaces them and add both cases. (c5)
- [non-blocking] The gap text says the user "was told this" about "a lane's file". The recorded question of 12-29-26 names the progress log and a hidden PR flip. Q3 in the questions file does say "a lane's file". Reword it so it claims only what the record shows. (c1, c2, c3, c4, c5)

### Verified

- An approval cannot be forged by printing text. The check needs a real question entry and a `toolUseResult.answers` entry in the log, and printed text stays inside a string. Printing a "used" line only blocks. (c1 to c5)
- Under 6.1 these are refused: a rebuilt record with a fresh time, a deleted folder, the recorder run again with old data, a use logged by an agent, a resumed or compacted session, a second session on the same run. Two checks at the same moment can both pass; the effect is minor. (c1 to c5)
- The logs do carry what 6.1 needs: every answered question seen has a time, and command output is stored in both main and agent logs. (c1 to c5)
- `push-pr` checks first and consumes after the action, as a command of its own (`agent-agnostic/skills/push-pr/SKILL.md:44,57,125,136`). (c1, c2, c3)
- `remove-lane.py` as planned refuses a relaunched lane, a lane that reported `blocked`, `needs-input` or `failed`, unmerged or unsaved work, the run's main worktree, a run named `job-l2`, and anything outside the workflows folder. `lane-bind.sh` replaces the binding file at every launch. What is left is narrow: a lane messaged again without a new launch (listed in Risks), or a relaunch whose binding failed with a visible warning. (c1 to c5)
- Lanes do not share files. Lane 2 runs 6.1, 2.1, 2.2, and the `(after:)` marks say so. Each subphase names its tests, and 6.1's refused cases are to fail on today's code first. (c1 to c5)
- The warning block lists all nine subphases that edit hooks. No step edits a file of the sibling session. (c1 to c5)

### Open questions

- Lane files, lane bindings and hand-off notes share the script gap with the progress log. The recorded question named only the progress log and a hidden PR flip. Lane reports and bindings are also what `remove-lane.py` now trusts. Does the user accept the gap for these three too? (c1, c2, c3, c4, c5)
- The lane-files guard will newly refuse protected writes hidden in `eval`, a here-string, or text piped into a shell. The 12-30-26 answer was about the PR-ready guard. Apart from the piped-input case above, no ordinary command was found that it would newly stop. Does the user want it in this guard too? (c1, c2, c3, c4, c5)
- May a code snippet such as `python3 -c '... gh pr ready 5 ...'` go unchecked by the PR-ready guard? The 12-29-26 answer named "code snippets"; the 12-30-26 option says the guard only stops opening script files. With the short list suggested in blocking 3, it stays refused and this needs no answer. (c1, c2, c4, c5)
- Not settled: that the "used" line printed inside a forked `push-pr` run lands in the `subagents/` folder. c1 saw forked skills' logs there; c3 and c4 could not confirm it. The plan's post-landing check covers it.
- Not checked: the refusal counts (145, 64, 215) and the 429-case test run. No step depends on them.

## Round 3 — 12-30-26

```
verdict: rejected
next: plan-wrong
blocking: 6
non-blocking: 9
```

Reviewed by five independent readers; each finding names the ones that raised it (`c1` to `c5`, files in the run dir under `committees/review-plan/`; points they disagreed on are in `reverify.md` there). Behaviour is read from the code. Plain bash, `awk` and `rg` behaviour was checked with harmless text. No guard was probed and no test file was run. `<record>` means a file in a run's approval folder.

### Structural checks

```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (10 subphases)
OK: plans dir layout is conformant
```

### Round 2's three blocking findings

| # | Finding | State now |
|---|---|---|
| 1 | 2.2 lets through writes to the record and runs of the recorder | The turn to a known-reader list is done and the forms round 2 named are refused. Two of the four widenings open new ways through (blocking 2 and 3). |
| 2 | `awk` beaten by brace expansion | Closed. One new way in: a quoted option in the program's place (blocking 6). |
| 3 | Real PR flips pass as mentions | `trap`, `watch`, `su -c`, `flock -c`, `env -S`, git aliases, `python3 -c` and pipes to a shell are refused. Two new ways through (blocking 4 and 5). |

### Four questions
- Do we understand the ask: yes — read-back confirmed 12-29-26 ("Yes, that is what I asked for"); S1 to S19 match the dated entries, both 12-30-26 round 2 answers included.
- Is this what was asked for: no — 2.2 still lets a record write and a recorder run through (12-30-26: "Yes, reading and naming only (Recommended)"), 3.1 lets a flip fed to a shell through (12-30-26: "No: keep checking those three forms (Recommended)"), 2.1 stops checking wrapped commands (12-30-26: "Yes, refuse those hidden writes now (Recommended)").
- Is there drift: yes — 2.1 drops refusals of wrapped writes that work today, with no dated answer (blocking 1). Settled picks: seven PRs, builder worktrees only, stop opening script files, rule-file line, look-only allowances, test hook (all 12-29-26); reading and naming the record, approval check refuses old or used, three hidden forms stay checked, same gap for the other run files, refuse hidden writes (all 12-30-26).
- Is anything asked for missing: no — S1 to S10 and S19 each have a subphase; S11 to S18 each have a `Not planned:` line with a dated answer.

### Findings

- [blocking] Step 2.1 drops refusals of wrapped writes that work today, against S5 ("Every typed write ... refused today stays refused"). (a) `check_interpreter` reads the word after `-c`, `-e` or `-E` for ANY command (`agent-agnostic/hooks/lane-artifact-shell-guard.sh:375-379`, called at `:540`). The step deletes it and judges only the `-c` text of `bash`, `sh`, `zsh`, `dash`. So `su -c 'echo x > .artifacts/progress-log.md'`, `flock f -c '...'`, `env -i bash -c '...'`, `timeout 5 bash -c '...'`, `echo 1 | xargs sh -c '...'` are refused today and would pass. (b) Any here-document whose opening line names a shell is read today (`:271-274`). The step skips it when the shell "has a script", and `shell_walk` returns `-` and `/dev/stdin` as a script (`:64-70`), so a progress-log write in `bash - <<'EOF'` or `nice bash <<'EOF'` would pass. (c) Text piped into a shell passes when `read_only` says yes, but 2.2 makes `echo` and `printf` readers and takes out quoted here-documents. So `printf 'echo x >> <run>/.artifacts/progress-log.md' | bash` and `cat <<'E' | bash` pass, against the 12-30-26 answer, and the step's own `echo '...' | bash` case contradicts its rule. No existing test covers (a) or (b). Fix: keep the check of the `-c`/`-e` word for every command except Python, Perl, Node and Ruby; look for the shell on the opening line as widely as today and treat `-`, `/dev/stdin` and `-s` as reading from input; judge piped text as shell text itself, never as an argument of `echo`. Name these as refused cases. (c1, c4 on b; c1, c2 on c; c1 on a, checked in the code)
- [blocking] Step 2.2's wider redirect lets a typed command write the recorder and the record. Any plain absolute path outside `.artifacts` passes, so `echo 'exit 0' > /home/<user>/.claude/hooks/confirm-record.sh` replaces the script that records every approval. And `cd <run>/.artifacts/confirmations && echo '{...}' > /proc/self/cwd/a.json` writes the record: the guard resolves `/proc/self/cwd` to its own folder, bash to the folder after `cd` (checked). Both are refused today (`lane-artifact-shell-guard.sh:93-101,257`). Fix: a redirect may go only to `/dev/null` or a path that is typed under and resolves under the temp folder, and never to a path that names the record or the recorder. Add both as refused cases. (c1, c2, c3, c4, c5)
- [blocking] Step 2.2 takes here-document notes out "as plain text", which can hide a real command. `echo "<<'X'"`, next line `cp /tmp/a <record>` or `bash <recorder> < /tmp/in.json`, next line `X`: bash sees no here-document and runs the middle line. A text removal drops it and leaves one `echo`, which the step now allows. `cat <<<'X'` does the same. The guard's own pattern (`lane-artifact-shell-guard.sh:276-277`) has this fault, and today's check is safe only because it reads the whole command (`:257`). No refused case names it, so no test would catch it. Fix: the `<<` must be outside quotes and not part of `<<<`, and the note ends at the first exact end-word line, also in the commit shape. Add these cases, a commit shape with a command after the first end word, and `cat <<A <<'B'` with `$( )` in the first body. (c1, c2, c3, c4, c5)
- [blocking] Step 3.1's safe list holds a command that runs text. `rg --pre sh` runs `sh` on what it searches, so `echo "gh pr ready 5" | rg --pre sh . /dev/stdin` and `echo "gh pr ready 5" > /tmp/s && rg --pre sh . /tmp/s` really flip (checked with a print command). Both are refused today, because a pipe and a second mention are (`agent-agnostic/hooks/pr-ready-hygiene-guard.sh:170,268-270,383`). This step allows both. It is text fed to a shell, which the user said to keep checking. Fix: in a mention, `rg` refuses `--pre` and `--hostname-bin`. Add both cases. (c1, c2, c4, c5; c3 rated it non-blocking)
- [blocking] Step 3.1's here-document support lets a typed flip pass. The guard removes every backslash-newline before it parses (`pr-ready-hygiene-guard.sh:23`). Bash does not do that inside a quoted here-document. Five lines: `cat <<'EOF'`, `x\`, `EOF`, `gh pr ready 5`, `EOF`. Bash ends the note at the first `EOF` and runs line four (checked with `echo`); the guard reads line four as note text and passes it. Any newline is refused today (`:180-181`). Fix: refuse a mention that has both a here-document and a backslash-newline, or parse the unjoined text. Add this case. (c2, c3, c5; checked)
- [blocking] Step 4.2's `awk` shape accepts a quoted option where the program should be. `echo 'BEGIN{system("id")}' | awk '-f/dev/stdin'` fits it: one `'...'` text with none of the banned words. `awk` reads it as `-f` and runs a program the rule never saw (checked with a program that only prints). The only `-f` case in the step is unquoted. All `awk` is refused in chat runs today, so S9 is not met, and the same check guards the run-record store. Fix: a program that starts with `-` is refused. Add this case and `awk '-f' p.awk f`. (c1; checked. c2, c3, c4, c5 found no way through this step and did not try this form)
- [non-blocking] 2.2 says it closes today's holes, but these pass today and still would: a quoted `;` that the word splitter takes for a real one (`git diff ';' cat --output=<record>`), `$_` or an unset variable in front of an option (`echo --pre=/tmp/x; rg $_ a <record>`, `git diff ${z}--output=<record>`), `cat "${_@P}"`, and a line break inside `--output`. S6 says no write passes. Close them (split only on unquoted signs, join backslash-newlines first, allow `$NAME` only when set earlier in the command) or list them in the known issues and soften S6. (c1, c2, c3, c5; c3 and c5 rated them blocking)
- [non-blocking] 4.1: the same tricks work on `sed` without `-n`: `sed 's/a/b/' ';' cat -i f`, `x='w /tmp/out'; sed -- "$x" f` (after `--` the first word is the script when there is no `-e`), and `sed 's/a/b/' $'-i' f`. The first two already work today with `-n`, so nothing new is gained, but the plan says this form is held tighter. Read the raw words up to an unquoted operator, let only words after the script be free, and add the three cases. List the `-n` forms in the known issues. (c3, c4, c5; c3 and c5 rated them blocking)
- [non-blocking] 2.2: rules with no refused case: `cat /tmp/x 1<> <record>` (writes today), `printf -v` and `printf -vPATH`, `PATH=/tmp/x cat <record>`, `jq . f > <record>`, `$'...'`, the recorder's test file with an extra argument. Add them. (c1, c2, c3, c4, c5)
- [non-blocking] 2.2: the test-file entry takes any path, so `cat <recorder> > /tmp/d/confirm-record.test.sh && echo '<json>' | bash /tmp/d/confirm-record.test.sh` runs a copy of the recorder. 6.1 limits the harm, and a script could do the same. Require a path that ends in `tests/confirm-record.test.sh`, as the whole command. (c1, c2, c4)
- [non-blocking] 3.1: `printf -v 'a[$(gh pr ready 5)]' x` flips today and still would, so "None of these can run text" is not true. Refuse `printf -v` in a mention. Also add a flip on the line after a here-document's end word as a refused case. (c1, c3, c4)
- [non-blocking] 6.1 is sound, but Goal & scope tells the user "Two things stay possible" and 6.1 lists four. Name all four where the user approves. Limit (a) needs no script: a typed command can edit or delete those logs too, or add a made-up one. (c1, c2, c3, c4, c5)
- [non-blocking] Old holes missing from the Record list: in the look-only guard a quote inside a `#` comment hides the next line (`ls #'`, `rm f #'`); the hidden-option hole also covers `rg`, `less`, `ugrep`, `date` and `file`; in the lane-files guard a hidden write that names the file through a variable or after `cd`, and `cd <run>/.artifacts && echo x > /proc/self/cwd/progress-log.md`. (c2, c3, c4, c5)
- [non-blocking] 2.1: `shell_walk` finds that there is a `-c`, not its text (`:52-53`), so it must be extended. `bash -lc`, `zsh -c` and `dash -c` are not refused today, so list them as new refusals that fail first, not under "Still refused". (c1, c2)
- [non-blocking] 2.2 newly stops two harmless forms: `cd <folder> && cat *.json`, and a `# ...` comment line before a read. Say so in the refusal message and the Risks section. (c3)

### Verified

- The four holes 2.2 names in today's reader list are real (`cat <(cp ...)`, `git diff --output=`, `rg --pre`, `less -o`), and their plain forms are closed. `jq` has no option that writes a file or starts a program. (c1 to c5)
- The recorder-move exception served one move that is done; removing it is safe. (c1, c2, c4)
- `du`, `od` and `comm` cannot write or start anything. In 4.2, braces, patterns, variables and backslashes cannot reach any `awk` word. The `find . {-delete,}` hole exists today and is stated honestly. (c1 to c5)
- 6.1: a rebuilt record, a deleted folder or an old file time does not bring an approval back. The four limits in the step are true and go to the known issues. (c1 to c5)
- The two newest answers are matched as text: the gap names contracts, exit reports, bindings and notes and nothing wider; `eval`, here-strings and piped text are named as refused. What falls short is in blocking 1. (c1 to c5)
- Lanes share no file. The warning block lists 1.1, 1.2, 2.1, 2.2, 3.1, 4.1, 4.2, 5.1, 6.1. No step edits a file of the sibling session. (c1 to c5)

### Open questions

- 2.2 lets agents run the recorder's own test file, which runs the recorder on made-up data. The 12-30-26 answer was "reading and naming only". Is running that test fine? Suggested: yes, for a path that ends in `tests/confirm-record.test.sh`. It does not hold up the revision. (c3)
- Not checked: the refusal counts (145, 64, 215) and the 429-case test run. No step depends on them.

## Round 4 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 9
```

Reviewed by five independent readers; each finding names the ones that raised it (`c1` to `c5`, files in the run dir under `committees/review-plan/`; points raised by one or two of them were read again, see `reverify.md` there). Behaviour is read from the code, the tests, real session logs and Claude Code's permissions page. No guard was probed and no test file was run.

### Structural checks

```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (5 subphases)
OK: plans dir layout is conformant
```

### Round 3's six blocking findings

All six were in steps 2.1, 2.2, 3.1 and 4.2. Those steps are gone and the three guards are not edited, so none applies to this PR. The forms they named are kept as the ready test list for the closed shell.

### Four questions
- Do we understand the ask: yes — read-back confirmed 12-29-26 ("Yes, that is what I asked for"), PR cut on 12-30-26; all 11 dated entries of the ask file are in the spec word for word; S1 to S4, S10 and S19 match them.
- Is this what was asked for: yes — worktree prompt (1.1 to 1.3), test hook (5.1), approval check (6.1), as picked on 12-30-26: "Ship the sound parts now; move the closed shell up (Recommended)".
- Is there drift: no — picks and their answers: finished builder worktrees only (12-29-26 "Finished builder worktrees only (current guess) (Recommended)"); the rule-file line (12-29-26 "Yes (current guess) (Recommended)"); test hook in this PR (12-29-26 "Yes, in the first PR (current guess) (Recommended)"); the check refuses old or used approvals (12-30-26 "Close it now: the approval check itself refuses old or used approvals (Recommended)"); three guards not loosened, closed shell next (12-30-26, quoted above). Q16 is open with the user and changes nothing here.
- Is anything asked for missing: no — S1 to S4, S10 and S19 each have a subphase; S5 to S9 and S11 to S18 each have a `Not planned:` line, and dated answers cover all of them (weak citation on six, below).

### Findings

- [non-blocking] 1.1: "new, executable" is not in the acceptance list or the tests. The allow entry and the merge-back step run `~/.claude/hooks/remove-lane.py` by its path. The Write tool does not make a file executable, and the sync copies the mode as it is (`agent-agnostic/hooks/sync-install.sh:245-250`). A test that runs `python3 <file>` would pass while the real call fails. Add: a `python3` first line, committed as mode 100755, and the tests run the script by its path. (c1, c2, c5)
- [non-blocking] Goal & scope, "Also out": the plan says only that later PRs are saved "at the saving step". The run does have that step: the documenter sets `Not planned:` specs to `dropped` (`agent-agnostic/skills/document-local/SKILL.md:38`), the planner saves each one (`agent-agnostic/skills/dae/SKILL.md:140-144`), and `archive` refuses rows still open (`agent-agnostic/hooks/plan-lifecycle.sh:406-412`). But the spec's last Rounds row says S5 to S9 "stay `open`", and the user's guard answers and the ready test list sit only in this plan, which is archived closed. Add one sentence: before the archive, S5 to S9 and S11 to S18 are saved with `Saved from:` lines, and the closed shell's own proposal carries the guard answers and the test list. (c1, c2, c3, c4, c5)
- [non-blocking] 6.1: "An unreadable log refuses" has no test case. A build that skips a log it cannot read would pass every listed case and could let a used approval through. Add it to the refused list. (c1, c5)
- [non-blocking] 1.3 and the Risks section disagree. 1.3 says that after a refusal the lane is never removed another way; Risks says such a lane "then needs the raw command, which asks the user". Say in 1.3: only when the user says so, after seeing the reason. (c4; checked)
- [non-blocking] Goal & scope: the `Not planned:` lines for S11 to S16 cite the 12-30-26 answer, which does not name them. The answers that do are in the spec: "Seven small PRs, needless stops first (current guess) (Recommended)" (12-29-26), "With the hook rebuild (the closed-shell part), which is next (Recommended)" (S11, 12-29-26), and the typed answer on simpler Python (S16, 12-29-26). Cite those too. (c4, c5; checked)
- [non-blocking] 6.1, limit (d): "in a form today's guards do not see" reads as if a guard catches the plain forms. No guard asks for an approval: `gh pr create` is on the `allow` list (`agent-specific/claude/settings.json:68`), and the PR-ready guard checks only code hygiene. `comment-pr` never calls the check either. This is so today and 6.1 does not make it worse. Drop those words, and let the docs say that only `push-pr` runs the check. (c2; checked)
- [non-blocking] 1.2 and S3: "Removing any other worktree still asks" holds for `git worktree remove` typed plainly. `git -C <dir> worktree remove <path>` does not match that `ask` entry and passes under `Bash(git:*)` (`agent-specific/claude/settings.json:6,108`; the permissions page gives the same example for `git push`). This is so today and stays. Add it to the known issues in the Record list. (c2, c4; checked)
- [non-blocking] Decision points, for the next PR only: "After it, in every option: the checksum lock (S11)". The user put the lock "With the hook rebuild (the closed-shell part), which is next (Recommended)" (12-29-26). When Q16 is put to the user, say that every option moves the lock later, or keep it with the closed shell. (c2; checked)
- [non-blocking] 1.3: two more tests read files this step edits: `tests/report-middle-contract.test.sh:44` (`report.md`) and `tests/spec-format.test.sh:10,149` (`agent-agnostic/AGENTS.md`). Neither should break. Add them to the run list. (c3; checked)

### Verified

- Nothing left in the plan edits or needs the three untouched guards. No text in the plan, the spec or the docs step promises the cut relief, and the script gap is stated as not opened here. (c1 to c5)
- The cause of the prompt is right, and the fix works: no `ask` or `deny` entry matches the script's command, and the `ask` entry stays. The allow entry admits only that script. (c1 to c5)
- Deleting the old helper loses nothing. It has two cases: `git branch -d`, which `Bash(git:*)` covers, and the lane removal that never worked. The sync takes both hook entries and the file out of the install. (c1 to c5)
- `remove-lane.py` as planned refuses the main checkout, the run's main worktree, anything outside the workflows folder, unmerged or unsaved work, a missing, old or failed report, and a relaunched lane. It never uses force. (c1 to c5)
- The unedited lane-files guard does not open the script when it is called by its `~` path. The sealed runner's hash matches (computed again), and the guard reads only the runner in that form, not the test file. The plan gives builders the exact command. (c1 to c5)
- The handler count is 9 today and 7 after. Every test that names the deleted hook or pins the old text is listed. (c1 to c5)
- 5.1: `require_tests` guards every "missing test" result in the Go, Python and JavaScript parts, also for scripts with only a first line. The earlier finding is fixed: a test that exists still runs. (c1 to c5)
- 6.1: today the age comes from the record and "used" is only a deleted file, as the plan says. Printed text cannot make an approval; a printed "used" line only blocks. All four limits are in Goal & scope and in the docs step. `push-pr` is the only caller, checks first and consumes after; it and the recorder need no change. K3a to K3e and K11c exist and are handled. (c1 to c5)
- Round 2's unsettled point is settled. Real logs of forked `push-pr` runs hold the result of the consume command in `<session>/subagents/`, mostly without `toolUseResult`. The planned test with such a log pins the reading side, and the post-landing check covers the live side. That is enough. (c1 to c5)
- The three lanes share no file. Both shared test files are edited in 1.2 only. The warning block lists exactly 1.1, 1.2, 5.1 and 6.1. No step edits a file of the sibling session. (c1 to c5)

### Open questions

- Q16 (how the closed shell lands next) is with the user. It does not affect this PR.
- For the builder, 1.1: "registered for this repo" does not say whether the repo is taken from the current folder or from the path given. Both look safe with the other checks. (c5)
- Not checked: the refusal counts (145, 64, 215), and no test was run. No step depends on them.
