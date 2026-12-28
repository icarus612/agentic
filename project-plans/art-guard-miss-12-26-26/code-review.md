# code-review

## Round 1 — 12-26-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 3
```

### Findings

- [blocking] agent-specific/claude/hooks/art-approval-guard.sh:431-432 (1.1). The digit drop pops ANY digits-only word before a redirect, not only an attached fd (`2>&1`). The lexer cannot tell `2>&1` from `2 >out`, and in the second form the 2 is a real argument. Dropping it shifts pairing: `git commit -m 2 >out b.png` becomes [commit -m b.png], so `-m` swallows `b.png` and the pathspec is lost. Git itself still commits b.png alone. The guard then judges only the staged set and skips the working-tree b.png. Run in a scratch repo with an intent-to-add b.png: `git commit -m x >out b.png` BLOCKS, `git commit -m 2 b.png` BLOCKS, `git commit -m 2 >out b.png` PASSES, as does `git commit -m "2" > out b.png`. This is a new pass path; the unfixed guard blocks it. By code reading, the same pop also eats a real PR number in the ready-flip command: a PR number before a redirect (for example `7 >/dev/null`) is lost and the flip is judged as the branch's PR (selector ""). I could not run that one: the live ready-guard refused my probe text, and I did not reword it. Treat it as code-derived. Fix: drop the digit only when the redirect token is attached to it with no whitespace, using the raw text (for example a regex on `(?<!\w)\d+(?=[<>&])` before lexing) or have the lexer mark adjacency. Add tests for `-m 2 >out b.png` and the PR-number case.
- [non-blocking] Same lines. In the other direction (a real digits-only path before `>`, such as `git commit -m x 2 >out`) the drop only widens the check to the whole stage, so it fails closed. `{fd}>f`, `&>`, `>|`, `<<<` and heredocs do not pop a word that mattered; `{3}` is kept and already forces the check-everything path. Quoted digits are lexed as plain words and share the blocking defect.
- [non-blocking] 1.2 (check_commit): verified it only adds blocks. Narrowing now needs `ls-files -- paths` to match something. Before, an unmatched pathspec narrowed to an empty set and passed; now it judges the whole stage. A matching pathspec narrows as before. A failed ls-files fails closed (matches False). Test 50j covers it.
- [non-blocking] Tests 50-51 (14 cases): real evidence for the fd forms. The builder reports a red run against the unfixed guard (12 fail, 175 pass). Because the builder wrote the fix and the tests together (named deviation), none of them probes the fix's own over-reach: no case has a digits-only word that is a real argument before a spaced redirect with a path after it. That gap is how finding 1 got through.

### Tests

Cited, nothing re-run: progress-log Tests section, newest green record at 4b61306 = head: tests/art-approval-guard.test.sh 187/0, tests/art-list-approval.test.sh 24/0, tests/art-approval-scale.test.sh 9/0, plus the red run at 9163d6f. Those pass because no case exercises the blocking finding. My probes ran the hook scripts directly on scratch repos in the scratchpad and changed nothing in the worktree.

### Open questions

- None blocking. Is the ready-flip PR-number case in scope for the fix? It needs a test route that the live ready-guard accepts.

## Round 2 — 12-26-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 2
```

### Findings

- [blocking] agent-specific/claude/hooks/art-approval-guard.sh:414 (1.1). The new regex runs on text that still holds quoted words, so it rewrites the inside of a quoted or single-quoted argument. A real image file named `a 2>b.png` (tracked or intent-to-add, modified in the working tree) is a legal pathspec. Probe in a scratch repo with `a 2>b.png` added with `git add -N`: the unfixed guard (main) BLOCKS `git commit -m x "a 2>b.png"` and `git commit -m x 'a 2>b.png'`. The head guard PASSES both, with or without a trailing `2>&1`. The lexer sees `a >b.png`, which matches no file, and the real working-tree image is never judged. This is a new pass path that the fix introduced, in a guard that must fail closed. Escaped form `a\ 2\>b.png` and the control `"a 2 >b.png"` behave the same as before. Fix: apply the strip only to unquoted text (do it in a quote-aware pass, for example inside `collapse` or a small scanner that skips quoted spans), and add a test with a quoted path holding ` 2>`.
- [non-blocking] Round 1's blocking finding is closed. My Round 1 probes now all BLOCK: `-m 2 >out art/b.png`, `-m "2" > out art/b.png`, `-m x 2 >out art/b.png`, `-m x 2>|out art/b.png`, `&>out`, `2<<<foo`, `2<(true)`, `a=2>x`, `X=2>o git commit ...`, `;2>&1 git commit ...`. The ready-flip PR-number case is covered by 53/53b (PR 7 viewed).
- [non-blocking] Over-reach checks that held: `art/b.png2>&1` stays untouched (digits do not start the word), `a=2>x` stays untouched (`=` is not a word start), `$(...)` bodies get the same strip when re-fed and heredoc bodies pass through the same path, so they judge the same text the shell runs. 52g (a real staged file named `2` narrows and passes) is correct: git commits only that pathspec, the image is not in the commit, and it is not a pass path.

### Tests

Cited, nothing re-run: progress-log Tests section, newest green record at head 4e237c8: tests/art-approval-guard.test.sh 197/0, tests/art-list-approval.test.sh 24/0, tests/art-approval-scale.test.sh 9/0, plus the red run against the 4b61306 guard (4 failed of 197). No test covers the blocking finding, which is why they pass. My probes ran the hook scripts directly on scratch repos in the scratchpad and changed nothing in the worktree.

### Open questions

- None.

## Round 3 — 12-27-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 6
```

### Findings

- [non-blocking] Round 1 and Round 2 findings are closed by cases that fail without the fix. 52a (`-m 2 >out art/old.png`) and 52b (`-m "2" > out art/old.png`) assert BLOCK with needle `old.png` in a repo whose staged set holds no image, so a lost pathspec shows as a pass. 53b asserts the ready-flip views PR 7, not the branch PR. 54..56 (quoted pathspec holding ` 2>`, with and without a trailing `2>&1`) assert BLOCK with needle `b.png`. The exit report shows the 4e237c8 guard failing 4 of 221, which fits those four families. Nothing here was re-run by me; the cases and their needles were read in tests/art-approval-guard.test.sh:396-408, 547-555 and the 54..56 block.
- [non-blocking] Reading `strip_fds` (art-approval-guard.sh:358-389): a digit run is dropped only when unquoted, at a word start (file start, whitespace, or `; & | ( )`), and directly followed by `<` or `>`. That matches how the shell forms an fd number. `\2>f`, `{2>f`, `!2>f`, `x=2>f`, `${V}2>f`, `$__SUB__2>f`, `"a"'b'2>x` are all left alone, as the shell leaves them. Quoting mirrors `collapse`: single quotes have no escapes, double quotes and `$'..'` honour `\`, `$"..."` falls to the double-quote branch. `$(..)` and backtick bodies are replaced before the scan and scanned on their own when re-fed. A real argument cannot vanish: a spaced `2 >f` is never touched (52f, 92). Unterminated quote and trailing backslash hit the shlex ValueError and the fallback split, which keeps the leftover `>&1` as an extra word. That only widens or narrows to the whole stage, so 90a/90b fail closed. 90a/90b derivations are right: the real shell errors, the guard still sees the commit and judges art/old.png.
- [non-blocking] Contract derivations: all checked against bash grammar and hold, one slip. R9 says `$((2>1))` as a pathspec is the word `0`. Bash gives `1` (2>1 is true). It matches nothing either way, so the verdict is unchanged. In the guard the arithmetic body is collapsed to `$__SUB__`, which `expand` turns into an unresolved word, and the re-fed body `(2>1)` is a harmless subshell with a redirect to a file named `1`. Fail closed.
- [non-blocking] Separator split in Shell.feed (lines 463-478): the token prefix before the first `<` or `>` is now flushed as a separator instead of being dropped with the redirect. Walked each shape: `;>out` and `;2>&1` give `;` then skip; `&&>out` keeps one `&` and flushes; `|2>&1` gives `|`; `&>out`, `&>>out` and `;&>out` strip the redirect `&` and leave `;` or nothing; `>&`, `>|`, `>>`, `<<<` give an empty prefix and just skip the target; `;;` and `|&` and a lone `&` have no redirect and flush as before; `)>f` flushes and pops the cwd stack; `(>f` now pushes it where before the push was lost, so `(` and `)` balance. Only a token with a non-empty prefix before a redirect changes behaviour, and what changes is that a segment is flushed that used to run on into the next command.
- [non-blocking] Other subcommands (push, add, gh pr create/ready/merge) share `feed`, so they inherit the split. The only change for them is a correct flush at a glued separator, which can only expose a command that was merged into its neighbour before. I found no shape where it joins or hides a command. Tests 51/53 for gh still use the same path and pass.
- [non-blocking] Old pass path, same on main, not introduced here: `<(` and `>(` give an empty prefix, so `skip` swallows the first word of the process substitution. By reading, `cat <(git commit -m x art/b.png)` drops `git`, then `commit -m x art/b.png` reaches `)` as a segment whose head is `commit`, which is not git. I did not probe it. If wanted as a follow-up, a builder test case: that command in a repo with an unapproved image, expected BLOCK. Out of scope for this diagnosis (the miss was the fd redirect); I would list it in the known-issues entry rather than hold this PR.

### Specs vs evidence

Read spec.md against the cases: the fd forms (50, 50b..50m, 63a..63f), quoted and escaped paths (54..60, 65, 72..77), expansions and compound syntax (78..84), separators and newlines (85..86), comments and heredocs (87..89), fail-closed (90a, 90b), and ready-flip (51, 53, 53b) each have a named case that asserts the verdict. No spec row lacks evidence.

### Open questions

- None blocking. Does the user want the `<(`/`>(` shape logged as a known issue?

### Tests

Cited, nothing re-run: progress-log Tests section, newest green record at e908b58 = head (`git diff --name-only C..HEAD` empty): tests/art-approval-guard.test.sh 269/0, tests/art-list-approval.test.sh 24/0, tests/art-approval-scale.test.sh 9/0. Exit report's three-guard table (sealed runner): main 243 pass / 26 fail, f72fd26 266/3, final 269/0, no case blocked by main and passed by the final. No probe scripts were written or run by me.
