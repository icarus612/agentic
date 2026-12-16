---
name: ask-via-wizard
description: Any question to the user that needs an answer or a choice goes through the question wizard, never prose.
domain: universal
trigger: always_on
---

# Ask via wizard

Any question to the user that needs an answer or a choice goes through the question wizard (or the harness's equivalent structured-question tool where no wizard exists), never as prose. This covers offers ("want me to..."), clarifications, approvals, and option picks.

**Why:** a question buried in prose is easy to miss, cannot be answered with one selection, and leaves the run stalled on an ambiguous reply.

## What this means

- Put the question and its options in the structured tool, not in the message text.
- Never end a turn on prose that restates a question just asked as a wizard.
- Terse or "caveman" voice changes prose style, never the channel a question takes.

## What this does not cover

- Rhetorical questions inside an explanation.
- A subagent's report to its caller.

This holds for every agent, whether or not a dispatch repeats it.
