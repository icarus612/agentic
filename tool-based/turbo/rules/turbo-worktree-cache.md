---
name: turbo-worktree-cache
description: In a project that already uses Turborepo (`turbo.json`), leave `cacheDir` unset so linked git worktrees share the main worktree's local cache (Turborepo 2.8 and later); an explicit `cacheDir` turns sharing off.
domain: turbo
---

# Turborepo: share the cache across worktrees

This applies only when the project already uses Turborepo (a `turbo.json` at the root). Check the manifest; don't assume (`tech-agnostic`).

- **Turborepo 2.8 and later** shares the main worktree's `.turbo/cache` with every linked git worktree when `cacheDir` is not set. A task one worktree already ran is a cache hit in the others.
- **Leave `cacheDir` unset.** Any explicit `cacheDir`, even a relative `.turbo/cache`, turns sharing off and gives each worktree its own cold cache.
- **Absolute paths in outputs are a caveat.** Cached outputs are restored as stored, not rewritten. If a task's output holds an absolute worktree path, a cache hit can point at another checkout. For such a task, remove the absolute path, or set `cacheDir` and accept the lost sharing.
- **Check the installed version** (`pnpm exec turbo --version`) before relying on this. Below 2.8, worktrees do not share the cache.
- **Changing `turbo.json` or the turbo version is the project's own change.** Do it only with the user's go-ahead, never as a side effect of a run.
