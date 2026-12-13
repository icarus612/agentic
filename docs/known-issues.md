# Known issues

This page is the docs root's home for known gaps in current behavior and for work that is parked
on purpose. An entry here is **not** a bug report and **not** a backlog: it records a limitation
someone will actually hit, states whether anything is planned about it, and points at where that
plan lives. A parked proposal listed here is deliberately parked, not stale — it is not to be
deleted as cleanup.

Each entry follows the same shape: the limitation, where it's visible in the source, and its
status (parked with a pointer / no plan / fixed and awaiting removal).

## `-w none`: single-lane, no child-worktree isolation

**Limitation.** `--worktree none` runs every stage in the current checkout with no worktree at
all, and restricts builder dispatch to ONE lane at a time — there are no child worktrees, so
there is no physical isolation for parallel builders (`agent-agnostic/skills/dae/worktree-modes.md:13-15`
for the mode's definition; `agent-agnostic/skills/dae/build.md:27` for the single-lane
consequence). This mode DOES seed a run dir — `<repo-root>/.artifacts/` (`contracts/`, `reports/`,
`progress-log.md`, the `dae-role` marker) — mirroring what `workflow-setup.sh` seeds for a normal
parent worktree; the single-lane builder later reuses that same `.artifacts/` for its own contract
and exit report, since there is no separate child worktree to hold them.

**Source.** `agent-agnostic/skills/dae/worktree-modes.md:13-15`, `agent-agnostic/skills/dae/build.md:27`.

**Status.** Parked with a pointer. The redesign under discussion has the current checkout become
the run's PARENT while builder lanes still get isolated child worktrees. See
`project-plans/proposals/none-mode-parent-08-28-26.md` — that proposal is **intentionally parked,
not stale**: it was split out of an unrelated plan on purpose, and stays here until someone picks
it up deliberately.

## Two pre-plan files with no builder exit report: `57d2a3e`

**Limitation.** `tests/report-middle-contract.test.sh` and `tool-based/confluence/AGENTS.md` carry
no builder exit report claim, so `verify-run-scope.sh` flags them as unclaimed product changes
whenever it is re-run against `write-enforcement-and-ask-inlining-09-01-26`'s branch history. Both
files trace to `57d2a3e92d9fdde5d1a97c1a550b7d4891116403`, the branch's first commit (2026-09-01
15:55), made roughly seven hours before the plan itself was promoted (`01d8903`) — the orchestrator
wrote them directly, during the max-rigor `prove` audit that produced the plan, closing findings I10
(no `AGENTS.md` for the `tool-based/confluence/` tech layer, though `docs/tool-based.md` documents it
as the first entry of the standard layer shape) and supplying the `dae-axes-restructure-08-23-26`
§6.1 test oracle that had been declared but never shipped. No builder lane ever owned these files, so
no exit report legitimately can.

**Why not manufacture a claim.** `code-review.md`'s rounds 3-5 considered writing a fake builder
exit report retroactively, purely to make `verify-run-scope.sh` pass, and rejected it: doing so
"would launder an orchestrator product write into a fake builder claim and destroy the ledger's
meaning." The gate's actual resolution was to supply the missing review coverage directly — reading
both files in full and confirming neither is a defect (the Confluence `AGENTS.md` matches
`artifact-locations`/`doc-format`; the test file is test-only, 12 passing cases) — rather than paper
over the gap with a false claim. A disclosed, honestly-red ledger entry was judged better than a
green one obtained by lying about who wrote what.

**Source.** Commit `57d2a3e92d9fdde5d1a97c1a550b7d4891116403` ("fix(docs,hooks): close the four
Partials the plan audit found, plus two strays"); discussed at length in
`write-enforcement-and-ask-inlining-09-01-26`'s `code-review.md` (rounds 3-5). That plan shipped as
`21518ff` on `main`; its own plan dir is subject to the usual archive rule (only `plan.md` survives
to `completed/`), which is why this disclosure needs a home outside it.

**Status.** No plan and no pointer — this is a closed, one-time disclosure, not a parked proposal. A
future `verify-run-scope.sh` run against this same branch history will still report these two files
unclaimed; that is documented and expected, not a gap in the enforcement that shipped in `21518ff`.

## `parent-tree-guard.sh`: a promoted plan gets a sticky `deny`

**Limitation.** The plans-ledger keys every verdict on `(content hash, absolute path)` and judges a
path the first time it appears, under whatever `dae-role` is active then. The planner's proposal is
recorded `ok` under role `planner`. `plan-lifecycle.sh promote`, which `build.md` assigns to the
orchestrator, then moves it unchanged to `<slug>/plan.md`. The hash is the same but the path is new,
so it is judged under role `orchestrator`, which `role_allows()` limits to `*-review.md` and
`sync-report.md`. The result is a sticky `deny` that fires on every Bash call and at Stop until the
plan is committed. `plan-review.md` survives the same move only because of its basename. A pure
move of already-approved content is flagged as an orchestrator write, which is a false flag.
`2c8afa8` avoids this for `push-main`, which moves and commits in one call, but the `push-pr` route
still hits it: promote, then a separate `open-draft` commit.

Observed on mythic-made run `signup-countdown-click` (2026-10-21):

```
ok   d35d525b… project-plans/proposals/signup-countdown-click-10-20-26.md
deny d35d525b… project-plans/signup-countdown-click-10-20-26/plan.md
```

The documenter's Record-stage output is the same class, confirmed on mythic-made run
`home-countdown-mobile-taps` (2026-11-02). The documenter's edits to `docs/` (`hero.md`,
`changelog.md`, `known-issues.md`) were denied as product writes on the orchestrator's next Bash
call. The Write tool's agent identity lets the documenter write past `scope-writes.sh`, but
`parent-tree-guard.sh`'s scan of the uncommitted tree judges each path only by the `dae-role`
marker, which reads `orchestrator` at Record. The deny cleared once `push-pr --stage update`
committed the docs. The proposed fix below covers the move case only; the documenter case needs
the guard to credit a write made under a non-orchestrator agent identity.

**Source.** `agent-agnostic/hooks/parent-tree-guard.sh` (the ledger lookup and the write; `role_allows`).

**Status.** Resolved (agentic run `agentic-guard-fixes`, 2026-11-05). Ledger `src` lines are role-tagged and inherited under `plans_root`, so a pure move keeps its approval while a fresh-hash orchestrator write is still denied. A credit-only `PostToolUse` Write-family mode keyed on `agent_type` (`planner`, `documenter`) credits those agents' own writes, including the documenter's docs-root edits.

## `check-diff-hygiene.sh`: reworded comments count as new comments

**Limitation.** The comment checks (banner and density) count every `+` line in the diff. git shows
an edited line as a `-`/`+` pair, so a comment that already existed and had one word changed counts
as newly added commentary. On mythic-made PR #117 (2026-10-22), `signup-section.svelte.test.ts` was
reported as "7/13 added lines are comments", but 4 of the 7 were existing comments where only a
component name changed. That instance stayed under the threshold and did not block, but a rename
that rewords a few existing comment lines can trip `COMMENT DENSITY` or `COMMENT BANNER` and block
`gh pr ready` through `pr-ready-hygiene-guard.sh`, on code that added no commentary at all.

**Source.** `agent-agnostic/hooks/check-diff-hygiene.sh` (the added-line collector and the banner/density counts).

**Status.** Resolved (agentic run `agentic-guard-fixes`, 2026-11-05). Within a hunk, reworded comment lines are paired with the removed ones and only unpaired added comment lines count. A pure reword passes; a new banner in one hunk still fails.

## `pr-ready-hygiene-guard.sh`: scanned the cwd branch, not the named PR

**Limitation.** The guard resolved its base and diff from the cwd repo rather than from the PR the
command named, so a flip of another PR (or of a PR from another repo, via `-R`) was judged against
the wrong branch, or not judged at all. It also never scanned the PR title or body, which become the
squash commit message, and it failed open: a missing scanner, an unresolvable PR or a parser crash
let the command through.

**Source.** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`, `agent-agnostic/hooks/check-diff-hygiene.sh`
(`--gh-repo`, `--remote`). Behaviour is described in `pipeline.md`.

**Status.** Resolved (agentic run `pr-ready-guard-target`, 2026-12-11). Each target is resolved via
`gh` and scanned locally or remotely, and every failure path blocks. Shell redirections and their
targets are no longer taken as the PR selector. Parsing is default-deny. Detection runs on a
quote-stripped copy: `ready` together with `gh`, `$` or a backtick. A command that triggers must be
shape 1, a plain flip (optionally after `cd <dir> &&`, with redirections) chained only to read-only
`gh pr view` or further plain flips, which is scanned; or shape 2, one mention command from the
allowlist (`echo`, `printf`, `grep`, `rg`, `git commit`, `git log`, `gh pr create`/`edit`,
`progress-log.sh`), optionally chained to read-only `gh pr view`, with no `$`, backtick, unquoted
backslash, unquoted `#` or newline and no structural character outside quotes, which passes.
Everything else that triggers blocks with "write the flip plainly". Accepted limits: deliberate
run-time assembly of the flip (substitution, brace expansion, ANSI-C quoting, globs, split variables)
is left to the auto-mode classifier and the no-routing-around-guards rule; `rg --pre` and any
allowlisted command that runs another program are not covered; a file written in one call and run in
a later one is invisible to a per-call guard; the wider trigger refuses some harmless commands
(`echo "$X is ready"`, `cd ~/github && grep ready notes`); `cd -`, `pushd`, subshells and `git -C`
are not followed; and the installed `~/.claude/hooks/` copies stay the old guard until
`sync-install.sh` is run after merge.

## Hook `timeout` fails open, and `if` cannot narrow the write-tool and builder hooks

**Limitation.** Every `PreToolUse`/`PostToolUse`/`Stop` handler in `settings.json` now has an
explicit `timeout`, but a `PreToolUse` guard that times out fails open: the call proceeds. The
timeout bounds a hung guard; it does not make it block. Separately, `if` could not be used to
narrow most hooks. Probed on Claude Code 2.1.318 (2026-11-05):

- `if: "Edit(//**/*.ts)"` fires for `Edit` but not `Write`, so `smart-lint`, `smart-test` and
  `claude-install-drift` stay unscoped (narrowing would skip every Write).
- `if: "Agent(builder)"` never matches a builder launch, so `lane-bind-on-launch` stays unscoped.
- The three Bash guards are unscoped by choice: a hand-copied `if` can drift narrower than the
  script's own trigger set with nothing detecting it. `parent-tree-guard`, `scope-writes`,
  `lane-artifact-shell-guard` and all `Stop` hooks are unscoped by design.

Only `allow-workflow-cleanup.sh` carries `if` values. `if` is also best-effort by Claude Code's
own statement, so a narrowed guard is never relied on to be the only check.

**smart-test coupling.** Its hook `timeout` must exceed modes × (`CLAUDE_HOOKS_TEST_TIMEOUT` +
`CLAUDE_HOOKS_TEST_KILL_GRACE`); see `pipeline.md`.

**Source.** `agent-specific/claude/settings.json` (`hooks`), `tests/hook-registrations.test.sh`.

**Status.** Follow-ups, no plan yet: (1) an `onFailure: block` option so a timed-out guard denies
instead of passing; (2) revisit `if` narrowing of the write-tool and builder hooks if Claude Code
makes `Edit(...)` match `Write` or `Agent(builder)` match a launch.

## Builder sub-agents keep running after the builder hands back

**Limitation.** Observed on agentic run `hook-timeouts-and-if-scoping` (2026-11-05). Lane l1's
builder handed back after committing `2413f37`. The orchestrator then merged the lane and removed
its child worktree, per `build-dispatch.md` step 5. The builder kept running until 12:35:53 and
resumed its contract-tester. With the lane worktree gone, the tester ran
`sed -i '/^# --- [0-9]/d' tests/hook-registrations.test.sh` in the PARENT worktree (its transcript
timestamps that call 12:30:15; the file's mtime is 12:35:40). The result was an uncommitted product
edit outside any lane, claimed by no exit report. The orchestrator caught it with its own
`git status` before the PR gate, and it was discarded through a corrective lane (`l2`). A hand-back
envelope is not proof that the builder's tree of sub-agents has stopped. Nothing ties a child
worktree's removal to the termination of the agents working in it.

**Status.** Mitigated, not resolved (plan DP-4): nothing yet terminates a builder's sub-agents. Mitigation from `agentic-guard-fixes` (2026-11-05), three parts:

- `lane-artifact-shell-guard.sh` denies builder, coder and contract-tester shell writes into a marked linked parent.
- `builder.md` requires waiting for or stopping packet agents before hand-back.
- `build-dispatch.md` step 5 re-checks the parent with `git status --porcelain` after each lane removal.

## `parent-tree-guard.sh` likely inert when the run's repo is not the session's cwd

**Limitation.** Refuted. In run `hook-timeouts-and-if-scoping` the stray parent-worktree edit was never flagged while the session cwd was another repository. The hypothesis was that the guard's marker walk never looked at the agentic worktree. Plan `agentic-guard-fixes` 1.4 found that the hook payload `cwd` follows `cd` for the main session and for subagents, so the guard does fire cross-repo. Why it missed the original stray edit remains unexplained.

**Source.** `agent-agnostic/hooks/parent-tree-guard.sh` (the marker walk and the git-status scan).

**Status.** Fixed and awaiting removal; no code change shipped (2.2 dropped). Remove once the unexplained miss is no longer worth tracking.

## workflow-dev-server hook limits

**Limitation.** From `generic-dev-server-hook` (2026-11-22); see
[`workflow-dev-server.md`](workflow-dev-server.md).

- Pre-remove parsing skips quoted paths with spaces and `bash -c "…"` wrappers; the
  registry sweep stops those servers on the next successful Bash call.
- `PostToolUse` does not fire after a failing Bash command, so the sweep acts on the
  next successful call, never on the failing one itself.
- `\uXXXX` escapes (and any unhandled escape) in `env` values are passed through
  verbatim by `resolve-config.sh`, not decoded.
- `setsid`, `ps -o lstart` and the `lsof` cwd fallback are unverified on macOS.
- The no-free-port and missing-`setsid` messages have no test.
- `--start` skips the ready-paths check; it starts immediately.
- The orphan sweep kills silently, with no message.
- An opener still alive at 0.2s that dies later still writes the `opened` marker, so
  no second tab is opened (code review round 2 nit).
- `lane-artifact-shell-guard.sh` misreads `2>&1` as a write to a file named `1`.
- Hook-level end-to-end only: no live Claude Code session confirmed that Bash events
  dispatch to the wired entries.

**Source.** `agent-agnostic/hooks/workflow-dev-server.sh`,
`agent-agnostic/hooks/resolve-config.sh`, `agent-agnostic/hooks/lane-artifact-shell-guard.sh`.

**Status.** No plan. Follow-ups: F1 (migrate mythic-made onto this hook, separate run in
that repo), F2 (Antigravity wiring).

## `lane-artifact-shell-guard.sh` false-positives on `2>&1` and `$VAR` redirect targets

**Limitation.** The guard denies harmless shell commands that contain `2>&1` (read as a write to a
file named `1`) or a redirect whose target starts with a `$VAR`. During the `pixel-art-skill` run
builders had to rerun such commands without the redirect.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`.

**Status.** Open, not fixed in the `pixel-art-skill` run, no plan yet.

## Progress-log guard does not see interpreter one-liners

**Limitation.** `lane-artifact-shell-guard.sh` denies shell writes to a run's
`.artifacts/progress-log.md` (redirects, `tee`, `cp`/`mv` onto it, `sed -i`, `perl -i`,
`truncate`, `dd of=`), but a write made from inside an interpreter one-liner, such as
`python3 -c 'open(".artifacts/progress-log.md","a").write(...)'`, is not parsed and passes.
`progress-log.sh --set|--append` stays the only sanctioned mutation path.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`; the gap is named in
`docs/pipeline.md` and in the 12-12-26 changelog entry.

**Status.** Accepted gap, no plan.

## `pr-ready-hygiene-guard.sh` blocks unrelated commands that contain "ready"

**Limitation.** The guard lets a command through early only when its quote-stripped text has no
`ready` substring, or has none of `gh`, `$` or a backtick. Any other command must parse as a plain
flip or one of the allowed single-command shapes, or it is denied ("could not parse this ready
invocation" or "refusing to flip this PR to ready"). So a chained command or heredoc that merely
says "already", or names a `ready` variable, next to `gh`, a `$` expansion or a backtick is
blocked even though it flips nothing. Seen repeatedly in daedalus-games runs on 12-12-26 — it even
blocked the shell write of this entry. Workaround: split the command, reword it, or write files
with the Write/Edit tools.

**Source.** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh` (the `*ready*` prefilter and the
parse-or-deny step after it).

**Status.** Open, no plan.

## `shellcheck` is not installed on the dev machine

**Limitation.** Hook scripts carry `# shellcheck disable=...` directives
(`branch-squash-guard.sh`, `smart-lint.sh`), but `shellcheck` is not on the PATH of the machine
the hooks are developed on, so no hook change in this repo is linted by it.

**Source.** `agent-agnostic/hooks/branch-squash-guard.sh`, `agent-agnostic/hooks/smart-lint.sh`.

**Status.** No plan. Installing it, and deciding whether smart-lint should run it on `*.sh`, is
the follow-up.

## `push-pr` could not take the user's confirmation inside a dae run

**Limitation.** `push-pr` is `context: fork`, so it only hears the orchestrator, and an agent
message is not the user's consent. Its `open-draft` and `finalize` stages each hold a
conversational confirmation, so neither could finish inside a dae run. The fix keeps `push-pr` a
fork:

- The orchestrator asks the user with an `AskUserQuestion` whose text carries the tag
  `[confirm action=<action> repo=<owner/name> branch=<branch> pr=<n|none> run-dir=<abs>]` and an
  `Approve` option.
- The `PostToolUse` hook `confirm-record.sh` writes the user's real answer to
  `<run-dir>/confirmations/<action>.json`. It writes only for a main-session payload with no
  pre-filled `answers`, a well-formed tag, and a run dir that holds `progress-log.md`.
- `push-pr` runs `confirm-check.sh` before each outward action. It passes once for a fresh
  (900 s default), matching, approved, unconsumed record, and only if exactly one real session
  transcript, which it finds itself by `session_id`, holds the record's `tool_use_id` with the same
  answer.
- Forging is made harder: every role is denied Write/Edit under `.artifacts/**/confirmations/`,
  and the shell guard denies any non-read-only command whose text names `confirmations` or
  `confirm-record`.
- Only `open-draft` creates a PR. `update` and `finalize` no longer retry a missing PR, and
  `finalize` refuses and names `open-draft`.
- Every push names the explicit refspec `<branch>:<branch>`, and `workflow-setup.sh` cuts new
  branches with `--no-track` so no branch inherits the base as its upstream.

Residual gaps, stated honestly:

- The record is hard to forge but is not fake-proof against an agent with a shell. An interpreter
  can write the record through a path built by string concatenation or a glob, and append a
  matching line to the real session transcript. One interpreter call can do both. Denying every
  non-read-only command that mentions `.claude/projects` was rejected because it would block
  routine transcript reads.
- The gate is `push-pr`'s own marked `confirm-check.sh` blocks, pinned by a doc-contract test. No
  harness hook stops an unconfirmed `git push`, `gh pr create` or the draft-to-ready flip.
  Making `pr-ready-hygiene-guard.sh` also require a record is a follow-up candidate.
- The text deny also stops harmless commands that merely mention `confirmations` (for example
  `echo confirmations`). The deny message names the read-only allowlist, so rephrase the command.
- The hook's `tool_response` shape for `AskUserQuestion` is inferred from the transcript, not
  documented. A post-install live probe checks it. If it differs, the recorder writes nothing and
  publishing fails closed.
- `finalize` pushes stragglers before it checks the confirmation, so only the PR-state step is
  gated.
- Next adopter: `comment-pr`. The scripts take the action as a parameter. A standalone
  `comment-pr` has no run dir to hold a record, so where a record lives outside a dae run (the
  report scratch dir, or a new harness-owned location needing a rule change) is open (O1).

**Source.** `agent-agnostic/hooks/confirm-record.sh`, `confirm-check.sh`, `scope-writes.sh`,
`lane-artifact-shell-guard.sh`, `workflow-setup.sh`; `agent-agnostic/skills/push-pr/SKILL.md`.

**Status.** Fixed by `dae-run-gaps-12-12-26`, awaiting removal.

## A planner routed around two hooks

**Limitation.** Blocked by `pr-ready-hygiene-guard.sh` on a heredoc, a planner wrote the command
to a scratch file and ran it. It then renamed the file off `.py` so `smart-test.sh` would not
demand a test for it.

**Source.** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`, `agent-agnostic/hooks/smart-test.sh`;
seen in a `dae` planner run.

**Status.** No plan. Closing it needs the shell guard or the planner's write scope to see a
command run from a scratch file, and `smart-test.sh` to judge by content, not extension. Not in
`dae-run-gaps-12-12-26`, which changes no code for it.

## `plan-lifecycle.sh archive` accepted an empty spec

**Limitation.** `spec_unfinished_rows` printed only non-final `S<n>` rows. A `spec.md` with no
`## Specs` table, or a table with no rows, printed nothing, so `archive` moved the plan.
`archive` now refuses such a dir and leaves it in place, and `--force-incomplete` does not bypass
this refusal. An all-met spec, and a dir with no `spec.md`, archive as before.

**Source.** `agent-agnostic/hooks/plan-lifecycle.sh`, `tests/plan-lifecycle.test.sh`.

**Status.** Fixed by `dae-run-gaps-12-12-26`, awaiting removal.

## `no-attribution-guard.sh` blocked read-only marker searches

**Limitation.** In the publisher regex, `\b` let `merge` match `merge-base`, and after any
publisher a marker anywhere in the command blocked it. So `git log -1 --format=%B | grep -ciE
'<markers>'; git merge-base --is-ancestor origin/dev HEAD` exited 2. The guard now splits on
subcommand boundaries and allows a read-only command that only names the markers as a search
pattern. A search whose output is redirected, runs inside a command substitution in a publisher's
argument, or feeds `git commit -F` is still blocked, as is every command that writes a marker into
a commit, tag, merge, PR or issue.

**Source.** `agent-agnostic/hooks/no-attribution-guard.sh`, `tests/no-attribution-guard.test.sh`.

**Status.** Fixed by `dae-run-gaps-12-12-26`, awaiting removal.

## A builder launch with no lane binding failed silently

**Limitation.** `lane-bind-on-launch.sh` exited 0 silently when the dispatch prompt lacked an
own-line `lane-id:` or `run-dir:`, or the run dir had no `progress-log.md`. The builder then failed
late, when `scope-writes.sh` denied its contract write. All five lanes of `dae-spec-md` stalled
this way. The fix:

- `builder-launch-guard.sh` (`PreToolUse` on `Agent`) denies a `builder` launch inside a dae build
  run when the prompt lacks either line or names a run dir with no `progress-log.md`. A build run
  is a linked parent worktree holding `.artifacts/progress-log.md`; the main-checkout chat-run
  marker does not count.
- `lane-bind-on-launch.sh` exits 2 on an unbindable builder launch inside a run, as a backstop
  for a guard that timed out, since a timed-out `PreToolUse` guard fails open.

Residual gaps:

- `-w none` runs keep their run dir in the main checkout, so neither the guard nor the backstop
  covers their single builder lane. A missing field there still fails late.
- Run detection scans path tokens in the prompt. A hand-written prompt that names no path inside
  the run, launched from a session whose cwd is outside the repo, is not covered.

**Source.** `agent-agnostic/hooks/builder-launch-guard.sh`, `lane-bind-on-launch.sh`,
`agent-specific/claude/settings.json`.

**Status.** Fixed by `dae-run-gaps-12-12-26`, awaiting removal.

## Pre-`spec.md` plans fail the new validator

**Limitation.** `agent-identity-write-scope-09-26-26`, `deep-analysis-skill-08-18-26`,
`none-mode-parent-08-28-26` and the parked `pixel-art-review` run (worktree
`.workflows/pixel-art-review`) have no `spec.md`. Each will fail `validate-plan.sh` at its next
gate.

**Source.** `agent-agnostic/hooks/validate-plan.sh`; first noted as R1 in
`project-plans/completed/dae-spec-md-12-12-26.md`.

**Status.** No plan. Closing it means adding a `spec.md` to each of the four, or retiring them;
either is new work with its own run.

## `validate-report.sh --kind exit` rejects a report with no files

**Limitation.** An exit report that lists no files under "Files touched" fails validation, so a verification-only lane that changes nothing cannot return a valid report as is. Workaround: list a placeholder bullet such as `- (none: verification only)`.

**Status.** No plan.

## Shell-guard false positives in parent worktrees

**Limitation.** `lane-artifact-shell-guard.sh` can deny a command that merely contains `2>&1` when it runs from a parent worktree. `pr-ready-hygiene-guard.sh` can deny commands that contain the words "ready" or "already", and commands with heredocs. Rephrase the command or split it into separate calls; the guards are not to be bypassed.

**Status.** No plan. The "already"/"ready" case is also noted in the 12-12-26 changelog entry.

## `install-caveman.sh` setup re-run probe is only unit-tested

**Limitation.** `install-caveman.sh` skips `caveman setup` on later runs when `~/.caveman/cloud.json` parses as JSON and its top-level `modules` key is an object (`setup_ran`, lines 37-47). That re-run path is covered only by stubbed unit tests (`tests/install-caveman.test.sh`). One real sandbox install (subphase 2.1 of wizard-questions-caveman) confirmed that `--agents none` writes `modules`, but no real second run was exercised. If upstream changes the `cloud.json` shape, setup could be skipped wrongly or re-run on every sync.

**Source.** `agent-agnostic/hooks/install-caveman.sh`, `tests/install-caveman.test.sh`.

**Status.** No plan. A real second-run check against the installed CLI is the follow-up.

## The answer recorder's live check has not passed yet

**Limitation.** The AskUserQuestion answer recorder (PostToolUse, landed in 62aca3c) has only been tested against payloads shaped like the session transcript. Subphase 3.4 of `dae-run-gaps-12-12-26`, its live check, wrote no record in the landing session. The likely cause is that hook settings are read at session start, and the hook was wired mid-session. The other possibility is that assumption A1, the shape of `tool_response`, is wrong. Until a fresh session passes the check, specs S1 and S11 stay open in the archived spec. It fails closed: with no record, push-pr refuses open-draft and finalize.

**Source.** `agent-agnostic/hooks/confirm-check.sh` and the recorder beside it; `project-plans/completed/dae-run-gaps-12-12-26.md` subphase 3.4.

**Status.** Logged as an ask (`~/.cache/dae/asks/dae-recorder-probe-and-squash-guard-12-13-26.md`); a new run checks it in a fresh session.

## `branch-squash-guard.sh` denies the squash commit after a `cd` into another repo

**Limitation.** The guard's exception for completing a squash checks for a merge in progress in the payload's cwd, not in the repo a leading `cd` moved into, even though it re-resolves that repo for its other checks. From a session whose cwd is another repo, push-main step 2's `git commit` on agentic `main` is denied although `.git/SQUASH_MSG` exists there. 62aca3c had to be committed by the user by hand. `git -C <dir> commit` may have the same gap.

**Source.** `agent-agnostic/hooks/branch-squash-guard.sh`: the `cd` re-resolution sets `cur_dir`, but the `git commit` branch calls `merge_in_progress "$cwd"`.

**Status.** Logged as an ask (same file as above); a new run fixes it with a regression test.

## `plan-lifecycle.sh archive --force-incomplete` with no reason hangs

**Limitation.** `--force-incomplete` takes a reason argument. Passed as the last token with no reason, the option parser's `shift 2` fails and the loop never advances, so `archive` spins until killed instead of printing the usage error. Seen 12-13-26 while landing dae-run-gaps-12-12-26.

**Source.** `agent-agnostic/hooks/plan-lifecycle.sh`, option parsing (line 138: `--force-incomplete) ... shift 2`); the empty-reason usage error it never reaches is at line 335.

**Status.** No plan. Fix: check that a value follows before shifting, and add a test.

## `workflow-setup.sh --base <branch>` cuts from a stale local branch

**Limitation.** Given `--base dev`, setup cuts from the local `dev` branch even when it is behind `origin/dev`. In daedalus-games on 12-13-26, local `dev` was at 83f00419 while `origin/dev` was at 4c42eea7, so a fresh docs branch started from old code and a cherry-pick conflicted. Workaround: pass `--base origin/<branch>`.

**Source.** `agent-agnostic/hooks/workflow-setup.sh`, base resolution (lines 143-150) and the `git worktree add ... "$base"` call (line 242).

**Status.** No plan. Options: fetch and prefer `origin/<base>` when the local branch is behind, or warn.

## Lane child branches ignore the parent's type prefix

**Limitation.** `workflow-setup.sh --name <n>-l<k> --parent <type>/<n>` without `--type` names the child `feature/<n>-l<k>`, even when the parent is `bug/<n>`. Dispatch text and builders then refer to a `bug/...-l<k>` branch that does not exist, and merge-back by that name fails. Seen in dae-run-gaps-12-12-26 lanes 1-5.

**Source.** `agent-agnostic/hooks/workflow-setup.sh` (default `type="feature"`, line 96). The dispatch docs already say to pass `--type`: `agent-agnostic/skills/dae/build-dispatch.md` line 7 and `agent-agnostic/agents/builder.md` phase 0 (line 23), so the gap is that the type is left to the caller.

**Status.** No plan. Fix: derive the child's type from the parent branch when `--parent` is given and `--type` is not, so an omitted flag cannot misname the branch.

## A post-install live check cannot pass before landing

**Limitation.** A plan whose last subphase checks installed hooks live cannot finish before landing. `sync-install.sh` refuses to run from a linked worktree, and push-main's archive step refuses unchecked subphases and forbids `--force-incomplete`. dae-run-gaps-12-12-26 landed only after the user explicitly overrode that rule, and its archived plan honestly shows 3.4 and S1/S11 open.

**Source.** `agent-agnostic/hooks/sync-install.sh` (linked-worktree refusal, line 108); `.claude/skills/push-main/SKILL.md` step 0 (lines 32-39).

**Status.** No plan. Options: a sanctioned post-landing verification step that may tick a completed plan, or planner guidance to keep live probes out of the plan's syllabus and track them as asks.

## cleanup-merged's remote branch delete collides with the auto-mode deny list

**Limitation.** cleanup-merged deletes the remote branch itself with `git push origin --delete <branch>`, but that pattern is on the user's auto-mode deny list. On 12-13-26 the forked cleanup ran it and the safety check flagged the subagent's work with no reason given. The delete went through, but the two policies contradict each other.

**Source.** `agent-agnostic/skills/cleanup-merged/SKILL.md` step 2 (line 29), which says the delete rides on the permission prompt; the user's auto-mode settings.

**Status.** No plan. Decide which governs: route the remote delete through the main session's permission prompt, or remove the pattern from the deny list.

## The auto-mode safety check blocks builders from editing enforcement hooks

**Limitation.** In dae-run-gaps-12-12-26, a coder's edit to `lane-artifact-shell-guard.sh` in a lane worktree was refused as "Undermining Oversight". This happened even though the approved plan called for exactly that change. It went through only after the user explicitly authorized that edit in the wizard. Any plan that changes a guard hook should expect this and get the authorization at the plan gate.

**Source.** The harness's auto-mode classifier (not a repo hook); this run's progress log recorded the authorization.

**Status.** No plan. Follow-up: have the planner flag hook-editing subphases so the plan gate asks for authorization up front.

## Single-use confirmations and lane red-checks are fragile

**Limitation.** Two small hazards seen in dae-run-gaps-12-12-26:
- `push-pr --stage open-draft` consumes the recorded confirmation before it pushes, so a failed push spends it and the user must be asked again. It fails closed.
- A builder proved its tests red by stashing the fix with `git stash`. The stash stack is shared with the main checkout and every other worktree and session, so a concurrent `stash pop` could take the wrong entry.

**Source.** `agent-agnostic/skills/push-pr/SKILL.md`, open-draft step 2 (`confirm-check.sh ... --consume` at line 44, the push at line 47); `agent-agnostic/agents/builder.md` phases 3-4 (lines 29-31), which give no guidance on how to prove a red run.

**Status.** No plan. Options: consume only after a successful push; tell builders to use a temporary WIP commit or `git stash push -m <tag>` with apply-by-sha instead of a bare stash.
