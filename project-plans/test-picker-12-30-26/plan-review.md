# test-picker-12-30-26.plan-review

## Round 1 — 12-30-26

```
verdict: rejected
next: plan-wrong
blocking: 2
non-blocking: 4
```

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (3 subphases)`, plus its two INFO lines.
- `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — the read-back is confirmed ("Yes, that is what I asked for", 12-30-26) and S1 to S8 match the Ask of record.
- Is this what was asked for: no — rules A and C as written do not reach tests the ask covers, including `agent-headers`, the user's own folder-wide example (both blocking findings).
- Is there drift: no — picks found: Python (the user's 12-23-26 words, quoted in `unfinished-items.md`), docs and plans pick nothing (Q2, 12-30-26), folder-wide tests picked (12-30-26), a file no test names is reported (12-30-26). Rule A's limits on common names, rule B and the `--since` file set are how-to-build choices. The `scripts/README.md` move follows the standing entry at `docs/known-issues.md:622`.
- Is anything asked for missing: no — the script, the `AGENTS.md` naming, both leftovers and the auditor line each have a subphase; the auditor line is already in `unfinished-items.md`.

### Findings

- [blocking] 1.1 rule C does not produce its own acceptance 11 (spec S2). Evidence: `tests/neutral-wording.test.sh:36-40,93` scans `"$root/agent-agnostic/rules"` and `"$1/agent-agnostic"`, where `root="$1"`. An unknown variable "counts as `*`", so the path does not start with a top folder and is dropped. `tests/agent-headers.test.sh:22-25` is Python, `glob.glob(root + "/agent-agnostic/rules/*.md")`; the rule covers no string joining, so the path starts with `/` and is dropped. No test but `push-policy-rule` names `push-policy.md`, and `neutral-wording` names neither `no-unrequested-art.md` nor `common-helpers.sh`, so rule A does not rescue them. Row 4 also lists `caveman-vendored`, whose scans are `cd "$d" && find .` and `find "$d"` with `d="$SKILLS/$n"`: the pattern `agent-agnostic/skills/*` does not fit `skills/explore/SKILL.md` under "A pattern matches the files it fits, folder by folder". State how a leading unknown root variable, Python `var + "/path"` joins and a pattern that ends on a folder are read, add a made-up-repo case for each to acceptance 6, and recheck the table and counts against the corrected rules.
- [blocking] 1.1 rule A misses tests that name a `SKILL.md` through a variable (spec S1). Evidence: `tests/dae-spec-wiring.test.sh:93-94` sets `DAE_DIR="$REPO_ROOT/agent-agnostic/skills/dae"` then `DW_SKILL="$DAE_DIR/SKILL.md"` and asserts its content. The file holds no `dae/SKILL.md` text (count 0) and has no scan, so a change to `dae/SKILL.md` does not pick it, and nothing says it was missed. `tests/dae-asking.test.sh:8` has the same form; rule C happens to catch that one. Resolve variables the way rule C does before matching a common name, and add this form to acceptance 4.
- [non-blocking] 1.2: the script prints `skipped: ...` without `- `, and `validate-report.sh:176` accepts only `- skipped: ...`. The `AGENTS.md` section should say to add the `- ` when copying.
- [non-blocking] The Python choice rests on the user's 12-23-26 words, which are not in this spec's Ask of record. Append them there.
- [non-blocking] 2.1: after the move, the `docs/known-issues.md:622` entry still lists `scripts/`; update it in the same record step.
- [non-blocking] Not verified: the per-PR counts (39, 32, 25, 3, 29, 5) and "9 of 18, 6 of 45". The trial was not kept and was not rerun.

### Open questions

- None.

## Round 2 — 12-30-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 2
```

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (3 subphases)`, plus its two INFO lines.
- `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — the read-back is confirmed ("Yes, that is what I asked for", 12-30-26) and S1 to S8 match the Ask of record.
- Is this what was asked for: no — as planned, the new test hides the "no test names this file" record for files the ask's example is about (blocking finding).
- Is there drift: no — picks found: Python (12-23-26, in the Ask of record), docs and plans pick nothing (12-30-26), folder-wide tests picked (12-30-26), a file no test names is reported (12-30-26 answer "a ..."). The rule A, B, C details and the `--since` file set are how-to-build choices. The `scripts/README.md` move follows `docs/known-issues.md:622`.
- Is anything asked for missing: no — the script, the `AGENTS.md` naming, both leftovers and the auditor line each have a subphase.

### Round 1 findings

- Both blocking findings are fixed. A throwaway trial of the plan's rules A and C, run read-only over the 108 real tests, printed every "Named by" and "Must be there by folder" test in all five table rows, and `dae/SKILL.md` now picks `dae-spec-wiring`.
- The trial also reproduced the folder-wide counts (8, 8, 13, 12, 9), the six PR counts (43, 36, 32, 6, 38, 16), and "9 of 18" and "6 of 45".
- The three non-blocking items with an edit (`- ` bullet, the Python words in the spec, `known-issues.md:622`) are fixed.

### Findings

- [blocking] `tests/pick-tests.test.sh` will name the very files that acceptance 11 needs to be unnamed (spec S3, S7). The test is itself in `tests/*.test.sh`, and rule A reads comments, plain text and expanded text. To check rows 2 to 4 it has to write `no-unrequested-art.md`, `common-helpers.sh` and `explore/SKILL.md`; splitting a name into variables does not help, since the script fills them in. So rule A picks `pick-tests` for all three, no `skipped: ... no test names this file` line is printed, and acceptance 11 ("the middle three print it with a count") cannot pass. After merge, a change to any of them would also never reach the auditor. Say how the script's own test is kept from counting as naming a file (for example, rules A and C ignore `tests/pick-tests.test.sh` except for the files that subphases 1.1 and 1.2 need it picked for: the script itself and `AGENTS.md`), and add a made-up-repo case that proves it.
- [non-blocking] Risks says no test today goes to the repo's top and takes everything ("A search of today's tests found none"). `tests/caveman-vendored.test.sh:96` and `tests/ask-via-wizard-rule.test.sh:55` both `cd "$REPO_ROOT"`, `tar` the whole repo and sync it. Rule C does not see that. Correct the sentence, and copy the corrected limit into the known-issues entry in 2.1.
- [non-blocking] Rule C does not say whether `}` ends a path before or after an unknown `${name}` is turned into `*`. State that the `*` replacement comes first.

### Open questions

- None.

## Round 3 — 12-30-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
```

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (3 subphases)`, plus its two INFO lines.
- `plan-lifecycle.sh check` (run in the worktree): `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — the read-back is confirmed ("Yes, that is what I asked for", 12-30-26) and S1 to S8 match the Ask of record.
- Is this what was asked for: yes — a trial of the plan's rules with a simulated `tests/pick-tests.test.sh` leaves the three unnamed files of the table unnamed, so the record for the auditor is printed.
- Is there drift: no — picks found: Python (12-23-26, in the Ask of record), docs and plans pick nothing (12-30-26), folder-wide tests picked (12-30-26), a file no test names is reported (12-30-26 answer "a ..."). The exemption for the script's own test and the rule details are how-to-build choices.
- Is anything asked for missing: no — the script, the `AGENTS.md` naming, both leftovers and the auditor line each have a subphase.

### Round 2 findings

- Blocking finding fixed. The trial ran the plan's rules A to C read-only over the real tests plus a simulated own test that writes the five table files, `docs/changelog`, the script and `AGENTS.md`. `no-unrequested-art.md`, `common-helpers.sh` and `explore/SKILL.md` are named by no test. `scripts/pick-tests.py` and `AGENTS.md` still pick it, and so does a change to the test itself. Acceptance 7 covers the exemption and can fail.
- Both non-blocking items fixed. Risks names `caveman-vendored.test.sh:96` and `ask-via-wizard-rule.test.sh:55` (both confirmed by search), and the trial confirms a `tool-based/` change does not pick `caveman-vendored`. The `*` replacement now comes before the path is cut.
- Every "Named by" and "Must be there by folder" test was printed in all five rows.

### Findings

- [non-blocking] 1.1 table, last row: the trial got 13 folder-wide picks for `dae/SKILL.md` (10 not counting the three also named), not 9. The extra folder pick over `explore/SKILL.md` is `report-middle-contract`. The other four counts match. No acceptance depends on the number.
- [non-blocking] Acceptance 12 ties `tests/pick-tests.test.sh` to live file and test names. A later rename of one of them breaks it, and the script does not pick it for that change (by design of the exemption), with no CI run to catch it. Consider a line under Risks.

### Open questions

- None.
