# dae simplifier, piece 0: the planner asks

> [!WARNING]
> These subphases edit hook scripts. A broken lifecycle script can block every plan move; a broken report check can reject every review. Review them first.
> - 2.2: `agent-agnostic/hooks/plan-lifecycle.sh` (adds one record kind; no wiring change)
> - 4.3: `agent-agnostic/hooks/validate-report.sh` (a new `--kind plan-review` that requires the four answers; the default kind, which `adopt` uses, is unchanged; no wiring change)

## Phase syllabus
- [ ] Phase 1: Planner instructions
  - [x] 1.1: Ask over assume, one question shape, one questions file   (lane 1)
  - [x] 1.2: Ask at any step, and ask when stuck                         (lane 1, after: 1.1)
  - [x] 1.3: Read-back before the first draft                            (lane 1, after: 1.2)
  - [x] 1.4: Divide and conquer                                          (lane 1, after: 1.3)
- [ ] Phase 2: Questions file as a plan record
  - [x] 2.1: Name the questions file in the plan and run-artifact rules  (lane 2)
  - [x] 2.2: Teach plan-lifecycle.sh the questions kind                  (lane 2, after: 2.1)
- [ ] Phase 3: Orchestrator
  - [x] 3.1: One shared "ask the user" step                              (lane 3)
  - [x] 3.2: The round rule for all three reviews                         (lane 3, after: 3.1)
  - [x] 3.3: The progress page                                            (lane 3, after: 3.2)
  - [x] 3.4: Live plans always get the plan check                         (lane 5, after: 3.1)
  - [x] 3.5: Diagnose and sync reports get the plan check                 (lane 5, after: 3.4, 4.4)
- [ ] Phase 4: Plan check and cleanup
  - [x] 4.1: The four questions in the plan check                         (lane 4)
  - [x] 4.2: Cleanup hands back the progress page                         (lane 3, after: 3.3)
  - [x] 4.3: A plan-review kind in the report check                       (lane 4, after: 4.1)
  - [x] 4.4: The report input of the plan check                           (lane 5, after: 4.1)
  - [ ] 4.5: The saved-items check reads all of the user's recorded words (lane 7)

## Goal & scope

**Goal.** Make the planner ask instead of guess, make asking easy, and bring every question to the user in a wizard. Also: check every plan against the user's words before it reaches the user, bring stuck reviews to the user sooner, and keep one progress table the user can read on a phone. The user's words are in the sibling spec's Ask of record. The test rows are S29, S30, S32, S41, S50 to S62.

**This plan replaces the earlier drafts of this same file.** Those drafts were "plan A: guard rebuild", 4 drafts, all rejected at the plan gate, with blocking counts by round of 11, 7, 9, 10. Why it was replaced, in the user's words:
- 12-22-26: "if something is too large to plan in one go round then it should be broken down into pieces we can plan in phases ... asking more questions is definitely the bigger red flag of the two."
- 12-22-26, building "the planner asks its questions" first: "Yes, build it first (Recommended)".
- 12-23-26: "When you ask is less important as making asking easy and and making sure we ask over assume".
- 12-23-26, how the pieces land: "One small PR per piece (Recommended)".

This run is therefore piece 0 only. The user also dropped the sandbox (12-22-26: "Drop it entirely (Recommended)"). The rejected drafts are not carried over. Each later piece is planned fresh in its own run with the piece 0 planner. The rejected rounds stay readable in `dae-simplify-12-20-26.plan-review.md` and in git history.

**In.** Text changes only, except two small script changes (2.2 and 4.3), to:
- the planner (`agent-agnostic/agents/planner.md`);
- the plan and run-artifact rules;
- `plan-lifecycle.sh` and `validate-report.sh`;
- the dae orchestrator (`skills/dae/SKILL.md`, `build.md`, `live.md`, `diagnose.md`, `sync.md`);
- the plan check (`skills/review-plan/SKILL.md`);
- `cleanup-merged`.

Each subphase gets new contract tests in `tests/`.

**Out, and where it goes.** Each item is one line in `proposals/unfinished-items.md`. Later pieces are named, not numbered, because the user changed their order on 12-27-26 ("The closed shell next, then the one-file plan (Recommended)"). After this piece, in order:
- the closed-shell piece: the who-can-touch-what table, the file-tool guard and the closed shell (no raw command list; agents get Claude's built-in read and write plus prebuilt scripts that take parameters, Python by default, set per agent type), plus every bash script dropped or rewritten in Python;
- the one-file plan piece: the completed plan as one file;
- the state file piece: the state file and the two-screen run-type ask;
- the three-part PR review piece;
- the order, freeze and merge checks piece;
- the test rules piece: test rules and the coder test wrapper;
- then plans C, B and D, and the Antigravity conversion. The two art-approval items are saved; they are unchanged by this plan.

Other boundaries:
- No hook is added or rewired. No shell rule changes here.
- The always-on `ask-via-wizard` rule is unchanged: the "current guess" mark and the skipped re-ask live in dae and the planner only (user 12-24-26).
- **Two P1 items are taken into this piece:** "planner can narrow an ask through an assumption" and "planner picks never reach the user". The user chose 12-29-26: "Yes, prove it in this first PR (Recommended)". That replaces the 12-24-26 answer "Leave it saved (current guess)" for the first item. 1.1 and 4.1 close them (S61, S62). Neither has a line of its own in `unfinished-items.md`; the plan C line there notes that they moved to this piece. The other four P1 items each go into the later piece they touch (user 12-27-26: "Each inside the piece it touches (Recommended)").
- Analyze, map and prove reports do not get the four questions in this piece. The user chose 12-28-26: "Built into the auditor, so it checks those reports before they reach you (Recommended)", so it is part of plan C.
- **"Roughly proportional" is set aside, by choice.** The user's 12-22-26 words asked for questions "proportional to how little or much gets fixed between drafts". The plan uses a yes/no trigger instead: the blocking count did not go down. The user chose it 12-25-26: "The yes/no rule is enough (current guess)".
- **No home for the 12-21-26 loop-limit question.** The question "Should we increase the default plan loop mac and builder code write max?" gets no spec row, plan step or saved line. The user said 12-25-26: "It was a question, now answered; drop it (current guess)".
- **The session status page is not part of this piece.** It covers a whole session across runs; 3.3's progress page covers one run and is deleted after that run's merge. The user decided 12-29-26 (N4): "Only when a session gets big, with yes marked recommended (Recommended)". It is its own small PR after this one, saved in `unfinished-items.md`; nothing here builds it.
- **Committing `unfinished-items.md`.** `plan-lifecycle.sh promote --commit` commits only the moved plan files (`plan-lifecycle.sh:253-274` at 08cd789: it stages only the moved paths, then commits). The orchestrator therefore lists `proposals/unfinished-items.md` (and `proposals/.gitattributes`) in the first `push-pr --stage update` after promotion, before the base sync. This follows the existing rule at dae `SKILL.md:135`: "List every file the planner changed in the next `push-pr --stage update`".

Not planned: S1, S6, S7, S8, S9, S26, S40 — moved to the state file piece, its own later run. User 12-23-26: "One small PR per piece (Recommended)".
Not planned: S35 — moved to plan C, built together with the auditor (user 12-28-26: "Together with the auditor (Recommended)").
Not planned: S2, S3, S4, S5, S23, S24, S25, S28, S36, S38, S43, S45 — moved to the closed-shell piece (rules table, file-tool guard, closed shell), its own later run. User 12-23-26: "One small PR per piece (Recommended)".
Not planned: S22 — moved to the one-file plan piece. User 12-23-26: "One small PR per piece (Recommended)".
Not planned: S42 — moved to the three-part PR review piece. User 12-23-26: "One small PR per piece (Recommended)".
Not planned: S10, S34, S37, S46 — moved to the order, freeze and merge checks piece. User 12-23-26: "One small PR per piece (Recommended)".
Not planned: S47, S48 — moved to the test rules piece. User 12-23-26: "One small PR per piece (Recommended)".
Not planned: S44, S49 — the user dropped the sandbox, 12-22-26: "Drop it entirely (Recommended)".
Not planned: S11, S12, S13, S14, S15, S16, S17, S18, S19, S20, S21, S27, S31, S33, S39 — dropped in earlier rounds to plans B and C (user 12-21-26: "A, C, B, D (Recommended)") and the Antigravity conversion (user 12-21-26: "We can do an anti-gravity conversion after this ..."), already saved.

## Stack & MAJOR versions

- The repo has no package manifest or lockfile; the root holds `agent-agnostic/`, `agent-specific/`, `docs/`, `project-plans/`, `scripts/`, `tests/`, `tool-based/` (observed `ls`).
- Scripts and tests are Bash; installed GNU bash 5.1.16 (`bash --version`).
- Agent, skill and rule files are Markdown with YAML front matter (`agent-agnostic/agents/planner.md:1-5`).

## Conventions to enforce

- **Repo is the source.** Edit only this repo, never `~/.claude/`; install with `sync-install.sh` after the merge (`.claude/rules/source-push-sync.md`).
- **Minimal edits to skill text.** Change only what this piece needs. Never strip guidance that belongs to another piece.
- **Shared steps.** Every middle file references the shared step by name and never restates it (`skills/dae/SKILL.md:130`).
- **Universal text.** Text bound to no stack. A stack named in it is an example only (`rules/tech-agnostic.md`).
- **Comments.** As few code comments as possible (`rules/minimal-code-comments.md`).
- **Test file pattern.** Contract tests are Bash files in `tests/` that:
  - use the `ok`/`bad` counters;
  - open with a positive control, so a broken grep cannot pass;
  - assert on file content, never on exit status alone (pattern: `tests/ask-via-wizard-rule.test.sh:1-30`).
- **Tests run affected-only**, per `rules/test-scope.md`. No full suite.
- **No names change.** No type, alias or flag is renamed (S30). Async dispatch stays (S29).
- **Plain everyday words** in all new text. No time estimates anywhere.

## Phase 1: Planner instructions

All four subphases edit one file, `agent-agnostic/agents/planner.md` (41 lines, read in full), so they share lane 1 and run in order.

### 1.1: Ask over assume, one question shape, one questions file

- **File scope:** `agent-agnostic/agents/planner.md` (the gate-correction sentence at :13, the "Surface choices" bullet at :17, the `needs-input` sentence at :29, the Return section at :39-41); `tests/planner-asks.test.sh` (new).
- **Specs:** S50, S51, S52, S41, S61, S62
- **Pattern:** keep the existing invariant-bullet style of `planner.md:11-29`. Add one bullet; do not rewrite neighbours.
- **What changes:**
  - `:17` today says "mark every assumption you couldn't verify so the review gate can challenge it". It becomes: an unchecked fact or open choice that changes what gets built goes to the user as a question.
  - **Picks (S62).** A pick is a choice the user's words do not fix that changes what the user gets. One example is the saved P1 item, enemy step time changed from 0.1 s to 0.06 s inside a step. Another is "save on every click, or a Save button?". Choices about how the work is built, such as one file or two, stay with the planner. The user chose 12-29-26: "Only choices that change what I get (Recommended)". Each pick goes in the questions file as a question, with the pick shown as the current guess. A pick may stay in the plan only with the dated user answer that settles it.
  - **Left-out parts (S61).** Each `Not planned:` line goes to the user as a question, unless a dated user answer already settles it; then the line cites that answer and the user is not asked again. The user chose 12-29-26: "Yes, each left-out part is put to me as a question (Recommended)".
  - **Gate corrections (S61).** `:13` says "A gate correction amends the plan and gets no Ask of record entry". It becomes: a correction the user gives at the plan gate is appended verbatim to the Ask of record, dated, like any other answer. The user chose 12-29-26: "Save my corrections with my words, like any other answer (Recommended)".
  - `:29` widens `needs-input` from "out of planning's reach" to any such question.
  - The question shape:
    - plain words;
    - blocking or not;
    - 2 to 3 options, each saying what happens;
    - the planner's current guess shown as one option, marked "(current guess)". That mark is different from "(recommended)", and one option may carry both.
  - Questions live in `<plans-dir>/proposals/<plan-id>.questions.md` (after promotion, `questions.md` in the plan's dir). The Return section points to it.
  - When answers come back (as an ask-file path, per 3.1), the planner:
    - appends them verbatim to the spec's Ask of record, as `spec-format` already requires for every answer;
    - marks each question answered in the questions file, with the user's words.
- **Acceptance:**
  - `planner.md` no longer tells the planner to leave an unverified assumption for the gate.
  - `planner.md` says every pick (a choice that changes what the user gets) goes to the questions file as a question with the pick as the current guess, and stays in the plan only with a dated user answer; how-to-build choices are not picks.
  - `planner.md` says each `Not planned:` line is a question unless a dated answer settles it, and no longer says a gate correction gets no Ask of record entry.
  - It names the questions file path and the shape above, including both marks and that they differ.
  - The Return section names the questions file.
  - Every other invariant line from :11-29 is still present.
  - `planner.md` says returned answers are appended to the Ask of record and marked answered in the questions file.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/planner-asks.test.sh` greps `planner.md` for:
  - the questions-file path pattern;
  - the answers-appended-and-marked sentence;
  - the "(current guess)" and "(recommended)" marks;
  - the widened `needs-input` rule;
  - the pick rule and its bound (S62);
  - the left-out-parts rule, and the absence of "gets no Ask of record entry" (S61);
  - the absence of the old ":17" phrase.

  A positive control grep runs on a known line. The test fails today and passes after the edit.

  Also run the existing tests that read `planner.md` (affected-only): `tests/plan-format-rule.test.sh` and `tests/review-gates-spec.test.sh`. This holds for every Phase 1 subphase.

### 1.2: Ask at any step, and ask when stuck

- **File scope:** `agent-agnostic/agents/planner.md` (Revision loop, :37; one new line beside the 1.1 bullet); `tests/planner-asks.test.sh`.
- **Specs:** S53, S54
- **Pattern:** the Revision loop paragraph at `planner.md:37`. Keep its "rewrite fresh" sentence and add to it.
- **What changes:**
  - The planner may ask at any step but does not have to.
  - A blocking question is returned at once, with status `needs-input` and no draft.
  - Other questions are held to the end of the step that made them. Text only, with no timing mechanism (user 12-23-26: "When you ask is less important").
  - When the latest review round's count of blocking problems did not go down from the round before, the planner writes questions to the questions file and returns them before redrafting. Round 1 has nothing to compare with, so this can first happen after round 2.
  - The trigger is yes/no, not "roughly proportional"; the user chose that 12-25-26.
- **Acceptance:** `planner.md` states:
  - asking is allowed at every step and not required;
  - a blocking question returns at once with no draft;
  - "the count of blocking problems did not go down" triggers questions before a redraft, starting from round 2.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/planner-asks.test.sh` with greps for the three statements.

### 1.3: Read-back before the first draft

- **File scope:** `agent-agnostic/agents/planner.md`; `tests/planner-asks.test.sh`.
- **Specs:** S55
- **Pattern:** the read-back the user confirmed in `dae-simplify-12-20-26.questions.md` (`## Read-back`): one numbered line per thing the plan will deliver, each tied to the user's dated words.
- **What changes:**
  - Before the first draft, and whenever a new or changed ask arrives, the planner writes a `## Read-back` section in the questions file and returns with `needs-input`.
  - The planner drafts only after the user's confirmation comes back.
  - A read-back is confirmed when its section holds the line `Confirmed by the user <MM-DD-YY>: "<the user's words>"`, written by the planner when the answer comes back. With no such line it is unconfirmed, which is what 3.1 checks.
- **Acceptance:** `planner.md` requires the read-back:
  - at both moments (first draft; changed ask);
  - in the questions file;
  - one line per deliverable, each with the user's date;
  - with no draft before the confirmation;
  - marked confirmed only by the `Confirmed by the user` line.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/planner-asks.test.sh` with greps for "Read-back", the two moments, "before the first draft" and `Confirmed by the user`.

### 1.4: Divide and conquer

- **File scope:** `agent-agnostic/agents/planner.md` (the lanes bullet, :15); `tests/planner-asks.test.sh`.
- **Specs:** S58
- **Pattern:** the existing "Disjoint lanes" bullet at `planner.md:15`. Its separation rule stays word for word; the new text goes in front of it.
- **What changes:**
  - First break the whole ask into the smallest pieces possible.
  - Then join the pieces into lanes that do not block each other.
  - Detail every piece. A plan too big to settle in one review round is planned and approved in phases.

  This follows the user's 12-22-26 and 12-23-26 words and the answer "Detail everything; phases only when too big".
- **Acceptance:**
  - `planner.md` states the smallest-pieces-first order, that every piece is detailed, and the phases-only-when-too-big rule.
  - The disjoint-lanes and merge-on-overlap sentences of :15 are unchanged.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/planner-asks.test.sh`:
  - grep for the three statements;
  - a byte check that the old :15 sentence "when two lanes might overlap and the overlap can't be hoisted, MERGE them" is still present.

## Phase 2: Questions file as a plan record

### 2.1: Name the questions file in the plan and run-artifact rules

- **File scope:** `agent-agnostic/rules/plan-format.md` (the Proposal bullet that lists proposal siblings); `agent-agnostic/rules/run-artifacts.md` (the "Committed plan records" list); `tests/questions-record.test.sh` (new); `tests/neutral-wording.test.sh` (`ALWAYS_MAX` at :8 and the always-on total check at :210-214); `tests/agent-headers.test.sh` (`ALWAYS_MAX` at :8 and the always-on total check at :114-116).
- **Decided (Q15):** the user chose 12-27-26: "Shortest wording, raise the limit by just the overflow (current guess) (Recommended)". The new wording in both rules is as short as it can be.
- **Changed mid-build (supersedes Q15's limit raise):** the user chose 12-29-26: "Delete both now (Recommended)". Both checks on the total size of the always-on rules are deleted: the one in `tests/neutral-wording.test.sh` (which this subphase had raised to 66498) and the older one in `tests/agent-headers.test.sh` (`ALWAYS_MAX=66000`, already failing at the base). The user's replacement, a checksum lock, is saved for the closed-shell piece. The per-rule limit (`RULE_MAX`, 24,000 bytes per rule) is a different check and stays.
- **Specs:** S52
- **Pattern:** how the two rules list `story.md` and `plan-review.md` today, as siblings before approval and bare kind names after.
- **What changes:**
  - Both rules list `<plan-id>.questions.md` as a proposal sibling and `questions.md` in the plan's dir.
  - `questions.md` holds the planner's open and answered questions and its read-back.
  - At archive it is removed with the other records, since only `plan.md` and `spec.md` are archived.
- **Acceptance:**
  - Both rules name the file in both states, and the archive sentence still names only `plan.md` and `spec.md`.
  - Neither `tests/neutral-wording.test.sh` nor `tests/agent-headers.test.sh` holds `ALWAYS_MAX` or an always-on total check any more, and both test files still pass.
  - The per-rule `RULE_MAX` checks in both files are unchanged.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/questions-record.test.sh` greps both rules, with a positive control on `plan-review.md`. Also run the existing tests that read these rules: `tests/spec-format.test.sh`, `tests/plan-format-rule.test.sh`, `tests/review-gates-spec.test.sh`, `tests/neutral-wording.test.sh` and `tests/agent-headers.test.sh`. A grep over `tests/` proves `ALWAYS_MAX` is gone, with a positive control that the same grep finds `RULE_MAX`.

### 2.2: Teach plan-lifecycle.sh the questions kind

- **File scope:** `agent-agnostic/hooks/plan-lifecycle.sh`; `tests/plan-lifecycle.test.sh`. The script has five places to change:
  - `KNOWN_KINDS` at :120;
  - the archive allow-list at :371, which today refuses any other file with "unexpected entry ... refusing to remove";
  - the supersede sibling list at :484 (`spec plan-review story`);
  - the plan-dir allowed list at :856;
  - the header comment at :20-26, which says "The five known record kinds" at :22.
- **Specs:** S52
- **Pattern:** the existing kinds `story` and `plan-review`:
  - promote moves each known sibling to `<kind>.md` (:327-331);
  - check accepts it (:897-904);
  - the plan-dir list accepts it (:856).
- **Why it is needed (observed).** With `dae-simplify-12-20-26.questions.md` present, `plan-lifecycle.sh check --plans-dir project-plans` prints `FAIL: unrecognized filename in proposals/: dae-simplify-12-20-26.questions.md` and exits 1. With it absent, the same command printed `OK: plans dir layout is conformant`. Promote would leave the file behind (:335-344). Line numbers are main's at 08cd789.
- **Decided:** the user chose this way, 12-24-26: "Teach the plan tool the questions file (current guess) (Recommended)".
- **Acceptance:**
  - `check` passes with a `<plan-id>.questions.md` in `proposals/` and with `questions.md` in a plan dir.
  - `promote` moves it to `questions.md`.
  - `archive` accepts a plan dir holding `questions.md` and removes it with the other records.
  - `supersede` removes a `<plan-id>.questions.md` sibling.
  - The header names the kind and its count.
  - An unknown sibling is still refused.
  - Every existing test in `tests/plan-lifecycle.test.sh` still passes.
- **Test oracle:** new contract tests.
- **Test approach:** add fixture cases to `tests/plan-lifecycle.test.sh`:
  - check passes;
  - promote moves the file;
  - archive of a dir holding `questions.md` succeeds;
  - supersede removes the sibling;
  - an unknown sibling still fails (positive control).

  Also run the other existing tests that call `plan-lifecycle.sh` (affected-only): `tests/push-pr-plan-archive.test.sh`, `tests/review-gates-spec.test.sh`, `tests/base-race-check-roundtrip.test.sh`, `tests/builder-launch-guard.test.sh` and `tests/parent-tree-guard.test.sh`.

## Phase 3: Orchestrator

3.1 to 3.3 edit `agent-agnostic/skills/dae/SKILL.md` and its middle files and run in order in lane 3, with 4.2 after them. 3.4 and 3.5 are in lane 5 with 4.4. Q12 to Q14 are answered, so lane 5 no longer waits.

### 3.1: One shared "ask the user" step

- **File scope:**
  - `agent-agnostic/skills/dae/SKILL.md`: a new bullet under `## Shared stages`, beside **Open a proposal for human review** at :130.
  - `agent-agnostic/skills/dae/build.md:9`.
  - `agent-agnostic/skills/dae/live.md:20-28`, `:39`.
  - `agent-agnostic/skills/dae/diagnose.md:9`.
  - `agent-agnostic/skills/dae/sync.md:9`.
  - `tests/dae-asking.test.sh` (new).
- **Specs:** S41, S51, S55, S59, S29, S30
- **Pattern:** the one-place-described shared step at `SKILL.md:130` ("this is the ONE place this mechanism is described"), referenced by name from the middle files.
- **What changes:** a new shared step, **Ask the user the planner's questions**. Whenever the planner returns, and after every plan review round:
  - read the plan's questions file, plus the plan check's open questions (`review-plan/SKILL.md:35`);
  - when the questions file holds an unconfirmed `## Read-back`, first ask the user, through a wizard, whether it is what they asked (yes, or something is wrong or missing);
  - put every open question to the user as a wizard question before any redraft or gate. Show "(current guess)" and "(recommended)" as separate marks, as the planner wrote them;
  - copy each answer verbatim into the ask file the run already hands the planner, and send the file path to the planner. For build types that is the file `build.md:9` names; this step adds no new place for it. For diagnose and sync runs it is the ask-of-record path dae already passes to every planner type (`SKILL.md:128`: "The run's ask of record travels to the planner as a PATH"); `diagnose.md` and `sync.md` add one line naming it, and 3.5's "sync request's own ask file" is that file. For live runs it is `<run-dir>/asks/<n>.md` (`live.md:20-21`). Whether the orchestrator may write that live path is unconfirmed (`scope-writes.sh:292-316` does not list it); it is a post-landing check. The planner appends the answer to the spec's Ask of record and marks the question answered in its file;
  - never record an answer returned as "skipped" as skipped; ask it again in a fresh wizard;
  - copy a correction the user gives at a plan gate (`rework`) or at the sync confirm gate verbatim into the run's ask file, and send that file's path to the planner, the same path hand-off as any other answer;
  - ask a blocking question at once, even mid-step.

  `build.md:9` ("Collect its envelope") and the planner lines of `live.md`, `diagnose.md` and `sync.md` each add one reference to this step.
  - In `live.md`, every new ask also gets a read-back before the planner adds its phase. The user chose this 12-25-26: "Yes, every new ask (current guess)".
- **Acceptance:**
  - The step exists once in `SKILL.md`.
  - Each of the four middle files names it and does not restate it.
  - `live.md` says every new ask gets a read-back.
  - It covers the read-back confirmation, the questions file, the plan check's open questions, the two marks, verbatim answers, and the skipped re-ask.
  - It says a plan-gate (`rework`) or sync-confirm correction is copied verbatim into the ask file and its path sent to the planner.
  - No type name, alias or flag changes (S30). No dispatch text changes (S29).
  - `agent-agnostic/rules/ask-via-wizard.md` is unchanged (user 12-24-26: "dae and the planner only").
- **Test oracle:** new contract tests.
- **Test approach:** `tests/dae-asking.test.sh` checks:
  - `rules/ask-via-wizard.md` still has sha256 `61d8be316e42c2d3e232ac0ca8e45cfbd8984f234f103d5a231195033b0b861a` (its bytes at this plan);
  - the step heading appears exactly once in `SKILL.md`;
  - each middle file names it;
  - the read-back, "skipped" and both-marks sentences are present;
  - `skills/dae/workflows.yaml` still has sha256 `0a2a630f5627468b422efcf70f70b4d4ee8167144b65cbab9e53687a362d6341`;
  - a positive control on `Open a proposal for human review`.

  The two sha256 pins break on purpose when a later piece edits either file; that piece updates them.

  Also run every existing test that reads an edited file (found by searching `tests/` for the file's path). Today that is `tests/dae-spec-wiring.test.sh`, `tests/review-gates-spec.test.sh`, `tests/test-scope-wiring.test.sh`, `tests/report-middle-contract.test.sh`, `tests/dae-run-matrix.test.sh` and `tests/resolve-type.test.sh`. `resolve-type.test.sh` also covers S30's flags. This holds for every Phase 3 subphase and for 3.4 and 3.5.

### 3.2: The round rule for all three reviews

- **File scope:** `agent-agnostic/skills/dae/SKILL.md` (Gates, `**Cap:**` at :149; "The cap of 3 stays." at :137; "The cap of 3 gate loops applies to `review-race` rounds too." at :142; "an unrecorded divergence routes `plan-wrong`" at :148); `agent-agnostic/skills/dae/build.md:13` ("Respect the router's cap (3 loops → escalate)"); `tests/dae-asking.test.sh`.
- **Specs:** S57, S61
- **Pattern:** the existing `**Cap:**` bullet. Replace it in place; keep "with the loop history (readable from the report file's rounds)".
- **What changes:**
  - Plan, code and PR reviews come to the user after 3 rounds, or sooner when a round's count of blocking problems did not go down from the round before. Round 1 has nothing to compare with, so the earliest such stop is after round 2.
  - Any time a plan, a review or the planner's questions come to the user, the count starts again at 3. The no-progress comparison starts over too, so the first round after a visit has nothing to compare with. This reads the user's 12-22-26 "(they reset)" the same way as round 1.
  - `review-race` rounds follow the same rule, as they follow the cap today (:142).
  - The round count is kept in the progress log, as round counts already are (`SKILL.md:157`).
  - `:137`, `:142` and `build.md:13` point to the rule instead of saying "3".
- **Acceptance:**
  - The Gates bullet states: the three reviews, the two triggers, and the reset on any visit to the user.
  - `:148` says a divergence passes only with a dated user answer (S61), and "unrecorded divergence" is gone from `agent-agnostic/skills/`.
  - No other text still says "max 3 revision loops", "3 loops → escalate", "The cap of 3" or "cap of 3 gate loops". Every instance is enumerated by grep over `agent-agnostic/skills/`.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/dae-asking.test.sh`:
  - grep the new rule;
  - grep `:148` for the dated-user-answer wording, and grep `agent-agnostic/skills/` to prove "unrecorded divergence" is gone;
  - grep `agent-agnostic/skills/` to prove the old phrases are gone, with a positive control that the same grep finds a phrase known to exist.

### 3.3: The progress page

- **File scope:** `agent-agnostic/skills/dae/SKILL.md` (Invariants, beside **Maintain the progress log** at :157); `tests/dae-asking.test.sh`.
- **Specs:** S32
- **Pattern:** the **Maintain the progress log** invariant. Same moments ("at every state change"), same script for the fallback.
- **What changes:**
  - The orchestrator keeps one asked / done / open progress table for the run: one row per ask item, with what is done and what is open.
  - It is published as a Claude artifact page with the artifact tools, so the user can read it on a phone, and kept up to date at every state change.
  - Its slug goes in a `Progress page` section of the progress log through `progress-log.sh --set`. That script already accepts any section name (`agent-agnostic/hooks/progress-log.sh:24-29`).
  - When the artifact tools are not available, the table itself lives in a `Progress table` section of the progress log, through the same script.
  - Each report to the user points to the page.
  - The page is deleted after the PR merges (3.3 states it; 4.2 does the hand-back).
- **Acceptance:** the invariant names:
  - the artifact page and the fallback section;
  - `progress-log.sh` as the only writer of the fallback;
  - "every state change";
  - the pointer in each report;
  - deletion after the merge.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/dae-asking.test.sh` with greps for those names.

### 3.4: Live plans always get the plan check

- **File scope:** `agent-agnostic/skills/dae/live.md` (:31-34 "Invoke `review-plan` ONLY when `RIGOR_PLAN` is `med` or `high`", :41 "re-gate through `review-plan` only at plan rigor med+"); `tests/dae-plan-check.test.sh`.
- **Specs:** S56
- **User's choice:** Q12, 12-26-26: "Check it, show me the result, keep going (current guess)".
- **Pattern:** `build.md:13`, which always invokes `review-plan`. Rigor still decides only solo or committee (`review-plan/SKILL.md:38-40`).
- **What changes:**
  - `live.md` invokes `review-plan` on every phase at every rigor: solo at `low`, the committee at `med|high`.
  - Phase 1 then goes to the shared plan-gate step as today (`live.md:33-34`). For phases 2 and up (`live.md:39-41`), a passing verdict is shown to the user and the run goes on; no approve step is added. A blocking verdict stops the run and asks the user (user 12-29-26: "Stop and ask me (Recommended)").
- **Acceptance:**
  - No line of `live.md` makes `review-plan` conditional on rigor.
  - `live.md` says a blocking verdict on phases 2 and up stops and asks the user; only a pass keeps going.
  - `validate-plan.sh` is still always run.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/dae-plan-check.test.sh` (new in 3.4, extended in 3.5; lane 5 owns it so it never shares a test file with lane 3):
  - grep `live.md` to prove "ONLY when" and "only at plan rigor med+" are gone;
  - grep that `review-plan` is invoked at `low`;
  - grep that a blocking verdict in phases 2 and up stops and asks;
  - a positive control on `validate-plan.sh`.

### 3.5: Diagnose and sync reports get the plan check

- **File scope:** `agent-agnostic/skills/dae/diagnose.md` (stage 3, the pick-the-causes gate, :11); `agent-agnostic/skills/dae/sync.md` (stage 3, the confirm-the-diff gate, :11); `tests/dae-plan-check.test.sh`.
- **Specs:** S56
- **User's choices:** Q13 and Q14, 12-26-26 (the `report:` switch with the parts check; the sync request's words).
- **Pattern:** `build.md:13`, which invokes `review-plan` with the plan path before the human gate. Rigor decides solo or committee (`review-plan/SKILL.md:38-40`; `workflows.yaml:31` and `:35` give both rows plan rigor `low`).
- **What changes:**
  - Before its human gate, each file invokes `review-plan` with a `report:` input naming what it is checking. 4.4 says what the check does with it.
  - `diagnose.md` passes `report: diagnosis` with the ranked report `proposals/<plan-id>.md` and its sibling spec (`plan-diagnosis.md:3`). The record sits beside them as `<plan-id>.plan-review.md`.
  - `sync.md` passes `report: sync` with the reconciled plan dir's `sync-report.md` and the sync request's own ask file, which holds the words it is compared against (Q14, 12-26-26: "Your words in the sync request"). Its rounds are added to that dir's existing `plan-review.md`. The user chose this 12-25-26: "Added to the existing plan review record (current guess)".
  - When the sync run also wrote a reconciliation plan (`proposals/<plan-id>.md`, a phased plan, `plan-reconcile.md:3`), `sync.md` invokes `review-plan` on that plan as well, with no `report:` input and its own `<plan-id>.plan-review.md`.
  - The verdict is shown at the gate.
  - Then the shared "ask the user" step (3.1) runs.
  - The gate's own question (pick the causes; confirm the diff) is unchanged.
- **Acceptance:**
  - Both files invoke `review-plan` before the human gate, with the `report:` input and the paths above.
  - `sync.md` also covers the reconciliation plan case.
  - Both point to the shared "ask the user" step.
  - The pick and confirm wording is unchanged.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/dae-plan-check.test.sh`:
  - grep both files for `review-plan` before the gate heading text;
  - grep for `report: diagnosis`, `report: sync` and `sync-report.md`;
  - a byte check that the pick-the-causes sentence "the user picks which candidate(s) to pursue" is still present (positive control).

## Phase 4: Plan check and cleanup

### 4.1: The four questions in the plan check

- **File scope:** `agent-agnostic/skills/review-plan/SKILL.md` (step 2 at :28, step 7 at :33, step 10 at :36, the cap sentence at :53); `tests/review-plan-four-checks.test.sh` (new).
- **Specs:** S56, S57, S60, S61, S62
- **Pattern:** step 7 "Diff against the spec". Its two diffs stay; the four questions are added as a named block the verdict round must answer.
- **What changes:**
  - Step 7 opens with four named questions. Each is answered in a `### Four questions` section of the verdict round, one line per question, in exactly this form (the user kept these names 12-25-26: "Keep them (current guess)"):

    ```
    - Do we understand the ask: yes|no — <evidence>
    - Is this what was asked for: yes|no — <evidence>
    - Is there drift: yes|no — <evidence>
    - Is anything asked for missing: yes|no — <evidence>
    ```

    "Do we understand the ask" covers the spec's read-back being confirmed and the Specs matching the Ask of record. A wrong answer (no, no, yes, yes) is blocking `plan-wrong`, or an open question where unsure (step 9).
  - **Recorded departures no longer pass (S61).** Step 7(b) today ends: "A divergence is BLOCKING `plan-wrong` unless the plan records it as deliberate with reasoning". That sentence is how an assumption narrowed an ask in the saved P1 item: rp-labyrinth-12-17-26 A1, A3 and A12 gave placeholder stats for "same structure as bop". It becomes: a divergence from the user's words is blocking `plan-wrong` unless a dated user answer in the Ask of record accepts it. A departure the plan only records as deliberate, or an assumption, is blocking, or an open question when the reviewer is unsure. A recorded gate correction is a dated user answer; a bare approve is not, because it names no change. Each `Not planned:` line needs a dated user answer; where the user already answered, that answer counts and is cited, with no new question. A `Not planned:` line with no dated user answer is blocking `plan-wrong`, or an open question when the reviewer is unsure.
  - **Picks are checked (S62).** The "Is there drift" line must name each pick it found in the plan (a choice the user's words do not fix that changes what the user gets; how-to-build choices are not picks) with the dated user answer that settles it. A pick with no such answer makes the line `yes` and is blocking `plan-wrong`, or an open question.
  - Step 10 runs `validate-report.sh --kind plan-review <report>` (4.3) instead of the default kind.
  - **Step 2's layout check.** Step 2 runs `plan-lifecycle.sh check <plan-path>`, but `check` refuses a file path (`plan-lifecycle.sh:1005` at 08cd789, "must be a directory"). It becomes `plan-lifecycle.sh check` with no path for a plan under `proposals/`, and `plan-lifecycle.sh check <plan dir>` for a plan in its own dir. With no path the script scans all of `proposals/`, so the reviewer counts only `FAIL:` lines that name its own plan id; others are noted in the round as not this plan's.
  - The cap sentence at :53 points to the caller's round rule (dae `SKILL.md`, the Gates section) instead of `max_iterations`. That section exists today, so this pointer does not wait on 3.2.
- **Acceptance:**
  - Step 7 names the four questions in the user's words, with the exact line form above.
  - It says what a wrong answer does.
  - Step 10 names `--kind plan-review`.
  - Step 2 runs the layout check on a directory, never on a file path.
  - Step 7(b) no longer contains "unless the plan records it as deliberate with reasoning". It names a dated user answer as the only thing that accepts a divergence (S61).
  - The "Is there drift" rule names picks, bounded to what the user gets, and their answers (S62).
  - Step 7 says a bare approve is not an answer, a recorded gate correction is, and every `Not planned:` line needs a dated answer (S61).
  - :53 no longer says `max_iterations`.
  - Steps 7(a) and 7(b) are otherwise unchanged.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/review-plan-four-checks.test.sh` checks:
  - the four phrases and the `### Four questions` heading;
  - `--kind plan-review` in step 10;
  - that `plan-lifecycle.sh check <plan-path>` is gone;
  - that "unless the plan records it as deliberate with reasoning" is gone and the dated-user-answer sentence is present (fails today, so it would fail if the P1 problem were still in the text);
  - the pick sentence of the "Is there drift" rule;
  - that `max_iterations` is absent;
  - that the 7(a) "three buckets" text is still present (byte check as positive control).

  Also run every existing test that reads this file: `tests/review-gates-spec.test.sh`, `tests/validate-plan.test.sh`, `tests/spec-format.test.sh`, `tests/neutral-wording.test.sh` and `tests/agy-port.test.sh` (affected-only).

### 4.2: Cleanup hands back the progress page

- **File scope:** `agent-agnostic/skills/cleanup-merged/SKILL.md` (How it works, before step 4 at :33 and the ledger at step 8, :37); `tests/cleanup-merged-contract.test.sh`.
- **Specs:** S32
- **Lane:** lane 3, after 3.3, because 3.3 defines the section name `Progress page`. Putting it in lane 3 keeps lane 4 from waiting on lane 3.
- **Pattern:** how `cleanup-merged` hands a remote-branch delete back to its caller as `remote-delete-pending` (step 2, :29), because it never does that delete itself.
- **What changes:**
  - Before removing the worktree (step 4, which destroys the run dir), `cleanup-merged` reads the progress log's `Progress page` section.
  - Its ledger hands the page slug back as `progress-page-delete-pending` (name kept by the user 12-25-26).
  - The main session then deletes the page with the artifact tools, which ask the user to confirm the delete.
  - A run with only the fallback section needs nothing: the section dies with the run dir.
- **Acceptance:**
  - `cleanup-merged` reads the slug before step 4 and reports `progress-page-delete-pending` with it.
  - It never deletes the page itself.
  - The existing contract test still passes.
- **Test oracle:** new contract tests.
- **Test approach:** extend `tests/cleanup-merged-contract.test.sh` with greps for the read-before-step-4 order and the hand-back name, with a positive control on `remote-delete-pending`.

### 4.3: A plan-review kind in the report check

- **File scope:** `agent-agnostic/hooks/validate-report.sh` (the kind switch at :39-49, a new `plan-review)` case, the usage line at :42, the unknown-kind line at :169, and the header comment at :4-27); `tests/validate-report-four-questions.test.sh` (new).
- **Specs:** S60
- **Pattern:**
  - the existing `--kind exit` and `--kind race` cases (:5-7, :49);
  - rule 5 of the `review)` case (`validate-report.sh:23`: `next=needs-input` requires a non-empty `### Open questions` in the last round).
- **What changes:**
  - A new `--kind plan-review` runs every check of the default `review` kind. It then requires a `### Four questions` section in the last round, holding all four lines in the form 4.1 fixes, each answered `yes` or `no`.
  - A missing section or line, or another answer, is a `FAIL:` line and exit 1.
  - **The default `review` kind does not change.** That matters for `plan-lifecycle.sh adopt`: it qualifies a source plan by running the default kind on its review file (`plan-lifecycle.sh:525` at 08cd789) and refuses when none qualifies (:654-658). An older approved plan, whose review has no `### Four questions` section, therefore still adopts. The user chose this 12-25-26: "No, it was checked in its own run (current guess)". `comment-pr` and `push-pr`, which also call the default kind, are unchanged too.
  - The script can see only that an answer is there, not whether it is good. That limit was in the trade-off the user accepted (12-24-26).
- **Acceptance:**
  - `--kind plan-review` passes a round with the four lines, including a round for a diagnosis or sync report.
  - It fails a round missing any line, or answering "maybe", with a line naming the missing question.
  - The default kind still passes a plan review with no such section.
  - `plan-lifecycle.sh adopt` still adopts the `gated-src` fixture (`tests/plan-lifecycle.test.sh:300`, case at :749-760) unchanged.
  - Every existing `validate-report` test still passes.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/validate-report-four-questions.test.sh` builds fixture reports with `report-verdict.sh`, then covers:
  - pass with all four lines under `--kind plan-review`;
  - fail for each missing line;
  - fail on a bad answer;
  - a round written for a report (holding `skipped: validate-plan.sh -> report input (diagnosis)` and the four lines) passing `--kind plan-review`, and the same for `(sync)`;
  - the same file without the section passing under the default kind (positive control that the rule lives only in the new kind).

  Also run `tests/plan-lifecycle.test.sh` without editing it; it is lane 2's file and this subphase only runs it, to prove `adopt` is unchanged. Run as well the other existing tests that call `validate-report.sh` (affected-only): `tests/validate-report-exit.test.sh`, `tests/validate-report-race.test.sh`, `tests/neutral-wording.test.sh`, `tests/report-verdict-anchors.test.sh`, `tests/push-pr-gate-refusal.test.sh`, `tests/base-race-check-roundtrip.test.sh`, `tests/hook-registrations.test.sh`, `tests/lane-artifact-shell-guard.test.sh`, `tests/test-scope-wiring.test.sh` and `tests/agy-port.test.sh`.

### 4.4: The report input of the plan check

- **File scope:** `agent-agnostic/skills/review-plan/SKILL.md` (Inputs at :23, step 2 at :28, step 7 at :33); `tests/review-plan-report-input.test.sh` (new).
- **Specs:** S56, S61
- **User's choices:** Q13, 12-26-26: "Four checks plus 'has the parts this report needs' (current guess) (Recommended)". Q14: a sync report is compared against the user's words in the sync request.
- **Pattern:** the existing optional inputs of `review-plan` (:23). Without `report:`, every step is as 4.1 leaves it.
- **What changes:**
  - Inputs gain an optional `report: diagnosis|sync`.
  - When it is set, step 2 does not run `validate-plan.sh`, because a diagnosis report is "NOT a phased plan" (`plan-diagnosis.md:3`) and `sync-report.md` is a record (`plan-reconcile.md:3`). The round records `skipped: validate-plan.sh -> report input (<kind>)`.
  - Step 2 then checks that the report has the parts its module requires:
    - for a diagnosis, the ranked candidates with their evidence and cited spec IDs (`plan-diagnosis.md`, "## Rank and report", :16);
    - for a sync report, every item classified `done | partial | dropped | diverged`, or `unverified` with an open question, with evidence (`plan-reconcile.md:7-12`). Each `dropped` or `diverged` item also needs a dated user answer, or it is an open question for the user (S61; user 12-29-26: "Yes, each left-out part is put to me as a question (Recommended)").
  - Step 7(b) reads "each spec has a part of the report that answers it" instead of "a proving subphase".
  - For `report: sync`, "what was asked" is the user's words in the sync request's ask file, which the caller passes (3.5).
  - **Reports get a sharper focus** (user 12-24-26). With `report:`, the four questions look first at whether the report:
    - answers the point that was asked;
    - is laid out the way the user asked;
    - leaves out nothing the user asked for.

    Accuracy and detail do not make up for missing the point.
- **Acceptance:**
  - `review-plan/SKILL.md` states the `report:` input, the step 2 skip with its recorded line, the module-parts check (including `unverified`), the step 7(b) wording for reports, and the three-part report focus.
  - Without `report:`, the text 4.1 wrote is unchanged.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/review-plan-report-input.test.sh` checks:
  - `report: diagnosis|sync`, the `skipped: validate-plan.sh` line, `unverified`, "Rank and report", and the three focus parts;
  - a byte check that 4.1's four-question lines are still present (positive control).

  Also run the 4.1 list of existing tests.

### 4.5: The saved-items check reads all of the user's recorded words

- **File scope:** `agent-agnostic/skills/review-pr/scripts/check-unfinished.sh` (the Ask of record read at :45-55); `tests/check-unfinished.test.sh` (existing).
- **Specs:** S63
- **User's choice:** 12-29-26, found at the record step: "Fix the check in this PR (Recommended)".
- **Why:** the check stops reading the Ask of record at the first heading of level 3 or higher (:52). This run's spec copies the ask file verbatim, and that copy opens with its own title `# Ask: dae simplifier` (spec.md:7). So the check sees only spec.md:4-6, misses "Drop it entirely (Recommended)" at spec.md:103, and fails the declined rows S44 and S49.
- **Pattern:** the script's own `section()` helper, which already finds `## Specs` with `^## Specs([ \t]|$)`. `spec-format` fixes the block order as Ask of record, Specs, Rounds.
- **What changes:** the Ask of record text runs from its heading to the `## Specs` line. A heading inside a copied entry no longer ends it. Nothing else in the script changes.
- **Acceptance:**
  - A spec whose Ask of record holds a level-1 heading inside an entry, with a declined row quoting words below that heading, passes.
  - A decline quoting words that are not in the Ask of record still fails.
  - A quote that appears only in the Specs or Rounds tables does not count.
  - The cases the test file already covers are unchanged.
  - This run's own plan dir passes the check, with S44 and S49 reported `DECLINED`.
- **Test oracle:** new contract tests.
- **Test approach:** add the cases above as fixture specs to `tests/check-unfinished.test.sh` and run the whole file. Then run `check-unfinished.sh` on `project-plans/dae-simplify-12-20-26` with `docs/known-issues.md` as a live check, and record its output in the exit report. The script is a skill script, not a hook: no settings file wires it, and it is not under a `hooks/` dir.

## Risks, open questions, decision points

The user answered Q1 to Q6 on 12-24-26, Q7 to Q11 on 12-25-26, and Q12 to Q14 on 12-26-26. The answers are recorded in the questions file and in the spec's Ask of record, and this plan follows them:
- an adopted plan is not re-checked (Q9, built into 4.3);
- every new live ask gets a read-back (Q10, in 3.1);
- the three names stay (Q11);
- later live phases run the check and show its verdict, with no approve stop (Q12, in 3.4);
- reports get the four questions plus the parts check (Q13, in 4.4);
- a sync report is checked against the user's words in the sync request (Q14, in 3.5 and 4.4).

The user answered Q15 on 12-27-26: "Shortest wording, raise the limit by just the overflow (current guess) (Recommended)" (built into 2.1). No question in the questions file blocks piece 0.

**Base sync before build.** This worktree was cut before main moved three times: f42eff0 (PR #31, the image fix), 022cd2a (PR #32, the art guard fix) and 08cd789 (PR #33). The run's branch must take main in before any builder starts; that is the orchestrator's base sync, not a subphase. What that means for this plan, checked against 08cd789:
- `agent-agnostic/hooks/plan-lifecycle.sh` (2.2) gained one line at :65, so every cite past :64 moved down by one. The plan cites main's numbers: :120, :371, :484, :525, :654-658, :856, :897-904, :1005. The quoted text at each is unchanged.
- `tests/plan-lifecycle.test.sh` (2.2) gained cases at its end (after :1612); the cited `gated-src` fixture (:300) and adopt case (:749-760) did not move.
- `agent-agnostic/skills/dae/SKILL.md` (3.1 to 3.3) changed only its Ship bullet at :132. The cited :130, :137, :142, :149 and :157 still hold the quoted text.
- `tests/neutral-wording.test.sh` (2.1) still has `ALWAYS_MAX=66300`; the always-on total at 08cd789 is still 66,259 bytes.
- `docs/pipeline.md` gained three lines at :53, so the "3 loops" line the documenter must update is now :251.
- `agent-agnostic/skills/document-local/SKILL.md` changed at step 2; no subphase edits or cites it.
- `project-plans/proposals/unfinished-items.md` changed on both sides; it merges by union (`project-plans/proposals/.gitattributes`).

Open, not blocking piece 0: L12 and L15 (later pieces). N4 is answered (the session page is its own small PR later), so 3.3 stays per run.

Risks:
- **The two P1 closures are text rules plus greps.** The greps prove the old wording is gone and the new rule is written; they cannot prove that a reviewer or planner follows it. Two post-landing checks re-run the saved examples live.
- **This piece adds bash.** 2.2 and 4.3 edit two bash scripts, and every new test is a bash script. The user decided 12-28-26 that every bash script is dropped or rewritten in Python inside the closed-shell piece ("Yes, all inside the closed-shell piece"). These files join that piece's keep / drop / merge list; nothing here is rewritten now.
- **The artifact tools may not be in every main session.** The fallback section covers it. A post-landing check proves the page path once.
- **Planners spawned before the sync still follow the old text.** Expected: the change takes effect after `sync-install.sh`.
- **The report check sees only that an answer is there, not whether it is good.** Ask-over-assume itself stays text only.
- **The plan check now runs before the diagnose and sync gates.** Each such run gets one more review step.
- **After 4.3 is installed, an old plan review fails only the new kind.** `review-plan` runs `--kind plan-review` on the rounds it writes, so a run already in flight at install time writes the section in its next round. The default kind, used by `adopt`, `comment-pr` and `push-pr`, is unchanged, so older approved plans still adopt. Risk is low.
- **Unverified:** whether any dae hook refuses artifact tool calls from the main session. I found no matcher for them in the hooks I read, but I did not test it. It is a post-landing check.

## Skill mapping

- **planner:** this plan and its spec; the questions file; answers recorded on return.
- **review-plan** (committee at this run's rigor): the plan gate.
- **builder** per lane: lanes 1 to 5, after the base sync. `contract-tester` writes each `tests/*.test.sh`; `coder` edits the Markdown and the two scripts.
- **review-code**, then **documenter** (`document-local`): Record. Docs for the new rules go in the docs root (`docs/pipeline.md`, `docs/conventions.md`) and the changelog. The size-check removal needs a new changelog entry; no docs page describes the always-on total limit (the old changelog line at `docs/changelog:31` is history and stays). The `capped` at `agent-agnostic/AGENTS.md:232` and `:243` refers to review-gate loops, not size, and is covered by the 3.2 round rule. This includes `docs/architecture.md:147`, which still says "unrecorded divergence routes `plan-wrong`" and must state S61's rule, and `docs/pipeline.md:251`, which still says "All judgment gates are capped (3 loops, then escalate to the human)" and must state the new round rule (3.2). Builders write no docs, which is why 3.2's sweep covers `agent-agnostic/skills/` only.
- **push-pr**, **review-pr**, then **cleanup-merged**, then `sync-install.sh` from the main checkout.

## Post-landing checks

- After `sync-install.sh`, start a small dae build run. Check three things:
  - the planner writes `proposals/<plan-id>.questions.md` with a read-back before its first draft;
  - its questions reach the user as wizards with "(current guess)" shown apart from "(recommended)";
  - `plan-lifecycle.sh check` passes with that file present.

  A failure becomes a new ask.
- In that run, check that the progress page is published, updated at a state change, and deleted after the merge through `progress-page-delete-pending`. A failure becomes a known-issues entry.
- Start a live run at the lowest plan rigor, and check that `review-plan` runs and answers the four questions. A failure becomes a new ask.
- In a live run, check that the orchestrator can write `<run-dir>/asks/<n>.md`, the ask file 3.1 copies answers into. I did not confirm that `scope-writes.sh` allows it: its orchestrator allow-list at :292-316 names only gate reports, explore maps and committee files. A failure becomes a known-issues entry.
- Start a diagnose run, and check that the plan check runs on the report before the pick-the-causes gate. Check that its round has a `### Four questions` section that `validate-report.sh --kind plan-review` accepts. A failure becomes a new ask.
- In the first build run, check who writes the build run's ask file (`build.md:9`) and that the orchestrator's answer copy into it is not refused. A failure becomes a known-issues entry.
- In that run, check that no hook refuses the main session's artifact-tool calls that publish, update and delete the progress page (3.3, 4.2). A failure becomes a known-issues entry, and the run uses the progress-log fallback section.
- **P1 check, assumptions (S61).** Copy the saved example, a plan that gives placeholder stats for "same structure as bop" and records them as deliberate (rp-labyrinth-12-17-26 A1, A3, A12), into a scratch proposal. Run `review-plan` on it. It must come back blocking `plan-wrong` or with an open question, never passing. A pass becomes a new ask.
- **P1 check, picks (S62).** Run a small build ask whose plan needs one value the user did not give (for example a timing number). The value must reach the user as a question with the pick as the current guess, before approval. If it reaches the plan with no question, that becomes a new ask.
