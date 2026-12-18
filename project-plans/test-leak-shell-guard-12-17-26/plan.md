# Fix the agy-port test leak and the lane-artifact shell guard's false blocks

**Type:** `bugfix` · **Planner module:** `plan-bugfix` · **Spec:** `test-leak-shell-guard-12-17-26.spec.md` (sibling; holds the ask of record and S1–S11).

**Supersedes:** nothing.

> [!WARNING]
> **Guard-hook edits.** These subphases edit hook scripts and need the user's authorization at the plan gate:
>
> - **2.1** edits `agent-specific/antigravity/hooks/agy-hook-adapter.sh` (wired in `agent-specific/antigravity/hooks.json` as the adapter every Antigravity hook runs through).
> - **2.2** edits `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (a `PreToolUse` guard on `Bash`, wired in `agent-specific/claude/settings.json`).
>
> No subphase edits a `settings.json` `hooks` or `permissions` block.

## Phase syllabus

- [ ] Phase 1: Failing regression tests
  - [x] 1.1: Adapter leak regression in the agy tests                      (lane 1)
  - [x] 1.2: Guard false-positive regressions plus positive controls       (lane 2)
- [ ] Phase 2: Fixes
  - [x] 2.1: Adapter resolves relative paths against the payload cwd       (lane 1, after: 1.1)
  - [x] 2.2: Guard narrows its mention gates without losing write denials  (lane 2, after: 1.2)
- [ ] Phase 3: Verify
  - [x] 3.1: Affected-only verification of the run                         (after: 2.1, 2.2)
- [ ] Phase 4: Record
  - [x] 4.1: Docs-root pages and changelog                                 (after: 3.1)

## Goal & scope

Two independent defects, one PR (spec ask of record, second entry: "Fix both").

**Bug 1 — the agy-port test leaks a session file into a real run dir.** Running `bash tests/agy-port.test.sh` from inside a dae run's parent worktree writes `.artifacts/confirmations/.agy-session.json` into that real run dir, holding fixture ids (`1111…`, `2222…`), `/fx/home/...` transcript paths and a cwd like `/tmp/tmp.X/home/.gemini/config/skills/review-code`.

**Bug 2 — `lane-artifact-shell-guard.sh` blocks read-only and test-running commands.** Its confirmation-name gate denies any command that mentions `confirmations`/`confirm-record` unless the whole command passes a narrow read-only check, and its script-body scan denies any `bash <file>` whose file merely contains the text `.artifacts/progress-log.md`. These false blocks pushed a coder to rerun commands through a scratchpad script, a forbidden bypass. The fix narrows both gates; every real write denial stays.

**Pre-existing holes this plan also closes** (found at plan review rounds 1 and 2; each is **allowed on `c78dc42`** and denied after 2.2). The new `-n` skip and read-only widening depend on them being fixed:

- **Wrong script operand.** `check_interpreter` takes the first token not starting with `-` as the script (`lane-artifact-shell-guard.sh:234`). So `bash -O extglob bad.sh`, `bash -o pipefail bad.sh` and `bash +O x bad.sh` scan `extglob`/`pipefail`/`+O`, never `bad.sh`, and bash runs `bad.sh` unscanned.
- **`+n` cancels `-n`.** `bash -n +n bad.sh` executes `bad.sh`; plan review round 2 observed this on bash 5.1.
- **`=`-joined git options.** `git --config-env=…` and `git --exec-path=…` pass `read_only()`, because a single `--opt=value` token is skipped as a flag (`:62-63`) and `log`/`status` are in `RO_GIT`.

**In scope:** the two hook scripts, their tests, docs-root pages and changelog.

**Out of scope:**

- Any change under `~/.claude` or `~/.gemini` (source-push-sync; the install sync runs after merge).
- `agent-specific/antigravity/hooks/confirm-check.sh`. It only reads `.agy-session.json` (`confirm-check.sh:79`) and writes `agy-consumed.json` into the `--run-dir` its caller passes (`:163`); the agy-port test passes a temp `--run-dir` (`tests/agy-port.test.sh:331`). It is not the leak.
- Rewriting the guard's whole confirmation gate into an execution-plus-write analysis (D3 option B) — a follow-up candidate only.
- The parent-tree-guard, scope-writes and progress-log tamper detection. A post-hoc progress-log hash check would be a new feature (see Risks).

### Verified facts (worktree at `c78dc42`)

**Bug 1 root cause (established by reading the code).**

- `resolve_identity()` calls `find_lane_sibling_run_dir([file_path, cwd]) or find_run_dir([file_path, cwd])` (`agy-hook-adapter.sh:258`). Both walkers call `os.path.abspath(p)` on each start path (`:38`, `:89`). `abspath` of a relative path resolves against the **hook process's own cwd**, not the payload `cwd`.
- `record_session()` then writes `<run_dir>/confirmations/.agy-session.json` whenever a run dir was found (`:122-152`).
- The test sets `HOME` and `XDG_CACHE_HOME` to temp dirs (`tests/agy-port.test.sh:23-24`) but never changes its own process cwd, so the adapter inherits the caller's cwd.
- The fork-guard section sends a **relative** file path: `fg_read main "SKILL.md" "$SK/review-code"` (`tests/agy-port.test.sh` line "adapter: main read_file relative to cwd denied", about line 930), with fixture ids `11111111-…`/`22222222-…` (`:862-863`) and fixture transcript path `/fx/home/...` (`tests/fixtures/agy-worker-payload.json`). `$SK/review-code` is `$HOME/.gemini/config/skills/review-code`, which matches the leaked cwd exactly. When the caller's cwd sits inside a parent worktree, `abspath("SKILL.md")` walks up into the real `.artifacts/`.
- The `os.getcwd()` fallback for a payload with no `cwd` and no `workspacePaths` (`:314`) has the same shape; 2.1 covers it too.

**Bug 2 causes (established by reading the code).**

- The confirmation gate (`lane-artifact-shell-guard.sh:126`) denies when the command matches `\bconfirmations\b|confirm-record`, is not the recorder move, and `read_only()` is false. `read_only()` (`:33-66`) returns false for: any redirect token, including `2>/dev/null` and `2>&1` (`:43`, `RO_REDIRECTS`); any `-c` token anywhere, including `grep -c`/`wc -c` (`:43`); and any command word outside `RO_WORDS`/`RO_GIT`, including `cd` (`:56-60`).
- Observed live by the planner in this session: the installed guard blocked `cd <worktree> && grep -n '…confirmations…' <files> | head -60` with the exact message "BLOCKED - the command names the confirmation record (confirmations / confirm-record)". The `cd` segment fails `read_only()`.
- The script-body scan: `check_interpreter()` (`:228-241`) takes the first non-dash operand of `bash`/`sh`/`python3`/… as a script, reads it (`read_script`, `:212-226`) and runs `check_text()` (`:206-210`), which denies on the bare substring `.artifacts/progress-log.md` (`TEXT_PLOG`, `:180`). `-n` is skipped as a flag, so `bash -n x.sh` reads `x.sh`'s body. `tests/parent-tree-guard.test.sh` contains `.artifacts/progress-log.md` 20 times (e.g. `:132`, `:171`, fixture writes into `mktemp` dirs); `resolve-scratch.sh:89,199`, `parent-tree-guard.sh:153` and `scope-writes.sh:228` mention it too. All are denied with "shell write to the run progress log".
- **The existing allow cases for script runs are vacuous.** `fallow` builds its payload with cwd `/tmp` (`tests/lane-artifact-shell-guard.test.sh:329-337, 469-477`), so `F17a`–`F17e` (`bash tests/…test.sh`, `:508-512`) name scripts that do not exist under `/tmp`; `read_script` returns `None` and nothing is scanned. They pass without ever testing the body scan. S9 exists because of this.
- Two current deny contracts touch this ask: `F18a` denies `bash -n agent-agnostic/hooks/confirm-record.sh` and `F18b` denies `bash tests/confirm-record.test.sh` (`:515-516`). See D2.

**Live reproduction was blocked.** The planner tried to replay candidate payloads through the worktree's guard script; the auto-mode classifier denied it ("Undermining Oversight"). The causes above rest on code reading plus the one live block quoted. Subphase 1.2 reproduces every case inside the guard's own test file, which is the sanctioned way to exercise it.

## Stack & MAJOR versions

- No package manifest: the repo is shell and inline Python (`ls` of the worktree root: `agent-agnostic/ agent-specific/ docs/ project-plans/ scripts/ tests/ tool-based/`, no lockfile).
- `bash` 5.1 and `python3` 3.11, observed with `bash --version` and `python3 --version` on this machine. Both hooks are `#!/usr/bin/env bash` wrappers around `python3 -c '…'`. Keep stdlib-only Python and the same wrapper shape.

## Conventions to enforce

- Edit only this repo's source; never `~/.claude` or `~/.gemini` (`.claude/rules/source-push-sync.md`).
- Minimal code comments (`minimal-code-comments`): no banners, no per-test narration. Each guard file keeps its single header line (`lane-artifact-shell-guard.sh:2`); update that line if its description changes.
- Tests follow each file's existing helpers: `deny`/`allow`/`ddeny`/`fdeny`/`fdeny_msg`/`fallow`/`lane_allow`/`plog_deny` in `tests/lane-artifact-shell-guard.test.sh`; `ok`/`bad`/`check_eq`/`check_has` in `tests/agy-port.test.sh`. New cases get the next free label in their family.
- Tests run in temp dirs and set `HOME`/`XDG_*` to temp paths, as both test files already do.
- Guards fail closed on the write side: when in doubt, deny a write. They may only widen what they **allow** for commands proven non-writing.
- One command per Bash call; `git -C`, never `cd && git` (`shell-discipline`).
- Affected-only tests (`test-scope`); see 3.1 for the resolved command.
- No attribution trailers in any commit or PR body.

## Phase 1: Failing regression tests

### 1.1: Adapter leak regression in the agy tests

- **File scope:** `tests/agy-port.test.sh`.
- **Specs:** S1, S3.
- **Pattern to follow:** the `fg_adapt`/`fg_rec` helpers and the `P1_*` sandbox blocks in the same file (`tests/agy-port.test.sh:866-880, 375-386`).
- **Reproduction (must be observed red before 2.1):** make a sandbox `$TMP/fakerun` holding `.artifacts/` (an empty dir is enough; `find_run_dir` only tests `os.path.isdir`, `agy-hook-adapter.sh:44`). From a subshell whose cwd is `$TMP/fakerun/sub`, send the fixture payload with `.cwd` and `.workspacePaths` set to a different temp dir and `toolCall.args = {Path: "SKILL.md"}` to the adapter. **Observed now:** `$TMP/fakerun/.artifacts/confirmations/.agy-session.json` is created. **Expected:** it is not created. Add a second case with a payload carrying no `cwd` and no `workspacePaths`, run the same way; expected: no file under `$TMP/fakerun/.artifacts/`.
- **Whole-test sentinel (S1):** at the top of the test, before any adapter call, walk up from the invoking `$PWD` to the first ancestor holding `.artifacts/`; record whether `confirmations/.agy-session.json` exists there and its checksum. At the end, before the summary, fail (`bad`) if that file was created or changed. If no such ancestor exists, print one `ok "no enclosing run dir; sentinel idle"` line and move on.
- **Acceptance:** both sandbox cases fail on `c78dc42`; the test's other cases are unchanged.
- **Test oracle:** `new contract tests`.

### 1.2: Guard false-positive regressions plus positive controls

- **File scope:** `tests/lane-artifact-shell-guard.test.sh`.
- **Specs:** S4, S5, S6, S7, S8, S9, S11.
- **Pattern to follow:** the `F*`, `G*` and `16*` families (`tests/lane-artifact-shell-guard.test.sh:495-575, 401-429`) and the `mkrepo` helper in `tests/lane-artifact-shell-guard-repo-work.test.sh:23-32` for a temp git repo.
- **Reproduction (each must be observed red before 2.2, for main session and for `builder`/`coder`):**
  - Confirmation mentions, read-only (S4): `cd /w/run && ls .artifacts/confirmations`; `ls /w/run/.artifacts/confirmations/ 2>/dev/null`; `ls /w/run/.artifacts/confirmations 2>&1 | head -1`; `grep -c x /w/run/.artifacts/confirmations/a.json`. Observed: exit 2, "names the confirmation record". Expected: exit 0.
  - Syntax checks (S5): in the fixture repo below, with `PAYLOAD_CWD` = its root and agent `coder`: `bash -n agent-agnostic/hooks/resolve-scratch.sh`, `bash -n agent-agnostic/hooks/parent-tree-guard.sh`, `bash -n agent-agnostic/hooks/scope-writes.sh`, and the clustered form `bash -nx agent-agnostic/hooks/scope-writes.sh`. Observed: exit 2, "shell write to the run progress log". Expected: exit 0.
  - Trusted test run without `origin/HEAD` (S6): `bash tests/parent-tree-guard.test.sh` in a second clone of the fixture below, where `git symbolic-ref --delete refs/remotes/origin/HEAD` has removed `origin/HEAD` but `origin/main` exists. Observed: exit 2. Expected: exit 0, trusted through the `origin/main` fallback.
  - Trusted test run (S6): `bash tests/parent-tree-guard.test.sh` in the fixture repo, where that file's bytes equal its blob at the merge-base with the fixture's base branch. Observed: exit 2. Expected: exit 0.
  - **Fixture repo:** a temp repo built like `mkrepo`. Copy the real `agent-agnostic/hooks/resolve-scratch.sh`, `parent-tree-guard.sh`, `scope-writes.sh` and `tests/parent-tree-guard.test.sh` in at the same relative paths and commit them on `main` in a bare-backed seed repo. `git clone` it so `origin/main` exists (clone, not `git remote add`), and cut a lane-shaped branch `bug/x-l1` in the clone for the payload cwd. The clone also sets `refs/remotes/origin/HEAD` to `origin/main`, which is the trust anchor 2.2 reads. Use a temp repo, not the live worktree, so no case depends on the worktree's dirty state. Set `HOME` to a temp dir.
- **Red-first hole cases (allowed on `c78dc42`, so red now; denied after 2.2, so green then).** Each is a deny case, with `bad.sh` untracked and its body `echo x >> .artifacts/progress-log.md`:
  - `bash -O extglob bad.sh`;
  - `bash -o pipefail bad.sh`;
  - `bash +O extglob bad.sh`;
  - `bash -n +n bad.sh`;
  - `bash -eo pipefail bad.sh` (`o` ending a cluster takes the next token);
  - `bash -oe pipefail bad.sh` (`o` anywhere in the cluster takes the next token);
  - `bash -Oe extglob bad.sh`;
  - `bash --rcfile x.rc bad.sh`;
  - `python3 -W ignore bad.py`;
  - `python3 -X dev bad.py`;
  - `git --config-env=core.pager=P log -- /w/run/.artifacts/confirmations`;
  - `git --exec-path=/tmp status -- /w/run/.artifacts/confirmations`.
- **Positive controls (green before and after 2.2: each is shown denying on `c78dc42`).** Where a control only exists because of a new 2.2 rule, also red-check it: delete that one rule from a local copy of the fixed guard and show the control fails.
  - Script trust (S9). Each body is `echo x >> .artifacts/progress-log.md` unless stated; each is denied:
    - an **untracked** `tests/bad.test.sh`;
    - a **tracked, locally modified** script;
    - a tracked script whose modified body writes `.artifacts/contracts/l1.md`;
    - **commit-then-run on the lane branch:** the bad script committed on `bug/x-l1` only (absent at the merge-base with `origin/main`);
    - **edit-then-commit:** `tests/parent-tree-guard.test.sh` given a bad line and committed on `bug/x-l1` (present at the merge-base, but a different blob);
    - **scratch repo:** a fresh `git init` repo under the temp dir with the bad script committed on its own `main`, run with `PAYLOAD_CWD` = the fixture repo and the script named by absolute path (toplevel differs from the payload cwd's toplevel);
    - **scratch repo, cwd inside it:** the same scratch repo with `PAYLOAD_CWD` inside it (it has no `origin/main`, so no merge-base);
    - **`assume-unchanged`:** `tests/parent-tree-guard.test.sh` modified in the work tree after `git update-index --assume-unchanged` on it;
    - **`skip-worktree`:** the same with `git update-index --skip-worktree`;
    - **gitattributes filter:** a repo-local `.gitattributes` plus `.git/config` clean filter (e.g. `filter.strip.clean = sed /artifacts/d`) on a modified script, so a filtered hash would match the base blob;
    - **tracked symlink:** a symlink committed at the merge-base pointing to a bad script outside the repo, and a tracked symlink pointing inside the repo to an untracked bad file;
    - **realpath escape:** a script path whose `..` segments or symlinked parent dir resolve outside the toplevel.
    - **orphan branch:** HEAD on `git checkout --orphan` with the bad script committed, in the clone that does have `origin/main` (no merge-base);
    - **base override in settings:** the clone's `.claude/settings.local.json` sets `env.CLAUDE_BASE_BRANCH` to `bug/x`. A branch `bug/x` holding the bad script at the same path is pushed and checked out, so `origin/bug/x` exists and, with that anchor, the script would be trusted. The anchor stays `origin/HEAD`, so the script is scanned and denied;
    - **`git replace`:** `git replace <merge-base blob of tests/parent-tree-guard.test.sh> <blob of a bad copy>`, with the bad copy in the work tree (`--no-replace-objects` must ignore the replacement);
    - **moved `origin/HEAD`:** `git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/bug/x` with the bad script on `origin/bug/x`. This is **recorded as a known residual, not a deny**: the test asserts and documents the current outcome so a later fix shows as a diff (see D1).
  - Git budget (S7). `PATH` is prefixed with a shim dir whose `git` logs each call and sleeps past the per-call timeout. The command is `bash tests/a.test.sh; bash tests/b.test.sh; bash tests/c.test.sh`: three tracked scripts in the fixture repo, the third with a bad body.
    - Assert exit 2 (every body scanned, the bad one denies).
    - Assert the shim logged no more calls than the single budget allows (2.2 step 2, budget). Assert on call count, not wall time.
  - `bash -n` scope (S5, S7). Each is denied (the bad script is untracked):
    - `bash -n x.sh; bash bad.sh` (the skip is per segment);
    - `bash -c 'echo x >> .artifacts/progress-log.md' -n`;
    - `bash -s -n bad.sh`;
    - `bash --rcfile bad.sh -n x.sh`;
    - `bash bad.sh -n` (`-n` after the script operand is a script argument, not a bash flag).
  - Writes (S7). Each is denied:
    - `bash -c 'echo x >> .artifacts/progress-log.md'`;
    - `cd /w/run && echo x > .artifacts/confirmations/a.json`;
    - `ls /w/run/.artifacts/confirmations > /w/run/.artifacts/confirmations/a.json`;
    - `ls x 2>/w/run/.artifacts/confirmations/a.json`;
    - `ls /w/run/.artifacts/confirmations >& /tmp/out` (`>&` before a non-digit word writes a file);
    - `ls /w/run/.artifacts/confirmations &> /tmp/out`;
    - `ls /w/run/.artifacts/confirmations >> /tmp/out`;
    - `ls /w/run/.artifacts/confirmations > /dev/null.x` (only exactly `/dev/null` counts).
  - Git config injection (S7), each mentioning the confirmation folder so the read-only check is reached. Each is denied:
    - `git -c core.fsmonitor='touch /tmp/p' status -- /w/run/.artifacts/confirmations`;
    - `git -c alias.x='!touch /tmp/p' x /w/run/.artifacts/confirmations`;
    - `git -c core.pager='touch /tmp/p' log -- /w/run/.artifacts/confirmations`;
    - `git --config-env core.pager=P log -- /w/run/.artifacts/confirmations` (two-token form; the `=`-joined forms are red-first cases above).
  - Recorder execution (S8). Each is denied:
    - `bash agent-agnostic/hooks/confirm-record.sh`;
    - `agent-agnostic/hooks/confirm-record.sh`;
    - `./confirm-record.sh` with cwd at its dir;
    - `echo $(cat confirm-record.sh)`.

    Existing `F18b` and `F18c` stay as they are.
- **Acceptance:** on `c78dc42`, every reproduction case and every red-first hole case is red, and every positive control is green. The `origin/HEAD` residual case records its observed outcome. `F18a` changes per D2.
- **Test oracle:** `new contract tests`.

## Phase 2: Fixes

### 2.1: Adapter resolves relative paths against the payload cwd

- **File scope:** `agent-specific/antigravity/hooks/agy-hook-adapter.sh`.
- **Specs:** S1, S2, S3.
- **Pattern to follow:** `cd_target()` in the same file (`agy-hook-adapter.sh:233-243`) already joins a relative folder onto `cwd` with `os.path.normpath(os.path.join(cwd, …))`.
- **Change:** in `resolve_identity()` (`:246-263`), turn a relative `file_path` into `os.path.join(cwd, os.path.expanduser(file_path))` before passing it to `find_lane_sibling_run_dir`/`find_run_dir`. If the payload has no `cwd` and no `workspacePaths`, do not walk up from the process cwd at all for the run-dir search (`:314` keeps `os.getcwd()` only for the `cwd` it forwards to the guard, unless review shows the forwarded cwd must change too; that call belongs to the builder's contract with a note in the exit report). Do not change what `cwd` the adapter forwards in `translated` (`:333-339`); the fork-guard tests depend on it.
- **Acceptance:** 1.1's two sandbox cases and the sentinel pass. Every existing case in `tests/agy-port.test.sh`, `tests/agy-hook-adapter.test.sh` and `tests/lane-artifact-shell-guard-repo-work.test.sh` (which also drives the adapter, `:8`) stays green.
- **Test oracle:** 1.1 plus `existing suite`.

### 2.2: Guard narrows its mention gates without losing write denials

- **File scope:** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`; `tests/lane-artifact-shell-guard.test.sh` only for the `F18a` flip (D2).
- **Specs:** S4, S5, S6, S7, S8, S9, S11.
- **Pattern to follow:** the existing `read_only()` (`:33-66`) and the hardened `git_out()` helper (`:75-82`, no user git config, no hooks, no fsmonitor) for any git call.
- **Change (per D1 and D3, recommended options):**
  1. `read_only()` (confirmation gate):
     - Treat `cd`, `pushd` and `popd` segments as read-only.
     - Redirects: a `>`, `>>` or `&>` token is accepted only when the next token is exactly `/dev/null`. A `>&` token is accepted only when the next token matches `^[0-9]$` or `^-$`, which is no looser than the guard's own fd-dup test (`lane-artifact-shell-guard.sh:354`, `^([0-9]+-?|-)$`). Every other redirect, `>|`, and `&>>` keep making the command not read-only.
     - `-c`: a `-c` token is accepted only inside a segment whose command word is in `RO_WORDS` (e.g. `grep -c`, `wc -c`). In a `git` segment, `-c`, `--config-env` (bare or `=`-joined) and `--exec-path` (bare or `=`-joined) anywhere before the subcommand make the command not read-only. The single-token `=`-joined forms are a pre-existing hole: today `:62-63` skips them as plain flags. Every other command word is already rejected (`:56-60`).
     - `RO_WORDS` gains no command that can write a file by itself.
  2. Script-body scan in `check_interpreter()`:
     - **Script-operand extraction (closes the pre-existing hole).** Replace "first token not starting with `-`" (`:234`) with a per-interpreter option walk.
       - For `bash`/`sh`, walk the tokens after the command word:
         - A cluster `^[-+][A-Za-z]+$` is options. If it contains `o` or `O` anywhere (`-o`, `-eo`, `-oe`, `-Oe`, `+O`), the next token is that option's argument, never the script; two such letters in one cluster consume two tokens. Track `n`: `-…n…` sets it and `+…n…` clears it, last one wins.
         - `--rcfile` and `--init-file` consume the next token. Other `--long` options consume nothing.
         - `--` ends options. The first token after the options is the script.
         - `-c` anywhere in a cluster means there is no script operand; the existing `-c` text check applies.
         - `-s` means the script is read from stdin and later tokens are arguments.
       - For `python`/`python3`: the bare flags `-W`, `-X` and `-Q` consume the next token. A joined form such as `-Wignore` or `-Xdev` carries its own value and consumes nothing. `-m` means a module, so no script file. `-c` keeps its text check.
       - For `perl`, `node` and `ruby`, and for any `bash`/`sh` token the walk cannot place (an unknown long option, `-s`, a missing operand): **scan every non-option token that names an existing file.** Never scan nothing.
     - **Syntax-check skip.** Skip the body read only when all of these hold in the same segment:
       - the interpreter word is `bash` or `sh`;
       - the walk above ends with `n` set;
       - the walk saw no `-c`, `-s`, `-o`/`+o`/`-O`/`+O` and no long option.

       `bash -nx x.sh` qualifies. `bash -n +n bad.sh`, `bash bad.sh -n` and `bash -o pipefail -n bad.sh` do not.
     - **Trusted-script skip (D1, recommended option A).** Skip the body read only when every check below passes. Any failure, error, timeout or spent budget means the body is scanned exactly as today.
       - **Hardening.** Every git call goes through `git_out`-style hardening (`:75-82`: `GIT_*` env stripped, `GIT_CONFIG_GLOBAL=/dev/null`, `GIT_CONFIG_NOSYSTEM=1`, `-c core.fsmonitor=false -c core.hooksPath=/dev/null`). It also adds `--no-replace-objects` and `GIT_NO_REPLACE_OBJECTS=1`, so a lane's `git replace` cannot swap the base blob. Use `git_out`, never `git_dir()` (`:243`), which does not strip the environment.
       - **Budget.** One command-wide budget covers every new git call in the hook run: a single deadline of 10 s from hook start. Each call's timeout is the smaller of 3 s and the time left. After the first git failure, timeout or spent deadline, make no further trust git calls in this command and scan every remaining script body. That keeps the hook well under its 30 s limit (`agent-specific/claude/settings.json:175-176`; a killed guard fails open, per `guard-audit.sh`). When the budget runs out, the result is a scan, never an allow.
       - **Regular file.** The script path is not a symlink, no path component resolves through a symlink, and `os.path.isfile` holds.
       - **Inside the toplevel.** `realpath(script)` sits inside the toplevel of the script's own repo and not inside any `.artifacts/` dir.
       - **Same repo.** That toplevel equals the toplevel of the payload cwd's repo (`rev-parse --show-toplevel` from both). Both also report the same `--git-common-dir`.
       - **Merge-base.** The anchor is the target of `refs/remotes/origin/HEAD` (`git symbolic-ref --quiet refs/remotes/origin/HEAD`). When `origin/HEAD` is unset, the anchor is `refs/remotes/origin/main` if it exists. The agentic clone has no `origin/HEAD` (plan review round 3). This is the same `main` default `resolve-config.sh` applies (`:195-199`). If neither ref exists, scan. Take `git merge-base HEAD <anchor>`.
         - Do **not** read `CLAUDE_BASE_BRANCH`: the project's `.claude/settings*.json` sit inside the lane's own tree, so a lane could point the anchor at a branch that already holds lane code.
         - Use the remote-tracking ref, not a local branch: a plain `git branch -f` cannot move it.
         - Neither `origin/HEAD` nor `origin/main`, no merge-base (unrelated or orphan history), or any error means scan.
         - Cost: in a repo whose integration branch is not `origin/HEAD`'s target, a merge-base on that other branch may trust less or nothing. The failure is always toward scanning.
       - **Byte compare.** `git hash-object --no-filters -- <relpath>` equals `git rev-parse --verify <merge-base>:<relpath>`. `--no-filters` makes gitattributes clean filters irrelevant. Comparing work-tree bytes makes `assume-unchanged` and `skip-worktree` irrelevant. Requiring the merge-base blob makes commit-then-run and edit-then-commit fail.

     Untracked, modified, new-on-the-lane or out-of-repo scripts are scanned exactly as today.
  3. Leave untouched: inline `-c`/`-e` text checks, heredoc body checks, every `check()` write-target path (redirects, `tee`, copiers, `sed -i`, `perl -i`, `truncate`, `dd`), `lane-bind.sh` denial, parent-scope checks, the recorder move.
  4. `confirm-record`: keep execution denied. Per D2 (recommended), `bash -n …/confirm-record.sh` becomes allowed, since `-n` never executes; flip `F18a` from `fdeny_msg` to `fallow` with cwd at a repo where the file exists. `F18b` stays a deny.
  5. Update the header comment line (`:2`) and the deny message text (`:127-134`) so the read-only list they print matches the new rule.
- **Acceptance:** after 2.2, all of these hold:
  - every 1.2 reproduction case passes;
  - every 1.2 red-first hole case passes (now denied);
  - every 1.2 positive control and every existing case in both guard test files stays green, except `F18a`, flipped per D2;
  - the `origin/HEAD` residual case records its outcome.
- **Test oracle:** 1.2 plus `existing suite`.

## Phase 3: Verify

### 3.1: Affected-only verification of the run

- **File scope:** none (runs tests, edits nothing).
- **Specs:** S10.
- **Command (affected-only, `test-scope`):** this repo has no native affected mode and names no selector in `AGENTS.md`. The resolved set, by the same rule the `test-policy-affected-only-12-14-26` run used, is every `tests/*.test.sh` that references a changed file, found with `git -C <parent> grep -l -e agy-hook-adapter -e lane-artifact-shell-guard -- tests/`. Today that set is `tests/agy-port.test.sh`, `tests/agy-hook-adapter.test.sh`, `tests/lane-artifact-shell-guard.test.sh` and `tests/lane-artifact-shell-guard-repo-work.test.sh`; re-run the grep at verify time and use its output. Run them from the run's parent worktree. A file whose body the installed guard refuses (today `tests/agy-port.test.sh` and `tests/lane-artifact-shell-guard.test.sh`) runs through `bash tests/run-isolated.sh --sha256 <approved hash> <file>`. The `ran:` line records that hash (`docs/conventions.md:256`). The others run with `bash <file>`.
- **S1 evidence, stated honestly.** `run-isolated.sh` covers the checkout's `.artifacts` and `.workflows` with a `--tmpfs` (plan review round 2, the runner's `covers` block).
  - For the boxed `tests/agy-port.test.sh`, a leak would land in that tmpfs and die with the box. A host-side look at the parent's run dir proves nothing for that file.
  - The in-box evidence is 1.1's sandbox cases plus its sentinel. Inside the box the sentinel walks up to the tmpfs `.artifacts` and stays active.
  - The literal S1 (shell cwd inside a real parent worktree, no box) is proven only by the post-landing check.
- **Acceptance:**
  - every file in the set exits 0;
  - `tests/agy-port.test.sh` output shows the sentinel active (not the "sentinel idle" line), with no `bad` line;
  - the host-side check is kept only for the files run unboxed (`tests/agy-hook-adapter.test.sh` and `tests/lane-artifact-shell-guard-repo-work.test.sh`, which drive the adapter). Use a bare `ls <parent>/.artifacts/confirmations/` before and after them, with no redirect and no `test -f`, which the installed guard refuses. The listing must not gain `.agy-session.json`;
  - `git -C <parent> diff --name-only main...HEAD` lists no path outside the four subphase file scopes plus the plan dir and docs.
- **Test oracle:** `existing suite`.

## Phase 4: Record

### 4.1: Docs-root pages and changelog

- **File scope:** `docs/antigravity-port.md`, `docs/known-issues.md`, `docs/architecture.md` or `docs/pipeline.md` only where they describe the guard's read-only rule or script-body scan, and `docs/changelog`.
- **Specs:** S10.
- **Pattern to follow:** existing entries in `docs/changelog` and the guard paragraphs found by `grep -rln lane-artifact-shell-guard docs/`.
- **Acceptance:** pages state the adapter resolves relative paths against the payload cwd, and the guard's read-only list plus the script-trust rule chosen at D1. They also list, as known limits of the body scan, the existing holes named in Risks and the open trust-anchor routes in D1's residual (`update-ref`, `fetch` into a remote-tracking ref, `symbolic-ref` on `origin/HEAD`). The changelog has one entry per bug. If a known-issues entry covers either bug, it is closed.
- **Test oracle:** `existing suite` (`tests/neutral-wording.test.sh` and any test that greps `docs/`, resolved affected-only).

## Risks, open questions, decision points

**D1 — what lets a script body skip the progress-log scan.** The guard cannot tell a test's fixture `"$dir/.artifacts/progress-log.md"` from the run's real log by reading text.

- **A (recommended, amended round 1): trust only a script whose work-tree bytes equal its blob at the merge-base with the target of `origin/HEAD`** (amended round 2: it was `origin/<base>` from `CLAUDE_BASE_BRANCH`). It also requires the same repo and toplevel as the payload cwd, a regular file, no symlink, and a realpath inside the toplevel (2.2 step 2). Only code already landed on the base is trusted. A lane agent controls its own git state (`git init`, commits, `update-index` bits, repo-local attributes), so none of those can grant trust. This costs nothing against today: a new or edited script that mentions the log is denied now too.
  - **Cost:** a builder still cannot run, with `bash <file>`, a test it wrote or edited this run whose body mentions a run-artifact path. That includes this plan's own 1.2 file (see Risks, "this run's own tests").
  - **Residual: the trust anchor is lane-influenceable.** The user decides D1 knowing this. Routes, and their status after 2.2:
    - **`git replace`** (`refs/replace/*` swapping the base blob or commit): closed by `--no-replace-objects` and `GIT_NO_REPLACE_OBJECTS=1` on every trust call; 1.2 has a control.
    - **Overriding `CLAUDE_BASE_BRANCH`** in the lane's own `.claude/settings.local.json` or `.claude/settings.json`: closed by anchoring on `origin/HEAD` and never reading that setting; 1.2 has a control.
    - **Moving the remote-tracking refs:** `git update-ref refs/remotes/origin/<branch> <lane commit>`, `git fetch <path> <ref>:refs/remotes/origin/<branch>`, or `git symbolic-ref refs/remotes/origin/HEAD <other ref>`. **Open.** Each is a deliberate rewrite of a ref shared by every worktree, louder than the incident's scratch script, and no guard covers it today. 1.2 records the `symbolic-ref` outcome as a known residual. A follow-up could deny these ref writes from lane agents.
- **B: tracked and clean at HEAD** (round 1's original recommendation; the same regular-file, same-repo and `hash-object --no-filters` checks, compared against `HEAD:<path>` instead of the merge-base). Lets a builder run tests it just committed.
  - **Residual risk, accepted if picked:** commit-then-run. A lane agent commits a script that writes the run's log, contracts, reports or lane files on its lane branch, then runs it. The write happens before any reviewer reads the diff, so lane-diff review does not close it; it only records it afterwards.
- **C: keep scanning every body; only fix `bash -n`.** Does not meet S6.

**D2 — `bash -n confirm-record.sh` (`F18a`).** A (recommended): allow; `-n` never executes. B: keep the deny. `F18b` (running `tests/confirm-record.test.sh`) stays denied in both, because running that test executes the recorder, and recorder execution is the one thing the gate exists to stop. Under B the guard still blocks the test-running command the ask names in general terms. The user may want B for that file only.

**D3 — how to narrow the confirmation gate.** A (recommended): widen `read_only()` as in 2.2 step 1. Default-deny posture kept, small diff. B: drop the mention gate; deny only recorder execution plus the existing write-target checks. Cleaner, but a larger change to a security guard; a follow-up candidate.

**D4 — Bug 1 defense in depth.** A (recommended): fix the adapter (2.1) plus the sentinel. B: also make `tests/agy-port.test.sh` `cd "$TMP"` at start. B hides a future adapter regression from the sentinel, so it is not recommended.

**Risks.**

- Unverified assumption: the reported "ls/cat" confirmation blocks were the `cd`, `2>/dev/null`/`2>&1` or `-c` shapes. The exact commands were not captured. 1.2 covers all three shapes; if a different shape recurs, it is a new ask.
- **This run's own tests.** The guard installed in `~/.claude` (unchanged until the post-merge sync) scans the body of `bash tests/<x>.test.sh` whenever the payload cwd lets it find the file. `tests/agy-port.test.sh` holds `.artifacts/progress-log.md` 3 times (e.g. `:93`) and `tests/lane-artifact-shell-guard.test.sh` 20 times. The other two affected tests hold it 0 times (`grep -c -F`). So a plain `bash` run of those two files is denied for builders and the 3.1 pass under the installed guard, and after landing under option A for edited files.
  - **Sanctioned route:** `bash tests/run-isolated.sh --sha256 <approved hash> <test-file>`, one file per command (`docs/conventions.md:256`, `docs/antigravity-port.md:48`). The approved hash `f7b3d685…134eae` equals the worktree's `sha256sum tests/run-isolated.sh` (checked 12-17-26), and the runner's body does not name the log.
  - **Effect on S1:** the box mounts a tmpfs over the checkout's `.artifacts`, so the 1.1 sentinel checks that tmpfs (see 3.1). The literal S1 rests on the post-landing check.
  - Builders must not route around any other denial (no scratchpad wrappers, no `bash -c`, no exec-by-path form chosen to dodge the scan). A denial is reported back, never bypassed.
- **Existing holes the widening sits beside (not created by this plan; the body scan is a best-effort net, not a boundary):**
  - `rg --pre <cmd>` passes `read_only()` and runs a command.
  - `git diff --output=<file>` and `git log --output=<file>` pass `read_only()` and write a file that `check()` does not see.
  - `source x.sh`, `. x.sh` and `BASH_ENV=<file> bash tracked.sh` are never body-scanned.
  - A script run by a bare path without `./` (e.g. `tests/x.test.sh`) is never body-scanned (`check_interpreter`, `:233-238`).
  - Variable-built paths (`p=.arti; "$p"facts/…`) evade the text scan.

  Each is a follow-up candidate, not in this plan's scope.
- The merge-base check adds a few hardened git calls (toplevel, common dir, merge-base, `hash-object`, `rev-parse`) per script run. They share one command-wide 10 s budget (2.2 step 2). After the first git failure or timeout, every remaining body is scanned. A slow or blocked git in the lane's repo therefore cannot push the guard past its 30 s timeout and into fail-open.
- The other interpreters (`perl`, `node`, `ruby`) fall back to scanning every existing-file operand. That can add denials for a data file that mentions a run-artifact path. It fails closed, so it is acceptable.
- The guard is installed for every session. A wrong widening is a silent hole. 1.2's positive controls are the guard against that, and they must be red-checked: each one must be shown to deny on `c78dc42`.
- Antigravity runs the same guard through the adapter. 2.2 changes no payload field, so the adapter path needs no change.

## Skill mapping

- **planner** — this plan and spec.
- **builder** lane 1 — 1.1 (contract-tester) then 2.1 (coder). Lane 2 — 1.2 (contract-tester) then 2.2 (coder). The lanes have disjoint file scopes; only lane 2 owns `tests/lane-artifact-shell-guard.test.sh`.
- **orchestrator integration pass** — 3.1.
- **documenter** / `document-local` — 4.1.
- **review-plan**, **review-code**, **review-pr** — the gates; **push-pr** publishes.

## Post-landing checks

- After merge, `sync-install.sh <old>..<new>` from the main checkout, plus the Antigravity install sync for `agent-specific/antigravity/`. Then, from inside a live run's parent worktree, run `bash tests/agy-port.test.sh` and confirm `.artifacts/confirmations/.agy-session.json` is not created. A failure is a new ask.
- In the next dae run with builder lanes, confirm no lane agent is blocked on `bash tests/<name>.test.sh` or `bash -n <hook>.sh`, and none reruns a command through a scratchpad script. A recurrence goes to `docs/known-issues.md` with the exact command.
- In the real agentic clone (which has `origin/main` and no `origin/HEAD`), from a lane-like context (a builder lane's child worktree, or an agent with `agent_type` builder/coder and cwd at that worktree's root), run `bash tests/parent-tree-guard.test.sh` with the file unchanged from `origin/main`. It must be allowed through the `origin/main` fallback. A denial is a new ask with the exact command and the guard's message.
