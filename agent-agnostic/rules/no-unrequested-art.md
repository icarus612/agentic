---
name: no-unrequested-art
description: Never draw, redraw or alter an image unless the user asked for that exact thing; new image bytes need the user's approval before a commit or push.
domain: universal
trigger: always_on
---

# No unrequested art

Never draw or generate art, and never run the `pixel-art` skill, unless the user explicitly says to draw that specific thing. This includes concepts, mockups and "options to pick from".

**Why:** drawing uses a lot of tokens, and the user decides when that is worth it.

- "Show me what we have" means show files that already exist. If nothing fits, say so and stop.
- An approval covers only the art it names. It never carries over to other art.
- A plan step that draws needs the user's explicit yes for that art before it is dispatched.
- Laying out existing art in one preview image is not drawing. Creating new sprites or tiles is.

## Existing images count too

Re-cutting, resizing, recolouring or regenerating an existing image needs the same explicit yes, naming the file.

- "Scale it down" means run a scaler on the named file. Never redraw it.
- If the scaled result looks bad, show it and say so. Do not draw a replacement.

## Before a commit

1. Before any approval question, run `art-preview.py` on the list and show the user the picture. Never put image path names in front of them. Show the original and the result side by side for a changed image, and a new image on its own.
2. Ask through the question wizard with the list question the guard prints, `[art-ok manifest=<list path> sha256=<checksum>]`. Label one option exactly `Approve art`. The guard's message and the script's `--help` say how. The `files=` form still works and still needs a picture.
3. A subagent does not ask. It returns the file list to its caller.

Approval belongs to the exact bytes. Change the file again and you must ask again.

`art-approval-guard.sh` blocks a commit, push or PR that carries a new or changed image the user has not approved. Deleting, moving or restoring an image that is already on the base branch needs no approval. Never work around a block.

This holds for every agent. State it in every dispatch that touches art.
