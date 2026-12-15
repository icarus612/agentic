# Spec: remove-dev-server-hook

### Ask of record

**12-14-26** — copied verbatim from the ask file `/home/icarus64/.cache/dae/asks/dev-server-rethink-12-14-26.md`. Its dated entries are the user's own words; its "What the orchestrator took this to mean" and "Facts gathered" sections are the relaying session's. This run is item 3 of that interpretation ("Agentic removes the shared hook"); items 1 and 2 are other runs.

```text
# Ask of record: dev-server hook rethink (12-14-26)

Context: during run E's plan gate (mythic-made shared-dev-server-12-14-26), the user questioned the value of the workflow-dev-server hook. Verbatim user messages, in order:

**12-14-26** — "Explain what this shared hook Even does how does this work for other repose with a server or projects that are only servers or for something like the games mono repo?"

**12-14-26** — "But how is it deciding this? Does it require a package.json?"

**12-14-26** — "So mythic-made could just set it to be pnpm run instead of adding the website filter or whatever its doing?"

**12-14-26** — "What if one of the things you're editing is the backend? Then having me start the backend service doesn't work. What's the point of this script anyway?"

**12-14-26** — "I'm just trying to figure out the value of this hook though. Both inside and outside of mythic made what is the value of this hook? Can you figure out when this hook was created and the conversation that happened around it? It's probably from a long time ago, but I want to understand because as it currently stands, this hook doesn't seem very useful. I just want to understand why you can't just run this normally, and why it needs an auto startup. I could see how an auto startup would be useful but in a half-baked form like this I don't see any value you're basically saying it can't handle things unless that thing uses dynamic ports, correct? Is there a way to run this in a vm? Or something like a VM where it can run on a single port without blocking other things trying to run the same thing."

**12-14-26 — decision (AskUserQuestion: direction)** — "Plan this as a feature prepsal, and dont land e. Remove the existing week version though too."

## What the orchestrator took this to mean

1. **Feature proposal (agentic, plan only):** per-worktree isolated runtime. Each build worktree runs its project's normal start command inside a container (Docker/Podman), using the app's usual ports inside its own network namespace. A name-based local router (e.g. `<worktree>.localhost`) exposes every worktree through one host port. A worktree can optionally get its own backing services (database, cache), so backend work can be verified too. The design must stay stack-neutral, and a project with no web server (for example a Godot game) simply opts out. Deliver it as a proposal for the user to review; nothing is built from it in this step.
2. **Run E does not land the swap.** Instead, mythic-made removes its own `workflow-dev-server.sh`, the hook wiring in `.claude/settings.json`, and the rule and docs that describe it. It does NOT add `CLAUDE_DEV_SERVER_*` config.
3. **Agentic removes the shared hook** `agent-agnostic/hooks/workflow-dev-server.sh`: its settings wiring (both Claude and Antigravity), tests, README and docs entries, and its install copies through the normal sync.

## Facts gathered (12-14-26)

- mythic-made's first version is commit `b2916521` (08-23-26), "auto-start website dev server for new workflow worktrees". Its stated reasons: a per-worktree port so several worktrees coexist; builder lanes skipped; the admin backend only probed, never started (`medusa develop` needs Postgres+Redis and a gitignored `.env`). That session's transcript is no longer on disk.
- The shared copy was added to agentic as commit `a861ce5` (11-22-26), plan `project-plans/completed/generic-dev-server-hook-11-21-26.md`. The ask was "fix it in agentic then" and "Move into agentic", triggered by an orphaned server after cleanup.
- No repo sets `CLAUDE_DEV_SERVER_CMD` today. Checked: daedalus-games, daedalus-mono, triple-m, mythic-made.
```

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | `agent-agnostic/hooks/workflow-dev-server.sh` no longer exists in the repo. | `met` |
| S2 | `agent-specific/claude/settings.json` parses as JSON and has no hook entry that names `workflow-dev-server`: the PreToolUse `guard-run.sh … --hook-pre-remove` entry, the PostToolUse Bash entry and the PostToolUseFailure `--hook-post-failure` entry are gone, the then-empty `PostToolUseFailure` key is gone, and every other hook entry is unchanged. | `met` |
| S3 | `agent-specific/antigravity/hooks.json` parses as JSON and has no `workflow-dev-server` group; its other nine groups are unchanged; no file under `agent-specific/antigravity/` names the hook. | `met` |
| S4 | `tests/workflow-dev-server.test.sh` is deleted, and `tests/hook-registrations.test.sh` no longer expects any `workflow-dev-server` entry and passes. | `met` |
| S5 | The Antigravity adapter's generic contract cases (payload translation, cwd lift, argument forwarding) survive in a test file that does not name the removed hook, and that test passes; the dev-server-specific cases are gone. | `met` |
| S6 | `agent-agnostic/hooks/resolve-config.sh` is byte-identical to the base (it has no `CLAUDE_DEV_SERVER_*` handling; its generic env parsing stays), and `tests/resolve-config-precedence.test.sh` cases 21 and 28 use a neutral key name and pass. | `met` |
| S7 | `agent-agnostic/hooks/README.md` has no `workflow-dev-server.sh` section and no `CLAUDE_DEV_SERVER_*` config table, and `agent-agnostic/AGENTS.md` does not mention the hook. | `met` |
| S8 | Under the docs root, `docs/workflow-dev-server.md` is deleted; the `docs/README.md` map row, the `docs/pipeline.md` bullet, the `docs/known-issues.md` "workflow-dev-server hook limits" entry and its S33 post-landing bullet are removed; the generic `resolve-config.sh` mawk-only limit is kept as its own entry; `docs/changelog` gets a new entry while its existing lines stay unchanged. | `met` |
| S9 | `git grep -n -I -e workflow-dev-server -e CLAUDE_DEV_SERVER` over the whole repo (including `tool-based/`) returns no hit outside `project-plans/completed/`, `docs/changelog` and this run's own plan and spec, with the grep's exit status checked and a positive control that hits. | `met` |
| S10 | The plan's Post-landing checks give exact steps that (a) remove both install copies of the script through a range sync, (b) remove the live `~/.claude/settings.json` `PostToolUseFailure` entry the settings merge cannot delete, and (c) list and stop any still-running server recorded in a `.artifacts/dev-server.pid` file. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-14-26 | Record 12-14-26: S1-S7 | met on l1-exit.md evidence: hook script, settings and hooks.json wiring, tests, hooks README and AGENTS index removed; hook-registrations 121/0, agy-hook-adapter 8/0, resolve-config-precedence 61/0, spec-format 21/0; resolve-config.sh diff vs main empty |
| 12-14-26 | Record 12-14-26: S8 | met: docs/workflow-dev-server.md deleted; README row, pipeline bullet, known-issues entry and S33 bullet removed; mawk-only limit kept as own entry; suite count 76; new changelog entry, old lines untouched |
| 12-14-26 | Record 12-14-26: S9 repo-wide grep after docs edit | met: git grep -n -I -e workflow-dev-server -e CLAUDE_DEV_SERVER outside project-plans and docs/changelog printed nothing, exit 1; positive control: docs/changelog still hits (3 lines) |
| 12-14-26 | Record 12-14-26: S10 post-landing items | met on plan text: Post-landing checks give range sync, live ~/.claude/settings.json PostToolUseFailure hand removal, stray .artifacts/dev-server.pid server stop. Items themselves are POST-LANDING, run after merge, not done in this run |
| 12-14-26 | Record 12-14-26: reviews | plan-review r1 tentative; code-review r1 tentative, 2 non-blocking findings; hooks.json-command-exists absence-check idea recorded in docs/known-issues.md, not taken |
