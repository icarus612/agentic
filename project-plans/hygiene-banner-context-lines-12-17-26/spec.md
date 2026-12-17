# Spec: hygiene-banner-context-lines

### Ask of record

**12-17-26** — copied verbatim from the ask file `/tmp/claude-1000/s/129939913487/scratchpad/ask-hygiene-banner-redacted.md`:

```text
# Ask of record: hygiene-banner-context-lines (12-17-26)

Redaction note: the user chose on 12-17-26 to remove three private details from this public record: the reporting project's name, its PR number, and local folder paths. Each is replaced by a bracketed placeholder; everything else is verbatim.

## The user's approval (question wizard, verbatim apart from the placeholders)

Question: "The [another project] session found a real bug in the comment check (check-diff-hygiene.sh): separate one-line comments with unchanged code between them get counted as one long comment block, which wrongly blocks finishing [another project's PR]. Fixing it means editing a guard script in the agentic repo, through the usual branch, review and PR, and then installing it once you merge. Start that fix now?"

Answer: "Start the fix now (Recommended)"

## The bug report the user asked the other session to send (verbatim apart from the placeholders)

Bug report for check-diff-hygiene.sh: its COMMENT BANNER rule gives a false positive, because unchanged context lines do not break a comment run. It blocked `push-pr --stage finalize` for [another project's PR], which is still a draft. The user asked me to send this to you.

Output:
    COMMENT BANNER in services/api/internal/security/form_token.go: 5 consecutive added comment lines (limit 2) near added-line 3

Cause: `git diff dev...HEAD` detects a rename from the deleted apps/subscribe-api/internal/security/form_token.go. Against the old file, the new one adds six one-line godoc comments (FormTokenPurpose, FormTokenClaims, FormTokenSigner, NewFormTokenSigner, NewFormTokenSignerWithClock, Mint), each above its own symbol with unchanged code between them, all in one hunk. In the comments scan (the `added[cur]` loop), only `+`/`-` lines and `@@` breaks are kept. Context lines starting with a space are dropped, so the separate comments join into one run. I replayed the parser on that file and it yields `"fmt"` followed by the six godoc lines back to back.

Likely fix: treat a context line inside a file section as a run break, the same way `@@` is. Add a test with two one-line comments separated by an unchanged line in one hunk.

Repro: [a local worktree of that project], command `~/.claude/hooks/check-diff-hygiene.sh --base dev --pr [n]`. Read only; please don't write in that worktree.

## Plan-gate answers (question wizard, 12-17-26, verbatim)

- Guard-hook edit in 1.2: "authorize"
- Which unchanged lines end a comment run: "Every unchanged line (Recommended)"
- Private details in the public record: "Remove them (Recommended)"
- Plan: "approve"
```

## Specs

| ID | Spec | Status |
|----|------|--------|
| S1 | Three or more one-line comments added in one hunk, each separated from the next by an unchanged line, give no COMMENT BANNER finding and the comments scope exits 0. | `met` |
| S2 | S1 holds when git shows the file as a rename (`rename from` / `rename to` in the diff), the case that was reported. | `met` |
| S3 | Three or more consecutive added comment lines in one hunk still fail with `COMMENT BANNER` and exit 1, also when the same hunk holds separated one-line comments; the finding reports the real run length. | `met` |
| S4 | Reword pairing stays per hunk: removed comment lines pair with added comment lines of the same hunk even when unchanged lines sit between them, so a moved-and-reworded comment block in one hunk passes. | `met` |
| S5 | The density count does not change: unchanged lines add nothing to the added-line total or the comment count. A file whose diff adds 12 one-line comments over 24 added lines, each comment separated by unchanged lines, reports `12/24` and `COMMENT DENSITY`, and no `COMMENT BANNER`. | `met` |
| S6 | Every existing case in `tests/check-diff-hygiene.test.sh` still passes. | `met` |

## Rounds

| Date | Change | Result |
|------|--------|--------|
| 12-17-26 | Record: 1.1 and 1.2 shipped; S1-S6 set met | check-diff-hygiene.test.sh 52/0 @ b2e468e; old hook fails cases 23-25; cases 1-22 pass |
