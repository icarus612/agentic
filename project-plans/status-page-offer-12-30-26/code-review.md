# code-review

## Round 1 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

Reviewed `origin/main...56a306b` (solo, rigor low).

Tests: nothing run. Cited the progress log record `ran: integration pass, 43 test files @ 56a306b894041404a445a640b0d881288eb0f7a3 -> pass`. HEAD is that commit, so the diff since it is empty. `check-diff-hygiene.sh --base origin/main --scope all`: OK (two README warnings, not blocking).

Checked and holding:

- Names: dae, `cleanup-merged` and `document-local` use `open`, `update`, `compare`, `remove`, `runs/`, `parts[]`, `Status page`, `Progress table`, `status-tab-remove-pending` and the "Agent work page" label as the plan and `status-page/SKILL.md` have them. "recently done" in dae and cleanup is the `done/` line of `remove`.
- Record fields: `page.html` reads `name`, `chat`, `pr`, `branch`, `stage`, `updated`, `waiting`, `questions`, `items[].text/state`, `parts`, and `text`/`date` for `next`, `done`, `saved`. All match the skill.
- The skill's version rules match the artifact server: `db_write` needs `ifVersion` on every existing document, delete included.
- `save-setting.sh`: the six names are the plan's six. Other names, wrong argument count, empty and multi-line values are refused. It writes only `<main checkout>/.claude/settings.local.json` (plus a temp dir and a staged file beside the target). Mode 100755. Its resolver path reaches `hooks/resolve-config.sh` both in the repo and installed.
- One-run answers: dae keeps a map, analyze or chat-only prove answer out of both settings files, the ask file and the log.
- Tab name order is the same in dae, the skill and `page.html`: chat name, PR number, run name.
- `settings.json`: the diff is the one authorized allow line and the comma before it.
- Plan coverage: 1.1, 1.2 and 2.1 to 2.4 shipped. No unplanned product file. S1 to S11, S14, S15 and S19 have code and tests. The live checks stay in Post-landing checks. Docs are the next stage.

### Findings

- [non-blocking] `agent-agnostic/skills/status-page/SKILL.md:6` — `model: opus`. The `model-policy` rule gives `opus` to orchestration and planning skills only, and everything else `sonnet`. This skill is neither. The l1 exit report kept `opus` because "a sonnet header would likely move a dae session off opus". The current Claude Code skills doc says the opposite: the header's model applies when the user runs the skill with `/name`, and "When Claude runs the skill, the session keeps its model". So `sonnet` would not move a dae session. The plan named `orchestrate` as the header pattern, but did not fix the model. Fix: `model: sonnet`, and `tests/status-page.test.sh:305` with it.
- [non-blocking] `agent-agnostic/skills/dae/SKILL.md:139` — "Save in the repo, on 'for this repo'" says to put the answer in the ask file, with no condition. Line 137 allows that only when this run's own PR carries the setting. The card is asked right after setup. A diagnose run does not know then whether a cause will be picked. If the answer is copied at once, the planner copies it into the committed `spec.md`. A no-fix run would then commit a page mention while the pushed value is unset (S14). Fix: for a diagnose run, write the answer to the ask file at the pick, and only when a cause is picked. The code follows the plan here (plan 2.1), which has the same gap.

### Open questions

None.
