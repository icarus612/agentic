# code-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] agent-agnostic/hooks/look-only-shell-guard.sh (sort branch of `judge_segment`): the `sort` check matches `--output` and `--compress-program` only as full prefixes, but GNU getopt accepts abbreviations. Verified in a temp repo: `sort f --o=out1` created `out1`. The look-only list therefore lets a write through that 2.2 names as denied. Fix: deny any `--o*` and `--c*` long option on `sort`. (`git log --out=` did not write; `rg --pr=` is rejected by rg.) Worth the same sweep for `less`; ugrep is not installed here so I could not test it.
- [non-blocking] Test independence: l2's hook and tests share one author context (no blind tester). To compensate I ran 55 adversarial probes against the real guard (pipes into xargs and tee, `find -exec`, `awk system`, `>&`, `1>|`, heredoc with command substitution, process substitution, `${x:=$(..)}`, `git config`, `git branch -D`, `curl`, `jq`, `tar`, `cp`): all denied except the `sort --o` case above. Read-only shapes (`git log | head`, `grep | sort | uniq | head`, `sed -n '1p;3p'`, `2>&1`) were allowed.
- [non-blocking] agent-specific/claude/rules/claude-runtime.md: to meet the always-on byte cap, l4 trimmed two existing lines. The `env` line lost "even for unrelated keys". Guidance is otherwise intact. Prefer shortening the new `dae-run-record.sh` line, or accept as is.
- [non-blocking] The root AGENTS.md still lists the Claude-only hooks without `dae-run-record.sh`. Subphase 4.3 did not list that file; add it at Record.
- [non-blocking] Behaviour that matches the plan but belongs under known issues: the look-only shell list is strict (`for`/`while`, `du`, `base64`, `jq` denied), published look-only runs allow any `git` and `gh`, and `scan_run_repo` skips when the cwd's marked root is the record's repo.

### Verified

- Each spec the plan keeps (S1, S3 to S7, S9, S12 to S16) maps to shipped code and a test. S13 (per-type docs table) and the S14 known-issues entry are Record-stage work by design and are not present yet.
- Recorder: requires no `agent_id`, tool Bash, exactly one script call (no `;`, `|`, `&`, backtick, `$(`, newline), and `TYPE=` plus `PIPELINE=` in stdout. It exits 1 with the named message when stdout is missing and never exits 2.
- `scope-writes.sh`: store denied in every session; new check runs only where the old code exited 0; bash-only session id read; look-only and building scopes as planned; memory folder allowed.
- `parent-tree-guard.sh` `scan_run_repo`: baseline hash, `.artifacts/` skip and the `.gitignore` stripped-hash rule implement the round-3 fix; no record returns early.
- `builder-launch-guard.sh`: refuses unless a dir other than `proposals`/`completed` holds `plan.md`; plans dir comes from `resolve-config.sh`.
- `resolve-type.sh --end` prints `END=1` alone and errors with any other argument. `settings.json` wires the shell guard with timeout 30 and `onFailure: block`, and the recorder under PostToolUse Bash.
- Tests: I cited the integration-pass record @ e68583b. HEAD is e68583b and the tree is clean, so nothing changed since. All 19 affected files passed there. I ran no sealed tests.

### Open questions

- A1 (subagent payloads carry the parent session_id) and A5 (Bash `tool_response.stdout` shape) stay unproven until the post-landing check; no live payload exists to verify them here.

## Round 2 — 12-17-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 2
```

### Findings

- [non-blocking] agent-agnostic/hooks/look-only-shell-guard.sh `long_opt_hits`: prefix match is a safe over-block. `git diff --text` and `git grep --text` (real `-a` aliases) are denied because `--text` prefixes `--textconv`. Read-only loss only; fail-closed. Not worth special-casing.
- [non-blocking] look-only-shell-guard.sh date branch (unchanged by fac97fb): `re.match(r"^-[A-Za-z]*s", a)` also denies `date -Iseconds`. Harmless, pre-existing, fail-closed.

### Verified

- `long_opt_hits(a, names)` returns true when the typed option (text before `=`) is a prefix of a blocked name; bare `--` is excluded. This matches GNU/gnulib abbreviation, closing round 1's `sort f --o=out` write.
- Wired for git (`--output --ext-diff --textconv --open-files-in-pager --exec-path`), sort, less, ugrep, date, file. Option text is checked in any argument position (`sort f --o=out`).
- No harmless-option false blocks in the focus set: `--oneline`, `--stat`, `--exit-code`, `--exclude`, `--no-ext-diff`, `--no-textconv`, `--output-indicator-new`, `--reverse`, `--rev`, `--line-numbers`, `--file` (ugrep) are not prefixes of any blocked name, so they pass. Only real ambiguous abbreviations (`--o`, `--ex`, `--f` and the like) are denied.
- New deny cases (`sort --ou`, `--compress=`, `--compress-prog=`, `less --log=`, `date --se=`, `file --comp`) and allow controls (`sort -r/--reverse/--rev`) are in tests/look-only-shell-guard.test.sh.
- Tests: cited progress-log record for fac97fb (look-only-shell-guard 367/0, dae-run-matrix 93/0). I ran no tests; only that script and its test changed.

### Open questions

- A1 and A5 stay unproven until the post-landing check, as in round 1.
