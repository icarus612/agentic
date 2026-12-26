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

1. Show the user a picture of the art before any approval question. Never ask them to judge art by path names.
   - Run `art-preview.py --list <list file>` on the list. Add `--variants <name>,<name>,...` when the images are colour variants.
   - Each base sprite shows once, plus one sprite in all its variants. A strip shows its top image (the first frame). No animation frames are needed.
   - It prints `chat` or `artifact`. On `chat` (1 or 2 pictures), show those pictures in the chat.
   - On `artifact` (3 or more), publish its page as a temporary private Claude artifact page and give the user the link. After the user answers, offer to remove the page. Remove it only on the user's yes.
   - With no artifact tool, show the first 2 pictures in the chat and say plainly that the rest could not be shown.
   - For a changed existing image, also show the original and the result side by side.
2. Ask through the question wizard. Put the tag `[art-ok manifest=<list path> sha256=<checksum>]` in the question and label one option exactly `Approve art`. The list holds one full path per line. The guard prints the exact question and the picture command. The tag `[art-ok files=<abs path>[,<abs path>...]]` is still accepted, and still needs a picture.
3. A subagent does not ask. It returns the file list to its caller.

The picture is a layout of existing files, not re-cutting.

Approval belongs to the exact bytes. Change the file again and you must ask again.

`art-approval-guard.sh` blocks a commit, push or PR that carries a new or changed image the user has not approved. Deleting, moving or restoring an image that is already on the base branch needs no approval. Never work around a block.

This holds for every agent. State it in every dispatch that touches art.
