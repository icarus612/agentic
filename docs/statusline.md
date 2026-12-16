# CLI Status Line (`statusline.py`)

Single status-line script for both **Claude Code** and **Antigravity CLI (`agy`)**, installed to `~/.claude/hooks/statusline.py` and `~/.gemini/config/hooks/statusline.py` by `sync-install.sh`.

Displays context-window fill plus **5-hour (`5h`)** and **1-week (`1w`)** quota usage with reset countdowns on row 1, and model and branch/directory on row 2. A payload with only one row prints just that row:

```text
ctx 24% │ 5h 14% (1h39m) │ 1w 4% (6d20h)
Gemini 4 Neon (High) │ main*
```

Percentages default to **% used** on both CLIs (green `< 60%`, yellow `60–79%`, red `≥ 80%`).

## Wiring

- **Claude Code**: configured automatically via `agent-specific/claude/settings.json` (`statusLine.command: "~/.claude/hooks/statusline.py"`), merged into `~/.claude/settings.json` on `sync-install.sh`.
- **Antigravity CLI (`agy`)**: once synced, enable inside `agy` with:
  ```text
  /statusline ~/.gemini/config/hooks/statusline.py
  ```
  (Because `sync-install.sh` manages `~/.gemini/config/` and does not write `~/.gemini/antigravity-cli/settings.json`, that one-time command wires the CLI setting.)

## Data Sources & Caching

- **Claude Code**: reads `rate_limits.five_hour` and `rate_limits.seven_day` directly from the JSON payload piped on `stdin` (available on Pro/Max/Ultra subscriptions after the first API turn).
- **Antigravity CLI (`agy`)**: reads `model`, `vcs`, and `context_window` from `stdin`, and loads 5-hour/weekly quota buckets from `agy usage --json` cached at `${XDG_CACHE_HOME:-~/.cache}/agy-statusline/usage.json`.
  - Refreshes asynchronously in a detached background process (`--refresh-agy-cache`) when older than `STATUSLINE_AGY_TTL` (default `60s`), guarded by a lockfile so rapid TUI redraws never pile up subprocesses or stall rendering.
  - Selects the quota group matching the active model (`Gemini Models` vs `Claude and GPT models`).

## Configuration Env Vars

| Var | Default | Effect |
|---|---|---|
| `STATUSLINE_QUOTA_MODE` | `used` | `used` (`%` consumed) or `remaining` (`% left`) |
| `STATUSLINE_AGY_ALL_GROUPS` | unset | Set `1` to show both `G:` and `3p:` quota pools in `agy` |
| `STATUSLINE_AGY_TTL` | `60` | Cache freshness in seconds before background refresh |
| `STATUSLINE_AGY_MAX_STALE` | `1800` | Max age in seconds to keep displaying cached `agy` values |
| `STATUSLINE_AGY_CACHE` | `$XDG_CACHE_HOME/agy-statusline/usage.json` | Override cache file path |
| `STATUSLINE_AGY_BIN` | `agy` on `PATH` / `~/.local/bin/agy` | Override `agy` binary path |
| `STATUSLINE_AGY_SYNC` | unset | Set `1` to refresh `agy` cache synchronously |
| `NO_COLOR` | unset | Disable ANSI color escapes |
