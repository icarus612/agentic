# Spec: wizard-questions-caveman

### Ask of record

**12-12-26 — copied verbatim from the run's progress-log.md "Ask of record" section**

**12-13-26** — give me the questions as a fucking wizard, and is there not a hook/rule about all questions comming through as a fucking wizard?.... they get lost in all your extra talk. can you install caveman too and add it to agentic when it gets installed on a computer (like in the repo) (by julius brussee)

**12-13-26 — wizard answers** — Wizard rule: Rule + hook (a universal rule, plus a Stop hook that blocks ending a turn on a question asked as prose so it gets re-asked as a wizard). Caveman: Full CLI, telemetry off (all agents; agentic's installer runs 'caveman telemetry off' and leaves cloud routing off).

Orchestrator context, not the user's words: caveman is github.com/JuliusBrussee/caveman, Apache-2.0, v5.1.0. Full install: npx @caveman-ai/cli@latest (Node 22.13+). Telemetry opt-out: caveman telemetry off or DO_NOT_TRACK=1. Cloud routing stays off unless signed in; caveman off routing and caveman providers cloud off also exist. Config at ~/.caveman/caveman.yaml. Existing memory gate-decisions-as-wizard covers gate decisions only; no rule or hook exists.

**12-12-26 — appended, copied verbatim from the run's progress-log.md "Ask of record" section after plan-gate round 1**

**12-13-26 — wizard answers after plan-gate round 1 (rejected, plan-wrong)** — Sandbox run: Allow sandbox (one real Caveman install into temporary HOME, PNPM_HOME and CAVEMAN_HOME, deleted afterwards, with DO_NOT_TRACK=1). Caveman: A: Voice skill only (terse replies everywhere, nothing else installed; no caveman CLI, no proxy wiring, no ANTHROPIC_BASE_URL; Remote Control must keep working). This replaces the earlier 'Full CLI, telemetry off' answer.
**12-13-26 — appended, correction** — sorry i meant to do b not a

(B = voice skill + caveman command: terse-voice skill with no proxy wiring, plus the caveman CLI installed with telemetry off and cloud routing off, agents left unwired; proxy only on demand via 'caveman claude'; Remote Control keeps working.)

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | A universal rule file in `agent-agnostic/rules/` (frontmatter `domain: universal`) states that every question to the user that needs an answer or a choice goes through the AskUserQuestion wizard (or the harness's equivalent structured-question tool), never as prose; `sync-install.sh` installs it to `~/.claude/rules/` with no other wiring. | `met` |
| S2 | A Stop hook blocks the end of a turn (exit 2, stderr reason that quotes the detected question and tells the agent to re-ask it via AskUserQuestion) when the turn's final assistant message ends on a prose question to the user. | `met` |
| S3 | The Stop hook does not block when the only question marks sit inside fenced code blocks or inline code spans. | `met` |
| S4 | The Stop hook does not block when the question sits only inside quoted text: blockquote lines (`>`) or double-quoted spans (straight or curly), which is how quoted user text appears. | `met` |
| S5 | The Stop hook does not block rhetorical or structural question marks: a question that is not the last sentence of its block (answered in the same block), a markdown heading, a table row, or a URL query string. | `met` |
| S6 | The Stop hook does not block when an AskUserQuestion tool call was made in the same turn (after the last real user prompt in the transcript). | `met` |
| S7 | The Stop hook exits 0 without blocking when `stop_hook_active` is true, and fails open (exit 0) on an empty or unparsable payload, a missing `last_assistant_message`, an unreadable transcript, or a missing `python3`. | `met` |
| S8 | The Stop hook is registered in `agent-specific/claude/settings.json` under `Stop` only (not `SubagentStop`) with an integer timeout and no `if`, and `tests/hook-registrations.test.sh` covers it and passes. | `met` |
| S9 | The agentic installer (`sync-install.sh`, Claude target) installs the Caveman CLI with `pnpm add -g @caveman-ai/cli@latest` when no `caveman` is present, then runs `caveman setup --yes --skip routing --agents none` once; the installer itself issues no `npx`, `npm` or `pnpm dlx` command for the CLI. | `met` |
| S10 | On Node older than 22.13, or with `pnpm` or a configured pnpm global bin dir missing, the Caveman step installs nothing and prints one line naming the unmet requirement and its fix. | `met` |
| S11 | The Caveman step is idempotent: a second run with the CLI present and its setup recorded issues no install and no setup, and changes nothing under `~/.claude/`. | `met` |
| S12 | The Caveman step runs `caveman telemetry off`, runs its own `caveman` invocations with `DO_NOT_TRACK=1`, then verifies with `caveman telemetry status` run with `DO_NOT_TRACK` and `CAVEMAN_TELEMETRY` removed from the environment, requiring `state` = `off` and `source` = `config`; the check fails when no off decision is persisted. | `met` |
| S13 | The Caveman step leaves cloud routing off: setup skips the `routing` module, and the step never runs `caveman login`, `caveman on routing`, or `caveman providers cloud on`. | `met` |
| S14 | Caveman's own wiring in `~/.claude/settings.json` (hook handlers whose command contains `caveman`, and install-only keys such as `env` and `statusLine`) survives a later `sync-install.sh` run without duplicates, `sync-install.sh --check` stays clean afterwards, and the existing settings-merge suite still passes. | `dropped` |
| S15 | The Caveman step never runs in `--check` mode, never runs when `--home` is given, and is skipped with `--no-caveman`, so no test ever installs Caveman. | `met` |
| S16 | The Caveman install and the new rule and hook are documented outside the docs root: the root `README.md` Install section, the `push-main` skill and `source-push-sync` rule, `agent-agnostic/hooks/README.md`, and `agent-agnostic/AGENTS.md`. | `met` |
| S17 | The docs root records the change: the universal-rule list and counts in `docs/conventions.md` and `docs/architecture.md`, the Caveman install and its caveats, and a `docs/changelog` entry. | `met` |
| S18 | After the Caveman step, `~/.claude/settings.json` holds no `env.ANTHROPIC_BASE_URL`, no `env._CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL`, no `env.ENABLE_TOOL_SEARCH` and no hook handler whose command contains `caveman`; the step checks this itself and exits non-zero if any appears, so Remote Control stays usable and the proxy runs only when the user starts `caveman claude`. | `met` |
| S19 | The Caveman voice skills `caveman`, `ultracave` and `megacave`, pinned to upstream tag `v5.1.0`, are installed under `~/.claude/skills/` by the method chosen at D8; installing them writes no hook and no `settings.json` key. | `met` |
| S20 | Caveman's always-on activation rule is installed as a `~/.claude/rules/` file, so replies are terse in every session without typing `/caveman` and without any hook. | `met` |
| S21 | One real install into a throwaway sandbox (temporary `HOME`, `PNPM_HOME`, `CAVEMAN_HOME`, `DO_NOT_TRACK=1`) observes S12, S13 and S18, records whether `--agents none` still writes `modules` to `cloud.json` and whether setup writes the voice skills, and leaves the real home untouched. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-12-26 | S9 changed; was: The agentic installer (`sync-install.sh`, Claude target) installs the full Caveman CLI with `pnpm add -g @caveman-ai/cli@latest`, then runs its setup non-interactively; the installer itself issues no `npx`, `npm`, or `pnpm dlx` command. | plan-gate round 1 rejected (plan-wrong); user changed Caveman scope to B |
| 12-12-26 | S11 changed; was: The Caveman step is idempotent: a second run with Caveman present and set up issues no install and no setup, and changes nothing in `~/.claude/settings.json`. | plan-gate round 1 rejected (plan-wrong); user changed Caveman scope to B |
| 12-12-26 | S12 changed; was: The Caveman step turns telemetry off (`caveman telemetry off`), runs every one of its own `caveman` invocations with `DO_NOT_TRACK=1`, and verifies afterwards that Caveman reports telemetry off. | plan-gate round 1 rejected (plan-wrong); user changed Caveman scope to B |
| 12-12-26 | S13 changed; was: The Caveman step leaves cloud routing off: setup runs with the `routing` module skipped, and the step never runs `caveman login`, `caveman on routing`, or `caveman providers cloud on`. | plan-gate round 1 rejected (plan-wrong); user changed Caveman scope to B |
| 12-12-26 | S14 dropped: Caveman now leaves agents unwired (S18), so it writes nothing into `settings.json` for the merge to preserve | plan-gate round 1 rejected (plan-wrong); user changed Caveman scope to B |
| 12-12-26 | S18, S19, S20, S21 added for scope B and the round-1 findings | plan-gate round 1 rejected (plan-wrong); user changed Caveman scope to B |
| 12-13-26 | Record: specs checked against exit reports l1-l4 and code gate round 1 | S1-S13 and S15-S21 met; S14 stays dropped; S20 decided at gate: always on |
