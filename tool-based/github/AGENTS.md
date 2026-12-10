# GitHub

## Branch rulesets (`ci/rulesets/`)

Importable GitHub ruleset JSON that enforces `push-policy`'s merge methods on GitHub itself:

| File | Branch | Allowed merge methods |
|---|---|---|
| `protect-dev.json` | `dev` | squash |
| `protect-main.json` | `main` | merge commit |

Both also block branch deletion and force-pushes. Their `conditions.repository_name` targets every repo (`~ALL`), which only means something in an org-level ruleset. Drop that key when importing into a single repo.

Import one:

- **UI:** org or repo → Settings → Rules → Rulesets → New ruleset → Import a ruleset, then pick the file.
- **API, org:** `gh api -X POST orgs/<org>/rulesets --input protect-main.json`
- **API, repo:** `jq 'del(.conditions.repository_name)' protect-main.json | gh api -X POST repos/<owner>/<repo>/rulesets --input -`
- **Raw download:** `https://raw.githubusercontent.com/icarus612/agentic/main/tool-based/github/ci/rulesets/<file>` (needs auth while this repo is private).
