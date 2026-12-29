# Questions: stop-check-base-12-29-26

## Read-back

Confirmed by the user 12-29-26: "Yes, that is what I asked for"

What the planner thinks was asked, each line tied to the user's words in the spec's Ask of record:

1. The check that runs when a session stops compares with the repo's real base branch, not always `main`. (12-29-26, "Small bug-fix run right after this PR is ready (Recommended)")
2. That check skips the tests only for look-only runs. It does not skip just because nothing is uncommitted. (12-29-26, "Skip only for look-only runs (current guess) (Recommended)"; "No (current guess) (Recommended)")
3. The PR review stops flagging changelog updates made by the docs agent. (12-28-26, "Save it; fix it with the next small agentic bug run (Recommended)")
4. Every changelog lives in docs; anywhere else there may only be a link. A project may have several. The rule is written where agents read it. (12-29-26, "changelogs live in docs. you may LINK TO THEM, but all changelogs live in docs.")
5. Builders are refused any changelog, except to settle a merge conflict. The docs agent writes no claim. (12-29-26, "Yes, refuse builders, except to settle a merge conflict (Recommended)"; "No claim needed (current guess) (Recommended)")
6. A real changelog, a README in a project folder, or a page in any other docs folder is rejected when a run adds or changes it: when a builder finishes, at the PR review, and before a PR is marked ready. (12-29-26, "we should make sureto reject nonlinked changelogs and doc items that live outside of the root docs though.")
7. Such files that are merely there get a warning that names each one and blocks nothing. (12-29-26, "a but warn when b")
8. The three leftovers of the PR 34 review are fixed: the main session may write the ask files in live runs, the plan check names the right place for the read-back, and the saved test item says what "older" tests means. (12-29-26, "Approve")
9. All of it lands in one PR. (12-29-26, "No, keep it as one PR")

Also in the question the user confirmed: a README change a builder needs is made by the docs agent in the same run.

## Questions

No open question. Q1 to Q9 are answered; the user's words are in the spec's Ask of record, 12-29-26.
