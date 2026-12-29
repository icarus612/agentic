---
name: doc-format
description: How docs are structured — /docs mirrors the source tree; nested doc paths and READMEs are symlinks into it, never copies.
domain: universal
trigger: always_on
---

# Doc format
All documentation lives in the docs root (see `artifact-locations`) — never scattered through the source tree. The mirror/symlink structure below applies unconditionally; there is no other structure.

Docs live in the repo under the resolved `CLAUDE_DOCS_DIR` (see `artifact-locations` for the variable). When `CLAUDE_DOCS_PUBLISH` is set, the docs tree is additionally mirrored to that target by a CI job on merge — never by an agent, and never as a stage of any run. `document-confluence` exists only as a manual/recovery sync for when CI has not run or has failed. Publication is one-way, repo → target: Confluence is read-only for humans, and an edit made there is not a source change — it is overwritten by the next sync. Reading docs always means reading the local tree, in every configuration. Why: `review-pr` judges the branch diff, and docs that live only in Confluence would not be in it.

- **Mirror the source layout.** Single project: write directly into `/docs` (`docs/README.md`, `docs/architecture.md`, topic files). Monorepo or multi-README project: docs for `apps/[project]` live in `docs/apps/[project]`, docs for `packages/[pkg]` in `docs/packages/[pkg]`; root-level/global docs stay at the top of `/docs`. Create only the structure the code justifies — no empty scaffolding.
- **Symlink, never copy.** Every nested doc path is a symlink to its root counterpart: `apps/[project]/docs` → `docs/apps/[project]`, `apps/[project]/README.md` → `docs/apps/[project]/README.md`. Edit the file under `/docs`, never the symlinked location. If a real file sits where a symlink should be, move its content into `/docs` and replace it with the symlink. If the same content ever exists in two places, one of them must become a symlink.
- **Naming.** `README.md` as the entry point of each docs directory; other files are lowercase kebab-case topic files (`architecture.md`, `api-reference.md`, `changelog`).
- **One page per topic, kept current.** Update existing pages in place rather than appending duplicates; delete pages for code that was removed.
- **Changelogs live in the docs root.** All of them: the project-wide one at `<docs root>/changelog`, one per app or package in its mirrored folder. Anywhere else, only a symlink to it. Only the documenter writes them; a builder touches one only to settle a merge conflict.

This rule is format and placement only — what to document and when is the documenting skill's job; how a published copy is produced is CI's job.
