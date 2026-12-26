# art-manifest-tag-12-24-26.plan-review

## Round 1 — 12-26-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 7
```

Structural: `validate-plan.sh` printed "OK: plan is structurally valid (10 subphases)". `plan-lifecycle.sh check` only takes a plan directory, so it was not run on a proposal file.

### Findings

- [non-blocking] Ask match: every user answer is covered (list file with one full path per line, pinned by checksum, no cap, guard always writes the list and prints the list question, picture from existing images, base sprites once plus one sprite in all colours, `files=` stays, sprite-names item stays out). No drift and nothing missing. Evidence: spec Ask of record vs S1-S13 and plan Goal & scope.
- [non-blocking] 2.2 fallback prints today's `files=` message when a path has a newline or the list cannot be written. That is a case where the guard prints a path-listing question, which S9 ("never prints") and the user's "always" say not to do. It is rare and still blocks. Suggest the fallback print no paths and say the list could not be written, or record it as a deliberate exception in Risks.
- [non-blocking] 2.2 says 09c "checks that the encoded path is in the list file". The list holds raw paths, one per line (the same plan text says so), so the file holds `a,b[1].png`, not the `%2C` form. The test should check the raw path in the list.
- [non-blocking] 6.2 lists `after: 1.1, 2.1, 4.1` but not 2.2. It times the guard's block and approves a list, so it should wait for 2.2. 6.1 and 6.2 both need the picture script to print the path of the picture it wrote, which 3.1 does not say; add it.
- [non-blocking] The warning block lists hook edits, but 7.1 also edits `agent-agnostic/hooks/README.md`, a file under a `hooks/` dir, which `plan-format` counts. Add 7.1 to the list. 7.1's scope also leaves out `agent-agnostic/AGENTS.md:190`, which describes the `files=` tag.
- [non-blocking] 5.1 replaces "original and the result side by side". For changed (not new) images the user then loses the original in the picture. Say whether the picture should keep the original for changed images, or that this is dropped on purpose.
- [non-blocking] Builder gotchas, not defects: the guard's Python sits inside a single-quoted Bash string, so new message text must hold no single quote. In `check_commit`, same-command files go through `judge` one at a time with a ready sha tuple (`:259-261`), so batching must keep that path working. `run()` has its own 90 second limit per git call (`art-approval-guard.sh:40`), enough for the measured 4.4 s.

### Verified facts

- Recorder: tag regex at line 11, one-tag rule `:58-60`, decode `:14-17`, gates `:47 :56 :64-79 :84`, store loop `:87-99`. All match.
- Guard: `blob_sha :102-105`, `file_oid :114-115`, `judge :190-203`, candidate loop `:259-261`, `check_tip :263-284`, `encode :695-698`, message `:731-749`, store-name pattern `:141`, `in_store :180-186`. All match. `IMAGE` also matches `.sprite.json` (`:18`), so those files are blocked too.
- Cache folder: `art-approval-lists` does not match the store-name pattern, and is not under the store. Safe as an assumption.
- Hook timeout 300: settings already holds 600 (`settings.json:341`) and 660 (`:254`), so a larger value is accepted. Assumption holds.
- Equal-width strips: in the requesting run's data, 600 animal strips with paired `.sprite.json` (in `source/`, strips in `spritesheets/`) all have width divisible by the frame count (sample 64x19, 4 frames, size 16). Holds. The plan's "32x32 rows" remark does not fit that sample (size 16), but it does not change the rule.
- `tests/hook-registrations.test.sh` table: recorder row is 30, guard rows 120 and 30. Matches. Pillow 10.3.0 imports here; `art-preview.py` is not yet installed, as expected.
- Lane scopes: lanes 1-5 touch disjoint files; 2.1 then 2.2 serial in one lane; 6.1 edits lane 2's test file after it; no hidden after-edge found beyond the 6.2 note above. 3.1 is not wired in settings, so no hook-registration test is needed.
- The plan draws nothing; the picture script only reads listed files.

### S14: buildable for either answer?

Yes. Lanes 1, 2, 4 do not depend on the form (the guard prints a fixed command name and flags). Lanes 3, 5 and 6.1 are held, and each form is a small change in them: HTML page (the plan's guess, standard library only), PNG file (needs Pillow, not pinned anywhere; the script must fail clearly when it is missing), or a private artifact (the script still writes a page; publishing is the agent's step, so 5.1 would say that). The user's words "screenshot or tmp artifact" fit all three.

### Open questions

- None that block a verdict. S14 is the user's pick at the gate.
