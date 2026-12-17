# Turbo — stack instructions

Conventions for projects that already use Turborepo (`turbo.json`).

## Rules
- **turbo-worktree-cache** — leave `cacheDir` unset so git worktrees share the
  local cache (Turborepo 2.8 and later).
- **turbo-affected-checks** — run `typecheck`, `lint` and `test` only in
  affected packages with `--filter='...[<parent>]'`; Vitest packages run
  through `vitest-changed-tests`.
