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
Source: `agent-specific/claude/hooks/prose-question-guard.sh` (Claude-only, installs to `~/.claude/hooks/`).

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

### `art-approval-guard.sh`
Source: `agent-specific/claude/hooks/art-approval-guard.sh` (Claude-only, installs to `~/.claude/hooks/`).

`PreToolUse` hook on `Bash`, for the main session and every subagent. Backs the `no-unrequested-art` rule: blocks new or changed image bytes the user has not approved.
- On `git commit` it checks the staged images, plus the ones the same command picks up through `git add`, `-a` or commit pathspecs.
- On `git push`, `gh pr create` and `gh pr ready` it checks every image added or modified between the merge base with `origin/<base>` and the commit being sent, so commits made inside scripts are caught. The base comes from `resolve-config.sh CLAUDE_BASE_BRANCH --base-branch-default`. When `origin/<base>` does not resolve it falls back in order: (1) if any `origin/*` ref exists, images already reachable from those refs pass and every other image in the pushed history needs approval; (2) with no origin ref, if the local base branch exists and does not already contain the pushed commit, it compares with the merge base against the local base and images already on it pass; (3) otherwise every image in the pushed history needs approval.
- Image types: png, jpg, jpeg, gif, webp, bmp, ico, svg, aseprite, ase, psd, tga and `*.sprite.json`.
- Allowed without approval: deletions, renames and copies, any file version already in the history of `origin/<base>`, and approved bytes.
- It reads every image with one batched git call and has no cap on the number of images (100,000 images are checked in about 7 seconds in the scale test).
- A block always writes the blocked list, one absolute path per line, to `${XDG_CACHE_HOME:-$HOME/.cache}/art-approval-lists/<sha>.txt` and prints the count, the `art-preview.py --list <list>` command to show the user, and the question `[art-ok manifest=<list> sha256=<hex>]`. The sha256 pins the list's exact bytes.
- Replaced-image notes (changed images, with the git command that shows the original) have no cap and go to `<sha>.changed.txt` beside the list.
- It falls back to the older question that names every file, `[art-ok files=...]`, when a path holds a newline, the list or notes file cannot be written, or the list path would sit inside the approvals store.
- Fails closed: when it cannot read the repo or an image, it blocks and says why. It also blocks a command that writes an image and commits it, and one that runs a script or a merge and then pushes. Run those as separate commands.

### `art-approval-record.sh`
Source: `agent-specific/claude/hooks/art-approval-record.sh` (Claude-only, installs to `~/.claude/hooks/`).

`PostToolUse` hook on `AskUserQuestion`, main session only. Always exits 0.
- The question carries exactly one tag, in one of two forms. More than one tag in a question stores nothing.
  - `[art-ok manifest=<abs path> sha256=<hex>]`: the list tag. The list file holds one absolute path per line, with no cap. The recorder checks the file's sha256 against the pin and stores nothing if the file changed or is missing. In the path, `%`, `,` and `]` are written `%25`, `%2C` and `%5D`.
  - `[art-ok files=<abs path>[,<abs path>...]]`: still accepted, with the same escapes.
- When the answer is exactly `Approve art`, it stores the sha256 of each file's current bytes in `~/.claude/art-approvals/<sha256>.json`, with the path, session id, tool use id and time.
- For a list, it reports how many files it stored. For files it could not store, it names the first 20 bad lines and the total. 100,000 lines store in about 10 seconds, under the 300 second hook limit.
- Any other answer, a subagent payload, a pre-filled answer, or a question missing from the session transcript stores nothing.
- An approval does not expire. It covers those exact bytes only.
- `art-approval-guard.sh` also denies agent writes to the store and direct runs of the recorder. It is registered on `Write|Edit|MultiEdit|NotebookEdit` for that. Read-only commands are allowed.

### `art-preview.py`
Never wired as a hook. The art guard prints its command so an agent can show the user the blocked images before asking. It only lays out existing files; it draws nothing.
- `--list <file>` (required): one absolute path per line, each a `.png` or `.sprite.json` file.
- `--variants a,b,c`: for colour variants, shows each base sprite once, plus one sprite in all its colours.
- `--out-dir <dir>`: where the sheets are written. Default: the list file's folder.
- Needs Pillow. Without it the script exits 1 with one plain line.
- Each sheet holds up to 160 images, labelled by sprite name. A strip shows its first frame.
- Output on stdout: `chat` then 1 or 2 PNG paths, or `artifact` then a page path and the PNG paths when there are 3 or more PNGs.

### `pgrep-loop-guard.sh`
`PreToolUse` guard on Claude `Bash` and `Monitor` and Antigravity `run_command`, wired through `guard-run.sh`. Reads only `tool_input.command`; empty, non-JSON, or command-less payloads exit 0.
- Denies (exit 2) a `while` or `until` loop, in its condition or body, that runs `pgrep` with `-f` (alone or in a short-flag cluster such as `-af` or `-fl`) or `--full`. `pgrep` counts when it is in command position: after `;`, `&&`, `||`, `|`, `!`, a newline, `do`, `then`, `while` or `until`.
- Why: `pgrep -f` matches against full command lines, including the loop's own shell, so the loop finds itself and never ends.
- The stderr reason names the alternatives: wait on a PID, wait on a file the process writes, or use `pgrep -x <name>`.
- Quoted text and heredoc bodies are ignored, and `pgrep -f` outside a `while`/`until` loop (including in a `for` loop) is allowed.

### `dae-run-detect.sh`
Sourced helper, not wired and not executable on its own. A dae run is a linked worktree under the workflows dir on a `<type>/<name>` (parent) or `<type>/<name>-l<n>` (lane) branch, where `<type>` is `feature|bug|hotfix|docs|sync`.
- `dae_workflows_dir <main-root>` resolves `CLAUDE_WORKFLOWS_DIR` through `resolve-config.sh` (default `.workflows`) to an absolute path.
- `dae_worktree_kind <dir>` prints `lane` or `parent` for such a worktree; returns non-zero otherwise.
- `dae_main_marker <dir>` succeeds when `<dir>` is a main checkout (git dir equals common dir) holding `.artifacts/progress-log.md`.
- `dae_base_merge_running <lane-root>` succeeds only while an unfinished merge in the lane has a single `MERGE_HEAD` commit contained in `origin/<base>` (base from the parent run's progress-log header, else the main checkout's config). Any failure means no.
- `dae_merge_conflict_path <lane-root> <abs-path>` succeeds when a base merge is running and git lists the path as in conflict (unmerged or resolved but not yet committed). `scope-writes.sh` lets a `builder` or `coder` write such a docs file until the merge commit.
- `dae_merge_untouched_path <lane-root> <abs-path>` succeeds when a base merge is running and the tracked path still equals `AUTO_MERGE` in both index and working tree, or when the merge deleted the path (gone from the index, `AUTO_MERGE` and disk). `parent-tree-guard.sh` uses it, and the conflict check, to not blame the lane for files the merge brought in.

### `statusline.py`
Shared CLI footer script for Claude Code (`statusLine` in `settings.json`) and Antigravity CLI (`/statusline ~/.gemini/config/hooks/statusline.py`). Renders model, branch/dir, context usage, and 5-hour / 1-week quota levels (reading Claude's native `rate_limits` from `stdin` and asynchronously caching `agy usage --json` for Antigravity). Details: [`docs/statusline.md`](../../docs/statusline.md).

## Claude-only hooks

Eight hooks need Claude Code's own payload or `~/.claude` paths, so they live in `agent-specific/claude/hooks/`, not in this folder: `art-approval-guard.sh`, `art-approval-record.sh`, `confirm-check.sh`, `confirm-record.sh`, `dae-run-record.sh`, `install-lock.py`, `lane-bind-on-launch.sh` and `prose-question-guard.sh`. Antigravity's hooks live in `agent-specific/antigravity/hooks/`. A new hook that needs a single tool's payload or paths goes in that tool's folder; only a hook that runs unchanged on both tools belongs here.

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
