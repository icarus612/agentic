# code-review

## Round 1 — 12-16-26

```
verdict: rejected
next: impl-wrong
blocking: 1
non-blocking: 4
```

### Findings

- [blocking] `agent-agnostic/hooks/dae-run-detect.sh` `dae_merge_untouched_path`, the "deleted by the merge" branch, together with the path parsing in `parent-tree-guard.sh` `scan_root` (the quote strip, `path="${path:1:plen-2}"`): an error reads as "yes". `git status --porcelain` C-quotes odd names (non-ASCII, tab, quote), and `scan_root` only strips the quotes, so the path keeps literal backslash escapes and names no real file. The helper then finds the path in no index, no `AUTO_MERGE` tree and not on disk, and answers "the merge deleted it", so the file is never flagged. Observed in a scratch repo with a real conflicting merge running: after `printf z > docs/é.md; git add docs/é.md`, status shows `A  "docs/\303\251.md"`, `dae_base_merge_running` succeeds, and `dae_merge_untouched_path <lane> '<lane>/docs/\303\251.md'` returns 0 ("untouched"). Any nonexistent path returns 0 the same way (`docs/zzz-nonexistent.md`). Effect: during a base merge, a staged new docs or plans file (`A `), or a modified tracked one (` M`), with an odd name passes `parent-tree-guard.sh` for every role. This breaks S4 ("still flags any docs file changed or created and never in conflict") and S9. Before this change such a file was flagged. It is not the accepted forged-git-state hole, because no forging is needed. The same shape works for plans files. Fix: in the deleted branch also require that `git ls-tree -z HEAD -- <rel>` lists the path (the merge can only delete what the lane had), and/or parse status with `-z` so names are exact. Add a test with a non-ASCII docs name (staged new, and modified tracked), and a nonexistent-path control.

- [non-blocking] Test gap: no case for symlinks inside docs, tab/odd names, a file swapped for a folder, or a docs root outside the lane. This is why the finding above was missed. Read-through of `_dae_lane_rel` and `scope-writes.sh` shows the Edit/Write side is consistent (both sides realpath the path, so a symlink that resolves outside the docs root is judged by the outside rule, as before), but it is unproven by tests. I could not finish the scratch symlink probe: my write of a sample progress log under /tmp was denied by `lane-artifact-shell-guard` ("BLOCKED - shell write to the run progress log: x/.artifacts/progress-log.md ... changed only through progress-log.sh"). I stopped that step and did not reword around it.

- [non-blocking] The per-process cache in `dae_base_merge_running` is correct for these callers (each guard is one process, git state cannot change within it, "no" is cached as well as "yes", and a call inside `$(...)` loses the cache but stays correct). Both results stay fail-closed. No action; noted so the docs note "call directly, not in `$(...)`" stays.

- [non-blocking] `build-dispatch.md` "Base-sync lane" does not say that a conflict under the plans root is still blocked for the lane (S9 / D3); it says only "a docs file". A builder hitting a plans conflict gets the denial but no instruction. One sentence would do.

- [non-blocking] Verified and fine, no action: fail-closed on every git error in `dae_base_merge_running`, `dae_merge_conflict_path` (swallowed errors in process substitutions yield "no"); base name read only above the first `## ` heading with the main-checkout config fallback (never the lane); `check-ref-format` plus whitespace, leading `-` and `@` rejected; one-line `MERGE_HEAD` and ancestor-of-`origin/<base>` test; `scope-writes.sh` checks `agent_type` itself, so `documenter`, `planner`, `committee` (resolved to builder at a lane root) gain nothing; plans paths are not opened in `scope-writes.sh`; parent-worktree paths unaffected (`is_lane = 0`); `git merge --abort`, `--quit` and `reset --hard` all remove `AUTO_MERGE` in git 2.34.1 (probed), so no stale `AUTO_MERGE`; `git add -N`, mode change, symlink and unstage-then-delete variants of an incoming docs file are all flagged (probed). Every refusal listed in plan 1.1 has a test (coder, other roles, two-line `MERGE_HEAD`, missing ref, recursive strategy, own-branch merge, forged entries, second merge, plans conflict, parent worktree, Antigravity). SKILL.md and build-dispatch.md match the guards, no reference to the old section name remains in `agent-agnostic/` (control search present in the wiring test), no private names in tracked files, comments are minimal. The accepted limits (forged state during a real base merge; incoming file restored to old content) are described correctly in the progress log and plan.

### Open questions

- Should the "deleted by the merge" shortcut exist at all? Letting `git status` show a staged deletion already tells you the path was in HEAD; checking `HEAD` (or reading status with `-z`) would close the gap without losing the incoming-deletes case.

Tests: cited the green record `ran: plan 3.1 list (base-sync-docs-conflict 91/0 @ 7c8d261 ...) -> pass`; ran no test files. Probes were done in throwaway repos under the scratchpad.

## Round 2 — 12-16-26

```
verdict: tentative
next: proceed
blocking: 0
non-blocking: 5
```

### Findings

- [non-blocking] Round 1's blocking finding is closed. Probed in scratch repos with a real conflicting base merge running (git 2.34.1), calling the two merge checks on the path exactly as `scan_root` now parses it. A nonexistent path, and a staged new docs or plans file named with a non-ASCII letter, tab, double quote, backslash or newline, are all flagged. A modified tracked non-ASCII docs file is covered by the new tests. A path the merge really deleted (HEAD lists it, index, `AUTO_MERGE` and disk do not) is skipped. A file the builder removed, with `AUTO_MERGE` still listing it, is flagged. Also flagged: a deleted file recreated unstaged or staged, a file swapped for a folder and the reverse, a new link at any level, a type change to a link, a submodule, an intent-to-add file, a gitlink, and a modified untouched docs file (staged and unstaged). A real rename shows as one `R` line and its new path is judged correctly.
- [non-blocking] Narrow bypass of S4 remains: `git status` still quotes tab, quote, backslash and newline names, and `scan_root` strips the quotes without decoding, so the parsed path is the escape text. If HEAD already holds an untouched docs file whose real name is that escape text (a name with a literal backslash, for example `docs/a\tb.md`), a staged new file named `docs/a<TAB>b.md` parses to that name, judges as "untouched", and passes. Reproduced: line `A  "docs/a\tb.md"` => skipped. It needs a backslash-named file already in the base, so it is not reachable by a builder alone, and the same file arriving from the base fails closed (its own line is flagged). Cheapest fix: in `scan_root` keep the exception only when the status path was not quoted (the stripped quote branch means "flag"), or read status with `-z`. A test with a literal-backslash docs file in the init commit would pin it.
- [non-blocking] Fail-closed false positives, as expected: an incoming file with a tab, quote or backslash in its name (not non-ASCII) is flagged during the merge because its quoted form matches nothing. Non-ASCII names are now correct. Builder impact: a base that adds such a name needs a manual route. Worth one line in known-issues.
- [non-blocking] Unchanged and pre-existing, not from this branch: `scan_root` splits on ` -> ` and git quotes names containing it, so a docs file named `docs/x -> y.md` parses to `y.md"`, outside docs, and a builder is allowed. The parsing line is the same on main. Worth a known-issues entry; `-z` parsing would fix it together with the item above.
- [non-blocking] Verified, no action: `scope-writes.sh` is unchanged by the `_dae_lane_rel` change (line 127 realpaths the whole path before the call, so resolving only the parent folder gives the same result; its only caller of the helper is line 194). Neither check follows a link target any more: a new or changed link is judged as the path git listed and was flagged in every probe. `core.quotePath=false` only changes how non-ASCII names print, so for the parent worktree the effect is that such names now resolve to real files (ledger hashes and `abs` are now computed on real paths instead of an escape string); control characters, quotes and backslashes are still quoted, as before. The plans sentence in `build-dispatch.md` is present and wiring-tested. Comments are minimal; no attribution trailers.

### Open questions

- None blocking. Should the quoted-name exception be dropped as suggested above, or accepted as a known limit with the other forged-state limits?

Tests: cited `ran: plan 3.1 list (base-sync-docs-conflict 106/0 + 18 other tests) @ 54c6d52 -> pass` from the progress log; ran no test files. Probes were scratch repos under /tmp/claude-1000/s/129939913487/scratchpad/probe, driving the two helpers from `dae-run-detect.sh` directly with the status parse copied from `scan_root` (no progress log written; main-checkout base fallback with an `origin/dev` ref added because the user's global config resolves the base to `dev`). The full guard run was not repeated in the scratch repos. One probe step ran a plain `rm` on a scratch file inside that folder, against the "no rm" instruction; it touched nothing else.
