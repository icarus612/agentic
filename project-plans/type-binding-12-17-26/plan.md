# Plan: no building outside the build workflow

> [!WARNING]
> **This plan changes the hook scripts that guard every Claude Code session, and their wiring.**
> - **1.1** `agent-agnostic/hooks/dae-run-detect.sh` (shared helper sourced by `scope-writes.sh`, `parent-tree-guard.sh`, `workflow-diff-check.sh` and `resolve-scratch.sh`) and `agent-agnostic/hooks/resolve-scratch.sh`: new helpers for the per-session run record. The dirty-file snapshot helper moves here from `resolve-scratch.sh`.
> - **1.2** `agent-agnostic/hooks/resolve-type.sh`: one new flag, `--end`. The script still writes no files.
> - **1.3** `agent-specific/claude/hooks/dae-run-record.sh` (new): the only writer of a run record.
> - **2.1** `agent-agnostic/hooks/scope-writes.sh`: denies file writes outside the run's own folders once a session has a run record.
> - **2.2** `agent-agnostic/hooks/look-only-shell-guard.sh` (new): denies shell commands that are not read-only in a look-only run.
> - **3.1** `agent-agnostic/hooks/parent-tree-guard.sh`: also checks the repo's main checkout when a session has a run record.
> - **3.2** `agent-agnostic/hooks/builder-launch-guard.sh`: denies a builder launch until the run's plan is approved. This hook also runs on Antigravity.
> - **4.1** `agent-specific/claude/settings.json` `hooks` block: wires the recorder and the new shell guard.
>
> A mistake here can deny tool calls in every session, not only dae runs. Each changed hook first checks whether the session has a run record, and does nothing more when it has none.

**In plain words**

- When you start a look-only run (map, analyze, prove or disprove, or any run that answers in chat), the session can write only into that run's own report folder. That includes temp folders and the session scratchpad outside the repo.
- In a look-only run, the session can run only read-only shell commands. Python, Node, build tools, package installers and file-writing commands or redirects are refused before they run.
- A look-only run can turn into a build at any time. The session just starts a build type (for example `feature`) the normal way, with no extra question.
- Once a session is in a build run, it can write files only inside that run's own worktrees, not into your main checkout or other folders.
- Shell commands that change your main checkout during a build run are flagged right after they run. Files you had already changed before the run, and the two ignore-file lines the run's own setup adds, are never flagged.
- Builders cannot be launched until you have approved the plan.
- The same rules apply to every type. They are chosen by whether the type builds or only looks, never by the type's name.
- Sessions that never start a dae run see no change. A build run lifts its limits at its last step. A crashed run's limits stay inside that one session and lapse after 12 idle hours.
- Antigravity is left out of this change, and that is written down as a known issue.

## Phase syllabus

- [ ] Phase 1: The run record
  - [ ] 1.1: Run-record helpers                                       (lane 1)
  - [ ] 1.2: `resolve-type.sh --end`                                   (lane 1)
  - [ ] 1.3: Recorder hook                                            (lane 1, after: 1.1, 1.2)
- [ ] Phase 2: Look-only runs cannot build
  - [ ] 2.1: File writes limited to the run's own folders             (lane 2, after: 1.1)
  - [ ] 2.2: Read-only shell list for look-only runs                  (lane 2, after: 1.1)
- [ ] Phase 3: Building only through the build workflow
  - [ ] 3.1: Flag shell changes to the main checkout                  (lane 3, after: 1.1)
  - [ ] 3.2: No builders before plan approval                         (lane 3)
- [ ] Phase 4: Integration
  - [ ] 4.1: Wire the hooks in `settings.json`                        (after: 1.3, 2.1, 2.2, 3.1, 3.2)
  - [ ] 4.2: Every-type test                                          (after: 4.1)
  - [ ] 4.3: Workflow wording and the hooks index                     (after: 4.1)

## Goal & scope

**Goal.** A dae run cannot build outside the build workflow. Look-only runs cannot build at all. They can switch to a build type, and from then on building happens only inside that run's worktrees, after plan approval, through builders. The same check holds for every type in `workflows.yaml`.

**History.**
- At the first plan gate the user said they never asked for "a run should stick to its type". Their ask: "a run shouldn't be able to build willy-nilly without going through the proper channels and using the proper fucking build workflow ... maps should be able to switch and become a build, but when it does that it needs to be forced to run through the proper build workflow." This rewrite holds to that ask. It cut the first draft's type-sticking machinery:
  - the lock that forced the session to read its workflow file first;
  - the waiting state after a typed `/dae`;
  - agent and skill limits by type;
  - a user question to end a run;
  - the audit fixes for the chat scratch marker (M1) and `workflow-diff-check.sh` (M2).
- After review round 3 a cut-down version was written by mistake. The user corrected it: "There should be no fucking slimmer form just fucking build the fucking thing. Once it's done, we will do a fucking audit." Their remark that dae is over-complicated asks for a separate audit later, not a smaller plan. This is the full plan again. It changes only one thing from round 3: the fix for the round-3 blocking finding, in 3.1.

**In scope.**
- A per-session run record, written by a hook from the output of `resolve-type.sh`.
- Extending `scope-writes.sh` (file writes) and `parent-tree-guard.sh` (shell changes to the repo) to use the record when no worktree is involved.
- One new small shell guard for look-only runs.
- An approved-plan check in `builder-launch-guard.sh`.

**Out of scope.**
- Shell commands in a building run that write outside the repo, such as a script writing to `/tmp`. Builders must run arbitrary build commands, so this cannot be checked by command text; it stays a known issue.
- Making shell-side checks block before a command runs in building runs (audit D3).
- Sessions that never run `resolve-type.sh`.
- Antigravity. The shared hooks keep its tests green; it gets no run records.
- The audit of dae's size, which the user asked for as a separate request after this lands.

**Not planned:** S2, S8, S10, S11 are dropped after the plan-gate scope correction (spec Rounds).

Nothing is superseded: `proposals/` holds no other plan on this subject.

## Stack & MAJOR versions

- Bash hook scripts with inline `python3` for JSON and shell parsing, as `lane-artifact-shell-guard.sh` does. No package manifest covers `agent-agnostic/hooks/`.
- `python3` standard library only. No `jq` in hooks: see the "No jq dependency" note in `resolve-config.sh`'s header.
- Claude Code 2.1.352 is installed (`claude --version`, 12-17-26). The hook `onFailure: "block"` setting needs 2.1.295 or later (hooks reference, code.claude.com/docs/en/hooks).
- Tests are plain `tests/*.test.sh` files, each run with `bash`.

## Conventions to enforce

- Edit only this repo, never `~/.claude/` (`.claude/rules/source-push-sync.md`).
- A hook that needs one tool's payload lives in that tool's folder (`AGENTS.md`, Hooks). The recorder reads Claude's Bash `tool_response`, so it is Claude-only.
- No new `CLAUDE_*` name under `agent-agnostic/` (`tests/neutral-wording.test.sh`, its `BASE_NAMES` list). The 12-hour idle limit is a shell constant.
- Shared files under `agent-agnostic/` use neutral tool words; `tests/neutral-wording.test.sh` checks this.
- No rule keys off a type name. "Look-only" means the resolved pipeline is `report` or `proof`; everything else is "building".
- `resolve-type.sh` stays pure: no file writes (its header).
- Guards wrap in `guard-run.sh` in `settings.json` and carry an explicit `timeout` (`tests/hook-registrations.test.sh`).
- A guard denies with exit 2 and a stderr line that names itself and says what to do instead, never a way around it.
- Few code comments (`minimal-code-comments`).
- Builders run no tests; they list test files as `skipped:` and the orchestrator runs them (`test-scope`).
- No attribution trailers of any kind in commits or PR text.
- If a guard or permission denies a builder's command, stop and report it; never reword around it.
- Keep the other project's name, PR numbers, transcript ids and local paths out of every file, fixture and commit.

## What the code does today

- `resolve-type.sh` prints `KEY=value` lines and exits. Nothing records them.
- `scope-writes.sh` does nothing unless a dae parent worktree, lane child or main-checkout marker sits above the write target. When `find_parent_worktree` and `find_lane_root` both fail, it exits 0. Writes to `/tmp`, a scratchpad, or a main checkout with no marker are never checked.
- `parent-tree-guard.sh` checks `git status` of that same worktree after a shell call (`scan_root`). It does nothing when no worktree or marker is found.
- A chat run's only fence is the main-checkout marker that `resolve-scratch.sh` seeds. A run that never calls `resolve-scratch.sh` has no fence.
- `workflow-setup.sh` appends to the MAIN checkout's `.gitignore` when the entries are missing:
  - a blank line, the comment `# dae-pipeline worktrees (workflow-setup.sh)` and the workflows-dir entry `<rel>/`;
  - a blank line, the comment `# dae-pipeline run dirs, inside each worktree (workflow-setup.sh)` and `.artifacts/`.

  It does this in its "gitignore the workflows dir" and "gitignore the run dir" blocks.
- `builder-launch-guard.sh` checks only that a builder prompt in a build run carries `lane-id:` and `run-dir:` lines. It does not check that the plan was approved.
- Plans are approved by `plan-lifecycle.sh promote`, which moves the proposal to `<plans-dir>/<slug>/plan.md`. `build.md`, `live.md` and `diagnose.md` all promote before any builder.
- No builder launches after a plan is archived:
  - `push-pr --stage finalize` runs its refusal checks (step 1a "behind its base" and step 1c "base moved past the review") before its archive step (2b);
  - the race-window base-sync lane launches only after such a refusal, so before archiving;
  - after a successful finalize nothing launches a builder, because `SKILL.md`'s Ship bullet says the plan is closed and later changes are new work.
- Hook payloads carry `session_id`, and a subagent's payload carries its parent session's `session_id`. Observed on 2.1.352 on 12-17-26: this planner subagent's shell calls were recorded under the main session's id by `guard-run.sh`. The docs do not state it (assumption A1).
- `guard-run.sh` keeps per-session state under `${XDG_RUNTIME_DIR:-/tmp}/claude-guard-audit/<session_id>/`. The run record follows that pattern.

**The reported failure, checked.** A session ran `resolve-type.sh --type map`. It never read `report.md` and never ran `resolve-scratch.sh`. It then ran more than a dozen `python3` scripts in a session scratchpad under `/tmp`, wrote one script there with the Write tool, and viewed the images they made. No hook fired, because no worktree or marker sat above any target. Under this plan, the shell guard refuses every `python3` call, and `scope-writes.sh` refuses the Write. Later the same session ran `resolve-type.sh --type feature` and went through the build workflow; that switch stays allowed.

## The design

**Run record.**
- One file per session, `${XDG_RUNTIME_DIR:-/tmp}/dae-run/<session_id>`, in a folder with mode 700. It holds the `KEY=value` lines `resolve-type.sh` printed, plus:
  - `MODE=look-only|building`;
  - `SCRATCHDIR=` once known;
  - `WORKTREE=` once known;
  - `REPO=`, the main checkout the session was in.
- Beside it, `<session_id>.baseline` lists, from the moment the type resolved:
  - the main checkout's dirty files (content hash and path);
  - one line `gitignore-stripped <hash>`: the hash of the main checkout's `.gitignore` with the setup lines (listed in 3.1) removed.
- A record idle for more than 12 hours reads as absent and is removed.
- A `session_id` that is not `^[A-Za-z0-9_-]{1,128}$` means no record.

**Recorder** (`dae-run-record.sh`, Claude-only, `PostToolUse` on Bash, main conversation only):
- A command that is exactly one `resolve-type.sh` call, whose output holds `TYPE=` and `PIPELINE=`, writes a new record. It replaces any old one; that is the switch. It also takes a new baseline.
- A single `resolve-scratch.sh --slug` call stores `SCRATCHDIR`.
- A single `workflow-setup.sh` call stores `WORKTREE` (from its `RUNDIR:` line).
- `resolve-type.sh --end` (`END=1`) removes a building record that has a `WORKTREE`. It leaves a look-only record in place, so a look-only run can only switch, not drop its limits.

**Who checks what.**

| Mode | File writes (`scope-writes.sh`) | Shell (`look-only-shell-guard.sh`, `parent-tree-guard.sh`) | Builders (`builder-launch-guard.sh`) |
|---|---|---|---|
| no record | unchanged | unchanged | approved plan required inside a build run |
| look-only, chat | only `SCRATCHDIR` and the harness memory folder | read-only list, before the command runs | not possible: no run worktree with an approved plan |
| look-only, published | only inside its run worktree (existing rules) and the memory folder | read-only list plus `git`, `gh` and installed dae scripts | same as above |
| building | only inside its run worktrees (existing rules), the harness temp folder, the memory folder | any command; changes to the main checkout are flagged right after it runs, except baseline files and setup's own `.gitignore` lines | approved plan required |
| any | the record store: always denied | a command naming the record store: denied unless read-only | |

**Why a record is needed at all:** look-only runs have no worktree, so without a per-session note there is nothing for a hook to recognize, and the reported failure happened exactly there.

## Per-type answer

The question for every row of `workflows.yaml`: can it change files, where, and what stops it elsewhere. Mode comes from the pipeline.

| Type | Pipeline | Ship | Mode | Can change files | Stopped elsewhere by |
|---|---|---|---|---|---|
| `feature`, `bugfix`, `hotfix`, `migration`, `rework` | build | publish | building | builders in lane worktrees, after plan approval | write hook, main-checkout check, approved-plan check; outside-repo shell writes are a known issue |
| `live` | live | publish | building | as above | as above |
| `diagnose` | plan | publish | building | builders after the pick gate approves | as above |
| `sync` | plan | publish | building | planner and documenter in its worktree | as above |
| `document` | docs | publish | building | documenter in its worktree, docs root only | as above |
| `map` | report | chat (default) or publish | look-only | its report folder only | write hook and read-only shell list, before the call |
| `analyze` | report | publish (default) or chat | look-only | its report folder; published: the documenter writes `reports/` | as `map`; published runs also by the PR gate's "only `reports/` changed" rule |
| `prove` (alias `disprove`) | proof | publish (default) or chat | look-only | its proof folder; published: the documenter writes `proofs/` | as `analyze`, with `proofs/` |

## Phase 1: The run record

### 1.1: Run-record helpers

- **File scope:** `agent-agnostic/hooks/dae-run-detect.sh`, `agent-agnostic/hooks/resolve-scratch.sh`, `tests/dae-run-record-helpers.test.sh` (new).
- **Specs:** S1, S7, S9, S12
- **Pattern to follow:** the existing `dae_*` helpers in `dae-run-detect.sh` (small functions, failures return non-zero, no `set -e`); the per-session folder and pruning in `guard-run.sh`; `seed_baseline` in `resolve-scratch.sh`.
- **Acceptance criteria:**
  - These functions (names are the contract):
    - `dae_run_path <session_id>` prints the record path, or fails on an invalid id.
    - `dae_run_read <session_id>` prints a live record's lines. It fails when the record is absent, unreadable, or idle past 12 hours; an idle record is removed with its baseline.
    - `dae_run_write <session_id>` writes stdin atomically (temp file plus `mv` in the same folder) and creates the folder with mode 700.
    - `dae_run_get <key>` reads one key from stdin.
    - `dae_run_touch <session_id>` and `dae_run_clear <session_id>`.
    - `dae_run_mode <pipeline>` prints `look-only` for `report` and `proof`, else `building`.
    - `dae_seed_baseline <repo-root> <file>` is moved from `resolve-scratch.sh`, which now calls it.
    - `dae_baseline_has <file> <hash> <abs-path>`.
    - `dae_gitignore_stripped_hash <repo-root>` hashes the root `.gitignore` after removing every blank line, the two `# dae-pipeline … (workflow-setup.sh)` comment lines, the line `.artifacts/`, and the line `<rel>/`, where `<rel>` is the workflows dir relative to the root (from `dae_workflows_dir`). A missing file hashes as the empty file.
  - The run record's baseline file gets one `gitignore-stripped <hash>` line from `dae_gitignore_stripped_hash`. The scratch baseline that `resolve-scratch.sh` writes is unchanged.
  - One constant, `DAE_RUN_IDLE_MIN=720`.
  - The store root is `${XDG_RUNTIME_DIR:-/tmp}/dae-run`. An id with `/`, `..`, spaces, or over 128 characters is rejected.
  - Sourcing the file still defines every existing function unchanged.
  - `tests/resolve-scratch-marker.test.sh`, `tests/resolve-scratch.test.sh`, `tests/parent-tree-guard.test.sh` and `tests/scope-writes.test.sh` pass.
- **Test approach:** source the helper with `XDG_RUNTIME_DIR` in a temp folder. Cases:
  - write then read;
  - invalid ids;
  - idle expiry, by setting the file time back with `touch -d`;
  - no temp file left behind;
  - both modes;
  - a baseline seeded from a temp repo that already has dirty and untracked files;
  - `dae_gitignore_stripped_hash` before and after appending exactly the setup lines (equal), and after also adding one other line (different).
- **Test oracle:** `new contract tests`; `existing suite` for the moved snapshot helper.

### 1.2: `resolve-type.sh --end`

- **File scope:** `agent-agnostic/hooks/resolve-type.sh`, `tests/resolve-type.test.sh`.
- **Specs:** S7
- **Pattern to follow:** the flag table and `resolve_flag()` in `resolve-type.sh`; the `--pipeline` special case.
- **Acceptance criteria:** `--end` alone prints exactly `END=1` and exits 0. With any type or other flag it exits 1 with a plain error. `--e` stays an unknown flag (the bracket-minimum rule in `dae/SKILL.md` "Flags"). It writes no file. Existing cases pass.
- **Test approach:** cases for `--end` alone, `--end` with a type, `--end` with `--ship`, and `--e`.
- **Test oracle:** `new contract tests` for `--end`; `existing suite` for the rest.

### 1.3: Recorder hook

- **File scope:** `agent-specific/claude/hooks/dae-run-record.sh` (new, executable), `tests/dae-run-record.test.sh` (new).
- **Specs:** S1, S7, S9, S12
- **Pattern to follow:** `agent-specific/claude/hooks/lane-bind-on-launch.sh` and `confirm-record.sh` (inline `python3` payload parsing, `tool_response` read, payloads with `agent_id` ignored, fail open). It sources `dae-run-detect.sh` from its own folder, as the installed layout puts both in `~/.claude/hooks/`.
- **Acceptance criteria:**
  - Behaviour is the recorder list in "The design".
  - A record is written only when all of these hold:
    - there is no `agent_id`;
    - `tool_name` is `Bash`;
    - the command is one `resolve-type.sh` call (any path prefix, exact base name, no `;`, `|`, `&`, `$(`, backtick or newline);
    - its stdout holds `TYPE=` and `PIPELINE=` lines.
  - `echo TYPE=feature`, `cat out.txt`, `x; resolve-type.sh …` and a subagent's call write nothing.
  - `REPO` is the main checkout of the payload's `cwd` (via `--git-common-dir`). The baseline is seeded there. Outside a git repo there is no `REPO` and no baseline.
  - Shell output shape (assumption A5):
    - stdout is read from `tool_response.stdout` when that is a string, or from `tool_response` itself when that is a string;
    - any other shape writes nothing;
    - if the command was a single `resolve-type.sh` call but no stdout was found, the hook exits 1 with `dae-run-record: no stdout in the Bash tool_response; run not recorded`, so the miss shows as a non-blocking hook error.
  - It never exits 2 and never prints to stdout.
- **Test approach:** JSON payloads on stdin, `XDG_RUNTIME_DIR` in a temp folder, real `resolve-type.sh` output from the repo copy.
  - The Bash fixture uses the A5 shape: a `tool_response` object with `stdout`, `stderr`, `interrupted` and `isImage`. A builder cannot capture a live payload without wiring a new hook, so the post-landing check proves a real run records.
  - Starting states: a temp repo with dirty files and no worktree; an existing look-only record (a switch to a build type replaces it); a building record with and without `WORKTREE` (`--end`).
  - The forging cases above, a subagent payload, a string `tool_response`, a missing `stdout`, and a non-string `stdout`.
  - Scripts are staged into one temp hooks folder, as `tests/lane-bind-on-launch.test.sh` does.
- **Test oracle:** `new contract tests`.

## Phase 2: Look-only runs cannot build

### 2.1: File writes limited to the run's own folders

- **File scope:** `agent-agnostic/hooks/scope-writes.sh`, `tests/scope-writes-run-record.test.sh` (new).
- **Specs:** S3, S6, S9, S12
- **Pattern to follow:** the existing role branches in `scope-writes.sh` and its deny-message style.
- **Acceptance criteria:**
  - Writes to the record store (`${XDG_RUNTIME_DIR:-/tmp}/dae-run/`) are denied in every session, with or without a record.
  - Today's worktree logic runs first and is unchanged. Only where it exits 0 today, because no run root was found above the target, does the new check run.
  - The new check reads `session_id` with bash. If `dae_run_read` fails, it exits 0 at once, as today, without starting `python3`.
  - With a record, the target is resolved with `realpath -m` and allowed only when it is inside:
    - **look-only:** `SCRATCHDIR`, or the harness memory folder (`<HOME>/.claude/projects/*/memory/`);
    - **building:** the harness temp folder `${TMPDIR:-/tmp}/claude-<uid>/` (assumption A3), or the memory folder.
  - Everything else is denied: the main checkout, other repos, `/tmp`, home.
  - Targets inside a run worktree never reach this check; the existing role rules keep deciding there.
  - The deny message names `scope-writes` and the run's `TYPE`, and gives the next step:
    - **look-only:** "this run only looks. To write its report, get the report folder from `resolve-scratch.sh --slug <slug>` first. To change other files, start a build type through `resolve-type.sh` and follow its workflow."
    - **building:** "build inside the run's worktree through its builders."
  - On every judged call it runs `dae_run_touch`.
  - Every existing case in `tests/scope-writes.test.sh` passes.
- **Test approach:** payload-driven. Starting states:
  - a temp repo with pre-existing dirty files and no worktree;
  - a real parent worktree and lane child made with `workflow-setup.sh` in a temp repo;
  - a fake harness scratchpad outside any repo.

  Cases: each mode × (scratch folder, memory folder, harness temp, main checkout file, `/tmp/x`, a `..` escape, a worktree file); a look-only record before `SCRATCHDIR` is known (denied, message names `resolve-scratch.sh --slug`); and a no-record run that must behave exactly as today.
- **Test oracle:** `new contract tests`; `existing suite` for the rest.

### 2.2: Read-only shell list for look-only runs

- **File scope:** `agent-agnostic/hooks/look-only-shell-guard.sh` (new, executable), `tests/look-only-shell-guard.test.sh` (new).
- **Specs:** S4, S9
- **Why a new file:** no existing shell guard knows about run records, and `lane-artifact-shell-guard.sh` already guards lane files and is over 400 lines; a second job there would make both harder to read.
- **Pattern to follow:** `lane-artifact-shell-guard.sh`'s `read_only()` (`shlex` with `punctuation_chars`, newline as separator) and its `INTERPRETERS` set.
- **Acceptance criteria:**
  - Fast path: read `session_id` with bash. With no record, exit 0 at once, unless the command names the record store.
  - It judges only look-only records. A command naming the record store is denied in every session unless every segment is read-only.
  - Every segment between `;`, `&&`, `||`, `|` and newlines must pass, and so must every `$(…)` and backtick body. A heredoc body is data; the command it feeds must pass.
  - Allowed first words: `cd pushd popd cat head tail less wc ls stat file grep egrep fgrep rg ugrep diff cmp sha256sum sort uniq cut tr basename dirname realpath readlink pwd echo printf true test [ [[ date id which`.
  - Allowed with limits:
    - `sed` only with `-n`;
    - `find` without `-exec`, `-execdir`, `-ok`, `-okdir`, `-delete`, `-fprint`, `-fprint0`, `-fprintf`, `-fls`;
    - `sort` without `-o`/`--output`;
    - `git` only with `log show diff status rev-parse ls-files grep blame merge-base cat-file for-each-ref worktree list`, plus `git branch` with `--show-current` or `--list` only, and `git symbolic-ref` in the one-argument read form only (`git symbolic-ref [-q] [--short] <name>`);
    - the dae scripts `resolve-type.sh`, `resolve-config.sh`, `resolve-anchor.sh` and `resolve-scratch.sh` by base name.
  - `cd`, `pushd` and `popd` pass as segments. `cd <dir> && git log` is allowed; `cd <dir> && python3 …` is denied.
  - Chat run with a rigor phase above `low`: also `git worktree add --detach <SCRATCHDIR>/snapshot HEAD` and `git worktree remove <SCRATCHDIR>/snapshot` (the `report.md` stage 1 snapshot).
  - Published look-only run: also any `git` and `gh` command, and any script under `~/.claude/hooks/`, `~/.claude/skills/*/scripts/`, or a project's `.claude/` copy of those. Interpreters stay denied.
  - Write and exec flags of listed tools are denied:
    - `sed`: any `-i`/`--in-place` form (`-i`, `-i.bak`, `-ni`, `-Ei`); a script holding a `w`, `W` or `e` command, or `s` with the `e` or `w` flag; a script it cannot read with confidence.
    - `git` (outside the published allowance): `--output`/`--output=`, `--ext-diff`, `--textconv`, `-c` before the subcommand, `--exec-path`, `git grep -O`/`--open-files-in-pager`. `-C` is allowed.
    - `rg`: `--pre`, `--pre-glob`. `ugrep`: `--filter`.
    - `sort`: `-o`, `--output`, `--compress-program`.
    - `less`: `-o`, `-O`, `--log-file`.
  - Denied always in look-only runs:
    - interpreters (`python python3 perl node ruby bash sh zsh`);
    - `env`, `xargs`, `eval`, `exec`, `source`, `.`;
    - a `>`, `>>` or `&>` whose target is not `/dev/null` or inside `SCRATCHDIR`;
    - `tee` to anything but `SCRATCHDIR`;
    - a `shlex` parse error.
  - The deny message names `look-only-shell-guard` and the run's `TYPE`, and says: "this run only looks. Its report goes in the folder from `resolve-scratch.sh --slug <slug>`. To build, start a build type through `resolve-type.sh` and follow its workflow."
- **Test approach:** a table of command strings for each state (no record, look-only chat, look-only published, building).
  - The reported shapes, with made-up paths, all denied:
    - `cd <scratchpad>/shift && python3 -I - <<'EOF' … EOF`;
    - `python3 -c "…"`;
    - `cat > <scratchpad>/x.md <<'E'`;
    - a pipe into `sh`;
    - `$(python3 …)` inside `echo`;
    - `pnpm install`;
    - `git commit` at chat.
  - Flag cases, all denied: `sed -i 's/a/b/' f`, `sed -ni p f`, `sed -n 'w out' f`, `sed -n '1e date' f`, `sed -n 's/a/b/e' f`, `sed -n 's/a/b/w out' f`, `git diff --output=out`, `git log --output out`, `git -c core.pager=sh log`, `git show --ext-diff`, `rg --pre cat x`, `ugrep --filter='*:cat' x`, `find . -fprint out`, `sort -o out f`, `git branch tmp`, `git symbolic-ref HEAD refs/heads/tmp`.
  - Allowed: `cd <repo> && git log --oneline -5`, `cd <dir> && grep -rn x .`, `sed -n '1,20p' f`, `git -C <repo> diff --stat`, `rg -n x`, `[ -f x ] && cat x`, `git branch --show-current`, `git branch --list`, `git symbolic-ref --short HEAD`, a redirect into `SCRATCHDIR`, and `git commit` in a published look-only run.
  - Every case with no record or a building record exits 0, except store-naming writes.
- **Test oracle:** `new contract tests`.

## Phase 3: Building only through the build workflow

### 3.1: Flag shell changes to the main checkout

- **File scope:** `agent-agnostic/hooks/parent-tree-guard.sh`, `tests/parent-tree-guard-run-record.test.sh` (new).
- **Specs:** S12, S16
- **Pattern to follow:** `scan_root` and `baseline_covers` in `parent-tree-guard.sh` (`#23`'s baseline), and its deny report.
- **Acceptance criteria:**
  - When the session has a record with a `REPO`, the hook also scans that main checkout's `git status --porcelain -uall` after each shell call and at Stop.
  - A changed path is reported (exit 2) unless one of these holds:
    - it is in the record's baseline with the same hash;
    - it is inside `.artifacts/` (a chat run's scratch folder lives there and is git-ignored, so it does not show anyway);
    - it is the root `.gitignore` and `dae_gitignore_stripped_hash` of the main checkout equals the baseline's `gitignore-stripped` hash. That is, the only changes since the type resolved are the blank lines, comments and entries `workflow-setup.sh` appends. This is the round-3 blocking fix. Comparing a hash that ignores those lines was chosen over re-seeding the baseline after setup, because the recorder and this hook run on the same `workflow-setup.sh` call with no fixed order, so a re-seed could lose that race.
  - The message names `parent-tree-guard` and the run's `TYPE`, and says the change landed outside the run's worktree: revert it and build through the run's builders.
  - The existing worktree and marker scan is unchanged. With no record the hook behaves exactly as today. The `stop_hook_active` early exit is unchanged.
  - Files dirty before the type resolved are never reported (S12). A baseline file that changes again later is reported. A `.gitignore` that gets any other line besides setup's is reported.
  - Every existing case in `tests/parent-tree-guard.test.sh` passes.
- **Test approach:** starting states:
  - a temp main checkout with dirty and untracked files before the record exists, and a `.gitignore` that lacks both the workflows-dir and `.artifacts/` entries;
  - the record seeded through the recorder from real `resolve-type.sh` output, then a real `workflow-setup.sh` run against that repo.

  Expectations:
  - after setup, the hook reports nothing: setup's `.gitignore` append is not flagged;
  - then a shell call that creates one new file and edits one baseline file: both are reported, the pre-existing ones are not;
  - a `.gitignore` with an extra unrelated line is reported;
  - no record behaves as today;
  - a record whose `REPO` is a different repo.
- **Test oracle:** `new contract tests`; `existing suite` for the rest.

### 3.2: No builders before plan approval

- **File scope:** `agent-agnostic/hooks/builder-launch-guard.sh`, `tests/builder-launch-guard.test.sh`, `tests/agy-port.test.sh` (fixture only: its "allows valid builder launch" case gains a promoted plan).
- **Specs:** S5, S14
- **Pattern to follow:** the existing checks in `builder-launch-guard.sh` (its `problems` list).
- **Acceptance criteria:**
  - Inside a build run, a builder launch is also refused unless the run's parent worktree (the folder above `run-dir`) holds at least one `<plans-dir>/<name>/plan.md` whose `<name>` is not `proposals` or `completed`. `<plans-dir>` is resolved with `resolve-config.sh CLAUDE_PROJECT_PLANS_DIR --default /project-plans/ --root <parent>`.
  - The refusal adds the problem "no approved plan in this run: approve the plan first (`plan-lifecycle.sh promote`)".
  - Outside a build run, behaviour is unchanged.
  - An archived plan does not count as approved. No builder launches after archiving (see "What the code does today": finalize's refusal checks run before its archive step, and nothing launches after a successful finalize).
- **Test approach:** add cases for a run with only a proposal (refused), with a promoted plan (allowed), and with only a completed plan (refused). Update the Antigravity fixture as above.
- **Test oracle:** `new contract tests`; `existing suite` for the rest.

## Phase 4: Integration

### 4.1: Wire the hooks in `settings.json`

- **File scope:** `agent-specific/claude/settings.json` (`hooks` block only), `tests/hook-registrations.test.sh`.
- **Specs:** S1, S4, S14
- **Pattern to follow:** the existing `guard-run.sh`-wrapped `PreToolUse` Bash entries and the `PostToolUse` Bash group.
- **Acceptance criteria:**
  - `guard-run.sh ~/.claude/hooks/look-only-shell-guard.sh`, with timeout 30 and `"onFailure": "block"` (user decision 2), is added to `PreToolUse` `Bash`.
  - `~/.claude/hooks/dae-run-record.sh`, with timeout 30, is added to `PostToolUse` `Bash`.
  - `scope-writes.sh`, `parent-tree-guard.sh` and `builder-launch-guard.sh` are already wired; their entries do not change.
  - No other entry changes. The table in `tests/hook-registrations.test.sh` lists the new rows and passes.
  - Antigravity's `hooks.json` is not changed.
- **Test approach:** extend the table; run with `tests/settings-permissions.test.sh`.
- **Test oracle:** `existing suite`, with new rows.

### 4.2: Every-type test

- **File scope:** `tests/dae-run-matrix.test.sh` (new).
- **Specs:** S15, S1, S3, S6
- **Pattern to follow:** `tests/resolve-type.test.sh` (runs the real script on the real `workflows.yaml`).
- **Acceptance criteria:**
  - It reads every type and every `ship` value of its row from `agent-agnostic/skills/dae/workflows.yaml`, so a new row is covered with no test edit.
  - For each, it runs the real `resolve-type.sh`, feeds its output through the real recorder as a main-conversation payload, then checks through the real hooks:
    - **look-only rows:** a scratchpad Write and a `python3` command are denied, and a write in `SCRATCHDIR` and a `grep` are allowed;
    - **building rows:** a main-checkout Write is denied, and a harness-temp Write is allowed.
  - It switches one look-only row to `feature` and checks that the building rules now apply.
  - It fails if it found zero types (positive control).
- **Test approach:** a temp repo with dirty files and a temp `XDG_RUNTIME_DIR`.
- **Test oracle:** `new contract tests`.

### 4.3: Workflow wording and the hooks index

- **File scope:** `agent-agnostic/skills/dae/SKILL.md`, `agent-agnostic/skills/dae/report.md`, `agent-agnostic/skills/dae/prove.md`, `agent-agnostic/AGENTS.md`, `agent-specific/claude/rules/claude-runtime.md`.
- **Specs:** S7, S13
- **Pattern to follow:** `SKILL.md`'s "Type resolution" section and its Ship bullet under "Shared stages"; the hooks list in `agent-agnostic/AGENTS.md`.
- **Acceptance criteria:**
  - `SKILL.md` "Type resolution" gains one short paragraph. After `resolve-type.sh` exits 0, hooks hold the session to its mode:
    - a look-only run writes only its report folder (from `resolve-scratch.sh --slug`) and runs only read-only commands;
    - a building run writes only inside its worktrees and launches builders only after plan approval;
    - to build from a look-only run, run `resolve-type.sh` with a build type and follow that workflow.
  - `SKILL.md` Ship: the run's last step is `resolve-type.sh --end`, after `push-pr --stage finalize` reports.
  - `report.md` and `prove.md` Notes: the "stop and recommend a build run" line also says the switch is `resolve-type.sh` with a build type, then that type's full workflow.
  - `AGENTS.md` lists `look-only-shell-guard.sh` among wired hooks and the new `dae_run_*` helpers under `dae-run-detect.sh`. `claude-runtime.md` names `dae-run-record.sh` under Claude-only facts.
  - `tests/neutral-wording.test.sh`, `tests/report-middle-contract.test.sh` and `tests/dae-spec-wiring.test.sh` pass.
- **Test approach:** run the three named suites.
- **Test oracle:** `existing suite`.

## Lanes

- **Lane 1** (1.1, 1.2, 1.3): the run record.
- **Lane 2** (2.1, 2.2): look-only limits. Starts after 1.1.
- **Lane 3** (3.1, 3.2): building only through the workflow. 3.2 can start at once; 3.1 waits for 1.1.
- Phase 4 is serial. 4.1 owns the one shared file, `settings.json`.

Lane file scopes do not overlap. Lanes 2 and 3 source `dae-run-detect.sh`, but only lane 1 edits it.

## Risks, open questions, decision points

### Decided by the user (plan gate, 12-17-26)

1. **After a look-only run finishes, what is the same chat allowed to do?** Decided: **stay look-only** until a build run starts or 12 idle hours pass (the recommended choice). A finished map can never drift into building; a later fix in the same chat needs a build run or a new chat. The rejected choice was going back to normal once the answer is given.
2. **If the new shell check is slow or crashes, should the command go through?** Decided: **block it** (the recommended choice). 4.1 therefore sets `"onFailure": "block"` on the look-only shell guard. Sessions with no dae run never reach the slow part. The rejected choice was letting it through, as the other guards do.
3. **Hook edits:** the user authorized this plan's changes to the guard hooks and their wiring.
4. **Privacy of the spec:** the user chose to redact the Ask of record's personal-name token and the other project's work details (see the spec's Rounds).

Settled here, with reasons:
- The idle limit is 12 hours: long enough for slow runs, short enough that a crash clears the same day.
- Writes to the memory folder are allowed in look-only runs, because memory is the harness's own feature, not a deliverable.
- The shell list is strict. Even read-only `python3` use is refused in a look-only run; switching to a build type is the way to use it.
- Antigravity is left out. Its subagents carry their own conversation id (see where `agy-hook-adapter.sh` reads `rootConversationId`), so a session record would not reach them.

### Risks

- A wrong check can deny calls in every session. Mitigation: every changed hook does nothing more when the session has no record, and the tests cover that path for every tool.
- Subagents of a run share its record (assumption A1). That is intended, but an unrelated subagent started inside a run is held to the run's rules too.
- 3.1 scans the main checkout on every shell call in a building run. If you edit that checkout yourself in another window during a run, your new edits are flagged in the session.
- A run dropped at the plan gate already has a worktree, so `resolve-type.sh --end` can clear it. If the session forgets, the main checkout stays write-limited for that session until 12 idle hours pass.
- Published look-only runs allow any `git`, `gh` and installed dae script. A publish step that needs something else would be refused; the post-landing check covers one published run.

### Assumptions not yet verified

- **A1.** A subagent's hook payload carries the parent session's `session_id`. Observed on 2.1.352; not documented.
- **A3.** The harness temp folder is `${TMPDIR:-/tmp}/claude-<uid>/` (observed on this machine). It is harness-internal and may change.
- **A4.** `PostToolUse` fires only for a shell call that exited 0, so a failed `resolve-type.sh` never records. The recorder also requires `TYPE=` and `PIPELINE=`, so if this is wrong nothing is recorded.
- **A5.** A Bash `PostToolUse` payload's `tool_response` is an object whose `stdout` field holds the output. Evidence: the hooks reference lists `stdout`, `stderr`, `interrupted` and `isImage`, and a Bash result in a 2.1.352 session transcript has keys `interrupted`, `isImage`, `noOutputExpected`, `stderr` and `stdout`. No live payload was captured.

### Known issues to record at Record

The documenter adds these to `docs/known-issues.md`, each with what would close it:

- A session that never runs `resolve-type.sh` has no record and no new limits.
- In a building run, shell commands can write outside the repo, for example a script writing to `/tmp`. In-repo shell changes are caught only after they ran (audit D3).
- The look-only shell list works on command text; an allowed tool with a write or exec flag not named in 2.2 can slip through.
- Subagent coverage depends on A1.
- Antigravity sessions get no run record.
- A building run can drop its own record with `resolve-type.sh --end` once its worktree exists.
- A reboot clears `XDG_RUNTIME_DIR`, which drops every record (it fails open to "no record").
- The chat scratch marker can stay armed after a crash, and `workflow-diff-check.sh` arms on it and assumes `main` (audit M1, M2). This plan does not change them.

## Skill mapping

| Work | Who |
|---|---|
| 1.1, 1.2, 1.3 | `builder` lane 1, with `coder` and `contract-tester` |
| 2.1, 2.2 | `builder` lane 2 |
| 3.1, 3.2 | `builder` lane 3 |
| 4.1, 4.2, 4.3 | one `builder` lane after lanes 1 to 3 merge |
| Running the named tests, affected-only | the orchestrator |
| `docs/pipeline.md` (the per-type table), `docs/known-issues.md`, changelog | `documenter`, at Record |
| Gates | `review-plan`, `review-code`, `review-pr` |

## Post-landing checks

- After merge and `sync-install.sh`, in a new session, run `/dae --type map` on a small question.
  - Confirm a record appears under `$XDG_RUNTIME_DIR/dae-run/` holding the `TYPE=` and `PIPELINE=` lines the real script printed. This proves A5. If no record appears and a `dae-run-record: no stdout` error shows, that is a new ask with priority.
  - Then confirm a `python3 -c` command and a Write to the session scratchpad are both refused.
  - Then switch with `resolve-type.sh --type feature`, and confirm a Write to the main checkout is refused and that setup's `.gitignore` append is not flagged.
- In the same session, start one `Explore` subagent and confirm its shell call is judged under the same record (A1). If not, record a known issue and a new ask.
- Run one normal session with no `/dae`, editing and running tests in this repo. Confirm no new hook message appears. A failure is a new ask with priority.
- Run one `analyze` (published) run to its PR and confirm no step is refused by the look-only shell list. A failure is a new ask.
