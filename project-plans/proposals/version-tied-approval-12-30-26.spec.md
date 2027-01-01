# Spec: approval tied to the exact version of the code

### Ask of record

Copied word for word from the spec of `hook-rebuild-12-29-26`. Only the entries that concern this piece are copied.

**12-30-26 — wizard answers after plan check round 1 (rejected, 5 blocking)** — Asked again with the correct facts: may the lane-files guard let through commands that only READ or NAME the approval record, while running the record-writing script and any write to the record stay refused: "Yes, reading and naming only (Recommended)". Once guards stop opening scripts, a script could reuse one of your old approvals (for opening or marking a PR ready) until the last PR; how should that be handled (close it now: the approval check itself refuses old or used approvals, one more small change in this PR, to the approval check script, recommended / keep the guards opening scripts, only for approval records / accept the gap until the last PR): "Close it now: the approval check itself refuses old or used approvals (Recommended)". 'Stop reading inside code snippets' also covers these forms: bash -c 'gh pr ready 5', eval '...', and text piped into a shell; they would go unchecked by the PR-ready guard until the last PR; you were not shown these when you said yes; still fine (no: keep checking those three forms, the guard only stops opening script files, recommended / yes, leave them unchecked until the last PR): "No: keep checking those three forms (Recommended)"

**12-30-26 — wizard answer after plan check round 3 (rejected, 6 blocking)** — The third plan check was rejected too: 5 problems, then 3, then 6. Every remaining problem is in the same place: loosening the guards that read command text. Each fix opened new holes, which is the very weakness the closed shell removes. The parts that passed all three checks: no-prompt removal of finished builder worktrees, the approval check refusing old or used approvals, and the test hook fix. How should I go on (ship the sound parts now; move the closed shell up: PR 1 = worktree removal, approval check, test hook fix; the command-reading guards are not loosened at all; their false refusals end when the closed shell replaces them, which becomes the next PR instead of the last, recommended / ship the sound parts now; keep the PR order / one more round on the full plan / loosen only the simplest cases): "Ship the sound parts now; move the closed shell up (Recommended)"

**12-30-26 — plan gate answers and the approval timeout** — Approve the plan for the first hook PR (5 steps in 3 parts: finished builder worktrees go away without a prompt, approvals cannot be reused, the test hook stops failing on throwaway scripts): "approve". Authorize the guard-hook edits in subphases 1.1, 1.2, 5.1, 6.1, typed answers in order, each after an explanation: "This looks good 5.1 the “old” part seems odd, explain it to me?" / "But what does that mean for the agent? Why are we setting a timout?" / "I’m not disagreeing that there is a problem to be solved here. I just don’t know if a timeout is the way we should handle it." Then: How should approvals be handled (the better way: your yes is tied to the exact version of the code you approved; same code: still valid, with no time limit; any code change: void, and you are asked again; it works only once) (own small PR, before the old guards go: step 6.1 leaves this PR, the version-tied approval lands before the closed shell removes the guards that protect approvals today, until then approvals work as now, 15-minute limit included, recommended / build it in this PR / keep 6.1 as planned, with the timeout): "Own small PR, before the old guards go (Recommended)". Do you authorize the other guard edits: 1.1, 1.2 and 5.1: "authorize"

**12-30-26 — typed message, about the version-tied approval** — You asked the question but your answer option to that question didn't make a lot of sense to be clear. Are we saying that any code change creates a style yes and you have to ask again?

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | `confirm-check.sh` itself refuses a used approval. The answer and its use are read from Claude Code's own session logs, so rebuilding or deleting the record does not bring an approval back. | `open` |
| S2 | An approval is tied to the exact commit the user approved. It has no time limit, is void when any code changes, and works once. | `open` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-30-26 | S1 saved from hook-rebuild-12-29-26 S19 and S2 from its S20, wording unchanged. | saved, not planned |
