# Source, push, sync (this repo only)

This repo is the single source of truth for agent skills, rules, and hooks — `~/.claude/` is an install of it, never an editing target. Every change follows this flow, in order:

1. **Edit here.** Make all changes in this repo's source dirs (`agent-agnostic/`, `tool-based/`) — never directly in `~/.claude/`.
2. **Push up.** Land the change through the standard dae flow: branch off `main` into a workflow worktree via `workflow-setup.sh`, publish with `push-pr` (a draft PR into `main`), and the user squash-merges it. This repo follows the global `push-policy` rule with no exception: never force-push, never commit directly on `main`.
3. **Sync the install.** After the PR merges and `cleanup-merged` runs, from the main checkout `git pull` `main` and run `agent-agnostic/hooks/sync-install.sh <old>..<new>`, then run the merged plan's post-landing checks. The sync copies the changed files to their `~/.claude/` install locations (`skills/<name>/` as whole directories, `rules/<name>.md`, `hooks/<file>`, `agents/<file>`, and `agent-specific/claude/settings.json` → `~/.claude/settings.json`), propagates deletions, and `diff`-verifies — but ONLY universal-domain content (`domain: universal`, i.e. everything under `agent-agnostic/`). Tool-specific content (`domain: <tech>`, under `tool-based/`) installs into the projects that use that tech, never into `~/.claude/`. Project-scoped content (like this rule, which lives only in this repo's `.claude/`) is never synced anywhere. The sync's last step installs the Caveman CLI unwired and needs network access on its first run (about 215 MB of helper binaries); `--no-caveman` skips it. Syncing is not optional and needs no extra confirmation — a merge that lands without the install sync is an incomplete change.

One unit is special: `agent-specific/claude/settings.json` (the versioned source of the user-level `~/.claude/settings.json`). Unlike skills/rules/hooks, the INSTALL side of this file also mutates legitimately — Claude Code writes to it during normal use: `/model` persists into `model`, and "always allow" appends to `permissions.allow`. It is therefore **merged, never copied**:

- a key the SOURCE defines is authoritative (the repo wins);
- a key only the INSTALL has is PRESERVED, at any depth;
- `permissions.allow` is UNIONED — source entries first, then live-only grants, deduped — so "always allow" survives a sync;
- `--check` reports drift as "merging the source would change the install", not "the two files differ" (they differ by design).

**Dropping a key from the repo copy hands it to the install permanently.** That is why `model` is deliberately absent from the source: the running model is a per-user, per-session choice and the repo has no business pinning it. The corollary is that this merge cannot express a DELETION — remove a key from the source and the installed value stays; delete it from the install by hand if that is what you meant. If `python3` is unavailable the sync REFUSES this one unit rather than falling back to a clobbering copy.
