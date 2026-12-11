# pr-ready-guard-target — the ready guard scans the PR it is asked to flip

### Ask of record

**12-11-26** — Fix the ready guard

Context (the offer this replied to, my own words, quoted for scope): "This false alarm will keep firing for every PR finalized from this session. I can fix the guard so it checks the PR's own branch instead of whatever this folder has checked out, but it's a safety hook, so I'll only change it with your OK. Should I change `pr-ready-hygiene-guard.sh` so it checks the PR's own branch instead of this session's folder?"

Earlier the same day the user had declined that change ("No just get all pr's ready"), then asked for it with the words above.

**12-11-26 — appended, after the PR gate's 3-round cap, escalation choice** — Default-deny round (Recommended)

Option text it selected: "One more builder round: block any command containing the ready phrase unless it's a plain flip (which gets checked) or a quoted mention given to echo, printf, grep or git commit. Then one fresh PR check."

**12-11-26 — appended, plan gate round 3, allowlist additions** — Question asked: "Your default-deny choice named four commands that may mention the ready-flip phrase in quotes: echo, printf, grep and git commit. The plan also allows rg, git log, and gh pr create/edit (for PR titles and descriptions). It also checks, rather than blocks, a flip written as bash -c '<flip>' or eval '<flip>'. Keep those additions?" Answer: "Keep additions (Recommended)"

## Phase syllabus

- [ ] Phase 1: Regression tests (red first)
  - [x] 1.1: Guard contract test + scanner remote/gh-repo cases, observed red
- [ ] Phase 2: Fix
  - [x] 2.1: `check-diff-hygiene.sh` — `--gh-repo`, `--remote`, fail-closed `--pr`   (after: 1.1)
  - [x] 2.2: `pr-ready-hygiene-guard.sh` — resolve each named PR, local-or-remote scan, fail closed   (after: 2.1)
- [ ] Phase 3: Verify
  - [x] 3.1: Full test suite green, scanner clean on this branch's own diff   (after: 2.2)
- [ ] Phase 4: Default-deny round
  - [x] 4.1: Must-block and must-pass guard cases for default-deny, observed red   (after: 3.1)
  - [x] 4.2: Guard default-deny parsing rule   (after: 4.1)
  - [x] 4.3: Full test suite green, scanner clean on the branch diff   (after: 4.2)

Serial, one lane. Every subphase touches the same two hooks or their tests, and 2.2 calls the scanner interface that 2.1 defines. Phase 4 touches only the guard and its test.

## Goal & scope

Classification: **bugfix** (cause known and reproduced). The guard (`agent-agnostic/hooks/pr-ready-hygiene-guard.sh`, PreToolUse on Bash) must scan the PR that `gh pr ready` names, using that PR's own head, base, commits, title and body. It must not scan whatever the session's cwd has checked out.

**Defects being fixed (each observed):**

1. **Wrong target.** The guard reads only the command string's presence of `gh pr ready`, then runs `check-diff-hygiene.sh --base "$BASE"` in the hook's cwd. `$BASE` comes from `CLAUDE_BASE_BRANCH` / `resolve-config.sh` / a `dev`-else-`main` heuristic (guard lines 27-31). The selector and `-R` are never read.
   - Reproduced by this planner on 12-11-26. A `gh help`-style probe whose command string contained `gh pr ready` was run from the daedalus-games main checkout. It was BLOCKED on 12 `Claude-Session:` trailers. Those trailers are main-only history, per the caller's evidence: `git log --format=%B dev..HEAD | grep -ci claude-session` gives 12 on main and 0 on the PR branch.
   - The same defect gave a false positive for icarus612/pixel-art-builder #6 (caller-reported, not re-run).
2. **PR title/body never scanned.** The guard never passes `--pr`, although the scanner's own header names the PR body as the hole it closes. The scanner's `gh pr view "$PR"` has no `-R`. It also swallows gh failure into an empty body (`|| : > "$D/pr"`), so a `--pr` scan can silently skip the body.
3. **Fail-open.**
   - Scanner rc 2 falls through to `exit 0` (guard only acts on `rc = 1`).
   - A missing scanner also exits 0 (`[ -x "$SCAN" ] || exit 0`).
   - Seen while planning: `gh pr ready --help` is treated as a flip and scanned. The pre-filter regex matches it.

4. **Wrapped flips pass unscanned.** This was found by PR gate round 3 (`pr-review.md`, Round 3) against the guard built in phases 1-3. A real flip returned rc 0 without being scanned when:
   - it was wrapped by an option-bearing wrapper or shell: `sudo -u root bash -c`, `timeout 5 bash -c`, `nice -n 5 sh -c`, `env -i bash -c`, `bash -o pipefail -c`;
   - it was run through `xargs … sh -c` or `find -exec sh -c`;
   - it was piped into a shell (`echo "<flip>" | bash`);
   - it was given to `source <(...)`;
   - it was split by backslash-newline, which defeats the pre-filter.

   The user chose a default-deny rule (Ask of record, second entry, and D4). Phase 4 implements it.

**In scope:**
- the guard's targeting, PR resolution, and blocking behaviour;
- the guard's default-deny parsing rule (phase 4);
- the scanner's new `--gh-repo` and `--remote` options, plus fail-closed `--pr`;
- tests for both.

**Out of scope:**
- the comment-check heuristics;
- `strip-agent-trailers.sh`;
- `settings.json` registration (timeout 120 stays);
- `push-pr`'s own belt-and-braces call (see follow-ups);
- installing to `~/.claude` (a post-merge user step, below).

Supersedes no plan.

## Stack & MAJOR versions

- **Bash** with `set -uo pipefail`, plus embedded `python3` (stdlib only: `json`, `re`, `subprocess`, `shlex`). This matches both existing hooks (`agent-agnostic/hooks/check-diff-hygiene.sh`, `pr-ready-hygiene-guard.sh`).
- **No manifest or lockfile.** This repo has none: there is no `package.json` or `go.mod` at its root, and its hooks are plain shell.
- **gh 2.106.0** (`gh --version`, 12-11-26). Verified from `gh help pr ready`, `gh help pr diff` and `gh help pr view`:
  - `gh pr ready [<number> | <url> | <branch>]` takes the flags `--undo[=bool]`, `--help` and `-R, --repo [HOST/]OWNER/REPO`.
  - `gh pr diff` accepts `-R` and `--color`.
  - The `gh pr view --json` fields include `number`, `url`, `headRefName`, `headRefOid`, `baseRefName`, `title`, `body` and `commits`.
  - Each `commits[]` entry has the keys `oid`, `messageHeadline`, `messageBody`, `authors`, `authoredDate` and `committedDate`. Observed on dev-daedalus/daedalus-games#46.

## Conventions to enforce

- **minimal-code-comments.** It is enforced mechanically by `check-diff-hygiene.sh` on this very diff, both at builder teardown and at the ready flip.
  - No banner of 3+ consecutive added comment lines.
  - No file at 25% or more comment lines once it has 10+ comment lines. Tests are not exempt.
  - Both hooks' existing multi-line header blocks are pre-existing. Do not grow them. A rewritten header must stay within the budget.
- **Delete replaced code.** The old `CLAUDE_BASE_BRANCH` / `resolve-config` / `dev`-else-`main` base resolution in the guard goes away entirely. No compatibility path or fallback to the old cwd scan.
- **Exit-code contract.**
  - Hooks block with exit 2 and a stderr reason. This is the existing guard shape.
  - The scanner keeps its `0 clean | 1 violations | 2 usage/env error` contract.
- **Sibling resolution of helper scripts.** Follow `verify-run-scope.sh:104` (`hookdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)`).
- **shell-discipline.** Assert on output content, not exit status alone. Name paths in `git add` (never `-A`).
- **Test style.** Follow `tests/check-diff-hygiene.test.sh`:
  - `pass`/`fail` counters;
  - `# <n>` case markers;
  - a `mktemp -d` root with a `trap` cleanup;
  - final `passed=… failed=…` and an exit status set from the fail count.
- **No network in tests.** A stub `gh` on `PATH` stands in for GitHub. `HOME` points at a temp dir. Its only content is a `.claude/hooks/check-diff-hygiene.sh` symlink to the repo's scanner (see 1.1), so no installed `~/.claude/hooks` copy or global settings is consulted.
- **No attribution trailers** in any commit or PR text.

## Phase 1: Regression tests (red first)

### 1.1: Guard contract test + scanner remote/gh-repo cases, observed red

- **File scope:**
  - `tests/pr-ready-hygiene-guard.test.sh` (new);
  - `tests/check-diff-hygiene.test.sh` (append cases 17+ only; cases 1-16 untouched).
- **Pattern:** `tests/check-diff-hygiene.test.sh`. Covers `new_repo`/`commit_all` fixtures, `run_check`, and the `expect_*` helpers.
- **Stub `gh` contract** (shared by both files; each file defines its own stub inline under its `TMP_ROOT`):
  - It is an executable `gh` in a temp bin dir, prepended to `PATH`.
  - It appends its full argv, one line per call, to `$GH_STUB_LOG`.
  - **`pr view`:**
    - It prints the content of `$GH_STUB_DIR/view-<key>.json`. `<key>` is the positional selector, or `current` when there is none.
    - It exits 1 if that file is absent.
    - It ignores `--json` field lists, `-q`/`--jq` and `-R`, so fixture JSON always carries every field. The fields are `number`, `url`, `headRefName`, `headRefOid`, `baseRefName`, `title`, `body`, and `commits` (each entry `{oid, messageHeadline, messageBody}`).
  - **`pr diff <n>`:** it prints `$GH_STUB_DIR/diff-<n>.patch`, or exits 1 if absent.
  - **`GH_STUB_FAIL=1`:** every call exits 1.
  - **Assertions:** read `$GH_STUB_LOG`. Examples: "a `pr diff` call happened" means the remote path ran; "every call carries `-R acme/widgets`".
- **Guard harness:**
  - It pipes `{"tool_input":{"command": <cmd>}, "cwd": <dir>}` to `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`.
  - It runs the guard with its process cwd set to the payload's `cwd` (a subshell `cd`). The old guard ignores the payload `cwd` and scans the process cwd, so this is what lets each red run exercise the old targeting.
  - It runs with the stub `PATH` and `HOME=<tmp home>`. The tmp home is empty except for `.claude/hooks/check-diff-hygiene.sh`, a symlink to the REPO's `agent-agnostic/hooks/check-diff-hygiene.sh`.
    - That symlink is the old guard's only scanner path (`pr-ready-hygiene-guard.sh:32-33`). Without it the old guard exits 0 on every case, and no red result means anything.
    - The tmp home has no `resolve-config.sh` and no `settings.json`. `CLAUDE_BASE_BRANCH` is unset in the harness. The old guard therefore resolves its base as `dev` if a local `dev` branch exists in the process cwd, else `main` (`pr-ready-hygiene-guard.sh:27-31`).
    - The fixed guard finds its scanner as a sibling and ignores this symlink. The same harness serves both runs.
  - It captures exit code and stderr.
- **Fixture repos:**
  - Each is created with `git init -b main` and `git remote add origin https://github.com/acme/widgets.git`. No fetch is done.
  - The `origin/<base>` refs are created with `git update-ref refs/remotes/origin/<base> <sha>`.
  - Every guard fixture also creates a local branch `dev` at the fork point. The old guard then scans `dev..HEAD` of the process cwd.
  - Unless a case says otherwise, the cwd's `dev..HEAD` range holds at least one commit and carries no attribution. So the old guard's cwd scan exits 0 for a reason that is not "nothing to scan".
  - Extra worktrees are created with `git worktree add`.
- **Guard cases (new file):**
  1. **Non-flip commands pass untouched (exit 0, empty stub log).** The commands are `ls`, `gh pr view 5`, `gh pr ready --help`, `gh pr ready 5 --undo` and `echo "gh pr ready"`.
     - Run them in a cwd whose `dev..HEAD` DOES carry a `Claude-Session:` trailer line. This is an exception to the fixture default.
     - With that cwd, the old guard blocks `--help` and `--undo`: its pre-filter matches them, it scans the cwd, and it finds the trailer.
     - `ls`, `gh pr view 5` and `echo "gh pr ready"` pass on old code too. The old pre-filter needs `gh pr ready` at line start or after an operator.
     - The `echo` subcase checks that shlex segmenting keeps that behaviour.
  2. **Main-only history no longer false-positives.**
     - Setup:
       - The cwd repo is on `main`, and `main` carries a commit whose message has a `Claude-Session:` trailer line.
       - The PR branch `feat` sits in a separate worktree at the PR's `headRefOid`, with clean commits.
       - `origin/dev` points at the fork point.
       - The view JSON has `baseRefName: dev` and a clean title/body.
     - Command: `gh pr ready 7`. Expected: exit 0.
     - **Red on old code because of wrong targeting.** The old guard runs in the cwd (`main`) and resolves base `dev` from the local `dev` branch. It scans `dev..main` through the HOME-symlinked scanner, finds main's trailer, and blocks (exit 2). That is the daedalus-games#46 reproduction.
  3. **Local full scan is used and catches a branch defect (positive control).**
     - Same worktree layout as case 2, with two differences:
       - the cwd's `main` is clean (no trailer on `main`);
       - a `feat` commit carries a `Co-Authored-By:` trailer line.
     - Expected: exit 2, stderr contains `ATTRIBUTION in commit message`, and the stub log has no `pr diff` call.
     - Red on old code because of wrong targeting: the old guard scans the clean `dev..main` in the cwd, not the `feat` worktree, and exits 0.
  4. **PR body attribution blocks.**
     - Clean branch; the view JSON body contains the line `Claude-Session: https://claude.ai/code/session_x`.
     - Expected: exit 2, stderr contains `ATTRIBUTION in PR title/body`.
  5. **Another repo.**
     - Command: `gh pr ready 6 -R other/thing`.
     - The view JSON url is `https://github.com/other/thing/pull/6`; the cwd origin is acme/widgets.
     - Expected:
       - the remote path is taken (`pr diff 6` is in the log, with `-R other/thing` on every gh call);
       - a trailer in `diff-6.patch` added lines blocks (exit 2);
       - the clean variant passes (exit 0).
     - Repeat with the `--repo other/thing` and `--repo=other/thing` spellings, and with a full PR URL as the selector.
  6. **Another branch, not checked out locally.**
     - Same repo; no worktree is on `headRefName`.
     - Expected: the remote path is taken (`pr diff` in the log).
  7. **Stale local HEAD falls back to remote.**
     - A worktree is on `headRefName`, but its HEAD is not equal to `headRefOid` (the fixture JSON names a different sha). Its own `dev..HEAD` holds a commit with a `Claude-Session:` trailer line.
     - The guard's payload `cwd` is that stale worktree.
     - Expected: the remote path is taken (`pr diff` in the log). The stale tree's trailer is NOT reported when the remote fixtures are clean (exit 0).
     - Red on old code because of wrong targeting: the old guard scans the stale worktree's `dev..HEAD` and blocks.
  8. **Multiple `gh pr ready` in one command.**
     - Command: `gh pr ready 7 && gh pr ready 6 -R other/thing`.
     - PR 7 is clean and PR 6 has a trailer in its body.
     - Expected: exit 2, and stderr names PR 6's URL. Swapping which one is dirty also blocks.
  9. **Scanner rc 2 blocks.**
     - `GH_STUB_FAIL=1` makes resolution fail. Expected: exit 2, with stderr naming the invocation as unresolvable.
     - Separately: resolution succeeds, but `diff-<n>.patch` is absent so the remote scan errors. Expected: exit 2, with stderr saying the PR could not be scanned.
  10. **Unresolvable selector blocks.**
      - Command: `gh pr ready $(gh pr list -q x)`. Expected: exit 2.
- **Scanner cases (appended to the existing file), each driving `check-diff-hygiene.sh` directly with the stub:**
  - **17:** `--pr 3 --gh-repo acme/widgets` in local mode. A body trailer gives exit 1 and `ATTRIBUTION in PR title/body`. The stub log shows `-R acme/widgets` on the `pr view` call.
  - **18:** `--pr 3` with `GH_STUB_FAIL=1`, in a clean git fixture with a committed diff vs `main`, gives exit 2. Previously it silently scanned an empty body.
  - **19:** `--remote --pr 4 --gh-repo acme/widgets` with no `--base` and run outside any git repo. A trailer in an added diff line gives exit 1. Output carries the remote-mode notice (see 2.1).
  - **20:** remote mode with a commit `messageBody` trailer gives exit 1 and `ATTRIBUTION in commit message`.
  - **21:** remote mode with a comment banner in the diff and nothing else gives exit 0. Comments are not checked remotely, and the notice says so.
  - **22:** `--remote` without `--pr` or without `--gh-repo` gives exit 2. So does `--remote --scope comments`.
- **Acceptance:**
  - Both files run with `bash tests/<file>`.
  - Against the UNFIXED hooks, under the harness above, the following are observed red. The exit report records the red output. The reasons are worked out from `pr-ready-hygiene-guard.sh:27-49` and `check-diff-hygiene.sh:24-58` as they stand.
    - **Guard 1** (`--help` and `--undo` subcases only): the old guard scans the trailer-bearing cwd and blocks. The other subcases pass on old code too.
    - **Guard 2:** the old guard blocks on the cwd's main-only trailer.
    - **Guard 3:** the old guard scans the clean cwd, not the `feat` worktree, and exits 0.
    - **Guard 4:** the old guard never passes `--pr` and exits 0.
    - **Guard 5** (blocking variants): the old guard scans the clean cwd, ignores `-R`, and exits 0. The log assertion fails too.
    - **Guard 6:** the old guard never calls gh, so there is no `pr diff` in the log.
    - **Guard 7:** the old guard blocks on the stale worktree's trailer.
    - **Guard 8, 9 and 10:** the old guard scans the clean cwd, never calls gh, and exits 0.
    - **Scanner 17:** the old scanner rejects `--gh-repo` as an unknown arg (exit 2; expected 1).
    - **Scanner 18:** the old scanner swallows the gh failure and exits 0 (expected 2).
    - **Scanner 19-21:** the old scanner rejects `--remote` (exit 2; expected 1, 1 and 0 with the notice).
  - **Expected green on old code, not counted as red:**
    - **Scanner 22:** it expects exit 2, which the old scanner already gives by rejecting `--remote`. It pins the new usage errors.
    - **Guard 5's clean variants:** they expect exit 0, which the old guard gives. Their log assertions are red, though.
  - If any listed case comes out green on old code, the builder stops and reports it. It must not adjust the expectation to match.
  - Cases 1-16 of the scanner test stay green.
- **Test oracle:** `new contract tests`, written from this plan text alone. The contract-tester does not read either hook's source.

## Phase 2: Fix

### 2.1: `check-diff-hygiene.sh` — `--gh-repo`, `--remote`, fail-closed `--pr`

- **File scope:** `agent-agnostic/hooks/check-diff-hygiene.sh`.
- **Pattern:** the existing arg loop, the `$D` temp files, and the python scan block. The diff parser already handles `+++ b/` headers, which `gh pr diff` emits.
- **Behaviour:**
  - **`--gh-repo <owner/repo>`:** every `gh` invocation gets `-R <owner/repo>`.
  - **Local `--pr <n>`:**
    - Title and body come from `gh pr view <n> [-R r] --json title,body`, parsed by python `json` (no `-q`).
    - If gh is missing or exits non-zero, the scanner prints a reason and exits **2**. This replaces `|| : > "$D/pr"`.
  - **`--remote`:**
    - It requires `--pr` and `--gh-repo` (exit 2 otherwise); `--base` and `--repo-dir` are not required.
    - It touches no git repo.
    - It fetches the diff with `gh pr diff <n> -R r --color never`.
    - It fetches `title`, `body` and `commits` with `gh pr view <n> -R r --json title,body,commits`. The commit log is built as `oid\nmessageHeadline\n\nmessageBody` per commit, so the existing per-line attribution scan applies unchanged.
    - Any gh failure exits 2.
    - The scope is forced to `attribution`. `--scope comments` with `--remote` is exit 2.
    - Output always includes the line `check-diff-hygiene: remote mode - attribution only (comment checks need a local checkout)`.
    - An empty remote diff is not "nothing to scan": commits, title and body are still scanned.
  - **Unchanged:** the local-mode empty-diff/dirty-tree logic, the comment checks, and vendored detection.
  - **Usage line and header:** updated to list the new flags, within the comment budget.
- **Acceptance:**
  - Scanner cases 17-22 go green.
  - Cases 1-16 stay green.
  - Builder teardown's invocation (`check-diff-hygiene.sh --base "<parent-branch>" --scope all`, `agent-agnostic/agents/builder.md:42`) behaves exactly as before.
- **Test oracle:** `existing suite`, plus the 1.1 scanner cases.

### 2.2: `pr-ready-hygiene-guard.sh` — resolve each named PR, local-or-remote scan, fail closed

- **File scope:** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`.
- **Pattern:**
  - payload parsing as now;
  - the chain-operator segment split from `branch-squash-guard.sh:244-248`;
  - sibling-script resolution from `verify-run-scope.sh:104`.
- **Behaviour:**
  - **Pre-filter.** Keep the cheap `grep` pre-filter. Exit 0 when no `gh pr ready` appears.
  - **Parse the command** (python `shlex`, splitting on `&&`, `||`, `;`, `|`).
    - Each segment whose tokens begin with `gh pr ready` (optionally after `sudo`) is one invocation.
    - From each invocation take:
      - the selector: the first non-flag positional, which may be a number, URL or branch, or none;
      - the repo, from `-R`, `--repo <r>` or `--repo=<r>`.
    - Skip an invocation carrying `--help`/`-h`, or `--undo`/`--undo=true`. Those are not a ready flip.
    - A selector or repo containing `$` or a backtick, or a tokenizer error, makes the invocation **unresolvable**, which blocks.
  - **Resolution directory.** The payload `cwd`, falling back to `$PWD`. If an earlier segment in the same command is `cd <dir>`, use that dir (relative to cwd), because a selector-less `gh pr ready` resolves against it.
  - **Resolve each invocation** with `gh pr view [<sel>] [-R r] --json number,url,headRefName,headRefOid,baseRefName`, run in the resolution directory.
    - Failure or unparseable output blocks, naming the invocation.
    - `owner/repo` is taken from the URL path (`/<owner>/<repo>/pull/<n>`).
  - **Local full scan, only when all of these hold:**
    - the resolution directory is a git repo;
    - its `origin` URL normalises to the same `owner/repo` (https or ssh form, case-insensitive, `.git` stripped);
    - `git worktree list --porcelain` shows a worktree on `refs/heads/<headRefName>` whose HEAD equals `headRefOid`;
    - `origin/<baseRefName>` resolves.

    Then run `check-diff-hygiene.sh --base origin/<baseRefName> --repo-dir <that worktree> --pr <n> --gh-repo <owner/repo> --scope all`.
  - **Remote scan otherwise:** `check-diff-hygiene.sh --remote --pr <n> --gh-repo <owner/repo>`.
  - **Blocking.**
    - Every invocation is evaluated.
    - Scanner rc 1 blocks with its output. Any other non-zero rc blocks with "could not scan <url>" plus its output.
    - A missing scanner blocks (see decision D1).
    - **Dirty PR worktree:** this is fail-closed by design. If the matched worktree has uncommitted paths and no committed diff vs the base, the scanner refuses with rc 2 (`check-diff-hygiene.sh:41-48`), and the guard blocks with "could not scan". There is no silent fallback to remote: the person flipping the PR should commit or stash first.
    - The guard exits 2 if any invocation blocked. Stderr names each blocked PR URL and the mode used.
    - The existing "fix the branch… do not route around" footer stays.
  - **Delete** the `CLAUDE_BASE_BRANCH` / `resolve-config.sh` / `dev`-else-`main` resolution and the `$HOME/.claude/hooks` scanner path.
- **Acceptance:**
  - All guard cases from 1.1 go green.
  - `tests/hook-registrations.test.sh` stays green. It pins the registration (`$H/pr-ready-hygiene-guard.sh`, timeout 120, unscoped), not the behaviour.
- **Test oracle:** `existing suite`, plus the 1.1 guard cases.

## Phase 3: Verify

### 3.1: Full test suite green, scanner clean on this branch's own diff

- **File scope:** none (read-only verification). Fixes found here go back into 2.1/2.2's files.
- **Acceptance:**
  - Every `tests/*.test.sh` passes, in particular `pr-ready-hygiene-guard`, `check-diff-hygiene` and `hook-registrations`.
  - `agent-agnostic/hooks/check-diff-hygiene.sh --base main --scope all` run in the lane worktree exits 0 on the committed diff.
  - Both hooks pass `bash -n`.
- **Test oracle:** `existing suite`.

## Phase 4: Default-deny round

The rule this phase implements is fixed by D4. Phase 4 changes only how a command is classified. The resolution, the local-or-remote scan and the blocking from 2.2 apply unchanged to every invocation that rule (a) admits.

### 4.1: Must-block and must-pass guard cases for default-deny, observed red

- **File scope:** `tests/pr-ready-hygiene-guard.test.sh`. Append new numbered cases after the last existing case (`# 19`). Existing cases change only where listed under "Intended expectation changes" below.
- **Pattern:**
  - the existing `blocked_case`, `passes_case` and `resolved_case` helpers;
  - the stub `gh`, its call log, and the `$TAIL` selector convention already in that file.
- **Must block** (exit 2; stderr contains `unresolvable invocation` and `write the flip plainly`; the stub log shows no `pr view` call). These are the round 3 forms plus the forms the rule newly denies:
  - `sudo -u root bash -c "gh pr ready 5"`
  - `timeout 5 bash -c "gh pr ready 5"`
  - `nice -n 5 sh -c "gh pr ready 5"`
  - `env -i bash -c "gh pr ready 5"`
  - `bash -o pipefail -c "gh pr ready 5"`
  - `echo 5 | xargs -I{} sh -c "gh pr ready {}"`
  - `find . -exec sh -c "gh pr ready 5" \;`
  - `echo "gh pr ready 5" | bash`
  - `source <(echo "gh pr ready 5")` (also `. <(...)` and `bash <(...)`)
  - `timeout 5 gh pr ready 5` (a wrapper outside the simple-prefix list)
  - `bash -lc "gh pr ready 5"`, `bash --login -c "gh pr ready 5"`, `bash -x -c "gh pr ready 5"` (shell options other than `-c`)
  - `echo "gh pr ready 5" > x.sh; bash x.sh` (an allowlisted mention followed by a shell)
  - `printf '%s' "gh pr ready 5" | sh`
  - `echo "gh pr ready 5" | /bin/bash` and `echo "gh pr ready 5" | dash` (shell matched by basename; `dash`/`ksh`/`fish` included)
  - `git log --grep "gh pr ready" | xargs echo` (an allowlisted mention piped into `xargs`)
- **Backslash-newline is joined, then scanned.** The command is `gh pr \` + newline + `ready 5`.
  - With PR 5's view JSON body carrying an attribution line: exit 2, stderr contains `ATTRIBUTION in PR title/body`, and the stub log shows a `pr view` call.
  - With clean fixtures: exit 0, and the stub log shows a `pr view` call.
  - The same check applies with the split elsewhere in the phrase (`gh \` + newline + `pr ready 5`).
- **Must pass untouched** (exit 0, empty stub log):
  - `echo "gh pr ready"`
  - `printf '%s\n' "gh pr ready 5"`
  - `grep -n "gh pr ready" notes.txt`
  - `rg "gh pr ready"`
  - `git commit -m "fix gh pr ready guard"`
  - `git commit -F msg.txt` (no phrase; a control)
  - `git log --grep "gh pr ready"`
  - `gh pr create --title "x" --body "gh pr ready guard"`
  - `gh pr edit 5 --body "gh pr ready guard"`
  - `gh pr edit 5 --body="gh pr ready guard"`
  - `gh pr ready --help`
  - `gh pr ready 5 --undo`
  - `echo "gh pr ready" | grep ready` (piped into a non-shell)
- **Must be resolved and scanned** (clean fixtures give exit 0 and a `pr view` call in the log; a dirty PR body gives exit 2). The existing case 15 and 16 forms already cover these and stay as they are. Add `sudo gh pr ready $TAIL` after `ls &&` and `eval "gh pr ready $TAIL"` only if they are not already present.
- **Intended expectation changes:** none are expected. Existing cases 15-19 are all compatible with D4. Every case 19 block keeps its `unresolvable invocation` marker. If an existing case does conflict with D4, the builder reports it in the exit report and changes only that expectation, toward blocking. A pass is never loosened.
- **Acceptance:**
  - Against the current guard (HEAD `a2c0113` or later on the parent branch), every must-block case that round 3 observed at rc 0 comes out red. That covers the first nine bullets, `printf … | sh`, and the `git log … | xargs` form.
  - **`timeout 5 gh pr ready 5`** already exits 2 today (the phrase spans unquoted tokens, so the current guard blocks it as an unresolvable invocation). It is red only through the missing `write the flip plainly` marker.
  - **The `bash -lc` / `--login` / `-x` forms** are red because today they are resolved, so with clean fixtures they exit 0. The `> x.sh; bash x.sh` form is red because its mention is skipped and `bash x.sh` holds no phrase.
  - The backslash-newline cases are red because the pre-filter exits 0 with no `pr view` call.
  - The must-pass cases are green on the current guard. They must stay green.
  - The exit report records the red output case by case. A listed case that comes out green on the current guard is reported, not re-expected.
- **Test oracle:** `new contract tests`, written from this plan text. The contract-tester does not read the guard source.

### 4.2: Guard default-deny parsing rule

- **File scope:** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`.
- **Pattern:** the current `process`, `segments`, `strip_prefixes`, `shell_payload` and `has_subst` functions and the `WRAPPERS` set. The rule replaces the classification logic in `process`. Delete the "single token contains the phrase" skip and the final whole-command backstop. Default-deny makes both unnecessary, and keeping them beside the new rule is the old-and-new duplication the conventions forbid.
- **Behaviour (D4):**
  - **Normalise first.** Join backslash-newline into a space before both the pre-filter and the tokenizer.
  - **Pre-filter.** It matches `gh\s+pr\s+ready\b` anywhere in the normalised command. No match means exit 0, as today.
  - **Process substitution.** `<(…)` and `>(…)` whose content contains the phrase block, as `$(…)` and backticks already do.
  - **Per segment.** A segment is split on `&&`, `||`, `;`, `|` and newline, as today. A segment that contains the phrase in any token is allowed only under (a) or (b).
    - **(a) Direct flip.**
      - Strip the simple prefixes: `NAME=value`; `env` followed by assignments only (any `env` option disqualifies it); `command`; `exec`; `time`; `nohup`; and `sudo` immediately followed by a non-option word (any `sudo` option disqualifies it).
      - What remains must begin `gh pr ready`. It is then parsed as in 2.2 (the `--help`/`--undo` skips, `-R` forms, `$`/backtick selector block) and then resolved and scanned.
      - **Recursion.** After prefix stripping, the segment may be exactly `bash|sh|zsh -c <payload>` (no other shell option before or after `-c`; trailing positional args allowed only if none contains the phrase), or `eval <args…>`. Then the payload, or the joined args, is processed recursively under the same rule, keeping the existing depth cap. Hitting the cap blocks.
    - **(b) Non-executing mention.** Two conditions:
      - The segment's command is one of `echo`, `printf`, `grep`, `rg`, `git commit`, `git log`, `gh pr create` or `gh pr edit`.
      - Each occurrence of the phrase is fully contained in one quoted argument token. The phrase spans spaces, so a whole occurrence inside one token means it was quoted in the source.
        - A phrase spread across unquoted tokens blocks, even on an allowlisted command. Detect it by matching the phrase against the segment's tokens joined with spaces, after removing the tokens that contain it whole.
        - This keeps the existing case 19 blocks: `echo gh pr ready 6` (all words unquoted) and `echo "gh pr ready" gh pr ready 6` (one quoted occurrence plus one unquoted).
        - For `git commit` such a token must be the value of `-m`/`--message`/`-F`.
        - For `gh pr create`/`gh pr edit` it must be the value of `--title`/`--body` (including the `=` form).

      A mention is still denied if any later segment in the same command, by any operator including `|`, begins (after simple prefixes) with a shell or executor. The command word is compared by basename, so absolute paths such as `/bin/bash` match. The names are `bash`, `sh`, `zsh`, `dash`, `ksh`, `fish`, `eval`, `source`, `.` and `xargs`. 4.1 adds must-block cases `echo "gh pr ready 5" | /bin/bash` and `echo "gh pr ready 5" | dash`.
    - **Everything else that contains the phrase blocks.** The record is emitted as an unresolvable invocation. Stderr keeps the existing `unresolvable invocation` marker and adds: `write the flip plainly, for example: gh pr ready <n> -R <owner>/<repo>`.
  - **Here-doc bodies keep today's line-by-line handling.** A body line holding a plain flip is resolved and scanned. A body line holding any other form of the phrase falls under the same rule.
- **Acceptance:**
  - All 4.1 cases go green.
  - Every existing guard case stays green, apart from any intended change reported under 4.1.
  - `tests/hook-registrations.test.sh` stays green.
- **Test oracle:** `existing suite` plus the 4.1 cases.

### 4.3: Full test suite green, scanner clean on the branch diff

- **File scope:** none (read-only verification). Fixes found here go back into 4.2's file, or 4.1's file for a test defect.
- **Acceptance:**
  - Every `tests/*.test.sh` passes.
  - `agent-agnostic/hooks/check-diff-hygiene.sh --base main --scope all` exits 0 on the lane's committed diff.
  - The guard passes `bash -n`.
  - The guard's comment budget holds: no banner, and no density violation.
- **Test oracle:** `existing suite`.

## Risks, open questions, decision points

- **D4: default-deny parsing rule. Decided by the user** (Ask of record, second entry: "Default-deny round (Recommended)").
  - The choice: block any command containing the ready phrase unless it is a direct flip, which is checked, or a quoted mention given to a non-executing command.
  - The coordinator's amendment added `rg`, `git log` and `gh pr create`/`edit` (`--title`/`--body`) to the allowlist. It also kept the `--help`/`--undo` skips and the simple-prefix set already supported.
  - **The additions are user-decided** (Ask of record, third entry: "Keep additions (Recommended)"). They are:
    - the `rg`, `git log` and `gh pr create`/`edit` mentions;
    - checking, rather than blocking, a flip written as bare `bash -c '<flip>'` or `eval '<flip>'`.
  - **Accepted limit:** the later-segment check covers shells (`bash`, `sh`, `zsh`, `dash`, `ksh`, `fish`) and `eval`, `source`, `.` and `xargs`, by basename. Other interpreters that can execute a piped mention are not covered: `awk` with `system()`, `python3 -c` / `perl -e` / `node -e` reading stdin, and similar. Record this in the known limits alongside the file-then-execute limit.
  - Recorded consequence: forms that today are resolved and scanned are now refused, and must be rewritten plainly. These are wrappers with options (`timeout`, `nice`, `sudo -u`, `env -i`) and shells with any option other than `-c` (`-l`, `--login`, `-x`, `-o`). Refusing is stricter than scanning, never looser.
  - Accepted limit: a mention written to a file in one tool call and executed in another (`echo "<flip>" > x.sh`, then later `bash x.sh`) cannot be seen by a per-call guard. The mention is allowed and the later call holds no phrase. Record this in the known limits.
  - Accepted inconvenience: an allowlisted mention followed by a shell segment in the same command is refused, even when the shell segment is unrelated.

- **D1: missing scanner — decided by the user at the first plan gate: block.** The guard blocks with "scanner not installed next to the guard", failing closed as defect 3 requires. The rejected alternative was to keep exit 0. The scanner and guard ship together through `sync-install.sh`, so a missing scanner is an install fault.
- **D2: remote mode — decided by the user at the first plan gate: attribution-only.**
  - Remote scans run no comment checks, and print the notice line instead. Comment noise is still enforced at builder teardown, which always scans locally.
  - Accepted cost: a PR flipped from a session with no matching worktree gets no comment check at the ready flip.
  - The rejected alternative was remote comment checks with vendored detection disabled, which risked false positives on vendored code.
- **D3: base ref — decided by the user at the first plan gate: no local-base fallback.**
  - The local scan uses `origin/<baseRefName>`. If that does not resolve, the guard runs the remote scan, never a scan against the local `<base>` branch.
  - Reason: a stale or diverged local base is exactly the cwd-config trust this fix removes.
  - A stale `origin/<base>` is acceptable. It only widens the scanned range: possible false positive, never a false negative.
- **Assumption, unverified: `gh pr view --json commits` may be capped** (GraphQL page size, possibly 100). Only a 42-commit PR was observed. A PR with more commits than the cap would have its tail commits unscanned in remote mode, though not their diff lines. Follow-up if it matters: `gh api --paginate repos/<r>/pulls/<n>/commits`.
- **Assumption, unverified: `gh pr diff` may have a size limit.** GitHub may refuse a very large diff. If it does, gh exits non-zero and the remote scan returns rc 2. The guard then blocks with "could not scan", which is safe though inconvenient. Nothing passes unscanned.
- **Dirty PR worktree blocks** (see 2.2). This is deliberate fail-closed behaviour, not a defect.
- **Assumption, unverified: `baseRefOid` semantics** for open PRs. Not used for that reason; observed only on a merged PR, where it is frozen.
- **The quoted-text case in guard case 1** (`echo "gh pr ready"`) depends on shlex segmenting. The old pre-filter matched it only at line start or after an operator, so it already passed. The test pins that it still does.
- **Follow-up candidates** (not in this fix, per minimal scope):
  - `agent-agnostic/skills/push-pr/SKILL.md:79` could pass `--gh-repo`. It runs from the PR's own worktree, so it resolves correctly today. It now fails closed (rc 2) on a gh error, which its refusal logic already covers.
  - The user's auto-memory note "PR-ready guard scans cwd repo — run `gh pr ready` from inside the PR's worktree" becomes stale after install. That is a user or orchestrator update, not a builder write.

## Skill mapping

- **builder** (one lane, l1): runs 1.1 → 2.1 → 2.2 → 3.1 in its child worktree off `bug/pr-ready-guard-target`. The default-deny round runs 4.1 → 4.2 → 4.3 the same way, in one lane. Its file scope is the guard and its test only.
  - **contract-tester** writes 1.1 from this plan text, blind to the hook sources.
  - **coder** packets implement 2.1, then 2.2.
  - Builder teardown runs `check-diff-hygiene.sh` on the lane diff.
- **review-code**, then **review-pr** gates.
- **documenter → document-local** (Record stage):
  - add a `docs/known-issues.md` entry: "pr-ready-hygiene-guard scanned the cwd branch, not the named PR". Give it Limitation, Source and Status sections, matching the neighbouring entries, with Status Resolved by this run;
  - update the guard's description in `docs/pipeline.md` if any behavioural text there names the old cwd/base resolution. Today only the timeout line at `docs/pipeline.md:228` mentions it.
  - The repo has no changelog file. The changelog is the commit message, per `document-local`.
  - **Default-deny round, required at Record:** reword the parsing text in `docs/pipeline.md` (the Parsing bullet, around line 272) and in `docs/known-issues.md` (the Status paragraph, around line 128).
    - Both currently overclaim that any segment still holding the phrase "including wrappers with options, such as `sudo -u`" blocks. Round 3 showed `sudo -u root bash -c "<flip>"` passing.
    - Replace that text with D4's rule as implemented: direct flips after simple prefixes, or inside a bare `bash|sh|zsh -c` / `eval`, are scanned; quoted mentions to the non-executing allowlist pass; everything else blocks with "write the flip plainly".
    - List the accepted limit: a mention written to a file in one tool call and executed in a later one.
    - The Record pass re-ticks the syllabus, including 4.1-4.3.
- **push-pr:** `open-draft`, `update` and `finalize` stages.
- **Post-merge user step (not a builder subphase; builders never write `~/.claude`):** from the agentic main checkout after merge, run `agent-agnostic/hooks/sync-install.sh` (usage: `[<git-range>] [--full] [--check] [--home <dir>] [--agy] [--claude]`). It installs both hooks to `~/.claude/hooks/`, replacing the byte-identical stale copies.
