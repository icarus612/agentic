# Antigravity Port Architecture

All Antigravity-specific runtime wiring lives under `agent-specific/antigravity/` and installs only on `sync-install.sh --agy` (never to `~/.claude/`). Claude Code hooks, skills, agents, and `agent-specific/claude/settings.json` stay untouched.

## Components

- **`agent-specific/antigravity/hooks/agy-hook-adapter.sh`**: Translates Antigravity hook payloads (`hookEventName`, `toolCall.name`, `toolCall.args`, `cwd`, `conversationId`, `transcriptPath`, `continuationActive`) into Claude Code's native hook schema (`tool_name`, `tool_input`, `cwd`, `session_id`, `transcript_path`, `stop_hook_active`, `agent_id`, `agent_type`), executes the wrapped hook in `cwd` with any extra arguments preserved, and converts stdout/stderr/exit codes into strict per-event Antigravity protojson (`SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`).
- **`agent-specific/antigravity/hooks/agy-permissions.sh`**: Matches `run_command` and `default_api:run_command`, reads `.toolCall.args.CommandLine` and top-level `.cwd`, and enforces the deny/ask/allow command policy.
- **`agent-specific/antigravity/hooks/agy-confirm-check.sh`**: Antigravity counterpart to `confirm-check.sh`. Verifies `[confirm action=... repo=... branch=... pr=... run-dir=...]` approvals directly from Antigravity's `transcript.jsonl` (`PLANNER_RESPONSE` `ask_question` call + subsequent `GENERIC` `DONE` response) and records consumed step keys under `<run-dir>/confirmations/agy-consumed.json`.
- **`agent-specific/antigravity/hooks/agy-agent-register.sh`**: Maps subagent `conversationId` → `agent_type` in `<run-dir>/lanes/agy-agents.json` (and delegates `--lane l<n>` to `lane-bind.sh`) so `scope-writes.sh`, `parent-tree-guard.sh`, and `lane-artifact-shell-guard.sh` receive accurate agent identity.
- **`agent-specific/antigravity/hooks/agy-session-check.sh`**: Runs `sync-install.sh --check --agy` on `SessionStart` and injects drift warnings as a `systemMessage`.
- **`agent-specific/antigravity/hooks.json`**: Wires `SessionStart`, `PreToolUse` (`run_command`, `write_file|edit_file` + IDE write names, `invoke_subagent`, and `ask_question` for `plan-gate-warning.sh`), `PostToolUse` (including `guard-audit.sh`), and `Stop` with `guard-run.sh` timeout auditing and matching timeouts.
- **`agent-specific/antigravity/rules/antigravity-runtime.md`**: Always-on AGY rule covering tool/path mappings, `define_subagent` bootstrapping from `~/.gemini/config/agents/*.md`, `Workspace: "inherit"` worktree preservation, and `agy-confirm-check.sh`.
- **`agent-specific/antigravity/skills/agy-parallel-waves/`**: `run_workflow` scripts (`committee_wave.py` and `builder_packet_wave.py`) for parallel `committee` fan-out and blind `coder` ‖ `contract-tester` packet waves.

See [`antigravity-known-items.md`](antigravity-known-items.md) for runtime caveats, structural limits, and follow-up Claude/boundary cleanup items.
