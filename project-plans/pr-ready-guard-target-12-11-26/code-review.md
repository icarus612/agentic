# code-review

## Round 1 — 12-11-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] `pr-ready-hygiene-guard.sh:80-99` — `-R` is only recognised as the separate token `-R` / `--repo` / `--repo=`. pflag also accepts `-Rowner/repo` and `-R=owner/repo`; those fall into the `startswith("-")` branch and the repo is silently dropped, so the guard resolves the cwd's PR instead of the named one. Found by reading the parser; not run (the installed guard blocks the literal phrase, and a probe script was refused). Fix: treat `a.startswith("-R")` as carrying a repo.
- [non-blocking] `pr-ready-hygiene-guard.sh:108` — `[ -n "$records" ] || exit 0` is fail-open if the parser python crashes (stderr is sent to /dev/null and `|| true`). Today it only fires on a python fault, but "parser produced nothing" and "every invocation was `--help`/`--undo`" are indistinguishable. Suggest the parser print a sentinel so an empty result after a pre-filter hit blocks.
- [non-blocking] `pr-ready-hygiene-guard.sh:75-79` — `cd` tracking only fires when `cd` is the first token of a segment. `(cd dir && ...)`, `pushd`, and `cd` in a different line of a multi-line command with a subshell are not followed, so a selector-less flip there resolves against the wrong dir. Related, pre-existing and unchanged: the pre-filter (line 23) does not match `$(...)`, `bash -c`, `VAR=1 cmd` or `then gh ...` forms, so those never reach the parser.
- [non-blocking] `pr-ready-hygiene-guard.sh:195-196` — `-R HOST/OWNER/REPO` is reduced to `owner/repo` from the PR URL, so a GHES host is dropped from the scanner's `-R`. Only matters off github.com.
- [non-blocking] Dependent on the user's not-yet-installed hooks: the installed `~/.claude/hooks` guard is still the old one. The user must run `sync-install.sh` post-merge, as the plan says; until then none of this is in force.

### Verified

- Both hooks pass `bash -n`. I ran `pr-ready-hygiene-guard.test.sh` 65/65, `check-diff-hygiene.test.sh` 43/43, `hook-registrations.test.sh` 78/78.
- `check-diff-hygiene.sh --base main --scope all` on the branch: OK, comment ratios 1%, 0%, 5%, 4%. No banner and no file at 25%. Comment budget holds.
- D1: a missing scanner blocks (guard 165-168), after resolution succeeds. D2: remote mode prints the attribution-only notice and forces scope (scanner remote branch); `--scope comments` with `--remote` exits 2. D3: no local-base fallback exists; the local scan needs `origin/<base>` to resolve in the matched worktree, else remote.
- Old base resolution is fully deleted (no `CLAUDE_BASE_BRANCH`, `resolve-config`, or `$HOME/.claude/hooks` reference remains in the guard). Scanner located as a sibling via `BASH_SOURCE`.
- shlex parsing: `punctuation_chars=True` makes `&&`, `||`, `;`, `|`, `&` separate tokens, so quoted text such as `echo "gh pr ready"` stays one token and is skipped. `$(...)` and backticks in a selector or `-R` value mark the invocation `bad` and block; `$` splits into its own token with `punctuation_chars`, and still lands in the selector. A tokenizer error (unbalanced quote, trailing backslash) on a line that matches the ready regex is `bad` and blocks. `--help`/`-h`/`--undo`/`--undo=true` skip. `--undo=false` is scanned. All fail-closed. Multi-line quoted text containing the phrase can false-positive into a block, which is the safe direction.
- PR resolution: `gh pr view [sel] [-R r]` runs in the resolved dir; owner/repo comes from the URL path; any empty field blocks. Local scan requires a git dir, origin normalising to the same owner/repo, a worktree on `refs/heads/<headRefName>` with HEAD equal to `headRefOid`, and `origin/<base>` resolving in it; otherwise remote. The porcelain parser flushes the last record via the trailing `echo`.
- Fail-closed paths: gh view failure, scanner rc 2/other, scanner missing, dirty-worktree refusal (rc 2), `--pr` gh failure in the scanner (now exit 2 instead of an empty body) all block with the PR URL and mode in stderr.
- `-R` on every gh call: the scanner builds `GHR=(-R repo)` and appends it to `pr view` (local `--pr` and remote) and `pr diff`; the guard passes `--gh-repo` in both modes. Builder-teardown invocation (`--base X --scope all`, no `--gh-repo`/`--pr`) takes the unchanged local path.
- `core.hooksPath=/dev/null` in the guard test fixtures (`tests/pr-ready-hygiene-guard.test.sh:126`) is sound: it is set with `git -C "$REPO" config`, so it is local to the throwaway fixture repo (worktrees share it), cannot touch the user's global config or any real repo, and exists only so a global trailer-strip hook cannot rewrite the `Claude-Session:` / `Co-Authored-By:` fixtures that the tests need to stay present. It does not weaken what is under test (the scanner reads git history, not hooks).
- The suite outside this change: `smart-test-go-nested-module` failure is reported as pre-existing on main; I did not re-run it.

### Open questions

- None blocking. If wanted: should the `-R` spelling gap (first finding) be closed in this PR, or left as a follow-up?

## Round 2 — 12-11-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] Round 1 finding 3 (`cd` tracking limited to a leading `cd`; pre-filter misses `$(...)`, `bash -c`, `VAR=1 cmd`) remains open and out of scope, as agreed. Unchanged by df417fb.
- [non-blocking] Round 1 finding 5 (installed `~/.claude/hooks` guard is still old; run `sync-install.sh` post-merge) remains out of scope.

### Verified

- Finding 1 fixed: `pr-ready-hygiene-guard.sh` parser now handles `-Rowner/repo` and `-R=owner/repo` (`elif a.startswith("-R")`), and `-R`/`--repo`/`--repo=` with no or empty value sets `malformed`, which emits a `bad` record and blocks. Guard test case 5 and 11 cover these; read the diff of df417fb and ran the suite.
- Finding 2 fixed: the python parser prints a `done` sentinel; the guard blocks (exit 2) when the parser exits non-zero or the last line is not `done`. The old `|| true` and `[ -n "$records" ] || exit 0` are gone. `--help`/`--undo` invocations still pass because the sentinel is present with no records. Case 12 covers a parser crash.
- Finding 4 fixed: a `HOST/OWNER/REPO` `-R` value is passed to the scanner's `--gh-repo` unchanged (`*/*/*` branch); URL, `host:path` and `@` forms still reduce to the slug. Case 13 asserts `pr diff 6 -R ghe.example.com/other/thing`.
- Re-ran `bash tests/pr-ready-hygiene-guard.test.sh`: passed=94 failed=0; `bash -n` on the guard OK. Integration evidence for scanner 43/43, hook-registrations 78/78 and verify-run-scope accepted from the caller (not re-run).
- workflow-dev-server flake: not plausibly caused by this diff. The change touches only the ready guard (PreToolUse), the diff scanner (not called by dev-server) and their tests; the dev-server hook and test are byte-identical to main. Treat as environmental (worktree-dependent timing) and out of scope. smart-test-go-nested-module 2/6 fails identically on main: pre-existing.

### Open questions

- None.
