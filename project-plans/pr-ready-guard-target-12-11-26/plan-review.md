# pr-ready-guard-target-12-11-26.plan-review

## Round 1 — 12-11-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 4
```

### Findings

- [blocking] Guard case 2 cannot be red on the unfixed guard under the plan's own harness. Phase 1.1 runs the guard with `HOME=<empty tmp>` and acceptance lists case 2 as observed red, calling it the daedalus-games#46 reproduction. Evidence: `agent-agnostic/hooks/pr-ready-hygiene-guard.sh:32-33` sets `SCAN="$HOME/.claude/hooks/check-diff-hygiene.sh"` and does `[ -x "$SCAN" ] || exit 0`. With an empty HOME the old guard exits 0, and case 2 expects exit 0, so it passes on old code. The plan applies this reasoning to case 3 ("never finds its scanner") but not to case 2. The red-first acceptance for 1.1 is unsatisfiable as written. Fix: give the old-code run a scanner (for example a HOME whose `.claude/hooks/` symlinks the repo's `check-diff-hygiene.sh` and `resolve-config.sh`, or a `--home` seam), or drop case 2 from the red list and add a case that is red because of wrong targeting.
- [non-blocking] Local scan runs the scanner with `--repo-dir <worktree>`, and the scanner refuses (rc 2) when that worktree has uncommitted paths and an empty committed diff (`check-diff-hygiene.sh:41-48`). The new guard would then block with "could not scan". This is fail-closed and defensible, but the plan should state it, or say the local path falls back to remote when the worktree is dirty.
- [non-blocking] Remote mode relies on `gh pr diff`. gh may refuse very large diffs, but I did not verify this. It would exit non-zero and block via rc 2, which is safe. The risk and the escape route are not mentioned.
- [non-blocking] Guard case 1 `echo "gh pr ready"` is hedged as "unverified-by-parse". The old pre-filter regex requires the command at line start or after an operator, so the case should already pass on old code. That is consistent with the plan's own note.
- [non-blocking] Case 10 (`$(gh pr list -q x)`) must also survive the guard's pre-filter. The old regex matches `gh pr ready $(...)` at line start, so it does. The plan's design of blocking on `$` is fine.

### Verified

- Plan structure: `validate-plan.sh` returned OK (4 subphases). `plan-lifecycle.sh check project-plans` returned OK. Called with the proposal file path it prints a usage error, because `check` takes the plans directory.
- Guard defect 1: base resolution at guard lines 26-30 (the plan says 27-31, off by one, harmless). The guard never reads the selector or `-R`, and it scans only the cwd.
- Scanner defect 2: `check-diff-hygiene.sh:58` has no `-R` and ends in `|| : > "$D/pr"`, which swallows gh failure.
- Defect 3: `rc = 1` is the only blocking code, so rc 2 falls through to `exit 0`. A missing scanner also exits 0 (line 33).
- Citations: `verify-run-scope.sh:104` is exactly the `hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)` pattern. `branch-squash-guard.sh:244-248` is the chain-operator sed split (`&&|\|\||;|\|`). `builder.md:42` is the teardown invocation. `push-pr/SKILL.md:79-81` is the belt-and-braces call. `docs/pipeline.md:228` is the timeout line.
- `tests/hook-registrations.test.sh` pins the registration (line 28, timeout 120, and line 138 unscoped PreToolUse Bash). It pins no behaviour, so the plan's statement holds.
- gh is 2.106.0, matching the plan. The `gh pr ready` flags and the `pr view --json` fields were not re-run by me, and the plan cites its own observation.
- The `gh pr view --json commits` cap is labeled "Assumption, unverified" in Risks, with a follow-up of `gh api --paginate`. This is correct labeling.
- `docs/known-issues.md` and `agent-agnostic/hooks/sync-install.sh` exist. The plan has no lanes, and the serial claim is consistent because all subphases share two hooks and their tests.
- Ask-of-record diff: the plan delivers "the guard checks the PR's own branch, not the session folder". The extras (fail-closed, `--pr` body scan, remote mode) are tied to defects the plan states, and there is no inversion. The ask is short, and the plan restates it verbatim in its Ask of record section.

### Open questions

- D1 (missing scanner blocks), D2 (remote mode attribution-only) and D3 (no local-base fallback) are explicit decision points for the user at the gate.

## Round 2 — 12-11-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] Scanner case 22 is green on old code by construction (old scanner rejects `--remote` as an unknown arg, exit 2), so it pins nothing. Make it red by also asserting the stderr names the new usage reason (not `unknown arg`), or accept that it is a green-on-old pin, as the plan already says.
- [non-blocking] Guard harness must explicitly unset `CLAUDE_BASE_BRANCH` (`env -u`), not assume it is unset: the plan relies on the old guard resolving base `dev` from the local branch (guard lines 26-30), and an exported value in the caller's environment would change the red reasoning.
- [non-blocking] Guard case 6 and the clean variants of case 5 are red only through the stub-log assertion, not the exit code (old guard exits 0 either way). The plan states this; the builder should make the log assertion a hard fail, not a skip.

### Verified

- Round 1 blocking finding resolved: old guard lines 32-33 need `$HOME/.claude/hooks/check-diff-hygiene.sh` executable; the plan's HOME symlink to the repo scanner supplies it, with no `resolve-config.sh` and `CLAUDE_BASE_BRANCH` unset, so base falls to `dev` when a local `dev` exists (lines 26-30). Case 2 now has a real red path.
- Traced each listed red case against the current hooks (guard cd'd into payload cwd; old guard scans the process cwd with `--base dev`, never passes `--pr`, treats only rc 1 as blocking, exits 0 on rc 2):
  - Guard 1: pre-filter regex (guard line 24) matches `--help` and `--undo` at line start, so old guard scans the trailer-bearing cwd and blocks (red). `ls`, `gh pr view 5` and `echo "gh pr ready"` do not match (command not at line start or after an operator), so green on old, as stated.
  - Guard 2: `dev..main` contains main's trailer commit, diff non-empty, rc 1, exit 2 vs expected 0 (red).
  - Guard 3: clean cwd `dev..main`, exit 0 vs expected 2 (red). Guard 4: no `--pr` passed, exit 0 vs 2 (red). Guard 7: stale worktree's `dev..HEAD` trailer blocks, expected 0 (red).
  - Guard 8, 9, 10: prefilter matches (`&&`-chained and `$(...)` forms start the segment/line), clean cwd scan exits 0 vs expected 2 (red). Guard 5 blocking variants and 6: exit 0 and no gh call (red via exit code and log respectively).
  - Scanner 17, 19, 20: `--gh-repo` / `--remote` hit the `*) unknown arg` branch, exit 2 vs expected 1 (red). Scanner 21 exit 2 vs expected 0 (red). Scanner 18: `|| : > "$D/pr"` (line 58) swallows gh failure, exit 0 vs 2 (red, given a non-empty committed diff or a clean tree). Scanner 22 green on old, as the plan says.
- The fixture requirement "at least one non-attributed commit in the cwd's `dev..HEAD`" is what keeps exits from being the "nothing to scan" path; consistent with scanner lines 42-51.
- Message strings the cases assert exist: `ATTRIBUTION in commit message`, `ATTRIBUTION in PR title/body` (scanner lines 136-140).
- Structure: `validate-plan.sh` OK (4 subphases); `plan-lifecycle.sh check project-plans` OK.

### Open questions

- D1, D2, D3 remain user decisions at the gate (unchanged from round 1).

## Round 3 — 12-11-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] 4.1 claims `timeout 5 gh pr ready 5` is red because "today they are resolved, so with clean fixtures they exit 0". Probed against the current guard (1114b76; guard file unchanged through a2c0113): it already exits 2 with `unresolvable invocation`. It is red only because the new `write the flip plainly` marker is absent. Fix the wording; the "report a green-on-current case" rule is not triggered because the marker assertion keeps it red.
- [non-blocking] Rule (b) has a vacuous-truth gap. "Every token containing the phrase is a single argument token" is satisfied with zero such tokens when the phrase exists only across tokens: `echo gh pr ready 6` and `echo "gh pr ready" gh pr ready 6`. Both are existing case 19 blocks, so the claim "existing cases 15-19 are all compatible" holds only if (b) also requires that the phrase in the joined segment is fully covered by single quoted tokens. State that clause in 4.2; the current guard handles it through its `rest` computation, which the plan deletes.
- [non-blocking] The "later segment begins with bash|sh|zsh|eval|source|.|xargs" check in (b) is a denylist inside an otherwise default-deny rule. `/bin/bash`, `dash`, `ksh`, `fish`, `busybox sh`, `awk '{system($0)}'`, `python3` and `tee x | ...` after an allowlisted mention are not named. Minimum: compare by basename and add `dash|ksh|fish`; record the remaining executors as an accepted limit next to the cross-call file limit.
- [non-blocking] Faithfulness to the chosen option. The option text names `echo, printf, grep or git commit` and a plain flip. D4 states the coordinator's amendment also admits `rg`, `git log`, `gh pr create|edit`, scanned `bash|sh|zsh -c`/`eval` recursion and the simple prefixes. The user did not see those additions. They keep scanning, not skipping, for the shell forms (existing case 16 needs them), so they are not an inversion, but D4's "Decided by the user" should say the allowlist extension is the coordinator's, and the caller should show it at the gate.
- [non-blocking] D1, D2 and D3 are still written as open ("A is assumed", "Option A (planned)", "Keep the fallback if the human prefers"). The user decided them at the first gate (block / attribution-only / no local-base fallback). Reword them as decided.

### Verified

- Structure: `validate-plan.sh` OK (7 subphases); `plan-lifecycle.sh check project-plans` OK.
- Phase 4 vs the chosen option: default-deny (phrase present is denied unless a direct flip, which is scanned, or a quoted mention to an allowlisted non-executing command). Not inverted; stricter than today for wrappers with options and shells with extra options.
- Must-block cases on the CURRENT guard (probe script with stub gh and clean fixtures, run from a scratch dir): exit 0 and no `pr view` call for `sudo -u root bash -c`, `timeout 5 bash -c`, `nice -n 5 sh -c`, `env -i bash -c`, `bash -o pipefail -c`, `xargs ... sh -c`, `find -exec sh -c`, `echo "<flip>" | bash`, `source <(...)`, `. <(...)`, `bash <(...)`, `echo ... > x.sh; bash x.sh`, `printf ... | sh`, `git log --grep ... | xargs echo`. `bash -lc`, `bash --login -c` and `bash -x -c` exit 0 with a `pr view` call (resolved, so exit 0 with clean fixtures, as the plan says). `timeout 5 gh pr ready 5` is the one exception (finding 1). Backslash-newline, both split positions, clean and dirty bodies: exit 0, no `pr view`, no attribution error (red as stated).
- Must-pass cases on the current guard: all 13 listed exit 0 with an empty log, so they are green now and have no baseline conflict.
- Existing tests vs D4, read against `tests/pr-ready-hygiene-guard.test.sh`: cases 14-18 are compatible. Case 17 keeps its substitution marker because the `subst` record is emitted before segment classification. Case 19 is compatible only with the clause in finding 2. Case 19 `sudo -u root gh pr ready` still blocks under the sudo-option disqualifier.
- File scope: phase 4 touches only `agent-agnostic/hooks/pr-ready-hygiene-guard.sh` and `tests/pr-ready-hygiene-guard.test.sh`. The docs rewrites go to `docs/pipeline.md` and `docs/known-issues.md` at Record. The stale overclaims exist as described (`docs/pipeline.md:272`, `docs/known-issues.md:128`), so the scopes are disjoint.
- The ask's second entry is verbatim from the user's selected option. Single-lane serial scheduling is consistent with the shared files.

### Open questions

- Does the user accept the coordinator's allowlist extension (finding 4), or want exactly the four named commands?

## Round 4 — 12-11-26

```
verdict: rejected
next: plan-wrong
blocking: 2
non-blocking: 6
```

### Findings

- [blocking] D5 detection (the normalised-copy trigger) misses real flips whose `gh`, `pr` or `ready` word is dynamic anywhere except the first word, so they exit 0 unscanned. The trigger is `\bgh\s+pr\s+ready\b` or `\$\S*\s+pr\s+ready\b` on the quote-stripped copy. Evaluated on the copy rule as written (probe `det.py`), these do NOT trigger, and each is a real flip once the shell expands it: `X=gh; Y=pr; $X $Y ready 5`, `R=ready; gh pr $R 5`, `P=pr; gh $P ready 5`, `$(echo gh) pr ready 5`, `` `echo gh` pr ready 5``, `gh $(echo pr) ready 5`, `gh pr $(echo ready) 5`, `gh pr rea$(echo dy) 5`, `gh pr re${x}ady 5`. Only a `$`-word immediately before ` pr ready` is caught. This is the same defect class as defect 5 bullet 3 (variable defeats the pre-filter), and the current guard also passes them, so D5 does not "block every bypass from rounds 1 to 4" by class, and 5.1 pins only `X=gh; $X pr ready` and `$GH pr ready`. Fix: widen the trigger. For example, trigger when the copy has any active `$` or backtick (outside single quotes) in a command that also contains `gh`, `pr` or `ready` as a word or fragment, or when any `$`/backtick word sits adjacent to those words. Then rely on the shape rules, which already refuse every `$`/backtick. Add must-block cases for each form above.
- [blocking] The quote-state scan does not specify unquoted backslash or `#` comments, and both let a real pipe or command hide inside what a naive scan reads as a quote. Spec text says only "inside `"..."` only `$`, backtick and `\` are active" and "single quotes literal"; unquoted `\x` and word-initial `#` are unspecified. A literal implementation (backslash ordinary outside quotes) reads `\'` as opening a single quote. Verified with real bash (probe `bs2.sh`, harmless payload): `echo "<payload> #" \' | bash -s \'` executes the payload; a naive scan sees `\' | bash -s \'` as quoted text, finds no `|`, and classifies it as a lone shape-2 echo mention that passes untouched. With the flip phrase as payload this is an unscanned flip. Second form, also verified in real bash: `echo "<payload>" > f #'` newline `bash f` newline `#'` runs `bash f`, because `#'` is a comment, while a naive scan reads the span as quoted and also does not count the newline inside it. Neither form is in 5.1, so the test suite would not catch an implementation that falls for them. Fix: state in D5/5.2 that unquoted `\x` escapes `x` (so `\'` is a literal, not a quote), and either treat a word-initial unquoted `#` and any newline inside quotes as disqualifiers or implement comment skipping. The simplest conservative rule is to disqualify any unquoted `#` and any newline anywhere other than a joined backslash-newline. Add must-block cases for both forms above. This is what the "doesn't reopen a bypass" check was asking for.
- [non-blocking] Existing case 12 (parser crash) is listed as unchanged, but its stub python3 fails only when its argv contains the string `shlex` (`tests/pr-ready-hygiene-guard.test.sh:365-370`). If 5.2's quote-aware scanner and flip parser no longer use `shlex`, the crash never fires, the guard resolves normally, and case 12 goes red for the wrong reason. Either say the classifier keeps `shlex` for the flip-argument parse, or list case 12 under changed expectations with a new crash seam.
- [non-blocking] Case 17's new required marker `unresolvable invocation` is already present on the current guard (its subst note reads "unresolvable invocation: cannot determine the PR targeted inside a command substitution"), so the five case 17 forms are green on the current guard, not red. Say so, so the builder does not read it as an unexpected green. Likewise the D6 must-still-block form `gh pr view 7 --json state; echo "<phrase>" | sh` already blocks on the current guard (rc 2 with both markers); the other three D6 still-block forms are red (rc 0).
- [non-blocking] Shape 1 admits more than the user's wording: `||` and `;` chaining, multiple flips (needed by existing case 8), and a view before a flip. The user's option says "chained to read-only gh pr view". Every flip is still resolved and scanned, so this is not an inversion and not looser on risk. Note that the view-then-flip form listed as a historical shape is not one of the 16 (the actual command is view then a progress-log note, i.e. D6). Label it an extra, not historical.
- [non-blocking] Shape 2's "exactly ONE mention segment, any other segment a view" refuses harmless forms such as `echo done && echo "<phrase>"`. Stricter than the user's text and safe. Mention it in the known limits so the refusal is not a surprise.
- [non-blocking] The disqualifier "a newline that is not a joined backslash-newline" does not say whether a newline inside quotes counts. Historical commands have none, so the 16 pass either way. Decide it as part of finding 2 (disqualify anywhere is the safer choice).
- [non-blocking] 5.1 acceptance says the historical shapes that fail on the current guard are "the progress-log notes holding `;` or `(`". The current guard refuses every progress-log form, because `progress-log.sh` is not on D4's allowlist (probe: the three generalised notes and the view-then-note command exit 2 today). The plan also cites a session scratch path (`ready-usage.py`) as evidence; it is not a durable repo path, which is acceptable as provenance but is not an input builders can rely on.

### Verified

- Structure: `validate-plan.sh` OK (10 subphases); `plan-lifecycle.sh check project-plans` OK. Guard file is identical to 8f3650f (`git diff --quiet`).
- D5 and D6 faithfulness: D5 matches the fourth Ask entry (strip quotes before matching; plain flip with optional cd, redirects, read-only `gh pr view` chaining; single-command mention by echo, printf, grep, rg, git commit, git log, gh pr create/edit, progress-log.sh; block the rest). D6 matches the fifth entry (a mention may be chained to read-only `gh pr view`). Both entries are recorded verbatim with the question and selected option. The only departures are the extras listed above; none inverts the ask. The stated loosening (`echo gh pr ready 6` now passes) is explicit and consistent with "a single-command mention by echo".
- 5.1 must-block cases against the CURRENT guard (probe `probe.py`, stub gh, clean fixtures, remote mode, run from a scratch cwd): all round 4 repros exit 0 with no marker, so red: here-string (both quotings), `$(...)` after an apostrophe inside double quotes (both forms), `"gh"`, `'gh'`, `re""ady`, `g""h`, `X=gh; $X`, `$GH`, all 13 post-pipe shell forms, `&& (bash)`, and the here-doc (rc 0 with a `pr view` call, so red against "exit 2, no pr view"). The four flip-chain blocks (`&& echo done`, `| sh`, `&`, `&& gh pr merge`) exit 0 with a `pr view` call, red. D6 still-block forms `&& echo && ls`, two mentions and `--web` are rc 0, red; the pipe form is already rc 2 (see finding 3).
- Historical shapes on the current guard: plain flips, the flip-then-view command and `cd && flip` pass (rc 0, `pr view` call). The three progress-log forms and the view-then-note command exit 2 today (red, as expected for must-pass); `echo ... && gh pr view` and `gh pr view ... || echo` pass today.
- All 16 historical commands in `ready-cmds.txt` are covered by shapes in 5.1: 8 plain flips, 1 flip chained to a view with a single-quoted `--jq` containing `(` and `\`, 6 progress-log notes (three generalised forms cover the `~`, absolute-path, apostrophe-in-double-quotes, `(`, `;`, `>` and `#` variants), and 1 view-then-note. A grep of the file for `$`, backtick, `{`, `}` and `|` returns none, so none of the 16 trips a `$`/backtick or structural disqualifier under the refined quote-state rule.
- Changed-expectation list checked case by case against D5: case 14 chained, case 15 (10), case 16 (8 resolved, help, quoted mention), case 17 (5), case 19 (two to pass), case 22 echo-piped-to-grep are the complete set. Cases 1-13, case 14's other redirects (`&>`, `>&2`, `<`, leading, before selector), 18, case 19 xargs/unknown wrapper/`sudo -u`, 20 (all 20 deny forms have a first word, pipe, `(` or `{` that D5 refuses), 21 (joined) and the remaining case 22 forms are unaffected. Every change except the two echo forms moves toward blocking.
- Quote-state refinement: counting structural characters only outside all quotes and `$`/backtick outside single quotes matches shell semantics for single and double quotes, and is required for the progress-log notes to pass. It is incomplete only for the two cases in finding 2.
- File scope: phase 5 touches only `agent-agnostic/hooks/pr-ready-hygiene-guard.sh` and `tests/pr-ready-hygiene-guard.test.sh`; the docs rewrites (`docs/pipeline.md`, `docs/known-issues.md`, whose Status text still describes D4, around line 128) are Record-stage and disjoint.

### Open questions

- None block on the user. Findings 1 and 2 are plan defects for the planner: widen the detection trigger and specify unquoted backslash, `#` and quoted-newline handling, with must-block cases for each.

## Round 5 — 12-11-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 2
```

### Findings

- [blocking] The widened trigger (`ready` AND `gh`/`$`/backtick on the quote-stripped copy) still does not fire for real flips whose word `ready` is itself assembled, so they exit 0 unscanned. The plan's 5.1 and D5 state that all nine round 4 pieced-together forms are caught; two are not. Evaluated on the plan's exact copy rule (probe `rv4/trig5.py`): `gh pr rea$(echo dy) 5` and `gh pr re${x}ady 5` give no trigger, because the copy never contains the contiguous substring `ready`. Executed in bash with `echo` in place of gh (probe `rv4/real5.sh`), both expand to `gh pr ready 5`. A builder following 5.2 would fail the 5.1 must-block cases for these two, or the cases are wrong. Further forms in the same class, all untriggered and all verified to expand to a real flip: `gh pr rea{d,}y 5` (brace expansion, which also runs a second `reay`), `gh pr r{e,}ady 5`, `gh pr $'\x72eady' 5`, `gh pr rea$'d'y 5`, `gh pr r$(echo eady) 5`. A glob on the command word also evades: `/usr/bin/g[h] pr ready 5` has `ready` but no contiguous `gh`, `$` or backtick, and `g[h]` matches only the installed gh (verified with `./g[h] --version`). A fully split form (`a=g;b=h;c=rea;d=dy; $a$b pr $c$d 5`) has neither `ready` nor `gh`. Fix: stop keying the trigger on the literal `ready`. Minimum: trigger when the copy contains `$`, a backtick, `{` or a glob bracket/`?`/`*` together with `gh` or `pr` or `ready` as a fragment, and treat a command with any active `$`, backtick or `{` as triggering outright, since the two shapes already refuse them. Add must-block cases for `rea$(echo dy)`, `re${x}ady`, `rea{d,}y`, `$'\x72eady'` and `/usr/bin/g[h] pr ready 5`. The cost (any command with `$VAR` or a brace that fits neither shape blocks) is the user's to accept, so the planner should state it in 5.2's Cost line.

### Open questions

- Does the user accept the widened cost: every Bash command containing `$`, a backtick or `{` must fit a shape or be refused? A narrower trigger cannot close the assembled-word class.

### Verified

- Structure: `validate-plan.sh` OK (10 subphases); `plan-lifecycle.sh check project-plans` OK.
- Round 4 blocking 2 is fixed. The quote scan now specifies unquoted `\x` escapes, any unquoted backslash, any unquoted `#` and any newline (including inside quotes) as disqualifiers. Both confirmed bash bypasses block: `echo "gh pr ready 5 #" \' | bash -s \'` (unquoted backslash, and the `|` is outside quotes) and the `#'` newline form (newline, unquoted `#`). Both trigger (`ready` and `gh` present) and both are in 5.1 as must-block. `$'...'` is refused by the unquoted `$` rule.
- Round 4 blocking 1 is fixed for seven of the nine listed forms: `X=gh; Y=pr; $X $Y ready 5`, `R=ready; gh pr $R 5`, `P=pr; gh $P ready 5`, `$(echo gh) pr ready 5`, backtick gh, `gh $(echo pr) ready 5` and `gh pr $(echo ready) 5` trigger, and the `$`/backtick disqualifier refuses them. The remaining two plus the classes above are the new blocking finding.
- All 16 historical commands (`ready-cmds.txt`, probe `rv4/hist5.py`) fit a shape: none has a `$`, backtick, unquoted backslash, unquoted `#`, newline or unterminated quote; the only structural characters outside quotes are the `&&` and `;` of the two chained commands. Eight are plain flips, one is a flip chained to a view, six are progress-log mentions, one is view-then-mention.
- Round 4 non-blocking items: case 12 gets a stdin-based crash seam; case 17 is declared green on the current guard along with the D6 pipe form; view-then-flip is labelled an extra; the one-mention refusal is listed as an accepted limit; a newline inside quotes disqualifies; the 5.1 acceptance wording about progress-log notes is corrected. The plan still cites the session scratch path `ready-usage.py` and `ready-cmds.txt` as provenance, which is not a durable input (non-blocking, unchanged).
- Faithfulness: the sixth Ask entry (apply both fixes) is recorded verbatim with the question and selected option. D5 and D6 do not invert any entry.

### Non-blocking notes

- [non-blocking] Shape 2 leaves arguments unrestricted for allowlisted commands, but `rg --pre '<cmd>' x .` executes `<cmd>` per file, so `rg --pre 'gh pr ready 5' x .` would pass unscanned. Documented ripgrep behaviour; `rg` is not installed here so I did not run it. Add it to the accepted limits beside `git commit` hooks, or require that a shape 2 `rg` carry no `--pre`.
- [non-blocking] The plan says the scan "yields" metacharacter sets but the disqualifier list names `(`, `)`, `{`, `}`, `<<`, `|` and a lone `&` only outside quotes. A `<` redirect is admitted in flips but `<(` is refused through `(`; fine, but state that `>(`/`<(` are covered by `(`.
