# pr-review

## Round 1 — 12-17-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 2
base: c78dc429c7cec6b04b335ee3695653f931b67474
head: b8a0d68e6cdb2fd0f315d5473ca7cf46a2d45404
```

Severity profile: none applied.
Tests: reused progress-log records, nothing run. Cited: agy-port 747/0 @ 3a3d909, lane-artifact-shell-guard 421/0 (l2 child) and sealed merged-parent runs @ b46838d, repo-work 145/0, hook-registrations 138/0; red runs on c78dc42 fail as expected. HEAD b8a0d68 differs from b46838d only by the record commit (docs and plan records). run-isolated.test.sh skipped (known issue).
Scope: verify-run-scope OK (12 files claimed). check-unfinished: OK, 0 dropped, 0 saved, 0 declined. Base main @ c78dc42 is an ancestor, no race.
Spec: S1-S11 each have matching diff and test evidence; the `met` rows hold.

### Findings
- [blocking] project-plans/test-leak-shell-guard-12-17-26/spec.md:5 (public repo leak) quotes a local scratchpad path, `/tmp/claude-1000/s/750759943996/scratchpad/ask-guard-bugs.md`, with the user id and a session id in it. The spec is archived into `completed/` on merge and stays in history. Replace it with "the ask file" and keep the quoted ask text as is. No other local path, private project name, session id or other repo's PR number appears in the added lines.
- [non-blocking] agent-agnostic/hooks/lane-artifact-shell-guard.sh (`syntax_check`, `shell_walk`) allows `bash -n`/`sh -n` of any script, but S5, the `docs/pipeline.md` text and the changelog name only `resolve-scratch.sh`, `parent-tree-guard.sh` and `scope-writes.sh`. `-n` never executes, so this is safe; make the docs say any script, or add the name check.
- [non-blocking] docs/changelog now has two `## 12-17-26` headings in a row (the new entry sits above the parent-tree-guard-baseline entry under a second duplicate heading). Merge them under one heading.

### Unfinished items
- none

### Open questions
- Live Antigravity payloads carry `cwd`? Already recorded in docs/known-issues.md as a post-landing check; no verdict impact.

## Round 2 — 12-17-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 1
base: c78dc429c7cec6b04b335ee3695653f931b67474
head: fd6c17a5abce308b5db66eb785125d752f55e225
```

Severity profile: none applied.
Tests: reused, nothing run. fd6c17a changes only docs and plan files over b8a0d68 (spec.md, docs/changelog, docs/pipeline.md, this report), so the round 1 cited records still stand. run-isolated.test.sh skipped (known issue).
Round 1 fixes verified in the diff: spec.md:5 no longer carries a local path; docs/changelog has one `## 12-17-26` heading; changelog and docs/pipeline.md now say `bash -n`/`sh -n` of any script, matching the code. Spec S5 naming three scripts is a subset of what the code allows and was accepted by the caller as deliberate.
Public-repo scan of the added lines: no local path, user id, session id or other repo's PR number outside the round 1 section of this report.

### Findings
- [non-blocking] Round 1 of this report quotes the scratch path it flagged. Rounds are never overwritten, and the file is removed at finalize (only plan.md and spec.md are archived), so the squash tree will not carry it; it stays only in branch history.

### Unfinished items
- none

### Open questions
- none
