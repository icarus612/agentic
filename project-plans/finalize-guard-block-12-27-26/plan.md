# plan-diagnosis: a guard blocks push-pr finalize from archiving a plan

> [!WARNING]
> These subphases edit guard hook scripts:
> - 1.1 edits `agent-agnostic/hooks/parent-tree-guard.sh`
> - 2.1 edits `agent-agnostic/hooks/plan-lifecycle.sh`

## Phase syllabus
- [ ] Phase 1: Guard fix
  - [ ] 1.1: C1 — a sticky deny ends when its change is reverted        (lane 1)
- [ ] Phase 2: Script fix
  - [ ] 2.1: C2 — plan-lifecycle refuses a flag where a value belongs   (lane 2)
- [ ] Phase 3: Process fix
  - [ ] 3.1: C3 — who sets a row only the PR gate can prove             (lane 3)

## Goal & scope

Find why daedalus-games PR 105 could not finish `push-pr --stage finalize`, separate "working as designed" from "guard bug", and plan the fixes.

**Verdict, in short.** The cause is **proven** from that run's own files. It is three things, not one guard bug:

1. **By design:** `plan-lifecycle.sh archive` refused because spec row S6 was `open`. S6 says "the fix ships as its own bugfix PR ... with its gates passed and ready for the user to merge". The plan marked it `Not planned: S6 — the run's own push-pr stages and its gates deliver it`. The documenter left it `open` at Record (before the PR gate), and no later stage is allowed to set it. This is a gap in the process (C3), not in a guard.
2. **By design:** push-pr then edited `spec.md` itself. `parent-tree-guard.sh` judges any agent at a parent worktree that is not planner, documenter or committee as the orchestrator, which may not change `spec.md`. That deny was correct.
3. **Guard bug (C1):** the deny was kept against the exact file bytes. After push-pr's edit was reverted, the documenter made the same edit (`S6 met`), got the same bytes, and the guard denied it again. Being reverted did not clear the old verdict.
4. **Caller bug that the script let through (C2):** the force-incomplete try ran `archive <dir> --force-incomplete --commit`. `--force-incomplete` takes the next word as its reason, so `--commit` became the reason and no commit happened. The moved, edited plan then sat in the tree, and the guard denied it as an orchestrator change.
5. **Not a hook:** the documenter's last try (`mark-spec.sh round` first, to dodge the stuck bytes) was refused by the machine's auto-mode safety check, not by any repo hook (progress log line quoted below).

It is not specific to that repo or to its Godot sandbox setup. Any run whose spec holds a row that only the PR gate can prove hits step 1. Agentic PR #31 finalized cleanly because all its rows were `met` at Record, so its archive was a plain rename committed in the same call (commit `3d185a7`: two renames with 0 changed lines, three review files removed).

**Pick gate (12-27-26, spec Ask of record):** all three candidates picked ("All three (Recommended)"); the guard-hook edits in 1.1 and 2.1 authorized ("authorize"); D1 = option A ("The docs agent, sent again after the PR review passes (Recommended)").

**In:** C1, C2, C3 (option A).
**Out:** editing the daedalus-games repo; `agent-specific/claude/hooks/art-approval-guard.sh` and `tests/art-approval-guard.test.sh` (open run art-guard-miss); the auto-mode safety check (not repo code); widening any role's write scope.

## Scope & Sources

- Ask: `finalize-guard-block-12-27-26.spec.md`, Ask of record (verbatim).
- Base: `main` @ `f42eff0`. No suspect commit: the guards involved last changed in #25 (`43a8210`) and #23 (`c78dc42`).
- Game run, read only: `/home/icarus64/repos/money-makers/daedalus-games/.workflows/sandbox-parallel-runs/` — `.artifacts/plans-ledger`, `.artifacts/progress-log.md`, `project-plans/sandbox-parallel-runs-12-27-26/{plan.md,spec.md}`, `git log`.
- Guard audit, read only: `/run/user/1000/claude-guard-audit/8499666b-c64d-452e-903f-174a4c344915/` — begin/end lines for every PreToolUse guard on the relevant calls.
- Hand-over note: `/home/icarus64/.config/Claude/side-session-notes/local_9433e132-ed72-403c-b119-03b50c69b2bb/sandbox-parallel-runs.md`.
- Code read: `agent-agnostic/hooks/parent-tree-guard.sh` (whole file), `agent-agnostic/hooks/plan-lifecycle.sh:63-65,148,242-274,351-434`, `agent-agnostic/skills/push-pr/SKILL.md:110-117`, `agent-agnostic/skills/document-local/SKILL.md:38`, `agent-agnostic/skills/dae/SKILL.md:132-140`, `tests/parent-tree-guard.test.sh:1312-1340` (case 36).

## Reproduction

Not re-run: the brief forbids loose probe scripts, and the run's own files already show each step. A reproduction is planned as test cases (1.1 and 2.1), to be run with `bash tests/run-isolated.sh --sha256 <hash> <absolute test path>` if the live shell guard refuses them plainly.

What the files show, in order:

1. Record (13:15, audit `toolu_013h79YH7zDi2uPa1UYJGy6b`): `mark-spec.sh status ... S6 open`, Rounds row "S6 left open, delivered by push-pr and gates, no evidence yet".
2. Finalize r1: archive refused, "S6 open" (progress log: `finalize r1 stopped: archive refused, S6 open`). This is `plan-lifecycle.sh:404-410` working as designed.
3. `mark-spec.sh status ... S6 met` from push-pr (13:57). Ledger: `deny c059f1ca... .../sandbox-parallel-runs-12-27-26/spec.md`. Every PreToolUse guard on that call ended `0` (audit `toolu_01JUXkmSAtJSwtB6wBosHzzc`, `toolu_01XsQLNWuPS8cTQk37LQ1Loy`), so the deny came from the PostToolUse `parent-tree-guard.sh`, the only Bash guard that writes `plans-ledger`.
4. Progress log: `S6 met blocked: parent-tree-guard hash-sticky denial on spec.md (first made by push-pr finalize) ... spec.md reverted clean`. The ledger still holds the `deny c059...` line; nothing in the guard clears it (`ledger_verdict`, `parent-tree-guard.sh:224-235`; a non-absent deny wins over any role, `:311-318`).
5. `archive project-plans/sandbox-parallel-runs-12-27-26 --force-incomplete --commit` (15:28, audit `toolu_01Ap3exooWHggd2pBoc24hxR`, all PreToolUse guards `0`). `plan-lifecycle.sh:148` sets the reason to `--commit`, so `commit=0`; `insert_incomplete_note` (`:242-247`) changes the moved plan. Ledger: `deny a920048d... .../completed/sandbox-parallel-runs-12-27-26.md` (new bytes, no `src` line to inherit), while the moved `spec.md` got `ok c1eedabb...` (same bytes the documenter wrote, inherited) and the three removed review files got `ok absent`.
6. Progress log: `documenter's mark-spec.sh round still blocked by auto-mode classifier`. Then the run ended: `ENDED at finalize: user chose merge-as-is 12-27-26. #105 stays draft; user merges. Plan not archived (S6 open).`

Candidates ruled out by the audit (every one ended `0` on each call above): `look-only-shell-guard.sh`, `lane-artifact-shell-guard.sh`, `branch-squash-guard.sh`, `no-attribution-guard.sh`, `pr-ready-hygiene-guard.sh`, `pgrep-loop-guard.sh`, `art-approval-guard.sh`. `scope-writes.sh` judges only Write/Edit tools, and every step above was a Bash call. No sign of a run-mode mix-up (#25/#27): the look-only guard passed every call.

## Ranked Candidates

- [ ] C1: a sticky deny outlives the revert of the change it judged — **proven**, likelihood High, ease High. Detail: subphase 1.1.
- [ ] C2: `--force-incomplete` swallows the next flag as its reason — **proven**, likelihood High (it caused the second deny), ease High. Detail: subphase 2.1.
- [ ] C3: no stage may set a row that only the PR gate can prove — **proven** as the root of the deadlock, likelihood High, ease Med (process wording across two skills; D1 = A picked). Detail: subphase 3.1.

### Phase 1: Guard fix

**1.1: C1 — a sticky deny ends when its change is reverted**

- File scope: `agent-agnostic/hooks/parent-tree-guard.sh`, `tests/parent-tree-guard.test.sh`.
- Specs: S1, S2, S3, S6.
- Evidence: steps 3-4 above. The guard's own message says the verdict "sticks to the content hash"; that is right while the denied bytes are still in the tree (it stops an allowed role from adopting an orchestrator's leftover change, case 36), but wrong after a revert: the path is back to the committed version, so a later identical edit is a new act by whoever makes it.
- Fix: in `scan_root`, before the early return on an empty status (`:285-286`), for each ledger `deny <hash> <path>` whose path lies under this root's plans or docs root and is not in the current `git status` set (count both sides of a rename as present), append one `clear <path>` line. `ledger_verdict` then reads only the lines after the last `clear <path>` for that path. Same in credit mode, since it reads only real git state.
- Pattern to follow: the existing ledger line kinds (`ok`, `deny`, `src`) and their exact-line `grep -xF` reads.
- Must not loosen: a deny whose bytes stay in the tree keeps denying under every role (case 36); no change to `resolve_role` or `role_allows`; the orchestrator and unknown agents stay denied on `plan.md`/`spec.md`; a revert done by someone else does not credit the next content — the next change is judged fresh by the role making it.
- Acceptance: (a) new case: orchestrator edits `spec.md` → exit 2; file restored to HEAD → guard exit 0 and a `clear` line written; documenter writes the same bytes → exit 0. Fails before the fix at the last step. (b) new case: orchestrator edit left in place, role flipped to documenter → still exit 2 naming `plans-ledger`. (c) cases 36 and 37 and every other existing case pass unedited. (d) new case: `plan-lifecycle.sh archive <dir> --commit` on an all-`met` plan in a parent worktree → guard exit 0 (S6).
- Test oracle: new contract tests (the cases above), plus the existing suite of `tests/parent-tree-guard.test.sh` and `tests/parent-tree-guard-run-record.test.sh`.

### Phase 2: Script fix

**2.1: C2 — plan-lifecycle refuses a flag where a value belongs**

- File scope: `agent-agnostic/hooks/plan-lifecycle.sh`, `tests/plan-lifecycle.test.sh`.
- Specs: S4.
- Evidence: step 5. `need_value` (`:63-65`) only checks that a next word exists; `:148` stores it as the reason. The ledger shows the move stayed uncommitted, and the archived plan's bytes differ from the documenter's last `plan.md` (`7dff...` → `a920...`), which fits the inserted `> Archived incomplete: --commit` line.
- Fix: `need_value` refuses a value that starts with `--`, with `flag <name> requires a value` (every value flag goes through it, so one change covers all).
- Pattern to follow: the existing `err` calls in the flag loop.
- Must not loosen: `--force-incomplete` still needs a non-empty reason (case 08, case 45, case 65 unchanged); nothing else in archive's completeness checks changes.
- Acceptance: new case `archive <dir> --force-incomplete --commit` exits non-zero, names `--force-incomplete`, and leaves the plan dir, `completed/` and `git log` unchanged. Fails before the fix (today it exits 0 with a moved, unarchived-commit tree). All existing cases pass unedited.
- Test oracle: new contract tests plus the existing suite of `tests/plan-lifecycle.test.sh`.

### Phase 3: Process fix

**3.1: C3 — who sets a row only the PR gate can prove**

- File scope: `agent-agnostic/skills/dae/SKILL.md` (the Ship bullet, `:132`) and `agent-agnostic/skills/document-local/SKILL.md` (step 2, `:38`).
- Specs: S5.
- Picked: D1 = A, "The docs agent, sent again after the PR review passes (Recommended)" (spec Ask of record, 12-27-26).
- Evidence: game `plan.md:35` `Not planned: S6 — the run's own push-pr stages and its gates deliver it`; game spec Rounds row "S6 left open ... no evidence yet". `document-local` step 2 says a `Not planned:` row is set `met` with evidence or `dropped` — neither fits a row whose evidence (the PR gate) comes after Record. `dae/SKILL.md:155` says the orchestrator never writes `spec.md`, and `push-pr/SKILL.md:117` gives push-pr no spec write, so after Record nobody may set it. The orchestrator in the game run sent the documenter in after the PR gate by hand; that is the shape option A writes down.
- Fix: in the `dae/SKILL.md` Ship bullet, between the PR gate and `push-pr --stage finalize`, add one short step that runs only when `spec.md` still has `open` rows that the plan's `Not planned:` lines give to the run's publish stages (its PR, its gates). The orchestrator sends the `documenter` again with the plan path, the run dir and the passing `pr-review.md` path. The documenter sets each such row `met` when that round passed (verdict `ready` or `tentative` with `next: proceed`), otherwise leaves it `open` so finalize refuses as today, and adds one Rounds row. The orchestrator then pushes it with `push-pr --stage update` and goes on to finalize. When no such row exists, nothing changes. In `document-local` step 2, name this post-gate pass: it touches only those rows and the Rounds table, uses `mark-spec.sh`, and writes no docs.
- Pattern to follow: the existing Record dispatch in the same Ship bullet and the `Not planned:` handling sentence in `document-local` step 2.
- Must not loosen: push-pr and the orchestrator still never write `spec.md`; `archive` still refuses open rows without `--force-incomplete`; the post-gate pass sets no row that its `Not planned:` line does not give to the publish stages.
- Acceptance: the wording is in both files; a dry walk of the game run's shape (S6 `Not planned:`, PR gate passed) reaches `archive --commit` with S6 `met` by the documenter and no `--force-incomplete`; a run with no such row walks the Ship steps as before.
- Test oracle: equivalence check — the walk-through against the written steps; no script changes.

## Diff Summary

No suspect diff: the failure is the current `main` behaviour (`f42eff0`), met for the first time by a spec row that only the PR gate can prove.

## Open Questions / Unverified

- **Unverified:** the `agent_type` the push-pr fork carries in a hook payload. It does not change the finding: any value other than planner, documenter or committee is judged as the orchestrator at a parent worktree (`parent-tree-guard.sh:114-129`), and push-pr has no spec write by design.
- **Unverified:** that `mark-spec.sh status S6 met` on the reverted file gives exactly hash `c059...` again. Supported by the progress log ("hash-sticky") and by `mark-spec.sh` being a fixed rewrite; test 1.1(a) proves the mechanism.
- **Not a hook:** the auto-mode safety check refused the documenter's reordered `mark-spec.sh round`. Nothing here changes that check.
- **State of PR 105:** the run ended with "merge-as-is": the PR stays a draft and the plan is not archived. If it merges like that, `cleanup-merged` will not find the plan in `completed/`.

## What the other session should do

- Do not run `archive ... --force-incomplete --commit` again; `--commit` is taken as the reason (C2).
- Do not reorder or reword `mark-spec.sh` calls to get round the stuck deny; that is a way round a guard.
- After C1 lands and the install is synced: on the next Bash call in that worktree the guard clears the old deny (the file is clean). Then the orchestrator sends the documenter to set S6 `met` with a Rounds row, pushes with `push-pr --stage update`, re-asks the finalize confirmation, and runs `push-pr --stage finalize`, whose plain `archive --commit` works once every row is `met`.
- If the user merges PR 105 first, as the "merge-as-is" pick allows, the plan stays unarchived; that clean-up is new work in the game repo, not this run's.

## Risks, decision points

- **D1 (settled 12-27-26): A** — a short documenter pass after the PR gate, before finalize. Not taken: B (planner makes no such rows), C (skip 3.1).
- **Base:** `main` moved to `022cd2a` (PR #32, art guard files only); this branch is on `f42eff0`. No file overlap with this plan; the base sync is a later run step.
- **Risk (C1):** a `clear` line written from a stale status could unstick a deny too early. Mitigation: it is written only from the live `git status` in the same call, and the next change is still judged by its own role.
- **Risk (C2):** a real reason that starts with `--` is refused. Accepted: a reason is prose.

## Stack & MAJOR versions

- Bash scripts and Bash test files; no package manifest. Verified from the shebangs `#!/usr/bin/env bash` in `agent-agnostic/hooks/parent-tree-guard.sh:1` and `agent-agnostic/hooks/plan-lifecycle.sh:1`. `python3` is used only for JSON reads (`parent-tree-guard.sh:414`).

## Conventions to enforce

- Repo is the source; never edit `~/.claude/` (`.claude/rules/source-push-sync.md`).
- Minimal code comments; tests carry no explanatory comment blocks (rule `minimal-code-comments`).
- A test file the live shell guard refuses is run with `tests/run-isolated.sh --sha256 <hash> <file>`, one file per command (`docs/conventions.md:256`).
- Affected-only tests (rule `test-scope`): each lane runs only its own test file(s).
- One command per shell call; never `cd && git`.
- Do not touch `agent-specific/claude/hooks/art-approval-guard.sh` or `tests/art-approval-guard.test.sh`.

## Skill mapping

- 1.1, 2.1: `builder` (lanes 1 and 2), `coder` + `contract-tester` per packet.
- 3.1: `builder` (lane 3); prose only.
- Record: `documenter` via `document-local` (hooks README and changelog lines for C1 and C2).

## Post-landing checks

- After the merge and `sync-install.sh`: in the game worktree, the next guard run writes a `clear` line for `spec.md` in `.artifacts/plans-ledger`, and a documenter `mark-spec.sh status ... S6 met` passes. A failure becomes a new ask in the Agentic session.
- Message session `local_9c8c8d6c-e4d7-4345-94e3-90fa58298a63` to finish finalize as in "What the other session should do".
