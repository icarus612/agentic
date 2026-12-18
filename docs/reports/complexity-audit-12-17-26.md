# Complexity audit of agentic and dae

Report date: 12-17-26. Read at commit 43a8210 (main, after PR #25).

## Question as asked

Asked across several turns, all on 12-17-26, quoted as given except that swear words are replaced with [...]:

1. "I feel like dae and agentic but especially dae is getting way [...] over complicated"
2. "both agentic and dae are getting to be way too [...] big and we need to run an audit on them to figure out what [...] is going on I feel like we have overcomplicated [...] out of this and over engineered [...] out of this and I want to see whats up"
3. "Once it's done, we will do a [...] audit."
4. "All right, let's do the analysis now" / "As a /dae run"

## Method

- Run type: `analyze` (a question answered as a report). Explore depth: deep, over the whole repo, read-only. Explore rigor: med, so a committee of 3 members each mapped the repo and one consolidated map, `accepted.md`, was built, with a re-check pass against the source. PR rigor: low.
- Read: every git-tracked file, 381 files, by listing, line and byte counts, targeted reading of hooks, rules, the dae skill, `settings.json`, tests, `docs/known-issues.md`, and git history (commit counts, size snapshots at month ends).
- Trusted: the code. At deep depth the docs are not ground truth. Where a doc and the source disagree, this report defers to the source.
- Counts: line counts include blank lines. Untracked and ignored paths (`.workflows/`, `.artifacts/`) are excluded.
- Limits: the run's look-only shell guard refused `mkdir`, `xargs`, `for`, `awk`, `python3` and `find -exec`. Counts that needed those are approximate: the "about 13,040" hook-line total, the about 2,600-2,700 lines of docs, and the distinct-script count in the dae skill (unverified). Counts that were re-checked against the source are marked in the evidence section.
- Evidence source: the consolidated map `accepted.md` of the explore committee (width 3). No single member's claim file is cited.

## Findings

This section is free-form: its headings are chosen for this question, not part of the fixed frame. Each finding points to the evidence entries (E1, E2, ...) in the next section. This is a report of observations. Nothing here is decided or changed.

### What the repo is made of

The repo holds 381 tracked files and 81,721 lines (E1). Most of it is not the skills, rules and hooks that agents load:

- Tests are 41% of the lines (33,838 across 98 files).
- The archive of finished plans, `project-plans/completed/`, is 26% (21,084 lines in 56 files: 41 plans and 15 specs).
- Hooks (small shell programs that run before or after an agent's tool call) in `agent-agnostic/hooks/` are about 16%.
- The skills, rules, agents and hooks that agents actually read or run total about 23k lines. Tests and the plan archive together are about 55k (E2).

The instruction text is short in lines but long per line. The main dae skill file is 163 lines and 39,661 bytes, about 243 bytes a line (E3).

### How fast it grew, and why

- 188 commits in total. 34 in July, 87 in August, then 8, 8 and 11 in September to November, then 34 in the first 17 days of December (E4).
- Size at the end of July: 116 files, 8,703 lines. End of August: 176 files, 29,974 lines. End of November: 228 files, 49,398 lines. Now: 381 files, 81,721 lines (E5).
- December 1-17 added about 32.3k lines and 153 files, roughly 40% of the repo, in 34 commits (E5).
- Where December's growth went: tests 49.2%, the plan archive 18.2%, hooks 13.2%, the tool-specific folders 7.2% (E6).
- 20 of the 34 commits since Nov 30 name a hook or a guard (a guard is a hook that blocks a tool call). PRs #10, #12, #21, #23 and #24 are fixes for guards that blocked something they should not have (E7).
- Of the 41 completed plans, 21 are dated December, and most of those are guard or hook work (E8).

Plainly: the repo has been growing mainly by adding guards, then tests for the guards, then plans and fixes for guards that misfire. One feature shows the churn: a per-worktree dev-server hook was added on 2026-11-22, extended on 2026-12-14 and removed the same day, leaving two plans behind for a feature that no longer exists (E9).

### What each tool call costs

Every Claude Code tool call runs hooks. `settings.json` wires 34 hook commands plus a status line, spread over 26 distinct scripts (E10). One Bash call can run up to 12 hooks and one file write up to 8 (E11).

Some of those hooks exist to watch other hooks. `guard-run.sh` wraps 14 of the PreToolUse entries, and `guard-audit.sh` is wired 4 times to report guards that started but never finished. `dae-run-record.sh` adds a third layer. They exist because a hook that times out is treated as "allowed", so a stuck guard fails open (E12).

The cost looks out of proportion where a guard is large and misfires often. The two guards that protect run files, `lane-artifact-shell-guard.sh` (580 lines) and `parent-tree-guard.sh` (494 lines), carry 5 and 3 headings in `docs/known-issues.md`, and `parent-tree-guard` has a 2,514-line test, five times its own size (E13).

### The always-on rule budget is full

Rules are loaded into every session. A test, `tests/neutral-wording.test.sh`, caps the total at 66,000 bytes. The measured total is 65,983 bytes, which leaves 17 bytes of headroom (E14). The three largest rules are `run-artifacts.md` (12,003 bytes), `plan-format.md` (10,291) and `artifact-locations.md` (8,374). Because of the cap, adding any rule text means trimming other text first.

Some of that budget is spent on repeated text: the committee layout is stated in its own agent file and again in full in `run-artifacts.md`, and the run-dir versus scratch-dir split is explained in two rules (E15).

### The dae router and its routing surface

The dae skill directory is 14 files and 117,986 bytes. `SKILL.md` alone is 39,661 bytes, and `push-pr` (22,653), `build-dispatch.md` (14,613) and `builder.md` (15,181) are the next largest (E3, E16).

To pick what to run, the router resolves 12 types onto 7 middle files, with 5 axes plus `--plan` and 10 flags. A 13-line block of "settled facts" records flag-prefix minimums, why `--rig` and not `--r`, a retired flag, and the lock history of `--ship`, citing an old plan and commit (E17). One feature run touches about 16 skills or agents (setup, planner, review gates, publisher, builders and their helpers, documenter, cleanup), plus run-state files such as the progress log, contracts, exit reports and lane bindings (E18).

### The 14 complexity candidates

These are observations with evidence, not recommendations. The numbering K1 to K14 is the audit's own list.

1. **K1, plan archive kept in the repo.** 21,084 lines, 26% of the repo. Git history already holds every plan, and the dev-server plans describe a feature that no longer exists. The `plan-format` rule keeps the archive in-tree by design (E1, E9, E19).
2. **K2, copied shell parsers across guards.** One verbatim copy was verified between `branch-squash-guard.sh` and `agy-permissions.sh`. Six more guards may carry their own tokenizer; that part is unverified. Nine headings in `known-issues.md` read "guard does not see every X" (E20).
3. **K3, guards watching guards.** `guard-run.sh`, `guard-audit.sh` (wired 4 times) and `dae-run-record.sh`, all there to patch the hook-timeout fail-open (E12).
4. **K4, the run-file guards.** `lane-artifact-shell-guard.sh` and `parent-tree-guard.sh` with their 8 known-issue headings, three wirings for `parent-tree-guard`, and false-block fixes in PRs #23 and #24 (E7, E13).
5. **K5, the type-binding layer (PR #25, same day as this report).** `look-only-shell-guard.sh` 578 lines, `dae-run-record.sh` 137 and `dae-run-detect.sh` 299. Known gaps were recorded in `known-issues.md` the same day, and this audit run was itself refused `mkdir`, `xargs`, `for`, `awk` and `find -exec` (E21).
6. **K6, art-approval machinery.** `art-approval-guard.sh` 758 lines, `art-approval-record.sh` 105 and a rule, for a narrow failure (drawing art nobody asked for). Two known-issue headings (E22).
7. **K7, stack-specific lint and test hooks in the universal layer.** `smart-lint.sh` (1,117 lines) and `smart-test.sh` (952) hard-code Go, Python, JS/TS, Rust and Nix tooling and run on every file write, while the `tech-agnostic` rule says the universal layer must not assume a stack. `common-helpers.sh` (198 lines) is used only by `smart-test.sh`. The hooks README still opens as a generic lint README (E23).
8. **K8, the Antigravity port.** About 2.2k source lines and 1.1k+ test lines, a parallel `confirm-check.sh` (264 lines against 129 for the Claude one), and six known-issue headings. A full `/dae` build on Antigravity has never been run; that live check was dropped on 12-16-26 (E24).
9. **K9, vendored caveman trio.** 1,103 lines across three vendored skills with their own license and notice files, plus a rule, an installer (134 lines) and a step in `sync-install` (E25).
10. **K10, test weight.** 33,838 test lines against 13,041 hook lines, about 2.6 to 1, and half of December's growth. Some tests assert the wording of rules, so editing a rule means editing its test (E26).
11. **K11, dae flag grammar and settled-history prose.** 12 types, 7 middle files and the 13-line history block in the skill file (E17).
12. **K12, restated "single authority" text.** The committee layout and the run-dir/scratch-dir split are each written in more than one place, inside a rule budget with 17 bytes left (E15).
13. **K13, peripheral hooks in the same install.** `ntfy-notifier.sh` (230 lines, a Stop hook) and `statusline.py` (380 lines) (E27).
14. **K14, feature churn.** The dev-server hook added, extended and removed within about three weeks (E9).

One more pattern fits several candidates: the big hooks are heavily commented (222 comment lines in `smart-lint.sh`, 198 in `branch-squash-guard.sh`, 80 in `plan-lifecycle.sh`), which is in tension with the always-on `minimal-code-comments` rule (E28).

## Evidence

Paths are relative to the repo root. Counts were measured at commit 43a8210. "Re-checked" means the consolidation pass confirmed the count against the source.

- E1. `git ls-files` gives 381 files and 81,721 lines. `tests/` 98 files, 33,838 lines (41%). `project-plans/completed/` 56 files (41 plans, 15 specs), 21,084 lines (26%). `agent-agnostic/hooks/` 44 files, about 13,040 lines (16%, approximate). Re-checked.
- E2. Product code (skills, agents, rules, hooks, agent-specific, tool-based) about 23k lines; tests plus plan archive about 55k. `agent-specific/antigravity/` 2,177 lines (hooks 1,656). `agent-specific/claude/` 1,948 lines (hooks 1,544, `settings.json` 366). `agent-agnostic/skills/` plus `tool-based/` 100 files, 5,282 lines.
- E3. `agent-agnostic/skills/dae/SKILL.md`: 163 lines, 39,661 bytes. dae skill dir: 14 files, 117,986 bytes. Re-checked.
- E4. Commits by month: May 1, Jun 5, Jul 34, Aug 87, Sep 8, Oct 8, Nov 11, Dec (to the 17th) 34; total 188. Re-checked.
- E5. `git diff --shortstat` from the empty tree: end of July 116 files / 8,703 lines; end of August 176 / 29,974; end of November 228 / 49,398; HEAD 381 / 81,721. Re-checked.
- E6. December growth by area: `tests/` 49.2% (+20,022 / -4,795 lines), `project-plans/completed/` 18.2%, `agent-agnostic/hooks/` 13.2%, `agent-specific/` 7.2%. Re-checked.
- E7. 20 of the 34 commits since Nov 30 name a hook or guard. PRs #10, #12, #21, #23, #24 are false-block or false-positive fixes. Re-checked.
- E8. Completed plans by plan date: Jul 1, Aug 10, Sep 1, Oct 3, Nov 5, Dec 21 (41 total). December examples: parent-tree-guard-baseline, progress-log-shell-guard, pr-ready-guard-target, test-leak-shell-guard, lane-notes-and-guard-fp, type-binding. Re-checked.
- E9. Dev-server hook: added 2026-11-22 (a861ce5), extended 2026-12-14 (2c09db6), removed the same day (d5f8465, PR #13). Two plans for it remain in `project-plans/completed/`. Re-checked.
- E10. `agent-specific/claude/settings.json`: 34 hook commands plus `statusLine` (SessionStart 2, PreToolUse 15, PostToolUse 12, Stop 5); 26 distinct hook scripts plus `statusline.py`. Re-checked. PreToolUse Bash entries at lines 143-186: 9 entries (no-attribution, pr-ready-hygiene, art-approval, allow-workflow-cleanup twice, branch-squash, lane-artifact-shell, look-only-shell, pgrep-loop).
- E11. A single Bash call runs up to 12 hooks and a file write runs 8. Re-checked.
- E12. `guard-run.sh` 71 lines, wraps 14 PreToolUse entries. `guard-audit.sh` 66 lines, wired 4 times. `parent-tree-guard.sh` wired 3 times (Write, Bash, Stop). `dae-run-record.sh` 137 lines. Fail-open on hook timeout: `docs/known-issues.md:183`. Re-checked.
- E13. Hook sizes: `lane-artifact-shell-guard.sh` 580, `parent-tree-guard.sh` 494, `scope-writes.sh` 317. `tests/parent-tree-guard.test.sh` 2,514 lines. Known-issue headings for lane-artifact-shell-guard at `docs/known-issues.md` lines 353, 405, 418, 537, 545; parent-tree-guard at 85, 118, 481. Re-checked.
- E14. `tests/neutral-wording.test.sh:8` sets `ALWAYS_MAX=66000`; lines 209-214 sum bytes of every rule with `trigger: always_on`. Measured 65,983 bytes; headroom 17. Raw bytes across the three rule dirs 66,346; only `strict-types.md` (363 bytes) lacks `always_on`. On a Claude install the set is 61,302 bytes. Rule sizes: `run-artifacts.md` 12,003, `plan-format.md` 10,291, `artifact-locations.md` 8,374. Re-checked.
- E15. `agent-agnostic/agents/committee.md` declares itself the single authority for the committee layout; `rules/run-artifacts.md` restates it, and `dae/SKILL.md` also names `committees/<skill>`. The run-dir/scratch-dir split is in `rules/artifact-locations.md:19` and in `rules/run-artifacts.md` ("The report scratch dir"). Re-checked.
- E16. Byte sizes: `build-dispatch.md` 14,613; `report.md` 10,932; `build.md` 9,256; `prove.md` 7,417; `live.md` 6,758; `diagnose.md` 5,042; `sync.md` 4,752; `document.md` 4,013. Other skills and agents: `push-pr` 22,653 (197 lines); `review-pr` 15,268; `builder.md` 15,181; `review-plan` 12,817; `explore` 12,830; `committee.md` 11,554; `review-code` 10,450; `cleanup-merged` 9,008; `planner.md` 8,718 plus seven type modules; `review-race` 5,453.
- E17. `dae/SKILL.md:47` lists 12 types; `:12` maps them to 7 middle files and names 5 axes plus `--plan`; flag table at `:16-29` (10 flags); settled-facts block at `:31-43`. Scripts are named on 22 lines across 10 script names (`resolve-type.sh` 10 times). Re-checked.
- E18. Pipeline diagram in `agent-agnostic/AGENTS.md`: 12 steps, about 16 distinct skills or agents, plus conditional review-race, explore and committee. Run-state kinds listed in `rules/run-artifacts.md`.
- E19. `rules/plan-format.md` keeps `plan.md` and `spec.md` in `completed/` by design.
- E20. `agent-agnostic/hooks/branch-squash-guard.sh:415-457` and `agent-specific/antigravity/hooks/agy-permissions.sh:149-190` carry near-identical embedded-Python `skip_opts`, `skip_wrapper` and `shell_string`. Re-checked. Other tokenizers listed (unverified): `look-only-shell-guard.sh:195-212`, `lane-artifact-shell-guard.sh:80,282`, `art-approval-guard.sh:150,389`, `pr-ready-hygiene-guard.sh:179`, `pgrep-loop-guard.sh:25`, `no-attribution-guard.sh:41`. "Does not see every X" headings at `docs/known-issues.md` lines 337, 345, 353, 397, 405, 418, 426, 537, 545.
- E21. `look-only-shell-guard.sh` 578 lines, `dae-run-record.sh` 137, `dae-run-detect.sh` 299. Known gaps at `docs/known-issues.md:492` and `:521`.
- E22. `art-approval-guard.sh` 758 lines, `art-approval-record.sh` 105, rule `no-unrequested-art.md`. Known-issue headings at `docs/known-issues.md:12` and `:49`.
- E23. `smart-lint.sh` 1,117 lines, `smart-test.sh` 952, `common-helpers.sh` 198 (sourced only by `smart-test.sh`). Wired on every write at `settings.json:248-253`. `agent-agnostic/hooks/README.md:1-20` opens as a generic lint README. Re-checked.
- E24. `agy-hook-adapter.sh` 445, `agy-permissions.sh` 768, `confirm-check.sh` 264 (antigravity) against 129 (claude), 5 skills, a runtime rule, 1.1k+ test lines (`tests/agy-port.test.sh` 1,127). Six known-issue headings (lines 295-345 and 553). Dropped live check: `docs/known-issues.md:295-297`. Re-checked.
- E25. Caveman, megacave and ultracave skills: 15 files, 1,103 lines. `rules/caveman-activate.md`, `hooks/install-caveman.sh` (134 lines) and a step in `sync-install.sh`. Re-checked.
- E26. 33,838 test lines against 13,041 agent-agnostic hook lines, about 2.6 to 1. Largest tests: `tests/plan-lifecycle.test.sh` 1,621, `tests/resolve-type.test.sh` 1,574, `tests/workflow-setup-reuse.test.sh` 1,172. Tests asserting rule wording: plan-format-rule, push-policy-rule, test-scope-rule, ask-via-wizard-rule, neutral-wording, agent-headers. Split per variant: base-race-check x5, smart-test x6, push-pr x4, verify-scope x3.
- E27. `ntfy-notifier.sh` 230 lines (Stop hook), `statusline.py` 380 lines (`settings.json:330` and `:364`).
- E28. Comment lines (lines starting with `#`): `smart-lint.sh` 222, `branch-squash-guard.sh` 198, `plan-lifecycle.sh` 80. Re-checked.

## Confidence + open questions

Confidence: high on sizes, line counts, hook wiring counts, rule-budget headroom, and the growth history, all of which were re-checked against the source. Medium on the copied-parser finding (one pair verified, six more reported but not opened) and on a few approximate totals. The report states what the repo contains and how it grew. It does not measure how often each part is used, what a run costs, or how many bugs each guard has prevented, so it cannot say which parts are worth their cost.

Open or unverified, carried from the consolidated map:

1. The parser line ranges for six of the eight guards named as carrying their own tokenizer; only the branch-squash and agy-permissions pair was opened.
2. The total of about 260 KB for the 14 largest prose files.
3. The count of 23 distinct `.sh` names in the dae skill; only 22 lines matching 10 names were confirmed.
4. Which hook scripts are unwired or never called. This needs a trace, and under the `optional-inputs-are-not-dead-code` rule an unused option is not dead code.
5. Whether `statusline.py`, `ntfy-notifier.sh`, `install-caveman.sh` and the caveman skills are used day to day.
6. Whether the `tool-based/` content (56 files) is installed into any project.
7. Whether anything reads `project-plans/completed/` beyond the archive and reopen paths in `plan-lifecycle.sh`.
8. Usage data per dae type (`prove`, `live`, `sync` and so on). Git holds only commit and plan names.
9. Line-level overlap between `docs/pipeline.md` and the dae skill text, and the share of duplicated lines between guards.
10. Per-run time or token cost of the pipeline. It is not in the repo and was not measured.
11. The resolve-scratch test total (1,321 lines).
12. The permission block counts (about 62 allow, 23 deny, 6 ask).

Unfinished, needs a follow-up run: during this published `analyze` run, the look-only shell guard (added by PR #25 the same day) refused `mkdir`, `xargs`, `for`, `awk`, `python3` and `find -exec`. The committee had to create its folder with the Write tool, and some counts stayed approximate. PR #25's post-landing check required a published `analyze` run with no refused step, so this check failed and is a new ask.

Also still pending, asked for but not done in this run: the fix for `pr-ready-hygiene-guard` falsely blocking on the word "ready".
