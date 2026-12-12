# Base-race quick check: skip the full PR re-review when only the changelog collides

### Ask of record

**12-12-26** — There should be a quick review skill for when the only conflict is in the change log. It should just make sure none of the new changes touch shared things that we use in our current run, and as long as the changes dont effect our code (ie changing a function that we may not have edited, but that we use wouldn't cause a conflict but would still require a full review at that point). If even one item is found, it stops and runs a full review

**12-12-26 — appended, clarification** — This should inly be for race condition style issues where changes to dev are made between you checking and you reviewing

**12-12-26 — appended, go-ahead** — Go ahead and do a new dae run now for the agentic fix

## Phase syllabus

- [ ] Phase 1: Review-report anchors and the race record schema
  - [x] 1.1: Record the reviewed base and head in a review round        (lane 1)
  - [x] 1.2: `validate-report.sh --kind race`                           (lane 1, after: 1.1)
- [ ] Phase 2: The mechanical race check
  - [x] 2.1: `base-race-check.sh scan`                                  (lane 2)
  - [x] 2.2: `base-race-check.sh record`                                (lane 2, after: 2.1)
  - [x] 2.3: `base-race-check.sh covers`                                (lane 2, after: 2.1)
  - [x] 2.4: `base-race-check.sh lane-merge`                            (lane 2, after: 2.1)
- [ ] Phase 3: The new record kind in the plan lifecycle
  - [x] 3.1: Allow `race-review.md` in a plan dir                       (lane 3)
- [ ] Phase 4: Skill and workflow wiring
  - [x] 4.1: New `review-race` skill                                    (lane 4)
  - [x] 4.2: `review-pr` records its anchors                            (lane 4)
  - [x] 4.3: `push-pr` finalize coverage check                          (lane 4)
  - [x] 4.4: dae router and build-dispatch race path                    (lane 4)
  - [x] 4.5: `run-artifacts` rule and AGENTS.md indexes                 (lane 4)
- [ ] Phase 5: Integration
  - [x] 5.1: Cross-lane contract tests                                  (after: 1.2, 2.2, 2.3, 3.1, 4.3)
  - [x] 5.2: Full suite and scope verification                          (after: 5.1, 2.4, 4.1, 4.2, 4.4, 4.5)

---

## Goal & scope

**Goal.** Make one specific situation cheap. A dae `ship: publish` run has a passing PR-gate round. Then the base branch moves because another PR lands. Under today's rules (`agent-agnostic/skills/dae/SKILL.md:148-149`) that always costs a base-sync builder lane, the integration gates, and a full `review-pr` round, even when the only collision is a changelog entry. After this change, a cold `review-race` check looks only at the incoming base commits in the race window. If nothing in them touches anything the run uses, the last passing review round still stands. The run then resolves the changelog collision, runs the tests, and finalizes with no new full review round. On the first hit it stops and falls back to today's full path.

**In scope**

- **The race window only.** The window opens at the base sha the last passing PR-gate round judged against and closes at the current base tip. Per the 12-12-26 clarification, this covers only "changes to dev … made between you checking and you reviewing". That explicitly includes a base that moves **while the review round is running**. The round's anchor is the merge-base the review actually diffed (`review-pr` uses a three-dot diff), so commits that land mid-review fall inside the window. It also covers the same race arriving after a passing gate and before finalize. A branch that changed for its own reasons is **ineligible** and takes the full path.
- **Trigger.** The only paths changed on both sides of the race window are changelog files, and there is at least one. Any other both-sides path means the full path. See DP-4 for the zero-overlap case.
- **Hit rules.** These run in a fixed order and stop at the first hit. When a rule is uncertain, it counts as a hit. The rules are: incoming change to a file the branch also changed (R1); incoming change to shared config, CI, or a directory the run's code lives under (R2); the run's changed code references an incoming changed file by path, basename, or stem (R3, the mechanical half of the "function/scene/asset we use" rule); and incoming change to a function, class, constant, scene, or asset the run's changed code uses (R4, the model tier). Tests the run touched are covered by R1.
- **Durable record.** A new record kind, `race-review.md`, sits in the plan dir. Each check appends one round, whatever the result: `clean`, `hit`, or `ineligible`.
- **Mechanical enforcement at finalize, only when the base moved** (DP-9, decided: user, 12-12-26). `push-pr --stage finalize` adds a refusal that fires only when the base merged into HEAD differs from the passing round's `base:` anchor. In that case it refuses unless a `clean` race round bridges the round to HEAD and the merge changed nothing but changelog files. A product commit after a passing gate with an unmoved base is NOT newly refused. Today's prose rule still governs that case.
- **Race-lane verification at merge-back** (K1, decided: user, 12-12-26, "Check the merge"). The race variant's base-sync child is verified by a D4-style tree check (`base-race-check.sh lane-merge`, D6), not by `verify-scope.sh`'s UNREPORTED rule. The merge result must differ from the base tip and the parent only in changelog paths, and every other path must match one side exactly. Every changelog line the branch added must survive in the merge result (D6 step 5, decided: user, 12-12-26).
- **Testable.** Every mechanical piece gets fixture-repo contract tests under `tests/`, following the existing `*.test.sh` patterns.

**Out of scope**

- Any general "after any sync" replacement for the full review. The user explicitly narrowed the ask away from it.
- Non-changelog conflicts. These are always the full path.
- This repo's own landing path, `.claude/skills/push-main`. It has no PR gate and no finalize stage, so it has no race window in this sense. Step 3 there already refuses on conflict.
- Posting `race-review.md` rounds to GitHub through `comment-pr`. See DP-10.
- How today's ordinary (non-race) base-sync lane passes `verify-scope.sh`. It is unchanged here. Only the race variant gets its own verification (2.4).
- Docs pages under `/docs`. They are written by the `documenter` agent at Record, not by a builder lane (see Skill mapping).

**Supersedes:** nothing.

---

## Stack & MAJOR versions

This repo has no package manifest. Its stack is the shell toolchain its hooks bind to, verified from the environment.

| Component | Version / flavor | Verified from |
|---|---|---|
| Bash | 5.1.16(1) | `bash --version` |
| git | 2.34.1. **`git merge-tree --write-tree` is NOT available (it needs ≥ 2.38).** The design must not depend on a trial merge. | `git --version` |
| grep | ugrep 7.8.4. Mis-parses a leading `--` and patterns beginning `- ` (`shell-discipline`). | `grep --version` |
| awk | mawk 1.3.4. Misreads `--` placed after the program text. | `awk -W version` |
| Test framework | None. Hand-rolled `tests/*.test.sh`, each runnable as `bash tests/<name>.test.sh`, exit 0 when all cases pass. | `ls tests/`, `tests/push-pr-gate-refusal.test.sh:1-45` |

---

## Conventions to enforce

1. **This repo is the SOURCE and `~/.claude/` is an install.** Edit `agent-agnostic/` only. Land through `push-main` and then `sync-install.sh` (`.claude/rules/source-push-sync.md`, `.claude/skills/push-main/SKILL.md`).
2. **`domain: universal` content must not reference this repo's layout.** Skills refer to each other by name and to scripts by install path (`~/.claude/hooks/<x>`, or the project's `.claude/hooks/` copy) (`AGENTS.md`, "The install target is flat").
3. **Tech-agnostic.** The race check must not bake in any stack. Changelog, shared-path, and reference detection are path and text rules only, never language-aware parsing (`tech-agnostic`).
4. **The status vocabulary is enforced by code, not prose.** The new record gets a writer (`base-race-check.sh record`) and a validator (`validate-report.sh --kind race`), mirroring `report-verdict.sh` and `validate-report.sh` (`run-artifacts`, `agent-agnostic/hooks/report-verdict.sh:1-27`).
5. **Gates judge, workers build, and the orchestrator does neither.** No merge or conflict resolution by the orchestrator or by any fork. The changelog resolution happens in a base-sync builder lane (`agent-agnostic/skills/push-pr/SKILL.md:73`, `dae/SKILL.md:165`).
6. **Pointers, not payloads.** `review-race` gets paths and returns an envelope pointing at `race-review.md` (`dae/SKILL.md:167`).
7. **Spec-embedded shell blocks are tested by extraction.** A new finalize predicate gets an HTML-comment marker plus a fenced `sh` block, extracted and executed by a test, exactly as `<!-- pr-gate-check -->` is (`push-pr/SKILL.md:56-61`, `tests/push-pr-gate-refusal.test.sh`). The existing `<!-- pr-gate-check -->` and `<!-- plan-archive -->` blocks and their surrounding text must stay byte-stable, because `tests/push-pr-gate-refusal.test.sh` and `tests/push-pr-plan-archive.test.sh` read them.
8. **Script header style.** Every new script uses the `SYNOPSIS / DESCRIPTION / EXIT CODES` header block, `set -uo pipefail`, an `err()` helper, and `FAIL:`/`OK:`-prefixed machine lines (`validate-report.sh:1-33`).
9. **Assert on output content, never on exit status alone. Never trust a bare zero.** Tests include positive controls (`verify-dont-assume`, `shell-discipline`).
10. **Minimal comments.** Only the script header block. No banner comments and no narrated tests (`minimal-code-comments`).
11. **The installed copies are not targets.** No subphase touches `~/.claude/**`.
12. **No attribution trailers** in any commit (`no-attribution-trailers`).

---

## Facts this plan rests on (verified)

- **No base sha is recorded anywhere today.** `grep -rniE 'base[ _-]?(sha|tip|at)|synced|base-sync|merge-base|is-ancestor'` over `agent-agnostic/`, `tests/`, `.claude/`, and `docs/` finds base sync only as prose (`dae/SKILL.md:148`), the finalize refusal (`push-pr/SKILL.md:64-73`), and an unrelated `merge-base` in `workflow-diff-check.sh:69` and `cleanup-merged`. The control was that the same grep does hit those lines. `report-verdict.sh` writes only `verdict/next/blocking/non-blocking` (`report-verdict.sh:58-61`). The progress log has no base field (`progress-log.sh --init` seeds name/branch/base-name/created only, `progress-log.sh:20-25`).
- **The right anchor is the merge-base the review judged.** `review-pr` diffs `git diff <base>...<branch>` (`review-pr/SKILL.md:26`). That three-dot diff is relative to `merge-base(base, branch)`, which stays the same whether or not the base moved during the review, as long as the branch has not merged it. So the base the review judged is exactly `merge-base` at review time. Recording that sha (plus the head sha) in the round is precise in a way that recording a progress-log line at the base-sync check is not. The progress-log line is still written, for resume and audit (4.4).
- **`race-review.md` already passes the orchestrator write guards.** `scope-writes.sh:401` and `parent-tree-guard.sh:292` allow any `*-review.md` under the plans dir. **`plan-lifecycle.sh` does not:** `archive` (`plan-lifecycle.sh:271`) and `check` (`plan-lifecycle.sh:713`) refuse any plan-dir entry outside `plan.md|story.md|plan-review.md|code-review.md|pr-review.md|sync-report.md`. Without 3.1, finalize step 2b would refuse every run that went through the race path.
- **The plans and docs dirs are resolved the way `verify-run-scope.sh:110-125` resolves them.** That is `resolve-config.sh CLAUDE_PROJECT_PLANS_DIR --default /project-plans/` and `resolve-config.sh CLAUDE_DOCS_DIR --default /docs --expect path`, with the same "rejected vs unresolvable" distinction.
- **Changelog files observed:** `docs/changelog` in this repo (`git ls-files`), and per-game `games/*/CHANGELOG.md` in the user's monorepo where this hit (`git -C …/daedalus-games ls-files`). `doc-format` names the topic file `changelog`.
- **`comment-pr`'s renderer reads header fields by key** (`comment-pr/scripts/render-pr-comment.sh:32`). Extra `base:`/`head:` keys in a pr-review header do not break it. 1.1 confirms this through the existing suite.

---

## Design summary (the contract every lane builds to)

### D1. Anchors in a review round

`report-verdict.sh` accepts optional trailing `--base-sha <40-hex> --head-sha <40-hex>`, both or neither. When given, the fenced header gains two lines after `non-blocking:`:

```
base: <sha>
head: <sha>
```

`review-pr` always passes both. `base` is `git merge-base <base-ref> <reviewed-head>` and `head` is the reviewed head sha.

### D2. The `race-review.md` round format

The file lives at `<plan-dir>/race-review.md`, or at `<plans-dir>/<run-slug>-MM-DD-YY/race-review.md` for a plan-less run.

~~~
# race-review

## Round <n> — MM-DD-YY

```
result: clean|hit|ineligible
anchor-base: <40-hex>
anchor-head: <40-hex>
incoming-base: <40-hex>
changelog-overlap: <comma-separated paths>|none
```

### Hit
- <rule-id>: <path-or-symbol> — <evidence>

### Checked
- mechanical: <scan summary line>
- symbols: <model-tier summary, or "not reached">
~~~

- `rule-id` is one of `R1`–`R4` for a hit, or `INELIGIBLE` for an ineligible round.
- `### Hit` has **exactly one** `- ` line when `result` is `hit` or `ineligible`, and **zero** when `clean`.
- `anchor-*` may be `none` only when `result: ineligible` and no passing anchored round existed.

### D3. `base-race-check.sh` (new, `agent-agnostic/hooks/`, installs to `~/.claude/hooks/`)

The script never fetches. The caller fetches, then passes `--base <ref>`, normally `origin/<base>`. It never mutates the worktree, never merges, and never creates a worktree. Four subcommands:

- **`scan <worktree> --base <ref> --pr-review <file>`** prints machine lines and stops at the first hit. Exit codes: `0` clean, `2` hit, `3` ineligible, `1` usage or environment error.
  - Anchor: the last round of `--pr-review` must pass `validate-report.sh`, read `ready|tentative` + `proceed`, and carry `base:`/`head:`. Otherwise `INELIGIBLE`. B0 = anchor base, H = anchor head, Bn = `rev-parse <ref>`.
  - Eligibility, all required, else `INELIGIBLE: <reason>`:
    - Bn ≠ B0, and B0 is an ancestor of Bn. Because B0 is the merge-base the review diffed, base commits that landed while the review round was being written fall inside B0..Bn, not before it. The mid-review race is covered with no special case.
    - HEAD is **bridged to H**. Either HEAD and H have identical trees outside the plans dir, or HEAD is a previous race merge that passes the D4 tree check against `merge-base(HEAD, <ref>)`.
    - The changelog overlap is non-empty. The overlap is the paths in `diff --no-renames --name-only B0 H` ∩ `diff --no-renames --name-only B0 Bn` whose basename matches the changelog rule (D5).
  - R1: any both-sides path that is not a changelog file → `HIT: R1 <path>`.
  - R2: any incoming path, excluding changelog files and the plans dir, that meets one of three conditions → `HIT: R2 <path>`:
    - (a) its first path segment begins with `.`;
    - (b) it sits at the repo root;
    - (c) the file sits **directly in** a directory D (not in a subdirectory of D), where D is either the directory that holds a branch-changed **code file** or an ancestor directory of it, excluding the repo root, which (b) already covers. A code file is a branch-changed path outside the changelog set, the plans dir, and the docs root.
      - Example: for the code file `apps/x/src/a.ts`, the candidate directories are `apps/x/src`, `apps/x`, and `apps`. So `apps/x/package.json` and `apps/x/src/b.ts` hit, but `apps/y/b.ts` and `apps/x/other/c.ts` do not.
  - R3: for each incoming changed path, excluding changelog files and the plans dir and including the old side of deletes, the tokens are its repo-relative path, its basename, and its stem (basename minus the last extension). If any branch-changed code file's content at HEAD contains a token as a whole word (`grep -Fw`, fixed-string) → `HIT: R3 <incoming-path> referenced-by <branch-path>`.
  - On no hit, it prints `CLEAN`, then one `SYMBOL-CANDIDATE: <path> <hunk-header-context>` line per incoming hunk of a non-changelog file (from `git diff -U0 B0 Bn`), to focus the model tier.
  - Always printed first: `ANCHOR-BASE:`, `ANCHOR-HEAD:`, `INCOMING-BASE:`, `CHANGELOG-OVERLAP:`.
- **`record <worktree> --base <ref> --pr-review <file> --report <race-review.md> --symbols <summary> [--hit <path-or-symbol> --evidence <text>]`** re-runs `scan` itself and appends one D2 round. The mechanical result always wins: a `scan` hit or ineligible is recorded as such, whatever the caller passed. `--hit` (the model tier's R4 hit) can only turn a mechanical `CLEAN` into `hit`, never the reverse. There is no way to record `clean` over a mechanical hit. It prints the round heading and result. Exit `0` when recorded, `1` on error.
- **`covers <worktree> --base <ref> --pr-review <file> [--race-review <file>]`** is the finalize predicate. Exit `0` with `COVERED: <how>`, `1` with `NOT-COVERED: <reason>`.
  - (i) The last pr-review round has **no** `base:`/`head:` → `COVERED: legacy round, coverage not checked` (DP-6).
  - (ii) `merge-base(HEAD, <ref>)` equals the round's `base` → `COVERED: base unmoved since the review`. Per DP-9 (decided: user, 12-12-26), this case does NOT compare HEAD against the round's `head`. A product commit after the gate with an unmoved base is left to today's prose rule.
  - (iii) The base moved: `merge-base(HEAD, <ref>)` ≠ round `base`. Then all of the following are required for `COVERED: race`:
    - the last round of `--race-review` is `clean`;
    - its `anchor-base`/`anchor-head` equal the pr-review round's `base`/`head`;
    - `merge-base(HEAD, <ref>)` equals its `incoming-base`;
    - the D4 tree check passes.
  - Otherwise `NOT-COVERED: base moved since the passing round and no clean race round bridges it`.
- **`lane-merge <child-worktree> --parent <parent-branch> --base <ref> --report <exit-report>`** is the race lane's merge-back verification (D6). Exit `0` with `OK:`, `1` with one `FAIL:` line per violation.

### D4. Tree check, with no trial merge (git 2.34)

H is the anchor head and Bm is the merged base. For every path in `diff --no-renames --name-only H HEAD` ∪ `diff --no-renames --name-only Bm HEAD`, excluding changelog files and the plans dir:

- if the path changed in `B0..Bm`, the blob at HEAD must equal the blob at Bm;
- otherwise it must equal the blob at H.

An absent blob counts as a value. Any mismatch fails. This proves the merge commit changed nothing but changelog files, and it holds across chained races, because the anchor is always the last full review.

### D5. Changelog rule

The basename, case-insensitive, matches `changelog` optionally followed by a single `.<ext>`. That covers `docs/changelog` and `CHANGELOG.md`. See DP-5.

### D6. Race-lane merge verification (K1, decided: user, 12-12-26)

Let P be the parent branch tip the child was cut from, Bm = `rev-parse <ref>` (the base the child merged), and M = the child's HEAD. `lane-merge` requires all of the following:

1. The child worktree is clean. Violations print `UNCOMMITTED: <path>`, matching `verify-scope.sh`'s semantics.
2. Bm is an ancestor of M, and P is an ancestor of M.
3. **Tree check, D4-style, from the merge's own two sides.** Let X = `merge-base(P, Bm)`. For every path in `diff --no-renames --name-only P M` ∪ `diff --no-renames --name-only Bm M` that is not a changelog file (D5):
   - if the path changed in `X..Bm`, the blob at M must equal the blob at Bm;
   - otherwise it must equal the blob at P.

   Each mismatch prints `FAIL: non-changelog path <p> matches neither side`.
4. **Ownership.** Let C be every changelog path whose blob at M differs from both its blob at P and its blob at Bm (a real resolution). Every path in C must be claimed in the exit report's `## Files touched` section, read with the same claim rules as `verify-scope.sh --report`. Every claimed path must be a changelog file.
   - An unclaimed resolution prints `FAIL: UNREPORTED changelog resolution <p>`.
   - A claimed non-changelog path prints `FAIL: claim outside changelog scope <p>`.

5. **Branch changelog entries survive** (decided: user, 12-12-26). For every changelog path the parent branch changed in `X..P`, every non-blank line that `git diff --no-renames X P -- <path>` adds (`+` lines, excluding the `+++` header) must occur in M's blob for that path as a whole line, at least as many times as it was added.
   - Each missing line prints `FAIL: branch changelog entry dropped <path>: <line>`.
   - If the path is absent at M, every such line counts as dropped.
   - This check runs whether or not step 4 classes the path as a resolution. Taking the base's changelog verbatim makes M equal Bm for that path, so the "differs from both sides" rule alone would never notice the branch's entries were lost.

This replaces `verify-scope.sh` for the race variant only. Incoming base files are proven to equal the base, not claimed, so the narrowed exit report stays honest. The ordinary base-sync lane and every planned lane keep `verify-scope.sh` unchanged.

---

## Phase 1 — Review-report anchors and the race record schema

### 1.1: Record the reviewed base and head in a review round

- **File scope:** `agent-agnostic/hooks/report-verdict.sh`, `agent-agnostic/hooks/validate-report.sh` (default `review` kind only), `tests/report-verdict-anchors.test.sh` (new).
- **Pattern to follow:** `report-verdict.sh`'s existing argument checks and `err()` (`report-verdict.sh:30-50`), and `validate-report.sh`'s `header_val` (`:43`).
- **Acceptance criteria:**
  - `report-verdict.sh <file> ready proceed 0 0 --base-sha <s1> --head-sha <s2>` appends a round whose fenced header contains `base: <s1>` and `head: <s2>` on their own lines, after `non-blocking:`.
  - The five-positional call with no flags is byte-identical to today.
  - Exactly one of the two flags, a non-40-hex value, or an unknown flag → exit 1, nothing written.
  - `validate-report.sh` (default kind): when the last round's header has `base:` or `head:`, both must be present and 40 lowercase hex, else `FAIL:`. Rounds without either still validate as today.
- **Test approach:** new contract tests on mktemp fixtures; assert file content and `OK:`/`FAIL:` lines. Positive control: a round written without flags still validates.
- **Test oracle:** `new contract tests`.

### 1.2: `validate-report.sh --kind race`

- **File scope:** `agent-agnostic/hooks/validate-report.sh` (new `race` case plus the usage line), `tests/validate-report-race.test.sh` (new).
- **Pattern to follow:** the existing `exit` kind case (`validate-report.sh:88-97`), and last-round extraction as in the `review` case (`:46-51`).
- **Acceptance criteria:** Validates the LAST `## Round <n>` against D2.
  - `result` is in `clean|hit|ineligible`.
  - `anchor-base`, `anchor-head`, and `incoming-base` are 40-hex. `none` is allowed for the anchors only when `ineligible`.
  - `changelog-overlap` is present.
  - The `### Hit` section has exactly one `- ` line for `hit`/`ineligible` and zero for `clean`.
  - `### Checked` is non-empty.
  - Prints `OK: race report valid (round <n>: result <r>)` or one `FAIL:` line per violation. Exit 0/1.
  - The default and `exit` kinds are unchanged, with the existing suite green.
- **Test approach:** hand-written D2 fixtures, valid and each single violation. Assert on the `FAIL:` text.
- **Test oracle:** `new contract tests`.

---

## Phase 2 — The mechanical race check

### 2.1: `base-race-check.sh scan`

- **File scope:** `agent-agnostic/hooks/base-race-check.sh` (new), `tests/base-race-check-scan.test.sh` (new).
- **Pattern to follow:** script header and plans/docs resolution as in `verify-run-scope.sh:98-125` (the `hookdir` sibling lookup, `resolve-config.sh … --root "$wt"`, abort when the docs dir is rejected). Fixture-repo idioms (`git init`, commit helpers, mktemp, cleanup trap) as in `tests/verify-scope-clean.test.sh` and `tests/workflow-diff-check.test.sh`.
- **Acceptance criteria:** Implements D3 `scan` exactly, including rule order, stop-at-first-hit, the exit codes, the always-printed header lines, D5, and the bridge condition using D4. pr-review fixtures are hand-written in the D1 format, so this lane does not wait on 1.1. Fixture cases, each a small repo with a base branch, a run branch, and incoming base commits:
  - clean;
  - R1 on a non-changelog both-sides file, including a test file;
  - R2 (a) on `.github/x.yml`, (b) on a root file, (c) on a manifest directly in the run code's own directory, and (c) on one directly in an ancestor directory;
  - R2(c) NOT fired by a file in a sibling directory, or by one in a deeper subdirectory of an ancestor (the D3 example paths `apps/y/b.ts` and `apps/x/other/c.ts`), each paired with the firing case as a positive control;
  - R2 not fired by a sibling docs page;
  - **base moved during the review round.** The pr-review fixture's `base:` is the merge-base at the moment the round was written. A base commit is created after that merge-base but before the round is appended, and the scan must place it inside B0..Bn (clean and hit variants);
  - R3 by path, by basename, and by stem;
  - R3 through the old side of a deleted incoming file;
  - ineligible when:
    - there is no anchored round;
    - the last round is rejected;
    - Bn equals B0;
    - the base was rewritten (B0 not an ancestor);
    - HEAD gained a non-plans product commit after H (the branch changed for its own reasons);
    - the changelog overlap is empty;
  - chained race: HEAD is a valid earlier race merge, and the scan is eligible against a newer Bn;
  - a plans-dir-only commit after H stays eligible;
  - `SYMBOL-CANDIDATE` lines present on clean.
- **Test approach:** new contract tests asserting the exact first `HIT:`/`INELIGIBLE:`/`CLEAN` line and the exit code. Every clean case is paired with a positive-control hit on the same fixture shape.
- **Test oracle:** `new contract tests`.

### 2.2: `base-race-check.sh record`

- **File scope:** `agent-agnostic/hooks/base-race-check.sh`, `tests/base-race-check-record.test.sh` (new).
- **Pattern to follow:** `report-verdict.sh`'s create-if-absent title line and the round-number derivation (`report-verdict.sh:52-61`).
- **Acceptance criteria:**
  - Appends exactly one D2 round per call, numbered after the existing rounds.
  - The mechanical result wins: a scan `HIT`/`INELIGIBLE` is recorded with its rule line, even when the caller passed no `--hit`.
  - On a scan `CLEAN`, `--hit X --evidence Y` records `result: hit` with `- R4: X — Y`.
  - On a scan `CLEAN` with no `--hit`, it records `result: clean`.
  - `--symbols` text lands in `### Checked`.
  - No argument combination ever produces `result: clean` when `scan` did not exit 0.
- **Test approach:** reuse the 2.1 fixture builders. Assert on the appended text. The validator round-trip is in 5.1.
- **Test oracle:** `new contract tests`.

### 2.3: `base-race-check.sh covers`

- **File scope:** `agent-agnostic/hooks/base-race-check.sh`, `tests/base-race-check-covers.test.sh` (new).
- **Pattern to follow:** same as 2.1.
- **Acceptance criteria:** D3 `covers` cases (i)–(iii) and NOT-COVERED, using the D4 tree check. Fixtures:
  - review covers HEAD (base unmoved);
  - a plans-dir-only commit after the review is still covered;
  - a product commit after the review with an UNMOVED base → `COVERED: base unmoved` (DP-9 decided: no new refusal);
  - base merged with no race round at all → NOT-COVERED;
  - base merged with a clean race round, where the merge changes only the changelog → COVERED: race;
  - base merged where the merge also edits a non-changelog file → NOT-COVERED;
  - a race round that is `hit` → NOT-COVERED;
  - race anchors that do not match the pr-review round → NOT-COVERED;
  - a legacy round with no anchors → COVERED: legacy;
  - a chained race of two merges → COVERED: race.
- **Test approach:** new contract tests on fixture repos, asserting the `COVERED:`/`NOT-COVERED:` line and the exit code.
- **Test oracle:** `new contract tests`.

### 2.4: `base-race-check.sh lane-merge`

- **File scope:** `agent-agnostic/hooks/base-race-check.sh`, `tests/base-race-check-lane-merge.test.sh` (new).
- **Pattern to follow:** the D4 helper from 2.1/2.3. For exit-report claim parsing, follow the rules `verify-scope.sh --report` documents (`verify-scope.sh:22-30`: backticked paths, trailing annotations, `./` prefixes, absolute paths). It is re-implemented or shared inside `base-race-check.sh`, not by editing `verify-scope.sh`. The `UNCOMMITTED:` semantics match `verify-scope.sh:14-16`.
- **Acceptance criteria:** Implements D6 exactly. Fixture repos each have a parent branch, a base branch that moved, and a child worktree holding a real `git merge` of the base:
  - clean merge, changelog conflict resolved, resolution claimed → exit 0, `OK:`;
  - **failing:** the merge also edits a non-changelog file (neither side's blob) → exit 1, `FAIL: non-changelog path …`;
  - **failing:** a non-changelog incoming file reverted to the parent's version → exit 1;
  - **failing:** the changelog resolution is not claimed in the exit report → exit 1, `UNREPORTED changelog resolution`;
  - **failing:** the exit report claims a non-changelog path → exit 1;
  - **failing:** a dirty child → `UNCOMMITTED:`;
  - **failing: "base changelog taken verbatim drops the branch's entry".** The child resolves the changelog conflict by taking the base's changelog exactly, so the changelog blob at M equals Bm's and the step-4 claim rule sees no resolution. The check must exit 1 with `FAIL: branch changelog entry dropped <path>: <line>` for the branch's added entry.
  - **passing (step 5 positive control):** the same fixture, resolved by keeping both the base's and the branch's entries → exit 0, `OK:`, with no `dropped` line;
  - incoming files left exactly at the base's version are NOT required in the report (positive control for the K1 defect: the same fixture fed to `verify-scope.sh --report` prints `UNREPORTED:`, proving the replacement is needed).
- **Test approach:** new contract tests on fixture repos, asserting the `OK:`/`FAIL:` content and the exit code.
- **Test oracle:** `new contract tests`.

---

## Phase 3 — The new record kind in the plan lifecycle

### 3.1: Allow `race-review.md` in a plan dir

- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh` (the two allowlists at `:271` and `:713`, and the header comment at `:21-24`, which enumerates "the five known record kinds"), `tests/plan-lifecycle.test.sh` (add cases).
- **Pattern to follow:** the existing `case` allowlists. Add `race-review.md` alongside `pr-review.md`.
- **Acceptance criteria:**
  - `plan-lifecycle.sh check` passes a plan dir containing `race-review.md`.
  - `archive` of such a dir moves `plan.md` to `completed/` and removes `race-review.md` with the rest.
  - An unrelated unknown file is still refused.
  - The header comment at `plan-lifecycle.sh:21-24` names `race-review` and states that it is a **post-promotion** record. It is written only into an active plan dir, after the plan gate, so it is never a proposal sibling.
  - For that reason `KNOWN_KINDS` (`plan-lifecycle.sh:60`, used for proposal siblings at promote) is deliberately NOT extended. The header says so.
  - No other behavior changes.
- **Test approach:** extend the existing fixture suite with one `check` case and one `archive` case, plus the unchanged refusal case as a positive control.
- **Test oracle:** `existing suite` plus the added cases.

---

## Phase 4 — Skill and workflow wiring

### 4.1: New `review-race` skill

- **File scope:** `agent-agnostic/skills/review-race/SKILL.md` (new).
- **Pattern to follow:** `agent-agnostic/skills/review-pr/SKILL.md`: frontmatter (`domain: universal`, `context: fork`, `model: sonnet`, `model-fallback: [gemini-pro]`, `rules: [verify-dont-assume, tech-agnostic, artifact-locations, run-artifacts]`), with a description naming its pipeline ("Invoked by the dae orchestrator …"), and the When to use / Inputs / How it works / Hand-off / Notes sections.
- **Acceptance criteria:** The SKILL.md states all of the following.
  - **Inputs:** parent worktree, base ref (already fetched), `pr-review.md` path, `race-review.md` path.
  - **Step 1** runs `base-race-check.sh scan`. A non-zero exit goes straight to `record` with no model tier.
  - **Step 2 (R4, model tier),** only on `CLEAN`:
    - read the incoming diff `B0..Bn`, excluding changelog files, guided by the `SYMBOL-CANDIDATE` lines;
    - read the branch's changed code at HEAD;
    - for each incoming hunk, name every function, class, method, constant, type, signal, scene, or asset it defines or changes, and search the branch's changed code for a use, including by string path;
    - stop at the first use. Uncertainty is a hit.
  - **Step 3** calls `base-race-check.sh record` with the result, then `validate-report.sh --kind race`.
  - **Envelope:**
    - `status` is `success` for clean and `failed` for hit or ineligible;
    - `artifacts[]` is [race-review path];
    - `next` is `proceed` for clean and `needs-input` for hit or ineligible, meaning "run the full path";
    - the body includes the changelog paths the base-sync lane may touch.
  - Runs **solo at every rigor tier** (DP-8).
  - Read-only toward the product. It never merges, resolves, or pushes.
  - It never substitutes for `review-pr` outside the race window.
- **Test approach:** the prose itself goes to review-code. Its mechanical calls are covered by 2.x and 5.1.
- **Test oracle:** `existing suite`.

### 4.2: `review-pr` records its anchors

- **File scope:** `agent-agnostic/skills/review-pr/SKILL.md`.
- **Pattern to follow:** step 9's existing `report-verdict.sh` invocation (`review-pr/SKILL.md:41`).
- **Acceptance criteria:**
  - Step 9 always passes `--base-sha "$(git merge-base <base-ref> <head>)" --head-sha "$(git rev-parse <head>)"`, computed from the exact refs step 1 diffed, in both branch mode and PR mode.
  - A one-line note says these anchors are what `review-race` and the finalize coverage check read.
  - Nothing else in the gate changes.
- **Test approach:** prose. The writer is tested in 1.1.
- **Test oracle:** `existing suite`.

### 4.3: `push-pr` finalize coverage check

- **File scope:** `agent-agnostic/skills/push-pr/SKILL.md`.
- **Pattern to follow:** the `<!-- pr-gate-check -->` marker-plus-block shape (`push-pr/SKILL.md:56-61`).
- **Acceptance criteria:**
  - A new step **1c** after 1a and before 1b, carrying the marker `<!-- review-coverage-check -->` and a fenced `sh` block whose only command is:

    ```sh
    base-race-check.sh covers "$WORKTREE" --base "origin/$BASE" --pr-review "$PR_REVIEW" --race-review "$(dirname "$PR_REVIEW")/race-review.md"
    ```

    The block has `# exit 0` / `# exit non-0` comments matching the existing block's style. Per DP-9 (decided), it refuses only when the base moved since the passing round. On refusal, report that the base moved since the passing PR-gate round and no clean race round bridges it: the orchestrator runs `review-race`, or the full path.
  - 1a's refusal text names the race path as the first option when a passing gate exists.
  - Step 2's straggler list includes `race-review.md`, and step 5's PR body points at it when it exists.
  - The `pr-gate-check` and `plan-archive` blocks are byte-stable.
- **Test approach:** extraction test in 5.1. The existing `push-pr-gate-refusal` and `push-pr-plan-archive` suites must stay green.
- **Test oracle:** `existing suite`, plus 5.1's new contract test.

### 4.4: dae router and build-dispatch race path

- **File scope:** `agent-agnostic/skills/dae/SKILL.md` (the Base sync bullet, the PR gate bullet, and the Seam loading `ship: publish` row), `agent-agnostic/skills/dae/build-dispatch.md` (a new short section, "Base-sync lane — race variant").
- **Pattern to follow:** the existing bullets' voice and their "this is the ONE place this mechanism is described" ownership convention (`dae/SKILL.md:145-149`).
- **Acceptance criteria:**
  - **Base sync bullet:** also records `origin/<base>` at the check via `progress-log.sh --set <run-dir> "Base sync" "checked origin/<base> @ <sha>"`. It states that the authoritative race anchor is the PR-gate round's `base:`/`head:`, not this line.
  - **PR gate bullet,** a new race-window paragraph, owned here:
    - The window opens at the round's `base:` anchor, which is the merge-base the review diffed. So a base that moved while the review was running is inside the window. Say this explicitly.
    - After a `ready`/`tentative` verdict and before finalize, `git fetch origin <base>`.
    - If `origin/<base>` is no longer an ancestor of the parent, or if finalize refused at 1a or 1c, invoke `review-race` before any base-sync lane.
    - On **clean**, dispatch the race variant of the base-sync lane, merge it back, run the full test suite in the parent (the build's integration-pass command), `push-pr --stage update`, then `push-pr --stage finalize`. There is no `review-code` and no new `review-pr` round.
    - On **hit or ineligible**, take today's full path unchanged.
    - If the base moves again before finalize, run `review-race` again. It stays anchored on the same full review.
    - The cap of 3 gate loops applies to `review-race` rounds too.
  - **Seam table:** `review-race` and `base-race-check.sh` are added to the `ship: publish` row.
  - **build-dispatch.md:** the race variant is the same base-sync builder lane, with its file scope narrowed to the changelog paths from the race round. Its exit report claims only the changelog resolutions.
  - **build-dispatch.md step 1** gains one sentence, appended after the existing text. For the race variant of the base-sync lane only, the lane is verified with `base-race-check.sh lane-merge <child-worktree> --parent <parent-branch> --base origin/<base> --report <run-dir>/reports/<lane-id>-exit.md` **instead of** `verify-scope.sh`. Its `FAIL:` lines stop the schedule exactly as `UNREPORTED:` does. The subcommand name and the flags `--parent`, `--base` and `--report` are fixed by D3. The prose must use exactly those names and must not rename or abbreviate them.
  - Every existing step-1 phrase that `tests/build-dispatch-verify-scope.test.sh` asserts must stay present and unchanged: "Verify the lane", the `verify-scope.sh <child-worktree> <parent-branch> --report …` invocation, and the `git diff --name-only` … never/forbidden sentence.
- **Test approach:** prose. Existing suites that read these files must stay green.
- **Test oracle:** `existing suite`.

### 4.5: `run-artifacts` rule and AGENTS.md indexes

- **File scope:** `agent-agnostic/rules/run-artifacts.md`, `agent-agnostic/AGENTS.md`, `AGENTS.md` (root index tree line).
- **Pattern to follow:** the record-kind list at `run-artifacts.md:15`, and the skill table rows at `agent-agnostic/AGENTS.md:24,89`.
- **Acceptance criteria:**
  - `run-artifacts.md` adds `race-review.md` to the record kinds, written by `base-race-check.sh record` and checked by `validate-report.sh --kind race`, with its `result:` vocabulary.
  - `agent-agnostic/AGENTS.md` adds `review-race` to the cold fork/gate row and a one-line skill-table entry.
  - The root `AGENTS.md` tree comment lists `review-race`.
- **Test approach:** prose.
- **Test oracle:** `existing suite`.

---

## Phase 5 — Integration

### 5.1: Cross-lane contract tests

- **File scope:** `tests/base-race-check-roundtrip.test.sh` (new), `tests/push-pr-coverage-check.test.sh` (new).
- **Pattern to follow:** `tests/push-pr-gate-refusal.test.sh`: marker extraction, `PATH` prefixed with `agent-agnostic/hooks`, mktemp fixtures, and the cleanup trap.
- **Acceptance criteria:**
  - **Round trip:** a pr-review fixture written with the real `report-verdict.sh --base-sha/--head-sha` feeds `base-race-check.sh record`. Every recorded round, whether clean, hit (R1, R4), or ineligible, passes `validate-report.sh --kind race`. A plan dir holding it passes `plan-lifecycle.sh check`.
  - **Coverage block:** extract the `<!-- review-coverage-check -->` block from `push-pr/SKILL.md` and run it against fixture repos that have a local bare `origin`.
    - It exits 0 for a base-unmoved HEAD, including one with a product commit after the gate (DP-9), and for a race-covered HEAD.
    - It exits non-0 for a base merged with no race round and for a hit race round. The extraction itself is checked non-empty first, as a positive control.
- **Test oracle:** `new contract tests`.

### 5.2: Full suite and scope verification

- **File scope:** none. Verification only.
- **Acceptance criteria:**
  - `for t in tests/*.test.sh; do bash "$t"; done` passes every suite, asserting on each suite's final PASS/FAIL tally, not only its exit code.
  - `bash -n` is clean on every touched script.
  - `verify-run-scope.sh <parent-worktree> main <run-dir>` reports no `UNCLAIMED:`.
  - `check-diff-hygiene.sh` is clean on the branch diff.
- **Test oracle:** `existing suite`.

---

## Lanes

Four lanes, with disjoint file scopes:

- **Lane 1:** `report-verdict.sh`, `validate-report.sh`, and two new tests.
- **Lane 2:** `base-race-check.sh` and four new tests. It hand-writes D1-format fixtures, so it has no edge to lane 1.
- **Lane 3:** `plan-lifecycle.sh` and its test.
- **Lane 4:** skill, rule, and index prose only. It references the scripts by the D1–D5 contract above, not by their code.

The two cross-lane tests, and the only cross-lane dependency (the writer–validator–lifecycle round trip), are hoisted into serialized Phase 5. No shared touchpoint (manifest, barrel, registry) exists: the new script is a helper, not a wired hook, so `agent-specific/claude/settings.json` and `tests/hook-registrations.test.sh` are untouched.

---

## Risks, open questions, decision points

### Decision points (human gate)

All decision points are now settled. The user approved the plan on 12-12-26. DP-9 and K1 take the user's explicit choices. Every other DP is **DECIDED: user, 12-12-26, as recommended**, meaning the option marked "Recommended" below. The alternatives are kept for the record. DP-11 records the approval-time amendment.

- **DP-1: new skill or a mode of `review-pr`? DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) New `review-race` skill. Recommended.**
    - The user asked for "a quick review skill".
    - `review-pr`'s identity is "review the ENTIRE branch diff" (`review-pr/SKILL.md:13`). A mode that deliberately does not review the diff would contradict it.
    - Its outcomes (clean/hit/ineligible) are not review verdicts, so forcing them into `report-verdict.sh`'s vocabulary would mislead the router.
    - A separate cold fork keeps the cheap path from impersonating the full gate.
    - It is not a new *type*, so the seam rule (`dae/SKILL.md:117`) is satisfied by adding it to the `ship: publish` seam, which is exactly where the PR gate already lives.
  - **(B) `review-pr --mode race`.** One entry point, but it overloads the gate whose verdict authorizes finalize.
  - **(C) Script only, run by the orchestrator.** Cheapest, but it drops the R4 judgment and puts the orchestrator in a reviewing role ("gates judge … you do neither").
- **DP-2: record format. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) Separate `race-review.md`. Recommended.**
    - `pr-review.md`'s last round stays the full passing review, which is literally "the last passing review round still stands".
    - hit/ineligible rounds get recorded too.
    - It costs one validator kind and one lifecycle allowlist entry (3.1).
  - **(B) A round in `pr-review.md`** with `verdict: ready` and a `kind: race` key. Finalize's existing predicate passes unchanged, but a race round then reads as a full review to every existing consumer (`comment-pr`, `plan-lifecycle adopt`). Hit rounds also have no honest `next` code.
- **DP-3: how the "function we call but did not edit" rule is checked. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) Mechanical R1–R3 plus a model tier R4, which can only add hits. Recommended.** `record` makes it impossible to write `clean` over a mechanical hit. R3 already catches path, basename, and stem references (imports, scene and asset loads) mechanically.
  - **(B) A pure token heuristic in the script.** It intersects identifiers on incoming changed lines with the run's added lines. It is tech-agnostic only if it has no keyword stoplist, and without one every language keyword matches, so every run hits. A stoplist bakes in a stack.
  - **(C) Model only.** Cheaper to build, not mechanically testable.
  - Note: R4 is the one part of this feature whose behavior is not mechanically tested. Its asymmetry (it can only add hits) is.
- **DP-4: trigger strictness. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) Literal. Recommended, and planned.** The quick path requires at least one changelog both-sides path ("when the only conflict is in the change log").
  - **(B) Also allow a race with zero overlap** (a clean merge). It is strictly safer than (A), since the hit rules are the real safety, but it is wider than the ask.
- **DP-5: changelog definition. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) The basename `changelog[.ext]`, case-insensitive. Recommended.** It covers both observed forms.
  - **(B)** Also `CHANGES`, `HISTORY`, `NEWS`.
  - **(C)** A configurable `CLAUDE_CHANGELOG_PATHS` through `resolve-config.sh`. That needs an `artifact-locations` style doc entry and is more surface.
- **DP-6: rounds written before this change (no `base:`/`head:`) at finalize. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) Pass with `COVERED: legacy …`. Recommended.** Runs in flight at sync time would otherwise be blocked at finalize.
  - **(B) Refuse.** Strict, but it breaks every in-flight run once.
- **DP-7: who resolves the changelog collision. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) The existing base-sync builder lane, narrowed to the changelog paths. Recommended.** It keeps "never a merge by the orchestrator or by this fork" (`push-pr/SKILL.md:73`) and the exit-report ownership ledger.
  - **(B) The `review-race` fork resolves it.** Cheaper, but it breaks both invariants.
- **DP-8: rigor. DECIDED: user, 12-12-26, as recommended (A).**
  - **(A) `review-race` runs solo at every tier. Recommended.** The rules are stop-at-first-hit, and R1–R3 are deterministic.
  - **(B) Committee-wrap R4 at `pr:med|high`.** It adds cost to a path that exists to be cheap.
- **DP-9: scope of the new finalize refusal. DECIDED: user, 12-12-26, "Only when dev moved".** Step 1c and `covers` refuse only when the base moved since the passing round's `base:` anchor. A product commit after a passing gate with an unmoved base gets no new mechanical refusal, and today's prose rule (`dae/SKILL.md:149`) still governs it. The blanket alternative was rejected.
- **DP-10: post `race-review.md` rounds to the PR through `comment-pr`? DECIDED: user, 12-12-26, as recommended: not now** (out of scope). Step 5 links the file in the PR body.
- **DP-11: changelog-entry preservation at lane merge-back. DECIDED: user, 12-12-26, at plan approval.** `lane-merge` also proves that every changelog line the branch added in `X..P` survives in the merge result (D6 step 5). It does not rely on the "differs from both sides" claim rule alone, which cannot see a resolution that takes the base's changelog verbatim. Subphase 2.4 carries the failing fixture for that case and its passing pair.

### Risks and assumptions

- **K1: race-lane verification. DECIDED: user, 12-12-26, "Check the merge" (route a).** `verify-scope.sh` diffs `parent...HEAD` on a child (`verify-scope.sh:143`), so a base-sync child's merge brings every incoming base file into that diff. A changelog-narrowed exit report would therefore fail with `UNREPORTED:` under `build-dispatch.md:15`. The race variant instead verifies with `base-race-check.sh lane-merge` (D6, subphase 2.4, wired in 4.4). How today's ordinary base-sync lane clears `verify-scope.sh` remains unverified and out of scope. The rejected alternative (b) was claiming incoming files as a folder or "merged from base" claim.
- **K2.** R2 and R3 are conservative by design. In this repo almost every incoming change hits, because of `SKILL.md` stems and root files. The clean path pays off mainly in repos with distinctive file names, such as the game monorepo where the issue arose. This is intended: "If even one item is found, it stops and runs a full review."
- **K3.** No trial merge is possible on git 2.34. D4's per-path blob comparison replaces it. Assumption to challenge: for non-changelog paths, R1 guarantees that the two sides are disjoint, so the expected merge result per path is unambiguous.
- **K4.** ugrep and mawk quirks. Patterns must avoid a leading `--` and `^- `, or use `-e`. Tests assert on content.
- **K5.** `review-pr` in PR mode must compute the merge-base from the refs it actually diffed. If it reviewed `gh pr diff` against a stale local base, the anchor is still what was judged. That is correct, but the chain then starts from an older B0, which only widens the scanned window.

---

## Skill mapping

| Part | Executed by |
|---|---|
| Phases 1–4 lanes | `builder` agents (one per lane), packets to `coder` and `contract-tester` |
| 5.1, 5.2 | the orchestrator's integration pass, with test authoring by a `builder` lane dispatched after the four lanes merge |
| Plan gate | `review-plan` (+ `validate-plan.sh`) |
| Code gate | `review-code` |
| Record: docs pages (`docs/pipeline.md`, `docs/conventions.md`) and the `docs/changelog` entry | `documenter` → `document-local` |
| Landing | `.claude/skills/push-main` (squash to `main`, push, `sync-install.sh`). This repo has no `push-pr` and no PR gate. |
