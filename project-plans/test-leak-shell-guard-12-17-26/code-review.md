# code-review

## Round 1 — 12-17-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings

- [non-blocking] `agent-agnostic/hooks/lane-artifact-shell-guard.sh:177-211` (trusted): trust covers only the named script's bytes. A trusted test that runs or sources another tracked file lets a lane first modify that helper to write the progress log, then run the trusted test; the helper body is never scanned. Accepted cost of D1=A; worth a follow-up note.
- [non-blocking] `agent-specific/antigravity/hooks/agy-hook-adapter.sh:316-328`: with no payload `cwd`/`workspacePaths`, run dir and agent identity are no longer resolved from the process cwd. Intended by 2.1 (S2), but confirm real Antigravity payloads always carry cwd.
- [non-blocking] `lane-artifact-shell-guard.sh:27-29` (RO_WORDS/RO_GIT, unchanged): `git log/diff/show --output=<file>` and `rg --pre` are not write-proof. Pre-existing, now reachable in more command shapes. Candidate follow-up.

### Verified

- Adapter: relative `file_path` joins against payload cwd; empty payload cwd gives an empty path, which `find_run_dir` skips. Leak path closed. agy-port 747/0 sealed, red on c78dc42 (745/2).
- Guard: redirects allowed only to /dev/null and single-digit or `-` fd dups; `git -c`, `--config-env[=]`, `--exec-path[=]` denied; `bash -n` skip is per segment, honors `+n`, and is off for `-c/-s/-O/-o/--rcfile`; script operand extraction fixed; trust requires a regular non-symlink file, same toplevel and common dir, replace objects off, `hash-object --no-filters` equal to the merge-base blob, origin/HEAD with origin/main fallback, and a shared 10 s budget that falls back to scanning. Read in the code.
- `BASH_ENV=<file> bash -n x.sh` does not run the env file (bash 5.1), so the `-n` skip is sound.
- Guard test 421/0 (red 370/51 on c78dc42), repo-work 145/0, hook-registrations 138/0, lane-binding-e2e 9/0, per the progress log. Not re-run by me: my sealed-runner attempt was blocked by the installed old guard (the bug under repair), and I did not route around it.
- `tests/run-isolated.test.sh` fails in the box on unchanged main (environment).
- Scope: only the two hooks, their two test files and plan records changed; nothing under ~/.claude. Docs and changelog are phase 4, not yet in the diff.

### Open questions

- Should the helper-modification gap in the first finding get a plan note or a follow-up item?
