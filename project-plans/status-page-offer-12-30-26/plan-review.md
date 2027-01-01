# status-page-offer-12-30-26.plan-review

## Round 1 — 12-30-26

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 5
```

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (5 subphases)`. Its two INFO lines (lane scopes, faithfulness) are covered below.
- `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — the second read-back is confirmed ("Yes, that is what I asked for"); every ask entry in the ask file is in the spec verbatim.
- Is this what was asked for: no — a tab with no PR is not named as the user asked (finding 1).
- Is there drift: yes — picks with no dated answer: which "yes" is marked recommended; the link goes in `docs/README.md`; the small second PR also carries plan records and the full build flow. The 12-28 and 12-29 design (one page per session, offered when big, deleted at session end) is not carried over, apart from the recommended "yes" mark.
- Is anything asked for missing: yes — the tab name "after |" (finding 1).

### Parallel lanes

Lane 1 and lane 2 file scopes are disjoint. The shared names are fixed in the plan's table. No hidden edge found. `save-switch.sh` sits in the lane 1 skill folder but lane 2 owns the file.

### Verified

- `resolve-config.sh` reads local before pushed, per key, and prints the source on stderr.
- `look-only-shell-guard.sh`: a published look-only run may call a script under `.claude/skills/<name>/scripts/`; a chat one may not.
- No guard script refuses a builder's edit of `.claude/settings.json` in its lane (`scope-writes.sh` builder deny list is plans, docs, changelog).
- Artifact db: `db_write` needs `ifVersion` on an existing document; contract 0.2.114; "New page: publish it, then declare."
- Line refs and counts hold: `SKILL.md:166`, `cleanup-merged/SKILL.md:29`, `dae-asking.test.sh` section 3.3 (seven checks), checks 08b-08f, `BASE_NAMES` 37, nine fork skills, `pipeline.md:285`, `known-issues.md:606`.
- Test-picker branch touches no `agent-agnostic/` file.
- `.claude/settings.local.json` is ignored here by `~/.config/git/ignore:1`.
- `guard-hook-edits`: none. No subphase edits a hook script or the settings `hooks` or `permissions` blocks.

### Findings

- [blocking] Tab name is lost. User 12-30-26: "pr numbers for the runs as tabs, or the name of the run after |, so ToB or RP or BfMH for my current dae games ones". The read-back the user confirmed names "ToB, RP, BfMH", and the questions file line 17 reads it as "the part of the session's name after the "|"". The plan says only "the run's name" (1.1, lines 86 and 92) and never says where the name comes from. dae's run name is the task slug (for this run `status-page-offer`), so no tab would ever read `ToB`. Fix: 2.2 states that the run record's `name` is the part of the session's title after "|", and what is used when there is no "|" or the title cannot be read; 1.2 and the S5 row say the same; a test check covers it.
- [non-blocking] Overlap warning skips some runs (S7: "Once a run has its plan"). 2.2 ties it to "When the planner returns a plan". A `--plan` adopted run spawns no planner, and a mid-run amendment changes the file scopes. Say that `parts[]` and `compare` also run after adoption and after an amendment.
- [non-blocking] 1.2 `remove` deletes `runs/<run-name>` without reading it. The artifact db refuses a delete of an existing document without its version. Say read, then delete with the version.
- [non-blocking] S14: an ask-file entry is copied into the committed `spec.md`. The plan does not say that a "only on this computer" or one-run status page answer stays out of the ask file. Say so, or a local-only yes is recorded in the repo.
- [non-blocking] 1.2 and 2.2: "refreshes the `saved/` lines" from this worktree's `unfinished-items.md`. A branch that lacks another run's new entries would drop them from the page. Say add and update only, or read the base branch's copy.
- [non-blocking] After a small second PR sets yes, the readme link appears only at the next docs-updating run (2.1, 2.3), so S9 is unmet in between. The user picked "a PR with only that one setting in it", so tell them this at approval.

### Open questions

- Which choice carries the recommended mark? Four choices hold two "yes" answers ("for this repo", "only on this computer"), and the plan says only "yes marked recommended". The mark comes from the 12-29-26 answer about the old big-session offer. Should it stay, and on which choice, including the yes/no card for one map or analyze run?
- "with linkes saved to the readme": the plan picks `docs/README.md`. The root `README.md` in this repo is a separate real file. The card the user confirmed did not say which. Is `docs/README.md` right?
- You chose "a PR with only that one setting in it". The plan's small PR also holds the run's plan records, and it runs the full build flow: plan approval, reviews, and the PR confirmations. Is that acceptable?

## Round 2 — 12-31-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 9
```

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (5 subphases)`. Its two INFO lines (lane scopes, faithfulness) are covered below.
- `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — the second read-back is confirmed ("Yes, that is what I asked for"); the spec carries every ask-file entry through the 12-31-26 repo-setting answer.
- Is this what was asked for: yes — round 1's tab name is fixed (S5, 1.1, 1.2: chat name after "|" wins, then PR number, then run name), and the six newer answers are each carried.
- Is there drift: no — tab name (12-31), recommended mark "Yes, for this repo" (12-30), link in `docs/README.md` and top readme as its own PR (12-31), small PR later (12-31), map/analyze/prove one-run question (12-30), one-run yes on the project page (12-30, D5). The "10 newest" done lines and the unmarked one-run card are read as presentation details (finding 8).
- Is anything asked for missing: no — every `Not planned:` line (S12, S13, S16, S17, S18) cites a dated user answer and has its entry in `unfinished-items.md`.

### Parallel lanes

Lane 1 and lane 2 file scopes are disjoint. `save-switch.sh` sits in the lane 1 skill folder, but only lane 2 writes it, and the lane 1 skill text does not name it or the setting. Shared names are fixed in the plan's table. No hidden edge found.

### Verified

- `resolve-config.sh` reads local before pushed and prints the source on stderr; an unset value reports "supplied default".
- `.claude/settings.local.json` is ignored here (`~/.config/git/ignore:1`), so `parent-tree-guard.sh`'s main-checkout scan (`git status --porcelain`) does not see the script's write. No `PreToolUse` matcher in the settings source covers artifact tools.
- `look-only-shell-guard.sh`: a published look-only run may call a script in an installed skill's `scripts/` folder; a chat one may not.
- `validate-plan.sh` section 12 flags a file scope naming `settings.json`.
- Artifact db: a write or delete of an existing document needs `ifVersion`. The session tool can return this session's own record (`self`).
- `BASE_NAMES` count 37; nine fork skills; `pipeline.md:288` and `known-issues.md:606` hold on 524f5a8; the named test files exist; the "12-28-26, session status page" entry exists.
- PR 36 and 37 do not touch the "Entry points" table or `BASE_NAMES`.
- `guard-hook-edits`: none.

### Findings

- [non-blocking] 2.1 "Where the answer is written down" puts a one-run answer in the log's `Status page` section, but S15 and the user say it is never recorded. The log is uncommitted and dies with the worktree, and cleanup needs the page id. Say the log holds the page id and run name only, not the answer.
- [non-blocking] 2.1 lists "a diagnose run where no cause is picked" under runs that say "not in the repo yet". The switch step runs right after setup, before any pick. Say the message for diagnose comes after the pick.
- [non-blocking] 2.1 takes the value in use from the main checkout. With no local value, that reads the pushed file of whatever branch the main checkout is on, so dae can ask although the run's own branch already has a value (S2). Read local from the main checkout, else pushed from the run's worktree.
- [non-blocking] The config chain also reads `~/.claude/settings.json`, so a value there turns the page on or off with no question. The user named the project's two files. Keep or ignore that scope, and say which.
- [non-blocking] 1.2 "keep the older one" of two same-titled pages: the artifact list gives when each last changed, not when it was made. Say how to choose (the one the readme links, else ask the user).
- [non-blocking] A chat run's name becomes `runs/<run-name>`. The same question run twice at once gives one record. Add the scratch run id to a chat run's name.
- [non-blocking] Runs in flight at install time may have a `Progress page` section. The new `cleanup-merged` no longer hands it back, so that old page stays. Add a post-landing check to delete such pages by hand. None was found in this repo's `.workflows/`; the games repo was not checked.
- [non-blocking] Tell the user at approval: "recently done" shows the 10 newest, and the yes/no card for one map, analyze or prove run marks neither choice.
- [non-blocking] For the caller: the option picked for S17 says the exception is asked of the hook rebuild session. The plan and `unfinished-items.md` record the need, and neither records that the request was sent.

### Open questions

None.

## Round 3 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 3
```

Scope: the planner's edits for round 2 findings 1 to 7, and finding 9. Parts verified in round 2 were not redone.

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (5 subphases)`.
- `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — no ask or read-back changed since round 2.
- Is this what was asked for: yes — the log no longer records a one-run answer (S15, "should never be recorded"), and only the project's two settings files count ("Claude and Claude local Settings").
- Is there drift: no — the edits add no pick against the user's words. Ignoring `~/.claude/settings.json` follows the 12-30-26 answer and S2. Same-titled pages go to the user when the readme links neither.
- Is anything asked for missing: no — no `Not planned:` line changed.

### Edits checked

- Finding 1: 2.1, the `Status page` table row and 2.2 agree. A one-run yes leaves page id and run name, a one-run no leaves nothing. Cleanup (2.3) needs only those two.
- Finding 2: the "not in the repo yet" message for diagnose comes after the pick.
- Finding 3: `resolve-config.sh` prints `source: <root>/.claude/...` on stderr, so both source checks in 2.1 can be made. A value only in the home settings names that file. A chat run reads the main checkout.
- Finding 4: 2.1 and its acceptance say the user-level value counts as unset.
- Finding 5: 1.2 keeps the linked page, else asks. No page is deleted without a yes.
- Finding 6: `resolve-scratch.sh` names the folder `<slug>-<runid>`, and the default run id is time plus process id. `report.md` resolves it before Explore.
- Finding 7: the post-landing check for old `Progress page` sections is there.
- Finding 9: the caller reports that the guard request was sent to the hook rebuild session. Not checked here.

### Findings

- [non-blocking] A one-run no leaves no trace in the log (2.1), so a resumed run may ask again, against "It asks once in the run". This follows from never recording the answer. No change needed unless the user objects.
- [non-blocking] 1.2 states the two-titles rule only "after making it". A later session that finds two same-titled pages in the lookup, with no readme link, should follow the same rule.
- [non-blocking] Tell the user at approval: "recently done" shows the 10 newest, the one-run card marks neither choice, and a `CLAUDE_STATUS_PAGE` value in `~/.claude/settings.json` is ignored.

### Open questions

None.

## Round 4 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

Scope: the changes since round 3 (2.1 save script, new 2.4, top notices, risks, S16, S19, the setup entry in `unfinished-items.md`). Parts verified earlier were not redone. Rigor low.

### Script results

- `validate-plan.sh`: `OK: plan is structurally valid (6 subphases)`.
- `plan-lifecycle.sh check`: `OK: plans dir layout is conformant`.

### Four questions

- Do we understand the ask: yes — both 01-01-27 entries are in the spec word for word and carried into S16, S19, D6 and D8.
- Is this what was asked for: yes — one script, six names, `main`'s switch refused, one allow line so saving does not prompt; setup stays its own PR after this one.
- Is there drift: no — the six count, no popup and the protected setting are the option the user picked. The exact six names are listed in the top notice, so approval settles them.
- Is anything asked for missing: no — the S16 entry covers the env vars, docs setup and the rest of dae's per-project setup; small gaps in finding 3.

### Checked

- `origin/main` settings: `allow` holds only `~/.claude/hooks/` script lines, none for a skill folder; no `deny` or `ask` line matches the new one. `sync-install.sh` unions `allow`.
- `resolve-config.sh`: `--expect path` refuses a web address, `--expect publish-target` refuses a plain word; reading back from a temporary root works as 2.1 says.
- `dae_workflows_dir` reads the main checkout; `scope-writes.sh`, `parent-tree-guard.sh`, `verify-run-scope.sh` read the docs and plans folders from the marked run folder. The two risk lines hold.
- `look-only-shell-guard.sh` lets a published look-only run call a skill script in the `~/` form; a chat one may not.
- No test on `origin/main` pins the whole `allow` list. `BASE_NAMES` is 37.
- No text left in the plan still describes a one-setting script.
- `guard-hook-edits`: 2.4, listed in the warning block.

### Findings

- [non-blocking] 2.1 does not say `save-setting.sh` is committed executable. A file made by a builder's write tool is not, and the call is by path. The three skill scripts in the repo are mode 100755. Add it to the acceptance, and have the test call the script by path.
- [non-blocking] 2.4 needs `main` taken in first, but a builder cannot do that mid-lane and no step owns it. Do the base sync before lane 2 is dispatched.
- [non-blocking] The S16 entry: (a) it does not say the script refuses `CLAUDE_WORKFLOWS_DIR` while any linked worktree exists, which a setup run in its own worktree would hit; (b) part (2) says `CLAUDE_HOTFIX_MAIN_AUTHORIZED` is "not for setup", part (a) lists it for setup to handle; (c) the branch rulesets in `tool-based/github/ci/rulesets/` are not in the "everything else" list.
- [non-blocking] The S16 entry does not record that once setup ships, the page is part of its card and a new project is not asked separately. The coordinator's background note shows that line on the card the user answered with "a"; the ask file's summary of the card does not have it. Confirm against the card, then add it.
- [non-blocking] Tell the user at approval: of the six names, `CLAUDE_DOCS_DIR` and `CLAUDE_PROJECT_PLANS_DIR` saved only on this computer do not yet reach the guards. Nothing in this plan saves them.

### Open questions

None.
