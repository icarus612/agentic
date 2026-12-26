# pr-review

## Round 1 — 12-26-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 1
base: 134ff89e1fd8381670bc90aba1c0c96a00696a30
head: b43c38fdaff63252e8736a753e16db9c36a57b4c
```

### Findings
- [non-blocking] agent-agnostic/hooks/art-preview.py:319-322 embeds every sheet as base64 in one artifact page; a non-variant list of about 20,000 images (about 128 sheets) may be too big to publish. Not reproduced. The user chose "save 2 for later" (spec.md Ask of record, 12-26-26); it is saved in project-plans/proposals/unfinished-items.md and listed in docs/known-issues.md, so it is a disclosed limit, not a drop.

### Unfinished items
- project-plans/proposals/unfinished-items.md: the picture page may be too big for a non-variant list of about 20,000 images (saved on purpose)

### Open questions
- None.

### Evidence
- Severity profile: none supplied.
- Spec: S1-S15 all `met` in spec.md; each checked against the diff: list form, pin and gates in the recorder hook, list form, fallbacks and uncapped notes file in the guard hook, timeout 30 to 300 on the recorder entry in settings.json and tests/hook-registrations.test.sh (verified it is the recorder's entry), cap 66300 in tests/neutral-wording.test.sh, art-preview.py.
- verify-run-scope.sh: OK, all 22 changed files claimed by 7 exit reports or harness-owned.
- check-unfinished.sh: OK, 0 dropped, 0 saved, 0 declined.
- Tests (test-scope): cited the integration record at 25169143 (guard, scale, list approval, hook-registrations, neutral-wording), the art-preview record at 424230a and the spec-format record at 626115b. Since 424230a only docs, plan and record files changed. Re-ran affected-only: neutral-wording 69/0, hook-registrations 148/0, art-preview 139/0. The three guard-refused test files were not re-run: nothing they reach changed since 25169143.
- Docs claims checked against source: 300 s limit, 66300 cap, 160 images per sheet, first 20 failures named, notes file beside the list, newline / in-store / write-failure fallbacks.
- No attribution trailers in branch commits; list parsing in art-preview.py now splits on newline only, matching the recorder and guard.
