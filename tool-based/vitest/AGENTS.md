# Vitest — stack instructions

Conventions for projects whose test runner is Vitest.

## Rules
- **vitest-changed-tests** — every dae stage, including integration, runs
  affected-only tests (`vitest --run --changed <ref>`,
  `vitest related --run <files>`); the full suite is CI's at the merge into `main`.
