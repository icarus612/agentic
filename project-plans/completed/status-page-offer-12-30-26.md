# Plan: status page, first piece

> [!WARNING]
> **One step edits Claude's permission settings, so you are asked to authorize it.**
> - 2.4: `agent-specific/claude/settings.json`. It adds one line to the allow list, so that one script runs without a permission popup. Nothing else in that file changes.

> [!IMPORTANT]
> **Approving this plan approves one small new script that saves dae's project settings.** The guards refuse a normal edit to a project's Claude settings from a run. So 2.1 adds `save-setting.sh`, which setup can use later too.
> - It can save six settings and refuses every other name: `CLAUDE_STATUS_PAGE`, `CLAUDE_DOCS_DIR`, `CLAUDE_DOCS_PUBLISH`, `CLAUDE_PROJECT_PLANS_DIR`, `CLAUDE_WORKFLOWS_DIR` and `CLAUDE_GH_AUTO_DELETE`. It can't touch the setting that protects `main`.
> - In this plan, dae uses it only for `CLAUDE_STATUS_PAGE`, after you answer the status page question.
> - It writes only the project's `.claude/settings.local.json`. That file stays on this computer. Every other setting in it is kept.
> - No guard script is changed. Where a guard refuses the script, dae does not try another way.

## Phase syllabus
- [ ] Phase 1: The status-page skill
  - [x] 1.1: The page itself                                  (lane 1)
  - [x] 1.2: The skill text                                   (lane 1, after: 1.1)
- [ ] Phase 2: dae uses it
  - [x] 2.1: The on/off switch                                (lane 2)
  - [x] 2.2: Run tabs, overlap warning, old run page removed  (lane 2, after: 2.1)
  - [x] 2.3: Cleanup hands back the tab; the readme link      (lane 2, after: 2.2)
  - [x] 2.4: The save script runs without a popup             (lane 2, after: 2.1)

## Goal & scope

One live page per project shows what all dae runs in that project are doing: an overview tab, then one tab per run. dae uses it where the setting says yes, or for a single run when the user says yes for that run (2.1). The setting is one variable in two places: the pushed Claude settings and the local ones, and local wins. The repo mentions the page only when the pushed value is yes. The requirements are in the sibling spec.

In this piece:
- A new skill, `status-page`, with its page file.
- The setting `CLAUDE_STATUS_PAGE`: unset, `true` or `false`, in the pushed and the local Claude settings.
- One script that saves six of dae's project settings on this computer, and one allow line so it runs without a popup.
- dae's own wiring: the question, the run tab, the overlap warning, tab removal at cleanup, and the readme link.
- The per-run page that PR 34 added goes away. The asked / done / open table always stays in the run's log.

Not in this piece:
- No hook or guard script changes. In `agent-specific/claude/settings.json` only the one allow line is added (2.4). Another session does the hook rebuild. Its first part is on `main` (PR 36); more parts follow.
- No change to `scripts/` or the root `AGENTS.md`. This plan does not need them. The root index already leaves out some skills (`cleanup-merged`, `comment-pr`), so nothing breaks without a line there. The new skill gets its row in `agent-agnostic/AGENTS.md`.

Not planned: S12 — the one-off page is a later PR. User 12-30-26: "Pieces, smallest useful first (current guess) (Recommended)". Saved in `unfinished-items.md`.
Not planned: S13 — interactive docs is a separate skill or agent. User 12-30-26: "Save it as its own item for later (Recommended)". Saved in `unfinished-items.md`.
Not planned: S16 — the first-time setup step gets its own PR. User 12-30-26: "Its own PR, right after the status page (Recommended)". Saved in `unfinished-items.md`.
Not planned: S17 — the small PR with only the setting waits for an exception in the guards. User 12-31-26: "Allow the tiny PR later (Recommended)". Saved in `unfinished-items.md`.
Not planned: S18 — the top readme as a link to `docs/README.md` gets its own small PR in each repo. User 12-31-26: "Yes, as its own small PR per repo (Recommended)". Saved in `unfinished-items.md`.

This run takes the entry "12-28-26, session status page" from `unfinished-items.md`. The planner removes that line at the saving step.

## Stack & MAJOR versions

- Bash test scripts and Markdown skills. The repo root has no package manifest.
- The page is one HTML file with plain CSS and JavaScript and no library. Its logic is tested with Node, which is v24.15.0 on this machine (`node --version`). `tests/install-caveman.test.sh` is one existing test that already mentions Node.
- The artifact runtime contract is 0.2.114, from the artifact server's `describe_capabilities`.

## Conventions to enforce

- Shared skill text names no Claude-only tool names. Write "the artifact tools" and "the question wizard" (`tests/neutral-wording.test.sh`, `FORBIDDEN`).
- Every `CLAUDE_*` name used under `agent-agnostic/` must be in that same test's `BASE_NAMES`, and its count is checked: 37 today.
- Exactly nine skills carry `context: fork` (`tests/agy-port.test.sh:1020`). The new skill must not carry it, because the main session holds the artifact tools and asks the user.
- `skills/dae/workflows.yaml` is pinned by hash in `tests/dae-asking.test.sh:34`. Do not touch it.
- Tests are picked as the `test-scope` rule says. On `main` (PR 37) the root `AGENTS.md` names `scripts/pick-tests.py` for that; this branch gets it with the base sync. The tests named in each step below are the least to run.
- Settings are read only through `~/.claude/hooks/resolve-config.sh`.
- Progress-log sections are written only through `progress-log.sh`.
- Few code comments. No attribution trailers.
- Lanes do not write under `docs/`. The documenter does.

## Names both lanes use

The lanes run at the same time, so these are fixed here.

| Name | Meaning |
|---|---|
| `status-page` | The skill, at `agent-agnostic/skills/status-page/` |
| open | Find the project's page, or make it. Returns the page id and link. |
| update | Write this run's record |
| compare | Return the other runs whose parts overlap this run's |
| remove | Take this run's tab off, with or without a "recently done" line |
| run name | The run's short name: its branch name without the `<type>/` part, or for a chat run the name of its report folder (`<slug>-<runid>`), so the same question run twice gives two tabs. It never changes during a run. |
| `runs/<run-name>` | One database record per run: `name` (the run name), `chat` (the text after "|" in the chat's title, empty when there is none, see 1.2), `pr`, `branch`, `stage`, `updated`, `waiting[]`, `questions[]`, `items[]` (`text`, `state` = `done` or `open`), `parts[]` |
| `next/<id>`, `done/<id>`, `saved/<id>` | One record per line of the other overview lists: `text`, `date` |
| `Status page` | Progress-log section: `on` or `off`, and when on, the page id, the link and the run name. For a run with a one-run yes: only the page id and the run name. For a one-run no: no section. |
| value in use | What this computer follows: local first, then pushed |
| pushed value | What the repo itself says, local ignored |
| `Progress table` | Progress-log section: the run's asked / done / open table, always kept |
| `status-tab-remove-pending` | What `cleanup-merged` hands back: the page id and the run name |

## Phase 1: The status-page skill

### 1.1: The page itself

- **File scope:** `agent-agnostic/skills/status-page/page.html` (new), `tests/status-page.test.sh` (new)
- **Specs:** S3, S4, S5, S6, S11
- **Pattern:** the sections of the page made by hand for the Agentic session (waiting on you, running now, next up, done, saved for later). Test layout as in `tests/dae-asking.test.sh`.
- **What changes:**
  - One complete HTML file that follows the artifact server's page rules: it begins with `<!DOCTYPE html>`, has a title, a viewport tag and a `claude:search` description, loads nothing from outside, and fits a 360px wide screen.
  - It reads its data from the page's own database (`claude.use("db")`), one live subscription per list. The data is never written into the HTML. This is what lets several sessions update the page: each writes only its own run's record, and nobody republishes the page.
  - The page only reads. It has no input fields.
  - **Overview tab,** always first: waiting on you (each run's `waiting` and `questions`), running now (one line per run with its stage and when it was last updated), overlap, next up, recently done (the newest 10), saved for later. An empty list says so.
  - **One tab per run.** The label is the record's `chat` (such as `ToB`) when it has one, before and after a PR opens. Without it, the label is `#<pr>`. Without a PR either, it is the run name. Two records with the same label get two tabs. The tab shows the run name, the PR number, branch, stage, last update, the asked / done / open table, what waits on the user, and the parts it changes.
  - **Overlap.** Two runs overlap when a part of one equals a part of the other, or is a folder that holds it. Whole path segments only: `src/a` does not hold `src/ab`. A trailing slash changes nothing. Both runs are marked and the shared parts are named.
  - All stored text is shown as text, never as markup.
  - If the database cannot be reached within 10 seconds, the page says so. It never shows an empty list as if it were true.
  - The logic (`tabLabel`, `overlaps`, `overview`) sits in one `<script id="logic">` block with no page access, so a test can run it alone.
- **Acceptance:**
  - `tabLabel`, for the record `runs/tower-cleanup`: with `chat` `ToB` it gives `ToB`, both with PR 93 and with no PR. With an empty `chat` and PR 93 it gives `#93`. With neither it gives `tower-cleanup`.
  - `overlaps` finds an equal file, and a folder against a file in it. It does not match `src/a` with `src/ab`, and never matches a run with itself. A run with no parts overlaps nothing.
  - `overview` returns all the lists above, with at most 10 done lines, newest first.
  - A run's record that disappears takes its tab with it. If that tab was open, the overview shows.
  - The file has no outside address in a `src` or stylesheet link, and no `innerHTML`.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/status-page.test.sh` pulls the `logic` block out of the page and runs it in Node on made-up records, with one check that must fail on a wrong overlap rule. Greps cover the page rules, each with a control that proves the grep can hit. The builder's own end-to-end step opens the file in a browser with a stand-in database, at 360px and at desktop width.

### 1.2: The skill text

- **File scope:** `agent-agnostic/skills/status-page/SKILL.md` (new), `agent-agnostic/AGENTS.md` (one row in the "Entry points" table), `tests/status-page.test.sh`
- **Specs:** S1, S3, S5, S8, S11
- **Pattern:** `agent-agnostic/skills/orchestrate/SKILL.md` for the header and length. `domain: universal`, no `context: fork`.
- **What changes:** a short skill with the four actions in "Names both lanes use".
  - **When to use:** by hand, in any session that wants its work on the project's page. Or by dae, where the project turned it on or the user said yes for one run. The skill never decides whether it is on; the `dae` skill owns that.
  - **open:**
    - The page's title is `Agent work: <repo folder name>`, from the main checkout, so every worktree finds the same page.
    - Look for the link in the project's readme first (`<docs-root>/README.md`). Then look for that exact title among the user's own artifacts. That is how another session finds a page that only this computer uses, since the repo has no link to it. Make a page only when neither finds one.
    - To make it: read `page.html` and publish its content directly, then declare the database. No copy of the file is written, so a look-only run can do it too.
    - After making it, look for the title again. If two pages have the title, use the one the readme links. If the readme links neither, ask the user which one to keep. The user deletes the other, or says yes to deleting it. Never delete a page without the user's yes.
  - **The tab's name.** The user's rule, 12-31-26: "it should show the pr number UNLESS i have named a chat using a "|" if i use | than whatever is after it is the chat name".
    - The chat name is the part of the session's title after the last "|", without the spaces around it: `Dae Games | ToB` gives `ToB`. It always wins, also after a PR opens.
    - With no chat name, the tab shows the PR number. Before a PR exists, it shows the run name.
    - The session reads its own title with the app's session tools, which can look up "this session". The skill says it in those words and names no tool. Titles can change, so it reads the title again at each update.
    - There is no chat name when the title has no "|", when nothing follows the "|", or when the title cannot be read (no such tool, for example in a terminal). When a later read fails, the stored chat name stays.
    - The skill never changes a title.
  - **update:** write `runs/<run-name>`, with the chat name in `chat`. Read the record first and pass its version. If the write is refused because the record changed, read it again and redo the change. Write no secrets. Never republish the page to change data.
  - **compare:** read `runs/`, use the page's overlap rule, and return the run names and shared parts.
  - **remove:** read `runs/<run-name>`, then delete it with the version just read. The database refuses a delete without it. If the record changed in between, read and delete again. If it is already gone, that is fine. Add a `done/` line only when the work merged.
  - **The other lists:** a session adds a `next/` line when the user says what comes next, and removes it when that work starts. `saved/` holds one line per entry title in the project's `unfinished-items.md`. A session only adds and updates these lines, because its branch may lack entries another run just added. It removes a line only when its own run took that entry out of the file.
  - **When the artifact tools are missing:** say so in one line and go on. A page problem never stops the work it reports on.
- **Acceptance:** the skill names all four actions, the title rule, the lookup order, one record per run, the version check for a write and for `remove`, the add-and-update rule for `saved/`, and the no-delete rule for pages. It has the tab name rule in its order (chat name, PR number, run name), says that the chat name also wins after a PR opens, gives the example `Dae Games | ToB` and `ToB`, and names all three cases with no chat name. It does not name the setting. `agent-agnostic/AGENTS.md` has a `status-page` row.
- **Test oracle:** new contract tests.
- **Test approach:** greps in `tests/status-page.test.sh`, plus the header check (`name` equals the folder, no `context: fork`). Also run `tests/agy-port.test.sh` and `tests/neutral-wording.test.sh`.

## Phase 2: dae uses it

**Shipped (1.2):** the header is `model: sonnet` with fallback `gemini-pro`, not a copy of `orchestrate`'s (code review round 1). Added beyond the plan: rules for record ids in `runs/`, `saved/` and `done/`.

### 2.1: The on/off switch

- **File scope:** `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/skills/dae/scripts/save-setting.sh` (new), `tests/save-setting.test.sh` (new), `tests/dae-asking.test.sh`, `tests/neutral-wording.test.sh`
- **Specs:** S1, S2, S14, S15, S19
- **Pattern:** the "Shared stages" bullets of `SKILL.md`, where one place describes a step and the middle files only name it. `CLAUDE_GH_AUTO_DELETE` is the pattern for a yes/no setting read with a default (`cleanup-merged/SKILL.md:29`). `review-plan/scripts/validate-plan.sh` is the pattern for a script inside a skill.
- **What changes:**
  - **Reading.** A new shared-stage bullet, **Status page switch**, run right after setup, or at the start of a chat run, which has no setup.
    - Only the project's two files count: `.claude/settings.local.json` and `.claude/settings.json`. dae runs `~/.claude/hooks/resolve-config.sh CLAUDE_STATUS_PAGE --default unset --root <checkout>` and looks at the source file the script prints.
    - The local value: `--root <main checkout>`, because a worktree has no local settings file. It counts only when the source is the main checkout's `.claude/settings.local.json`.
    - The pushed value: `--root <the run's worktree>`. It counts only when the source is that worktree's `.claude/settings.json`. A chat run has no worktree, so it takes the main checkout's `.claude/settings.json`.
    - The value in use is the local value, else the pushed value, else unset.
    - A value in the user's own settings (`~/.claude/settings.json`) does not count. The script reads the project's files first, so it names that file only when neither project file has a value. dae then treats it as unset. The script needs no change.
  - `true`: on, for every type of run: build, docs, sync, map, analyze, prove and diagnose. `false`: off. Either way dae asks nothing.
  - **Asking.** dae asks only when the value in use is `unset` and the artifact tools are available. It asks once in the run, through the question wizard.
    - **Most runs** get four choices: yes for this repo, yes only on this computer, no for this repo, no only on this computer. "Yes, for this repo" is the one marked recommended.
    - **Map and analyze runs** (the `report` pipeline) get a yes or no for that one run. The card names the run, for example: "Do you want a status page for this map run? This is only for this run. I will not save your answer." Neither choice is marked recommended. Nothing is saved in either settings file, also when an analyze run publishes and could save it. The next run asks again.
    - **A value that is already set wins.** A map or analyze run then follows it like any other run and does not ask.
    - **Where the answer is written down.** A "for this repo" answer goes in the ask file only when this run's own PR carries the setting, because that file is copied into the committed spec. Every other answer stays out of it: "only on this computer", a one-run answer, and a "for this repo" answer that is not in the repo yet. The log's `Status page` section, which is not committed, may hold `on` or `off` for the others. A one-run answer is not written there either, because the user said it "should never be recorded". After a one-run yes, the log of a published run holds only the page id and the run name, which cleanup needs to take the tab off. After a one-run no, it holds nothing. A chat run has no log.
    - **A prove run that answers only in chat** works the same as map and analyze: it asks for that one run and saves nothing. A prove run that publishes is like most runs.
  - **Saving on this computer** (never for map, analyze and chat-only prove runs). dae runs `~/.claude/skills/dae/scripts/save-setting.sh CLAUDE_STATUS_PAGE true|false`, written exactly like that, because the allow line (2.4) matches that form. The answer counts at once for every run of the project on this computer.
  - **Saving in the repo.** When the user chose "for this repo", dae saves the local value too, so nobody is asked again before the PR merges. The answer goes in the ask file, in a diagnose run only after the user picks a cause to fix. The planner adds one subphase that sets the same value in the tracked `.claude/settings.json` and keeps every other key. A builder makes the change, and it lands with that run's PR. `validate-plan.sh` treats settings files as guarded, so that subphase goes in the plan's warning block. A diagnose run can do the same when the user picks a cause to fix: the change is one more entry in its report, with its own builder.
  - **When this run cannot change the repo's settings.** These are docs, sync and published prove runs, a diagnose run where no cause is picked, and a build run that reuses an approved plan. They offer the same four choices. On a "for this repo" answer dae saves the value on this computer, and the run follows it at once. Then dae says plainly: "Saved on this computer. It is not in the repo yet." It opens no second PR and edits no pushed settings file. That PR is S17, for later (D3). Until it exists, the user can ask for the change in a build run (next point). In a diagnose run dae says this only after the user's pick, when it is known that no cause gets fixed.
  - **A later change of the repo value,** when the user asks for it, is a build run. It sets the local value too, because an old local value would keep winning on this computer. Its PR also adds or removes the readme link (2.3).
  - **When saving is refused** by a guard, a permission prompt or the script itself: dae tells the user the reason and the one line to add by hand. It uses the answer for this run and tries no other way.
  - The seam table gains a row: where the page is on, dae loads the `status-page` skill.
  - `CLAUDE_STATUS_PAGE` joins `BASE_NAMES` in `tests/neutral-wording.test.sh`, and its count goes from 37 to 38.
  - **The script.**
    - `save-setting.sh <name> <value>`. It takes exactly these two arguments. It saves one setting and never removes one.
    - The list of names is fixed in the script. Any other name is refused, `CLAUDE_BASE_BRANCH` and `CLAUDE_HOTFIX_MAIN_AUTHORIZED` included: the first decides which branch the guards protect, the second switches off the protection of `main`.

      | Name | Value it takes |
      |---|---|
      | `CLAUDE_STATUS_PAGE`, `CLAUDE_GH_AUTO_DELETE` | `true` or `false` |
      | `CLAUDE_DOCS_DIR`, `CLAUDE_PROJECT_PLANS_DIR`, `CLAUDE_WORKFLOWS_DIR` | a path, as `resolve-config.sh --expect path` accepts it |
      | `CLAUDE_DOCS_PUBLISH` | a target, as `resolve-config.sh --expect publish-target` accepts it |

    - An empty value, or one with a line break, is refused for every name.
    - It makes the new file in a temporary folder first and reads the value back from there with `resolve-config.sh`. It writes the real file only when the value that comes back is the one it was given. So the shape rules stay in `resolve-config.sh` and are not copied.
    - `CLAUDE_WORKFLOWS_DIR` is refused while the repo has a linked worktree. The guards find an open run by this setting (`dae-run-detect.sh`), so a change in the middle of a run would hide that run from them.
    - It finds the main checkout from git, also when run inside a worktree.
    - It sets `env.<name>` in `.claude/settings.local.json` as a string. `resolve-config.sh` does not see a bare `true`.
    - When it adds the first `env` block to the file, it says that this hides the `env` blocks of the wider settings files from the session's environment.
    - It makes the file when there is none, and replaces it in one step, so a stopped run never leaves half a file.
    - It writes nothing and says why when: the file is not valid JSON, `env` is not an object, the file is a link, git does not ignore the file (it could be committed), or there is no git repo.
- **Acceptance:**
  - The bullet has the four choices, the one-run question for map, analyze and chat-only prove runs with its "only for this run" wording, the rule that their answer is never recorded, not in the log either, the rule for which answer goes in the ask file, and the runs that cannot change the repo's settings with the words "not in the repo yet".
  - The bullet names both reads with the source file each one needs, which one wins, that a value from any other file counts as unset, "Yes, for this repo" as the only recommended choice, no recommended mark on the one-run card, that dae does not ask again once a value is set, and that `true` applies to every type of run.
  - Script, on throwaway repos: every other key and value is the same after a write. Run from a worktree, it writes to the main checkout. Each refusal above leaves the file byte for byte as it was. No other file changes.
  - `save-setting.sh` is committed executable (mode 100755), like the other skill scripts. The test calls it by its path, not through `bash`.
  - Each of the six names saves a good value. Each refuses a wrong one: a word that is not `true` or `false`, a web address as a path, a plain word as a publish target, an empty value, a value with a line break.
  - `CLAUDE_BASE_BRANCH`, `CLAUDE_HOTFIX_MAIN_AUTHORIZED`, `CLAUDE_SCRATCH_DIR` and a made-up name are refused, and so is a wrong number of arguments.
  - `CLAUDE_WORKFLOWS_DIR` is saved in a repo with no linked worktree and refused in one that has one.
  - The dae text calls the script only with `CLAUDE_STATUS_PAGE`.
  - After the script writes `true` over a pushed `false`, `resolve-config.sh` gives `true` for the main checkout and `false` for the worktree, each with the source file named in 2.1.
  - With a value only in the made-up home folder's `.claude/settings.json`, the source the script prints is that file, so neither read counts.
  - `tests/neutral-wording.test.sh` passes with 38 names.
- **Test oracle:** new contract tests.
- **Test approach:** `tests/save-setting.test.sh` runs the script and `resolve-config.sh` on throwaway repos with a made-up home folder. Greps for the dae text go in a new section of `tests/dae-asking.test.sh`. Also run `tests/resolve-config-precedence.test.sh`.

### 2.2: Run tabs, overlap warning, old run page removed

- **File scope:** `agent-agnostic/skills/dae/SKILL.md`, `tests/dae-asking.test.sh`
- **Specs:** S3, S4, S5, S7, S10, S15
- **Pattern:** the **Keep the progress page** invariant at `SKILL.md:166`, which this replaces, and its test section at `tests/dae-asking.test.sh:63-70`.
- **What changes:**
  - **Keep the progress page** becomes **Keep the progress table**. The asked / done / open table always lives in the log's `Progress table` section, through `progress-log.sh`, and is updated at every state change. No run makes a page of its own.
  - Where the status page is on, dae also runs the skill's `open` right after the switch step, records the `Status page` section, and runs `update` at the same state changes. Each report to the user gives the page's link.
  - This covers every type of run where the page is on, look-only runs and runs that answer only in chat included. A chat run has no log, so the session keeps the page id itself. It runs `remove` once the answer is given.
  - **A yes for one map, analyze or chat-only prove run** puts a tab on the project's page. When the project has no page yet, dae makes it with `open`. The page stays after the tab goes, empty and ready for the next run that wants one. A chat run has no merge, so the session takes the tab off after it gives the answer. A published run's tab goes at cleanup after the merge, like any other; its log holds only the page id and the run name for that, never the answer.
  - **Overlap warning.** When the planner returns a plan, dae puts the plan's file scopes in `parts[]` and runs `compare` before the plan gate. A live run does this for each new phase. A run that adopts an approved plan does it right after the adoption, before any builder starts. A change to the plan during the run does it again, before the changed work starts. If another run overlaps, dae names the run and the shared parts, before it asks for approval where there is an approval to ask. It is a warning: the user decides, and it never blocks by itself.
  - A run that ends without a merge runs `remove` with no "recently done" line.
  - At **Save unfinished items**, dae adds and updates the `saved/` lines, as 1.2 says.
  - dae gives `open` and `update` the run name. The skill reads the chat name from the session's title (1.2). dae also passes the PR number once there is one. That changes the tab only for a chat with no "|" in its title.
- **Acceptance:**
  - "Keep the progress page" and "Publish it as a Claude artifact page" are gone from `agent-agnostic/skills/`, proved with a control.
  - The text names `Progress table`, `Status page`, the four action names, the moments of the overlap check (before the approval question, after an adoption, after a plan change), the tab name order (chat name after "|", then PR number, then run name), and the no-merge case.
- **Test oracle:** new contract tests. The seven checks of section "3.3 progress page" describe the old behavior and are replaced.
- **Test approach:** greps in `tests/dae-asking.test.sh`. Also run `tests/report-middle-contract.test.sh`, `tests/test-scope-wiring.test.sh`, `tests/spec-format.test.sh`, `tests/review-gates-spec.test.sh` and `tests/push-pr-confirmation.test.sh`, which name dae or the gate skills.

### 2.3: Cleanup hands back the tab; the readme link

- **File scope:** `agent-agnostic/skills/cleanup-merged/SKILL.md`, `agent-agnostic/skills/document-local/SKILL.md`, `agent-agnostic/skills/dae/SKILL.md`, `tests/cleanup-merged-contract.test.sh`, `tests/dae-asking.test.sh`
- **Specs:** S8, S9, S14
- **Pattern:** step 3b of `cleanup-merged` and its hand-back, which this changes in place. `cleanup-merged` is a fork, so the main session does the removal, as with `remote-delete-pending`.
- **What changes:**
  - Step 3b reads the log's `Status page` section before step 4 removes the worktree. When it holds a page id, the envelope and the ledger carry `status-tab-remove-pending: <page id> <run-name>`. The main session then runs the skill's `remove` with a "recently done" line. The page itself stays.
  - `progress-page-delete-pending` is gone.
  - **Readme link.** It sits in `<docs-root>/README.md` (D7). It follows the pushed value only, read in the run's worktree at Record. A PR that changes the pushed value therefore also changes the link.
    - Pushed yes, and this run uses the page: dae gives the documenter the link, and `document-local` adds one line, labelled "Agent work page", to `<docs-root>/README.md` if it is missing.
    - Pushed yes, but this computer says no: the readme is left alone.
    - Pushed no or unset: dae tells the documenter to remove that line if it is there. The page itself is not deleted, because a computer whose local value is yes may still use it. Only the user deletes a page.
    - Runs whose PR may hold only a report or a proof (`analyze`, `prove`) skip this. The next run that updates docs does it.
  - **Nothing else in the repo.** When the pushed value is not yes, dae puts no page link or mention of the page in anything it commits or in the PR text. The run's log is not committed, so it may hold the page id.
- **Acceptance:**
  - Step 3b comes before step 4, names `status-tab-remove-pending`, and says the page stays.
  - The ledger step names it.
  - The old name is gone from `agent-agnostic/skills/`, proved with a control.
  - `document-local` names the readme line, says to add it once, and says when to remove it.
  - The dae text ties the link to the pushed value, never to the value in use, and names the local-only case.
- **Test oracle:** new contract tests.
- **Test approach:** change checks 08b to 08f in `tests/cleanup-merged-contract.test.sh` and add the readme greps to `tests/dae-asking.test.sh`. Also run `tests/docs-outside-root-handoff.test.sh`, `tests/changelog-in-docs.test.sh` and `tests/mark-spec.test.sh`.

### 2.4: The save script runs without a popup

- **File scope:** `agent-specific/claude/settings.json` (one line), `tests/settings-permissions.test.sh`
- **Specs:** S19
- **Before lane 2 starts:** the base sync described in the risks is done, because PR 36 added a line to the same list.
- **Pattern:** the other lines in `permissions.allow` for installed scripts, such as `Bash(~/.claude/hooks/progress-log.sh:*)`.
- **What changes:** one new line in `permissions.allow`: `Bash(~/.claude/skills/dae/scripts/save-setting.sh:*)`. Nothing else in the file.
- **Acceptance:**
  - The line is in `allow` exactly once, and in neither `deny` nor `ask`.
  - The file is valid JSON, and its diff against `main` is that one line, plus a comma if needed.
  - No other line in `allow` covers scripts in a skill's folder.
- **Test oracle:** new contract tests.
- **Test approach:** new checks in `tests/settings-permissions.test.sh`, with its `count_in` helper. Also run `tests/hook-registrations.test.sh` and `tests/sync-install-settings-merge.test.sh`.
- **If you strike this step:** everything else still works. Claude may then ask for permission when the answer is saved.

## Integration

After both lanes merge, in the parent worktree:
- Every action and section name that dae, `cleanup-merged` and `document-local` use exists in the skill as written in "Names both lanes use".
- Run `tests/status-page.test.sh`, `tests/save-setting.test.sh`, `tests/settings-permissions.test.sh`, `tests/dae-asking.test.sh`, `tests/cleanup-merged-contract.test.sh`, `tests/neutral-wording.test.sh` and `tests/agy-port.test.sh`.

At Record, the documenter rewrites the progress-page paragraph at `docs/pipeline.md:288-291`, updates the open question at `docs/known-issues.md:606` (both line numbers as on `main` at 524f5a8), and adds the changelog entry.

## Risks, open questions, decision points

No question is open. Each point below records the user's answers.

**D1. Where the yes or no lives. Answered by the user 12-30-26:** "How about both? A var in claude and claude local". Local overrides pushed, and the repo reflects only the pushed value. The full answer is in the spec.

**D2. What the card offers, and what map and analyze runs do. Answered by the user 12-30-26.** The card: "Four: yes or no, for the repo or just here (Recommended)". The one marked recommended: "Yes, for this repo (Recommended)". The user was not asked about a mark on the one-run card, so it has none. Map and analyze, while neither value is set: "Map and analyze should ask if the user wants one the answer should never be recorded for either and the question should be worded in a way that makes it clear it’s “for that map/analyze“". The question they answered also said that a set value is simply followed, so the plan keeps that. **If a map or analyze run should ask even when a value is set, say so at approval.**

**D3. A "for this repo" answer in a run that cannot change the repo's settings. Answered by the user 12-31-26:** "Allow the tiny PR later (Recommended)". The option they picked: "I ask the hook rebuild session to allow that one line, until then dae tells you "saved here, not in the repo yet"". The small PR itself is what they chose on 12-30-26: "Only the setting, no full process (Recommended)". It is S17 and not in this plan. What refuses it today is in its entry in `unfinished-items.md`.

**D4. A prove run that only answers in chat. Answered by the user 12-30-26:** "Yes, the same (Recommended)", the same as map and analyze.

**D5. A yes for one run when the project has no page yet. Answered by the user 12-30-26:** a, "the project's page, with a tab for this run".

**D6. The first-time setup step (S16). Answered by the user 12-30-26:** "Its own PR, right after the status page (Recommended)". Until it ships, dae asks about the page as written in 2.1. Asked again 01-01-27, the user kept this order and said what setup must cover: "a but i want to make sure setup includes other claude env vars and everything else dae related for a project (set up docs, etc.)". That is saved with S16 in `unfinished-items.md`.

**D8. How the answer is saved. Answered by the user 01-01-27.** About a script for only one setting: "can we not make this process smoother?" They then picked "a": one script that can save six of dae's settings, and the answer saves without a popup. That is 2.1 and 2.4.

**D7. Which readme holds the link. Answered by the user 12-31-26.** The top `README.md` becomes a link to `docs/README.md`: "Yes, as its own small PR per repo (Recommended)". That is S18, not part of this plan. The question said that until then the link sits in `docs/README.md`, so this plan puts it there. Where the two readmes are still separate, the first page GitHub shows does not have the link yet.

What stops a run from saving the local value, from reading the hooks and not tested live:
- Building runs (build, live, docs, sync, diagnose) and published prove runs: no guard stops the script. None would stop a published analyze run either, but the user said its answer is never recorded. `look-only-shell-guard.sh` allows a published run to call scripts in an installed skill's `scripts/` folder.
- Look-only runs that answer only in chat: the same guard refuses the script. None of those runs saves an answer, so the plan does not need the script there.
- All of them can use the page. That guard judges only shell commands, and no hook in `agent-specific/claude/settings.json` matches the artifact tools.

Risks:
- **Untested here:** the page's database, the phone view, and whether a guard refuses the artifact tools. The first live use checks them (Post-landing checks).
- **The script may still prompt or be refused.** The allow line (2.4) should stop the popup. That is not tried yet; the first live use checks it. dae then follows "When saving is refused" in 2.1.
- **The closed shell.** A saved proposal of the hook rebuild (`closed-shell-12-30-26.md`) will let agents run only scripts on a list. When it is built, `save-setting.sh` must be on that list, or dae can no longer save the answer.
- **Another session edits the same settings file.** The hook rebuild session (`rule-file-lock-12-30-26.md`, step 3.1) changes the deny list and the hook entries in `agent-specific/claude/settings.json`. 2.4 changes only the allow list. Whichever PR merges second takes in the other first.
- **Anything can call the script without a popup.** That is why the list is short, leaves out the two settings that protect branches, and refuses a new workflows folder while a run is open.
- **Two of the names do not work from the local file alone yet: `CLAUDE_DOCS_DIR` and `CLAUDE_PROJECT_PLANS_DIR`.** The guards and gates read the docs and plans folders from a run's worktree, where the local settings file does not exist (`scope-writes.sh`, `verify-run-scope.sh`). A value saved only on this computer does not reach those reads. Nothing in this plan saves them. The setup plan must settle it.
- **An extra question for a repo choice.** The change to the pushed settings is listed as guarded, so the user is asked to authorize it at that run's plan gate.
- **`env` blocks hide each other.** A settings file that gains its first `env` block hides the `env` blocks of the wider settings files from the session's own environment (`claude-runtime` rule). dae reads the files, so dae is not affected. Another tool that reads the environment could be. The script says so when it adds the first `env` block.
- **The session's title was read once, from this run.** The app's session tools gave this session's own title ("Agentic", no "|"), and the open Dae Games sessions are titled like `Dae Games | BfMH`. A terminal session was not checked; the fallback covers it.
- **Same folder name.** A page used by only one computer is found by its title. Two projects whose folders have the same name would find the same page.
- **Sessions outside dae** show on the page only if they use the skill.
- **Base sync.** This branch was cut before PR 36 and PR 37. PR 36 changed `agent-agnostic/AGENTS.md`, but not its "Entry points" table, and no other file these steps edit except one line of `tests/neutral-wording.test.sh` far from `BASE_NAMES`. The count there is still 37. PR 37 changed no file these steps edit. PR 36 also added an allow line, which 2.4 needs. So the orchestrator merges `main` into the run's branch through a base-sync lane before it dispatches lane 2. Right after that merge, the planner compares `unfinished-items.md` with `main` (next point). Lane 2's child worktree is cut only after both.
- **Shared lists after the base sync.** PR 36, PR 37 and this run all changed `unfinished-items.md`, which merges by keeping both sides (`proposals/.gitattributes`). A trial merge outside the repo showed a side effect: entries that `main` already removed come back (lane worktree removal, the rule-file checksum, and an old copy of the test-picking script entry). Right after the base sync and before lane 2 is dispatched, the planner compares the file with `main` and removes what came back. The documenters of all three runs edit `docs/known-issues.md` and `docs/changelog`; the base sync settles that.

## Skill mapping

- Lanes 1 and 2: `builder`, with `coder` and `contract-tester`.
- Gates: `review-plan`, `review-code`, `review-pr`, at rigor low.
- Record: `documenter` with `document-local`.
- Publishing: `push-pr`.

## Post-landing checks

Run these after the merge and the install sync. A failure becomes a known-issues entry.
- In a project with no setting, check that dae asks once, that the script saves the answer with no permission popup and no guard refusing it, and that the next run does not ask, before any merge.
- Choose "for this repo" in a build run. Check that the pushed setting and the readme link land in the same PR.
- With no value set, run a docs run and choose "yes, for this repo". Check that dae says the answer is saved on this computer and not in the repo yet, that no second PR opens, and that its PR does not mention the page.
- With no value set, run a map. Check that the question says it is only for that run, that no settings file changes, and that the tab is gone after the answer.
- With only the local value set to yes, check that the page works and that the run's PR does not mention it.
- Check that the page is made, opens on the phone, and shows the overview and the run's tab.
- With two runs open at once, check that both tabs stay correct after both update, and that a shared file is marked and warned about.
- Check that no hook refuses the artifact-tool calls, in a building run and in a chat-only run.
- After a merge, check that cleanup removes the run's tab and adds the "recently done" line.
- With the pushed value set to yes, check that `docs/README.md` holds one link to the page.
- Look in the logs of runs that were open during the install, in this repo and the games repo, for an old `Progress page` section. The new cleanup does not hand that page back. Show the user each one and delete it after their yes.
- In a session titled like `Dae Games | ToB`, check that the tab reads `ToB` before and after the PR opens. In a session with no "|" in its title, check that the tab shows the run name first and the PR number once there is a PR.
