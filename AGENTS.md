# Agent instructions (index)

The library is split by **what a thing is bound to** — nothing, or one
technology. That single question also decides where it installs.

```
agentic/
├── AGENTS.md                  ← this file
├── agent-agnostic/            ← GLOBAL: bound to no technology (ENTRY POINTS, WORKERS, and forks/gates)
│   ├── rules/                 the always-on set (verify-dont-assume, push-policy, …)
│   ├── skills/                dae (/dae — router + workflow siblings), orchestrate (/orchestrate),
│   │                          pixel-art (/pixel-art, user-invoked, not dae; tool: pixel-art-builder),
│   │                          explore, init-workspace, review-plan/code/pr/race, document-local, push-pr
│   ├── agents/                planner.md (+ planner/plan-*.md modules), builder.md,
│   │                          coder.md, documenter.md, contract-tester.md, committee.md
│   ├── hooks/                 workflow-setup.sh, workflow-diff-check.sh, resolve-config.sh,
│   │                          sync-install.sh, scope-writes.sh, mark-syllabus.sh, mark-spec.sh, verify-scope.sh,
│   │                          smart-lint.sh, smart-test.sh, … (wired via settings.json)
├── agent-specific/            ← bound to ONE agent tool (never installs to ~/.claude as skills/rules)
│   ├── claude/                settings.json — versioned source of ~/.claude/settings.json (MERGED, not copied)
│   │   ├── hooks/             the Claude-only hooks: art-approval-guard.sh, art-approval-record.sh,
│   │   │                      confirm-check.sh, confirm-record.sh, dae-run-record.sh,
│   │   │                      install-lock.py, lane-bind-on-launch.sh, prose-question-guard.sh
│   │   └── rules/             claude-runtime.md
│   └── antigravity/           hooks.json, hooks/, rules/, skills/ — the Antigravity port
│       ├── hooks/             agy-*.sh adapters and guards, plus its own confirm-check.sh
│       ├── rules/
│       └── skills/
├── tool-based/                ← bound to ONE technology or service
│   └── <tech>/                svelte, tailwind, typescript, vitest, django, godot, confluence, …
│       ├── rules/
│       └── skills/
├── tests/                     ← plan-lifecycle.sh's fixture test (repo-root, D4)
├── .github/                   ← workflows/publish-docs.yml — canonical; docs→Confluence CI (no-op here)
└── scripts/                   ← pick-tests.py; publish-docs.yml symlinks → .github/workflows/
```

## `domain:` — the only classifier

Every skill and rule declares exactly one field, and its value is what the
thing is bound to:

| `domain:` | Bound to | Lives in | Installs to |
|---|---|---|---|
| `universal` | nothing — any project, any stack | this repo | **user level**: `~/.claude/` (Claude) or `~/.gemini/config/` (Antigravity) |
| `<tech>` (`svelte`, `django`, `medusa`, `confluence`, …) | one technology or service | this repo | **project level**: the consuming project's `.claude/` / `.agents/` |
| `claude-code` | the Claude Code tool (its hook payloads, paths, runtime) | this repo, `agent-specific/claude/` | `~/.claude/` |
| `antigravity` | the Antigravity tool (its hook payloads, paths, runtime) | this repo, `agent-specific/antigravity/` | `~/.gemini/config/` |
| `<project-name>` (`mythic-made`, …) | one project — its brand tokens, its layout | **that project only** | it's already there |

Everything in `agent-agnostic/` is `domain: universal` — it goes
in once, globally, and is available everywhere. Everything under
`tool-based/<tech>/` is `domain: <tech>` — it ships with the projects that
actually use that tech, discovered from real manifests, never assumed
(`tech-agnostic`).

`domain: <project-name>` is the escape hatch for what is genuinely irreducible —
a brand's colour tokens, a monorepo's own directory layout. **This repo never
contains it**; the value exists so project-local content is still classified
rather than unlabelled. If something with a project domain turns out to be a
reusable pattern, that's a signal to promote it to a `<tech>` layer here and
leave only the residue behind.

The install target is **flat** (`skills/<name>/SKILL.md`), so this repo's
folders do not survive it. That's the point of `domain:` — it is the only thing
that carries the binding once the tree is gone. **Nothing inside a skill or
rule may reference this repo's layout**; they refer to each other by name and
to bindings by `domain:`.

## The three kinds

- **Skills** — on-demand procedures, `skills/<name>/SKILL.md` (+ optional
  sibling detail files and a `scripts/` dir, loaded/run only when needed).
  Selected by `description` or an explicit `/name`, **never** by folder.
  - *Orchestrators* are invoked by the user (`/dae`, `/orchestrate`).
  - *Universal forks and gates* are invoked **by name by an orchestrator or
    worker**, so each description states the pipeline it belongs to — that
    guard is what stops single-word skills (`explore`) auto-firing on a stray
    keyword.
  - *Tech skills* **are** meant to match by description whenever their tech is
    in play; their names are verb-first (`write-svelte-component`).
  - *Worker agents* (`agents/*.md`) are not skills: they are spawned via the
    Agent/invoke_subagent tool by an orchestrator (or a builder), hold their own warm context,
    and return the shared envelope (`docs/conventions.md`).
- **Rules** — always-on constraints, `rules/<name>.md`, short and
  frontmatter-light. No selection step. If it must hold even when nothing was
  invoked, it's a rule. `domain: universal` rules are always on; `domain: <tech>`
  rules are on whenever that tech is in play. Skills name what they need in
  `rules:` frontmatter.
- **Hooks** — deterministic mechanical enforcement (shell, no model judgment).
  Agent-scoped hooks wire via an AGENT's `hooks:` frontmatter and run only
  while that agent is active — never a skill's: Claude Code has no such
  feature for skills, only for agent definitions and settings files. Global
  hooks wire via `settings.json` (`smart-lint.sh`, `smart-test.sh`,
  `workflow-diff-check.sh` — the last self-scopes to a dae run's own parent
  worktree via a marker walk, so it stays inert everywhere else despite being
  wired globally). Helper
  scripts (`workflow-setup.sh`, `resolve-config.sh`) sit in hook dirs to share
  the `~/.claude/hooks/` (or `~/.gemini/config/hooks/`) install path but are invoked explicitly, never wired.
  - **Where a new hook goes:** a hook that needs a single tool's payload or
    paths lives in that tool's folder (`agent-specific/claude/hooks/` or
    `agent-specific/antigravity/hooks/`); only a hook that works unchanged on
    both tools goes in `agent-agnostic/hooks/`. The Claude-only hooks are
    `art-approval-guard.sh`, `art-approval-record.sh`, `confirm-check.sh`,
    `confirm-record.sh`, `dae-run-record.sh`, `install-lock.py`,
    `lane-bind-on-launch.sh` and `prose-question-guard.sh`.

Litmus: *"must always hold"* → rule. *"how to do a job"* → skill. *"must happen
every time, mechanically"* → hook.

Guides: [`agent-agnostic/AGENTS.md`](agent-agnostic/AGENTS.md) (the dae pipeline,
the tier model, the workers, and the global layer), [`tool-based/AGENTS.md`](tool-based/AGENTS.md)
(the tech layers).

## Picking tests

This is this repo's selector for `test-scope`:
`python3 scripts/pick-tests.py --since <ref>`, or with file paths in place of
`--since <ref>`.

- It prints test files. Run each printed file with `bash <file>`; for one the
  shell guard refuses, see `docs/conventions.md` (the sealed runner).
- Copy each `skipped:` line it prints, as a bullet (`- skipped: ...`), into the
  run's test record (the exit report's `## Tests` section, or the progress log's
  `Tests` section).
