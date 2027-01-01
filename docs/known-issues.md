# Known issues

This page is the docs root's home for known gaps in current behavior and for work that is parked
on purpose. An entry here is **not** a bug report and **not** a backlog: it records a limitation
someone will actually hit, states whether anything is planned about it, and points at where that
plan lives. A parked proposal listed here is deliberately parked, not stale — it is not to be
deleted as cleanup.

Each entry follows the same shape: the limitation, where it's visible in the source, and its
status (parked with a pointer / no plan / fixed and awaiting removal).

## `art-approval-guard.sh`: known gaps

**Limitation.** The guard checks image files that a git commit, push, `gh pr create` or `gh pr ready` carries. It does not see:
- An image under another extension, or an image embedded in another file (a base64 data URI, a zip, a font).
- An upload through the GitHub API or an MCP tool, which skips git.
- A push run inside a script. It is caught later, at PR creation or the ready flip.
- A git alias.
- A git command held in a variable, or run from inside a python one-liner, is not seen at commit time. The later push or PR check still catches the image.
- An agent that rewrites the `origin/<base>` refs or the `CLAUDE_BASE_BRANCH` setting, or builds the approval store path in pieces.
- A commit inside a process substitution. `<(` and `>(` swallow the first word inside, so `cat <(git commit -m x art/b.png)` is not judged as a commit. Found by reading the code in code review round 3 of `art-guard-miss-12-26-26`; not run, and older than that change.

Fixed 12-27-26 (plan `art-guard-miss-12-26-26`): the guard read the fd number of a redirect (the `2` in `2>&1`) as a commit path. A real commit of 1,336 unapproved PNGs ended in `2>&1` and passed with no guard output (commit 16e7d36e7 in another repo). The hole is older than the list-form change. Now a number is stripped only when it is unquoted, starts a word and touches `<` or `>` directly. A commit whose named paths match no staged file is judged against the whole staged set. A separator glued to a redirect (`true;2>&1 git commit ...`, `&&`, `|`, `;>out`) is split, so the commit after it is judged; this was a second old gap that the new tests exposed. A `gh pr` ready flip with a PR number before a redirect is judged as that PR. `tests/art-approval-guard.test.sh` went from 172 to 269 cases; the previous guard fails 26 of them. The expected verdicts for the new shell forms were worked out by reading the shell rules, not run against bash.

More gaps are in the design:
- A list approval covers images the user did not each see, by the user's choice: the picture shows each base sprite once (plus one sprite in all its variants), not every image.
- The list question's tag still carries the list's path, and the pin is only the list's checksum. An agent can still put extra files on the list before asking; that is the same trust as `files=`.
- Guard-written lists and pictures under `~/.cache/art-approval-lists/` are never cleaned up.
- The temporary picture page embeds every sheet, so a non-variant list of about 20,000 images may be too big to publish; not reproduced (saved as an unfinished item).
- The art tests that name the store or the recorder cannot be run with a plain `bash`: the live guard refuses them. Run them with the sealed runner (`tests/run-isolated.sh --sha256 <hash> <abs path>`, see `conventions.md`). That is why the recorder's list tests are in `tests/art-list-approval.test.sh`, not in a file named after the recorder.
- The approval hashes the file at the moment the user answers, so the file can change between showing it and the answer.
- An image added and later removed stays in branch history, because only the net diff is checked.
- Git calls can be slow on very large repos: the full-history listing runs whenever an image is in the diff.

Decision of 12-16-26: a script or merge followed by a push in one command stays refused, even in a repo with no images. Claude runs them as two commands. The user's own terminal is not affected.

**Source.** `agent-specific/claude/hooks/art-approval-guard.sh`, `agent-specific/claude/hooks/art-approval-record.sh`. Behaviour is described in `pipeline.md` and [`agent-agnostic/hooks/README.md`](agent-agnostic/hooks/README.md).

**Status.** No plan. The hooks are unwired on Antigravity (see `antigravity-known-items.md`).

## Base-sync docs conflict exception: what it still lets through

**Limitation.** Since `base-sync-docs-conflicts-12-16-26`, a lane may write a docs file git lists as in conflict while a merge of the run's real base is running (see [`pipeline.md`](pipeline.md)). The checks around it have these gaps:

- **Forged git state opens any docs file (new).** A clean `git merge --no-commit origin/<base>` gives a real `MERGE_HEAD` whenever lane and base have diverged. `git update-index --index-info` can then add a conflict entry for any docs file, and both guards accept it. The Write tool can also reach the lane's git folder (`MERGE_HEAD`, `AUTO_MERGE`). It gives no new power: one shell command that writes and commits a docs file already passes both guards today. `verify-scope.sh` (`UNREPORTED:`) and the review gates catch it.
- **A shell write by another role is not flagged (new).** During the merge, a shell command from any role at the lane root can change the one conflict file, and `parent-tree-guard.sh` will not flag it. `scope-writes.sh` still refuses the Edit and Write tools to every role except `builder` and `coder`.
- **An incoming file put back to the lane's old content shows no git status (already there).** `parent-tree-guard.sh` cannot see it. The PR diff review is what shows it.
- **A link under docs pointing at a product file is not flagged in a lane (already there).** `parent-tree-guard.sh` judges a staged link by its target.
- **An escaped-looking name can pass (new, very narrow).** If the repo already holds a docs file whose real name looks like git's escaped form, a new staged file with the matching special character can pass during a base merge.
- **A quoted name is still flagged (safe side, new).** An incoming file with a tab, quote or backslash in its name is still flagged during the merge. The lane reports it; the `documenter` or the user handles it.
- **A file name containing ` -> ` is misread (already there).** `parent-tree-guard.sh` reads it as a rename.

**Source.** `agent-agnostic/hooks/dae-run-detect.sh`, `scope-writes.sh`, `parent-tree-guard.sh`; `project-plans/base-sync-docs-conflicts-12-16-26/code-review.md`.

**Status.** No plan. At the plan gate the user was told about, and authorized, only the first two gaps (forged git state, and a shell write by another role). The other five came from later tests and the two `review-code` rounds; none was blocking.

## Two pre-plan files with no builder exit report on `art-approval-guard`: `719a013`

**Limitation.** `agent-agnostic/skills/pixel-art/SKILL.md` and `tests/pixel-art-skill.test.sh` have no exit-report claim, so `verify-run-scope.sh` flags them on this branch. Both come from commit `719a013`, written before any builder lane existed in this run. They were read in the PR review stage: they point the skill at the `no-unrequested-art` rule and update its header test. No claim is manufactured, for the reason the entry below gives. After the squash merge this has no effect.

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

**Status.** Resolved (agentic run `agentic-guard-fixes`, 2026-11-05). Ledger `src` lines are role-tagged and inherited under `plans_root`, so a pure move keeps its approval while a fresh-hash orchestrator write is still denied. A credit-only `PostToolUse` Write-family mode keyed on `agent_type` (`planner`, `documenter`) credits those agents' own writes, including the documenter's docs-root edits. Since `backlog-triage-12-14-26` the `dae-role` marker and the `push-main` skill named above no longer exist: the role comes from the harness `agent_type`, and every plan move uses `plan-lifecycle.sh --commit`.

## `parent-tree-guard.sh`: a denied change stayed denied after it was undone (fixed), and what is left

**Limitation (fixed).** A `deny` in the plans-ledger stuck to the content hash even after the denied file went back to its committed state. In daedalus-games PR 105, push-pr's `mark-spec.sh status ... S6 met` was denied (correct: it is judged as the orchestrator). The edit was reverted. The documenter then made the same edit, got the same bytes, and was denied again. A caller then ran `plan-lifecycle.sh archive <dir> --force-incomplete --commit`; `--commit` was taken as the reason, nothing was committed, and the moved plan was denied too, so `push-pr --stage finalize` could not archive the plan. Three causes: a spec row only the PR gate can prove was left `open` at Record (process gap), the sticky deny, and the swallowed flag.

**Fix.** `plan-lifecycle.sh` refuses a flag value that starts with `--`. `parent-tree-guard.sh` writes a `clear <path>` ledger line when a denied path equals its state at HEAD (file gone where HEAD has none, or the same bytes as HEAD), and `ledger_verdict` reads only the lines after the last `clear` for that path. Hiding a file from git (`assume-unchanged`, `skip-worktree`) does not clear a deny. A deny whose bytes stay in the tree still denies under every role. The orchestrator and unknown agent types are still denied `plan.md` and `spec.md`. The dae Ship steps and `document-local` now send the `documenter` again after the PR gate passes, to set a row only the PR gate can prove (see `pipeline.md`).

**Still open.**
- `path_equals_head` compares content, not file type or mode: a symlink whose link text equals the committed bytes, or a mode-only change, counts as back at HEAD.
- The plans-ledger file itself is not protected by name, so a forged `clear` line is possible. A forged `ok` line already was.
- The post-gate `documenter` commit lands after the PR gate and is not re-reviewed.
- A refused change that the orchestrator later commits becomes the accepted baseline, as before.
- `clear_resolved_denies` still takes a status argument it no longer reads, and no case asserts a `clear` for the source side of a denied rename.

**Source.** `agent-agnostic/hooks/parent-tree-guard.sh`, `agent-agnostic/hooks/plan-lifecycle.sh`; `project-plans/finalize-guard-block-12-27-26/code-review.md` (rounds 1 and 2).

**Status.** Fixed in `finalize-guard-block-12-27-26`; the items above have no plan. After merge and install sync, the next guard run in the stuck game worktree clears its old deny.

## `parent-tree-guard.sh`: the named-worktree scan has three gaps

**Limitation.** A Bash call that names a run parent worktree outside its cwd root makes
`parent-tree-guard.sh` scan that worktree (credit-only for `planner` and `documenter`). Three cases
are not covered:

- A path built at run time, for example `D=$(git rev-parse --show-toplevel)`, is not seen as naming
  a worktree. Only the literal absolute, `~/` and `$HOME/` forms count.
- A worktree in a repo other than the cwd's is not listed, so it is not scanned.
- A planner whose cwd sits in an unrelated run's parent worktree still has that run judged under
  the planner role. This predates the change.

Unverified until the post-landing check: a subagent's `PostToolUse` Bash payload must carry
`tool_input.command` and its own `cwd`. If it does not, the scan does nothing and the old false
positive returns.

**Source.** `agent-agnostic/hooks/parent-tree-guard.sh` (`scan_named_parents`, `names_path`).

**Status.** Open. Lane notes plan `lane-notes-and-guard-fp-12-14-26`.

## `parent-tree-guard.sh`: a file it had accepted was later denied

**Limitation.** On 01-01-27 the guard accepted the documenter's moved `docs/agent-agnostic/hooks/README.md` (`ok` and `src` lines in the plans-ledger), and later wrote `deny` for the same path and content hash. A `deny` wins over an `ok`, so it then fired after most Bash calls of every agent and at the main session's stop, until the file was committed through the record stage. The cause is not known. The code shows that the scan writing the `deny` did not get the earlier `ok` from its lookup, and judged the file under a role other than `documenter`. The new link at the old path has a `link:` hash of its own, so it did not produce that `deny`. Way out: commit through the record stage, as the guard's message says.

**Source.** `agent-agnostic/hooks/parent-tree-guard.sh` (`ledger_verdict`, `scan_root`); `rule-file-lock-12-30-26`.

**Status.** No plan.

## `check-diff-hygiene.sh`: reworded comments count as new comments

**Limitation.** The comment checks (banner and density) count every `+` line in the diff. git shows
an edited line as a `-`/`+` pair, so a comment that already existed and had one word changed counts
as newly added commentary. On mythic-made PR #117 (2026-10-22), `signup-section.svelte.test.ts` was
reported as "7/13 added lines are comments", but 4 of the 7 were existing comments where only a
component name changed. That instance stayed under the threshold and did not block, but a rename
that rewords a few existing comment lines can trip `COMMENT DENSITY` or `COMMENT BANNER` and block
`gh pr ready` through `pr-ready-hygiene-guard.sh`, on code that added no commentary at all.

**Source.** `agent-agnostic/hooks/check-diff-hygiene.sh` (the added-line collector and the banner/density counts).

**Status.** Resolved (agentic run `agentic-guard-fixes`, 2026-11-05). Within a hunk, reworded comment lines are paired with the removed ones and only unpaired added comment lines count. A pure reword passes; a new banner in one hunk still fails. An unchanged (context) line inside a hunk also ends a comment run, so one-line comments separated by unchanged code are not counted as one banner (plan `hygiene-banner-context-lines-12-17-26`); context lines add nothing to the density count.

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
a later one is invisible to a per-call guard; the trigger formerly refused harmless commands
(`echo "$X is ready"`, `cd ~/github && grep ready notes`), but since `backlog-triage-12-14-26` it is
a token sequence (`gh`, `pr`, then the flip word), so those pass; `cd -`, `pushd`, subshells and `git -C`
are not followed; and the installed `~/.claude/hooks/` copies stay the old guard until
`sync-install.sh` is run after merge.


## Hook `timeout` fails open, and `if` cannot narrow the write-tool and builder hooks

**Limitation.** Every `PreToolUse`/`PostToolUse`/`Stop` handler in `settings.json` has an
explicit `timeout`, but a `PreToolUse` guard that times out fails open: the call proceeds. The
timeout bounds a hung guard; it does not make it block. Separately, `if` could not be used to
narrow most hooks. Probed on Claude Code 2.1.318 (2026-11-05):

- `if: "Edit(//**/*.ts)"` fires for `Edit` but not `Write`, so `smart-lint` and `smart-test` stay
  unscoped (narrowing would skip every Write).
- `if: "Agent(builder)"` never matches a builder launch, so `lane-bind-on-launch` stays unscoped.
- The three Bash guards are unscoped by choice: a hand-copied `if` can drift narrower than the
  script's own trigger set with nothing detecting it. `parent-tree-guard`, `scope-writes`,
  `lane-artifact-shell-guard` and all `Stop` hooks are unscoped by design.

No hook carries an `if` value. `if` is also best-effort by Claude Code's own statement, so a
narrowed guard would never be relied on to be the only check.

**smart-test coupling.** Its hook `timeout` must exceed modes × (`CLAUDE_HOOKS_TEST_TIMEOUT` +
`CLAUDE_HOOKS_TEST_KILL_GRACE`); see `pipeline.md`.

**Source.** `agent-specific/claude/settings.json` (`hooks`), `tests/hook-registrations.test.sh`.

**Status.** Workaround shipped by `backlog-triage-12-14-26`: every `PreToolUse` guard runs through
`guard-run.sh`, and `guard-audit.sh` reports a guard that began and never finished (see
`pipeline.md`). It detects a timed-out guard after the fact; it does not make the guard block.
That the real payload carries `tool_use_id` is confirmed only by the post-landing check below.
Still open, no plan: (1) an `onFailure: block` option so a timed-out guard denies instead of
passing; (2) revisit `if` narrowing of the write-tool and builder hooks if Claude Code makes
`Edit(...)` match `Write` or `Agent(builder)` match a launch.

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

**Status.** Mitigated, not resolved. Mitigations, from `agentic-guard-fixes` (2026-11-05) and
`backlog-triage-12-14-26`:

- `lane-artifact-shell-guard.sh` denies builder, coder and contract-tester shell writes into a marked linked parent.
- `builder.md` requires waiting for or stopping packet agents before hand-back and listing any still-running packet agent ids in the exit report.
- `build-dispatch.md` step 5 stops the lane's builder with TaskStop, then removes the worktree, then re-checks the parent with `git status --porcelain`.
- `scope-writes.sh` denies a Write-family call by a `builder`, `coder` or `contract-tester` whose target is not inside a lane worktree, except the bound builder's own contract and exit report.

Open: whether TaskStop on a builder also stops its running packet agents is unobserved (post-landing
check). The Write backstop does not cover shell writes outside a marked linked parent.

## `resolve-config.sh` unicode-escape decoding is tested with mawk only

**Limitation.** `resolve-config.sh` decodes `\uXXXX` escapes with `awk`, verified under mawk only
(gawk is not installed on the dev machine).

**Source.** `agent-agnostic/hooks/resolve-config.sh`.

**Status.** No plan.

## Follow-up idea: a generic absence check for `hooks.json`

**Limitation.** `tests/agy-hook-adapter.test.sh` proves the removed dev-server hook is gone with a
split-literal absence check. Code review of `remove-dev-server-hook` (non-blocking) suggested
replacing it with a check that every `hooks.json` command names an existing script, which would
catch any dangling wiring, not just this one. Not taken in that run.

**Source.** `tests/agy-hook-adapter.test.sh`, `agent-specific/antigravity/hooks.json`.

**Status.** Idea only; no plan.

## `shellcheck` is not installed on the dev machine

**Limitation.** `smart-lint.sh` now runs `shellcheck` on a written `*.sh` file at severity
`CLAUDE_HOOKS_SHELLCHECK_SEVERITY` (default `error`), but `shellcheck` is not on the PATH of the
machine the hooks are developed on. The hook prints an install hint and passes, so no hook change
is linted by it, and the run's final `shellcheck -S error agent-agnostic/hooks/*.sh` sweep could
not run. The check is wired into the per-file hook mode only, not the repo-wide sweep.

**Source.** `agent-agnostic/hooks/smart-lint.sh`, `agent-agnostic/hooks/branch-squash-guard.sh`.

**Status.** User step: `sudo apt install shellcheck`, then run the sweep once and fix or list its findings.

## The answer recorder and the `push-pr` confirmation: live probe pending

**Limitation.** `push-pr` is `context: fork`, so it only hears the orchestrator, and an agent
message is not the user's consent. Its `open-draft` and `finalize` stages are gated by a recorded
answer to a tagged `AskUserQuestion` (`confirm-record.sh`, `confirm-check.sh`; mechanism and
residual gaps in `pipeline.md`). The installed recorder wrote no record in the landing session of
`dae-run-gaps-12-12-26`, nor in `backlog-triage-12-14-26`: `push-pr open-draft` could not run in
that run, which continued local-only.

**Fix shipped, not yet proven live.** The real answer is stored as `toolUseResult`, a dict
`{questions, answers}` whose `answers` are keyed by the full question text, while the model's own
`tool_use` input carries only `questions`. `confirm-record.sh` now reads that real shape and
`confirm-check.sh` rejects a record whose original `tool_use` input already carried `answers`.
It is verified against that payload shape in tests (`confirm-check.test.sh` 108/0,
`push-pr-confirmation.test.sh` 37/0, `push-pr-gate-refusal.test.sh` 18/0), but the installed
hooks stay the old ones until `sync-install.sh` runs after merge.

**Source.** `agent-specific/claude/hooks/confirm-record.sh`, `confirm-check.sh`;
`agent-agnostic/skills/push-pr/SKILL.md`; `project-plans/completed/dae-run-gaps-12-12-26.md`
subphase 3.4.

**Status.** Pending the post-landing probe (a fresh session after sync) listed in
`backlog-triage-12-14-26`'s `## Post-landing checks`. The daedalus-games session that reported the
same bug is to be told once the fix is installed. Until it passes, spec S4 of that plan stays open
and `push-pr` fails closed when no record exists.

## A full `/dae` build on Antigravity has never been run

**Limitation.** The live check that would run `/dae feature` end to end on Antigravity (plan, plan gate, draft PR, build, merge back, reviews, `push-pr` finalize) was dropped on 12-16-26 (plan `antigravity-port-fixes-12-15-26`, subphase 7.3). The one session started was closed 24 seconds after it got the prompt, before the agent did anything. Faults that only a whole run shows, such as in the push approvals, merge back or finalize, will first appear in real use.

**What was shown live.** In short checks (subphase 7.2, agy 1.5.32, a throwaway home): rules and skills load with no "Invalid rule trigger" and no skill parse failure; a question that only a global rule answers is answered; a registered worker is denied a shell write to the parent worktree and can write its own lane; a `review-plan` run is a conversation other than the orchestrator's, and its report passes `validate-report.sh`.

**Source.** `project-plans/antigravity-port-fixes-12-15-26/plan.md`, subphases 7.2 and 7.3.

**Status.** No plan. The first real Antigravity build is the test.

## On Antigravity, `review-plan`'s `validate-plan.sh` asks before it runs

**Limitation.** In a live session, the reviewer ran `review-plan`'s own `validate-plan.sh` with `BypassSandbox: true`. That script is in the skills folder and is not one of the 18 named helpers `agy-permissions.sh` allows, so a normal live session asks first.

**Source.** `agent-specific/antigravity/hooks/agy-permissions.sh` (`HELPERS`).

**Status.** No plan. It prompts, it does not block.

## Antigravity gaps: a worker can register itself, and the parallel script never registers its agents

**Limitation.** (C7) A worker can run `agy-agent-register.sh` itself, so nothing stops it from claiming a role. (C9) The `agy-parallel-waves` scripts (`committee_wave.py`, `builder_packet_wave.py`) start agents without registering them, so a hook sees them as unregistered.

**Source.** `agent-specific/antigravity/hooks/agy-agent-register.sh`; `agent-specific/antigravity/skills/agy-parallel-waves/`.

**Status.** No plan.

## Shared files still name `~/.claude` folders

**Limitation.** Neutral wording replaced tool names, but shared rules, skills and agents still write install paths as `~/.claude/...`. This is on purpose: every command on Claude's permission list stays as listed. `antigravity-runtime.md` translates the paths for Antigravity. An agent that skips that rule will use a path that does not exist there.

**Source.** `agent-specific/antigravity/rules/antigravity-runtime.md`; the shared files under `agent-agnostic/`.

**Status.** Decided in plan `antigravity-port-fixes-12-15-26` (decision D4). No plan to change it.

## `agy-fork-guard.sh` does not catch every way to read a fork skill

**Limitation.** The guard denies the main session reading an installed `SKILL.md` marked `context: fork`. It does not catch a shell path built from a variable or a wildcard, or a script that opens the file. The written rule in `antigravity-runtime.md` covers those.

**Source.** `agent-specific/antigravity/hooks/agy-fork-guard.sh`.

**Status.** No plan.

## `branch-squash-guard.sh` does not see every push

**Limitation.** It denies a force push and a push to the base, `main` or `dev` in every form listed in `tests/lib/git-push-forms.tsv`. It does not catch a push run through `xargs`, held in a variable (`$CMD`, `"$g" push`), or hidden in a git or shell alias, a shell function or a script file. A command nested deeper than 8 levels gets only the flat text check. A top-level unbalanced quote falls back to the old text split. A write into a directory that does not exist yet stays "no opinion".

**Source.** `agent-agnostic/hooks/branch-squash-guard.sh`; `tests/lib/git-push-forms.tsv`.

**Status.** No plan.

## `agy-permissions.sh` does not see every push

**Limitation.** It asks before any `git push` it can read. It does not see a push made through `awk`'s `system()`, through another interpreter, or through a git alias set outside the command.

**Source.** `agent-specific/antigravity/hooks/agy-permissions.sh`.

**Status.** No plan.

## `lane-artifact-shell-guard.sh` does not look inside some commands

**Limitation.** The guard reads the text of a command. It does not look inside a `bwrap` command, a `for` loop, a script run by its path, a script started by another script, or relative paths after `cd ~/...` or a `cd` to a variable. Other `bwrap` commands are exactly as unchecked as before the change.

Its older code can fail in two ways that let a command through. An unexpected error lets the command through, for example a broken-Unicode path after `~`. Its older heredoc search gets slow fast: the review measured 4.4 seconds for 96 KB of repeated heredoc openers. By that trend, about 300 KB would pass the hook's 30-second limit and be let through. For a lane agent, slow git calls could together pass the 30-second limit. That would let through only the one allowed `git mv`, in the run's parent worktree.

A command over 100,000 characters that names the recorder is refused even when it is read-only.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`.

**Status.** No plan. The change kept the guard's earlier refusals and added only the one exact move.

## `tests/run-isolated.sh`: limits of the sealed runner

**Limitation.** The runner stops a test from changing things, using the network or forging an approval. It is not a vault for secrets: a test can still read its own checkout (untracked and ignored files too), the git history and `config` of the shared `.git`, the names and paths of other worktrees, the Python install and Go, `/usr` and `/etc`, and the machine name, user accounts, kernel start options and hardware details.

Gaps:
- A `BASH_ENV` set by the caller runs outside the box, before the runner starts.
- The file could be swapped after the hash check. The hash is a convention, not a lock, and it does not protect the guard.
- Its search for sockets and pipes skips folders it cannot read. A checkout holding a folder with mode 000 is refused. `/usr` and `/etc` only print a `run-isolated: note:` line. Devices or pipes planted in `/usr` or `/etc` cannot be tested for.
- `python3` and `go` come from `PATH`, outside the box.
- A test may make nested user namespaces. No way out through them was found.
- Kernel faults and any other open-ended kernel path are not covered.

**Source.** `tests/run-isolated.sh`, `tests/run-isolated.test.sh`.

**Status.** Approved by the user on 12-16-26 at SHA-256 `f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae`. Any change to the runner needs a new approval.

## `sync-install.sh` run from an old copy in full mode leaves orphans

**Limitation.** A range sync run from an old installed copy, repeated once, comes out clean. The same old copy run with no range does not: even after a repeat it leaves `agy-hook-adapter.sh` and `agy-permissions.sh` in the Claude install and the moved Claude-only hooks in the Antigravity one, and `--check` names them. Remove them by hand, with the user's yes. Separately, a range sync also restores any source file missing from the install, so a file removed by hand returns.

**Source.** `agent-agnostic/hooks/sync-install.sh`; the rehearsal in the progress log of `antigravity-port-fixes-12-15-26`, subphase 7.1.

**Status.** Written into that plan's Post-landing checks.

## The two-row status line reached Claude Code too

**Limitation.** Commit `78313fa` (in PR #9, before the fixes plan) changed `statusline.py` to draw two rows for Claude Code as well as Antigravity, and changed the Claude expectations in `tests/statusline.test.sh`. The fixes plan did not mention it. `docs/statusline.md` already describes two rows.

**Source.** `agent-agnostic/hooks/statusline.py`.

**Status.** Reported to the user. No plan to revert.

## `branch-squash-guard.sh` denies the squash commit after a `cd` into another repo

**Limitation.** Fixed in plan `antigravity-port-fixes-12-15-26` (subphase 2.1): the "finishing a merge" exception now looks in the command's real folder. This entry stays until the fix is installed and checked.

**Source.** `agent-agnostic/hooks/branch-squash-guard.sh`.

**Status.** Fixed in source, awaiting the sync after PR #16 merges.

## `lane-artifact-shell-guard.sh` still denies some unrelated `$VAR` redirects

**Limitation.** `backlog-triage-12-14-26` fixed `2>&1`, `>&2`, `1>&2` and an unrelated
`$TMP/lanes/x` target. A redirect whose `$VAR` path ends in `progress-log.md`, `contracts/l<n>.md`
or `reports/l<n>-exit.md`, with no `.artifacts/` in the path, is still denied even when the
variable points somewhere harmless. Plan subphase 4.1 asked to require `.artifacts/` there too,
but the existing cases 10a-10i, 11c, 11i and 16b-16l require those denies, so they were left.
Spec S13's allow clause is therefore only partly met.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (`VAR_TARGET`, `VAR_PLOG`).

**Status.** Decided 12-14-26 at the code gate: "Keep as is". Workaround: write the file with the Write tool, or split the command.

## `lane-artifact-shell-guard.sh` reads `sed -i 'N,Md'` ranges as paths

**Limitation.** A `sed -i` address range such as `sed -i '12,40d' file` is read as a path operand, so the command can be denied or misjudged.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`.

**Status.** No plan.

## `pr-ready-hygiene-guard.sh` still blocks `gh -R <repo> pr ready`

**Limitation.** The flip written with `-R <repo>` or `--repo <repo>` (before or after `pr`) is blocked as an unresolvable invocation, even on a clean diff, and the block's own hint recommends that form. The guard behaves the same on `main`, so this is not a regression of `backlog-triage-12-14-26`, but the lane that rewrote the prefilter removed the case-28 clean-diff assertions for these forms, so no test covers a passing `-R` flip.

**Source.** `agent-agnostic/hooks/pr-ready-hygiene-guard.sh`, `tests/pr-ready-hygiene-guard.test.sh` case 28.

**Status.** No plan. The prefilter itself is fixed: "already", "ready" in a heredoc and `grep ready` no longer trigger parsing.

## The agent-identity re-baseline items not built

**Limitation.** Subphase 7.2 re-baselined the superseded `agent-identity-write-scope-09-26-26` proposal, and 7.3-7.8 built its core: roles from the harness `agent_type`, run detection that survives deleting the run marker, and the `dae-role` file removed. These items were not built (decision point DP-9) and are recorded here so a new run can start from them:

- Gate and explore identity.
- The three `claims_from_report` copies, which are not unified into one.
- The docs rewrite for the identity model.
- The inventory test.

**Source.** `agent-agnostic/hooks/scope-writes.sh`, `agent-agnostic/hooks/parent-tree-guard.sh`; the superseded proposal is in git history.

**Status.** No plan, no proposal file.

## `plan-lifecycle.sh --commit` leaves a refused move staged

**Limitation.** With `--commit`, the refusal for paths staged outside the moved set runs after the move, so a refused call leaves the move staged but uncommitted. No commit is made.

**Source.** `agent-agnostic/hooks/plan-lifecycle.sh`, `tests/plan-lifecycle.test.sh`.

**Status.** No plan.

## A packet agent can stall on a permission prompt under `.claude/`

**Limitation.** In lane l1 of `backlog-triage-12-14-26` the 2.4 coder stalled about 55 minutes, likely waiting on a permission prompt for edits under `.claude/`, and the builder's TaskStop on it was refused. The builder finished 2.4 itself.

**Status.** No plan.

## Post-landing checks of `backlog-triage-12-14-26` not yet run

**Limitation.** These specs are proven by tests only. Their live proof needs the merge, `sync-install.sh`, and a fresh session. Each failure becomes an entry or an ask.

- Recorder live probe (S4), above.
- Identity drill (S22): a real builder's coder payload carries `agent_type: coder`, and smart-test output does not reach it.
- TaskStop cascade (S28): whether stopping a builder stops its packet agents.
- Warning rendering (S10): the `[!WARNING]` alert is yellow in VS Code's markdown preview, and the `plan-gate-warning.sh` system message is yellow in the terminal.
- Guard audit (S29): a real `PreToolUse` payload carries `tool_use_id`.

**Status.** Listed in the plan's `## Post-landing checks`; `cleanup-merged` shows them after the merge. User steps: install `shellcheck`; reword the two agentic entries in the live `~/.claude/settings.json` `autoMode.soft_deny` that describe the push-main skill (`sync-install.sh` cannot delete install-only keys); update the two auto-memory notes that describe push-main.

## Live post-landing checks in spec rows block `plan-lifecycle.sh archive`

**Limitation.** The plan's DP-5 put the live post-landing checks outside the spec, but the spec rows S4, S10, S13, S22, S28, S29 and S33 still carried clauses only a live run can prove. `archive` refuses a spec row that is not `met` or `dropped`, so `push-pr --stage finalize` refused. Closed here by evidence, per the user's 12-14-26 answer "Close by evidence (Recommended)": S4 by in-session live proof, the others on code and test evidence, S13 narrowed to what shipped. Each row's Rounds entry records the evidence. The live checks remain a tracked follow-up ask, not proof in hand.

**Fix idea.** The planner keeps live-proof clauses out of spec rows, or the rows name only test-provable behavior.

**Status.** Closed for this plan; the planner-side fix has no plan.

## `parent-tree-guard.sh`: the scratch baseline has four gaps

Plan `parent-tree-guard-baseline-12-17-26`, code review round 2.

- **A leftover baseline can survive a failed `git status`.** `seed_baseline` runs `rm -f` on the baseline only after `git status` succeeds. If `git status` fails, an old baseline can stay and be bound into the new marker.
- **A scratch run can forge trust.** The baseline and the marker's `baseline-sha256:` line both sit under `.artifacts`, which the scratch role may write. A run that rewrites both can make the guard skip files it should flag.
- **A mode-only change stays covered.** The baseline records content hashes, so a permission change on a file that was already dirty at the seed is not seen.
- **Another session can still be blocked (D1, deferred at the plan gate).** While a scratch marker is live, any session that is not the scratch run and changes files in the main checkout is judged as the scratch role and can be denied. Telling sessions apart needs a session identity that works on both Claude and Antigravity.

**Source.** `agent-agnostic/hooks/resolve-scratch.sh` (`seed_baseline`), `agent-agnostic/hooks/parent-tree-guard.sh` (`baseline_covers`); `project-plans/parent-tree-guard-baseline-12-17-26/code-review.md`.

## Run record: what the type-binding hooks do not cover

Plan `type-binding-12-17-26`. A session that resolves a type through `resolve-type.sh` is held to its mode: look-only runs cannot write outside their report folder or run non-read-only shell commands, and building runs write only inside their worktrees and launch builders only after plan approval (see [`pipeline.md`](pipeline.md#what-each-type-can-change)). These gaps remain:

- **No run, no limits.** A session that never runs `resolve-type.sh` has no record and gets none of the new limits.
- **Shell writes outside the repo in a building run.** A shell command can write outside the repo, for example a script writing to `/tmp`. Builders must run arbitrary build commands, so command text cannot be checked. Changes inside the repo's main checkout are flagged only after the command ran (audit D3).
- **The look-only shell list is text-based.** An allowed tool with a write or exec flag the guard does not name can slip through.
- **The look-only shell list is strict in chat runs.** Loops (`for`, `while`), `du`, `base64` and `jq` are denied, as are Python and Node even for reading. In published runs `for` loops, `xargs`, `find -exec`, `awk` and `python3` now pass; `while`, `if`, `bash`, `sh`, Node and other interpreters stay denied. The way to use them is to switch to a build type.
- **Abbreviated options are over-blocked.** Any long option that is a prefix of a blocked name is denied, so `git diff --text` and `git grep --text` (a prefix of `--textconv`) are refused. `date -Iseconds` is also denied by the rule that blocks `date -s`.
- **Published look-only runs are wide.** They allow any `git` and `gh` command and any installed dae script.
- **`.artifacts/` is shell-writable as a whole in published look-only runs.** The run files in it stay protected by `lane-artifact-shell-guard.sh`.
- **`awk` and `python3` can write files in published look-only runs.** The shell list is not a product-file barrier there; the PR gate's scope check is.
- **`find ... -exec cmd {} \; -print` stays denied in published runs.** The `\;` ends the segment and `-print` is judged as a command. Put `-print` first, or end `-exec` with `+`.
- **A quote-split `cd` inside a subshell body with a relative redirect in that same body is untested.**
- **`report-verdict.sh` does not create its own folder.** A gate must `mkdir` the record folder first. Making the script do it is a possible follow-up.
- **A marked root can hide the main-checkout scan.** `parent-tree-guard.sh` skips the main-checkout scan when the working folder's marked root is the record's own repo.
- **Subagent coverage depends on an unproven fact (A1).** The hooks assume a subagent's payload carries its parent session's id. It was seen on Claude Code 2.1.352 but is not documented.
- **The recorder depends on an unproven payload shape (A5).** It reads `tool_response.stdout` of a Bash call. No live payload was captured; a miss shows as a `dae-run-record: no stdout` hook error and no record.
- **Antigravity gets no run record.** Its subagents carry their own conversation id (`agy-hook-adapter.sh` reads `rootConversationId`), so a session record would not reach them. The shared hooks keep its tests green, and the approved-plan check in `builder-launch-guard.sh` does run there. See also [`antigravity-known-items.md`](antigravity-known-items.md).
- **Building runs can drop their own record.** `resolve-type.sh --end` clears a building record once its worktree exists. If a session forgets, the main checkout stays write-limited for that session until 12 idle hours pass.
- **A reboot drops every record.** `XDG_RUNTIME_DIR` is cleared, and a missing record fails open to "no record".
- **Your own edits can be flagged.** If you edit the main checkout yourself during a building run, your new edits are flagged in that session.
- **The chat scratch marker can stay armed after a crash,** and `workflow-diff-check.sh` still arms on it (audit M1). It no longer assumes `main`; it uses the resolved base branch (`stop-check-base-12-29-26`).

**Post-landing checks** (after merge and `sync-install.sh`; none has run yet):
- In a new session run `/dae --type map` on a small question. Confirm a record appears under `$XDG_RUNTIME_DIR/dae-run/` with the `TYPE=` and `PIPELINE=` lines (proves A5), that `python3 -c` and a Write to the session scratchpad are refused, and that switching with `resolve-type.sh --type feature` refuses a Write to the main checkout without flagging setup's `.gitignore` append.
- In the same session start one `Explore` subagent and confirm its shell call is judged under the same record (proves A1).
- Run one normal session with no `/dae` and confirm no new hook message.
- Run one published `analyze` run to its PR and confirm no step is refused. The look-only guard fix (plan `look-only-guard-fp-12-18-26`) removed the refusals this check found; re-check it by finishing the parked audit PR after that fix lands.

**Status.** No plan. A failed check is a new ask with priority.

Saved from: type-binding-12-17-26 S14

## Type-binding: asks dropped at the plan gate

Four specs of plan `type-binding-12-17-26` were cut when the user narrowed the ask to "no building outside the build workflow". They are not built:

- **Middle-file read lock.** Until a session had read the middle file its pipeline names, it could not write, spawn agents or run commands outside a read-only list.
- **Pending state after a typed `/dae`.** Only reads and `resolve-type.sh` would be allowed until a type resolved.
- **Crashed chat run release (audit M1).** A chat scratch marker left by a crash should stop restricting the main checkout after the idle limit, and ending a chat run should release it mechanically.
- **`workflow-diff-check.sh` on a chat marker (audit M2).** It should stay inert on a chat scratch marker alone. The other half, a base taken from the run instead of a hard-coded `main`, was fixed in `stop-check-base-12-29-26`.

**Status.** No plan. The user said a run sticking to its type was never the ask, and asked for a separate audit of dae after this lands.

Saved from: type-binding-12-17-26 S2
Saved from: type-binding-12-17-26 S8
Saved from: type-binding-12-17-26 S10
Saved from: type-binding-12-17-26 S11

## `lane-artifact-shell-guard.sh`: a trusted script can run an unscanned helper

**Limitation.** A script run by path is not scanned when it is unchanged from the merge-base with the base branch. That trust covers only the named script's bytes. If a trusted test runs or sources another tracked file, a lane could first change that helper to write the progress log and then run the trusted test; the helper body is never scanned.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`.

**Status.** No plan. Accepted cost of the "trust only scripts unchanged from the base merge-base" decision (12-17-26, plan `test-leak-shell-guard-12-17-26`).

## `lane-artifact-shell-guard.sh`: `git --output` and `rg --pre` are not write-proof

**Limitation.** The read-only word lists accept `git log`, `git diff` and `git show` with `--output=<file>`, and `rg --pre <command>`. Either can write a file or run a command. The gap predates `test-leak-shell-guard-12-17-26`, which makes it reachable in more command shapes.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh` (`RO_WORDS`, `RO_GIT`).

**Status.** No plan. Candidate follow-up.

## `agy-hook-adapter.sh` needs a payload `cwd`

**Limitation.** The adapter no longer falls back to its own process cwd to find the run folder and agent identity. A payload with no `cwd` and no `workspacePaths` gets no run folder and no role. This is intended, but it assumes real Antigravity payloads always carry `cwd`; that is not confirmed against a live session.

**Source.** `agent-specific/antigravity/hooks/agy-hook-adapter.sh`.

**Status.** No plan. Post-landing: confirm in a live Antigravity session that hook payloads carry `cwd`.

## `tests/run-isolated.test.sh` cannot run inside the sealed runner

**Limitation.** The runner's own test fails inside `tests/run-isolated.sh`, also on unchanged `main`, because the runner starts a nested box. Run it plainly, outside the box.

**Source.** `tests/run-isolated.test.sh`.

**Status.** No plan. Seen in `test-leak-shell-guard-12-17-26`; not caused by that change.

## `dae-simplify-12-20-26` (the planner asks): what the run leaves open

- **Lane worktree removal prompted the user (fixed in `hook-rebuild-12-29-26`, awaiting removal).** The settings `ask` entry for `git worktree remove` prompts even when a hook allows the call. A finished lane is now removed by `remove-lane.py`. The live check runs after the install sync.
- **"Capped" wording.** `agent-agnostic/AGENTS.md:232,243`, `agent-agnostic/skills/dae/SKILL.md:148` and `agent-agnostic/agents/committee.md:55` still say "capped" for the review loops. The round rule (3 rounds, or sooner when the blocking count does not drop) is not named there. Loosely true, not wrong; the docs under `docs/` are already updated.
- **Open question: ask-file writes.** `<run-dir>/asks/<n>.md` is allowed for the main session since `stop-check-base-12-29-26`. The other paths `dae/SKILL.md:135` names (the build middle file's ask file, the ask-of-record path) are still untested.
- **Open question: committee and the four questions.** At rigor med or high, how do committee members' `### Four questions` lines reach the single round that `validate-report.sh --kind plan-review` checks? The committee text did not change.
- **Open question: artifact-tool calls.** The per-run progress page is gone; the [status page](pipeline.md#status-page) replaced it. Whether any hook refuses the artifact-tool calls it needs is still untested.
- **Saved-items check: Specs above the ask.** `check-unfinished.sh` stops reading the user's words only at `## Specs`. A spec that puts Specs above the Ask of record would let any decline pass. `spec-format` fixes the order, so this needs a malformed spec.
- **Saved-items check: notes count as the user's words.** Sections marked as not the user's words that sit above Specs count as the user's words, so a decline quoting one would pass.
- **Saved-items check: two untested cases.** No test yet puts a level-3 heading, or quotes a `## Specs` line, inside an ask entry.

**Status.** No plan. The post-landing checks of `dae-simplify-12-20-26` (`project-plans/completed/dae-simplify-12-20-26.md`) cover the ask-file question, and those of `status-page-offer-12-30-26` cover the artifact-tool question. Neither plan has a check for the committee question. None of these checks has run yet.

## `status-page-offer-12-30-26` (status page): what is not solved or not tried

- **A docs or plans folder saved only on this computer does not reach the guards.** `save-setting.sh` accepts `CLAUDE_DOCS_DIR` and `CLAUDE_PROJECT_PLANS_DIR`, but `scope-writes.sh`, `parent-tree-guard.sh` and `verify-run-scope.sh` read them from the run's worktree, which has no `.claude/settings.local.json`. dae saves neither today; the first-time setup step must settle it.
- **Saving is refused where git does not ignore the local settings file.** `save-setting.sh` refuses when git does not ignore the project's `.claude/settings.local.json`. This repo's tracked `.gitignore` does not list it; on this computer a user-level git ignore file covers it. On a computer without that, dae says why and gives the line to add by hand. The first-time setup step has this on its list.
- **A submodule project cannot save the status page answer.** `save-setting.sh` refuses in a submodule, so dae asks again each run unless the repo's own `.claude/settings.json` sets the value. dae runs inside a submodule were not tried.
- **Not tried live.** The real artifact database and its version checks, publishing the page, the phone view, two sessions updating at once, saving the setting with no permission prompt, and whether a guard refuses the script or the artifact tools. The plan's post-landing checks cover them.
- **No repo test covers how `page.html` behaves in a browser.** `tests/status-page.test.sh` runs its logic block in Node and greps the file. The tabs and panels were checked once by hand in headless Chrome with a stand-in database, where a display bug was found that no test would catch.
- **Same folder name.** A page with no readme link is found by its title, so two projects in folders with the same name find the same page.
- **Long saved titles.** A `saved/` id is cut under 200 bytes, so two titles that differ only after the cut share one line.
- **Old per-run pages.** A run that was open during the install may hold a `Progress page` section in its log. The new `cleanup-merged` does not hand that page back; delete it by hand.

**Source.** `agent-agnostic/skills/status-page/`, `agent-agnostic/skills/dae/scripts/save-setting.sh`; the plan's Risks and the lane exit reports.

**Status.** The first two items are saved with the first-time setup step in `project-plans/proposals/unfinished-items.md`. The rest have no plan.

## `stop-check-base-12-29-26` (stop check, docs in the docs root): what the run leaves open

- **Base lookup exists three times:** `workflow-diff-check.sh`, `dae-run-detect.sh` and `check-diff-hygiene.sh`. Keep them in step, or move one shared function into `dae-run-detect.sh`.
- **A lane can name its own base.** `check-diff-hygiene.sh` reads a lane worktree's own `.artifacts/progress-log.md` before the parent's. A builder that writes one with the Write tool could skip its exit check. The PR review and the ready guard run from the parent and still reject.
- **A docs-only failure prints extra advice.** It also prints the attribution and comment rules, which did not fail.
- **The changelog refusal judges Write and Edit only.** A shell write is caught by the diff scan when the builder finishes, not at write time.
- **The PR review's doc scan needs a checkout of the reviewed branch.** Without one the round says the scan was not run.
- **The ready flip from a machine with no checkout does not scan doc files;** that mode checks attribution only.
- **Marked main checkout, no run worktree:** the write guard lets any writer, subagents included, write under `.artifacts/`, `asks/` too. Older behavior.
- **One README outside the docs root** (`tool-based/confluence/ci/`) gets a warning. The next run that changes it must move it into the docs root and leave a link.
- **Stale test labels.** The header and `[RED]`/`[GREEN]` labels in `tests/changelog-in-docs.test.sh` describe the state before the change.

**Source.** `project-plans/stop-check-base-12-29-26/code-review.md` and the lane exit reports.

**Status.** No plan.

## `pipeline.md` calls unchanged doc files "skipped"

**Limitation.** The paragraph "Changelogs and doc files live in the docs root" in `pipeline.md` lists files identical to the base as "Skipped". They are not rejected, but each still gets a `WARNING:` line.

**Source.** `pipeline.md`; `agent-agnostic/hooks/check-diff-hygiene.sh` (the `rejected` and `warnings` lists).

**Status.** No plan. A leftover of PR 35; the sentence is not changed. Saved from: test-picker-12-30-26 S6

## `lane-artifact-shell-guard.sh` refused a harmless `check-diff-hygiene.sh` command

**Limitation.** The guard refused `bash <path>/check-diff-hygiene.sh ...`, because it reads the script's text and finds the progress log named there. In the same run (`stop-check-base-12-29-26`) it also refused a reviewer's scan command and a documenter heredoc. This comes from that run's report and was not reproduced in `test-picker-12-30-26`.

**Source.** `agent-agnostic/hooks/lane-artifact-shell-guard.sh`; `agent-agnostic/hooks/check-diff-hygiene.sh`.

**Status.** No plan. A leftover of PR 35. Saved from: test-picker-12-30-26 S6

## `scripts/pick-tests.py`: what it misses and what it picks too often

Missed:

- A test that goes to the repo's top and takes everything, so no folder is written down for that step. `tests/caveman-vendored.test.sh` and `tests/ask-via-wizard-rule.test.sh` copy the whole repo and run the full install sync on the copy. They are picked only when their names or folders match.
- A file name put together in a way the script cannot fill in, such as the output of a command, when no folder is written either.
- A script used only by another script. If `a.sh` calls `b.sh`, a test of `a.sh` is not picked for a change to `b.sh` unless it names `b.sh` or its folder.
- A folder used on a line that also holds the word `mkdir`. The folder rule ignores the whole line.

Picked too often:

- A test that only uses a file's name or folder in a made-up example or as search text. The file then counts as named, so it gets no `skipped:` line.
- A `mkdir` command continued with a backslash: only its first line is ignored, so a test can be picked for folders it only creates.
- Naming is a loose match on purpose, so a large change can still pick many tests.

Also:

- No CI job runs the tests, so nothing else catches a missed one.
- `tests/pick-tests.test.sh` checks picks against real file and test names. A rename or removal of one breaks it, and the script does not pick it for that change. Whoever renames one updates the test.
- The `skipped:` lines live in the run's exit report and progress log, which are removed with the run after the merge.

**Source.** `scripts/pick-tests.py`; `project-plans/test-picker-12-30-26/plan.md` (Risks) and `code-review.md`.

**Status.** No plan.

## `remove-lane.py`: content that `git status` hides goes with the lane

**Limitation.** The script removes a lane when `git status` in it is empty. Whatever git does not show there is removed with the worktree, with no message:

- ignored files (accepted in the plan);
- another worktree nested in an ignored folder of the lane, with its unsaved files;
- an edit hidden with `skip-worktree` or `assume-unchanged`. Plain `git worktree remove` without force does the same with `skip-worktree`;
- a started merge whose status is empty.

Each of the last three needs an unusual step inside a lane.

**Source.** `agent-agnostic/hooks/remove-lane.py`; the code review of `hook-rebuild-12-29-26`, kept in the commits of [PR 36](https://github.com/icarus612/agentic/pull/36).

**Status.** No plan.

## `git -C <dir> worktree remove` does not prompt

**Limitation.** The settings `ask` entry is `Bash(git worktree remove:*)`. `git -C <dir> worktree remove <path>` does not match it and passes under `Bash(git:*)`. So it does not prompt, before or after `hook-rebuild-12-29-26`.

**Source.** `agent-specific/claude/settings.json` (`permissions`).

**Status.** No plan.

## `smart-test.sh`: two cases where a throwaway script still fails

**Limitation.**

- The session's temporary folder is built from `TMPDIR` only. `CLAUDE_CODE_TMPDIR`, which also moves that folder, is ignored. With it set, a throwaway script is asked for a test again. The error is on the strict side.
- In the opt-in `package` test mode, a throwaway Python file whose folder has no tests at all still fails with `Package tests failed`, because pytest exits non-zero when it finds none. This is older behaviour. The default mode is `focused`.

**Source.** `agent-agnostic/hooks/smart-test.sh`.

**Status.** No plan.

## Three guards that read command text: older holes

**Limitation.** The plan checks of `hook-rebuild-12-29-26` found forms that already passed, by reading the code. The guards were not probed, and that run did not edit them.

- `lane-artifact-shell-guard.sh`: some of its known readers can write or run something (`cat <(...)`, `git diff --output=`, `rg --pre`, `less -o`). A quoted `;`, `$_` or an unset variable before an option, a line break inside an option, and `"${_@P}"` can hide one. Among the writes to the progress log that are not seen: `p=<log>; echo x > $p`, a write to `/proc/self/cwd/progress-log.md` after `cd <run>/.artifacts`, `sort -o`, `curl -o` and `git diff --output=`. After that `cd`, a redirect to `progress-log.md` is refused, and so is one to `$DIR/progress-log.md`.
- `pr-ready-hygiene-guard.sh`: `printf -v 'a[$(...)]'` can run a ready flip inside a mention.
- `look-only-shell-guard.sh`: quotes, braces, variables and loop values can hide an option of `sed`, `find`, `sort`, `rg`, `less`, `ugrep`, `date` or `file`. A quote inside a `#` comment hides the next line.

**Source.** The three guards under `agent-agnostic/hooks/`; the plan review of `hook-rebuild-12-29-26`, kept in the commits of [PR 36](https://github.com/icarus612/agentic/pull/36).

**Status.** Meant to end with the closed shell, a later PR of the hook rebuild that deletes these guards. Their false refusals go on until then.

## The `~/.claude` lock: what stays open until the closed shell

How the lock works is in [`pipeline.md`](pipeline.md), "The lock on `~/.claude`".

**Repair.** If Claude starts with a damaged settings file ("Settings Error"), ask Claude to run `~/.claude/hooks/install-lock.py check`. The user's own settings come back. Installing agentic again repairs it too. Both need a last good copy; without one the file is left as it is.

Writes that get through:

- `cp`, `mv` or a script can change a locked file, or copy files in without the install. A checked file is put back at the next turn end or session start. `settings.local.json`, `art-approvals/`, the chat logs and `install-lock/` are never checked.
- A turn the user interrupts, or that ends in an API error, is not checked; the next one is (`Interrupt` and `StopFailure` are not hooked).
- A script can change the lock's notes, switch hooks off or fake an approval record. The lock stops mistakes, not a script written to beat it.

What the check does not notice:

- An added "allow" line, new entries under other hook events, and changes to `autoMode`, `statusLine` or `env` (which holds the base branch the merge check uses). `skipDangerousModePermissionPrompt` is left to the user.
- `disableAllHooks: true` stops the check. The next install removes it from `~/.claude/settings.json`; nothing removes it from a project's settings. The deny list still works.
- A rewrite of a file that had no source at the install. A new file named `AGENTS.md` or `.gitkeep`. Anything in `skills/synced`.
- After an install that broke off, nothing is checked until one succeeds; only a damaged or missing settings file is repaired. The next install copies a changed file before it replaces it.
- No hook starts the repair in a session that began with a damaged or missing settings file. A session already running is not covered by any docs read.
- A merged change nobody has fetched gets no "not installed yet" line.
- Another open session does not hear of a put-back.

Settings:

- `{}` or another emptied but valid file counts as the user's own change: only the safety parts come back. Older copies keep the rest until five newer ones replace them.
- Changes made since the last check are not in the last good copy. Valid JSON with a value Claude Code rejects counts as good. A `settings.json` deleted on purpose comes back.
- If agentic's old settings can't be read (first install, moved repo folder), an ordinary value that differs counts as the user's own from then on, so a later change by agentic does not arrive.
- A menu click in the instant the check writes the file can be lost.

Linked sources:

- Only `README.md` may be a link under the two source folders. The install refuses any other. One is a link today, `agent-agnostic/hooks/README.md`.
- A link to another link is not put back.
- An edited linked `README.md` can be reported as "put back" after an install; the copy is still kept.
- A change only to a link's target gives no "not installed yet" line.
- A link that points outside the repo stops the install with "git status failed".

Install and notes:

- The first install must use a range. Without one, the old `claude-install-drift.sh` stays as a file with no source; nothing starts it.
- A lost or damaged `record.json` makes the next install act as a first install, so files then present count as the user's own.
- A `__pycache__` written in a locked folder is moved aside. No installed script imports another today.
- `--home` with both targets records only the Claude files, so a later check would move aside files only the Antigravity install added.
- A read-only `settings.json` fails the install partway and leaves the unfinished note.
- A locked top folder that is a link gets no new-file check and no put-back; the user is told.
- An install needs GitHub. A PR that lands between the pull and the install makes it refuse until the next pull.
- The first install has no record. Each file it installs that differs from agentic's new one is copied, single files too, and so is `settings.json`, so expect "kept a copy of" lines. A single file it drops is copied and removed; a file that agentic dropped earlier stays.
- An install that fails while it copies or carries over your files leaves the old file or folder. A retry can keep a second copy of the same file.
- An empty folder of yours inside a skill or agent folder is not carried over.
- After an install that broke off, a newer or ranged install can copy and name files that nobody edited.
- `settings.json` can be copied and named although nobody edited it: after a broken-off install, with no record, when the recorded commit or agentic's settings in it can't be read, or when the file changed during the check.
- A hook event, or an `ask` or `deny` list, that only the new version sets replaces yours without naming it. The older file is in `install-lock/own/settings-old/` until five newer ones replace it.
- An edit of the safety parts of `settings.json` while an install is running gets no copy.
- With no record, after a break-off, or at a name that is new to the record, a folder of yours where agentic ships a single file is not copied. The install fails and leaves it there.
- A full install reports an edited file that agentic dropped as "moved aside". A dangling link of yours at a dropped name is copied and removed.
- A named pipe at an agentic name fails the install only if the install replaces that name. Otherwise it is moved to `install-lock/changed/` and agentic's file is put back.
- A named pipe or socket of yours inside a skill or agent folder can make installs fail until you remove it. The message may not name the file.
- A stop or a failure during the folder swap can leave a skill half removed, with the new copy and your files in `<folder>.sync-tmp.<n>`. The next good install moves it to `install-lock/changed/`; with no record it stays.
- With no record, a skill or agent folder that agentic removed is reported deleted but stays in use, because its files count as yours.
- When a file in a skill folder becomes a folder of the same name, the install says "moved aside" about agentic's own new folder, then writes it again.
- A message names at most 10 files, then "and N more". All copies are made.

Merge check misses:

- `gh -R <repo> pr merge`, `gh pr -R <repo> merge`, a merge through `xargs`, `export GH_REPO=...` earlier, `GH_REPO=x bash -c '...'`, and one command that changes the PR's target and then merges. `mcp__github__update_pull_request` can change a target too. `gh pr update-branch` can still add a commit to a PR's branch.
- With `-R` or a PR address, the base branch is read from the local folder. `main` and `dev` are refused either way.
- `gh api` with the saved login can merge or write to a branch. GitHub's protection is the backstop for agentic's `main`; other repos have none from this.

Push and command-reading misses:

- A script, `git subtree push` or a git alias can still push. Any `general-purpose` helper counts as the publisher, and can push another run's branch with `git -C`; so can a bare `git push` in that run's folder.
- The publisher's bare push with `git -c push.default=matching` or `-c remote.origin.push=...` can push other branches.
- `cd -` and `env -C <dir>` leave the guard judging the previous folder.
- A `#` right after a bar inside `[[ ... =~ ... ]]` is read as a comment, so the rest of the line is not checked.
- Needless refusals, rare: `gh pr merge --squash --help` or `--disable-auto`, and a helper's bare `--signed` or `--`.
- Until the lane lock, a builder's edit tools work in another lane's folder, and it can commit there.

Outside all of this:

- Cloud agents and scheduled cloud agents run without these hooks and blocks.
- The app's terminal tool, its "move to cloud" and a signed-in browser can push or merge unseen.
- The `PostToolUse` hooks on `Bash` (`parent-tree-guard.sh`, `dae-run-record.sh`, `guard-audit.sh`) do not run for the Monitor tool. `parent-tree-guard.sh` and `guard-audit.sh` also run at the end of a turn, so a change is seen later. The seven guards that run before a command do cover Monitor, from Claude Code 2.1.314.

Not yet checked live: that the app shows the message, which agent type `push-pr` reports to hooks, and the blocks themselves. See the post-landing checks of `rule-file-lock-12-30-26`.

**Source.** `agent-specific/claude/hooks/install-lock.py`, `agent-agnostic/hooks/sync-install.sh`, `agent-agnostic/hooks/branch-squash-guard.sh`; the plans, code reviews and exit reports of `rule-file-lock-12-30-26` and `rule-file-lock-gaps-01-01-27`.

**Status.** Meant to shrink with the closed shell and the lane lock, both later PRs.
