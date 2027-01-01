# Antigravity Port — Remaining Known Items, Caveats & Follow-Ups

Things to know when running `agentic` on Antigravity, plus the one boundary cleanup still open. Other open gaps are in [`known-issues.md`](known-issues.md).

---

## 1. Antigravity Runtime Caveats & Structural Limits

### Subagent identity & lane binding (`agy-agent-register.sh`)
- Antigravity's `PostToolUse` hook payload does not include tool results (`tool_response`), and hook stdin omits `agent_type` / `agent_id` (only `conversationId` is sent).
- Because of that, `lane-bind-on-launch.sh` (a Claude-only hook, in `agent-specific/claude/hooks/`) cannot capture `invoke_subagent`'s returned `conversationId` automatically.
- **How it works instead**: `agent-specific/antigravity/rules/antigravity-runtime.md` instructs the orchestrator to call `~/.gemini/config/hooks/agy-agent-register.sh --run-dir <abs> --id <conversationId> --type <role> [--lane l<n>]` right after `invoke_subagent` returns. The script also saves the role in a cache file named by the conversation id. `agy-hook-adapter.sh` looks the worker up there first, so the role no longer depends on the folder the worker's session sits in. It injects `agent_type` and `agent_id` for registered subagents only (leaving both omitted for the main orchestrator so `builder-launch-guard.sh` still enforces orchestrator launches).
- **Caveat**: Enforcement depends on the orchestrator running `agy-agent-register.sh` rather than a `PostToolUse` hook.

### No per-session run record
- The type-binding hooks (`dae-run-record.sh`, `look-only-shell-guard.sh`, and the record checks in `scope-writes.sh` and `parent-tree-guard.sh`) are not wired on Antigravity, and its `hooks.json` is unchanged. Subagents there carry their own conversation id, so a session record would not reach them. The shared hooks still pass their Antigravity tests, and the approved-plan check in `builder-launch-guard.sh` does apply. Details in [`known-issues.md`](known-issues.md#run-record-what-the-type-binding-hooks-do-not-cover).

### Raw `git worktree remove` prompts
- `agy-permissions.sh` returns `{"decision": "ask"}` for `git worktree remove*`.
- A finished lane is removed by `remove-lane.py` instead, which that pattern does not name. A lane the script refuses is removed only on the user's word, with the raw command, which prompts. This is read from the code and has not been run on Antigravity.

### `prose-question-guard.sh` is unwired on Antigravity
- `prose-question-guard.sh` (now in `agent-specific/claude/hooks/`) reads Claude Code's `Stop` payload (`last_assistant_message`) and Claude's JSONL transcript looking for `AskUserQuestion`.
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

### `sync-install.sh --agy`: a link to a folder at a new file name

With your own link to a folder where agentic ships a new single file, the install fails and leaves a `*.sync-tmp.*` file in the linked folder.

### `statusline.py` activation
- `sync-install.sh` installs `statusline.py` to both `~/.claude/hooks/` and `~/.gemini/config/hooks/`, and wires Claude Code automatically via `agent-specific/claude/settings.json`.
- Because `sync-install.sh` does not modify `~/.gemini/antigravity-cli/settings.json`, enable the footer once inside `agy`:
  ```text
  /statusline ~/.gemini/config/hooks/statusline.py
  ```

---

## 2. Follow-Up Cleanup for Repo Boundaries

The Claude-only hook move, the matching `sync-install.sh` mapping, the test updates and the directory maps are done (see [`antigravity-port.md`](antigravity-port.md)). One follow-up is still open.

### Relocate misplaced tech-bound files from `agent-specific/antigravity/` → `tool-based/`
Pre-existing tech-bound files currently sitting under `agent-specific/antigravity/` install globally into every Antigravity project and are invisible to Claude Code:
- `agent-specific/antigravity/skills/godot-safe-signals/` → `tool-based/godot/skills/godot-safe-signals/`
- `agent-specific/antigravity/skills/go-table-tests/` → `tool-based/go/skills/go-table-tests/`
- `agent-specific/antigravity/skills/python-data-structs/` → `tool-based/python/skills/python-data-structs/`
- `agent-specific/antigravity/skills/ts-async-errors/` → `tool-based/typescript/skills/ts-async-errors/`
- `agent-specific/antigravity/rules/strict-types.md` & `clean-code.md` → deduplicate against `tool-based/typescript/rules/typescript-strict.md` and `agent-agnostic/rules/minimal-code-comments.md`.
