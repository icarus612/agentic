# remove-dev-server-hook-12-14-26.plan-review

## Round 1 — 12-14-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

### Findings
- [non-blocking] Structural: `validate-plan.sh` printed `OK: plan is structurally valid (7 subphases)`. `plan-lifecycle.sh check <proposal file>` is a usage error (it needs a directory), so the no-arg form was run and printed `OK: plans dir layout is conformant`.
- [non-blocking] Between the sync deleting the installed script and the live-settings hand step, the unwrapped PostToolUse and PostToolUseFailure entries in the running install exit 127. The plan names this under Risks. Suggestion: run the S10b hand step immediately after S10a, and start a fresh session.
- [non-blocking] The `# WARNING: THIS PLAN EDITS GUARD HOOKS` line is an extra H1 before the syllabus. The validator accepts it. Cosmetic only.

Verified against `64df38b` in the worktree (every claim below was opened, none taken from the plan):
- Whole-repo sweep for `workflow-dev-server` and `CLAUDE_DEV_SERVER`: the hit set matches the plan's scope exactly. Hits are in AGENTS.md, hooks/README.md, the script, both wiring files, docs (README, known-issues, pipeline, the page itself) and four tests. `tool-based/`, `.claude/`, skills, agents and rules have no hit. A case-insensitive `dev-server` / `dev server` sweep adds only `known-issues.md:303`, which 3.1 covers.
- `settings.json` lines 175, 257 and 325-336, and `hooks.json` lines 95-118, match. The nine other top-level keys in `hooks.json` match.
- `hook-registrations.test.sh`: the TABLE rows, the `unscoped` rows at 159-161, and COUNTS PRE_BASH 7 -> 6 and POST_BASH 3 -> 2 are correct. PRE_BASH is 7 because `allow-workflow-cleanup` appears twice. The suite currently passes with 130 passed, 0 failed.
- `agy-dev-server-wiring.test.sh`: section (c) uses `$WT` only at line 145, and `$WT` is defined in section (b). `HOOK` and `SPID` are used only by (a) and (b). The plan's rewrite is sound.
- Settings merge: `sync-install.sh:165-172` merges dicts per key, lets the source win on lists, and keeps install-only keys. DP-3 is correct, and the PostToolUseFailure key survives in the install. The live `~/.claude/settings.json` does have `PostToolUseFailure` with the dev-server entry. I ran the S10b jq against it without writing: the result drops the key and keeps the other four hook events.
- Range-mode deletion: the installed script exists in both `~/.claude/hooks/` and `~/.gemini/config/hooks/`. The sync output strings `DELETED (...)`, `MERGED (...)` and `SYNCED (...)` match the plan's expected lines. The unit name `hooks.json` also matches.
- `scope-writes.sh:182-190` denies the plans and docs roots to builders, so documenter-at-Record for 3.1 is correct.
- `ls tests/*.test.sh | wc -l` is 77. `docs/README.md:42` and `:50` (74), `pipeline.md:329-332`, `known-issues.md:176-190` and `:303` match. `AGENTS.md:185-187` and `README.md:120-162` match.
- The spec faithfully captures the ask's item 3, and S1-S10 are each covered by a subphase. No inversion found. DP-1 and DP-2 are recorded departures.
- Parallelism: a single lane is justified. The edits are small, and 1.3 must follow 1.1 and 1.2 because of `hook-registrations.test.sh` section 8.

### Open questions
- None blocking. The two "unverified" assumptions in the plan (no live server now, Antigravity rereads hooks.json) are honestly labelled and have post-landing checks.
