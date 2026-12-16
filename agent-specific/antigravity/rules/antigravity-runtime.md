---
name: antigravity-runtime
description: Antigravity-only runtime mapping for universal skills, dae worker subagents, worktrees, and push-pr confirmations.
domain: antigravity
trigger: always_on
---

# Antigravity Runtime Mapping

When executing skills or agents written with Claude Code terminology on Antigravity, apply these mappings automatically:

## Tool & Path Mapping

- `Bash` → `run_command`
- `Read` → `read_file`
- `Write` → `write_file`
- `Edit` / `MultiEdit` → `edit_file`
- `AskUserQuestion` → `ask_question`
- `SendMessage` → `send_message`
- `Agent` → `define_subagent` + `invoke_subagent`
- `TaskStop` → `manage_subagents` / `manage_task`
- `Skill` → `read_file` on `~/.gemini/config/skills/<name>/SKILL.md`
- `~/.claude/hooks/` → `~/.gemini/config/hooks/`
- `~/.claude/agents/` → `~/.gemini/config/agents/`
- `~/.claude/skills/` → `~/.gemini/config/skills/`
- Bare `mark-spec.sh` (e.g. in `pixel-art`) → `~/.gemini/config/hooks/mark-spec.sh`.

## Running Hook Scripts

The `run_command` sandbox cannot see `~/.gemini/config/hooks/` (exit 127, "No such file or directory").

1. Run every script under `~/.gemini/config/hooks/` with `run_command` and `BypassSandbox: true`, one script per call, the script as the first word, and nothing chained, piped or substituted into that call. This option is for these installed scripts only; some ask first.
2. If a required script cannot be run, stop and report it. Never write by hand a file that a script writes (a verdict round, a progress log, a spec status), and never report a review as done unless `validate-report.sh` passed.
3. A forked skill's launch prompt must carry points 1 and 2, because the worker does the running.
4. The first-run `go install` of private tools (the `pixel-art` skill) is the one other command that also needs `BypassSandbox: true`; it asks first.

## Shared Terms

- the question wizard → `ask_question`
- spawn the `<name>` agent → `define_subagent`, then `invoke_subagent`, then register it
- spawn ... in the background → `invoke_subagent`, which returns the `conversationId` while the worker keeps running; no extra option
- message the agent → `send_message`
- stop the agent → `manage_subagents`
- invoke the `<name>` skill → a fresh subagent if it says `context: fork`, else read its `SKILL.md`

## Bootstrapping `dae` Worker Agents

Antigravity does not auto-discover `~/.gemini/config/agents/*.md`. Before invoking any named worker (`planner`, `builder`, `coder`, `contract-tester`, `documenter`, `committee`) in a session:

1. Read `~/.gemini/config/agents/<name>.md` (stripping YAML frontmatter) and call `define_subagent`:
   - `EnableWriteTools: true` for all six roles
   - `EnableSubagentTools: true` for `planner`, `builder`, and `committee`
2. Launch with `invoke_subagent`:
   - Model mapping: `opus` → `pro`, `sonnet` → `inherit`, `haiku` → `flash_lite`
   - Always pass `Workspace: "inherit"` — never `"branch"` or `"share"` for `dae` lanes, because ephemeral workspaces are deleted on exit and break `workflow-setup.sh` git merge-back.
3. Immediately after `invoke_subagent` returns `conversationId`, register the worker so write-scope and parent-tree guards enforce role identity:
   ```sh
   ~/.gemini/config/hooks/agy-agent-register.sh --run-dir <abs-run-dir> --id <conversationId> --type <role> [--lane l<n>]
   ```
   Run it with `run_command` and `BypassSandbox: true`. Pass `--lane l<n>` for every `builder` so `lane-bind.sh` binds `lanes/l<n>.agent`.
4. For `committee` fan-out or a `builder`'s parallel `coder` ‖ `contract-tester` packet wave, prefer the `agy-parallel-waves` skill (`run_workflow` scripts).

## Skills marked `context: fork`

Do not read these skills in your own session. Launch a subagent with `Workspace: "inherit"` whose prompt gives the skill's path, the arguments and the report path; wait for it; read only its result. A guard denies the read in the main session.

- `review-plan`
- `review-code`
- `review-pr`
- `review-race`
- `explore`
- `push-pr`
- `comment-pr`
- `cleanup-merged`
- `init-workspace`

## `push-pr` Confirmation Verification

`confirm-check.sh` verifies the user's `ask_question` approval directly against Antigravity's `transcript.jsonl`.
