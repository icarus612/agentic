# Plan: builder speed fixes and status-line footer order

> [!WARNING]
> **This plan edits guard hooks and the harness permissions.**
> - **2.1** `agent-agnostic/hooks/pgrep-loop-guard.sh` (new PreToolUse guard), `agent-agnostic/hooks/README.md`.
> - **3.1** `agent-specific/claude/settings.json`: the `permissions.ask` and `permissions.deny` blocks (in-place `sed`/`awk` move to deny) and the `hooks.PreToolUse` block (wires the new guard on `Bash` and `Monitor`).
> - **3.2** `agent-specific/antigravity/hooks/agy-permissions.sh` (in-place `sed`/`awk` move from ask to deny) and `agent-specific/antigravity/hooks.json` (wires the new guard in `bash-guards`).
> - **4.1** `agent-agnostic/hooks/statusline.py` (status-line script; it sits under a `hooks/` dir).

## Phase syllabus

- [ ] Phase 1: Agent instructions
  - [x] 1.1: Edit/Write only, and no pgrep -f wait loops, in the three agent files   (lane 1)
  - [x] 1.2: Build once at the integration pass                                        (lane 1, after: 1.1)
- [ ] Phase 2: Wait-loop guard
  - [x] 2.1: pgrep-loop-guard.sh and its test                                          (lane 2)
- [ ] Phase 3: Permissions and wiring
  - [x] 3.1: Claude settings: deny in-place sed/awk, wire the guard                    (lane 2, after: 2.1)
  - [x] 3.2: Antigravity: deny in-place sed/awk, wire the guard                        (lane 2, after: 2.1)
- [ ] Phase 4: Status-line footer
  - [x] 4.1: Usage row first, model and branch under it                                (lane 3)
- [ ] Phase 5: Tool-based guidance for turbo and pnpm workspaces
  - [x] 5.1: New turbo layer: worktree cache rule and affected-checks rule             (lane 4)
  - [x] 5.2: pnpm workspace affected-checks rule in the typescript layer               (lane 4)
  - [x] 5.3: Reconcile the Vitest rule, and the contract test for all three            (lane 4, after: 5.1, 5.2)

## Goal & scope

**Goal.** Builders stop stalling on permission questions and on loops that never end, lanes skip a production build they do not need, projects that use turbo or a pnpm workspace get guidance for a shared worktree cache and checks limited to what changed, and the status line shows usage first.

**Taken from the standing list.** This run takes both 12-16-26 entries in `project-plans/proposals/unfinished-items.md`: "12-16-26, builder speed fixes" and "12-16-26, status-line footer order". Their words are copied into `spec.md` above the new ask. At the Document stage's saving step the planner removes each entry this run finishes. Any part that ends up dropped is re-saved as its own line with `Saved from: builder-speed-and-footer-12-16-26 S<n>`. The file stays, even if only its title is left, and so does `proposals/.gitattributes`.

**Background, not user words.** What to change came from another session's report on builder speed (items 1 to 5 and a section C). The user's stance, as that report relays it: they like items 1, 2, 4 and 5; item 3 was narrowed and not confirmed; section C is undecided. Only the user's own words are in `spec.md`.

**In:**
- Item 1: move in-place `sed` and `awk` from ask to deny on Claude and Antigravity, and tell builder, coder and contract-tester to use Edit or Write (S1, S2, S3, S7; settled at D1, D3).
- Item 5: forbid `pgrep -f` wait loops in the three agent files, and add a guard that denies them (S4, S5; settled at D2).
- Item 4: a lane skips the production build unless it changes build config; the integration pass runs it once (S6).
- The footer swap in `statusline.py` and its test (S8); `docs/statusline.md` at Record (S9).
- Item 2: a new `tool-based/turbo/` layer with a worktree-cache rule (S10), picked at D4.
- Item 3: affected-only lane checks through the project's own tool, as tool-based rules for turbo and for pnpm workspaces, reconciled with `vitest-changed-tests.md` (S11, S13), picked at D5.

**Out:**
- Changing any project repo's `turbo.json` or turbo version. The rule is guidance that installs into projects using turbo; the projects change themselves.
- An installer or detector for tool-based layers. None exists in this repo (`sync-install.sh` installs only `agent-agnostic/` and `agent-specific/` content; a search for turbo in `agent-agnostic/` finds only `smart-test.sh` and `smart-lint.sh` comments and name lists). A project adds a layer by hand, chosen from its manifests (`tool-based/AGENTS.md`).
- Section C of the report (one script for orchestrator verify/merge/log/remove, one builder teardown command, fewer packets for small lanes, `smart-test.sh` cost per edit, a 1-hour prompt cache for builders). The user has not decided on any of it, so none of it is planned. It is not in the standing list either, so nothing is saved for it unless the user asks.
- `perl -i` gets no permission entry. There is none today in ask, deny or allow (checked in both settings files), so it already prompts outside auto mode; the agent text covers it.
- `sync-install.sh` needs no change; see "What the code does today", point 2.

**Start condition.** PR #17 has merged (`2475b99` on `main`), and this branch is cut from it, so the user's timing answer is met.

## Stack & MAJOR versions

- Bash and Python 3 scripts, JSON settings, Markdown. No package manifest covers this part of the repo.
- `statusline.py` uses only the Python standard library (`agent-agnostic/hooks/statusline.py` imports).
- Tests are plain `tests/*.test.sh` files run with `bash`, using `jq` and `python3` as the existing tests do (`tests/statusline.test.sh`, `tests/hook-registrations.test.sh`).
- Phase 5 writes guidance about turbo and pnpm, not code against them; this repo installs neither. Facts the rules state, checked against current docs (Context7, 12-16-26):
  - Turborepo `cacheDir` (turborepo.dev, configuration reference and "Git Worktree Cache Sharing"): with no `cacheDir` set, a linked git worktree shares the main worktree's `.turbo/cache`; an explicit relative `cacheDir` such as `.turbo/cache` turns sharing off; cached outputs are restored without rewriting, so an output holding an absolute worktree path can point at another checkout.
  - Turborepo `--filter` (turborepo.dev, run reference): `...` before a target selects dependents; source-control filters go in `[]`, e.g. `--filter=...[<ref>]`. `--affected` exists and defaults to `...[main...HEAD]`.
  - pnpm filtering (pnpm.io, filtering): `pnpm --filter "...[<since>]" <cmd>` selects packages changed since `<since>` plus their dependents; recent pnpm compares against the merge base; needs Git 2.24 or newer.
  - **Not verified:** that worktree cache sharing first shipped in turbo 2.8. The docs describe the feature without a version. 5.1 checks it against turbo's release notes (see the assumption below).

## Conventions to enforce

- Edit the repo only, never `~/.claude/` (`.claude/rules/source-push-sync.md`).
- A hook that works unchanged on both tools lives in `agent-agnostic/hooks/`; one that needs a single tool's payload lives in `agent-specific/<tool>/hooks/` (`agent-agnostic/hooks/README.md`, last section; `docs/conventions.md`). The new guard reads only `tool_input.command`, which the Antigravity adapter supplies too, so it goes in `agent-agnostic/hooks/`, as `no-attribution-guard.sh` does.
- Every PreToolUse guard is wired through `guard-run.sh` (`agent-specific/claude/settings.json` PreToolUse block; `agent-specific/antigravity/hooks.json` `bash-guards`).
- Shared files under `agent-agnostic/` use neutral tool wording; `tests/neutral-wording.test.sh` checks it. "Monitor" is already named in the three agent files, so naming it again is fine.
- Few code comments, short plain wording, tests included (`minimal-code-comments`).
- Builders may not write the docs root (`agent-agnostic/hooks/scope-writes.sh`, builder deny-list for the plans and docs roots). Docs and the changelog go to the `documenter` at Record.
- This repo is public. No private project names, sizes, timings or costs in any file, commit, PR title or PR body (S12). The report's measurements stay out.
- No attribution trailers of any kind.
- If a guard denies a command, stop and report it.

## What the code does today

1. **Permissions.** `agent-specific/claude/settings.json` `permissions.ask` holds `Bash(sed -i:*)`, `Bash(sed --in-place:*)`, `Bash(awk -i:*)`, `Bash(awk --in-place:*)`; `permissions.deny` holds only git entries. `permissions.allow` holds `Bash(sed:*)` and `Bash(awk:*)`. The live `~/.claude/settings.json` has the same ask and deny lists. No `perl` entry exists in either file.
2. **The settings sync replaces ask and deny lists.** `sync-install.sh` `merge_settings`: lists from the source win wholesale ("source wins on scalars and lists"); only `permissions.allow` is unioned. So after the next sync the live `ask` list loses the in-place entries and the live `deny` list gains them. Nothing is left behind, and no hand edit of the install is needed. This is checked after landing (see Post-landing checks).
3. **Antigravity mirrors the lists in code.** `agent-specific/antigravity/hooks/agy-permissions.sh` has `DENY_PREFIX` (the git entries) and `ASK_PREFIX` (which holds `"sed -i", "sed --in-place", "awk -i", "awk --in-place"`). `tests/agy-port.test.sh` runs it.
4. **Agent shell rules.** `builder.md`, `coder.md` and `contract-tester.md` each have a Shell list with "Monitor, never sleep or until loops." and "Write/Edit, never `cat >` or `tee`." `tests/agent-shell-rules.test.sh` checks those lines in all three.
5. **No universal file mentions a production build.** `builder.md` phase 5 names format, lint and type checks; `dae/build.md` stage 4 runs the integration pass (affected-only tests, cross-lane criteria, `verify-run-scope.sh`). `diagnose.md` and `live.md` point at `build.md` stage 4, so they inherit any change there. `tests/test-scope-wiring.test.sh` (block "P3 build.md") checks `build.md`.
6. **The Monitor tool's input has a `command` field** (its schema), the same field name Bash uses.
7. **Status line.** `render()` in `statusline.py` builds `row1` (model, branch or directory) and `row2` (ctx, 5h, 1w) and joins `(row1, row2)`, skipping an empty row. `tests/statusline.test.sh` asserts the full output in three `check_eq` cases: no rate limits, the Antigravity Gemini case, and the narrow terminal.
8. **Hook registrations are pinned by a test.** `tests/hook-registrations.test.sh` lists every handler with its timeout and the handler count per (event, matcher) group, and fails on any handler outside the table.
9. **Tool-based layers.** `tool-based/AGENTS.md`: one dir per tech with `AGENTS.md` and `rules/`, every rule declaring `domain: <tech>`; layers install at project level, chosen from the project's manifests. There is no `turbo` layer. A rule's frontmatter is `name`, `description`, `domain` (`tool-based/vitest/rules/vitest-changed-tests.md`, `tool-based/godot/rules/godot-affected-tests.md`); a layer's `AGENTS.md` lists its rules under `## Rules` (`tool-based/vitest/AGENTS.md`). pnpm guidance lives in the `typescript` layer (`tool-based/typescript/rules/package-manager.md`, `domain: typescript`).
10. **The Vitest rule today** (`vitest-changed-tests.md`) says every dae stage runs `vitest --run --changed <ref>` or `vitest related --run <files>`, and that lint and type checks are outside it. It says nothing about workspaces, turbo or pnpm filters. `tests/test-scope-stack-rules.test.sh` checks its frontmatter and forbids phrases such as `once, at integration` and `full suite passes` in it and in `vitest/AGENTS.md`.
11. **`test-scope`** sends the affected-only command to "the stack rule's native affected-only command" first, and leaves lint, format and type checks out of its scope.

## Phase 1: Agent instructions

### 1.1: Edit/Write only, and no pgrep -f wait loops, in the three agent files

- **File scope:** `agent-agnostic/agents/builder.md`, `agent-agnostic/agents/coder.md`, `agent-agnostic/agents/contract-tester.md`, `tests/agent-shell-rules.test.sh`.
- **Specs:** S3, S4, S12
- **Pattern to follow:** the existing Shell list in each file; the `for f in ...; do check ...` loop in `tests/agent-shell-rules.test.sh`.
- **Change:** in each Shell list:
  - Widen the Write/Edit line: change files with Write or Edit only, never `cat >`, `tee`, or an in-place `sed -i`, `awk -i` or `perl -i`. The in-place `sed` and `awk` forms are denied.
  - Add one line: never wait with a `pgrep -f` loop (`while pgrep -f`, `until ! pgrep -f`), in Monitor too. `pgrep -f` matches the loop's own shell, so it never ends. Wait on a PID or a file, or use `pgrep -x`.
  - Keep "Monitor, never sleep or until loops." as it is.
- **Acceptance:**
  - Each of the three files names Write, Edit, `sed -i`, `awk -i` and `perl -i` in its Shell list.
  - Each names `pgrep -f`, a loop word (`while` or `until`) and the reason (its own shell, never ends).
  - Existing checks in `agent-shell-rules.test.sh` still pass.
- **Test approach:** add the checks above to the per-file loop in `tests/agent-shell-rules.test.sh`, each with the file's text removed in a negative control, as the file's existing control does.
- **Test oracle:** `new contract tests` for the new lines, `existing suite` for the rest.

### 1.2: Build once at the integration pass

- **File scope:** `agent-agnostic/agents/builder.md`, `agent-agnostic/skills/dae/build.md`, `tests/test-scope-wiring.test.sh`.
- **Specs:** S6, S12
- **Pattern to follow:** `builder.md` phase 5 sentence on automated checks; `build.md` stage 4 integration-pass sentence; block "P3 build.md" in `tests/test-scope-wiring.test.sh`.
- **Change:**
  - `builder.md` phase 5: a lane does not run the project's production build, unless the lane changes build config (the bundler, compiler or build-tool config). Its checks are affected-only tests, type checks and lint. The build runs once on the merged parent.
  - `build.md` stage 4, integration pass: if the project has a production build, run it once here on the merged parent, and route a failure like any other integration failure.
  - No change to `diagnose.md` or `live.md`; they point at `build.md` stage 4.
- **Acceptance:**
  - `builder.md` says a lane skips the production build and names the build-config exception.
  - `build.md` stage 4 says the build runs once at the integration pass.
  - Existing P3 checks still pass.
- **Test approach:** new checks in the P3 block of `tests/test-scope-wiring.test.sh` (and a builder check beside them), in its `has`/`hasi` style.
- **Test oracle:** `new contract tests`.

## Phase 2: Wait-loop guard

### 2.1: pgrep-loop-guard.sh and its test

- **File scope:** `agent-agnostic/hooks/pgrep-loop-guard.sh` (new, executable), `tests/pgrep-loop-guard.test.sh` (new), `agent-agnostic/hooks/README.md`.
- **Specs:** S5, S12
- **Pattern to follow:** `agent-agnostic/hooks/no-attribution-guard.sh` (reads the payload on stdin, takes `tool_input.command`, strips heredoc bodies, tokenizes with `shlex`, exits 2 with a reason on stderr, exits 0 on anything it cannot parse). Its test, `tests/no-attribution-guard.test.sh`, for the payload helpers.
- **Behavior:**
  - Reads `tool_input.command`. Empty or unparsable payload: exit 0.
  - Denies (exit 2) when `pgrep` sits in command position inside a `while` or `until` loop, in its condition or its body, and has `-f` (alone or in a short-flag cluster such as `-af`, `-fl`) or `--full`.
  - The deny message says why the loop never ends and what to use instead (a PID, a file, `pgrep -x`).
  - Ignores heredoc bodies and quoted text.
- **Acceptance, each a test case:**
  - Denied: `while pgrep -f x; do sleep 1; done`; `until ! pgrep -f x; do sleep 1; done`; `while true; do pgrep -af x || break; sleep 1; done`; `while pgrep --full x; do :; done`; the same loops after `cd /tmp &&`.
  - Allowed: `pgrep -f x` alone; `while pgrep -x node; do sleep 1; done`; `while pgrep node; do sleep 1; done`; `for i in 1 2 3; do pgrep -f x; done`; `grep -n "while pgrep -f" file`; a `cat > f <<'EOF'` heredoc whose body holds `while pgrep -f x`; an empty payload; a non-JSON payload.
  - The same command in a Monitor-shaped payload (`tool_name: Monitor`, `tool_input.command`) gives the same result as in a Bash payload.
  - A positive control: the test's deny cases fail if the guard file is replaced by one that exits 0.
- **README:** one section for the guard in `agent-agnostic/hooks/README.md`, beside the other guards: what it denies, why, and where it is wired (Claude `Bash` and `Monitor`, Antigravity `run_command`).
- **Test oracle:** `new contract tests`.

## Phase 3: Permissions and wiring

### 3.1: Claude settings: deny in-place sed/awk, wire the guard

- **File scope:** `agent-specific/claude/settings.json`, `tests/hook-registrations.test.sh`, `tests/settings-permissions.test.sh` (new).
- **Specs:** S1, S2, S5, S12
- **Pattern to follow:** the existing `permissions` lists and PreToolUse `Bash` entries in the same file; the TABLE and COUNTS blocks in `tests/hook-registrations.test.sh`; `tests/statusline.test.sh`'s `jq` read of the settings file for the new test.
- **Change:**
  - Remove `Bash(sed -i:*)`, `Bash(sed --in-place:*)`, `Bash(awk -i:*)`, `Bash(awk --in-place:*)` from `permissions.ask`; add them to the end of `permissions.deny`.
  - Add `~/.claude/hooks/guard-run.sh ~/.claude/hooks/pgrep-loop-guard.sh` (timeout 30) to the existing PreToolUse `Bash` group, and a new PreToolUse group with matcher `Monitor` holding the same command.
  - `tests/hook-registrations.test.sh`: add both rows to TABLE; the `Bash` group count goes from 6 to 7; a `PreToolUse/Monitor` group with count 1.
  - `tests/settings-permissions.test.sh`: asserts the four entries are in `deny` and not in `ask`, and that `Bash(sed:*)` and `Bash(awk:*)` stay in `allow`.
- **Acceptance:** the file parses with `jq`; both tests pass; nothing else in the file changes (`git diff` shows only these lines). The `Monitor` wiring is proven here only as registration; whether Claude Code fires it is a post-landing check, so S5's Monitor half is met only after that check passes.
- **Test oracle:** `new contract tests` for the new test file and rows, `existing suite` for the rest.

### 3.2: Antigravity: deny in-place sed/awk, wire the guard

- **File scope:** `agent-specific/antigravity/hooks/agy-permissions.sh`, `agent-specific/antigravity/hooks.json`, `tests/agy-port.test.sh`.
- **Specs:** S5, S7, S12
- **Pattern to follow:** `DENY_PREFIX` and `ASK_PREFIX` in `agy-permissions.sh`; the `bash-guards` entries in `hooks.json`; the `p_ask` checks near the `agy-permissions asks git push` case in `tests/agy-port.test.sh`; the adapter e2e cases there (`e2e adapter + branch-squash-guard ...`).
- **Change:**
  - Move the four in-place strings from `ASK_PREFIX` to `DENY_PREFIX`.
  - Add the guard to `bash-guards` in `hooks.json`, through `agy-hook-adapter.sh` and `guard-run.sh` like its neighbours.
  - `tests/agy-port.test.sh`: `sed -i 's/a/b/' f` and `awk -i inplace 1 f` give `deny`; plain `sed -n 1p f` still gives its current decision; one adapter e2e case where `while pgrep -f x; do sleep 1; done` on `run_command` gives `deny`.
- **Acceptance:** the new cases pass, existing `agy-port` cases pass, `hooks.json` parses with `jq`.
- **Test oracle:** `new contract tests` for the new cases, `existing suite` for the rest.

## Phase 4: Status-line footer

### 4.1: Usage row first, model and branch under it

- **File scope:** `agent-agnostic/hooks/statusline.py`, `tests/statusline.test.sh`.
- **Specs:** S8, S9, S12
- **Pattern to follow:** `render()` in `statusline.py` (the final join over `(row1, row2)`); the `check_eq` cases in `tests/statusline.test.sh`.
- **Change:** join the usage row first and the model/branch row second. Nothing else in the script changes. Renaming `row1`/`row2` to say what they hold is allowed.
- **Acceptance:**
  - No rate limits: output is `ctx 12%` then `Sonnet 4.6`.
  - Antigravity Gemini case: `ctx 31% │ 5h 14% (1h40m) │ 1w 4% (6d20h)` then `Gemini 4 Neon (High) │ main*`.
  - Narrow terminal: `5h 14% │ 1w 4%` then `Gemini 4 Neon`.
  - A payload with only usage, or only a model, prints one line, as today.
  - All other existing cases pass unchanged.
- **Test approach:** update the three `check_eq` expectations, rename their labels to the new order (today they say "stacks model and ctx on 2 rows", "stacks row 1 (model+branch) and row 2 (ctx+5h+1w)" and "narrow terminal omits reset deltas on row 2"), add one case asserting the first line is the usage row on Claude Code input with rate limits.
- **Docs:** `docs/statusline.md` (the row sentence and the example block) is in the docs root, which a builder may not write. The `documenter` updates it at Record; S9 is met there.
- **Test oracle:** `new contract tests` for the order, `existing suite` for the rest.

## Phase 5: Tool-based guidance for turbo and pnpm workspaces

All three rules apply only when the project really uses the tool; each says to check the manifest first, as `vitest-changed-tests.md` does (`tech-agnostic`). The placeholder `<parent>` is the lane's parent branch, the same ref the Vitest rule calls `<ref>`. No rule tells a project to add turbo where it is absent, or to replace pnpm. None of them uses the phrases `tests/test-scope-stack-rules.test.sh` forbids.

### 5.1: New turbo layer: worktree cache rule and affected-checks rule

- **File scope:** `tool-based/turbo/AGENTS.md` (new), `tool-based/turbo/rules/turbo-worktree-cache.md` (new), `tool-based/turbo/rules/turbo-affected-checks.md` (new), `tool-based/AGENTS.md`.
- **Specs:** S10, S11, S13, S12
- **Pattern to follow:** `tool-based/vitest/AGENTS.md` (short title, one line on when it applies, `## Rules` list) and `tool-based/vitest/rules/vitest-changed-tests.md` (frontmatter `name`/`description`/`domain`, then a short bullet list). The "Layers with real content" table in `tool-based/AGENTS.md`.
- **`turbo-worktree-cache.md`** (`domain: turbo`):
  - Applies only when the project already uses turbo (`turbo.json` and `turbo` in a manifest).
  - Use the turbo version that shares the local cache across git worktrees (2.8 or later, once confirmed; see the assumption), and leave `cacheDir` unset in `turbo.json`. An explicit `cacheDir` turns sharing off and gives each worktree its own cold cache.
  - Caveat: cached outputs are restored as stored. If a task's output holds an absolute worktree path, a cache hit can point at another checkout. For such a task, setting `cacheDir` (losing sharing) or removing the absolute path is the fix.
  - Changing `turbo.json` or the turbo version is the project's own change, made with the user's go-ahead, never as a side effect of a lane.
- **`turbo-affected-checks.md`** (`domain: turbo`):
  - Applies only when `turbo.json` exists.
  - Lane checks run through turbo, limited to what changed: `pnpm exec turbo run typecheck lint --filter='...[<parent>]'`, using the project's own task names (read them from `turbo.json`).
  - Tests: `pnpm exec turbo run test --filter='...[<parent>]' --filter='!<pkg>'`, one `!<pkg>` per affected package that uses Vitest, so the filter run never starts a Vitest package's `test` script; skip it when no package is left. Vitest packages run only through `vitest-changed-tests.md` (see 5.3).
  - Never add turbo to a project that does not have it.
- **`turbo/AGENTS.md`** lists both rules. **`tool-based/AGENTS.md`** gets a `turbo` row in the "Layers with real content" table.
- **Acceptance:** both rules have the three frontmatter keys with `domain: turbo` and `name` equal to the file name; the worktree rule names `cacheDir`, worktree, 2.8 (or the confirmed version) and the absolute-path caveat; the checks rule names `--filter='...[<parent>]'`, the `!<pkg>` exclusion, `typecheck`, `lint`, `test`, `vitest-changed-tests` and "never add turbo"; the AGENTS files list them.
- **Version check:** before writing the number, the builder confirms in turbo's release notes or changelog which version first shared the cache across worktrees. If it cannot confirm it, the rule names the feature and says to check the installed version's docs for "Git Worktree Cache Sharing", with no number, and the exit report says so. In that case the `documenter` edits S10 at Record to drop the number, with a Rounds row holding the old wording.
- **Test oracle:** `new contract tests` (written in 5.3).

### 5.2: pnpm workspace affected-checks rule in the typescript layer

- **File scope:** `tool-based/typescript/rules/pnpm-workspace-affected-checks.md` (new), `tool-based/typescript/AGENTS.md`.
- **Specs:** S11, S13, S12
- **Pattern to follow:** `tool-based/typescript/rules/package-manager.md` (same layer, same `domain: typescript`, pnpm only).
- **Rule:**
  - Applies only to a pnpm workspace (`pnpm-workspace.yaml`) with no `turbo.json`. With `turbo.json`, `turbo-affected-checks` applies instead.
  - Lane checks: `pnpm --filter '...[<parent>]' run typecheck` and `... run lint`, using the project's own script names. pnpm selects packages changed since the merge base with `<parent>`, plus their dependents.
  - Tests: `pnpm --filter '...[<parent>]' --filter '!<pkg>' run test`, one `!<pkg>` per affected package that uses Vitest; skip it when no package is left. Vitest packages run only through `vitest-changed-tests.md` (see 5.3).
  - Never replace pnpm, never add turbo.
- **`typescript/AGENTS.md`** lists the new rule beside `package-manager`.
- **Acceptance:** frontmatter with `domain: typescript` and the matching `name`; names `pnpm-workspace.yaml`, `turbo.json` (as the hand-off), `--filter '...[<parent>]'`, the `!<pkg>` exclusion, `typecheck`, `lint`, `test` and `vitest-changed-tests`.
- **Test oracle:** `new contract tests` (written in 5.3).

### 5.3: Reconcile the Vitest rule, and the contract test for all three

- **File scope:** `tool-based/vitest/rules/vitest-changed-tests.md`, `tool-based/vitest/AGENTS.md`, `tests/tool-based-affected-checks.test.sh` (new).
- **Specs:** S13, S10, S11, S12
- **Pattern to follow:** `tests/test-scope-stack-rules.test.sh` (frontmatter reader, `has`/`lacks`, positive control on a scratch file).
- **Which wins, written once in the Vitest rule and pointed at from the other two:**
  - Tests in a package that uses Vitest: Vitest's file-level `--changed` wins, because it is finer than a package filter. In a workspace, run it only in the affected packages that use Vitest, one `--filter '<pkg>'` each: `pnpm --filter '<pkg>' exec vitest --run --changed <parent>`. These packages are the ones the filter test run excludes with `!<pkg>`, so no package's tests run twice and none is missed.
  - Type checks and lint in every affected package, and tests only in affected packages that do not use Vitest: the workspace filter (`turbo-affected-checks` with `turbo.json`, else `pnpm-workspace-affected-checks`).
  - A single package with no workspace: this rule alone, as today.
- **Vitest edits:** add the bullets above to `vitest-changed-tests.md`, with one line saying its `<ref>` is the same ref the turbo and pnpm rules call `<parent>` (the lane's parent branch); keep every existing line and its meaning; `vitest/AGENTS.md` names the two new rules in one line.
- **`tests/tool-based-affected-checks.test.sh`:**
  - Frontmatter of the three new rules (`name`, `description`, `domain`).
  - The key strings named in 5.1 and 5.2 acceptance.
  - All three rules name each other where they hand off (turbo ↔ pnpm via `turbo.json`; both → `vitest-changed-tests`), and the Vitest rule names both.
  - None of the three new rules says "add turbo" except as a "never" line, and none tells a project to use npm or yarn.
  - None contains the forbidden phrases of `test-scope-stack-rules.test.sh`.
  - A positive control for every negative check, on a scratch file.
- **Acceptance:** the new test and `tests/test-scope-stack-rules.test.sh` pass; the two Vitest files keep their existing checks green.
- **Test oracle:** `new contract tests`.

## Lanes

Four lanes with disjoint file scopes:

| Lane | Subphases | Files |
|---|---|---|
| 1 | 1.1, 1.2 | `builder.md`, `coder.md`, `contract-tester.md`, `dae/build.md`, `tests/agent-shell-rules.test.sh`, `tests/test-scope-wiring.test.sh` |
| 2 | 2.1, 3.1, 3.2 | the new guard and its test, `hooks/README.md`, both settings/permission files, `hooks.json`, `tests/hook-registrations.test.sh`, `tests/settings-permissions.test.sh`, `tests/agy-port.test.sh` |
| 3 | 4.1 | `statusline.py`, `tests/statusline.test.sh` |
| 4 | 5.1, 5.2, 5.3 | `tool-based/turbo/**` (new), `tool-based/AGENTS.md`, `tool-based/typescript/rules/pnpm-workspace-affected-checks.md`, `tool-based/typescript/AGENTS.md`, `tool-based/vitest/**`, `tests/tool-based-affected-checks.test.sh` |

1.1 and 1.2 share `builder.md`, so they are serial in lane 1. Lane 4 is one lane because its three rules point at each other; 5.3 writes the shared test and the precedence, so it comes after 5.1 and 5.2. The guard and its wiring stay in one lane so the registration test always sees the file it names. No shared touchpoint crosses lanes, so no integration subphase is needed.

## Tests the orchestrator runs

Builders list tests as `skipped:` and the orchestrator runs them after each merge-back (as in the last run's plan). Affected-only: the test files for the changed files, nothing else.

- Lane 1: `tests/agent-shell-rules.test.sh`, `tests/test-scope-wiring.test.sh`, `tests/neutral-wording.test.sh`, `tests/agent-headers.test.sh`.
- Lane 2: `tests/pgrep-loop-guard.test.sh`, `tests/hook-registrations.test.sh`, `tests/settings-permissions.test.sh`, `tests/agy-port.test.sh`, `tests/sync-install-settings-merge.test.sh`, `tests/guard-run.test.sh`, `tests/neutral-wording.test.sh`.
- Lane 3: `tests/statusline.test.sh`.
- Lane 4: `tests/tool-based-affected-checks.test.sh`, `tests/test-scope-stack-rules.test.sh`.
- If the live shell guard refuses to run one plainly, run it with `tests/run-isolated.sh --sha256 <approved hash> <file>` (`docs/conventions.md`).

## Risks, open questions, decision points

### Decisions for the user

None are open.

### Settled by the user (plan gate, 12-16-26; words in `spec.md`)

- **Guard-hook edits in 2.1, 3.1, 3.2, 4.1:** "authorize".
- **D1, deny in-place `awk` too:** "Yes, block both (Recommended)". 3.1 and 3.2 move all four entries.
- **D2, guard or text only:** "Add the guard (Recommended)". 2.1 stays, with its wiring in 3.1 and 3.2.
- **D3, Antigravity in the same run:** "Yes, both tools (Recommended)". 3.2 stays.
- **D4, turbo note:** "Small turbo-only file (Recommended)" (option text: "Installs only into projects that use turbo."). Became 5.1's `turbo-worktree-cache` rule in a new `tool-based/turbo/` layer.
- **D5, lane checks:** "Turbo and pnpm guidance" (option text: "Add guidance for turbo and pnpm workspace filters, pointing at the Vitest rule."). Became 5.1's `turbo-affected-checks`, 5.2's pnpm rule and 5.3's reconciliation.

### Settled here, with the reason

- **The pnpm rule goes in the `typescript` layer,** beside `package-manager.md`, because that layer already owns pnpm. No new `pnpm` layer.
- **Vitest wins for tests, the workspace filter for everything else.** Vitest's `--changed` follows the import graph inside a package, so it runs fewer tests than a package filter and still reaches every consumer. The Vitest rule leaves type checks and lint out, so the filter owns those. Written once in the Vitest rule, pointed at from the other two, so the three cannot disagree.

### Risks

- **Prefix matching.** A deny on `Bash(sed -i:*)` matches only commands that start with `sed -i`. `sed -E -i ...` or `cd x && sed -i ...` may not be matched. The agent text is the second line of defense, which is why the report says it matters as much as the deny.
- **The deny also hits the main session.** An orchestrator or user session can no longer run `sed -i` through the Bash tool. Scripts and tests that call `sed -i` inside a script file are not affected (the permission matches the tool-call command only).
- **Guard false positives.** A loop that uses `pgrep -f` with a pattern that cannot match its own shell would also be denied. The deny message names the alternatives.
- **Guard fails open on a timeout,** like every guard; `guard-audit.sh` reports it.

### Assumptions not yet verified

- Claude Code runs PreToolUse hooks for the `Monitor` tool with matcher `Monitor`, and passes `tool_input.command`. The schema has a `command` field; the hook firing is checked after landing.
- `pgrep -f` matching the loop's own shell, as the report says. It follows from how `pgrep -f` reads full command lines; not re-run here.
- Turbo 2.8 as the first version with worktree cache sharing. It comes from the report; the docs read on 12-16-26 describe the feature with no version. 5.1 confirms it or leaves the number out.
- A `!<pkg>` filter next to `...[<parent>]` removes that package from the selection in both turbo and pnpm. Turbo's run reference lists `!` as "negate targets"; the combined form is not run here. The 5.1 and 5.2 builders confirm it in each tool's filter docs.
- `pnpm --filter '<pkg>' exec vitest --run --changed <parent>` behaves as each part's docs say when combined. Not run here; this repo has no pnpm workspace to try it in.

## Skill mapping

| Work | Who |
|---|---|
| 1.1, 1.2 | `builder` lane 1, with `coder` and `contract-tester` |
| 2.1, 3.1, 3.2 | `builder` lane 2, with `coder` and `contract-tester` |
| 4.1 | `builder` lane 3, with `coder` and `contract-tester` |
| 5.1, 5.2, 5.3 | `builder` lane 4, with `coder` and `contract-tester` |
| Running the tests | the orchestrator |
| `docs/statusline.md`, the guard in `docs/architecture.md` if it lists guards, the `turbo` row and the new `typescript` rule in `docs/tool-based.md`, `docs/changelog` | `documenter`, at Record |
| Removing the two taken entries from `unfinished-items.md`; re-saving any part that ends up dropped | the planner, at the Document stage's saving step |
| Gates | `review-plan`, `review-code`, `review-pr` |

## Post-landing checks

- After the merge and `sync-install.sh`, confirm the live `~/.claude/settings.json` has the in-place `sed` (and `awk`) entries under `permissions.deny` and none under `permissions.ask`. If the ask entries are still there, it becomes a known-issues entry about the settings merge.
- Run `sed -i 's/a/b/' /tmp/x` through the Bash tool in a fresh session; it must be denied, not asked. A prompt instead becomes a known-issues entry.
- In a fresh session, start a Monitor whose command is `while pgrep -f nothing-here; do sleep 1; done`; it must be denied by `pgrep-loop-guard.sh`. If it runs, Monitor does not fire PreToolUse hooks; record that in known issues.
- After `sync-install.sh --agy`, confirm `agy` denies `sed -i` and the wait loop on `run_command`. A failure becomes a known-issues entry.
- Look at the status line in both CLIs: usage on the first line, model and branch on the second. A wrong order becomes a new ask.
- The tool-based rules do not sync to `~/.claude/`. The next time a project that uses turbo or a pnpm workspace adds the layers, confirm a lane's checks follow the new rules and that a linked worktree reports turbo's shared cache. A failure becomes a known-issues entry.
