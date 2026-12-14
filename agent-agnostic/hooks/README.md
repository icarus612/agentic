# Claude Code Hooks

Automated code quality checks that run after Claude Code modifies files, enforcing project standards with zero tolerance for errors.

## Hooks

### `smart-lint.sh`
Intelligent project-aware linting that automatically detects language and runs appropriate checks:
- **Go**: `gofmt`, `golangci-lint` (enforces forbidden patterns like `time.Sleep`, `panic()`, `interface{}`)
- **Python**: `black`, `ruff` or `flake8`
- **JavaScript/TypeScript**: `eslint`, `prettier`
- **Rust**: `cargo fmt`, `cargo clippy`
- **Nix**: `nixpkgs-fmt`/`alejandra`, `statix`

Features:
- Detects project type automatically
- Respects project-specific Makefiles (`make lint`)
- Smart file filtering (only checks modified files)
- Fast mode available (`--fast` to skip slow checks)
- Exit code 2 means issues found - ALL must be fixed

#### Failure

```
> Edit operation feedback:
  - [~/.claude/hooks/smart-lint.sh]:
  🔍 Style Check - Validating code formatting...
  ────────────────────────────────────────────
  [INFO] Project type: go
  [INFO] Running Go formatting and linting...
  [INFO] Using Makefile targets

  ═══ Summary ═══
  ❌ Go linting failed (make lint)

  Found 1 issue(s) that MUST be fixed!
  ════════════════════════════════════════════
  ❌ ALL ISSUES ARE BLOCKING ❌
  ════════════════════════════════════════════
  Fix EVERYTHING above until all checks are ✅ GREEN

  🛑 FAILED - Fix all issues above! 🛑
  📋 NEXT STEPS:
    1. Fix the issues listed above
    2. Verify the fix by running the lint command again
    3. Continue with your original task
```
```

#### Success

```
> Task operation feedback:
  - [~/.claude/hooks/smart-lint.sh]:
  🔍 Style Check - Validating code formatting...
  ────────────────────────────────────────────
  [INFO] Project type: go
  [INFO] Running Go formatting and linting...
  [INFO] Using Makefile targets

  👉 Style clean. Continue with your task.
```
```

By `exit 2` on success and telling it to continue, we prevent Claude from stopping after it has corrected
the style issues.

### `ntfy-notifier.sh`
Push notifications via ntfy service for Claude Code events:
- Sends alerts when Claude finishes tasks
- Includes terminal context (tmux/Terminal window name) for identification
- Requires `~/.config/.claude-ntfy/config.yaml` with topic configuration

### `worktree-reminder.sh`
`SessionStart` hook (fires once per fresh session, not on `--resume`/`/clear`/compaction) that makes the worktree-isolation and push/PR conventions apply to EVERY session, not just ones driven by the `dae` orchestrator:
- If the session starts on the repo's main working tree (not an isolated `git worktree`), injects a reminder to run `workflow-setup.sh` before any file changes.
- Always reminds that `git push`/PR review should go through the `push-pr`/`review-pr` skills, not raw `git`/`gh` commands.
- Non-blocking (`SessionStart` hooks can't block session start anyway) — it only injects `additionalContext`, which Claude reads and must voluntarily act on. No jq dependency.

Wire it via `settings.json` (unlike the other hooks above, this is a `SessionStart` hook, not a post-edit one):

```json
{
  "hooks": {
    "SessionStart": [
      {
        "matcher": "",
        "hooks": [
          { "type": "command", "command": "~/.claude/hooks/worktree-reminder.sh" }
        ]
      }
    ]
  }
}
```

### `prose-question-guard.sh`
`Stop` hook that backs the `ask-via-wizard` rule: a question for the user belongs in `AskUserQuestion`, not in prose.
- Blocks a turn whose final message ends on a prose question to the user, and tells the agent to re-ask it via `AskUserQuestion`.
- Exempt: questions that appear only inside code or quoted text; rhetorical or structural question marks (headings, tables, URL query strings, questions answered in the same block); and any turn that already called `AskUserQuestion`.
- One-shot: when `stop_hook_active` is set (the agent is already continuing from this hook's block) it allows the stop, so it never loops.
- Registered on `Stop` only, not `SubagentStop`.
- Fails open: unparseable input or a missing transcript allows the stop.

```json
{
  "hooks": {
    "Stop": [
      {
        "matcher": "",
        "hooks": [
          { "type": "command", "command": "~/.claude/hooks/prose-question-guard.sh", "timeout": 30 }
        ]
      }
    ]
  }
}
```

### `workflow-dev-server.sh`
Stack-neutral per-worktree dev server for a build run. It starts the project's own dev server when a build worktree is created, and stops it when the worktree goes away. Wire it on two events, both on `Bash`, unscoped:

```json
{
  "hooks": {
    "PreToolUse": [
      { "matcher": "Bash", "hooks": [
        { "type": "command", "command": "~/.claude/hooks/workflow-dev-server.sh --hook-pre-remove", "timeout": 30 }
      ] }
    ],
    "PostToolUse": [
      { "matcher": "Bash", "hooks": [
        { "type": "command", "command": "~/.claude/hooks/workflow-dev-server.sh", "timeout": 90 }
      ] }
    ]
  }
}
```

- **`PostToolUse`** (default mode): sweeps orphans, starts any queued server whose ready paths now exist, then, when the Bash call was a `workflow-setup.sh` run (no `--parent`) that created a `feature|bug|hotfix/…` worktree, starts that worktree's server and injects its URL, port, pid and log path as `additionalContext`.
- **`PreToolUse`** (`--hook-pre-remove`): parses a `git worktree remove` (including `git -C <dir>`, `-c`, `cd … &&`, relative paths, `--force`) and stops that worktree's server before the removal runs.

**Inert when unset.** With `CLAUDE_DEV_SERVER_CMD` unset the hook starts nothing, writes nothing and prints nothing. Stop paths need no config: they act only on pids the hook itself recorded.

Config keys, resolved through `resolve-config.sh` from the worktree's main checkout (project `settings.local.json`, project `settings.json`, then global). Values in the Example column are illustrations, not defaults:

| Key | Default | Meaning | Example |
|---|---|---|---|
| `CLAUDE_DEV_SERVER_CMD` | unset (hook inert) | Shell command run in the worktree root; `{port}` is substituted and `PORT=<port>` is exported | `serve --port {port}` |
| `CLAUDE_DEV_SERVER_READY_PATHS` | unset (start immediately) | Space-separated worktree-relative paths that must all exist before the start; otherwise the start is queued | `vendor/ build/.ready` |
| `CLAUDE_DEV_SERVER_URL` | `http://localhost:{port}` | URL reported and opened | `http://localhost:{port}/app` |
| `CLAUDE_DEV_SERVER_PORT_BASE` / `_PORT_SPAN` | `5180` / `300` | Deterministic per-worktree port from a hash of the name, then a probe of 40 ports upward | |
| `CLAUDE_DEV_SERVER_READY_TIMEOUT` | `45`, clamped to `80` | Seconds to wait for the port to bind | |
| `CLAUDE_DEV_SERVER_BROWSER` | unset: `google-chrome`, `google-chrome-stable`, `chromium` (only with `DISPLAY` or `WAYLAND_DISPLAY`) | Opener command; `none` disables opening. One tab per worktree | `firefox` |

**State.** Per worktree, in the run dir: `<wt>/.artifacts/dev-server.{pid,url,log,opened}`. The pid file holds the pid on line 1 and its start time (`ps -o lstart=`) on line 2. Across worktrees, a registry at `${XDG_STATE_HOME:-$HOME/.local/state}/dae/dev-servers/` holds `.server` entries (running servers) and `.pending` entries (queued starts). It outlives the worktree, which is what lets the sweep stop a server whose worktree was removed by a command no hook could parse.

**Pid-reuse guard.** A recorded pid is killed only if its recorded start time still matches `ps -o lstart=`, or, for a bare one-line pid file with no start time, its cwd is the worktree or inside it. A failed guard kills nothing; the stale record is removed and the message says the pid could not be verified. The kill is process-group `TERM`, up to 10s of grace, then `KILL`.

**CLI modes:** `--start <wt> [--no-open|--reopen]`, `--stop <wt>`, `--status <wt>`, `--stop-all`, `--sweep`. `--start` without `CLAUDE_DEV_SERVER_CMD` exits 1. Every hook mode exits 0.

Rationale and known limits: [`docs/workflow-dev-server.md`](../../docs/workflow-dev-server.md).

### `guard-run.sh`
Wrapper for every `PreToolUse` guard: `guard-run.sh <guard> [args...]` runs the guard with the tool-call payload on stdin and passes its stdout, stderr, and exit code through unchanged.
- When the payload carries a `tool_use_id`, it appends a `begin` line (guard name plus a 200-character summary of the command or file path) before the guard runs and an `end` line with the exit code after, to `${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit/<session_id>/<tool_use_id>`.
- Without a `tool_use_id` it just runs the guard, with no records.
- Prunes audit files older than a day on each run.
- On `TERM` or `INT` it kills the guard and exits 143, leaving the `begin` line without an `end`.

### `guard-audit.sh`
Reports a guard killed by its hook timeout (which fails open). Wired on `PostToolUse` and `Stop`; reads the markers `guard-run.sh` wrote.
- For the payload's `tool_use_id` (or every entry of the session when there is none), finds `begin` lines with no matching `end`.
- For each, prints a `systemMessage` JSON line and a `GUARD TIMED OUT: <guard> did not finish for command: <command> (guard failed open)` line on stderr, appends the event to `timeouts.log` in the session's audit dir, and marks the entry reported so it is not reported twice.
- Exits 2 when it reported anything, else 0. A session with no audit dir exits 0.

### `plan-gate-warning.sh`
`PreToolUse` hook on `AskUserQuestion`. Never blocks: always exits 0.
- Looks for a `[plan-gate plan=<absolute path>]` tag in the question text. With no tag, or a path that is not an existing absolute file, it does nothing.
- Reads the plan's leading `> [!WARNING]` blockquote (the part before `## Phase syllabus`) and collects the `N.M` subphase ids named in it.
- If any are found, prints a `systemMessage` banner, `GUARD-HOOK EDITS NEED AUTHORIZATION: subphases <ids>`, in bold yellow unless `NO_COLOR` is set, so the user sees that the plan edits guard hooks before approving it.
- Requires `python3`; any parse failure is silent.

### `dae-run-detect.sh`
Sourced helper, not wired and not executable on its own. A dae run is a linked worktree under the workflows dir on a `<type>/<name>` (parent) or `<type>/<name>-l<n>` (lane) branch, where `<type>` is `feature|bug|hotfix|docs|sync`.
- `dae_workflows_dir <main-root>` resolves `CLAUDE_WORKFLOWS_DIR` through `resolve-config.sh` (default `.workflows`) to an absolute path.
- `dae_worktree_kind <dir>` prints `lane` or `parent` for such a worktree; returns non-zero otherwise.
- `dae_main_marker <dir>` succeeds when `<dir>` is a main checkout (git dir equals common dir) holding `.artifacts/progress-log.md`.

### `statusline.py`
Shared CLI footer script for Claude Code (`statusLine` in `settings.json`) and Antigravity CLI (`/statusline ~/.gemini/config/hooks/statusline.py`). Renders model, branch/dir, context usage, and 5-hour / 1-week quota levels (reading Claude's native `rate_limits` from `stdin` and asynchronously caching `agy usage --json` for Antigravity). Details: [`docs/statusline.md`](../../docs/statusline.md).

## Installation

Automatically installed by Nix home-manager to `~/.claude/hooks/`

## Configuration

### Global Settings
Set environment variables or create project-specific `.claude-hooks-config.sh`:

```bash
CLAUDE_HOOKS_ENABLED=false      # Disable all hooks
CLAUDE_HOOKS_DEBUG=1            # Enable debug output
```

### Per-Project Settings
Create `.claude-hooks-config.sh` in your project root:

```bash
# Language-specific options
CLAUDE_HOOKS_GO_ENABLED=false
CLAUDE_HOOKS_GO_COMPLEXITY_THRESHOLD=30
CLAUDE_HOOKS_PYTHON_ENABLED=false

# See example-claude-hooks-config.sh for all options
```

### Excluding Files
Create `.claude-hooks-ignore` in your project root using gitignore syntax:

```
vendor/**
node_modules/**
*.pb.go
*_generated.go
```

Add `// claude-hooks-disable` to the top of any file to skip hooks.

## Usage

```bash
./smart-lint.sh           # Auto-runs after Claude edits
./smart-lint.sh --debug   # Debug mode
./smart-lint.sh --fast    # Skip slow checks
```

### Exit Codes
- `0`: All checks passed ✅
- `1`: General error (missing dependencies)
- `2`: Issues found - must fix ALL

## Dependencies

Hooks work best with these tools installed:
- **Go**: `golangci-lint`
- **Python**: `black`, `ruff`
- **JavaScript**: `eslint`, `prettier` 
- **Rust**: `cargo fmt`, `cargo clippy`
- **Nix**: `nixpkgs-fmt`, `alejandra`, `statix`

Hooks gracefully degrade if tools aren't installed.
