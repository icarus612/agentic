---
name: spec-format
description: "Format of a spec of record: verbatim Ask of record, testable Specs table, Rounds table."
domain: universal
trigger: always_on
---

# Spec format

A spec of record is one file, `spec.md`, holding up to three blocks in this order under `# Spec: <job>`; defined here once. A dae plan's spec sits beside its `plan.md`, per `plan-format`.

## Location

- `spec.md` lives in its job's own directory, beside the work it specifies. The carrier names that dir: a dae plan's dir per `plan-format`, or a skill's own output dir.
- It is tracked, never under a gitignored or cache path.
- It is written on a work branch. On a base-branch checkout `branch-squash-guard` denies the write, as it denies the work itself. Branch first; never route around the guard.

## Ask of record

- Opening marker: a markdown heading, level 3 through 6 (`### ` through `###### `), whose heading text contains the case-insensitive phrase "ask of record"; nothing else opens the block.
- Beneath it, one or more DATED entries holding the ask's VERBATIM text — never paraphrased, never summarized.
- Append-only: new asks are appended below existing entries; an earlier entry is never edited, reworded, or removed. Every ask, correction or answer is copied the moment it arrives.
- Where the file is committed, git history is the tamper record.

```markdown
### Ask of record

**09-01-26** — <verbatim original ask text, exactly as given>

**09-01-26 — appended, mid-build, <short label>** — <verbatim text of the follow-up ask>
```

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | <one testable requirement> | `open` |

- IDs are `S1`, `S2`, ...; one testable requirement per row, worded so a result can pass or fail.
- Status is exactly one of `open`, `met`, `dropped`, `OPEN, user to pick`.
- The status cell holds the status wrapped in one pair of backticks. Readers trim whitespace, strip one enclosing backtick pair, then compare exactly; writers always write the backticked form. A lone or mismatched backtick is invalid.
- `dropped` is terminal: the spec was declined, never silently; a Rounds row names the ID and the reason. `met` and `dropped` are the only statuses a finished job may carry.
- A changed ask edits the row; the old value stays visible in Rounds.
- Write status changes and Rounds rows with `mark-spec.sh` (`open|met|pick|dropped`; `pick` means `OPEN, user to pick`).
- If unsure how to read a spec, ask the user; do not guess.

## Rounds

| Date | Change | Result |
|------|--------|--------|

One row per round of work checked against the specs.
