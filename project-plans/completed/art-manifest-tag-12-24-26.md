# Art approval by list file with a picture, built for huge batches

**Type:** `feature` · **Planner module:** `plan-feature` · **Spec:** `spec.md` (beside this plan; holds the ask of record and S1-S15).

**Supersedes:** nothing.

> [!WARNING]
> **Guard-hook edits.** Seven subphases edit hook scripts, files under a `hooks/` dir, or the settings `hooks` block. They need the user's authorization at the plan gate:
>
> - **1.1** edits `agent-specific/claude/hooks/art-approval-record.sh` (`PostToolUse` on `AskUserQuestion`, main session only; it writes the approvals store).
> - **2.1** edits `agent-specific/claude/hooks/art-approval-guard.sh` (`PreToolUse` on `Bash` for every agent, and on `Write|Edit|MultiEdit|NotebookEdit`; fails closed).
> - **2.2** edits `agent-specific/claude/hooks/art-approval-guard.sh` (same hook; it always writes a list file outside the store and prints the list question).
> - **3.1** adds `agent-agnostic/hooks/art-preview.py`, a helper that is never wired as a hook. It is listed because it sits under `hooks/`.
> - **4.1** edits the `hooks` block of `agent-specific/claude/settings.json` (the recorder's `timeout`).
> - **6.4** edits `agent-specific/claude/hooks/art-approval-guard.sh` (same hook as 2.1 and 2.2; it writes a second file of replaced-image notes beside the list). It was added during the build after the user's answer "Yes, name all of them (Recommended)". The user's plan-gate "authorize" covered 1.1, 2.1, 2.2, 3.1 and 4.1, so 6.4 needs its own authorization before dispatch.
> - **7.1** edits `agent-agnostic/hooks/README.md`. It is docs only, listed because it sits under `hooks/`.
>
> A mistake in 2.1 or 2.2 can block every commit and push that carries an image, or, worse, let one through. A mistake in 1.1 can store an approval the user did not give. The existing suite (S10) and the end-to-end test (6.1) are the check on both.

**In plain words**

- Today an art approval question lists every image path in its text. A batch of 20,384 images needs about 3.4 MB of paths, so it cannot be asked, and the user says path names are "useless" for judging art.
- After this change the guard always writes the blocked images to a list file and prints one question that names that list, pinned by the list's checksum. One "Approve art" answer approves every image on the list. There is no size cap.
- Before asking, the agent runs a small prebuilt script that turns the list into a picture of the images, so the user looks at art, not paths.
  - For a list of colour variants, the picture shows each base sprite's top image once, plus one sprite in all its colours.
  - The top image of an animation strip is its first frame.
- Huge batches are a normal case at both ends.
  - The recorder gets a longer time limit.
  - The guard stops starting git once per image. Today a 100,000-image commit takes 167 seconds, past its 120 second limit.

## Phase syllabus

- [ ] Phase 1: Recorder list form
  - [x] 1.1: Recorder reads the pinned list tag                        (lane 1)
- [ ] Phase 2: Guard at scale
  - [x] 2.1: Guard reads all images in one git call                    (lane 2)
  - [x] 2.2: Guard always writes the list file and prints the list question (lane 2, after: 2.1)
- [ ] Phase 3: Picture of the images
  - [x] 3.1: Prebuilt script makes the picture from a list file        (lane 3)
- [ ] Phase 4: Time limits
  - [x] 4.1: Raise the recorder's hook time limit                      (lane 4)
- [ ] Phase 5: Rule text
  - [x] 5.1: Rule says every approval comes with a picture and the list question (lane 5)
- [ ] Phase 6: Integration
  - [x] 6.4: Guard saves every replaced-image note to a file           (lane 6, after: 2.2)
  - [x] 6.1: End-to-end: guard question, picture, recorder approval, guard pass (lane 6, after: 1.1, 2.2, 3.1, 6.4)
  - [x] 6.2: Scale check on 100,000 files                              (lane 6, after: 1.1, 2.1, 2.2, 4.1, 6.1)
  - [x] 6.3: Affected-only test run                                    (lane 6, after: 5.1, 6.1, 6.2)
- [ ] Phase 7: Record
  - [x] 7.1: Hooks README, pipeline page, conventions, known issues, changelog (after: 6.3)

## Goal & scope

**Goal.** A run can get one approval for a list of any number of images. The user sees a picture of the art, not path names. The recorder and the guard both hold up at tens of thousands of files and beyond (spec S1-S15). Every image that replaces a committed one is named, so the user can be shown old next to new for each (S15, 6.4).

**In scope.**
- The recorder accepts `[art-ok manifest=<abs path> sha256=<hex>]` (S1-S5) and still accepts `[art-ok files=...]` (S10). The user did not ask to remove the old form.
- Scale at both ends, in the user's words "considered in the check and design as a whole":
  - the recorder's time limit (S6);
  - the guard's per-file git calls (S7);
  - the guard's printed message (S8, S9).
- The guard always uses the list form, for any count (S9: "It should always just make a screenshot or tmp artifact of the images so i can see. Image parh names are useless af when trying to approve art").
  - **Known exception:** when a blocked path contains a newline, or the list file cannot be written, the guard falls back to today's `files=` question, which lists paths. It still blocks. This is rare and kept on purpose, because a newline cannot sit inside a one-path-per-line list (2.2).
- A prebuilt Python script that makes the picture (S13): pictures shown in the chat when 1 or 2 are enough, otherwise a temporary private artifact page (S14).
- The rule text (S11).
- Docs at Record.

**Taken over (S12).**
- The unfinished-items entry "12-23-26, art-approval-guard manifest form for bulk art commits" is on line 13 of `project-plans/proposals/unfinished-items.md` on the `feature/dae-simplify` branch. It is not committed there.
- This run delivers it. Its "Asked:" words are the first Ask of record entry in the spec.
- The entry said lines of `<sha256>  <repo-relative path>`. The user's 12-25-26 answer replaced that with one full path per line.
- That run's planner drops its line, and this run adds none.

**Overlap with the saved "sprite names only" item** (line 14 of the same file; kept for later by the user's 12-24-26 choice).
- What this run covers of it: guard-printed approval questions no longer list image paths, and every approval comes with a picture labelled by sprite name.
- What that item still holds afterwards:
  - The approval tag itself still carries one path, the list file's, in the question text.
  - Approval questions an agent writes outside the guard's message, in dae and pixel-art wording, are not changed here.
  - The item's rule-wide "only put the name of the Sprite", for dae and pixel-art, is not written into any rule here.
- That item stays saved and is not pulled into this run.

**Out of scope.**
- Removing the `files=` form.
- Drawing anything. The picture only lays out existing image files, which `agent-agnostic/rules/no-unrequested-art.md:17` already allows ("Laying out existing art in one preview image is not drawing"). No new art is drawn by anyone in this run.
- Changing the store format. It stays one `<sha256>.json` per approved file.
- The guard's other known gaps (`docs/known-issues.md:12-31`).

**Not planned:** none.

## Stack & MAJOR versions

- Bash hook scripts, each with an inline `python3` program using the standard library only. This is how both art hooks are written today (`art-approval-record.sh:8-104`, `art-approval-guard.sh:15-752`). No package manifest covers them.
- A Python helper beside the hooks has a precedent: `agent-agnostic/hooks/statusline.py`, tested by `tests/statusline.test.sh`.
- Image handling, checked on the planning machine:
  - `python3` imports Pillow 10.3.0 (`python3 -c "import PIL"`). It is not in the standard library, and no manifest in this repo pins it.
  - No contact-sheet or preview helper exists in `agent-agnostic/`, `tool-based/` or `agent-specific/claude/`. The search for `contact sheet`, `montage` and `preview` found only rule and guard text.
  - The `pixelart` tool (`pixelart --help`) has `render <file>`, which writes frame PNGs for one sprite into a folder, and `view [dir]`, which serves a pixel-art folder in a browser. Neither takes a list file, and `render` writes new files beside the art. So neither fits as-is.
  - ImageMagick (`magick`, `montage`, `convert`) is not installed.
- Requesting run's data, read on 12-26-26:
  - A strip is a `.png` of the animation frames side by side. The sample is 64x19 px and holds 4 frames.
  - Its paired `.sprite.json` has the same file stem, in another folder. Its top-level keys are `name`, `size`, `mode`, `max_colors`, `colors` and `frames`. The sample has 4 frames, each a grid of `rows`.
  - The plan review checked 600 animal strips with paired sprite files: every strip width divides evenly by its frame count.
  - Team colours are a `_<colour>` suffix on the stem; one base sprite has 16.
  - The humanoids list is 4,160 lines: 2,080 strips and 2,080 `.sprite.json` files, which is 130 base sprites times 16 colours.
- `git` plumbing already used by the guard: `cat-file`, `hash-object`, `diff --raw -z`, `ls-files -z`. The new calls are `git cat-file --batch` and `git hash-object --stdin-paths`. Both ran without error on the planning machine.
- Tests are plain `tests/*.test.sh` Bash files with no framework (`docs/architecture.md:188-191`). `tests/art-approval-guard.test.sh` runs through `tests/run-isolated.sh` (`docs/architecture.md:190-191`), and so do the new `tests/art-list-approval.test.sh` and `tests/art-approval-scale.test.sh`.

## Conventions to enforce

- Edit only this repo, never `~/.claude/` (`.claude/rules/source-push-sync.md`). `sync-install.sh` installs `agent-agnostic/hooks/<file>` to `~/.claude/hooks/<file>` (`sync-install.sh:14`, `:145`), so the new script installs with the next sync.
- The recorder always exits 0 and reports through `systemMessage`/`additionalContext` (`art-approval-record.sh:37-41`, `:105`).
- The guard fails closed. It blocks with exit 2 and a stderr message that names itself and says what to do (`art-approval-guard.sh:700-702`, `:726-730`, `:753-758`).
- No agent writes the approvals store or runs the recorder. The guard's store protection (`art-approval-guard.sh:141-186`, `:722-723`) must still hold.
  - The list file and the picture must be outside the store.
  - The picture script must not contain the store's name, because the guard refuses to run a script that names it (`art-approval-guard.sh:492-493`).
- Repetitive work is done by a prebuilt, parameterised script, Python by default (the user's standing direction for this repo, relayed by the orchestrator).
- Few code comments (`minimal-code-comments`).
- Builders run no tests. They list test files as `skipped:` and the orchestrator runs them (`test-scope`).
- If a guard or permission denies a builder's command, stop and report it. Never reword around it.
  - Test repos are built inside the test files, never by an agent's own git commands.
  - The guard is measured by feeding it payloads, as the existing test file does (`tests/art-approval-guard.test.sh:28-51`).
- No art is drawn, re-cut or saved into any repo. Test images are made inside test files as tiny generated bytes, the way `art()` does today (`tests/art-approval-guard.test.sh:78`).
- No attribution trailers of any kind in commits or PR text.
- This repo is public: no private project names, session names, home or temp paths in code, tests, fixtures or docs. The spec's Ask of record is the one verbatim exception.

## What the code does today

From `agent-specific/claude/hooks/` at `134ff89`:

- **Recorder tag.** It matches only `\[art-ok files=([^\]\n]+)\]` (`art-approval-record.sh:11`). A question must hold exactly one tag (`:58-60`). Paths are split on commas, and `%0A %2C %5D %25` are decoded (`:14-17`, `:60`).
- **Recorder gates.** The answer must equal `Approve art` (`:12`, `:56`). Subagent payloads are skipped (`:47`). The question must be in the transcript, asked without pre-filled answers (`:64-79`, `:84`).
- **Recorder store.**
  - For each path it requires an absolute existing file (`:88`).
  - It hashes the bytes on disk at answer time (`:92-93`).
  - It writes `~/.claude/art-approvals/<sha256>.json` through a temp file and rename (`:94-99`).
  - Problems are joined into one message with no length limit (`:102-103`).
- **Guard approval check.** The guard checks an approval by checksum only: `<sha>.json` exists and holds that sha (`art-approval-guard.sh:134-139`). It never reads the stored path, so approvals made from a list count with no guard change.
- **Guard per-file git calls.**
  - For each image not already known, `judge` (`:190-203`) calls `blob_sha` (`:102-105`). That starts one `git cat-file blob` per image and handles LFS pointers.
  - On commit, files picked up in the same command each start one `git hash-object` (`file_oid`, `:114-115`, called at `:259-261`).
  - Push and PR checks reach the same `judge` through `check_tip` (`:263-284`).
- **Guard message.**
  - When it blocks, the guard prints every blocked path and a ready `files=` question with all of them encoded (`:695-698`, `:731-749`).
  - Tests 01b and 09c check that printed question (`tests/art-approval-guard.test.sh:117`, `:180`).
- **Time limits.**
  - The guard is wired on `PreToolUse` `Bash` with `"timeout": 120` (`agent-specific/claude/settings.json:153-154`), through `guard-run.sh`.
  - A guard killed by its limit lets the command through, and `guard-audit.sh` reports it afterwards (`agent-agnostic/hooks/guard-run.sh:2`, `:61`).
  - The recorder is wired on `PostToolUse` `AskUserQuestion` with `"timeout": 30` (`settings.json:318-319`).
  - `tests/hook-registrations.test.sh:34` and `:57` assert these two values.

## Measurements

Taken on 12-25-26 on the planning machine (16 cores, warm disk cache), in scratch repos built for the purpose.
- Each repo held N new 4 KB `.png` files, staged on a feature branch over a one-commit `main` pushed to a local bare origin.
- 4 KB matches the requesting run's real files: one group folder holds 4,160 files in 17 MB, and one sample `.sprite.json` is 7,133 bytes.
- **Guard:** the real guard from this worktree, fed a `git commit -m x` `PreToolUse` payload with `HOME` set to a scratch dir. This is the same way `tests/art-approval-guard.test.sh:16-20` does it.
- **Recorder:** a copy of the recorder's hash-and-write loop (`art-approval-record.sh:87-99`), writing to a scratch folder. The real recorder was never run, and the real store was never written.

| What | 20,384 files | 100,000 files |
|---|---|---|
| Recorder loop, one file at a time | 2.3 s | 10.7 s |
| Recorder loop, 8 threads | 3.8 s (slower) | not run |
| Guard on `git commit`, as written today | 32.1 s, 3.5 MB message | 166.8 s, 17.6 MB message |
| One `git cat-file blob` per file (estimated from 2,000 calls) | 28.7 s | 132.7 s |
| One `git cat-file --batch` for all files, with sha256 of each | 0.9 s | 4.4 s |

What this shows:
- Running checks side by side does not help; threads were slower.
- The cost is starting git once per file. Batching removes it.
- The recorder is fine one file at a time and needs only a longer limit.
- A push was not timed. Committing unapproved images in a scratch repo is blocked by the live guard, and that block was not worked around. The push estimate comes from the code, which uses the same per-file call (`:282-284` → `:194`).
- The picture script was not measured; it does not exist yet. 3.1 sets its limit.

## Phase 1: Recorder list form

**1.1: Recorder reads the pinned list tag**
- **File scope:** `agent-specific/claude/hooks/art-approval-record.sh`; `tests/art-list-approval.test.sh` (new).
- **Specs:** S1, S2, S3, S4, S5, S6, S10
- **Test file name:** set during the build by the user's 12-26-26 answer, "Give the new test file a different name (Recommended)". A file named after the recorder could never be run, even in the sealed runner, because the installed art guard refuses any command that names the recorder (`art-approval-guard.sh:141`, `:722-723`).
- **Pattern to follow:**
  - The existing tag loop and store loop (`art-approval-record.sh:53-62`, `:81-103`).
  - For the new test file: the payload and transcript helpers `ask_payload`/`record` (`tests/art-approval-guard.test.sh:81-110`) and the flat-hooks setup (`:6-20`), copied in.
  - The new file exists so lanes 1 and 2 never touch the same test file.
- **Acceptance criteria:**
  - A second pattern matches `[art-ok manifest=<path> sha256=<64 lowercase hex>]`.
    - The path is decoded the same way as `files=` paths (`:14-17`).
    - A question with more than one tag, of either kind or both, records nothing, as today.
    - The `files=` form keeps working exactly as today.
  - The list must be an existing absolute file. Its bytes are read once and their sha256 is compared with the tag. On a mismatch or a missing list, nothing from that question is stored, and the message names the list and says it changed or is missing.
  - The bytes are decoded as UTF-8 and split on `\n`.
    - Empty lines are skipped. No other trimming is done, so paths may hold spaces.
    - Each other line goes through the same per-file step as `files=`: an absolute existing file is hashed and its record written in the same shape and under the same name (`:97-99`).
    - A line that is not an absolute existing file is reported, and every other line is still stored.
  - No limit on line count. Files are processed one at a time, which measured fastest.
  - The message stays short at any scale.
    - For a list, the recorder reports how many files it stored, even when nothing fails.
    - When lines fail, it names the first 20 and gives the total count.
  - The gates at `:47`, `:56`, `:64-79` and `:84` apply unchanged to the list form.
- **Test oracle:** new contract tests.
- **Test approach:** in `tests/art-list-approval.test.sh`, run through the sealed runner, `bash tests/run-isolated.sh --sha256 <hash of tests/run-isolated.sh> <absolute path of tests/art-list-approval.test.sh>` (`docs/conventions.md:256`). The file holds the store's path plainly, never split into pieces. It runs only through the sealed runner, where the live guard does not read the test file's text.
  - a list of 3 files is approved and gives 3 records;
  - a list edited after the question was asked stores nothing and says so;
  - a list missing on disk stores nothing;
  - blank lines are skipped, and a relative path and a missing file are reported while the rest are stored;
  - an answer other than `Approve art`, a subagent payload, a pre-filled answer and an unlogged question store nothing;
  - two tags in one question (list and files) store nothing;
  - a list of 30 bad lines gives a message naming 20 of them and the count 30;
  - a list path with an encoded `]` (`%5D`) works.

## Phase 2: Guard at scale

**2.1: Guard reads all images in one git call**
- **File scope:** `agent-specific/claude/hooks/art-approval-guard.sh`.
- **Specs:** S5, S7, S10
- **Pattern to follow:**
  - The `Repo` helpers `blob_sha` and `file_oid` (`art-approval-guard.sh:102-115`) and their callers `judge` (`:190-203`) and `check_commit` (`:259-261`).
  - The batch read mirrors the measured one: one `git cat-file --batch` fed every object id, its output parsed by the `<oid> <type> <size>` header.
- **Acceptance criteria:**
  - Before its loop, `judge` gets the sha256 of every blob it needs from one `git cat-file --batch` call. The LFS pointer rule at `:104` applies to each blob exactly as today.
  - The same-command `git add` path gets all object ids from one `git hash-object --stdin-paths` call, not one call per file.
  - A failing batch call raises `Fail`, which blocks, as any git failure does today (`:63-67`).
  - Results per file are identical to today: the same files block, with the same notes.
  - The store protection and shell parsing are untouched.
  - Builder gotchas:
    - In `check_commit`, same-command files reach `judge` one at a time with a ready sha tuple (`:259-261`). Batching must keep that path working.
    - `run()` has its own 90 second limit per git call (`:40`). That is enough for the measured 4.4 s, and the batch call goes through it.
    - The guard's Python sits inside a single-quoted Bash string (`:15`, `:752`), so new code must hold no single quote.
- **Test oracle:** existing suite, plus an equivalence check.
  - All of `tests/art-approval-guard.test.sh` passes unchanged.
  - On a scratch repo of a few hundred mixed new, changed, already-known and approved images, the old and new guard print the same blocked list.
- **Test approach:** the orchestrator runs the existing suite through the sealed runner, `bash tests/run-isolated.sh --sha256 <hash of tests/run-isolated.sh> <absolute path of tests/art-approval-guard.test.sh>` (`docs/conventions.md:256`). The builder runs the equivalence check in scratch and records both outputs in its exit report.

**2.2: Guard always writes the list file and prints the list question**
- **File scope:** `agent-specific/claude/hooks/art-approval-guard.sh`; `tests/art-approval-guard.test.sh` (cases 01b at `:117` and 09c at `:180` are changed to check the list question; new cases are appended to the commit section; no other existing case is edited).
- **Specs:** S5, S8, S9, S10
- **Pattern to follow:** the block message in `main` (`art-approval-guard.sh:731-749`) and `encode` (`:695-698`).
- **Acceptance criteria:**
  - On every block, for any count, the guard writes the sorted blocked paths, one per line with a trailing newline, to `${XDG_CACHE_HOME:-$HOME/.cache}/art-approval-lists/<sha256 of the list>.txt`. The write goes through a temp file and rename, and the folder is created if missing.
  - The message gives, in this order:
    - the count of blocked images;
    - the exact picture command, `python3 ~/.claude/hooks/art-preview.py --list <list path>`, with a note that `--variants <names>` is added when the images are colour variants;
    - an instruction to show the user that picture before asking;
    - the question `Approve these <count> images? [art-ok manifest=<encoded list path> sha256=<sha256>]`, with the same "Approve art"/"Reject" options and subagent instructions as today.
  - No image path is printed inside the question.
  - The list path must not be inside the approvals store (`in_store`, `:180-186`). A list path under the store is a `Fail`.
  - The fallback, when any blocked path contains a newline or the list cannot be written: the guard prints today's `files=` message. It still blocks. This is the known exception named in Goal & scope.
  - Builder gotcha: the guard's Python sits inside a single-quoted Bash string (`:15`, `:752`), so the new message text must hold no single quote.
- **Test oracle:** new contract tests.
- **Test approach:**
  - With 1 new image and with 60 new images, the message names a list file that holds exactly those paths. Its sha256 matches the printed one, and the picture command is printed.
  - Cases 01b and 09c check the list question in place of the `files=` question. 09c checks that the raw path (`a,b[1].png`, not the `%2C` form) is a line in the list file.
  - A path with a newline gives the fallback.
  - The list file is not under the store.

## Phase 3: Picture of the images

**3.1: Prebuilt script makes the picture from a list file**
- **File scope:** `agent-agnostic/hooks/art-preview.py` (new; a helper, not wired in settings); `tests/art-preview.test.sh` (new).
- **Specs:** S11, S13, S14
- **Code-gate rework (12-26-26):** the list file is split on `\n` only, the same way as the recorder and the guard (code-review.md Round 1, first non-blocking finding; user: "Fix 1 now, save 2 for later (Recommended)"). Same file scope, no new subphase.
- **Pattern to follow:** `agent-agnostic/hooks/statusline.py` and `tests/statusline.test.sh` for a Python helper beside the hooks and its Bash test.
- **Acceptance criteria:**
  - Usage: `art-preview.py --list <list file> [--variants <name>,<name>,...] [--out-dir <dir>]`. The default `--out-dir` is the list's own cache folder, and files are named after the list's stem.
  - It reads only the listed files and writes only into `--out-dir`. It never changes, re-saves or copies any image into a repo.
  - It needs Pillow (10.3.0 here). If Pillow is missing it exits 1 with one plain line saying the Pillow image library is missing and how to install it, and writes nothing.
  - **What one picture holds (fixed number):** up to 160 small images, laid out 16 across and 10 down. Each is scaled by a whole number to at most 64 px on its longest side, with its sprite name under it, in a 96 x 112 px cell. A whole picture is then 1536 x 1120 px.
  - It lays the top images out on PNG pictures of that size, in list order. Then it picks the case, following the user's 12-26-26 words: "A picture in the chat if the images can all be fit in less than 3 screeenshots, anything larger needs a temp artifact".
    - **1 or 2 pictures:** it prints `chat`, then the full path of each PNG, one per line.
    - **3 or more pictures:** it also writes one HTML page holding all the pictures, embedded so the page stands alone. It prints `artifact`, then the page's full path, then each PNG's full path, one per line.
  - That output is its only standard output. 6.1, 6.2 and the agent asking read it.
  - **How-to text.** The rule is kept short (5.1), so the script's `--help` carries the how-to. Every run also prints the same text on standard error, so the agent that runs the command sees it:
    - `chat`: show the pictures in the chat before asking;
    - `artifact`: publish the page as a temporary private Claude artifact page and give the user the link, then after the answer offer to remove it and remove it only on the user's yes;
    - no artifact tool: show the first 2 pictures and say plainly that the rest could not be shown;
    - add `--variants` for colour variants: each base sprite is shown once, plus one sprite in all its colours;
    - the top image of a strip is its first frame, so animation frames are not needed.
  - It never names the approvals store, so the guard allows running it (`art-approval-guard.sh:492-493`).
  - Top image:
    - For a `.png` strip with a `.sprite.json` of the same stem in the list, the top image is the strip's first frame: strip width divided by the sprite file's `frames` count, at full strip height.
    - Any other image is shown whole.
    - A `.sprite.json` with no strip in the list is shown from its first frame's `rows` and `colors`, as data from that file. It is not redrawn.
    - A strip and its `.sprite.json` show as one picture.
  - Without `--variants`, the picture holds every image's top image.
  - With `--variants`, images whose stem ends `_<variant>` are grouped by the rest of the stem. The picture holds:
    - each group's top image once, in the first listed variant;
    - one group, the first by name, in every variant.
    - For the humanoids layout that is 130 plus 16 pictures. This follows the user's 12-26-26 pick: "Each base sprite once, plus one sprite in all 16 colours".
  - Labels are sprite names (file stems), never paths. The header gives the number of files in the list and the first 12 characters of the list's sha256.
  - Images are scaled up by whole numbers with no smoothing.
  - A 20,384-line list with `--variants` makes its pictures in under 30 seconds on the planning machine.
- **Test oracle:** new contract tests.
- **Test approach:** in `tests/art-preview.test.sh`, with tiny strips and sprite files generated inside the test:
  - a 4-frame strip shows only its first frame's width;
  - a strip and its sprite file show once;
  - 3 bases times 4 variants with `--variants` gives 3 plus 4 pictures;
  - no path text appears in the pictures or the page, only names;
  - nothing is written outside `--out-dir`;
  - an unpaired sprite file is shown;
  - 320 images give `chat` and 2 PNGs, while 321 images give `artifact`, a page and 3 PNGs;
  - with Pillow made unimportable, it exits 1 with the plain message and writes nothing;
  - `--help` and standard error both hold the how-to lines above;
  - a 20,384-line list finishes under the limit.
- **Not tested here:** whether the script's text names the approvals store or the recorder. Such a check would put the store's name in the test file. The installed guard refuses to run a script whose text names the store (`art-approval-guard.sh:492-493`), so that check would make the test unrunnable. The same guard check already refuses to run the picture script if it ever names the store. Hiding the names with split strings is not allowed.
- **Run:** `bash tests/art-preview.test.sh`, or through the sealed runner if the live guard refuses that.

## Phase 4: Time limits

**4.1: Raise the recorder's hook time limit**
- **File scope:** `agent-specific/claude/settings.json` (`hooks` block: the `art-approval-record.sh` entry's `timeout`); `tests/hook-registrations.test.sh` (line 57's expected value).
- **Specs:** S6
- **Pattern to follow:** the existing entry at `settings.json:316-320` and its row at `tests/hook-registrations.test.sh:57`.
- **Acceptance criteria:**
  - The recorder's `timeout` changes from 30 to 300, and the registration test expects 300.
  - No other key changes. The guard's 120 (`:154`) stays. If 6.2 fails S7, the builder stops and reports rather than raising it.
- **Test oracle:** existing suite (`tests/hook-registrations.test.sh`, with its one expected value updated).
- **Test approach:** the orchestrator runs `tests/hook-registrations.test.sh`.

## Phase 5: Rule text

**5.1: Rule says every approval comes with a picture and the list question**
- **File scope:** `agent-agnostic/rules/no-unrequested-art.md`; `tests/neutral-wording.test.sh` (`ALWAYS_MAX` at `:8` only).
- **Specs:** S1, S11, S14
- **Pattern to follow:** the "Before a commit" steps (`no-unrequested-art.md:26-36`), in the same short, plain style.
- **Size limit, set during the build:** the always-on rules share a byte limit, `ALWAYS_MAX=66000` (`tests/neutral-wording.test.sh:8`, checked at `:214`), and only 17 bytes were free. The user chose "Short rule, small raise of the limit (Recommended)" (12-26-26).
- **Acceptance criteria:**
  - The rule keeps only four things:
    - show the user a picture of the images before any art approval question;
    - never ask the user to judge art by path names;
    - use the list question the guard prints;
    - keep today's side-by-side line for a changed existing image (`no-unrequested-art.md:28`). The user did not ask to remove it, and the picture rule applies on top.
  - `files=` stays accepted, with a picture still required.
  - The how-to detail leaves the rule. Each piece now lives here:

    | Piece | Where it lives now |
    |---|---|
    | the picture command | guard message, lane 2, merged (`.artifacts/notes/l2/list-question.md`) |
    | add `--variants` for colour variants | guard message (lane 2) and the script's how-to text (3.1) |
    | chat versus temporary artifact page, and removing the page only on the user's yes | the script's output word plus its how-to text (3.1) |
    | the no-artifact-tool fallback | the script's how-to text (3.1) |
    | first frame of a strip, and base sprites once plus one in all colours | done by the script itself, and stated in its how-to text (3.1) |

    No piece is left without a home, so no extra integration subphase is needed.
  - `ALWAYS_MAX` goes up by only the bytes the short text adds, rounded up to the next 100. No other line of the test changes.
  - No other rule line changes.
- **Test oracle:** existing suite (`tests/neutral-wording.test.sh` with the raised limit).
- **Test approach:** the orchestrator runs `tests/neutral-wording.test.sh`. The review gate reads the text against S11 and S14, and checks each piece in the table above against lanes 2 and 3.

## Phase 6: Integration

Phase 6 is one builder lane (lane 6), run in the order 6.4, 6.1, 6.2, 6.3. 6.4 and 6.1 both touch the guard test file, so they cannot be split across lanes.

Lane 6's worktree is `/home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6` (the naming of the existing `-l1` and `-l3` worktrees, `git worktree list`). Its sealed-runner commands, one per call. The hash is `sha256sum tests/run-isolated.sh` on the parent branch at `9dbe08b`; no subphase edits that file. Recompute it if the file has changed.

- `bash /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/art-approval-guard.test.sh` (6.4, 6.1, 6.3)
- `bash /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/art-approval-scale.test.sh` (6.2, 6.3)
- `bash /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/run-isolated.sh --sha256 f7b3d685394afc5daf0e91feb80cf5f80cb2c2791f8fe2bcd228385580134eae /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/art-list-approval.test.sh` (6.3)
- `bash /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/art-preview.test.sh`, `bash /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/hook-registrations.test.sh`, `bash /home/icarus64/repos/agentic/.workflows/art-manifest-tag-l6/tests/neutral-wording.test.sh` (6.3, run plainly, one per call)

If the lane runs in another worktree path, swap the prefix; the commands are otherwise unchanged.

**6.4: Guard saves every replaced-image note to a file**
- **Why it was added:** the merged guard prints at most 20 notes for images that change existing ones (`art-approval-guard.sh:788-789`, `noted[:20]`). The user ruled on 12-26-26: "Yes, name all of them (Recommended)". The rule needs old next to new for every replaced image, so the agent must be told about all of them.
- **File scope:** `agent-specific/claude/hooks/art-approval-guard.sh`, `tests/art-approval-guard.test.sh`.
- **Specs:** S15
- **Pattern to follow:** `write_list` in the same file (`art-approval-guard.sh:723-741`): same folder, the same newline check, the same `in_store` check, and the same temp-file-then-rename write.
- **Acceptance criteria:**
  1. When the blocked set holds any changed or mismatched image, the guard writes one note per such image, `<path> (<reason>)`, every one with no cap, to `<list folder>/<list sha>.changed.txt` beside the list file.
  2. The block message prints that file's path and the count. It prints no note lines, so the message stays short at any count.
  3. With no changed or mismatched image, no notes file is written and the message has no notes line.
  4. Fallbacks match the list file's: a path with a newline, a notes path inside the approvals store, or a failed write gives the full `files=` message the guard already prints when `write_list` fails. The guard never fails open.
  5. The notes file is never read by the recorder and approves nothing.
- **Test oracle:** new contract tests.
- **Test approach:** in `tests/art-approval-guard.test.sh`, commit 25 base images, then change all 25 and add 3 new ones. Check that the block message names the notes file and has no note lines, that the file holds exactly 25 lines, one per changed path, and that the 3 new paths are absent. Add one case with no changed image (no file), one write-failure case (an unwritable `XDG_CACHE_HOME`, which gives the `files=` message), and a newline-path case using the existing helpers `list_path` and `printed_sha`. Run with the guard-test sealed-runner command at the top of this phase (`docs/conventions.md:256`).

**6.1: End-to-end: guard question, picture, recorder approval, guard pass**
- **File scope:** `tests/art-approval-guard.test.sh` (a new section after the recorder section, before "store protection").
- **Specs:** S1, S8, S9, S13, S14
- **Pattern to follow:** `approve` and `blocks`/`passes` in the same file (`:43-51`, `:105-110`).
- **Acceptance criteria:**
  1. A commit of 5 new images is blocked.
  2. The test runs the printed picture command. It checks that the output's first line is `chat` and that the one PNG path printed after it exists.
  3. It takes the printed `[art-ok manifest=... sha256=...]` question verbatim and records it with `Approve art` through the real recorder.
  4. The same commit then passes.
  5. Changing one image after approval blocks again, and the new list holds only that image.
- **Test oracle:** new contract tests.
- **Test approach:** run with the guard-test sealed-runner command at the top of this phase (`docs/conventions.md:256`).

**6.2: Scale check on 100,000 files**
- **File scope:** `tests/art-approval-scale.test.sh` (new).
- **Specs:** S5, S6, S7
- **Pattern to follow:**
  - The method in Measurements.
  - The repo setup and `run_hook` of `tests/art-approval-guard.test.sh` (`:6-32`, `:55-75`), which builds its repos and commits inside the test under a temp `HOME`.
  - The test never touches the real store, and it runs in the sealed runner like the guard test.
- **Acceptance criteria:** in a temp repo with 100,000 new 4 KB images:
  - the guard's verdict on a `git commit -m x` payload, with the images staged, takes under 30 seconds;
  - after the test itself commits them, the verdict on a `git push origin feature/x` payload takes under 30 seconds;
  - the recorder stores a 100,000-line list in under 60 seconds, well inside 300, and the commit payload then passes, which shows that every image was approved;
  - the test prints each time and the core count, and fails on any limit.
- **Test oracle:** new contract tests (the S6 and S7 limits are the contract).
- **Test approach:**
  - Run with the scale-test sealed-runner command at the top of this phase. The runner's own limit is 1,200 seconds (`tests/run-isolated.sh:7`).
  - It is slow by design and runs only when these hooks change.
  - The sealed runner clears the environment (`tests/run-isolated.sh:151-152`), so the file count is fixed in the file.

**6.3: Affected-only test run**
- **File scope:** none.
- **Specs:** S10
- **Pattern to follow:** `test-scope`.
- **Acceptance criteria:** these pass, each as a `ran:` line:
  - `tests/art-approval-guard.test.sh`
  - `tests/art-list-approval.test.sh`
  - `tests/art-approval-scale.test.sh`
  - `tests/art-preview.test.sh`
  - `tests/hook-registrations.test.sh`
  - `tests/neutral-wording.test.sh`
- **Test oracle:** existing suite.
- **Test approach:** the lane 6 builder runs them last, one file per command, and puts each `ran:` line in its exit report.
  - The guard-refused files (`art-approval-guard`, `art-list-approval`, `art-approval-scale`) run through the sealed-runner commands at the top of this phase (`docs/conventions.md:256`).
  - The others run plainly, with the absolute commands listed there.

## Phase 7: Record

**7.1: Hooks README, pipeline page, conventions, known issues, changelog**
- **File scope:**
  - `agent-agnostic/hooks/README.md` (the two hook entries at `:142-161`, plus a new `art-preview.py` entry);
  - `agent-agnostic/AGENTS.md` (`:190`, the recorder's `[art-ok files=…]` description);
  - `docs/pipeline.md` (`:504-515`);
  - `docs/conventions.md` (`:108`);
  - `docs/known-issues.md` (the art guard entry, `:12-31`);
  - `docs/changelog`.
- **Specs:** S1, S6, S7, S8, S12, S13
- **Pattern to follow:** the current wording of each entry.
- **Acceptance criteria:**
  - Each page describes:
    - the list tag and its checksum pin;
    - that there is no cap;
    - the batched guard;
    - the guard-written list with its picture command;
    - the picture script.
  - The known-issues entry adds two items and drops nothing still true:
    - a list approval covers images the user did not each see, by the user's choice;
    - the tag still carries the list's path.
  - The changelog gets one entry.
  - At the saving step, this run's `project-plans/proposals/unfinished-items.md` gains no entry for the manifest form (S12).
- **Test oracle:** existing suite (no test reads these pages).
- **Test approach:** the review gates read them against the code.

## Lanes

| Lane | Subphases | Files | Note |
|---|---|---|---|
| 1 | 1.1 | recorder and its new test file | |
| 2 | 2.1, 2.2 | guard and the guard test file | |
| 3 | 3.1 | picture script and its new test file | |
| 4 | 4.1 | settings and the registration test | |
| 5 | 5.1 | the rule | |
| 6 | 6.4, 6.1, 6.2, 6.3 | guard, guard test file, scale test file | one integration lane, run in that order after lanes 1-5 |

- The file scopes of lanes 1-5 are disjoint.
- Lane 2 prints the picture command by its fixed name and flags, set in this plan, so it does not wait for lane 3.
- Lane 6 reuses lane 2's files (the guard and its test file) and starts only after lane 2 has merged, so the two never run at once.
- 6.4 and 6.1 both edit the guard test file, which is why phase 6 is one lane.
- 6.2 is a new test file of its own.
- **Lane 1 was rebuilt on a clean branch (12-26-26).** The first build left a duplicate copy of its test file under the old recorder-named name, which the art guard refuses every command to delete. The user's answer was "Rebuild that step on a clean branch (Recommended)". After the rebuild, `tests/art-list-approval.test.sh` is the only recorder test file. No file named after the recorder script exists under `tests/` apart from what was already on `main`, and lane 6 adds none.
- 7.1 is the documenter's.

## Risks, open questions, decision points

- **D1, S14: settled 12-26-26.** In the user's words: "A picture in the chat if the images can all be fit in less than 3 screeenshots, anything larger needs a temp artifact". One picture holds 160 images (3.1).
- **New dependency:** the picture script needs Pillow, which is not in the standard library and is pinned by no manifest here. It fails with a plain message where Pillow is missing.
- **Checked at the plan gate:** a hook `timeout` of 300 is fine. `settings.json` already holds 600 (`:341`) and 660 (`:254`).
- **Assumption:** `${XDG_CACHE_HOME:-$HOME/.cache}/art-approval-lists/` is a good home for guard-written lists and their pictures.
  - It is outside the repo and the store.
  - Its name does not match the guard's store pattern `\bart-approvals\b|art-approval-record` (`art-approval-guard.sh:141`).
  - Files there are never cleaned up. A list is small; an HTML picture of thousands of images is not.
- **Assumption:** a strip's frames are equal widths side by side, so frame width is the strip width divided by the paired sprite file's frame count. This is true of the one sample read (64 px, 4 frames). A strip with no paired sprite file is shown whole.
- **Risk: one click approves images not each seen.** This is the user's choice ("just blanket except a huge batch"), and the picture shows base sprites rather than every image. It is written into known issues at 7.1.
- **Risk: the agent writes the list it asks about.** The checksum pins the list between asking and answering (S3). It does not stop an agent putting extra files on the list before asking. That is the same trust as `files=` today, where the agent writes the question.
- **Risk: a list with no `--variants`, like 20,384 images, makes a very large picture.** The guard's printed note asks for `--variants` when the images are colour variants. Choosing it stays with the agent.
  - **Saved for later 12-26-26.** The code gate (Round 1, second non-blocking finding) found the page embeds every sheet, so about 20,000 non-variant images (about 128 sheets) may be too big to publish as an artifact; not reproduced. The user answered "Fix 1 now, save 2 for later (Recommended)". It is an entry in `proposals/unfinished-items.md`.
- **Risk: the requesting run's lists point into a child worktree.** If that worktree is removed before the user answers, those files are missing and are reported, not stored. That is its run's concern, noted for the post-landing check.
- **Risk: the measurements used a warm disk cache on one machine.** 6.2 re-measures the built code, and its 30 second limits may be tight on a slower machine. The hook limit (120) is the hard line.
- **Cost: 6.2 is a slow test** (it builds 100,000 files). It runs only when these hooks change, but CI's full suite runs it too.
- **Settled 12-26-26, S15: every replaced-image note is named.** The lane 2 build printed at most 20 (`art-approval-guard.sh:788-789`). The user answered "Yes, name all of them (Recommended)", so 6.4 writes all of them to a notes file beside the list. 6.4 edits a guard hook after the plan gate, so it needs its own authorization before lane 6 is dispatched.
- **Duplication:** `tests/art-list-approval.test.sh` copies about 30 lines of helpers from the guard test file so that lanes 1 and 2 stay disjoint.

## Skill mapping

- `builder` (with `coder`/`contract-tester`): lanes 1-5, and lane 6 (6.4, 6.1, 6.2, then 6.3 as its exit test run).
- The orchestrator: copies lane 6's 6.3 `ran:` lines into the progress log, per `test-scope`.
- `review-code`, then `documenter` → `document-local`: 7.1.
- `push-pr`, `review-pr`: ship.

## Post-landing checks

- After merge and `sync-install.sh`, the requesting team-colour run asks one list question per creature-group list (11 lists, 20,384 files), with the picture shown first. It then commits and pushes the files.
  - Expected: every list records its count, the commit and push pass, and `guard-audit.sh` reports no killed guard.
  - A failure becomes a known-issues entry and a new ask.
- On the first real block after install, confirm the printed picture command runs from `~/.claude/hooks/`, and that the printed list question records and passes as in 6.1.
