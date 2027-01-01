# Conventions

The authoritative spec for the library's file formats, plus the
meta-conventions that apply to the repo itself. The root
[`AGENTS.md`](../AGENTS.md) carries the short index version that ships as
payload.

## `domain:` — the only classifier

Every skill and rule declares exactly one classifying field. Its value is what
the thing is bound to, and that decides where it installs:

- **`domain: universal`** — bound to nothing. Every orchestrator, every generic
  phase skill, every always-on rule. Installs at **user level** (`~/.claude/`
  or `.agent/`).
- **`domain: <tech>`** — bound to one technology or service (`svelte`,
  `tailwind`, `typescript`, `django`, `godot`, `medusa`, `confluence`, …).
  Installs at **project level**, with the project that uses that tech.
- **`domain: <project-name>`** — bound to one project (`mythic-made`, …). Its
  brand tokens, its own directory layout — content that can never be reused.
  **This repo never contains it**; it lives only in that project's `.agent/`.
  The value exists so project-local content is classified rather than
  unlabelled. If something carrying a project domain turns out to be a reusable
  pattern, promote it to a `<tech>` layer here and leave only the residue.

There is no `type:` field. It was removed because it could only ever restate
what the folder already said — and the folder does not survive the install,
which is flat (`skills/<name>/SKILL.md`). `domain:` is the one thing that does.

**Hard rule: no skill or rule may reference this repo's directory layout.**
They refer to each other by name and to bindings by `domain:`. Only the
`AGENTS.md` guides and this `/docs` tree describe the tree, because they never
leave the repo.

## Skill file format

One skill per directory: `skills/<name>/SKILL.md`, YAML frontmatter followed by
a body with a fixed section order.

```markdown
---
name: <kebab-name>
description: <when to use this — the agent matches the task against THIS line>
domain: <universal|svelte|django|…>      # what it's bound to; decides install target
rules: [<rule-name>, …]                  # the rules this skill depends on
model: <opus|sonnet|haiku>               # primary model the skill runs on
model-fallback: [<next>, …]              # ordered backups for tools that support them
---

# <name>
<intro paragraph>

## When to use
## Inputs            (fork skills only)
## How it works       (numbered steps)
## Hand-off / next
## Notes
```

A skill's body loads on demand — the model reads `description` to decide
whether to pull it in, so the description has to earn its tokens. Three
description conventions are load-bearing:

- **Orchestrators** say how to invoke them (`/dae`, `/orchestrate`) — the user-facing
  surface.
- **Universal phase skills** state the pipeline they belong to and who invokes
  them ("Part of the dae workflow, invoked by the dae orchestrator…"). Several
  are single words (`explore`); this guard is
  what keeps them from auto-firing on an incidental keyword match in the flat
  `~/.claude/skills/` namespace.
- **Tech skills** lead with the action (`write-svelte-component`,
  `run-godot-test`) — they *are* meant to match whenever their tech is in play,
  so they need no guard.

Optional frontmatter: `context: fork` (runs in an isolated subagent; inputs
arrive via invocation args only), `agent:` (a specific agent type for the
fork — either a built-in agent type or any custom subagent from
`.claude/agents/`).
A skill has no `hooks:` frontmatter of its own — Claude Code has no such
feature — so a skill cannot wire a hook directly; hooks wire only through an
agent definition's own `hooks:` frontmatter, or a settings file, per
`agent-agnostic/AGENTS.md`'s `hooks/` section. A skill may also carry sibling
detail files and a `scripts/` dir next to its SKILL.md — siblings load only
when the router activates them; scripts are run, never loaded.

## Rule file format

One rule per file: `rules/<name>.md`. Rules are always-on context, so they stay
short and frontmatter-light — no `model`, no selection step.

```markdown
---
name: <kebab-name>
description: <one-line summary>
domain: <universal|svelte|django|…>
---

# <Rule title>
<the rule, in a sentence or two>
```

The 18 universal rules: `artifact-locations`, `ask-via-wizard`, `caveman-activate`, `doc-format`,
`minimal-code-comments`, `model-policy`, `no-attribution-trailers`, `no-unrequested-art`,
`optional-inputs-are-not-dead-code`, `plan-format`, `push-policy`, `respect-versions-and-conventions`,
`run-artifacts`, `shell-discipline`, `spec-format`, `tech-agnostic`, `test-scope`, `verify-dont-assume`.

- **`ask-via-wizard`**: a question that needs an answer or a choice goes through the AskUserQuestion wizard (or the harness's structured-question equivalent), never as prose. Terse voice changes the style of prose, not the channel a question takes. The Stop hook `prose-question-guard.sh` enforces it.
- **`no-unrequested-art`**: never draw, redraw or alter an image unless the user asked for that exact thing, and new or changed image bytes need the user's approval before a commit or push. The user is first shown a picture of the images, never path names. The approval is an `AskUserQuestion` with one option labelled `Approve art`, tagged with the list question the guard prints (`[art-ok manifest=<list file> sha256=<hex>]`, no cap on the list; `[art-ok files=...]` still works), and it covers those exact bytes only. The hooks `art-approval-guard.sh` and `art-approval-record.sh` enforce it.
- **`caveman-activate`**: always-on terse replies, vendored from Caveman v5.1.0 (`src/rules/caveman-activate.md`). `/caveman off` turns it off for one session. It writes no hook and no `settings.json` key, and Remote Control is unaffected.

Tech-bound rules live with their layer
(`use-runes` → svelte, `typescript-strict` → typescript,
`external-storage-cap` → confluence, …).

## Worker return envelope

Every worker agent and fork skill that reports back to an orchestrator returns
the SAME envelope, defined once, here:

```
status:    success | blocked | needs-input | failed
artifacts: [<path>, …]        # what was written to disk — the real deliverable
next:      <recommended next step, or a kickback reason code at a gate>
blockers:  [<blocker>, …]     # empty when none
```

followed by a worker-specific body (a digest, never the artifact's content —
artifact-on-disk, pointer-in-envelope). Adopters: the `builder` exit report
(persisted to the run dir and validated by `validate-report.sh --kind exit`, which requires a `## Tests` section of `ran:`/`skipped:` lines),
the `planner` return, the `explore` map summary, all three review-gate
verdicts (`review-plan`, `review-code`, `review-pr` — whose `next` carries the
kickback reason code `plan-wrong | map-wrong | impl-wrong | needs-input`), and
diagnosis investigation subagents (body fields: `root_cause`, `evidence`,
`likelihood`, `ease`, `proposed_fix`, `files`). A worker inventing its own
report shape instead of this envelope is a convention violation.

## Run artifacts & verdict reports

Defined by the `run-artifacts` rule. Three homes: **committed plan records**
inside the plan's own dir (`<plans-dir>/<slug>-MM-DD-YY/` — the spec of record
`plan.md`, its sibling `spec.md` (what is made: Ask of record, Specs, Rounds, per `spec-format`), plus records named for their kind alone: `story.md`,
`plan-review.md`, `code-review.md`, `pr-review.md`, `race-review.md`, `sync-report.md`; there is
no `diagnosis` kind — a diagnose run's ranked report IS its `plan.md`), and
the **gitignored run dir** `<workflows-dir>/<name>/.artifacts/` — `.artifacts/`
at the root of the run's parent worktree, ignored via a committed `.artifacts/`
entry and removed with that worktree by post-merge cleanup — holding
`progress-log.md` (the orchestrator's live run state, rewritten in place,
never committed), `contracts/<lane-id>.md`, `reports/<lane-id>-exit.md`,
`notes/<lane-id>/` (a lane's own hand-off notes: written only by the bound
builder with the Write tool, shell writes denied; later lanes, the
orchestrator and gates may read it; never committed, never exit-report
evidence)
(lane ids are always `l1`, `l2`, … — the plan's numbered lanes — naming each
builder's branch `<type>/<name>-l<n>`, worktree, contract, and exit report;
the parent branch is plain `<type>/<name>`), `committees/<skill>/` (the
`committee` agent's member files and consolidated artifact at `rigor:
med|high` — layout owned by the `run-artifacts` rule, not restated here), and
the `explore` fork's map (`explore-map-<scope-slug>-<MM-DD-YY>.md` — never the
plans dir); and the **scratch dir** `CLAUDE_SCRATCH_DIR`, where a `ship: chat`
report run's artifacts land in place of a run dir it has none of — layout and
resolution owned by `run-artifacts` and `artifact-locations`, not restated
here.

Review reports append one `## Round <n>` section per gate iteration. The
verdict vocabulary is enforced by scripts, not prose: `report-verdict.sh` is
the only writer of a round header (`verdict: ready | tentative | rejected`;
`next: proceed | impl-wrong | plan-wrong | map-wrong | needs-input`) and
`validate-report.sh` is the caller-side check (enums, cross-field rules,
finding-count consistency). A report that fails validation is not a report.
`report-verdict.sh` also takes optional `--base-sha <sha> --head-sha <sha>`
(40-hex, both or neither), which add `base:`/`head:` lines to the round
header; `review-pr` passes them so a passing round records the merge-base and
head it actually judged. `validate-report.sh --kind race` checks a
`race-review.md` round (`result: clean | hit | ineligible`), which is written
only by `base-race-check.sh record`, never by hand.
Kickbacks pass the report PATH — the findings file is the hand-off, never a
paraphrase of it.

## Model policy

Every skill declares `model:` plus an ordered `model-fallback:` ending in
`gemini-pro` (the cross-vendor backstop):

- **Orchestration/planning** (`dae`, `orchestrate`, the `planner` agent) → `opus →
  sonnet → gemini-pro`.
- **Everything else** → `sonnet → gemini-pro`.

Declarative intent — each tool honors what it can. Claude Code reads only the
single `model:` value and ignores `model-fallback:`. When executing on Antigravity, the cross-platform model mapping is:

- `opus` → `pro`
- `sonnet` → `inherit`
- `haiku` → `flash_lite`

## Artifact locations (for consuming projects)

Defined by `artifact-locations`, and load-bearing for how the documentation
phase behaves in any project that adopts this library:

| Artifact | Default | Config var |
|---|---|---|
| Docs | root `/docs` | `CLAUDE_DOCS_DIR` — always a local path; `document-local` records here, always |
| Docs publish target (optional) | unset | `CLAUDE_DOCS_PUBLISH` — an Atlassian wiki URL or `confluence:SPACE[/Parent]`; publishing is a CI job on merge, never a run stage |
| Implementation plans + their committed records | root `/project-plans/` — `proposals/` → `<slug>-MM-DD-YY/` → `completed/`, per `plan-format` | `CLAUDE_PROJECT_PLANS_DIR` |
| Workflow worktrees | root `.workflows/` (gitignored, branch `<type>/<name>`) | `CLAUDE_WORKFLOWS_DIR` |
| Scratch dir (a `ship: chat` report run's artifacts — no worktree, no run dir) | see `run-artifacts` / `artifact-locations` | `CLAUDE_SCRATCH_DIR` |

Config vars are set in a project's own `.claude/settings.json` `env` block. This
repo has none, so this `/docs` tree uses the plain defaults.

### The status page setting

`CLAUDE_STATUS_PAGE` says whether dae uses the project's
[status page](pipeline.md#status-page): `true`, `false`, or unset. dae reads it
from two files only: the main checkout's `.claude/settings.local.json` (this
computer) and `.claude/settings.json` (pushed with the repo). The local value
wins. A value from any other file, the user's own `~/.claude/settings.json`
included, counts as unset. A set value is followed by every type of run.

While it is unset, and the artifact tools are there, dae asks once in the run:

- **Most runs** offer yes or no, for this repo or only on this computer, with
  "yes, for this repo" recommended. The answer is saved on this computer at
  once. "For this repo" also adds the value to `.claude/settings.json` through
  the run's own PR.
- **Runs that cannot change the repo's settings** (docs, sync, published prove,
  a diagnose run with no cause picked, a build that reuses an approved plan)
  save it here and say it is not in the repo yet.
- **Map, analyze and chat-only prove runs** ask for that one run only. The
  answer is never saved or recorded.

The repo mentions the page only when the pushed value is `true`: then the record
stage adds an "Agent work page" link to `<docs-root>/README.md`. When the pushed
value is `false` or unset, that line is removed (`analyze` and `prove` leave
this to the next run that updates docs). A local `false` over a pushed `true`
leaves the readme alone.

## Plan format

A plan is identified by `<feature-slug>-MM-DD-YY` and moves through a
lifecycle: an unapproved proposal is `proposals/<slug>-MM-DD-YY.md`, its
pre-approval records (`<slug>-MM-DD-YY.plan-review.md`, a
`confluence-mode.md` run's `<slug>-MM-DD-YY.story.md`) sitting beside it as
dotted siblings, with its spec as `<slug>-MM-DD-YY.spec.md`; at approval it is promoted to its own dir
`<slug>-MM-DD-YY/` as **`plan.md`**, the siblings moving in under bare kind
names; at `push-pr --stage finalize`, on the branch before the PR goes
ready, ONLY `plan.md` and `spec.md` archive to `completed/<slug>-MM-DD-YY.md` and `completed/<slug>-MM-DD-YY.spec.md` — the rest
of the dir is removed, git history keeps the records, and the squash merge
carries the archive, so nothing is committed to the base after a merge. The
standing file `proposals/unfinished-items.md` (one line per unfinished item
that has no plan) is never promoted or archived. An
archived plan is closed; follow-ups are a new run, or a plan-less fix branch
with a changelog entry. A superseded or abandoned plan never
enters `completed/`: it is deleted, and the successor plan's Goal & scope
names what it supersedes and why. Every move goes through `plan-lifecycle.sh`
(`promote | archive | supersede | reopen | locate | check | adopt`), never by
hand — `archive` refuses a plan whose syllabus says it didn't ship.

Structure: phase syllabus first — title-only, one nested checkbox per
subphase under its phase header (every phase decomposes into
`<phase>.<subphase>` entries), with optional `(after: <ids>)` dependency
and numbered `(lane <n>)` annotations that let the `dae` orchestrator dispatch parallel
builders; required sections — goal & scope, stack & MAJOR versions (with the
manifest each was verified from), conventions to enforce, subphase detail
blocks (each naming its file scope; independent lanes' scopes must be
disjoint), risks/open questions/decision points, skill mapping; a living
document (syllabus checked off per subphase — `archive` reads those ticks);
**never** time estimates. When `CLAUDE_DOCS_PUBLISH` is set, the `dae`
orchestrator also captures the story as `proposals/<slug>-MM-DD-YY.story.md`
(verbatim ask, narrative, acceptance criteria, Jira keys), which becomes the
plan dir's `story.md` at promotion.

## Antigravity Adoption

Consuming projects adopting Antigravity should create an `.agents/GEMINI.md` file that references their existing `.claude/` tech layers. Do not attempt to sync or duplicate files between `.claude/` and `.agents/`; instead, reference the existing source of truth.

## Tool-specific files and neutral wording

- Shared rules, skills and agents (`agent-agnostic/`) use neutral terms for tool names (ask the user, launch a worker, stop the agent). Each tool has one translation file that defines every term: `agent-specific/claude/rules/claude-runtime.md` and `agent-specific/antigravity/rules/antigravity-runtime.md`. Install paths keep their `~/.claude/...` text, so every command on Claude's permission list stays as listed. The Antigravity file translates the paths.
- A hook that needs a single tool's payload or paths lives in that tool's folder (`agent-specific/<tool>/hooks/`). Only a hook that works unchanged on both tools goes in `agent-agnostic/hooks/`. The `domain:` values `claude-code` and `antigravity` mark files bound to one tool.
- Every rule that installs to Antigravity starts with `trigger: always_on`, or `trigger: glob` with `globs:`. Claude ignores the line. A rule is at most 24,000 bytes. A `description` that holds a colon followed by a space is quoted.
- No `CLAUDE_*` setting name is renamed or removed.
- A test file the live shell guard refuses to run plainly is run with `tests/run-isolated.sh --sha256 <hash> <file>`, one file per command, with the approved hash. The `ran:` line records that hash. Do not use it for any other `bwrap` job. See [`antigravity-port.md`](antigravity-port.md).

## Contribution convention

- Edit **in this repo first**, never in `~/.claude/` — that's an install, not
  the source.
- A skill is bound to nothing (`domain: universal` → `agent-agnostic/`) or to exactly
  one tech (`domain: <tech>` → `tool-based/<tech>/`). There is no third option.
- Every skill declares `description`, `domain`, `model` + `model-fallback`, and
  `rules:`.
- Keep rules short and frontmatter-light — they're always-on context.
- Never let a skill or rule name a directory in this repo.
- A new `--type` row is judged against the four standing review rules in
  [`agent-agnostic/AGENTS.md`](../agent-agnostic/AGENTS.md#review-rules-for-future-types)
  — loops attach to axis values, never to type names; the seam rule; the
  carried invariants; `pipeline` is not an array. Not repeated here.
- Distribution is deliberately copy-paste, not symlinks or a setup script, so it
  behaves identically across platforms. (Hooks are the one automated path: Nix
  home-manager installs them to `~/.claude/hooks/`.)
