---
name: turbo-affected-checks
description: In a project that already uses Turborepo (`turbo.json`), run typecheck, lint and test only in packages the change reaches, with `turbo run --filter='...[<parent>]'`; Vitest packages run through `vitest-changed-tests` instead.
domain: turbo
---

# Turborepo: run affected packages only

This applies only when the project already uses Turborepo (a `turbo.json` at the root). Check the manifest; don't assume (`tech-agnostic`). Never add turbo to a project that does not have it.

`<parent>` is the lane's parent branch (the same ref `vitest-changed-tests` calls `<ref>`).

- **`typecheck` and `lint`** in every affected package:
  `pnpm exec turbo run typecheck lint --filter='...[<parent>]'`
- **`test`** in affected packages that do not use Vitest:
  `pnpm exec turbo run test --filter='...[<parent>]' --filter='!<pkg>'`
  Add one `!<pkg>` per affected package that uses Vitest. Skip the command when none are left.
- **Vitest packages** run their tests only through `vitest-changed-tests`, never through `turbo run test`.
- **Task names come from `turbo.json`.** If a project has no `typecheck`, `lint` or `test` task, skip that check and say so.
- Run turbo through `pnpm exec`, the project's package manager.
