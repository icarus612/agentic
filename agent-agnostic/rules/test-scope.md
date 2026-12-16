---
name: test-scope
description: Run only the tests a change reaches; the full suite belongs to CI at the merge into main, never to a dae stage.
domain: universal
trigger: always_on
---

# Test scope

The full test suite belongs to CI at the user's merge into `main`. No dae stage runs it. Every stage below runs affected-only tests, or none.

## Stages bound by this rule

Builder packets and rework, the builder exit gate, the integration pass, review-code, review-pr, the base-sync lane and the run after it, and the race path.

## Affected-only

Run the tests a changed-file set reaches. Resolve the command in this order:

1. The stack rule's native affected-only command.
2. Else a project-provided selector, named in the project's own instruction file (AGENTS.md / CLAUDE.md), that maps changed files to test files or dirs.
3. Else ask the user once per run through the wizard.

Never fall back silently to the full suite. Run the full suite only if the user picks it as the answer.

## Changed-file set per stage

- Builder: the lane diff against the parent branch.
- Integration pass: `merge-base(base, parent)..parent`.
- Base sync and race path: the files the incoming base changed, plus the files the lane's conflict resolutions touched.
- Gates: the files changed since the commit a recorded green result names.

## Reuse

A gate picks the newest green record whose commit C is an ancestor of HEAD (normally the integration-pass record) and reads `git diff --name-only C..HEAD`. If the diff is empty, cite the record and run nothing. If not, run affected-only over exactly that diff.

## Record shapes

One line per run or skip, verbatim:

```
ran: <command> @ <commit sha> -> pass|fail
skipped: <suite or path> -> <reason>
```

Builders put these lines in the exit report `## Tests` section (checked by `validate-report.sh`). The orchestrator writes them to the progress log `Tests` section with `progress-log.sh --append`.

## Out of scope

Lint, format, and type checks are outside this rule.
