# pr-review

## Round 1 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 2
base: 86a8812993ab155bf8c931cb61aa5fc273a66a89
head: 350ea68137efea3ece8f4eb676bf399ef80360b4
```

Severity profile: none supplied.

### Findings

- [non-blocking] `agent-agnostic/hooks/dae-run-detect.sh` `dae_base_merge_running`: the merge counts as "of the base" when MERGE_HEAD is any commit contained in `origin/<base>`, so merging an old base ancestor also opens the exception. Narrow (still the real base's history, still builder/coder, docs conflict files only) and consistent with the documented forged-state gap in `docs/known-issues.md`, which does not name this variant. Consider one line there.
- [non-blocking] `docs/antigravity-port.md:48`, `docs/README.md`, `docs/architecture.md`: counts 87 test files (verified: `ls tests/*.test.sh | wc -l` = 87) and 14 sealed files (13 plus the new sealed test). The 14 was not independently recounted here; it follows the plan's arithmetic.

### Security review (guards loosened)

- `scope-writes.sh` exception requires: path under docs root, `agent_type` exactly builder or coder, lane worktree, single-line MERGE_HEAD contained in `refs/remotes/origin/<base>`, and the path listed by `ls-files -u` or `--resolve-undo`. Every git failure returns "no". Plans root, documenter, planner, committee, contract-tester, no agent_type stay denied. Matches the settled choices (builder and coder only, until the merge commit, docs only).
- `parent-tree-guard.sh` change applies only to lane roots and non-untracked status lines; plans root only gets the AUTO_MERGE-equal check, never the conflict allowance (S9). Status read with `core.quotePath=false`; quoted names fail to the flagged side.
- Remaining holes (forged conflict entry on a clean `--no-commit` merge, shell write by another role, link target judgment) are documented in `docs/known-issues.md` with the user-authorized subset stated. No guard weakened beyond what the plan gate authorized.

### Spec evidence

S1-S10 each `met`; tests `base-sync-docs-conflict.test.sh` cover S1-S7, S9 (including the Antigravity adapter cases, S7), `test-scope-wiring.test.sh` covers S8 wording; `build-dispatch.md` "Base-sync lane" section and `SKILL.md` base-sync bullet carry S8. S10 evidenced by the Ask of record's authorize and approve answers. The heading rename "Base-sync lane - race variant" to "Base-sync lane" / "### Race variant" leaves no stale reference (step 1 text updated; the new test greps the old name).

### Other checks

- `verify-run-scope.sh`: OK, all 18 changed files claimed by 2 exit reports or harness-owned.
- `check-unfinished.sh`: `OK: 0 dropped, 0 saved, 0 declined`.
- Docs (pipeline.md, changelog, known-issues.md) match the shipped code: helper names, MERGE_HEAD rule, `- Base:` header source, plans stay blocked.
- Private names / attribution: grep of the diff and all branch commit messages for claude.ai/code, Claude-Session, Co-Authored-By found none (control: grep hits the word "claude" in unrelated lines when unfiltered). PR title and body: no trailers or session URL. The spec's `[name removed: public repo]` marker is intentional.
- Tests: cited progress log record `ran: plan 3.1 list (base-sync-docs-conflict 106/0 + 18 other tests) @ 54c6d52 -> pass`; `git diff 54c6d52..HEAD` touches only docs/ and project-plans/. Ran no test files.
- code-review.md round 2 leftovers are recorded in known-issues.md as stated.

### Unfinished items

- none

### Open questions

- none
