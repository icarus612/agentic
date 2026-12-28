# code-review

## Round 1 — 12-28-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Tests (per test-scope)

- Cited, not re-run: newest green record at head 9416db0 (progress log): `ran: bash tests/plan-lifecycle.test.sh @ 9416db0 -> pass (117/0)`; `ran: tests/parent-tree-guard.test.sh via sealed runner @ 9416db0 -> pass (124/0)`. `git diff --name-only 9416db0..HEAD` is empty (HEAD = 9416db0, tree clean). Red-before-green is in the l1/l2 exit reports (old guard 123/1, old script 107/10).
- Verified by reading: the diff against `main...HEAD` touches only the five product files (guard, plan-lifecycle, dae/SKILL.md, document-local/SKILL.md, and the two test files). The plain `main..HEAD` diff also shows PR #32's art-guard files as deleted only because main moved; that is the pending base sync, not this run's change.

### Findings

- [non-blocking] agent-agnostic/hooks/parent-tree-guard.sh:267-277 `clear_resolved_denies` treats "path absent from `git status`" as "reverted". Absence also happens when the bytes are still in the tree but hidden (`git update-index --assume-unchanged` / `--skip-worktree`, `git stash push -u`). Shape for a test case: orchestrator edits `spec.md` (guard exit 2, deny written); orchestrator hides the path with assume-unchanged (guard exit 0, clear written); later the path is shown again while the role is `documenter` (or a `credit` scan). Expected: exit 2 naming plans-ledger, as case 83. Actual by reading: no deny after the clear, the role allows `spec.md`, `record_ok` credits the orchestrator-authored bytes. Needs a deliberate hide-then-unhide, and an orchestrator that commits the edit escapes the guard the same way today, so this is no worse in kind and I rate it non-blocking. Cheap fix: write the clear only when the file is gone or its hash equals the HEAD blob, or when `git ls-files -v` shows no hidden flag. Same test file, one case each for assume-unchanged and stash.
- [non-blocking] tests/parent-tree-guard.test.sh (cases 82-85): not covered, so unproven — (a) a clear for path P1 does not clear a still-present deny on P2 (two denied paths, revert one, the other must still exit 2); (b) a denied rename (`git mv` of a plan file) with one side reverted; (c) a denied path that is deleted and left deleted (` D` stays in status, so no clear; expected exit 2 for orchestrator). By reading, the code handles (a) and (c); (b) depends on `dae_porcelain_abs` handling the `XX <src>` form, which I did not run. Each is a small added case.
- [non-blocking] ledger forging: `clear <path>` lines are written to `.artifacts/plans-ledger`, which no hook protects by name (grep of hooks finds no ledger reference outside the guard). A shell write of a `clear` line is therefore possible, as a forged `ok` line is today. Not new exposure, but the new line type makes a one-line forge enough to lift a sticky deny. Question for the user: protect the ledger in `lane-artifact-shell-guard.sh` / `scope-writes.sh` in a later run, or leave it?
- [non-blocking] agent-agnostic/skills/document-local/SKILL.md step 2, post-gate pass: it sets each qualifying row `met` whenever the passing round's verdict is `ready`/`tentative+proceed`, without requiring that the round actually covers that row's text (S6 in the game run reads "ships as its own PR, reviews passed", which a `ready` round does prove, but a different `Not planned:` row, e.g. a user-approval row, would also be set `met` by any passing gate). Add: set a row only if the plan's `Not planned:` line names the PR or the gates as its evidence and the round speaks to it. Also the sentence after the new pass still says "Then add one `mark-spec.sh round` row for this Record pass", so a post-gate run reads as adding two Rounds rows and as continuing into steps 3+ ("write no docs" vs the later docs steps). Reword so the post-gate pass ends after its one Rounds row.
- [non-blocking] agent-agnostic/skills/dae/SKILL.md Ship bullet: the post-gate documenter commit is pushed after the PR gate passed, so the gate's diff does not include it. Question: should the post-gate commit be limited to `spec.md`, or does the gate need a quick check for it? As written the change is spec-row text only; no other guidance was removed or contradicted (the diff is a pure insertion in both skill files).

### Verified facts

- C1: a `clear` is appended only when the path has a `deny` after its last clear and the path is absent from status (both rename sides counted); `ledger_verdict` reads only lines after the last clear, so a repeat of the same bytes by the orchestrator is denied afresh (case 84), a deny still in the tree still denies (case 83, S2), and orchestrator/unknown roles gain no write (`role_allows` untouched, S3). `inherits_source` is untouched and still reads the whole ledger, so the `src`/clear question the builder raised resolves to: src lines survive a clear, which is the safe direction. Archive `--commit` under documenter exits 0 (case 85, S6).
- C2: `need_value` refuses a next word starting with `--` for all 11 value flags, via `err` before any state change (the parse loop runs first); exit 1, flag named. Cases 80-84 check plan unmoved, no commit, and a positive control (82). Grep found no caller or test passing a value that starts with `--`. A bare `--` value is also refused; fine.
- C3: pure insertion in both skill files; push-pr and the orchestrator still never write `spec.md`; archive still refuses open rows.

### Open questions

- Ledger protection (third finding) and the post-gate commit review (fifth finding) are for the user; neither blocks.

## Round 2 — 12-28-26

```
verdict: ready
next: proceed
blocking: 0
non-blocking: 2
```

### Tests (per test-scope)

- Cited, not re-run: `ran: tests/parent-tree-guard.test.sh via sealed runner @ 8b333f5 -> pass (129/0)` (progress log Tests section); HEAD is 8b333f5 and the tree is clean, so `git diff --name-only 8b333f5..HEAD` is empty. Plan-lifecycle files are unchanged since 9416db0 (117/0 there). No probe scripts were written or run.

### Round 1 findings, status

- Finding 1 (hide shapes): CLOSED. `path_equals_head` reads the real file and `HEAD:<rel>`, never `git status` or index flags, so `--assume-unchanged` and `--skip-worktree` leave a modified file different from HEAD and no clear is written. Case 86 covers both flags, unhides, then checks a documenter still gets exit 2 naming plans-ledger.
- Finding 2 (missing tests): CLOSED. Case 87 is two denied paths with one reverted. Case 88 is a denied rename undone, with the documenter write after it. Case 89 is a denial left deleted. Case 90 is stash and apply.
- Finding 4 (wording): CLOSED. document-local step 2 sets a post-gate row `met` only when the plan's `Not planned:` line names the PR or gates as evidence and the round is `ready` or `tentative`+`proceed`. It then says "add exactly one `mark-spec.sh round` row, then stop... skip the steps below". The normal Record pass keeps its own single Rounds row.

### Findings

- [non-blocking] agent-agnostic/hooks/parent-tree-guard.sh:254-270 `path_equals_head` compares content only, not type or mode. Shape: HEAD holds a regular file whose bytes have no trailing newline (for example `x`); the orchestrator replaces it with a symlink whose target text is `x`. Both hash to the same blob, so a clear is written while the tree differs. Expected: no clear, exit 2. A chmod-only change clears the same way, but no role gains a write from it, since `role_allows` is untouched. Real spec and plan files end in a newline, so the symlink shape needs a deliberate no-newline file. Cheap fix: also require the same `git ls-files -s`-style mode as the HEAD entry (`git ls-tree HEAD -- <rel>`), plus one case in the guard's own test file.
- [non-blocking] agent-agnostic/hooks/parent-tree-guard.sh:274,335 `clear_resolved_denies` takes a second argument (`$status`) that it never reads, and the caller still passes it. Drop it from both.

### Verified facts

- Soundness of `path_equals_head`, checked by reading:
  - File vs directory: a directory at the path is neither a link nor a regular file, so it returns 1 and no clear is written. A path absent in the tree whose HEAD entry is a tree object returns 1.
  - CRLF and filters: `hash-object -- <path>` applies the path's clean filters, so a file whose only difference is autocrlf or a clean filter compares as git sees it. That is the right answer for "no change".
  - Submodule: a gitlink at HEAD yields a commit id and a directory in the tree, so it returns 1. This is the safe direction.
  - Spaces: every expansion is quoted, `rev-parse "HEAD:$rel"` takes the path literally, and the ledger loop uses `read -r kind hash path`, which keeps spaces in the last field.
  - A root that differs by an unresolved symlink fails the `"$1"/*` prefix case, so it returns 1: no clear, deny kept. It fails safe.
  - A path that is both absent and absent at HEAD (a denied new file that was removed) clears. That is correct.
- Rename source side: on a denied `git mv` both sides are in the ledger. Undoing it restores the source blob (equal to HEAD) and removes the destination (absent in HEAD), so both clear. A source left deleted keeps its `deny` and behaves as in case 89. The missing "source side only" case reduces to case 89, so I count it covered.
- Committed denied change: the file then equals HEAD and a clear is written. The round 1 version also cleared it, because the path left `git status`. This is the same behaviour, not worse. A commit by a denied role does not itself get a write the role lacked: `role_allows` and `resolve_role` are untouched, and any later edit of the file is judged fresh by whichever role is present.
- Stash decision (contract l1.md line 46): sound. `git stash push -u` really removes the bytes, so there is nothing to guard. `git stash apply` brings the bytes back as a new write: an orchestrator is denied again (case 90, exit 2), and a documenter is allowed only where it already could write. Residue: if a documenter ran the apply of an orchestrator-authored stash, the bytes would be credited. That needs a deliberate cross-role hand-off and is not worse than the committed-file shape above.
- `inherits_source`, `record_ok` and `ledger_verdict` are unchanged by the rework (git diff 9416db0..HEAD touches only the guard's helper block, the document-local line, and the test file).

### Open questions

- Restated from round 1, not blocking: (a) ledger forging. Nothing protects `.artifacts/plans-ledger` by name, and a `clear <path>` line in it lifts a deny. Protect it in `lane-artifact-shell-guard.sh` / `scope-writes.sh` in a later run, or leave it? This change did not make it worse: the clear line type already existed, and the new check only stops the guard writing clears without cause. (b) The post-gate documenter commit lands after the PR gate. Should it be limited to `spec.md` rows, or get a quick check?
- New, minor: should a denied change that the orchestrator later commits be treated as accepted baseline (current behaviour, same as round 1), or should a commit also be a guarded event?
