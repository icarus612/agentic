---
name: claude-runtime
description: Claude Code runtime mapping for the shared skills, rules and agents, plus the Claude-only hook and settings facts.
domain: claude-code
trigger: always_on
---

# Claude Code Runtime Mapping

Shared text uses neutral terms. On Claude Code, use these tools:

| Shared term | Claude Code tool |
|---|---|
| the question wizard | `AskUserQuestion` |
| spawn the `<name>` agent | `Agent` with `subagent_type` |
| spawn ... in the background | `Agent` with `run_in_background: true` |
| message the agent | `SendMessage` |
| stop the agent | `TaskStop` |
| invoke the `<name>` skill | `Skill` |

## Installed scripts

Run installed scripts as `~/.claude/hooks/<script>`, with `~` as written and the script as the first word. These six run without a permission prompt when written exactly like this (they are in `permissions.allow`); every other installed script is called the same way but may prompt:

- `~/.claude/hooks/workflow-setup.sh`
- `~/.claude/hooks/validate-report.sh`
- `~/.claude/hooks/verify-scope.sh`
- `~/.claude/hooks/verify-run-scope.sh`
- `~/.claude/hooks/check-diff-hygiene.sh`
- `~/.claude/hooks/progress-log.sh`

## Claude-only facts

- `prose-question-guard.sh` enforces the ask-via-wizard rule mechanically.
- `~/.claude/settings.json` sets `"includeCoAuthoredBy": false`. That is an explicit, configured preference, not a default.
- Claude Code's `env` block does NOT deep-merge across scopes: a higher-precedence settings file's `env` block WHOLESALE-REPLACES a lower one, not per key (code.claude.com/docs/en/configuration.md). A plain `${CLAUDE_DOCS_DIR:-...}` Bash read only sees whatever Claude Code itself merged into the process at session start, so a project `env` block, even for unrelated keys, can hide a global-only value. Always resolve via `resolve-config.sh`.
- `dae-run-record.sh` is the PostToolUse hook on `Bash` that writes the session's run record from `resolve-type.sh`, `resolve-scratch.sh` and `workflow-setup.sh` output, in the main conversation only. It reads Claude's Bash `tool_response`, so it has no Antigravity copy.
- `confirm-record.sh` is the PostToolUse hook on `AskUserQuestion` that records the user's confirmation, in the main session only.
