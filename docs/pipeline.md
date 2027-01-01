# The dae pipeline

Canonical guide: [`agent-agnostic/AGENTS.md`](../agent-agnostic/AGENTS.md). This
page is the meta-summary; edit pipeline behavior in the payload files, not here.

**"Pipeline" is used in two senses here — this page's own title is the
first.** As the whole run arc (router → workers → gates → PR, or → chat for a
report type), "pipeline" is what this page describes and titles itself after.
As one of the five resolved axes, the **`pipeline` axis** names something
narrower: which *middle file* a type executes. Below, "the `pipeline` axis"
is named explicitly wherever that narrower sense applies; everywhere else
"pipeline" means the whole run arc.

One entry orchestrator — **`dae`** (`/dae`) — resolves every request to
exactly one **type**, whose `pipeline` axis selects a middle file, then drives
two **worker agents** (`planner`, `builder`) through **cold gates** to a PR —
or, for `map` (`pipeline: report`, `ship: chat`), answers the question in
chat instead; `analyze` runs the same middle but publishes. Nothing in the
pipeline is bound to a technology: the record stage always dispatches the
`documenter` agent, which runs `document-local`, in every configuration.

```
                    ┌─ pipeline: report, ship: chat (map) ─▶ explore ─▶ fill
                    │  report skeleton ─▶ answer in chat + scratch file (zero
                    │  gates, no branch/commit/staged — no worktree either at
                    │  rigor: low — see report.md; no PR)
dae (/dae) ─resolve type/pipeline─┤
                    │
                    └─ ship: publish ─setup─▶ planner ‖ init-workspace ─▶ review-plan gate (human, 3-round rule)
                        ▲ SendMessage revisions        │ approved
                        │                              ▼
              plan-wrong kickback        push-pr --stage open-draft (draft PR
                        │                opens, 1 confirmation)
                        │                              │
                        │                              ▼
                        │                  builder lanes (event-driven dispatch,
                        │                  child worktree each, merge-back +
                        │                  push-pr --stage update + cleanup per lane)
                        │                              │ all lanes merged
                        └──── review-code gate (human, 3-round rule; reason codes
                              impl-wrong │ plan-wrong │ map-wrong) ◀── integration
                                               │ clean
                                               ▼
                                        document-local
                              (record, then save unfinished items)
                                               ▼
                       push-pr --stage update (commit+push record output)
                                               ▼
                     review-pr gate (mandatory, before finalize; branch vs
                     base; ready │ tentative │ rejected → replan / rebuild /
                     leave as draft + comment-pr)
                                               ▼
                 documenter again (only if a spec row can be proved by the PR
                 gate alone) → push-pr --stage update
                                               ▼
                          push-pr --stage finalize (archive plan on branch, draft → ready)
```

**Unfinished items.** Anything the user asked for that the run did not
finish is saved in a file that outlives the run. With no plan of any kind it
is one line in the standing file `<plans-dir>/proposals/unfinished-items.md`
(`.gitattributes` there sets `merge=union`, so two branches that each add a
line merge with no hand work; a removed last line can come back, which a
reviewer notices). With some plan, even a partial one, it gets its own
proposal. A run with no plan (`document`, `analyze`, `prove`) uses
`known-issues.md`, or the run's own report or proof. A line the user asked
for mid-run is saved by the planner at once, in the same step that appends to
the Ask of record. In the document stage, after recording, the documenter
runs `review-pr/scripts/check-unfinished.sh <plan-dir> <docs-root>/known-issues.md`
and returns every `dropped` spec row with no `Saved from: <plan-id> <ID>` line
and no quoted `declined:` no; the planner saves them, and the stage is done
only when the script passes. `review-pr` only checks: it runs the script, adds
a `### Unfinished items` list to each round, and blocks on a gap, which goes
back to the saving step (`next: plan-wrong`). A standalone review lists
unfinished items in its report only. A run that takes entries from the
standing file removes the ones it finishes and moves the ones it gives a plan.
`plan-lifecycle.sh check` accepts the exact name `unfinished-items.md` in
`proposals/`.

**Base-sync conflicts under the docs root.** A lane is normally denied every
write under the docs root and the plans root. One exception lets a base-sync
lane settle a docs conflict: while a plain `git merge origin/<base>` is
running in the lane (one-line `MERGE_HEAD`, a commit contained in
`refs/remotes/origin/<base>`; `<base>` is the `- Base:` header of the run's
progress log, else the main checkout's resolved base), a `builder` or `coder`
may write a docs file that git lists as in conflict (`git ls-files -u`, or
`--resolve-undo` after `git add`/`git rm`). The permission ends at the merge
commit. Conflicts under the plans root stay blocked. `parent-tree-guard.sh`
agrees in every step: it does not blame the lane for a docs or plans file the
merge brought in, changed or deleted and nobody touched since (equal to
`AUTO_MERGE`), nor for the docs conflict file itself. It still flags any other
changed docs file, so a line the merge made stale in a file not in conflict is
fixed by the `documenter` in the parent worktree after merge-back (the exit
report lists every incoming file and marks the conflict resolutions). The
helpers `dae_base_merge_running`, `dae_merge_conflict_path` and
`dae_merge_untouched_path` live in `dae-run-detect.sh` and fail closed. Limits
are in [`known-issues.md`](known-issues.md). Contract tests:
`tests/base-sync-docs-conflict.test.sh`.

**Changelogs and doc files live in the docs root.** Every changelog is under it
(the project-wide one at `<docs root>/changelog`, one per app or package in its
mirrored folder); anywhere else there is only a symlink. In a lane,
`scope-writes.sh` refuses any changelog outside the docs root too, except one
in conflict during a base merge. `check-diff-hygiene.sh --scope docs` (part of
`all`) rejects a real changelog, a `README` below the top folder, or a
`.md`/`.txt`/`.rst` page in another `docs/` folder that the run adds or
changes. It runs when a builder finishes, at the PR review (blocking) and
before the PR is marked ready. Such files merely present get a `WARNING:` line
each, which never blocks; the review report and PR comment list them. Skipped:
the top `README`, `AGENTS.md`, `CLAUDE.md`, skill folders, the plans dir,
third-party code, and files identical to the base. A rejected builder saves the
text as a note, takes the change out of its lane and lists it under
`## Docs to move` in its exit report (`- <path> -> <note path>`); that counts
as delivered. The `documenter` moves it into the docs root and leaves a link.

**Base race quick check.** When the base moves after a passing `review-pr`
round (`origin/<base>` no longer an ancestor of the parent branch, or
`finalize` refused), the router invokes the cold `review-race` skill before
any base-sync lane. It looks only at the incoming base commits between the
passing round's `base:` anchor and the current base tip: `base-race-check.sh
scan` applies the mechanical rules (R1-R3; paths go to git as literal
pathspecs, and a newline in a path name fails closed as `ineligible`), then a model tier (R4) checks
whether any incoming symbol or asset is used by the branch's changed code.
Changelog-only overlap with no use is `clean`: the base-sync lane runs in
its race variant (file scope narrowed to the changelog paths, verified by
`base-race-check.sh lane-merge`), tests run affected-only in the parent over the files the incoming base changed, and the
run finalizes with no new `review-code` or `review-pr` round. Any hit,
uncertainty, or `ineligible` result (no passing anchored round, unreadable
anchor) falls back to the full path. The round is appended to
`race-review.md` by `base-race-check.sh record`. `push-pr --stage finalize`
step 1c runs `base-race-check.sh covers` and refuses only when the base
moved past the passing review's anchor with no clean race round bridging it.

`live` (`pipeline: live`) follows the SAME `ship: publish` branch through
setup/planner/builder-lanes/ship, but the router never leaves conversation —
no auto-mode switch, one phase + one lane per user ask, plan grows
monotonically, ships only when the user says so (see `live.md`).

## Types (`--type`)

Twelve types over six `pipeline`-axis values, resolving to seven middle files
(`pipeline: plan` resolves to `diagnose.md` or `sync.md` by planner module,
never by type name).

| `--type` | `pipeline` axis | Middle file | Middle stages |
|---|---|---|---|
| `feature` (default) / `bugfix` (alias `bug`) / `hotfix` / `migration` / `rework` | `build` | `build.md` | planner (type module) → plan gate → builder lanes → code gate |
| `live` (alias `adhoc`) | `live` | `live.md` | planner (`plan-live`, warm) → conversational per-ask loop: capture ask → append one plan phase → dispatch one lane → merge → repeat → ship on request |
| `diagnose` (aliases `debug`, `triage`) | `plan` | `diagnose.md` | planner (`plan-diagnosis`: investigate, rank likelihood × ease) → pick-the-causes gate → fix lanes → code gate |
| `sync` | `plan` | `sync.md` | planner (`plan-reconcile`: classify done/partial/dropped/diverged vs the real diff) → confirm-the-diff gate → reconciliation-driven record |
| `map` | `report` | `report.md` | fast `explore` → fill the report skeleton → chat answer; no planner, no gates, no branch/commit/staged — no worktree either at `rigor: low` |
| `analyze` | `report` | `report.md` | rigorous `explore` (deep, `rigor: med`) → fill the report skeleton → a published report under the resolved docs root's `reports/` (record/PR stages below); no planner |
| `document` (alias `doc`) | `docs` | `document.md` | deep `explore` (map on disk) → map-driven record; no planner |
| `prove` (alias `disprove`) | `proof` | `prove.md` | fix the claim → gather (`explore`, committee at `rigor ≥ med`) → a cold falsification pass (committee at `rigor ≥ med`), mandatory at every rigor tier → verdict written to `proof-skeleton.md`; chat answer or a published record under the resolved docs root's `proofs/`; no planner |

**Alias flips (breaking):** `debug`/`triage` now route to `diagnose` — they
used to reach `bugfix`; the line is cause-known → `bugfix`, cause-unknown →
`diagnose`. `map` is its own type with its own pipeline and ship profile, no
longer an alias of `document`.

All `ship: publish` types share the router's **setup** (docs target,
Confluence requirements capture, parent worktree `<type>/<name>`) and
**ship** (`open-draft` at plan approval → per-lane/record
`push-pr --stage update` pushes → PR gate → `finalize`) stages. `map` defaults
to `ship: chat` — the diagram's chat branch above, with zero gates and (per
`report.md`) no branch, commit, or anything staged — no worktree either at
`rigor: low`. `map` vs `analyze`: each has a default ship mode — `map`
defaults to chat, `analyze` defaults to publish — and either can be pushed to
the other mode with `--ship`. `bugfix` vs `diagnose`: known cause
→ bugfix; unknown cause → diagnose.

## What each type can change

A session that resolves a type through `resolve-type.sh` gets a per-session run record (written only by the `dae-run-record.sh` hook, never by an agent). Hooks then judge the session by its mode, which comes from the pipeline: `report` and `proof` are look-only, every other pipeline is building. No rule keys off a type name. A session with no record sees no change.

- **Look-only, chat:** file writes only into the run's scratch folder (from `resolve-scratch.sh --slug`) and the harness memory folder; shell commands only from a read-only list (`look-only-shell-guard.sh`, checked before the command runs; if the guard fails, the command is blocked).
- **Look-only, published:** writes only inside its own run worktree, where the existing role rules decide, and the memory folder; the shell list also allows any `git`, any `gh` and the installed dae scripts. In the shell it may also write and `mkdir` inside its run's `.artifacts/` folder, `mkdir` a record folder directly under the plans dir and write a `*-review.md` file there, use `for` loops, `xargs` and `find -exec` when the inner command passes the list, and run `awk` and `python3`. Once the command runs `cd`, `pushd` or `popd`, relative write targets are refused. `while`, `if`, `bash`, `sh` and other interpreters stay denied. In published runs the shell list is not a product-file barrier (`awk` and `python3` can write files); the PR gate's scope check is. Chat runs are unchanged.
- **Building:** writes only inside the run's worktrees, the harness temp folder and the memory folder. A shell command that changes the repo's main checkout is flagged right after it runs (`parent-tree-guard.sh`), except files that were already dirty when the type resolved and the lines `workflow-setup.sh` adds to `.gitignore`. A builder can be launched only after the plan is promoted out of `proposals/` (`builder-launch-guard.sh`).
- **Switching:** a look-only run becomes a building run by running `resolve-type.sh` with a build type and following that workflow. A building run ends its record with `resolve-type.sh --end` once its worktree exists; a look-only record ends only by switching or after 12 idle hours.

| Type | Mode | Can change files | Where | What stops it elsewhere |
|---|---|---|---|---|
| `feature` | building | yes | builders in lane worktrees, after plan approval | write hook, main-checkout check, approved-plan check |
| `bugfix` | building | yes | same as `feature` | same as `feature` |
| `hotfix` | building | yes | same as `feature` | same as `feature` |
| `migration` | building | yes | same as `feature` | same as `feature` |
| `rework` | building | yes | same as `feature` | same as `feature` |
| `live` | building | yes | lane worktrees, one lane per ask | same as `feature` |
| `diagnose` | building | yes | builders, after the pick gate approves the plan | same as `feature` |
| `sync` | building | yes | planner and documenter in the run worktree | same as `feature` |
| `document` | building | docs only | documenter in the run worktree, docs root | same as `feature` |
| `map` | look-only | its report only | scratch folder at chat; its run worktree when published | write hook and read-only shell list, before the call |
| `analyze` | look-only | its report only | scratch folder at chat; documenter writes `reports/` when published | as `map`; a published run also by the PR gate's "only `reports/` changed" rule |
| `prove` (alias `disprove`) | look-only | its proof only | scratch folder at chat; documenter writes `proofs/` when published | as `analyze`, with `proofs/` |

The gaps that remain are listed in [`known-issues.md`](known-issues.md#run-record-what-the-type-binding-hooks-do-not-cover). `dae-run-matrix.test.sh` runs every row of `workflows.yaml` through the real `resolve-type.sh`, the recorder and the hooks, so a new type is covered without a test edit.

## The three tiers

| Tier | Who | Context |
|---|---|---|
| Orchestrator | `dae`, `orchestrate` | the conversation; holds every human gate |
| Workers | `planner` (opus, warm — revisions via SendMessage), `builder` (sonnet, one per lane) + its `coder`/`contract-tester` sub-agents | own contexts |
| Cold forks | `explore`, `review-plan`, `review-code`, `review-pr`, `review-race`, `init-workspace`, `push-pr`, `comment-pr`, `cleanup-merged` (+ `committee`, wrapping a gate at `rigor: med\|high`) | isolated; envelope return |

Every worker and fork returns the **shared envelope** — `status`,
`artifacts[]`, `next`, `blockers[]` (defined once in
[`conventions.md`](conventions.md)) — with the real artifact on disk.

## Inside a builder (the packet model)

Contract expansion → ONE parallel dispatch wave (per packet: a `coder`, and a
`contract-tester` when the subphase's declared test oracle is `new contract
tests`) → pipelined per-packet joins → debug-mediated rework (fresh re-dispatch
carrying contract + diagnosis, NEVER the opposing artifact's source) → the
builder's own e2e/functional tail — the sole loop exit, verified against the
PLAN, which catches a wrong contract that propagated into both code and tests.
Anti-cheating is structural: the coder never sees tests, the tester never sees
implementation, and the artifacts an agent could cheat off never enter its
context.

**Test scope.** No dae stage runs the project's full suite; that is CI's job at
the user's merge into `main` (`test-scope` rule). The dispatcher resolves the
affected-only test command once per run: the stack rule's native command, else
a project-provided selector mapping changed files to tests, else one wizard
question to the user (never a silent fall back to everything), and records it
in the progress log (`Test command`). Builders, the integration pass (affected
tests over the whole run diff plus the plan's cross-lane criteria), the
base-sync and race paths (files the incoming base changed plus conflict
resolutions) all test affected-only. A builder lane does not run the
project's production build unless the lane changes build config; the
integration pass runs it once on the merged parent when the project has one.
Each exit report carries a `## Tests`
section of `ran:` / `skipped:` lines (command, commit sha, result, reason;
`validate-report.sh --kind exit` rejects a missing, empty or malformed one),
and the orchestrator logs its own runs in the same shape. `review-code` and
`review-pr` receive the run dir and cite a recorded green result for a commit
they review instead of re-running it, testing only files changed since.

Each builder works in its own **child worktree** (`workflow-setup.sh --parent`)
with its own `init-workspace`; on report, `dae` verifies the lane
(`verify-scope.sh`), merges the child branch into the parent (a conflict IS a
scope violation), updates the progress log with the lane's subphase outcomes,
and pushes the parent (`push-pr --stage update` — no confirmation, and it never
opens a PR; only `open-draft` does) BEFORE
removing the lane's worktree/branch — cleanup waits for the push because the
child is the only place a lane's work exists outside the parent's local
history. The removal is one call, `remove-lane.py <child-path>` (below, under
Hooks & scripts); if it refuses, the lane stays, the reason is logged and
shown to the user, and only on the user's word is the raw `git worktree remove`
run, which asks. The plan file itself is never touched at this event: `dae` writes
nothing to `plan.md`, ever — the syllabus is ticked exactly once, at Record,
by the `documenter` agent reading every merged lane's own exit report
(`mark-syllabus.sh` is its script, not the router's). A failed or declined push defers that lane's cleanup
(worktree and branch kept, recorded in the progress log, retried after a later
successful push) without blocking the schedule; a run with no remote or PR
tooling at all cleans up normally, since there's nothing to wait for. `dae`
then re-scans the `(after:)` frontier and dispatches immediately — no wave
barriers. At run end the parent is the only worktree/branch remaining IF every
lane's push succeeded — already published (pushed, PR opened as draft, since
plan approval and kept current by every lane-merge push) — `finalize`
archives the plan to `completed/` on the branch, so the squash merge carries
it and nothing is committed to the base afterwards, then completes that
publication by flipping draft → ready; any lane still carrying
a deferred cleanup is surfaced to the user with its worktree path and branch
name.

## Asking the user

The planner asks instead of guessing. Open questions and a read-back of the
ask ("here is what I think you asked", one line per deliverable, tied to the
user's dated words) live in one questions file beside the plan:
`proposals/<slug>-MM-DD-YY.questions.md` before approval, `questions.md` in
the plan's dir after (`plan-lifecycle.sh` knows the `questions` kind; it is
removed at archive with the other records). Every question has one shape:
plain words, blocking or not, 2 to 3 options each saying what happens, with
the planner's guess marked "current guess", apart from "recommended". The
planner may ask at any step; a blocking question comes back at once with no
draft. It breaks the ask into the smallest pieces first, then joins them
into lanes. Whenever the planner returns, and after every plan review round,
dae puts every open question to the user as a wizard (one shared "ask the
user" step), copies each answer verbatim into the run's ask file, and sends
the path to the planner. A wizard answer returned as skipped is asked again
in a fresh wizard, never recorded as skipped. In a live run the main session
writes each ask to `<run-dir>/asks/<number>.md`; no subagent may. The plan check
reads the read-back from the questions file.

The orchestrator keeps one asked / done / open table per run, in the `Progress
table` section of the run's progress log. No run makes a page of its own. Where
the project's [status page](#status-page) is on, the run also has a tab there.

The plan check runs on every plan, live plans at the lowest rigor included,
and on diagnose and sync reports before their gates (a report is checked for
the parts its kind needs instead of the build-plan layout).
`validate-report.sh --kind plan-review` refuses a round with no
`### Four questions` section answering all four with yes or no; the default
kind is unchanged, so `plan-lifecycle.sh adopt` still accepts older plans.

## Gates

All judgment gates (plan, code and PR review) follow one round rule: a gate
comes to the user after 3 rounds, or sooner when a round's count of blocking
problems did not go down from the round before (the earliest such stop is
after round 2). Each visit to the user restarts the count at 3. They write
their verdict rounds to committed report files in the plan's own dir —
`<plans-dir>/<slug>-MM-DD-YY/<kind>.md`; a pre-approval plan-review round
goes to `proposals/<slug>-MM-DD-YY.plan-review.md` beside the proposal and
moves in at promotion (per the `run-artifacts` rule — the verdict vocabulary
`ready | tentative | rejected` is enforced by
`report-verdict.sh`/`validate-report.sh`, and the loop history is readable
from the file), and return envelope verdicts. `review-code` runs once — after
EVERY builder lane has merged, over the whole assembled implementation, never
scoped to a single lane. The code and PR
gates' `next` carries a kickback reason code: `impl-wrong` → redispatch the
lane; `plan-wrong` → message the warm planner; `map-wrong` → re-run `explore`,
then the planner — the redispatched worker gets the report PATH, never a
paraphrase. Cheapest sufficient re-entry always. The PR gate runs on EVERY
run, mandatory, before `push-pr --stage finalize`: the whole branch-vs-base
diff against the plan/ticket as amended (plans are amendable at any stage;
gates re-read the file at verdict time). A rejected verdict offers replan /
rebuild / leave the PR as a draft (+ `comment-pr` posting the report),
`(Recommended)` per its kickback code.

## Documentation dispatch

Per `artifact-locations`, setup resolves `CLAUDE_DOCS_DIR` — always a local
path — and the ship stage always records by dispatching the
**`documenter`** agent, which runs **`document-local`**
(mirror/symlink rules per `doc-format`). The optional `CLAUDE_DOCS_PUBLISH`
names a separate publish target; publishing is a **CI job on merge**, never a
run stage. When `CLAUDE_DOCS_PUBLISH` is set, `confluence-mode.md` governs
requirements capture up front, persisted as
`proposals/<slug>-MM-DD-YY.story.md`, the plan dir's `story.md` after
promotion; large artifacts go to Google Drive per `external-storage-cap`.
**`document-confluence`** is a manual/recovery sync that mirrors the local
docs tree to Confluence — never a record stage, never a source of truth.

## Status page

`status-page` is its own skill: one shared Claude artifact page per project,
titled `Agent work: <repo folder name>`. It works outside dae too: any session
can run it by hand. dae loads it only where the page is on
([`CLAUDE_STATUS_PAGE`](conventions.md#the-status-page-setting)) or the user
said yes for one run. The skill never decides that itself. If the artifact tools
are missing it says so in one line and the work goes on.

**What the page shows.** An overview tab: waiting on you (with open questions),
running now, overlap, next up, recently done (the 10 newest) and saved for
later. Then one tab per run: name, PR, branch, stage, last update, the asked /
done / open table, what waits on you, and the paths it changes. The page only
reads. Its data is in the page's own database, so updating never republishes it.

**Four actions.**

| Action | Does |
|---|---|
| `open` | Finds the page (link in `<docs-root>/README.md`, then the title among the user's own artifacts), else publishes `page.html` and declares the database. It never deletes a page without a yes. |
| `update` | Writes this run's record, `runs/<run-name>`, with the version it read, so another session's change is not overwritten. |
| `compare` | Returns the other runs whose paths overlap this run's. |
| `remove` | Takes the run's tab off. Adds a "recently done" line only when the work merged. |

**Tab name**, in this order: the text after the last `|` in the chat's title
(`Dae Games | ToB` gives `ToB`), also after a PR opens; else `#<pr>`; else the
run name (the branch without `<type>/`, or a chat run's report folder name).

**Overlap.** Two runs overlap when a path of one equals a path of the other, or
is a folder that holds it (whole segments: `src/a` does not hold `src/ab`). The
page puts an `overlap` badge on both runs and names the shared paths. Where the
page is on, dae also runs `compare` once a run has its plan (before the approval
question, after an adopted plan, after a plan change, and for each new phase of
a live run) and tells the user. It is a warning and never blocks.

**In a dae run** the page id is in the log's `Status page` section. After the
merge, `cleanup-merged` returns `status-tab-remove-pending: <page id>
<run-name>` and the main session removes the tab. The page stays. A chat run
removes its own tab once it has answered.

## Hooks & scripts

Bash, applying to a **consuming** project, not to `agentic` (except
`sync-install.sh`):

- Helpers (invoked, never wired): `workflow-setup.sh` (worktrees; types
  `feature|bug|hotfix|docs|sync`; `--parent` children; `--reuse` resume; a new
  parent or child branch is cut with `--no-track`, so it has no upstream and a
  bare push can never target the base),
  `resolve-config.sh` (CLAUDE_* chain; its `env`-block parser is string- and
  brace-aware, so values containing `{}` such as `{port}` resolve), `resolve-type.sh` (the only reader of
  the type table `workflows.yaml`; prints resolved axes as `KEY=value`,
  including `PATIENCE` on runs with a `code` phase; a row's `ship` cell is a
  `|`-separated allowed-value list, first = default — `publish | chat` /
  `chat | publish` here, a bare value where the row is fixed),
  `resolve-anchor.sh` (per-item `--against` anchor resolution to typed
  pointers; all-or-nothing), `remove-lane.py` (Python; removes one finished
  builder lane's worktree and branch, never with force. It takes one path and
  goes ahead only for a registered `-l<n>` worktree in the workflows folder
  whose parent worktree is there, whose commits are all in the parent branch,
  whose `git status` is empty, and whose exit report says `status: success` and
  is newer than the worktree and the lane binding. Otherwise it prints the
  reason and changes nothing. The settings `allow` list holds the call, so it
  does not prompt; the `ask` entry for `git worktree remove` stays),
  `mark-syllabus.sh`, `verify-scope.sh`,
  `save-setting.sh` (in the `dae` skill's `scripts/` folder; `save-setting.sh
  <name> <value>` sets one `env` key, as a string, in the main checkout's
  `.claude/settings.local.json` and writes no other file, also when run from a
  worktree. It takes six names: `CLAUDE_STATUS_PAGE` and
  `CLAUDE_GH_AUTO_DELETE` (`true` or `false`), `CLAUDE_DOCS_DIR`,
  `CLAUDE_PROJECT_PLANS_DIR` and `CLAUDE_WORKFLOWS_DIR` (a path), and
  `CLAUDE_DOCS_PUBLISH` (a publish target). It refuses any other name,
  `CLAUDE_BASE_BRANCH` and `CLAUDE_HOTFIX_MAIN_AUTHORIZED` included; any other
  argument count; an empty value or one with a line break; a value
  `resolve-config.sh` does not read back as given; `CLAUDE_WORKFLOWS_DIR` while
  the repo has a linked worktree; and a settings file that git does not ignore,
  is a symlink or not a regular file, or is not a JSON object with an object
  `env`. A refusal leaves the file as it was. It also refuses in a submodule, a
  separate git dir or a bare repo, where a saved value would never be read. One line in `permissions.allow`,
  `Bash(~/.claude/skills/dae/scripts/save-setting.sh:*)`, lets it run without a
  prompt when written exactly that way. dae calls it only for
  `CLAUDE_STATUS_PAGE`),
  `verify-run-scope.sh` (whole-run diff vs the union of exit reports, at the
  PR gate; symlinks whose target resolves inside the docs root, doc-format's
  mirror links, are harness-owned), `plan-lifecycle.sh` (every plan move:
  `promote | archive | supersede | reopen | locate | check | adopt`; `archive`
  refuses a plan that didn't ship), `report-verdict.sh` (the only writer of a
  verdict round), `validate-report.sh` (caller-side report schema check; `--kind review|exit|race`),
  `base-race-check.sh` (`scan | record | covers | lane-merge`: the mechanical
  half of the race check, below),
  `resolve-scratch.sh` (the `ship: chat` scratch-dir resolver; delegates the
  configured rung to `resolve-config.sh`),
  `sync-install.sh` (this repo → `~/.claude`, deletions included; run by hand
  from the main checkout after a PR merges and `cleanup-merged` runs, per the
  project rule `source-push-sync`; it refuses anything that is not exactly
  GitHub's `main`, see "The lock on `~/.claude`" below). This repo lands like
  every other: a `<type>/<name>`
  branch, a draft PR from `push-pr`, a user squash merge. The `push-main` skill
  is gone. `plan-lifecycle.sh promote | archive | supersede` take `--commit`,
  which commits exactly the paths the subcommand moved or removed in the same
  call (the commit message is `chore(plans): <subcommand> <id>`, with no
  trailer), so the tree is parent-tree-guard-clean at once. A refused
  `--commit` leaves the move staged and uncommitted. `supersede` of a proposal
  also removes its `.spec.md`, `.plan-review.md` and `.story.md` siblings. The
  dae promote steps and `push-pr --stage finalize` (archive) use `--commit`.
  `plan-lifecycle.sh` and `workflow-setup.sh` exit with a usage error when a
  value-taking flag is the last token, instead of looping.
- Push policy is driven by the resolved base branch (`CLAUDE_BASE_BRANCH`
  chain), not by a hard-coded `dev`. `push-policy` names it as the integration
  branch and PR target, forbids any direct push to `main`, `dev` or the resolved
  base, and applies the merge-commit rule for a separate `main` only where the
  resolved base is not `main` and a separate `main` exists.
  `branch-squash-guard.sh` denies a `git push` to those branches, in a repo with
  a `dev` branch and one without, and allows any other branch (the
  `CLAUDE_HOTFIX_MAIN_AUTHORIZED` escape does not lift the push ban).
  `worktree-reminder.sh` names the resolved base. `workflow-setup.sh` without
  `--parent` fetches `origin/<base>` and cuts the branch from it, leaving the
  local base ref alone; with no `origin` or a failed fetch it warns and cuts from
  the best ref it has. With `--parent <type>/<name>` and no `--type`, the child
  takes the parent's type, and a differing explicit `--type` is a usage error.
- `branch-squash-guard.sh` finds the real git subcommand by skipping global options (`-C`, `-c`, `--git-dir`, `--work-tree` and the rest, also in `=` form), and judges a push inside a subshell, a command substitution, a wrapper (`env`, `timeout`, `nice`, `nohup`, `setsid`, `stdbuf`, `time`, `command`) or `bash -c` text the same way. A force push, or a push that names the base, `main` or `dev`, is denied even when the repo cannot be read. On `main`, a Write to an untracked file under `<checkout>/.artifacts/reports/` is allowed, so a chat run can save its notes there; every other write on `main` stays denied. The "finishing a merge" exception now looks in the command's real folder, which closes the old `cd` squash gap. `tests/lib/git-push-forms.tsv` lists the forms the tests run, as a Claude payload and as an Antigravity payload.
- Run markers. `scope-writes.sh`, `parent-tree-guard.sh` and `workflow-diff-check.sh` walk up from the working folder to find a run. Once the walk has left a linked worktree, they ignore the main-checkout marker of a chat run (`dae-run-detect.sh` holds the check, and a submodule does not count as a linked worktree). A chat run creates a `.live` file in its notes folder, and `resolve-scratch.sh --release <notes-folder>` removes it. When `resolve-scratch.sh` creates the marker, it first writes `.artifacts/scratch-baseline`: one `<content hash> <absolute path>` line for each file that `git status` shows as dirty (an empty or absent hash is skipped), and adds a `baseline-sha256: <sha256 of that file>` line to the marker. In the `scratch` role, `parent-tree-guard.sh` does not flag a dirty path whose current hash equals its baseline line, but only if the baseline is a regular file (not a link) and its sha256 matches exactly one `baseline-sha256:` line in the marker; otherwise it judges every path as before. A marker that already exists never gets a new baseline. `--release` removes the baseline together with the marker. When no other run is live, the same call removes `.artifacts/progress-log.md`, but only if its first line is the chat-run heading. The notes are never removed.
- `sync-install.sh` run from an outdated copy hands over to the repo copy. It does so only on `main` in the main checkout, when the repo copy matches the last commit, and once (`SYNC_INSTALL_HANDED_OVER=1`). Range mode also installs any source file the install lacks and prints `RESTORED`, even for a file outside the range, so a file removed by hand from the install comes back. It loads the whole script before acting and installs by temp file and rename. `agent-specific/claude/hooks/*` and `agent-specific/claude/rules/*` map to the Claude target only.
- The eight Claude-only hooks (`art-approval-guard.sh`, `art-approval-record.sh`, `confirm-check.sh`, `confirm-record.sh`, `dae-run-record.sh`, `install-lock.py`, `lane-bind-on-launch.sh`, `prose-question-guard.sh`) live in `agent-specific/claude/hooks/` and install flat to `~/.claude/hooks/`. `lane-artifact-shell-guard.sh` allows one exact absolute-path `git mv` of the recorder to that folder and nothing else new.
- `pgrep-loop-guard.sh` (`agent-agnostic/hooks/`, wired in Claude `PreToolUse` on `Bash` and `Monitor`, and in Antigravity's `bash-guards`) denies a `while` or `until` loop that runs `pgrep -f` or `--full`: that form matches the loop's own shell, so the wait never ends. One-shot `pgrep -f`, `pgrep` without `-f`, `for` loops, quoted text and heredoc bodies pass. In-place `sed -i` and `awk -i` (and their `--in-place` forms) are in `permissions.deny` on Claude and denied by `agy-permissions.sh` on Antigravity. `builder`, `coder` and `contract-tester` are told to change files with Write or Edit only and never to wait with a `pgrep -f` loop.
- `cleanup-merged` never deletes a remote branch itself. It resolves
  `CLAUDE_GH_AUTO_DELETE` (default `false`) through `resolve-config.sh`: when
  true it checks with `git ls-remote --heads origin <branch>` that the remote
  branch is gone and asks nothing; otherwise it returns
  `remote-delete-pending: <branch>` and the main session asks the user through
  `AskUserQuestion` before running `git push origin --delete`. Those four delete
  patterns are on the `ask` list in `settings.json`, not `deny`. A run with a
  tab on the status page gets `status-tab-remove-pending` back. After a
  confirmed merge it lists the merged plan's `## Post-landing checks` to the
  user.
- Guard timeouts: every `PreToolUse` guard in `settings.json` runs as
  `guard-run.sh <guard> [args]`, which stamps a begin and an end file per
  `tool_use_id` under `${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit/<session>/` and
  passes the guard's exit code, stdout and stderr through. `guard-audit.sh`, on
  `PostToolUse` for Bash, the Write family and Agent, and on `Stop`, reports a
  guard that began and never ended (killed by its timeout, which fails open) and
  exits 2 naming the guard and command. A payload with no `tool_use_id` passes
  through unaudited; stamps are pruned after a day.
- `dae-run-detect.sh` (sourced, never wired) is the one definition of "this is a
  dae run": a linked worktree under the resolved `CLAUDE_WORKFLOWS_DIR` of its
  main checkout, on a `<type>/<name>` or `<type>/<name>-l<n>` branch. The
  progress log is not needed for detection, so deleting `.artifacts/` does not
  turn the write guards off, and an ordinary linked worktree outside the
  workflows dir still gets no opinion. `scope-writes.sh`, `parent-tree-guard.sh`
  and `workflow-diff-check.sh` source it.
  It also holds the `dae_run_*` helpers for the per-session run record
  (`${XDG_RUNTIME_DIR:-/tmp}/dae-run/<session_id>`, mode 700, read as absent
  after 12 idle hours) and the dirty-file snapshot (`dae_seed_baseline`) that
  `resolve-scratch.sh` also uses. `dae-run-record.sh` (Claude-only, `PostToolUse`
  on Bash) is the only writer of a record. `look-only-shell-guard.sh` (wired,
  `PreToolUse` on Bash, `onFailure: block`) judges look-only sessions.
- Agent identity: the acting role comes from the hook payload's
  harness-supplied `agent_type` (`planner`, `builder`, `coder`,
  `contract-tester`, `documenter`, `committee`); no recognized `agent_type` in a
  linked parent is the orchestrator, and the main checkout is `scratch`. No hook
  reads `.artifacts/dae-role`, `workflow-setup.sh` has no `--set-role` and seeds
  no role file, and the dae skill files carry no role flip. Inside a lane child
  the structural lane scope wins: `documenter`, `planner` and `committee` resolve
  to builder there (the more restrictive of `agent_type` and the lane derivation
  wins), and the two `resolve_role` copies in `scope-writes.sh` and
  `parent-tree-guard.sh` stay byte-identical. A `builder`, `coder` or
  `contract-tester` Write-family call outside a lane worktree is denied, except
  the bound builder's own contract and exit report in the parent's run dir. The
  per-role path rules are unchanged, except that a lane also refuses a changelog
  outside the docs root. `--worktree none` no longer exists, and a
  main-checkout `builder` is no longer accepted; the `ship: chat` scratch dir is
  unchanged.
- The plan gate and the guard-hook warning: the planner puts a big heading plus
  a `> [!WARNING]` alert listing every subphase whose file scope includes a hook
  script or a settings file before the syllabus. `validate-plan.sh` check 12
  fails a plan with such a subphase when the warning is missing or names a
  subphase that does not exist. The dae plan gate shows the warning first and
  asks for authorization of those edits as its own tagged question
  (`[plan-gate plan=<path>]`) before `approve`; `plan-gate-warning.sh`
  (`PreToolUse` on `AskUserQuestion`, unwrapped, never blocks) prints a yellow
  ANSI warning as a `systemMessage` naming those subphases. `plan-format`
  defines an optional `## Post-landing checks` section outside the syllabus and
  Specs table, where any check that can only pass after landing and install is
  written.
- `smart-test.sh` classifies an extensionless file by its shebang (python or
  node) and applies the matching test requirement. A Go, Python or
  JavaScript file inside the session's temporary folder
  (`${TMPDIR:-/tmp}/claude-<user id>`, links resolved) needs no test; a test
  that does sit beside it still runs (for JavaScript, only with a `package.json`
  that has a test script above it). `smart-lint.sh` runs
  `shellcheck` on a written `*.sh` file at `CLAUDE_HOOKS_SHELLCHECK_SEVERITY`
  (default `error`) when it is on the PATH, and prints one install hint without
  failing when it is not.
- `validate-report.sh --kind exit` accepts a `## Files touched` section whose only
  bullet is `- none`; `verify-scope.sh` and `verify-run-scope.sh` read it as
  zero claimed files. A missing section still fails.
- `push-pr` consumes the `open-draft` confirmation only after the push and
  `gh pr create --draft` succeed, and the `finalize` confirmation only after
  `gh pr ready` succeeds. `builder.md` tells builders to prove a red run with a
  temporary WIP commit, never a bare `git stash`.
- `smart-test.sh` (`settings.json`) is configured by env:
  `CLAUDE_HOOKS_TEST_TIMEOUT` (seconds, default 300, `0` disables) kills a
  hung run's process group with TERM, then KILL after
  `CLAUDE_HOOKS_TEST_KILL_GRACE`. In JS package mode it runs only related
  tests (`vitest related --run` or `jest --findRelatedTests`, chosen by
  `select_js_related_runner`), falling back to the full suite when no runner
  is found. Its hook `timeout` in `settings.json` (660) must exceed modes ×
  (`CLAUDE_HOOKS_TEST_TIMEOUT` + `CLAUDE_HOOKS_TEST_KILL_GRACE`) = 2 × (300 + 3)
  = 606; raising either default or adding a mode means raising the hook
  timeout too. `tests/hook-registrations.test.sh` asserts the inequality.
  In Go mode it runs `go test` from the nearest `go.mod` walking up from the
  changed file, bounded at the repo root, so nested modules (such as
  a module in a subdirectory of a repo with no root `go.mod`) are tested instead of failing with
  "cannot find main module". `workflow-diff-check.sh` resolves its Go test
  directory the same way. The Go probe captures `go test` output to a file,
  as real runs do, so a snap `go` wrapper that breaks with file stdout fails
  loudly instead of silently.
- Every `PreToolUse`, `PostToolUse` and `Stop` handler in `settings.json`
  carries an explicit `timeout` (seconds): 30 for the quick guards, 60 for
  `parent-tree-guard.sh`, 120 for `pr-ready-hygiene-guard.sh`, 120 for
  `art-approval-guard.sh` on Bash (30 on the file tools), 300 for
  `smart-lint.sh`, 660 for `smart-test.sh`, 600 for `workflow-diff-check.sh`.
  No handler is `if`-narrowed. The three Bash guards,
  `scope-writes.sh`, `parent-tree-guard.sh`, `lane-artifact-shell-guard.sh` and
  every `Stop` hook are unscoped by design (guards must see every call; an `if`
  on `Stop` stops the hook running); `smart-lint`, `smart-test`
  and `lane-bind-on-launch` are unscoped because `if` does not match their calls
  (see `known-issues.md`). `install-lock.py check` (`SessionStart` and `Stop`,
  30) has no `if` either. The test pins this.
- `pr-ready-hygiene-guard.sh` (`PreToolUse` on Bash) gates the draft-to-ready PR
  flip. It judges each PR the command names, never the cwd branch. Each target
  (number, URL or branch, plus any `-R`/`--repo` value) is resolved through `gh`
  to its repo, head commit and base. It then picks one of two scans:
  - **Local full scan** (attribution in the PR title, body and diff, plus the
    comment checks): only when the origin repo matches the target repo, a
    worktree sits at the PR's head commit, and `origin/<base>` is present there.
    It runs `check-diff-hygiene.sh --base origin/<base> --repo-dir <worktree>
    --pr <n> --gh-repo <owner/repo> --scope all`.
  - **Remote scan** (attribution only, no checkout; comment checks need a local
    tree): every other case. It runs `check-diff-hygiene.sh --remote --pr <n>
    --gh-repo <owner/repo>`.

  The guard fails closed. A missing scanner, an unresolvable PR (including `-R`
  or `--repo` with no value), a parser failure (the parser must print its `done`
  sentinel) or a scanner exit of 2 all block. Only a clean scanner exit lets the
  command through; `--help` and `--undo` forms carry no target and pass.
  Scanner flags: `--gh-repo <owner/repo>` points every `gh` call at that repo (a
  `HOST/OWNER/REPO` value passes through unchanged); `--remote` selects the
  attribution-only scan and requires `--pr` and `--gh-repo`; `--scope comments`
  is rejected with it. With `--pr`, a failed `gh` lookup now exits 2 instead of
  skipping the PR text.
  Parsing is default-deny. **Detection** runs on a quote-stripped copy of the
  command (backslash-newline joined first, then `"`, `'` and `\` removed): the
  guard engages only when that copy holds, as separate tokens, `gh` (or a `$VAR`
  or backtick token in that position), then optionally `-R <repo>`/`--repo
  <repo>`, then `pr`, then `ready`. A command with no such token sequence, such
  as `echo already done`, `grep -n ready file`, or a heredoc commit message that
  says "ready for review", exits 0 without parsing. When the command runs a
  script file by path (`bash f`, `sh f`, `source f`, `./f`) the file's text, up
  to 1 MiB, gets the same test, and a flip found there blocks with "write the
  flip plainly". A command that triggers is then tokenized and must be exactly
  one of two shapes:
  - **Shape 1, scanned.** A plain flip, optionally after a leading
    `cd <dir> &&`, with redirections (which are dropped, so they are never taken
    as the PR selector), chained only to read-only `gh pr view` or to further
    plain flips (joined by `&&`, `||` or `;`). Each flip is resolved and
    scanned, in the directory the `cd` selected.
  - **Shape 2, passes.** One mention command from the allowlist (`echo`,
    `printf`, `grep`, `rg`, `git commit`, `git log`, `gh pr create`/`edit`,
    `progress-log.sh`), optionally chained to read-only `gh pr view`. The
    command has no `$`, backtick, unquoted backslash, unquoted `#` or newline,
    and no structural character outside quotes (an unquoted `|`, single `&`,
    `(`, `)`, `{`, `}` or here-document).
  - **Everything else that triggers blocks** with "write the flip plainly".
    That includes prefixes and wrappers (`env`, `sudo`, `timeout`), shells and
    `eval`, pipes, substitutions, and any second command beside a mention.

  Accepted limits:
  - Deliberate run-time assembly of the flip (substitution, brace expansion,
    ANSI-C quoting, globs, split variables) is not defeated. It is covered by
    the auto-mode classifier and the no-routing-around-guards rule, not by this
    guard.
  - `rg --pre`, and any allowlisted command that runs another program.
  - A file written in one call and run in a later one is invisible to a per-call
    guard.
  - A flip written with `-R`/`--repo` still reaches the parser and is blocked
    even on a clean diff (see `known-issues.md`).
  - A script file over 1 MiB or one that does not exist at the named path is
    not read.
  - `cd` is followed only as a leading `cd <dir> &&`; `cd -`, `pushd`,
    subshells and `git -C` are not.
  The installed copies under `~/.claude/hooks/` change only when
  `agent-agnostic/hooks/sync-install.sh` is run after merge.
- `art-approval-guard.sh` (`PreToolUse` on Bash, and on the file-write tools to protect the store) and
  `art-approval-record.sh` (`PostToolUse` on `AskUserQuestion`, main session only) back the
  `no-unrequested-art` rule. The guard blocks a commit, push, `gh pr create` or `gh pr ready` that
  carries a new or changed image the user has not approved. On a commit it checks the staged images;
  on a push or PR call it checks every image added or modified since the merge base with
  `origin/<base>`. Deletions, renames, copies and any file version already in `origin/<base>`
  history pass. The guard reads all images in one batched git call (100,000 images in about 7
  seconds), always writes the blocked files to a list file under `~/.cache/art-approval-lists/`, and
  prints the count, the command that makes a picture of them (`art-preview.py`), and the question
  to ask: `[art-ok manifest=<list> sha256=<hex>]`. Images that replace committed ones are named, with
  no cap, in a `.changed.txt` file beside the list. A path with a newline, or a list that cannot be
  written, falls back to the older `[art-ok files=...]` question. The recorder stores the sha256 of
  each file (from the list, pinned by its checksum, or from `files=`) in `~/.claude/art-approvals/`
  only when the answer to a tagged question is exactly `Approve art`; there is no cap on the list.
  An approval covers those bytes only and does not expire. `art-preview.py` shows the user a
  picture of the existing images first: in the chat for 1 or 2 sheets, as a temporary artifact page
  for 3 or more. If `origin/<base>` does not resolve, images already in any origin ref pass; with
  no origin ref at all, the branch is compared with the local base branch. The first push of the
  base branch itself still needs approval for every image. The guard fails closed, and it also
  blocks a command that writes an image and commits it, or runs a script or merge and then pushes:
  run those as separate commands. Details are in [`agent-agnostic/hooks/README.md`](agent-agnostic/hooks/README.md).
- `build-dispatch.md` step 5 runs `git -C <parent> status --porcelain` after each
  lane-child removal; a non-empty result stops the schedule as an unclaimed write.
- Wired: `workflow-diff-check.sh` (`Stop`, global via `settings.json`;
  self-scoped to a dae run's own parent worktree via the same parent-worktree
  marker walk as its two neighbors below — inert everywhere else, including
  inside a lane child; it takes changed files against the run's `- Base:` line,
  else the resolved base branch (`origin/` copy first), checks only uncommitted
  files when neither exists, and runs nothing for a session whose run record is
  look-only), `scope-writes.sh`
  (`PreToolUse`; per-role write-scope guard — the orchestrator is denied
  everywhere except this run's own gate reports (`*-review.md`/
  `sync-report.md`) under the resolved plans dir, its own run dir's
  `explore-map-*.md` and, main session only, `asks/<number>.md`, and a committee's own `claims-c<n>.md`/`accepted.md`/
  `reverify.md`; nothing under the docs root, self-configured from a
  parent-worktree marker — no env var; a builder's allowance to write its own
  lane's contract and exit report is keyed on `agent_type=builder` plus the
  `agent_id` bound to that lane in `.artifacts/lanes/<lane-id>.agent`, never
  on cwd; the same bound builder may also write any file below its own
  `<run-dir>/notes/<lane-id>/`, judged on the resolved path, so `..` and
  symlinks cannot reach `lanes/<lane-id>.agent`, and no other role, lane or
  bare `notes/` target is allowed), `lane-bind.sh` (records the lane-to-`agent_id` binding) and
  `lane-bind-on-launch.sh` (`PostToolUse` on `Agent`; binds the launched
  builder's `agent_id` from the dispatch prompt's `lane-id:`/`run-dir:` lines,
  acting only on launches from the main session, i.e. `agent_id` absent; exit
  2 on a bind failure, and, inside a dae build run, on a builder launch it
  cannot bind because the prompt lacks `lane-id:`/`run-dir:` or the run dir has
  no `progress-log.md`), `builder-launch-guard.sh` (`PreToolUse` on `Agent`;
  denies such a `builder` launch up front, so the backstop above only matters
  when this guard timed out; a build run is a linked parent worktree holding
  `.artifacts/progress-log.md`),
  `confirm-record.sh` (`PostToolUse` on `AskUserQuestion`; writes the user's
  answer to a `[confirm action=… repo=… branch=… pr=… run-dir=…]`-tagged
  question as `<run-dir>/confirmations/<action>.json`, only for a main-session
  payload with no pre-filled answers and a run dir holding `progress-log.md`),
  `confirm-check.sh` (invoked by `push-pr`, never wired; passes once for a
  fresh, matching, approved, unconsumed record whose `tool_use_id` and answer
  appear in the real session transcript it locates by `session_id`; the action
  is a parameter, so `comment-pr` can adopt it; the recorder reads the real
  answer from the hook payload's `tool_response` dict `{questions, answers}`,
  and the check refuses a record whose original `tool_use` input already
  carried `answers`, or whose `tool_use` is missing from the transcript;
  residual gaps: the record is hard to forge but not fake-proof against an
  agent with a shell, since one interpreter call can write the record through
  a built path and append a matching line to the transcript; no harness hook
  stops an unconfirmed `git push`, `gh pr create` or the draft-to-ready flip,
  the gate being `push-pr`'s own marked `confirm-check.sh` blocks; the
  text deny stops harmless commands that merely mention `confirmations`;
  `finalize` pushes stragglers before it checks the confirmation; a
  standalone `comment-pr` has no run dir to hold a record, so where one lives
  there is open),
  `lane-artifact-shell-guard.sh` (`PreToolUse` on
  `Bash`; denies shell writes to lane contracts/exit reports and, for every
  caller, to a run's `.artifacts/progress-log.md` (and the chat-run marker
  `<repo>/.artifacts/progress-log.md`) — the deny names `progress-log.sh
  --set|--append <run-dir> <section> <text>` as the only mutation path, reads
  and `progress-log.sh` calls stay allowed — and subagent
  `lane-bind.sh` calls, pointing at the Write tool — builders write those
  files with Write/Edit at absolute paths; it denies shell writes to
  `.artifacts/notes/l<n>/...` for every caller in the same forms (redirect,
  `tee`, `cp`/`mv`, `sed -i`, `$VAR` paths, interpreter text), reads stay
  allowed; it also denies destinations built
  from variables or expansions (`$R/...`, `~`, `$(...)`, backticks) whose tail
  is a lane-file shape, relative destinations are resolved through a
  tracked in-command cwd (seeded from the payload `cwd`, updated by `cd`/
  `pushd`, reset by `popd`, `cd -` and `cd ~`, subshell-scoped); `2>&1`,
  `>&2`, `1>&2` and a `$VAR` target that does not name a `lanes/` or
  `confirmations/` path under `.artifacts/` are allowed; an interpreter
  one-liner (`python3 -c`, `perl -e`, `node -e`, `ruby -e`), a heredoc fed to an
  interpreter and a script file run by path (`bash f`, `python3 f`, `./f`) are
  read, and denied when the text names `progress-log.md` or a lane artifact
  path (a `$VAR` path with no `.artifacts/` that ends in `progress-log.md`,
  `contracts/l<n>.md` or `reports/l<n>-exit.md` is still denied, see
  `known-issues.md`); for every caller it also denies any
  command off its read-only allowlist whose text names `confirmations` or
  `confirm-record` (a read-only command may carry a redirect only to
  `/dev/null` or a single-digit or `-` fd duplication, and `-c` on a word in
  the allowlist; `git -c`, `--config-env` and `--exec-path` are never
  read-only; `bash -n`/`sh -n` of any script
  (it never executes) is skipped per segment, off after `-c`, `-s`, `-O`,
  `-o` or a long option, and `+n` cancels `-n`; a script run by path is
  not scanned when it is a regular file inside the repo toplevel whose
  `git hash-object --no-filters` bytes equal its blob at the merge-base with
  `origin/HEAD` (else `origin/main`), checked under one 10 second budget that
  falls back to scanning); it also denies shell writes by
  `builder`, `coder` and `contract-tester` agents into a marked linked
  parent worktree), `parent-tree-guard.sh`
  (`PostToolUse` on `Bash`, on `Stop` and, in credit-only mode, on
  `Write|Edit|MultiEdit`, timeout 60; the credit mode records an
  `agent_type` `planner` or `documenter` agent's own writes and never denies;
  a Bash call that names a run parent worktree outside its cwd root (absolute,
  `~/` or `$HOME/` form, ending at a path boundary) also scans that worktree:
  credit-only for `planner` and `documenter` (never exit 2, never a `deny`
  line, an existing `deny` stands), full judgment for the orchestrator (no
  `agent_type`), skipped for `builder`, `coder`, `contract-tester` and
  `committee`, so a planner's spec edit made from outside the worktree is no
  longer blamed on the orchestrator's next call;
  catches Bash-side product writes a
  `PreToolUse` hook can't see; a plans-dir file is judged once, by the role
  active when it appears, and that verdict sticks to its content hash in
  `.artifacts/plans-ledger` — so a planner's proposal or a gate report is
  never re-flagged under the next role, and a denied edit is never laundered
  by a later role while its bytes stay in the tree (once the path is back at
  its HEAD state, gone or the same bytes, the guard writes a `clear` line and
  the next change is judged fresh by its own role; hiding a file from git
  clears nothing); a denial that comes from the ledger says so in its message, naming
  the plans-ledger, rather than blaming the current role; ledger `src` lines
  are role-tagged and inherited under `plans_root`, so a moved plan keeps its
  approval), `branch-squash-guard.sh`
  (`PreToolUse`; enforces the squash-only branch policy per `push-policy`, the
  merge check and the push check below).

## The lock on `~/.claude`

Agents can't edit the installed files. The way in is a change that is on
agentic's GitHub `main`. A locked file that changes anyway is put back and the
user is told. What gets past this is listed in
[`known-issues.md`](known-issues.md).

### How it works

1. **Deny list.** Claude Code refuses the edit tools, and the simple shell writes
   it can read, on the locked places.
2. **Install.** `sync-install.sh` runs only from `main` in the main checkout.
   Except with `--check`, it fetches, and refuses unless `HEAD` equals
   `origin/main`, the two source folders (`agent-agnostic/`, `agent-specific/`)
   hold nothing uncommitted, untracked or ignored, and no link in them has
   another name than `README.md`. For `~/.claude` it calls `install-lock.py`
   before and after copying, under one lock file, and the script records the
   installed commit and the file list.
3. **Check.** `install-lock.py check` runs when a turn ends and when a session
   starts. It compares each installed file's git checksum and can-run flag with
   the recorded commit. A changed or missing file is put back. A new file in
   `rules/`, `skills/`, `hooks/` or `agents/` is moved aside. At a session start
   it also says when a merged change is not installed yet (from what was last
   fetched; it never fetches or installs).
4. **Branch guard.** `branch-squash-guard.sh` checks where a PR goes before an
   agent merges it, and who pushes what.

The script's notes are in `~/.claude/install-lock/`: the record, the changed
copies (`changed/<date-time>/`), the last good `settings.json` with up to five
older ones (`own/`), and the messages. Copies of the settings are readable only
by the user. A message shows at once, and one from the end of a turn is given to
Claude again at the next session start. An install that breaks off leaves an
`unfinished` note; until an install succeeds, only a damaged or missing settings
file is repaired.

A linked `README.md` in the source folders installs as a real file. The check
treats it like any other installed file: it puts it back from the link's target
in the recorded commit.

Before an install replaces or deletes a file, `keep_user_files` in
`sync-install.sh` runs `install-lock.py keep`, for the Claude target only. A file
or link that is neither the recorded version nor the new one is copied to
`install-lock/changed/` and named. This covers single files and skill and agent
folders, also after an install that broke off. If the copy fails, that file or
folder is not replaced and the install fails.

- Your own files and links inside a skill or agent folder are carried over into
  the new one, also when agentic removes that folder.
- A file, link or folder of yours where agentic now ships a file in such a folder
  is copied, then replaced. So is a single file or link at a name agentic ships.
- A file added to such a folder after the first install does not stay there. The
  check moves it to `install-lock/changed/`.

`settings.json` is merged, not replaced. `install-lock.py begin` copies the whole
file to `install-lock/changed/` before an install when the check could not vouch
for it: an earlier install broke off, there is no record, the recorded commit
can't be read or is not on `main`, agentic's `settings.json` at that commit is
missing or can't be read, or the file changed during the check. If that copy
fails, the install stops before it installs anything.

### Locked places

| Place in `~/.claude` | Agents' edits refused | Checked |
|---|---|---|
| `hooks/`, `agents/`, `rules/` | yes | put back |
| `skills/` | yes | put back, except `skills/synced` and `skills/.trash` |
| `settings.json` | yes | safety parts put back |
| `CLAUDE.md`, `commands/` | yes | told once, not put back, older copy kept |
| `settings.local.json`, `art-approvals/`, `projects/**/*.jsonl`, `install-lock/` | yes | no |

Memory notes, plans, jobs and plugins are not locked.

### `settings.json`

| Part | At the check | At an install |
|---|---|---|
| `permissions.deny`, `permissions.ask` | agentic's list | agentic's list |
| `permissions.allow` | agentic's lines return, added lines stay | the same |
| `hooks` | events agentic sets go back, other events stay | the same |
| `disableAllHooks: true`, `defaultMode: "bypassPermissions"` | removed | removed |
| any other key | left alone | the user's choice stays; a value the user never changed follows agentic |
| file damaged or gone | last good copy returns, damaged file kept, user told | the same, then the install goes on |

Without a last good copy a damaged file is left as it is, and an install stops.
A missing file is then made from agentic's copy at an install.

**Repair.** No hook can run in a session that started with a damaged or missing
settings file. If Claude shows "Settings Error", ask Claude to run
`~/.claude/hooks/install-lock.py check`. The user's own settings come back, if
there is a last good copy. Installing agentic again repairs it too.

### Merge check

An agent's `gh pr merge` must be `--squash` and name its PR. The guard asks
GitHub for the target and refuses `main`, `dev` and the project's base branch.
It also refuses when it can't check: no PR named, a variable as PR or repo, an
unknown option or folder, two merges in one command, `GH_REPO=` or `GH_HOST=` in
front, or `gh` missing, failing or slow (10 seconds). The hotfix escape does not
lift this. The base branch is read from the local folder and may come from a
machine-wide setting: if that says `dev`, a repo whose base is `develop` is
covered only if its own settings say so. A child lane's `git merge` is not
touched. The GitHub merge tool and the app's "merge when ready" switch are
denied.

The guard drops redirects and `#` comments when it reads a command, for all its
checks.

### Push check

| Who | May push |
|---|---|
| main session | as before: anything but `main`, `dev` and the base |
| helper of type `general-purpose` (the publisher's type) | only the branch checked out where the push runs, or in the `git -C` folder |
| any other helper, or one with no type | nothing |

`push-pr` pushes as `git -C <worktree> push origin <branch>:<branch>`. A wrong
folder is refused when the branch is named; a bare `git push` pushes whatever
branch its folder has. The five GitHub tools that write to branches are denied
for every session: push files, create or update a file, delete a file, create a
branch, update a PR's branch.

### What holds each promise

| Promise | Held by | Text behind it |
|---|---|---|
| edit tools don't change locked places | block: 11 deny entries | `source-push-sync` |
| a locked file from agentic is put back, a new one moved aside, the user told | hook: `install-lock.py` | none |
| a change to the user's `CLAUDE.md` or commands is kept and told once | the same hook | none |
| safety parts of the settings come back | hook and install script | `source-push-sync` |
| the user's own settings and "always allow" clicks survive | the settings merge in `install-lock.py` | `source-push-sync` |
| a changed or unknown file is copied before an install replaces it | install script: `sync-install.sh` and `install-lock.py` | none |
| settings copies stay private | the script's file modes; block on `install-lock/` | none |
| "turn all hooks off" is undone | install script (the hook can't run while hooks are off) | none |
| a damaged settings file is repaired | hook and install script | none |
| the same, in a session that started with it | text only until the next install | the repair command above |
| only GitHub's `main` is installed | install script refuses; the hook puts back other copies | `source-push-sync` |
| a merged change is not forgotten | hook says so at session start | none |
| the install is then run | text only | `source-push-sync` |
| no agent merge into a restricted branch | hook: `branch-squash-guard.sh`; block: 2 entries | `push-policy` |
| helpers don't push | hook: `branch-squash-guard.sh` | `push-policy`, `push-pr` |
| no agent uses the branch-writing GitHub tools | block: 5 entries | none |
| agentic's `main` changes only through a PR | GitHub's own protection | `push-policy` |
| builders and coders don't write docs | hook: `scope-writes.sh` | the agents' files |
| the user's `CLAUDE.md` and commands stay out of this repo | text only: a reworded line would pass a compare | review gates |

## Naming

The orchestrator gets the shortest name (`/dae`); the old entry points (`/dev`,
`/map`, `/sync-status`, `/diagnose`) are deleted — `/dae --type` covers them. Forks keep
guarded generic names (`explore`) or verbose collision-free ones
(`init-workspace`, `review-code`, `push-pr`, `review-pr`).
