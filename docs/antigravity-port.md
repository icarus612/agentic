# Antigravity Port Architecture

All Antigravity-specific runtime wiring lives under `agent-specific/antigravity/` and installs only on `sync-install.sh --agy` (never to `~/.claude/`). Claude-only files live under `agent-specific/claude/` and install only on the Claude target.

The port is not free of changes to Claude Code. It moved five hooks, added a rule, changed the status line and changed several shared guards. The sections below say what.

## Components

- **`agent-specific/antigravity/hooks/agy-hook-adapter.sh`**: Translates Antigravity hook payloads (`hookEventName`, `toolCall.name`, `toolCall.args`, `cwd`, `conversationId`, `rootConversationId`, `transcriptPath`, `continuationActive`) into Claude Code's native hook schema (`tool_name`, `tool_input`, `cwd`, `session_id`, `transcript_path`, `stop_hook_active`, `agent_id`, `agent_type`), executes the wrapped hook in `cwd` with any extra arguments preserved, and converts stdout/stderr/exit codes into strict per-event Antigravity protojson (`SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`). It prints plain ASCII JSON, so a command with half of a Unicode pair no longer makes it crash and skip a guard. Any unexpected error before a tool runs answers `ask`. A relative `file_path` is joined onto the payload `cwd` (or `workspacePaths[0]`) when the adapter looks for a run folder, never onto the hook process's own cwd; a payload with neither gets no run folder and no role. This stops `tests/agy-port.test.sh` run from inside a real run's worktree from writing `.agy-session.json` into that run's `.artifacts/confirmations/`.
- **`agent-specific/antigravity/hooks/agy-permissions.sh`**: Matches `run_command` and `default_api:run_command`, reads `.toolCall.args.CommandLine` and top-level `.cwd`, and enforces the deny/ask/allow command policy. It splits a command into its parts, with quotes respected, and judges each part. The strictest answer wins. It asks before any `git push`, including `cd X && git push`, `git -C X push`, and pushes inside a subshell, a wrapper or `bash -c`. `git subtree push` and `git lfs push` ask too. It follows each `cd` when it decides whether `rm`, `mv`, `cp` or `mkdir` may run without a prompt. With `BypassSandbox: true` it allows only 18 named helper scripts from the installed hooks folder, one per call. `guard-run.sh` and `agy-hook-adapter.sh` always ask.
- **`agent-specific/antigravity/hooks/confirm-check.sh`**: Antigravity's own `confirm-check.sh` (it was `agy-confirm-check.sh`). Both tools now have one file with this name, with different content. This one verifies `[confirm action=... repo=... branch=... pr=... run-dir=...]` approvals directly from Antigravity's `transcript.jsonl` (`PLANNER_RESPONSE` `ask_question` call + subsequent `GENERIC` `DONE` response) and records consumed step keys under `<run-dir>/confirmations/agy-consumed.json`. The Claude one is `agent-specific/claude/hooks/confirm-check.sh`.
- **`agent-specific/antigravity/hooks/agy-agent-register.sh`**: Maps subagent `conversationId` to `agent_type` and run folder. It writes `<run-dir>/lanes/agy-agents.json` (and delegates `--lane l<n>` to `lane-bind.sh`), and also `${XDG_CACHE_HOME:-~/.cache}/agy-hooks/agents/<conversation-id>.json`. An id that is not safe as a file name is refused. The adapter looks a worker up in that cache first, so a worker keeps its role whichever folder its session sits in. If nothing is registered and the path is inside `<name>-l<n>`, it uses the run folder of the sibling `<name>`. When `rootConversationId` is present and differs from `conversationId`, the adapter treats the conversation as a worker, so an unregistered worker is never saved as the main session. It gets no role without registration.
- **`agent-specific/antigravity/hooks/agy-fork-guard.sh`**: Backs up the fresh-session rule. It denies the main session reading an installed `SKILL.md` whose header says `context: fork` (through `read_file`, `view_file` or a shell command, also after a leading `cd`) and says how to launch it as a subagent. A worker may read it. The repo's own source copy may be read by anyone.
- **`agent-specific/antigravity/hooks/agy-session-check.sh`**: Runs `sync-install.sh --check --agy` on `SessionStart` and injects drift warnings as a `systemMessage`.
- **`agent-specific/antigravity/hooks.json`**: Wires `SessionStart`, `PreToolUse` (`run_command`, `write_file|edit_file` + IDE write names, `invoke_subagent`, `read_file`/`view_file`/`run_command` for `agy-fork-guard.sh`, and `ask_question` for `plan-gate-warning.sh`), `PostToolUse` (including `guard-audit.sh`), and `Stop` with `guard-run.sh` timeout auditing and matching timeouts. It no longer wires `claude-install-drift.sh`.
- **`agent-specific/antigravity/rules/antigravity-runtime.md`**: The translation file for Antigravity. It maps the neutral terms the shared files use (ask the user, launch a worker, stop the agent, and so on) to Antigravity's tools and `~/.claude/...` paths to `~/.gemini/config/...`. It also covers `define_subagent` bootstrapping from `~/.gemini/config/agents/*.md`, `Workspace: "inherit"` worktree preservation, the fresh-session rule for the nine `context: fork` skills, and the `BypassSandbox: true` rule for installed hook scripts.
- **`agent-specific/antigravity/skills/agy-parallel-waves/`**: `run_workflow` scripts (`committee_wave.py` and `builder_packet_wave.py`) for parallel `committee` fan-out and blind `coder` and `contract-tester` packet waves.

## Claude-only files

These five hooks moved from `agent-agnostic/hooks/` to `agent-specific/claude/hooks/`: `confirm-record.sh`, `confirm-check.sh`, `lane-bind-on-launch.sh`, `prose-question-guard.sh` and `claude-install-drift.sh`. They read Claude's payloads or paths. They still install flat to `~/.claude/hooks/`, at the same paths as before, and an Antigravity sync installs none of them.

`agent-specific/claude/rules/claude-runtime.md` is the Claude translation file. It maps the same neutral terms to `AskUserQuestion`, `Agent`, `SendMessage`, `TaskStop` and `Skill`. Shared rules, skills and agents now rely on it for tool names, so a Claude session must load it. Install paths in shared files stay literal `~/.claude/...`, so every command on Claude's permission list is still written as listed.

## Rules and skills on Antigravity

- Every rule that installs to Antigravity starts with a trigger it accepts: `trigger: always_on`, or `trigger: glob` with `globs:` (`strict-types.md`). Claude ignores the extra line. Each rule is at most 24,000 bytes.
- `ts-async-errors`, `python-data-structs`, `go-table-tests` and `godot-safe-signals` have valid `name` and `description` headers.
- A skill marked `context: fork` runs in a new subagent conversation, so a review's report is written by a conversation other than the orchestrator's. The runtime rule lists the nine skills, and `agy-fork-guard.sh` enforces it.

## Chat runs and the push guard

- A chat-only run's marker in the main checkout no longer reaches into a lane. The walk that looks for a run marker ignores the main-checkout marker once it has left a linked worktree. `dae-run-detect.sh` holds that check.
- A chat run removes its own marker. `resolve-scratch.sh --release <notes-folder>` removes that run's `.live` file, and removes the marker `.artifacts/progress-log.md` only when no other run is live and its first line is the chat-run heading.
- On `main`, the Write tool may write an untracked file inside `<checkout>/.artifacts/reports/`, so a chat run can save its notes. Every other write on `main` stays denied.
- `branch-squash-guard.sh` denies a force push and a direct push to the base, `main` or `dev`, whichever git global options come before `push`, and also when the push sits in a subshell, a command substitution, a wrapper (`env`, `timeout`, `nice` and others) or `bash -c` text. `tests/lib/git-push-forms.tsv` lists the forms, and the tests run each as a Claude payload and an Antigravity payload.

## Install sync

- `sync-install.sh` run from an outdated copy hands over to the repo copy. This happens only on `main` in the main checkout, only when the repo copy matches the last commit, and once only (`SYNC_INSTALL_HANDED_OVER=1`).
- A range sync also installs any source file the install lacks, and prints `RESTORED`. That includes a file outside the range. A file you removed by hand from the install comes back.
- It loads the whole script before acting and installs by temp file and rename, so it can replace itself safely.
- The mapping sends `agent-specific/claude/hooks/*` and `agent-specific/claude/rules/*` to the Claude target only.
- The one landing that still starts from an old copy run in full mode (no range) leaves orphans. See [`known-issues.md`](known-issues.md).

## Sealed test runner

A test file whose text holds the path of a run file under `.artifacts/` (the progress log, a builder's contract or exit report, a lane binding, a note or an approval record) cannot run plainly, because the live shell guard refuses it. The guard skips a script unchanged from the base branch, so most such files are refused only when new or changed. `tests/art-approval-guard.test.sh` needs the runner for this reason: `pr-ready-hygiene-guard.sh` refuses it, because its fake payloads contain the PR ready command. `tests/run-isolated.sh --sha256 <hash> <test-file>` runs one of them in a box built with `bwrap`. The runner refuses to start if its own SHA-256 is not the one given. The user approved the hash `f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae` on 12-16-26.

What the box does:

- The checkout and the shared `.git` are read-only. The rest of the home folder is hidden (`~/.claude`, `~/.gemini`, `~/.config`), and so are the run folder, `.workflows`, the local settings file and the other worktrees.
- It closes every file or socket the caller left open above number 2, including 255. Input is `/dev/null`.
- No outside sockets, named pipes, network or processes were found from inside. The runner refuses to start if a shown folder holds a socket file or a named pipe.
- The kernel's key calls (`keyctl`, `add_key`, `request_key`), `AF_ALG` sockets and `io_uring_setup` are blocked by a system-call filter. The runner refuses to start if it cannot build or load the filter.
- The caller's environment is not passed in. `bwrap` itself starts with an empty one.
- A test that runs past a fixed limit is stopped and reported as failed.

The box is there to stop a test from changing things, using the network or forging an approval. It is not a vault for secrets. A test can still read: the rest of its own checkout (also untracked and ignored files), the git history and every branch in the shared `.git` and its `config` (no credentials), the names and paths of other worktrees, the whole Python install and Go, `/usr` and `/etc` as far as the user can read them, and the machine name, user accounts, kernel start options and hardware details.

It does not protect against kernel faults. A convention and a hash check protect the runner, not the guard.

`lane-artifact-shell-guard.sh` allows one exact command: a `git mv` with absolute paths and single spaces that moves the repo's own copy of the confirmation recorder from `agent-agnostic/hooks/` to `agent-specific/claude/hooks/`. It was needed for the hook move. It still denies every other shell write to a real confirmation record, run file, lane binding or installed recorder hook.

See [`antigravity-known-items.md`](antigravity-known-items.md) for runtime caveats and structural limits, and [`known-issues.md`](known-issues.md) for the open gaps.

## Not tested end to end

A full `/dae` build on Antigravity has never been run. The plan's last live step (7.3) was dropped on 12-16-26. See [`known-issues.md`](known-issues.md).
