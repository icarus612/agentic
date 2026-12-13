# Wizard-only questions (rule + Stop hook) and Caveman (voice skill + unwired CLI) in the agentic installer

**Type:** `feature` · **Planner module:** `plan-feature` · **Spec:** `wizard-questions-caveman-12-12-26.spec.md` (sibling; holds the ask of record and S1–S21).

**Supersedes:** nothing.

**Revision:** this plan was rewritten after plan-gate round 1 (`rejected`, `plan-wrong`). The user then changed the Caveman scope twice. The spec's ask of record carries both changes verbatim, and the last one, "B", is what this plan implements. Under B:

- Caveman is the terse-voice skill plus the `caveman` CLI.
- The CLI is installed with every agent left unwired: no proxy, no `ANTHROPIC_BASE_URL`, no hooks.
- Remote Control keeps working.
- The proxy runs only when the user starts `caveman claude` themselves.

The **Round-1 disposition** table at the end maps every round-1 finding to its fix.

## Phase syllabus

- [ ] Phase 1: Wizard-only questions
  - [x] 1.1: Universal rule `ask-via-wizard`                                   (lane 1)
  - [x] 1.2: Stop hook `prose-question-guard.sh`                              (lane 1, after: 1.1)
  - [x] 1.3: Contract suite `tests/prose-question-guard.test.sh`              (lane 1, after: 1.2)
  - [x] 1.4: Wire the hook: `settings.json`, registrations test, hooks README  (lane 1, after: 1.3)
- [ ] Phase 2: Caveman CLI, installed unwired
  - [x] 2.1: Sandboxed real-install probe                                      (lane 2)
  - [x] 2.2: Helper `install-caveman.sh`                                       (lane 2, after: 2.1)
  - [x] 2.3: Contract suite `tests/install-caveman.test.sh`                    (lane 2, after: 2.2)
  - [x] 2.4: `sync-install.sh` calls the step                                  (lane 2, after: 2.3)
- [ ] Phase 3: Caveman voice
  - [x] 3.1: Vendor the voice skills, pinned to `v5.1.0`                       (lane 3, after: 2.1)
  - [x] 3.2: Always-on activation rule `caveman-activate`                      (lane 3, after: 2.1)
  - [x] 3.3: Contract suite `tests/caveman-vendored.test.sh`                   (lane 3, after: 3.1, 3.2)
- [ ] Phase 4: Integration
  - [x] 4.1: `agent-agnostic/AGENTS.md`: rules, Stop hook, helper, vendored skills (after: 1.4, 2.4, 3.3)
  - [x] 4.2: Landing docs: root README, `push-main`, `source-push-sync`        (after: 2.4, 3.3)
  - [x] 4.3: Whole-suite run and `bash -n` over every changed script          (after: 4.1, 4.2)
- [ ] Phase 5: Record
  - [x] 5.1: Docs-root pages and changelog                                     (after: 4.3)

## Goal & scope

**Goal.** There are two independent deliverables, taken from the spec's ask of record.

1. **Wizard-only questions.** A question to the user that needs an answer or a choice reaches the user through the AskUserQuestion wizard and never sits buried in prose.
   - A universal rule states this.
   - A Stop hook enforces it. A turn that ends on a prose question is blocked once, and the agent re-asks the question as a wizard.
2. **Caveman, scope B.** The agentic installer gives every machine the following.
   - **The Caveman terse-voice skills.** These are `caveman`, `ultracave` and `megacave`, pinned to upstream `v5.1.0`.
   - **The `caveman` CLI.** It is installed with pnpm, with telemetry off, cloud routing off, and **no agent wired**. That means nothing in `~/.claude/settings.json`, so Remote Control stays usable.

   Re-running the installer is safe, and needs no network once Caveman is present.

Not planned: S14 — dropped under scope B. With agents unwired, Caveman writes nothing into `settings.json` for the merge to preserve. The spec's Rounds table records the reason.

**In scope:** S1–S13 and S15–S21. **S14 is `dropped`** (see the spec's Rounds): with no agents wired, Caveman writes nothing into `settings.json` that the merge would need to preserve. **S20 is `OPEN, user to pick`** and maps to **D9**.

**Out of scope.** Each item is stated so the gate can challenge it.

- **`~/.claude/CLAUDE.md` is not edited.**
  - It is not a repo artifact; `git ls-files` finds no `CLAUDE.md`.
  - Claude Code loads `~/.claude/rules/*.md` at session start (code.claude.com/docs/en/memory, "User-level rules").
  - Round 1 confirmed this live. Three rules with no `@` import in `~/.claude/CLAUDE.md` are loaded today.
- **No agent wiring, no proxy, no `caveman claude` autostart.** The user runs `caveman claude` on demand. 5.1.0 has its own Remote Control path in that wrapper: it launches the host directly (`dist/index.js:17045-17047`).
- **No Antigravity Stop hook (D6).** The rules and the vendored skills do reach `~/.gemini/config/`. `sync-install.sh` maps `agent-agnostic/skills/*` and `agent-agnostic/rules/*` for both targets (`sync-install.sh:127,129`).
- **No `SubagentStop` wiring.** A subagent's final report goes to its caller, not to the user (S8).
- **No new bootstrap script.** `sync-install.sh` is the repo's only installer (D1).
  - The push-main skill runs it after every landing (`.claude/skills/push-main/SKILL.md` step 7).
  - A fresh machine runs it once from its main checkout.
  - The README states "Distribution is deliberately copy-paste, not symlinks or a setup script".
- **No upgrade automation.**
  - The CLI is installed only when it is missing (S11). Upgrading stays a manual `pnpm add -g @caveman-ai/cli@latest`.
  - The vendored skills move only when a later run re-pins them.
- **No `--check` reporting for the CLI.** The round-1 D4 is dropped. `--check` already covers the vendored skills and the rule as ordinary units: MISSING, STALE, ORPHAN.

## Stack & MAJOR versions

| Thing | Version | Verified from |
|---|---|---|
| Hook and installer language | bash. No `mapfile`, to keep macOS bash 3.2 working | `workflow-diff-check.sh:63` comment; every `agent-agnostic/hooks/*.sh` shebang |
| JSON handling inside hooks | inline `python3` (`no-attribution-guard.sh:11`, `sync-install.sh:159`). `jq` appears only in tests (`tests/hook-registrations.test.sh:56`) | files cited |
| Claude Code | 2.1.346 (`claude --version`) | The Stop input carries `stop_hook_active`, `last_assistant_message` and `transcript_path`. Exit 2 routes stderr back to the agent as the block reason (code.claude.com/docs/en/hooks, "Stop input", "Stop decision control") |
| Caveman CLI | `@caveman-ai/cli` 5.1.0. `engines.node ">=22.13"`, bins `caveman` and `cave`, Apache-2.0 | `pnpm view @caveman-ai/cli` |
| Caveman upstream for the skills | tag `v5.1.0` points at commit `35c0b3066f039a5e49f07faec2585270da15e37f`; `10715b5f423f79393c5a4b34730d6ba4b34003e8` is the tag object. `skills/{caveman,ultracave,megacave}/{SKILL.md,README.md}`; repo root `LICENSE` (Apache-2.0), `NOTICE` | `gh api repos/JuliusBrussee/caveman/git/ref/tags/v5.1.0`, `.../contents/skills/<name>?ref=v5.1.0` |
| `skills` CLI (only for D8 option b) | 1.10.1, `engines.node ">=22.20.0"`, MIT, repo `vercel-labs/skills` | `pnpm view skills` |
| Node on this machine | v24.15.0 | `node --version` |
| pnpm on this machine | 9.10.0, `PNPM_HOME=/home/icarus64/.local/share/pnpm` | `pnpm --version`, `pnpm bin -g` |

There is no JS manifest in this repo. pnpm is used only to install Caveman.

### Caveman CLI facts

Each fact below was read from the published 5.1.0 tarball, unpacked in the session scratchpad and never executed. The round-1 review re-checked them.

- **Install with `pnpm add -g`, never through a runner.**
  - The CLI treats a path inside a runner cache (npx, pnpm `dlx/`, bunx) as ephemeral (`EPHEMERAL_PATH`, `dist/index.js:4073`).
  - Setup started from a runner wires nothing itself. It installs a durable copy with `npm install -g` (`installDurableCli`, `dist/index.js:4199-4208`). That breaks the pnpm-only rule.
  - A pnpm global path such as `$PNPM_HOME/global/...` does not match `EPHEMERAL_PATH`.
- **Setup flags:** `setup [--yes] [--dry-run] [--only a,b] [--skip a,b] [--agents a,b|none]` (`dist/modules/onboard.js:15`).
  - `--agents none` parses to an empty list (`onboard.js:39-42`).
  - The agent set is computed as `wired ∪ (opts.agents ?? installed-on-first-run)` (`onboard.js:98`). So an empty list on a machine with nothing wired wires nothing.
  - Without `--agents`, a first run wires **every installed agent**. That is the round-1 blocking finding.
- **Modules all default on**, `routing` included (`dist/modules/registry.js:15-89`; the routing entry is `49-61`).
  - `output`, `input`, `waste-fixes` and `routing` each have `wiresAgents: true`.
  - With no agents selected, they wire nothing.
  - `routing` reaches Caveman Cloud only after the user signs in (`registry.js:56-61`). `--skip routing` turns it off outright.
- **What wiring would write**, and therefore what S18 must prove is absent:
  - `claudeProfileMutations` (`dist/index.js:9129-9185`) writes `env.ANTHROPIC_BASE_URL`, `env._CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL` and `env.ENABLE_TOOL_SEARCH` (`:9175-9176`).
  - INSTALL.md (Uninstall) says caveman also writes hook entries whose command contains the substring `caveman`.
  - Claude Code 2.1.196 and later refuse Remote Control unless `ANTHROPIC_BASE_URL` is `api.anthropic.com` (`dist/index.js:17045-17046`).
- **Telemetry.**
  - `caveman telemetry off` persists `{enabled:false, decidedAt, promptVersion}` to the config file (`telemetryOff`, `dist/index.js:1119-1130`).
  - `caveman telemetry status` prints JSON `{enabled, state, source, anonymous_id}` from `sessionTelemetryState()` (`telemetryStatus`, `dist/index.js:1088-1097`).
  - `DO_NOT_TRACK` set to anything other than empty or `0` yields `off/env` (`:850-853`).
  - `CAVEMAN_TELEMETRY` yields `on/env` or `off/env` (`:854-860`).
  - With neither variable set, a non-TTY run yields `off/runtime` (`:862-863`). `sessionTelemetryState` then upgrades that to the persisted `config` value if a decision exists (`:886-892`).
  - `CI` also forces `runtime` (`:862`, `:888`).
  - **So the only check that can fail is this one:** with `DO_NOT_TRACK`, `CAVEMAN_TELEMETRY` and `CI` all unset, `telemetry status` must give `state: off` **and** `source: config`.
- **Config home and setup state.**
  - The config home is `${CAVEMAN_HOME:-~/.caveman}` (`dist/modules/config-home.js:9-10`).
  - Setup has run once `cloud.json` there holds a `modules` object (`setupRan`, `onboard.js:59-63`). Applying modules writes that object (`dist/modules/apply.js:435`).
  - **Assumption A1:** that `--agents none` still reaches that write. 2.1 observes it.
- **Voice skills from the CLI.** The CLI package README says the voice skills are written on the first `caveman <agent>` run or on `caveman enable <agent>`, and an existing `SKILL.md` is never overwritten.
  - **Assumption A2:** that `setup --agents none` does **not** write them. 2.1 observes it.

### `skills` CLI facts

These were read from the published 1.10.1 tarball and matter only for D8 option (b).

- **No runner detection.** `pnpm dlx skills …` behaves exactly like `npx skills …`.
  - The negative check: `grep -rnoE "_npx|dlx|npm_config_user_agent|npm_execpath|bunx"` over `dist/` and `bin/` returned nothing.
  - The positive control: the same grep hits `dist/index.js:1658,4066` in the Caveman tarball, so the grep works.
  - `bin/cli.mjs` only imports `dist/cli.mjs`.
  - The only difference between the two runners is who fetches the package.
- **Paths it writes.**
  - The global canonical dir is `~/.agents/skills/<name>` (`getCanonicalSkillsDir`, `dist/_chunks/list-state.mjs:3240-3243`).
  - The Claude Code global dir is `~/.claude/skills/<name>` (`docs/agents.md:17`).
  - With a single target dir the default mode is **copy**, otherwise **symlink** (`defaultInstallMode`, `list-state.mjs:5221-5224`).
  - The global lock is `${XDG_STATE_HOME}/skills/.skill-lock.json`, or `~/.agents/.skill-lock.json` when `XDG_STATE_HOME` is unset (`getSkillLockPath`, `list-state.mjs:3864-3868`).
  - Pin syntax is `owner/repo@v1.2.3` (`docs/commands.md:21-22`).
- **Which agents it targets.**
  - Run inside a detected agent, for example from push-main inside Claude Code, a non-interactive install targets only the host agent plus the "universal" ones.
  - From a plain shell it targets every installed agent, or all agents if none is found (`nonInteractiveTargetAgents`, `list-state.mjs:5212-5220`).
  - Option (b) therefore pins `-a claude-code` explicitly.
- **Telemetry and network.**
  - Telemetry and the skills.sh security-audit request are both disabled by `DISABLE_TELEMETRY=1` or `DO_NOT_TRACK=1` (`isEnabled`, `list-state.mjs:3764-3766`; `docs/troubleshooting.md` "Telemetry").
  - The package needs Node ≥ 22.20, a stricter floor than the CLI's 22.13.

## Conventions to enforce

These are hard constraints, each with its source.

- **Hook shape.**
  - Read the payload from stdin.
  - Exit 0 early when `stop_hook_active` is true (`workflow-diff-check.sh:49-50`, `parent-tree-guard.sh:103-104`).
  - Block with exit 2 and put the reason on stderr (`workflow-diff-check.sh:200-207`).
  - Fail open on any infrastructure problem (`workflow-diff-check.sh` header).
  - Start with a header comment carrying SYNOPSIS and EXIT CODES, like every hook in `agent-agnostic/hooks/`.
- **JSON parsing in hooks uses inline `python3`**, like `no-attribution-guard.sh`. A missing `python3` means exit 0.
- **Tests** are standalone `tests/<name>.test.sh` scripts.
  - Use `pass`/`fail` counters and a `mktemp -d` sandbox removed by `trap`.
  - Put stub binaries on `PATH`.
  - Exit non-zero on any failure (`tests/pr-ready-hygiene-guard.test.sh:1-30`).
  - There is no runner; each suite is run as `bash tests/<file>`.
  - Assert on output content, never on exit status alone (`shell-discipline`).
- **Every settings.json hook registration is pinned by `tests/hook-registrations.test.sh`** (lines 23-49, 143-150).
- **The settings.json merge contract is unchanged in this run** (`sync-install.sh:22-40`). `tests/sync-install-settings-merge.test.sh` must pass with no edits.
- **Rule format.** Frontmatter with `name`, `description` and `domain: universal`, then `# Title`, then a short body (`agent-agnostic/rules/verify-dont-assume.md:1-5`; `docs/conventions.md:86-99`).
- **Nothing inside a rule or skill may name this repo's layout** (`AGENTS.md`).
- **pnpm only** for JS (user CLAUDE.md, "Package Manager"). The installer never issues `npm`, `npx` or `pnpm dlx` for the CLI (S9).
- **Vendored upstream content stays byte-identical** to the pinned upstream commit, so the pin can be verified. Additions sit beside it, never inside it. The one exception is 3.2's frontmatter, and D9 states it.
- **`minimal-code-comments`, `shell-discipline` and no attribution trailers** apply everywhere.
  - `check-diff-hygiene.sh` gates comments at builder teardown and at push-main step 4.
  - Tests must never touch the real `$HOME`, `~/.claude`, `~/.caveman` or the global pnpm dir (`tests/sync-install-settings-merge.test.sh:23`).
- **This repo lands through push-main.**
  - `sync-install.sh` refuses to run from a linked worktree or off `main` (`sync-install.sh:103-107`).
  - Tests exercise it from a throwaway git repo copy (`tests/sync-install-settings-merge.test.sh:44-64`).

## Phase 1: Wizard-only questions

Unchanged from round 1 except for line cites. The gate raised no finding against this phase.

**1.1: Universal rule `ask-via-wizard`**

- **File scope:** `agent-agnostic/rules/ask-via-wizard.md` (new); `tests/ask-via-wizard-rule.test.sh` (new).
- **Specs:** S1.
- **Pattern to follow:** `agent-agnostic/rules/optional-inputs-are-not-dead-code.md` for a short rule with a `**Why:**` line; `verify-dont-assume.md:1-5` for the frontmatter.
- **Content contract.**
  - Frontmatter: `name: ask-via-wizard`, a one-line `description`, `domain: universal`.
  - The body says:
    - Any question to the user that needs an answer or a choice goes through AskUserQuestion. Where AskUserQuestion does not exist, it goes through the harness's equivalent structured-question tool. It never goes out as prose.
    - It covers offers ("want me to…"), clarifications, approvals and option picks.
    - It does not cover rhetorical questions inside an explanation.
    - It does not cover a subagent's report to its caller.
    - The agent never ends a turn on prose that restates a question it just asked as a wizard.
    - Terse or "caveman" voice changes the style of prose, never the channel a question takes. This keeps the rule consistent with Caveman's own Auto-Clarity line on "questions you ask the user" (upstream `src/rules/caveman-activate.md`).
  - Name the enforcing hook by script name only.
  - No repo paths.
- **Acceptance criteria:**
  1. The frontmatter has all three keys and `domain: universal`.
  2. The body names `AskUserQuestion` and the fallback.
  3. A full sync of a throwaway repo copy into a temp `--home`, using the method of `tests/sync-install-settings-merge.test.sh:44-64`, lands `rules/ask-via-wizard.md` byte-identical.
  4. The rule contains no `agent-agnostic/` or `agent-specific/` path.
- **Test approach:** a contract suite covers criteria 1–4. Its positive control is the same grep finding `domain: universal` in an existing rule.
- **Test oracle:** `new contract tests`.

**1.2: Stop hook `prose-question-guard.sh`**

- **File scope:** `agent-agnostic/hooks/prose-question-guard.sh` (new, executable).
- **Specs:** S2, S3, S4, S5, S6, S7.
- **Pattern to follow:**
  - `workflow-diff-check.sh` for the Stop-hook shape and the early `stop_hook_active` exit.
  - `no-attribution-guard.sh` for the inline `python3` parse and the fail-open behaviour.
- **Behaviour contract:**
  1. If stdin is empty or not JSON, or `python3` is missing, exit 0.
  2. If `stop_hook_active` is true, exit 0. This gives one re-ask attempt per turn and no loops.
  3. If `last_assistant_message` is absent or blank, exit 0.
  4. Strip the following before looking for a question:
     - fenced code blocks: three or more backticks or tildes, with an unterminated fence running to the end of the text;
     - inline code spans;
     - blockquote lines;
     - straight and curly double-quoted spans;
     - URLs.
  5. Split the text into blocks on blank lines. Ignore headings, table rows (lines starting with `|`) and horizontal rules.
  6. The question zone is the last non-empty block. If that block is a list (`-`, `*`, `+`, `N.`, `N)`), the zone is the block just before it.
  7. A prose question exists when the zone's last sentence ends with `?`. Trailing `)`, `*` or `_` after the `?` still counts. An earlier `?` followed by a non-question sentence is rhetorical.
  8. Read `transcript_path` as JSONL.
     - Find the last real user prompt: a `type: user` entry whose content is a string, or contains a block that is not `tool_result`.
     - If any later `assistant` entry has a `tool_use` named `AskUserQuestion`, exit 0.
     - An unreadable or unparsable transcript does not exempt the turn.
  9. Otherwise print the reason to stderr and exit 2. The reason:
     - quotes the detected question, truncated to 200 characters;
     - names `ask-via-wizard`;
     - tells the agent to re-ask with AskUserQuestion, using the choices as options;
     - tells it not to restate the question in prose.
  - **Assumption A3:** the transcript shape in rule 8. The builder confirms it against one real transcript under `~/.claude/projects/` (read only) and cites the line before writing the parser.
- **Acceptance criteria:** the contract above, as exercised by 1.3. `bash -n` is clean and the file is executable.
- **Test oracle:** `new contract tests` (authored in 1.3).

**1.3: Contract suite `tests/prose-question-guard.test.sh`**

- **File scope:** `tests/prose-question-guard.test.sh` (new).
- **Specs:** S2, S3, S4, S5, S6, S7.
- **Pattern to follow:** `tests/pr-ready-hygiene-guard.test.sh`. Build payloads with `python3 -c 'import json…'`.
- **Cases.** Every case asserts both the exit code and the stderr content.
  - **Blocks, exit 2:**
    - a final "Want me to push this?";
    - an option list after "Which approach do you prefer?";
    - a final question in `**bold**`.
    - In each case stderr must contain the question text and `AskUserQuestion`.
  - **Allows, exit 0:**
    - a question only inside a fence;
    - a question only inside an inline code span;
    - a question only inside a blockquote;
    - a question only inside straight double quotes;
    - a question only inside curly double quotes;
    - "Why does it fail? Because X is null.";
    - a `## Why?` heading;
    - a table row containing `?`;
    - a final URL ending in `?q=1`;
    - a message with no question;
    - a question in an early paragraph only;
    - `stop_hook_active: true` with a blocking message;
    - an empty payload;
    - non-JSON input;
    - no `last_assistant_message`;
    - a transcript with an AskUserQuestion `tool_use` after the last real prompt.
  - **Transcript edges:**
    - An AskUserQuestion before the last real prompt still blocks.
    - A `tool_result`-only user entry after an AskUserQuestion is still exempt.
    - An unreadable transcript with a blocking message still blocks.
  - **Positive control first:** the blocking fixture must block before any other case runs.
- **Test oracle:** `new contract tests`.

**1.4: Wire the hook: `settings.json`, registrations test, hooks README**

- **File scope:** `agent-specific/claude/settings.json`; `tests/hook-registrations.test.sh`; `agent-agnostic/hooks/README.md`.
- **Specs:** S8, S16.
- **Pattern to follow:**
  - The `Stop` group in `agent-specific/claude/settings.json:238-259`.
  - The TABLE, COUNTS and `unscoped` blocks in `tests/hook-registrations.test.sh:23-49,135-150`.
  - The `worktree-reminder.sh` section of the hooks README.
- **Change:**
  - Append `{ "type": "command", "command": "~/.claude/hooks/prose-question-guard.sh", "timeout": 30 }` to `hooks.Stop[0].hooks`.
  - Add the matching TABLE row, raise the Stop count from 3 to 4, and add the `unscoped Stop` line.
  - Add a `### prose-question-guard.sh` README section covering what it blocks, its four exemptions, the one-shot cap, that it runs on `Stop` only, and the wiring snippet.
- **Acceptance criteria:**
  1. `jq .` succeeds on the settings file.
  2. `bash tests/hook-registrations.test.sh` exits 0, and its output lists the new handler under check 8.
  3. No `SubagentStop` key is added.
- **Test oracle:** `existing suite`.

## Phase 2: Caveman CLI, installed unwired

**2.1: Sandboxed real-install probe**

- **File scope:** no repo files. The observations go into the lane's exit report. The lane's builder relays them to the lanes that depend on them, which are 2.2 and 3.1–3.2, through their contracts.
- **Specs:** S21, and it informs S12, S13, S18 and S19.
- **Authority:** the user approved exactly **one** real install into a throwaway sandbox (spec, ask of record, "after plan-gate round 1"). This subphase is that install. No other subphase installs Caveman for real.
- **Procedure.**
  - Create one `mktemp -d` root. Point all of these into it: `HOME`, `CAVEMAN_HOME`, `PNPM_HOME`, the pnpm store and global dir (`--store-dir`/`--global-dir`, or the matching `pnpm config` env), and `XDG_STATE_HOME`.
  - Put `$PNPM_HOME` first on `PATH` and export `DO_NOT_TRACK=1`.
  - Before anything runs, record `stat`/`ls -la` of the real `~/.claude/settings.json`, `~/.claude/skills`, `~/.caveman` (which may be absent) and `$(pnpm root -g)`.
  - Run, in order, the exact sequence 2.2 will script:
    1. `pnpm add -g @caveman-ai/cli@latest`.
    2. `caveman --version`.
    3. `caveman setup --yes --skip routing --agents none`.
    4. `caveman telemetry off`.
    5. `env -u DO_NOT_TRACK -u CAVEMAN_TELEMETRY -u CI caveman telemetry status`.
  - Copy into the exit report: `$HOME/.claude/` as a full file list with hashes, `$HOME/.claude/settings.json` if it exists, `$CAVEMAN_HOME/cloud.json`, and the stdout of every command.
  - Delete the sandbox.
  - Re-run the same `stat`/`ls` and show the real paths are unchanged.
- **Observations the exit report must answer:**
  1. **A1:** does `cloud.json` hold a `modules` object after `--agents none`? If not, record which file or key 2.2 should probe for "setup has run" instead.
  2. **A2:** did setup write `caveman`, `ultracave` or `megacave` under `$HOME/.claude/skills/`, or anywhere else?
  3. **S18:** does `$HOME/.claude/settings.json` exist, and does it hold any of `env.ANTHROPIC_BASE_URL`, `env._CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL`, `env.ENABLE_TOOL_SEARCH`, or a hook handler containing `caveman`?
  4. **S12:** does the final status give `state: off` and `source: config`?
  5. **S13:** what does `caveman status --json` report for the `routing` module?
  6. Did setup download the Go binaries? Was any process left running? List `pgrep -fa caveman` before cleanup and kill only what the probe itself started.
- **Stop conditions.** Each of these is a `plan-wrong` kickback to the plan gate. The builder must not work around any of them.
  - If observation 3 finds any wiring.
  - If observation 2 finds setup wrote the voice skills. In that case the gate drops 3.1 and amends, per the coordinator's instruction "if it does, drop the separate skill install".
- **Acceptance criteria:**
  1. All six observations are recorded, with evidence.
  2. The before and after listings of the real home are identical.
- **Test oracle:** `equivalence check`. The real CLI's observed behaviour is compared against the contract 2.2 assumes.

**2.2: Helper `install-caveman.sh`**

- **File scope:** `agent-agnostic/hooks/install-caveman.sh` (new, executable). It is a helper, not a wired hook; helpers live in `hooks/` (`AGENTS.md`, "Helper scripts … sit in hook dirs … invoked explicitly, never wired").
- **Specs:** S9, S10, S11, S12, S13, S18.
- **Pattern to follow:**
  - `sync-install.sh` for the header, the `err()` helper and flag parsing.
  - `workflow-setup.sh` for an explicitly invoked helper.
- **Contract:** `install-caveman.sh [--dry-run]`. Steps run in order. Every `caveman` call except the step-4 verify runs with `DO_NOT_TRACK=1`.
  1. **Preflight (S10).** If any requirement below fails, print `install-caveman: SKIPPED — <requirement> (<fix>)` and exit 3.
     - `node` is on PATH and `process.versions.node` is ≥ 22.13.0, compared numerically by major and minor.
     - `pnpm` is on PATH.
     - `pnpm bin -g` exits 0.
  2. **Install if absent (S9, S11).**
     - "Present" means `command -v caveman` succeeds and `caveman --version` exits 0. Do not parse the version (R7).
     - If absent, run `pnpm add -g @caveman-ai/cli@latest`. Then resolve `caveman` again from PATH, falling back to `$(pnpm bin -g)/caveman`. If it is still missing, exit 1.
  3. **Setup if not yet run (S11, S13).**
     - "Ran" means `${CAVEMAN_HOME:-$HOME/.caveman}/cloud.json` parses and holds a `modules` object. If 2.1 reports otherwise, use the probe 2.1 names.
     - If setup has not run, run exactly `caveman setup --yes --skip routing --agents none`.
     - Never run `login`, `on`, `enable`, `providers`, `claude` or `wrap`.
  4. **Telemetry (S12).**
     - Run `caveman telemetry off`.
     - Then verify with `env -u DO_NOT_TRACK -u CAVEMAN_TELEMETRY -u CI caveman telemetry status`.
     - Parse the JSON and require `state == "off"` and `source == "config"`. Anything else exits 1 with the observed pair printed.
     - The verify call is the one caveman invocation without `DO_NOT_TRACK`. It cannot send anything: it reads state, and the state is already off.
  5. **No-wiring post-condition (S18).**
     - If `$HOME/.claude/settings.json` exists, parse it with `python3`.
     - Exit 1 if it holds `env.ANTHROPIC_BASE_URL`, `env._CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL`, `env.ENABLE_TOOL_SEARCH`, or any hook handler whose `command` contains `caveman`. The message names each key found and the fix `caveman disable claude`.
     - This runs on every invocation, so a later manual `caveman enable claude` surfaces at the next sync rather than silently breaking Remote Control.
     - **Assumption A5:** the user has not already put `ANTHROPIC_BASE_URL` in `~/.claude/settings.json` for another reason. If they have, the guard reports it, but it is not Caveman's. The message must say "found", not "Caveman wrote".
  6. **Report.** Print one line, `CAVEMAN: <installed|present> · setup <ran|already> · telemetry off (config) · agents unwired`, and exit 0.
  - `--dry-run` prints the commands it would run and runs only the preflight probes.
  - **Exit codes:** `0` done · `1` a step or post-condition failed · `2` usage error · `3` skipped by preflight.
- **Acceptance criteria:** the contract above, as exercised by 2.3.
- **Test oracle:** `new contract tests` (authored in 2.3).

**2.3: Contract suite `tests/install-caveman.test.sh`**

- **File scope:** `tests/install-caveman.test.sh` (new).
- **Specs:** S9, S10, S11, S12, S13, S18.
- **Pattern to follow:** `tests/pr-ready-hygiene-guard.test.sh`. Stubs live in `$TMP/bin` and log argv plus selected env vars.
- **Stubs:**
  - **`node`:** prints its version from an env var.
  - **`pnpm`:** `add -g` drops a `caveman` stub into a stub global bin. `bin -g` prints that dir, or exits 1 on demand.
  - **`caveman`:** logs argv and `DO_NOT_TRACK`.
    - `--version` prints `{"version":"5.1.0"}`.
    - `setup` writes `{"modules":{}}` to `$CAVEMAN_HOME/cloud.json`.
    - `telemetry off` writes the off decision into the stub's state.
    - `telemetry status` mirrors the real precedence. It returns `off/env` when `DO_NOT_TRACK` is set, `off/runtime` when no decision is persisted, and `off/config` when one is. The reviewer's form is that the stub returns `off`/`env` under `DO_NOT_TRACK` and `on`/`config` otherwise. A toggle can make it return `on/config`.
    - A mode makes `setup` write `env.ANTHROPIC_BASE_URL`, or a caveman hook, into `$HOME/.claude/settings.json`.
  - **Sentinels:** `npm` and `npx` stubs that fail the suite if invoked.
  - `HOME` and `CAVEMAN_HOME` live in the sandbox.
- **Cases:**
  - **Fresh run:** the call order is `pnpm add -g @caveman-ai/cli@latest`, then `caveman setup --yes --skip routing --agents none` (exact argv), then `telemetry off`, then `telemetry status`. Exit 0.
  - **Second run:** no `pnpm add`, no `setup`, `telemetry off` again, and `$HOME/.claude/` unchanged (compared by hash). Exit 0.
  - **CLI present, no `cloud.json`:** setup runs and install does not.
  - **Node versions:** 22.12 exits 3 with a message naming 22.13 and makes no `pnpm add`. 22.13.0 and 24.x pass.
  - **pnpm problems:** no `pnpm` exits 3. A failing `pnpm bin -g` exits 3 with a message naming `pnpm setup`.
  - **`DO_NOT_TRACK` on every call but one:** every logged `caveman` call except `telemetry status` shows `DO_NOT_TRACK=1`.
  - **The verify call must not inherit the override variables.** Run the suite with `DO_NOT_TRACK=1`, `CAVEMAN_TELEMETRY=0` and `CI=1` all exported. Assert that the logged environment of the `telemetry status` call shows all three unset. If the script dropped its `env -u`, the stub would return `off/env` or `off/runtime`, the script would exit 1, and this case would fail. The script gets no test-only switch for this.
  - **Missing decision fails:** if `telemetry off` writes nothing, status returns `off/runtime` and the script exits 1.
  - **`on/config` fails:** a status of `on/config` exits 1.
  - **No wiring commands:** no logged argv contains `login`, `routing` (other than `--skip routing`), `providers`, `enable`, `wrap` or `claude`.
  - **Wiring guard:** in setup-writes-`ANTHROPIC_BASE_URL` mode the script exits 1 and stderr names the key. Same for a caveman hook handler. Same for `ENABLE_TOOL_SEARCH`.
  - **`--dry-run`:** no install, no setup, no `telemetry off`.
  - **Sentinels:** `npm` and `npx` never fire.
- **Test oracle:** `new contract tests`.

**2.4: `sync-install.sh` calls the step**

- **File scope:** `agent-agnostic/hooks/sync-install.sh`; `tests/sync-install-caveman.test.sh` (new). `tests/sync-install-settings-merge.test.sh` must pass **unedited**.
- **Specs:** S9, S15, S18.
- **Pattern to follow:** flag parsing (`sync-install.sh:80-91`) and the per-target loop (`:112-301`).
- **Changes.**
  1. Add the `--no-caveman` flag to the parser, the usage line and the header MODES.
  2. Run the step after the claude target's units have synced. Conditions: the claude target is selected, not `--check`, `custom_home` is empty, and `--no-caveman` is absent.
     - Run `"$root/agent-agnostic/hooks/install-caveman.sh"`, the source copy, so a fresh machine needs nothing preinstalled.
     - Exit 3: print the step's SKIPPED line and continue.
     - Any other non-zero exit: print `sync-install: caveman step failed (exit N)` and **keep the sync's own exit status** (D3).
  3. `merge_settings` is **not** changed. Round 1's D2 is dropped; see the disposition table.
- **Acceptance criteria.** Each is proven in the new suite, which works on a throwaway repo copy:
  1. With `--home` set, the step never runs. A sentinel `install-caveman.sh` that fails when executed proves this.
  2. With `--no-caveman`, it never runs.
  3. With `--check`, it never runs.
  4. With `--home` unset, `HOME` sandboxed and a stub `install-caveman.sh` that logs, it runs exactly once.
  5. A stub that exits 3 leaves the sync's exit at 0 and prints SKIPPED.
  6. A stub that exits 1 leaves the sync's exit at 0 and prints the failure line.
  7. `tests/sync-install-settings-merge.test.sh` passes unchanged.
- **Test oracle:** `new contract tests`, plus the `existing suite` for the merge.

## Phase 3: Caveman voice

The default plan implements the recommended options: **D8 (a)**, vendor the skill files, and **D9 (a)**, install the activation rule. If the gate picks D8 (b), 3.1 is replaced by a skills-install step inside `install-caveman.sh`. That moves it into lane 2, after 2.2. Its delta is spelled out under D8. If the gate picks D9 (b), 3.2 is closed `- [dropped]` and S20 is marked `dropped`.

**3.1: Vendor the voice skills, pinned to `v5.1.0`**

- **File scope:**
  - `agent-agnostic/skills/caveman/`, `agent-agnostic/skills/ultracave/`, `agent-agnostic/skills/megacave/` (all new). Each holds its upstream `SKILL.md` and `README.md` byte-identical, plus `LICENSE` and `NOTICE` copied byte-identical from the upstream repo root, and `UPSTREAM`.
  - `UPSTREAM` is new. It holds the repo URL, tag `v5.1.0`, commit `10715b5f423f79393c5a4b34730d6ba4b34003e8`, and a `sha256  <file>` line for each vendored file.
- **Specs:** S19.
- **Pattern to follow.**
  - Whole-directory skills such as `agent-agnostic/skills/pixel-art/`. `sync-install.sh` copies skill dirs whole and propagates deletions (`sync-install.sh:42-46,220-223`).
  - For the license, Apache-2.0 §4 requires the license and NOTICE to travel with any redistribution. Because sync-install copies each skill dir as a unit, putting the files in each dir keeps them with the skill on install.
- **Procedure.**
  - Fetch each file from the pinned commit, never from `main`: `gh api repos/JuliusBrussee/caveman/contents/<path>?ref=10715b5f… -H "Accept: application/vnd.github.raw"`.
  - Write the files unmodified.
  - Generate `UPSTREAM` from the fetched bytes.
  - Do not add frontmatter keys to the vendored `SKILL.md` files (R8).
- **Acceptance criteria:**
  1. Each vendored file's sha256 equals the one recorded in `UPSTREAM`.
  2. Those hashes equal a fresh fetch at the pinned commit. The builder runs this check once and records it in the exit report.
  3. Each `SKILL.md` frontmatter `name` equals its directory name.
  4. Nothing under these dirs is a hook or a settings file.
- **Test oracle:** `new contract tests` (authored in 3.3).

**3.2: Always-on activation rule `caveman-activate`**

- **File scope:** `agent-agnostic/rules/caveman-activate.md` (new).
- **Specs:** S20 (`OPEN, user to pick`, D9).
- **Content.**
  - Frontmatter: `name: caveman-activate`, a `description` stating that it is upstream Caveman's activation rule, pinned to v5.1.0, and Apache-2.0; `domain: universal`.
  - The body is byte-identical to upstream `src/rules/caveman-activate.md` at the pinned commit (1314 bytes).
  - Upstream generates that file from `skills/caveman/SKILL.md` (`skills/activation-rule.mjs` header), so it stays consistent with 3.1.
  - The repo's rule convention requires the frontmatter, so the frontmatter is the one addition. The body stays verbatim and is hash-checked in 3.3.
- **Why it exists.** Without hooks, the skill alone answers only to `/caveman` in each session. The upstream README says "Type `/caveman` … if it doesn't start on its own". An always-on rule makes replies terse in every session and every agent that loads `~/.claude/rules` or `~/.gemini/config/rules`, and it does so with no hook. "Terse replies everywhere" is quoted from the user's ask under option A. B keeps "terse-voice skill" but does not repeat "everywhere". That is why S20 is the user's pick.
- **Acceptance criteria:**
  1. The frontmatter has all three keys.
  2. The body after the frontmatter hashes equal to upstream's.
  3. `UPSTREAM` in `agent-agnostic/skills/caveman/` records the rule's upstream path and hash. `rules/` has no sibling-file convention, so the record lives there.
- **Test oracle:** `new contract tests` (authored in 3.3).

**3.3: Contract suite `tests/caveman-vendored.test.sh`**

- **File scope:** `tests/caveman-vendored.test.sh` (new).
- **Specs:** S19, S20.
- **Pattern to follow:** the offline structure checks in `tests/pixel-art-skill.test.sh`.
- **Cases:**
  - Every file listed in each `UPSTREAM` exists and matches its sha256.
  - No vendored dir contains a file that `UPSTREAM` does not list, apart from `UPSTREAM` itself.
  - The `caveman-activate.md` body, with frontmatter stripped, matches its recorded hash.
  - Each `SKILL.md` `name` equals its dir name.
  - A full sync of a throwaway repo copy into a temp `--home` lands all three skill dirs and the rule. A second `--check` against that home prints `CHECK (claude): clean`. This proves the vendored units are ordinary, offline and idempotent sync units.
  - The temp home's `settings.json` gains no `env` and no caveman hook, because the sync merges only the repo source.
  - **Positive control:** flipping one byte in a copied vendored file makes the hash case fail.
  - The suite makes no network call. It runs with `PATH` stripped of `curl` and `gh` stubs that fail if invoked.
- **Test oracle:** `new contract tests`.

## Phase 4: Integration

**4.1: `agent-agnostic/AGENTS.md`: rules, Stop hook, helper, vendored skills**

- **File scope:** `agent-agnostic/AGENTS.md`. This is the shared touchpoint, and all three lanes need lines in it.
- **Specs:** S16.
- **Pattern to follow:**
  - The rules table row at `agent-agnostic/AGENTS.md:59`.
  - The global-hook paragraph at `:152`.
  - The helper list at `:198`.
- **Change:**
  - Add rows for `ask-via-wizard` and, if D9 (a), `caveman-activate`.
  - Mention `prose-question-guard.sh` beside the other `Stop` hooks.
  - Add `install-caveman.sh` to the helpers.
  - Add one sentence noting that `caveman`, `ultracave` and `megacave` are vendored upstream skills, pinned by `UPSTREAM`, and kept byte-identical.
- **Acceptance criteria:** the entries exist and match the shipped names and wiring.
- **Test oracle:** `existing implementation`. Contract-tester only, no coder.

**4.2: Landing docs: root README, `push-main`, `source-push-sync`**

- **File scope:** `README.md`; `.claude/skills/push-main/SKILL.md`; `.claude/rules/source-push-sync.md`.
- **Specs:** S16.
- **Change.**
  - **README Install** gets a step: run `agent-agnostic/hooks/sync-install.sh` once from the main checkout. That one run installs the vendored voice skills (and the activation rule, if chosen). It also installs the `caveman` CLI with pnpm: telemetry off, cloud routing skipped, **no agent wired**. The README also covers:
    - the requirements (Node 22.13+, and pnpm with `pnpm setup` done);
    - `--no-caveman`;
    - the manual upgrade command;
    - `caveman claude` as the opt-in proxy session;
    - why nothing is wired (Remote Control);
    - re-pinning the skills (refetch at a new tag, regenerate `UPSTREAM`).
  - **push-main step 7** notes that the sync runs the Caveman step and that a failure there does not fail the sync. Step 8 reports the `CAVEMAN:` line.
  - **`source-push-sync` step 3** gains one sentence.
  - Fold in 2.1's observations where they correct anything.
- **Acceptance criteria:**
  1. No file names `npx` or `npm` as the install route.
  2. Every flag and requirement matches 2.2 and 2.4 as shipped.
  3. `check-diff-hygiene.sh` is clean.
- **Test oracle:** `existing implementation`. Contract-tester only, no coder.

**4.3: Whole-suite run and `bash -n` over every changed script**

- **File scope:** none written.
- **Specs:** S1, S2, S8, S9, S15, S18, S19.
- **Procedure:**
  - Run every `tests/*.test.sh` on the merged parent branch and record each exit status.
  - Run `bash -n` on every changed `.sh`.
  - Run `jq .` on `agent-specific/claude/settings.json`.
  - Run `check-diff-hygiene.sh` over the run diff.
- **Acceptance criteria:**
  1. Every suite exits 0.
  2. Any suite that already failed on base `a959137` is listed with its base result.
- **Test oracle:** `existing suite`.

## Phase 5: Record

**5.1: Docs-root pages and changelog**

- **Executor:** the Record-stage `documenter`, via `document-local`. This subphase is **not** dispatched to a builder lane, because builders are denied the docs root (`agent-agnostic/hooks/scope-writes.sh:310-322`).
- **File scope:** `docs/conventions.md`; `docs/architecture.md`; `docs/known-issues.md`; `docs/changelog`.
- **Specs:** S17.
- **Change.**
  - **`docs/conventions.md:102-105`:** the universal rule count goes from 14 to 15, or 16 with D9 (a), and the list gains the new names.
  - **`docs/architecture.md:47`:** fix the stale "(10)". Describe the new Stop hook and the Caveman install.
  - **`docs/known-issues.md`:**
    - The vendored skills break the house frontmatter convention on purpose (R8).
    - The CLI is unwired, and `caveman claude` is the only way the proxy runs.
    - The env-block replacement claim from `artifact-locations` stays **UNCERTAIN** (A4). It matters only if a user wires Caveman themselves.
    - Add the 2.1 observations.
  - **`docs/changelog`:** one entry.
- **Acceptance criteria:** the counts match `ls agent-agnostic/rules | wc -l`, and the pages agree with the shipped scripts.
- **Test oracle:** `existing implementation`.

## Lanes

There are three lanes with disjoint file scopes.

- **Lane 1, wizard:**
  - `agent-agnostic/rules/ask-via-wizard.md`
  - `agent-agnostic/hooks/prose-question-guard.sh`
  - `agent-agnostic/hooks/README.md`
  - `agent-specific/claude/settings.json`
  - `tests/ask-via-wizard-rule.test.sh`
  - `tests/prose-question-guard.test.sh`
  - `tests/hook-registrations.test.sh`
- **Lane 2, CLI:**
  - `agent-agnostic/hooks/install-caveman.sh`
  - `agent-agnostic/hooks/sync-install.sh`
  - `tests/install-caveman.test.sh`
  - `tests/sync-install-caveman.test.sh`
  - 2.1 writes no repo file.
- **Lane 3, voice:**
  - `agent-agnostic/skills/{caveman,ultracave,megacave}/**`
  - `agent-agnostic/rules/caveman-activate.md`
  - `tests/caveman-vendored.test.sh`

Shared files are hoisted, so no two lanes write the same file:

- `agent-agnostic/AGENTS.md` and the landing docs move to 4.1 and 4.2.
- The docs root moves to 5.1.

**Cross-lane edges.**

- **3.1 and 3.2 run after 2.1.** The probe decides whether a separate skill install is needed at all (A2). Lane 3 starts only once lane 2's probe has reported.
- **Read-only uses of `sync-install.sh`.** The tests in 1.1 and 3.3 run `sync-install.sh` with `--home`, and 2.4 edits that file. S15 means the Caveman step never runs under `--home`, so both tests behave the same against either version of the file.

## Risks, open questions, decision points

### Decision points (the human gate settles these)

- **D1: Where the Caveman step lives.** Kept from round 1, unchallenged.
  - **(a), recommended:** a helper `install-caveman.sh` called by `sync-install.sh`.
  - (b) A separate bootstrap script.
  - (c) Docs only.
- **D3: A failed CLI step does not fail `sync-install.sh`.**
  - **(a), recommended:** report it loudly, and keep the exit status about repo files.
  - (b) Fail the sync.
- **D6: Antigravity.**
  - **(a), recommended:** the rules and vendored skills reach `~/.gemini/config/`, but the Stop hook does not, in this run.
  - (b) Port the hook through `agy-hook-adapter.sh` now. That needs an unverified agy stop-event equivalent.
- **D8: How the voice skills get installed.** This is new, and it was required by the coordinator.
  - **(a), recommended: vendor and sync them** (3.1).
    - The three skill dirs are copied byte-for-byte from the pinned commit into `agent-agnostic/skills/`, with `LICENSE`, `NOTICE` and a hash manifest.
    - `sync-install.sh` installs them exactly like agentic's own skills: whole-dir copy, deletions propagated, `--check` drift reporting.
    - Pros:
      - Pinned and tamper-evident.
      - Idempotent.
      - **No network at sync time.**
      - No extra Node floor.
      - No third-party CLI with its own telemetry or audit calls.
      - Reaches both install targets.
      - `--check` stays clean.
    - Cons:
      - Upgrades are a deliberate re-pin. They are not automatic.
      - Upstream text in the repo departs from the frontmatter convention (R8).
  - **(b) `pnpm dlx skills@1.10.1 add JuliusBrussee/caveman@v5.1.0 --skill caveman --skill ultracave --skill megacave -g -a claude-code -y`, with `DO_NOT_TRACK=1`, inside `install-caveman.sh`.** It removes with `pnpm dlx skills remove … -g`.
    - The source shows it behaves the same as the README's `npx skills add …`, because the CLI has no runner detection.
    - It writes:
      - `~/.claude/skills/<name>/` in **copy** mode, since there is a single target dir (`defaultInstallMode`). Without `-a`, it would also write to every detected agent's dir, and possibly `~/.agents/skills/<name>` with symlinks.
      - The global lock `~/.agents/.skill-lock.json`, or under `$XDG_STATE_HOME/skills/`.
    - Cons:
      - It needs the network and Node ≥ 22.20 on every fresh install.
      - Without `-a` its targets change depending on whether it runs inside an agent.
      - **`sync-install.sh --check` would report the copied files as `ORPHAN`, which is drift and exit 1, at every SessionStart.** The check flags any file under `~/.claude/skills` that has no repo source (`sync-install.sh:256-262`). `--check` would then need its own exception list.
    - If chosen, 3.1 is replaced by a step 2b in 2.2. Lane 3 keeps only 3.2 and its test. 2.3 gains stubs for `pnpm dlx skills`.
- **D9: Always-on activation (S20).**
  - **(a), recommended:** install upstream's activation rule as `agent-agnostic/rules/caveman-activate.md` (3.2). Replies are terse every session in every agent that loads the rules, with no hook.
  - (b) Skill only. The voice is on only after `/caveman`, each session.
  - (a) matches "terse replies everywhere" from the user's option-A wording. B's wording keeps "terse-voice skill" but drops "everywhere".
  - Either way, the wizard rule keeps the question channel, and Caveman's own Auto-Clarity keeps question prose plain.

Round 1's D2 (merge preservation), D4 (`--check` CLI line), D5 (network probe: now approved) and D7 (routing re-assert asymmetry) are **dropped**: scope B makes each of them moot. See the disposition table.

### Risks

- **R1: Stop-hook false positives.** The one-shot cap bounds the cost to one extra turn. Misses like "Should I proceed? Let me know." are accepted on purpose.
- **R2: Headless `claude -p` sessions.** Such a session gets one blocked stop, then ends.
- **R3: The user's own CLAUDE.md conflicts with the new rule.** Its "Would you like me to …?" template contradicts `ask-via-wizard`. The planner does not edit that file.
- **R4: A user may wire Caveman by hand later.** If they run `caveman claude` or `caveman enable claude`, the 2.2 post-condition reports it at the next sync, with the fix. The installer never undoes it on its own.
- **R6: Caveman shells out to npx or npm internally.** It does so only from a runner, or in its `skills` subcommand (`dist/index.js:2513`). The step never calls either.
- **R7: `caveman --version` might not parse.** The step treats any exit-0 `--version` as "present", and does not parse it.
- **R8: Vendored `SKILL.md` frontmatter lacks the house fields.** It has no `domain`, `model` or `rules` keys (`AGENTS.md`, Contributing). It is kept byte-identical so the pin can be verified. No test in `tests/` enforces skill frontmatter today: only `pixel-art-skill.test.sh` and `spec-format.test.sh` grep `domain:`, each for its own file. A later frontmatter linter must exempt dirs that hold `UPSTREAM`.
- **R9: The CLI may download Go binaries during setup.** It may also install `caveman-blocks` through the `scripts` module, which defaults on. 2.1 observes whether either happens. Neither wires an agent.

### Assumptions the gate should challenge

- **A1:** `--agents none` still writes `modules`. Observed in 2.1.
- **A2:** setup with `--agents none` writes no voice skills. Observed in 2.1, with a stop condition.
- **A3:** the transcript JSONL shape. Verified by the builder before 1.2.
- **A4:** the env-block wholesale-replace claim. UNCERTAIN, docs only.
- **A5:** a pre-existing `ANTHROPIC_BASE_URL` belongs to the user, not to Caveman. The guard reports it neutrally.

## Round-1 disposition

| Round-1 finding | Disposition |
|---|---|
| [blocking] `--skip routing` still wires Claude through the proxy | **Fixed by scope B.** Setup runs with `--agents none` (`onboard.js:39-42,98`). New S18 forbids `ANTHROPIC_BASE_URL`, `_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL`, `ENABLE_TOOL_SEARCH` and caveman hooks. 2.2 step 5 enforces it at runtime. 2.3 tests the guard. 2.1 observes it for real. |
| [blocking] The S12 verify could not fail under `DO_NOT_TRACK` | **Fixed.** Verify uses `caveman telemetry status` (it prints `source`, `dist/index.js:1088-1097`; `status --json` does not), with `DO_NOT_TRACK`, `CAVEMAN_TELEMETRY` and `CI` unset, and requires `off` + `config`. The 2.3 stub mirrors the real precedence, with cases that fail when the variable leaks or the decision is missing. |
| [non-blocking] Wrong line cites | **Re-cited:** `installDurableCli` → `dist/index.js:4199-4208`; routing entry → `registry.js:49-61`; scope-writes deny-list → `scope-writes.sh:310-322`. The `--version` parse is at `:4136`, and `telemetryStatus` is at `:1088`. |
| [non-blocking] Repo claims verified | No change needed. |
| [non-blocking] R5/A4 unverified | Kept as A4, marked UNCERTAIN in 5.1. It matters only if a user wires Caveman. |
| [non-blocking] No spec for Remote Control | **Added S18**, plus the test in 2.3 and the observation in 2.1. |
| [non-blocking] Lane disjointness | Re-checked for three lanes (see Lanes). |
| Q1 / D8 (review's) | Adopted: `--agents none`, with wiring left to the user (`caveman claude`). |
| Q2 "all agents" | Under B, "all agents" means the CLI is installed for every agent to use on demand. The rule and vendored skills reach both install targets. |

## Skill mapping

| Part | Executes |
|---|---|
| Lanes 1, 2, 3 | `builder` agents in child worktrees `feature/wizard-questions-caveman-l1`, `-l2`, `-l3`; `coder` and `contract-tester` per packet inside each |
| 2.1 | lane-2 builder, run directly (no coder): the one approved sandbox install |
| 4.1–4.3 | a builder on the parent branch after all three lanes have merged back |
| Gates | `review-plan` (round 2), `review-code` |
| 5.1 | `documenter` → `document-local` |
| Landing | `push-main`: squash to `main`, push with confirmation, then `sync-install.sh <range>`. This is the first real Caveman install on this machine. |
