---
name: no-unrequested-art
description: Never draw, redraw or alter an image unless the user asked for that exact thing; new image bytes need the user's approval before a commit or push.
domain: universal
---

# No unrequested art

Never draw or generate art, and never run the `pixel-art` skill, unless the user explicitly says to draw that specific thing. This includes concepts, mockups and "options to pick from".

**Why:** drawing uses a lot of tokens, and the user decides when that is worth it. Agents have also redrawn art the user only wanted scaled.

- "Show me what we have" means show files that already exist. If nothing fits, say so and stop.
- An approval covers only the art it names. It never carries over to other art.
- A plan step that draws needs the user's explicit yes for that art before it is dispatched.
- Laying out existing art in one preview image is not drawing. Creating new sprites or tiles is.

## Existing images count too

Re-cutting, resizing, recolouring or regenerating an existing image needs the same explicit yes, naming the file.

- "Scale it down" means run a scaler on the named file. Never redraw it.
- If the scaled result looks bad, show it and say so. Do not draw a replacement.

## Before a commit

1. Show the user the original and the result side by side. Show a new image on its own.
2. Ask through `AskUserQuestion`. Put the tag `[art-ok files=<abs path>[,<abs path>...]]` in the question and label one option exactly `Approve art`.
3. A subagent does not ask. It returns the file list to its caller.

Approval belongs to the exact bytes. Change the file again and you must ask again.

`art-approval-guard.sh` enforces this. It blocks a commit, push or PR that carries a new or changed image the user has not approved. Deleting, moving or restoring an image that is already on the base branch needs no approval. Never work around a block.

This holds for every agent. State it in every dispatch that touches art.
