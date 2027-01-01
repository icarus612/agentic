---
name: status-page
description: Keep one shared status page per project, showing every run, what waits on the user, and where runs overlap. Used by hand or by dae.
domain: universal
rules: [verify-dont-assume, model-policy, artifact-locations]
model: sonnet
model-fallback: [gemini-pro]
---

# status-page

One page per project shows the work of every session on it. This skill finds
the page and keeps its data current.

## When to use

- By hand, in any session that wants its work on the project's page.
- By `dae`, where the project turned the page on or the user said yes for one
  run.

This skill never decides whether the page is on. The `dae` skill owns that.

If the artifact tools are missing, say so in one line and go on. A page problem
never stops the work it reports on.

## Actions

### open

Returns the page id and link.

- The title is `Agent work: <repo folder name>`. Use the folder of the main
  checkout, so every worktree finds the same page.
- Look first for the link in `<docs-root>/README.md`, the project's docs root.
  Then look for that exact title among the user's own artifacts. This is how
  another session finds a page that only this computer uses, since the repo has
  no link to it. Make a page only when neither finds one.
- To make it, read `page.html` beside this skill and publish its content
  directly with that title. Then declare the database (capability `db`). No copy
  of the file is written, so a look-only run can do this too.
- After making it, look for the title again. If two pages have it, use the one
  the readme links. If the readme links neither, ask the user with the question
  wizard which to keep. The user deletes the other, or says yes to deleting it.
  Never delete a page without the user's yes.

### update

Writes `runs/<run-name>`, one record per run.

- The run name is the branch name without its `<type>/` part. For a chat run it
  is the name of its report folder (`<slug>-<runid>`). It never changes during a
  run.
- Fields:
  - `name`: the run name.
  - `chat`: the chat name, empty when none.
  - `pr`: the PR number, empty when there is none.
  - `branch`, `stage`.
  - `updated`: ISO 8601 UTC.
  - `waiting[]`, `questions[]`: what waits on the user.
  - `items[]`: `{text, state}`, where `state` is `done` or `open`.
  - `parts[]`: the paths the run changes, relative to the repo's root folder.
- A record id allows only letters, digits and `_ - . ~ : @ +`. Replace any other
  character in a run name with `-`.
- Read the record first and pass its version with the write. If the write is
  refused because the record changed, read again and redo the change.
- Write no secrets.
- Never republish the page to change data.

### compare

Reads `runs/` and returns the other run names and the shared parts.

Two runs overlap when a part of one equals a part of the other, or is a folder
that holds it. Match whole path segments only and ignore a trailing slash. A run
never overlaps itself.

### remove

Reads `runs/<run-name>`, then deletes it with the version just read. The
database refuses a delete without it. If the record changed in between, read and
delete again. If it is already gone, that is fine. Add a `done/` line only when
the work merged.

## Tab name

The tab shows the first of these: chat name, PR number, run name.

- The chat name is the part of the session's title after the last `|`, without
  surrounding spaces. `Dae Games | ToB` gives `ToB`. It always wins, also after a
  PR opens.
- With no chat name the tab shows the PR number. Before a PR exists, it shows the
  run name.
- Read your own title with the app's session tools, which can look up "this
  session". Titles can change, so read it again at each update.
- There is no chat name in three cases: the title has no `|`; nothing follows the
  `|`; or the title cannot be read, for example in a terminal with no such tool.
  When a later read fails, keep the stored chat name.
- Never change a title.

## Other lists

Each line is `{text, date}`, with `date` in ISO 8601 UTC. Changing or removing
an existing line needs its current version, as for a run record.

- `next/`: add a line when the user says what comes next. Remove it when that
  work starts.
- `saved/`: one line per entry title in the project's `unfinished-items.md`. Only
  add and update these lines, because your branch may lack entries another run
  just added. Remove a line only when your own run took that entry out of the
  file.
- `done/`: written by **remove** for merged work.
- A `saved/` id is the entry title, with each character a record id does not allow
  replaced by `-`, kept under 200 bytes. If that record exists, update it with its
  version. A `done/` id is the run name plus the date-time.
