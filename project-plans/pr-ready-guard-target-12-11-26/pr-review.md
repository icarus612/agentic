# pr-review

## Round 1 — 12-11-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 3
```

Severity profile: none supplied. Checks: verify-run-scope.sh OK (9 files claimed); origin/main is an ancestor of HEAD; both new test files pass (94 and 43 passed, 0 failed); scanner on this branch's own diff is clean.

### Findings

- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (embedded python selector loop, the `elif not sel: sel = a` branch). With `punctuation_chars=True`, redirections tokenise into fragments that are taken as the PR selector. Probed with a stub `gh` logging argv: a ready flip with no selector and a trailing stderr redirect makes the guard run `gh pr view 2`; with a stdout redirect to a file it runs `gh pr view >`. The flipped PR (current branch) is therefore never scanned. If PR #2 exists and is clean, the guard exits 0 and the flip passes unscanned; this is the original wrong-target defect in a very common spelling. Evidence: probe script output `cmd=[... 2>&1] ... gh-calls=[pr view 2 ...]`. Fix: drop redirection tokens (and the fd number glued to them) before selector parsing, and add a test case.
- [non-blocking] docs/pipeline.md and docs/known-issues.md say `cd` is "tracked only as a leading `cd`". The code tracks every `cd` segment in order across the whole command (including after `&&`), so the limit is overstated. Not wrong in a harmful direction; reword to what the code does (plain `cd <dir>` segments only; `cd -`, `pushd`, subshells and `git -C` are not followed).
- [non-blocking] Same selector loop: other non-flag tokens (for example a `|` pipeline is handled, but `>`/`<` operators are not in OPS) are treated as the selector. The fix to the blocking finding should cover all redirection operators, not only `2>&1`.
- [non-blocking] Docs claims checked against code and holding: `--gh-repo` / `--remote` requirements and `--scope comments` rejection (check-diff-hygiene.sh), failed `gh` lookup exits 2, `HOST/OWNER/REPO` passthrough, `done` sentinel fail-closed, missing scanner blocks, scanner exit 2 blocks, `--help`/`--undo` pass, pre-filter misses `VAR=1 cmd`, `$(...)`, `bash -c`. Installed copies unchanged until sync-install.sh (D-decision as planned). No action.

### Open questions

- None.

## Round 2 — 12-11-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 1
```

Severity profile: none supplied. Checks: origin/main fetched and is an ancestor of HEAD; tests/pr-ready-hygiene-guard.test.sh passes (139 passed, 0 failed); verify-run-scope.sh result recorded below.

### Findings

- [resolved] Round 1 blocking finding (redirection fragments taken as the PR selector). `drop_redirects` in the embedded parser (pr-ready-hygiene-guard.sh) now removes the fd-marked number token, and each redirect operator plus its target, before selector parsing; the pre-filter matches anywhere on the line. Test case 14 (leading redirect) asserts `pr view 7` is called and nothing matching `/dev/null` is. Fixed.
- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (parser `for seg in segments(tokens)` loop, `if seg[:3] != ["gh", "pr", "ready"]: continue`, and the `while read` loop that follows). A flip written as `bash -c '<flip>'`, `$(<flip>)` or `VAR=1 <flip>` now passes the pre-filter but yields NO record: the parser emits only `done`, `records` ends in `done` so the parse-failure block is not taken, the per-record loop does nothing, `blocked` stays 0, and the guard exits 0. The flip is LET THROUGH UNSCANNED (fail-open). The only fail-closed paths are a shlex ValueError (kind `bad`), a `$`/backtick in the selector or repo, a malformed `-R`, a failed `gh pr view`, and scanner errors; none cover "pre-filter matched but no segment was recognised as a flip". The round 1 code-gate fix stated "no record for a pre-filter-matched real flip blocks", but no such check exists in the guard. The new docs (docs/pipeline.md ~L266, docs/known-issues.md ~L125) say these forms are "not seen", which is accurate but describes a bypass, not a block. Evidence is from reading the code; my attempt to run a stub-`gh` probe was denied by the sandbox classifier, so the exit code was not observed. Fix: after parsing, if the pre-filter matched and no record other than `done` was produced, block with an "unresolvable invocation" message (or emit a `bad` record for any segment that contains the flip phrase but does not begin with it, excluding quoted-only text such as `echo "<flip>"` if that must keep passing). Add test cases for `bash -c`, `$(...)` and `VAR=1` forms. Then reword the docs to say these forms are blocked, not unseen.
- [non-blocking] The two docs wordings for cd tracking (every plain `cd <dir>` segment, in order) and the pre-filter now match the code. The long line at docs/pipeline.md ~L267 wraps awkwardly; cosmetic only.

### Open questions

- If `echo "<flip>"` and other quoted-only mentions must keep passing (plan case 1), should the block key on an unquoted occurrence only? That is a design choice for the fix; either answer closes the finding.

## Round 3 — 12-11-26

```
verdict: rejected
next: impl-wrong
blocking: 2
non-blocking: 2
```

Severity profile: none supplied. Checks: origin/main is an ancestor of HEAD; verify-run-scope.sh: "OK: all 10 changed files claimed by 1 exit report(s) or harness-owned". Probes run by script file against the branch guard (`rc=0` means let through), with a cwd that has no PR.

### Findings

- [resolved] Round 2 blocking finding for the direct forms: `bash -c`, `bash -lc`, `sh -c "cd x && ..."`, `--login -c`, `-x -c`, `env FOO=1 bash -c`, `timeout 5 <flip>`, here-doc and here-string payloads, and `x="<flip>"; $x` all block (rc=2).
- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (`strip_prefixes`, `shell_payload`, and the backstop in the `seg[:3] != [...]` branch). A real flip still passes unscanned (rc=0) when a wrapper or shell carries options before `-c`. The backstop skips any segment where a single token (the quoted `-c` payload) contains the phrase, and `shell_payload` only recognises the shell at `seg[0]` with `-c` before any non-dash word. Observed rc=0 for: `sudo -u root bash -c "<flip> 5"`, `timeout 5 bash -c "<flip> 5"`, `nice -n 5 sh -c "<flip> 5"`, `env -i bash -c "<flip> 5"`, `bash -o pipefail -c "<flip> 5"`, `echo 5 | xargs -I{} sh -c "<flip> {}"`, and `find . -exec sh -c "<flip> 5" \;`. These are the same fail-open class as round 2, just with an option-bearing wrapper. Fix: do not skip on "single token contains the phrase" unless seg[0] is a known non-executing word (`echo`, `printf`, `git commit`, etc.), or recurse into any quoted token that contains the phrase when the segment contains a shell name or `-c`; also make `shell_payload` scan all args for a shell followed by `-c` rather than only seg[0], and skip leading option arguments (`-o name`).
- [blocking] docs/known-issues.md (Status paragraph) and docs/pipeline.md (Parsing bullet): both state that "any other segment still containing the phrase (including wrappers with options, such as `sudo -u`) blocks as unresolvable". The probe above contradicts it: `sudo -u root bash -c "<flip> 5"` returns rc=0. The claim holds only when the phrase is unquoted across separate tokens (`sudo -u root <flip>` blocks). Reword once the code is fixed, or narrow the claim to what the code does.
- [non-blocking] Pipe-to-shell and process substitution (`echo "<flip> 5" | bash`, `source <(echo "<flip> 5")`) pass (rc=0). These are indirect spellings; either block a segment piped into a shell, or list them under the known limits in docs.
- [non-blocking] A backslash-newline split (`gh pr \` newline `ready 5`) defeats the pre-filter, so the guard exits 0 before parsing. Normalise `\`+newline to a space before the pre-filter and the tokeniser, or list it as a known limit.

### Open questions

- None. The quoted-mention question from round 2 is answered by the implementation (quoted non-executing mentions pass: `echo "<flip>"` and `git commit -m "<flip>"` return rc=0); keep that behaviour when closing the findings above.

## Round 4 — 12-11-26

```
verdict: rejected
next: impl-wrong
blocking: 4
non-blocking: 1
```

Severity profile: none supplied. Checks: origin/main fetched and is an ancestor of HEAD; verify-run-scope.sh: "OK: all 10 changed files claimed by 1 exit report(s) or harness-owned"; tests/pr-ready-hygiene-guard.test.sh passed=429 failed=0; tests/check-diff-hygiene.test.sh passed=43 failed=0. Probes ran from a script file against the branch guard (rc=0 means let through) with a cwd that has no PR, so any rc=0 is an unscanned pass.

### Findings

- [resolved] Round 3 bypass forms all block (rc=2): `sudo -u root bash -c`, `timeout 5 bash -c`, `nice -n 5 sh -c`, `env -i bash -c`, `bash -o pipefail -c`, `xargs ... sh -c`, `find -exec sh -c`, `echo "<flip>" | bash`, `source <(echo "<flip>")`, and the backslash-newline split. Must-pass mentions still pass (rc=0): `echo`, `git commit -m`, `git log --grep`, `grep`, `gh pr create --title`, `--help`. D4's allowlist, one-quoted-token rule and basename executor check are implemented as written for these forms.
- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (`drop_redirects`, called from the tokenising loop in `process`). A here-string drops its payload with the redirect target before the phrase test, so `bash <<< "<flip> 5"` and `bash <<< '<flip> 5'` return rc=0: a real flip passes unscanned. Round 3 recorded here-string payloads as blocking, so this is a regression from the D4 rewrite. The segment keeps only `bash`, the `ready_re.search(" ".join(raw))` test fails, and nothing is emitted. Fix: test the phrase on the pre-drop segment (or on the redirect targets) and block, or treat a here-string target as a payload to process.
- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (`has_subst`). It treats any `'` as opening a single-quoted span even inside double quotes, so an apostrophe hides a substitution: `echo "it's $(<flip> 5)"` and `echo "don't" "$(<flip> 5)"` return rc=0. The shell runs the flip, while the segment is `echo` with the phrase whole inside one quoted token, so it passes the allowlist. Fix: track double-quote state in `has_subst` (a `'` inside `"..."` is literal), or block any allowlisted mention whose token contains `$(` or a backtick.
- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (pre-filter `grep -qE 'gh\s+pr\s+ready\b'` on the raw command, before tokenising). A flip with shell quoting or a variable in the command word never matches the pre-filter, so the guard exits 0 before parsing: `"gh" pr ready 5`, `'gh' pr ready 5`, `gh pr re""ady 5`, `g""h pr ready 5` and `X=gh; $X pr ready 5` all return rc=0. The tokenizer would reconstruct the phrase, but it is never reached. D4 lists only other interpreters and file-then-execute as accepted limits; this is neither, and docs/pipeline.md and docs/known-issues.md say the pre-filter "matches the phrase anywhere on the line". Fix: run the tokenised check on any command that contains `gh` and `ready` as words (or tokenise first and apply the phrase test to the joined tokens), or add these quoting forms to the documented limits with a user decision.
- [blocking] agent-agnostic/hooks/pr-ready-hygiene-guard.sh (`runs_code`, later-segment executor check). It inspects only `seg[0]` after prefix stripping, so a shell reached through a compound or variable is not seen. rc=0 for `echo "<flip> 5" | (bash)`, `| { bash; }`, `&& (bash)`, `| $SHELL`, `| "$BASH"`, `| if true; then bash; fi`, `| while read l; do bash; done`, `| coproc bash`, `| busybox sh`, `| busybox ash`, `| rbash`, `| bash-5`, `| !bash`, `| ssh localhost`. The shells in D4's list are covered only when they are the first word of a segment. The accepted limit names other interpreters (`awk`, `python3`, `perl`, `node`); a shell (`bash`, `$SHELL`) behind `(`, `{`, a keyword or a variable is not that limit, and the docs claim the check covers `bash`, `sh`, etc. Fix: scan every token of each later segment (by basename) for an executor, and treat a variable or `$`-prefixed command word as an executor; or block any allowlisted mention followed by a segment that is not itself an allowlisted mention.
- [non-blocking] docs/known-issues.md and docs/pipeline.md otherwise match the code (prefix set, allowlist, depth cap, cd tracking, `<(`/`>(` blocking, accepted limits). `echo "<flip>" > x.sh; bash x.sh` in a single call blocks (stricter than the documented cross-call limit), which is fine. Once the findings above are fixed, the "quoted mention ... no later segment may run a shell" sentence needs rewording to the final rule.

### Open questions

- None. All four blocking findings are observed rc=0 results, not inference; the repro command lines are above.

## Round 5 — 12-11-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 1
```

Severity profile: none supplied. Checks: origin/main fetched and is an ancestor of HEAD; verify-run-scope.sh: "OK: all 10 changed files claimed by 2 exit report(s) or harness-owned"; tests/pr-ready-hygiene-guard.test.sh passed=602 failed=0; tests/check-diff-hygiene.test.sh passed=43 failed=0; check-diff-hygiene.sh on this branch against main: OK (no attribution, comment budget fine). Probes ran from script files against the branch guard with a stub `gh` that logs argv and fails (rc=0 with no gh call = unscanned pass).

### Findings

- [resolved] D5 and D6 are implemented as written. Shape 1 (a plain flip, optional leading `cd <dir> &&`, redirects dropped, chained only to `gh pr view` or further plain flips) calls `gh pr view` for each flip with the right selector, `-R` and cwd. Shape 2 (exactly one allowlisted mention, optionally chained to read-only `gh pr view`) passes with no gh call; two mentions, a third segment, `gh pr view --web` and a pipe to a shell all block. `--undo`, `-h` and `--help` pass. D1 to D3 hold in the code: a missing scanner blocks, the remote scan is attribution-only, and there is no local-base fallback (a worktree without `origin/<base>` goes remote).
- [resolved] Every round 1 to 4 bypass blocks (rc=2, no unscanned pass): here-string payloads, `echo "it's $(...)"`, quoted or split command words (`"gh"`, `g""h`, `re""ady`, `X=gh; $X`), pipes into `(bash)`, `{ bash; }`, `$SHELL`, `"$BASH"`, `coproc`, `busybox sh`, `rbash`, `ssh`, `!bash`, wrappers with options (`sudo -u`, `timeout`, `env -i`, `bash -o pipefail -c`, `xargs`, `find -exec`), `source <(...)`, `FOO=1`, `$(...)`, backticks, `eval`, `/usr/bin/gh`, `command gh`, and a backslash-newline split (the joined line is scanned via gh).
- [resolved] The historical shapes pass or scan as expected: a plain flip with a number, `-R o/r` or `--repo o/r`; `cd <dir> && ...`; `> /dev/null 2>&1` and `2>/dev/null`; `gh pr view ... && <flip>`; and the mentions (`echo`, `printf`, `git commit -m`, `git log --grep`, `grep`, `rg`, `gh pr create`/`edit`, a mention redirected to a file, a mention chained to `gh pr view`, `progress-log.sh`).
- [non-blocking] docs/pipeline.md (Shape 2 bullet) and docs/known-issues.md (Status paragraph) say the mention command "has no `$`". The code only rejects a `$` outside single quotes: an `echo` of a single-quoted string holding `$X` passes (rc=0), because the tokenizer treats single-quoted content as literal. Harmless (a single-quoted `$` cannot expand), but the docs overstate; reword to "no `$` outside single quotes".

### Open questions

- None. No real flip passes unscanned under D5/D6 as written. D7 accepted-limit forms were not counted.

Severity profile applied: none.
