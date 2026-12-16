# Vitest — stack instructions

Conventions for projects whose test runner is Vitest.

## Rules
- **vitest-changed-tests** — every dae stage, including integration, runs
  affected-only tests (`vitest --run --changed <ref>`,
  `vitest related --run <files>`); the full suite is CI's at the merge into `main`.
  In a workspace it pairs with `turbo-affected-checks` (with `turbo.json`) or
  `pnpm-workspace-affected-checks` for the non-Vitest packages.
