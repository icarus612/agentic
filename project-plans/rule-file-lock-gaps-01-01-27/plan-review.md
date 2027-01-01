# rule-file-lock-gaps-01-01-27.plan-review

## Round 1 — 01-01-27

```
verdict: rejected
next: plan-wrong
blocking: 2
non-blocking: 8
```

Reviewed by five separate reviewers at head be5579a, with origin/main at 94774e0. Points raised by fewer than three, and every dispute, were checked again against the code.

Scripts, run on the plan:

```
INFO: lane file-scope disjointness is not machine-checked — verify scopes in the detail blocks.
INFO: ask-vs-spec and spec-vs-plan faithfulness are not machine-checked — only spec.md's schema is; that judgement is the reviewer's.
OK: plan is structurally valid (3 subphases)
```

`plan-lifecycle.sh check`: `OK: plans dir layout is conformant`

### Four questions

- Do we understand the ask: yes — S1 to S3 are the three gaps in `asks/1.md`, and S4 is "im merging 39 first". The spec holds the same words. There is no questions file, so no read-back was confirmed.
- Is this what was asked for: yes — each gap gets a code change, and PR 39 comes in first.
- Is there drift: yes — two picks have no dated user answer: the user's own file is replaced and copied, not left in place; and a plain file or link where a folder goes counts as gap 3. Both are open questions below, not blocking findings.
- Is anything asked for missing: yes — gap 2 stays open for `settings.json` (first finding).

### Findings

- [blocking] Plan 2.2 leaves gap 2 open for `settings.json`. After an install that broke off, a hand edit of its safety parts (a deny or ask line, or a hook under an event agentic sets) is overwritten by the next install with no copy and no message. Three reviewers ran it on today's code, and it was confirmed again. Without the `unfinished` note the same edit is copied and told. Cause: `begin` skips `verify`, so `check_settings`, the only place that copies, does not run (`install-lock.py:617`, `:486-516`); then the merge replaces `deny`, `ask` and those hook events (`:186-197`). 2.2 leaves the file out because it "has its own merge", but that merge keeps no copy. S2 says "each agentic file". Fix: copy the file aside and name it when its safety parts are neither the recorded ones nor the new ones, and add a test. Two things to watch: `begin` always writes `unfinished` itself (`:619`), so a later step can't use that note to tell a broken-off install; and the first install can break off too, when there is no record.
- [blocking] Plan 2.2 does not say what happens to a single file that agentic drops and that is not in the record, and no acceptance line covers it. This is the next real install on this machine: no record, and the PR deletes `hooks/claude-install-drift.sh`. Two reviewers built the plan as written, and both got the same fault. `keep` carries the file to `<name>.sync-tmp.<n>` (`install-lock.py:345-350`), and `sync-install.sh:209` moves that back only if it is a folder. So there is no "kept a copy of", a stray file stays in `hooks/`, and the record lists it as the user's own for good. All existing tests passed with the stray file there. The post-landing list expects a copy of this very file. Fix: say that a single file or link is only ever copied to `changed/`, never carried. Add a case: a range install with no record drops a single file; the copy is kept and named, and no `*.sync-tmp.*` is left. The same rule covers a user's own file at a name agentic drops, and a file that only the broken-off install added.
- [non-blocking] A user's link to a folder at a single-file name, such as `hooks/x.sh`: `mv` follows the link, puts a stray file in the user's folder, and the install fails (`sync-install.sh:243`). It does so today too, but 2.2 promises that a link's target is not touched. `mv -T` fixes it, and also stops the stray file in a user's own folder at that name.
- [non-blocking] 2.2 should say that `keep` reads only regular files. Today it skips recorded paths without reading them (`install-lock.py:344`). The new check reads their content, and a named pipe there would hang the install. A link counts as changed, even if its target has the same text. The test for "already there" must also see a dangling link, and a link to a folder must not be walked.
- [non-blocking] 2.1: call the helper inside the `try` for each file (`install-lock.py:438-442`) and let it raise `Refused` or `OSError`. Otherwise one unreadable link stops the whole check.
- [non-blocking] 2.2's line "An install that changes files nobody edited says nothing and copies nothing" is false when there is no record, as the plan says itself under "Choices made here". Add "with a record".
- [non-blocking] 1.1 leaves `docs/README.md` out of the files that merge by themselves and need both sides checked. Both sides changed it. Record uses the same list.
- [non-blocking] 1.1 and `build-dispatch.md:36,40` differ. The skill sends the documenter to fix wrong counts right after merge-back, before the integration gates; the plan does it at Record. The skill also wants every incoming file in the lane's exit report, while 1.1 names only `docs/changelog`. Follow the skill, or say why not.
- [non-blocking] The guard-hook warning lists both steps that edit hooks by hand, 2.1 and 2.2. 1.1 also brings PR 39's one `permissions.allow` line into `settings.json` through the merge. Naming it is optional.
- [non-blocking] A cut that loses no case: the `cmp` check before Python starts, with its named-pipe warning. `keep` already does nothing when the content is the same. The cost is one Python start per single file, about 70 on a full install. All five reviewers named it; keep it if speed matters. No other cut was found.

### Verified

- Gap 1: the design closes it. Link text and target are read from the recorded commit only, never from the working folder or outside the repo. No case was found where a good file is put back wrongly.
- Gaps 2 and 3, apart from the two blocking findings: closed. A file the next range install does not touch is still copied by `finish`.
- The line references and the statements under "Why it happens today" are true. The only link in the source folders is the hooks README.
- Session start and turn end: no new way to block them. The check still always exits 0.
- First install from 94774e0: today's code ends clean. The five expected names are right once the second finding is fixed.
- Base sync: one conflict, `docs/changelog`; eight files changed on both sides; the allow line, the 18 deny entries and both `install-lock.py check` entries are right after a trial merge; `unfinished-items.md` equals main's once the planning files are committed; 115 test files. A builder may write a docs file only while it is in conflict, and nothing in the plans folder.
- Lanes: 9, then 10, in order. No steps run side by side on the same file.
- Size: one prototype of 2.1 and 2.2 came to about 34 net lines. The two blocking fixes add a few, so the aim of 40 is tight.

### Open questions

- When agentic ships a file with the same name as one of yours: should agentic's file take the name and yours be kept as a copy (the plan, and what folders do today), or should yours stay in place and agentic's not be installed?
- Should the same hold for a plain file or link of yours where a whole skill or agent folder goes? The question you answered named only single files. Recommended: yes, it only adds a copy.

## Round 2 — 01-01-27

```
verdict: rejected
next: plan-wrong
blocking: 1
non-blocking: 4
```

Five new reviewers, at head be5579a with origin/main at 94774e0. Points raised by fewer than three, and every dispute, were checked again by reading the code.

Scripts: `validate-plan.sh`: "OK: plan is structurally valid (3 subphases)", with the same two INFO lines as round 1. `plan-lifecycle.sh check`: "OK: plans dir layout is conformant".

Round 1's second blocker is closed. Its first is closed but for the one case below. The other round 1 points are taken in.

### Four questions

- Do we understand the ask: yes — S1 to S3 are the three gaps in `asks/1.md`, and S4 is "im merging 39 first".
- Is this what was asked for: yes — 2.1 proves S1, 2.2 proves S2 and S3, 1.1 proves S4.
- Is there drift: no — the only two picks (agentic's file takes the name and the user's is kept as a copy; the same where a folder goes) are shown to the user at the approval. That answer has to be added to the spec with its date.
- Is anything asked for missing: no — each spec has a subphase. The finding below is a case inside S2.

### Findings

- [blocking] Plan 2.2, "Intact against the recorded source ...: no copy" still loses one hand edit of `settings.json`. Case: the broken-off install added a hook event, or a deny or ask list, that the recorded version does not set; the user then edits it. Merging the recorded source changes nothing there, because it has no such part (`install-lock.py:170`, `:186-197`), so the file counts as intact and no copy is made. The next install then replaces the edit, and `begin` has skipped `verify` (`:617`). One reviewer ran the test functions and got "intact vs recorded: True, install changes it: True"; a second found it by reading; a third ran the sister case, where the user adds a hook under an event that only the new version sets. Two others called the test right, but had tried only parts that both versions set. It breaks S2 and the line "a changed hook of an event agentic sets". Fix: the recorded source vouches only for the parts it sets. A part that only the staged file sets must be absent in the installed file or equal to the staged one; otherwise copy. Add that one case to the acceptance. An install that adds a new event, with nothing edited, must still copy nothing.
- [non-blocking] "A named pipe at an agentic name: the install ends with an error ... and leaves the pipe" needs a condition. With a record that lists the name and no break-off, `begin` moves the pipe aside, puts the file back, and the install succeeds (`install-lock.py:481-483`, `:617-618`). All five reviewers found it. Add "with no record, or after a break-off". The risk about a user's folder at a single-file name needs the same words.
- [non-blocking] Three acceptance lines are true only under a condition, and a test written from them as they stand can fail. "A file only the broken-off install added" is dropped only if the range holds its removal. A file that agentic drops from a skill or agent folder is gone only with a record; without one it is carried back, as today. A user's own file "with a record" must have been there at the first install, because a later one is already moved aside by `begin`. Nothing is lost in any of them.
- [non-blocking] The `settings.json` test also copies when an allow line of agentic's is missing, because the merge adds it back (`install-lock.py:190-191`). That is a copy too many, not a loss. Say so in "The design in short" and in the known-issues line.
- [non-blocking] `mv -T` also acts on the Antigravity target: a user's link to a folder at a single-file name there is now replaced with no copy, where today the install fails. Use it for the Claude target only, or write the exception down. It also needs GNU `mv`, which a Mac does not have by default.

### Verified

- `settings.json`, the other cases: a hand-added deny line, a removed ask line, a changed hook that both versions set, and both off switches are copied, with and without a record. A normal install with a record and no edit copies nothing. `--check` ends before any unit is installed, so it writes nothing.
- A dropped single file with no record: copied and named, no stray file, not in the new record. One reviewer ran it on a prototype; the others read it.
- Gap 3: a file, a link, a dangling link and a link to a folder are each kept as what they were.
- 1.1: one conflict; eight files changed on both sides; settings, `unfinished-items.md` and the 115 test files as stated; in line with `build-dispatch.md`.
- No promise of the archived plan is lost. Session start and turn end stay as safe as today.
- The warning names every step that edits hooks or permission settings. The post-landing names are right; the README's text does differ.
- Size: about 50 lines is sound. No cut was found that loses no case.

### Open questions

None.

## Round 3 — 01-01-27

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 6
```

Five new reviewers, at head be5579a with origin/main at 94774e0. All five said tentative. Points raised by fewer than three, and differing evidence, were checked again by reading the code.

Scripts: `validate-plan.sh`: "OK: plan is structurally valid (3 subphases)", with the same two INFO lines as before. `plan-lifecycle.sh check`: "OK: plans dir layout is conformant".

Round 2's blocker is closed. Its four remarks are taken in.

### Four questions

- Do we understand the ask: yes — S1 to S3 are the three gaps in `asks/1.md`, and S4 is "im merging 39 first".
- Is this what was asked for: yes — 2.1 proves S1, 2.2 proves S2 and S3, 1.1 proves S4.
- Is there drift: no — the only two picks (agentic's file takes the name and the user's is kept as a copy; the same where a folder goes) are shown to the user at the approval. That answer has to be added to the spec with its date.
- Is anything asked for missing: no — each spec has a subphase with a test that can fail.

### Findings

- [non-blocking] A normal install with a record can still replace the user's own hook without telling: one under an event, or an ask or deny list, that only the new version sets. The check judges against the recorded version, so it finds the file good (`install-lock.py:500-501`), and the merge then takes agentic's (`:186-197`). The content is not lost: the earlier file goes to `install-lock/own/settings-old/`, where it stays until five newer ones replace it (`:515-532`). It is not one of the three gaps, it is so today, and this PR adds no such event. All five reviewers found it. Add one line to the Record list for `known-issues.md`.
- [non-blocking] An edit of the safety parts made while an install is running, after `begin` and before `settings.json` is merged, is replaced with no copy. The time is a few seconds, and 2.2 makes it a little longer. All five found it. It is so today, and S2 is about edits between two installs, so this breaks no promise. Add one line to the Record list.
- [non-blocking] The named pipe line in 2.2 is not true for `hooks/README.md`: in a range install after a break-off or with no record, `diff -q` at `sync-install.sh:317` waits on the pipe forever. It is so today. Test for a regular file there, or leave the README out of the line.
- [non-blocking] Two lines need one more condition. A user's folder, or a named pipe, at a name that is new to the record also makes the install fail, with a record and no break-off. Only a name that is in the record is moved aside by `begin` (`install-lock.py:481-483`). Nothing is lost. It concerns the named pipe line and the first risk.
- [non-blocking] "A normal install with a record copies no `settings.json`, also when the user changed an 'always allow' line" should say "added a line of their own". If one of agentic's allow lines is removed, today's check puts it back and keeps a copy (`install-lock.py:189-191`, `:501-503`). A test written from the line as it stands can fail.
- [non-blocking] The cases for the `settings.json` copy are told in three ways. "Exactly the cases" in 2.2 leaves out a recorded commit that is not on main, agentic's recorded `settings.json` missing or unreadable, and a file that changes during the check. "The design in short" and the Record list also leave out the unreadable commit. The code copies in all of them, so only the text is short. Also, in the cases where the check ran partway, it may already have put other files back, each with a copy, before this copy fails. So the test for "no installed file has changed" should use a break-off or no record.

### Verified

- Every path on which `check_settings` ends early, is skipped or throws: the note stays unset and the file is copied, or the install stops. A missing file has nothing to copy. A linked file is read through, and its target is not touched.
- No normal install with a record copies `settings.json` for no reason.
- The copy comes before `unfinished` and before any unit is replaced. A copy that can't be made stops the install, and the installed files stay the same. `--check` writes nothing.
- The single-file and folder rules in 2.2 and `mv -T` for the Claude target are sound. No promise of the archived plan is lost.
- The code references, 1.1's facts, and the names in the post-landing list are right.
- No leftover of the older `settings.json` design was found in the plan, the acceptance lines, the spec or the Record list.

Not checked: the prototype's line count.

### Open questions

None.
