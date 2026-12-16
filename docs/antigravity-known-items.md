# Antigravity Port — Remaining Known Items, Caveats & Follow-Ups

Things to know when running `agentic` on Antigravity, plus the follow-up boundary cleanup parked outside PR #9 so PR #9 makes zero edits to Claude Code.

---

## 1. Antigravity Runtime Caveats & Structural Limits

### Subagent identity & lane binding (`agy-agent-register.sh`)
- Antigravity's `PostToolUse` hook payload does not include tool results (`tool_response`), and hook stdin omits `agent_type` / `agent_id` (only `conversationId` is sent).
- Because of that, `lane-bind-on-launch.sh` cannot capture `invoke_subagent`'s returned `conversationId` automatically.
- **How it works instead**: `agent-specific/antigravity/rules/antigravity-runtime.md` instructs the orchestrator to call `~/.gemini/config/hooks/agy-agent-register.sh --run-dir <abs> --id <conversationId> --type <role> [--lane l<n>]` right after `invoke_subagent` returns. `agy-hook-adapter.sh` then injects `agent_type` and `agent_id` for registered subagents only (leaving both omitted for the main orchestrator so `builder-launch-guard.sh` still enforces orchestrator launches).
- **Caveat**: Enforcement depends on the orchestrator running `agy-agent-register.sh` rather than a `PostToolUse` hook.

### `git worktree remove` still prompts on lane cleanup
- `agy-permissions.sh` returns `{"decision": "ask"}` for `git worktree remove*`.
- Even though `allow-workflow-cleanup.sh` is wired on `run_command`, a later `"allow"` does not override an `"ask"` from `agy-permissions.sh`, so removing a lane-child worktree (`-l<n>`) still prompts once. This fails safe (prompts rather than bypassing).

### `prose-question-guard.sh` is unwired on Antigravity
- `prose-question-guard.sh` reads Claude Code's `Stop` payload (`last_assistant_message`) and Claude's JSONL transcript looking for `AskUserQuestion`.
- It is intentionally omitted from `agent-specific/antigravity/hooks.json`; the `ask-via-wizard` rule remains advisory on Antigravity until an AGY-specific `Stop` check is added (if desired).

### `art-approval-guard.sh` and `art-approval-record.sh` are unwired on Antigravity
- Antigravity's `PostToolUse` payload has no tool results, so `art-approval-record.sh` could never record an approval.
- Wiring only the guard would block every new image with no way to approve it, so neither hook is in `agent-specific/antigravity/hooks.json`.
- The `no-unrequested-art` rule remains advisory on Antigravity.

### Worker agent discovery & worktree isolation
- Antigravity does not auto-discover `~/.gemini/config/agents/*.md`. Before launching `planner`, `builder`, `coder`, `contract-tester`, `documenter`, or `committee`, the session must register them via `define_subagent` per `antigravity-runtime.md`.
- Always keep `Workspace: "inherit"` for `dae` lanes and `agy-parallel-waves` scripts. Antigravity's `"branch"` and `"share"` workspaces are ephemeral and deleted on agent exit, which breaks `workflow-setup.sh` git merge-back.

### `pixel-art` skill on Antigravity
- Works end-to-end (PNG inspection works natively with `read_file`, and `branch-squash-guard` now fires on `write_file` / `edit_file`).
- Two small runtime details (covered in `antigravity-runtime.md`):
  1. First-run `go install` of the private `pixel-art-builder` repo needs `BypassSandbox: true`.
  2. Invoke `~/.gemini/config/hooks/mark-spec.sh` explicitly if `~/.gemini/config/hooks` is not on `PATH`.

### `statusline.py` activation
- `sync-install.sh` installs `statusline.py` to both `~/.claude/hooks/` and `~/.gemini/config/hooks/`, and wires Claude Code automatically via `agent-specific/claude/settings.json`.
- Because `sync-install.sh` does not modify `~/.gemini/antigravity-cli/settings.json`, enable the footer once inside `agy`:
  ```text
  /statusline ~/.gemini/config/hooks/statusline.py
  ```

---

## 2. Follow-Up Cleanup for Claude Code & Repo Boundaries

Left untouched in PR #9 to guarantee zero changes to Claude Code. Because `~/.claude/hooks/` is flat, moving these files in a follow-up PR keeps the installed `~/.claude/` tree byte-for-byte identical while cleaning up the source boundary.

### A. Move Claude-only hooks out of `agent-agnostic/hooks/` → `agent-specific/claude/hooks/`
These hooks rely on Claude-only payloads or transcript paths and cannot run on Antigravity:
1. `confirm-record.sh` — reads Claude `PostToolUse` `tool_response.answers`
2. `confirm-check.sh` — hardcodes `~/.claude/projects/*/<session>.jsonl`
3. `lane-bind-on-launch.sh` — reads Claude `PostToolUse/Agent` `tool_response.agentId`
4. `prose-question-guard.sh` — reads Claude `Stop` `last_assistant_message` and `AskUserQuestion` JSONL
5. *(Optional)* `claude-install-drift.sh` — checks `~/.claude/` drift only. If moved, also remove its entry from `agent-specific/antigravity/hooks.json` (`agy-session-check.sh` already checks AGY drift on `SessionStart`).

**Keep in `agent-agnostic/hooks/`**: `claude-hooks-config.sh` and `claude-hooks-ignore` (sourced by `smart-lint.sh` and `smart-test.sh` on both engines), plus all dual-engine hooks driven through `agy-hook-adapter.sh`.

### B. Mirror the `--agy` hook rule in `sync-install.sh` for `--claude`
- Add `agent-specific/claude/hooks/*` gated on `[ "$TARGET_MODE" = "claude" ]` in `install_path()` and `source_of()` inside `agent-agnostic/hooks/sync-install.sh`.
- Leave `agent-specific/claude/settings.json` untouched — it already references installed `~/.claude/hooks/<name>` paths.

### C. Update the 6 test files that hardcode `agent-agnostic/hooks/` for those scripts
- `tests/hook-registrations.test.sh` (look up hooks in `agent-agnostic/hooks/` or `agent-specific/claude/hooks/`)
- `tests/confirm-check.test.sh`
- `tests/push-pr-confirmation.test.sh`
- `tests/lane-bind-on-launch.test.sh`
- `tests/lane-binding-e2e.test.sh`
- `tests/prose-question-guard.test.sh`

### D. Relocate misplaced tech-bound files from `agent-specific/antigravity/` → `tool-based/`
Pre-existing tech-bound files currently sitting under `agent-specific/antigravity/` install globally into every Antigravity project and are invisible to Claude Code:
- `agent-specific/antigravity/skills/godot-safe-signals/` → `tool-based/godot/skills/godot-safe-signals/`
- `agent-specific/antigravity/skills/go-table-tests/` → `tool-based/go/skills/go-table-tests/`
- `agent-specific/antigravity/skills/python-data-structs/` → `tool-based/python/skills/python-data-structs/`
- `agent-specific/antigravity/skills/ts-async-errors/` → `tool-based/typescript/skills/ts-async-errors/`
- `agent-specific/antigravity/rules/strict-types.md` & `clean-code.md` → deduplicate against `tool-based/typescript/rules/typescript-strict.md` and `agent-agnostic/rules/minimal-code-comments.md`.

### E. Update directory maps
Update `README.md`, `AGENTS.md`, `agent-agnostic/AGENTS.md`, and `docs/architecture.md` once `agent-specific/claude/hooks/` exists.
