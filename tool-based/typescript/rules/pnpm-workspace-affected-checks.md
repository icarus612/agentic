---
name: pnpm-workspace-affected-checks
description: In a pnpm workspace without turbo.json, run typecheck, lint and test only in the packages a change reaches, using pnpm's own --filter.
domain: typescript
---

# pnpm workspace: affected-only checks

Applies when the project has a `pnpm-workspace.yaml` and no `turbo.json`.
With a `turbo.json`, `turbo-affected-checks` applies instead.

`<parent>` is the lane's parent branch, the same ref `vitest-changed-tests`
calls `<ref>`.

- **Typecheck and lint** in every affected package:
  - `pnpm --filter '...[<parent>]' run typecheck`
  - `pnpm --filter '...[<parent>]' run lint`
- **Test** only in affected packages that do not use Vitest:
  - `pnpm --filter '...[<parent>]' --filter '!<pkg>' run test`
  - Add one `!<pkg>` per affected package that uses Vitest. Skip the run
    when no package is left.
- **Vitest packages** run their tests only through `vitest-changed-tests`.
- `...[<parent>]` selects the changed packages and their dependents. A
  leading `!` excludes a package.
- Never add turbo to a project that does not have it. Never replace pnpm.
