# code-review

## Round 1 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 1
```

### Findings

- [non-blocking] `agent-agnostic/skills/review-pr/scripts/check-unfinished.sh:58` carries a stray `# shellcheck disable=SC2016` above a `sed` line that has no SC2016 trigger. It is a leftover comment, against minimal-code-comments. Remove it.

Verified (from the diff d35a8ab..HEAD and the files):
- 10 files changed. The only `hooks/` change is `plan-lifecycle.sh`: one added line, `unfinished-items.md) continue ;;` in `check_proposals_contents`, before the `*.md` and `*)` cases, so every other name is still handled as before (S9, 1.2). No settings or hooks.json file is in the diff.
- `check-unfinished.sh` is executable and read-only. It matches the 1.1 behavior: dropped rows with or without backticks, `Saved from: <id> <ID>` with a non-alphanumeric boundary (S1 does not match S10, other plan ids do not match), `declined: "<words>"` checked against the Ask of record with spaces and line breaks collapsed, no spec.md gives INFO and exit 0, a missing folder or a spec with no rows gives FAIL and exit 1.
- `review-pr/SKILL.md` extends step 3 with the script, the extra checks, `### Unfinished items`, the standalone case, and HEAD for the list check. No step is added or renumbered. `dae/SKILL.md` has the amendable-bullet sentences, the Ship pointer, and the new **Save unfinished items** bullet, which holds the whole flow. `planner.md` has the invariant (names and shapes, `merge=union`, `Saved from:`). `document-local` names `declined:` and `check-unfinished.sh`. `plan-format.md` gains one sentence. The rules total is 57,432 bytes, under the 66,000 limit.
- Test files: one is header-comment-light (case index comments only in `check-unfinished.test.sh`, short). Test results were taken from the progress log, as instructed. I did not re-run them.

### Open questions

- none
