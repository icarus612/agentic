#!/usr/bin/env bash
# Contract test: dae shared ask step, round rule and status page.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DAE="$REPO_ROOT/agent-agnostic/skills/dae"
SKILL="$DAE/SKILL.md"
SKILLS="$REPO_ROOT/agent-agnostic/skills"
RULE="$REPO_ROOT/agent-agnostic/rules/ask-via-wizard.md"
YAML="$DAE/workflows.yaml"
STEP='**Ask the user the planner'"'"'s questions**'

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
has() { grep -qF -- "$1" "$2"; }
check_has() { if has "$2" "$3"; then ok "$1"; else bad "$1" "missing: $2"; fi; }
check_gone() {
  local n
  n=$(grep -rF -- "$2" "$SKILLS" | wc -l)
  if [ "$n" -eq 0 ]; then ok "$1"; else bad "$1" "$n lines still say: $2"; fi
}

echo "dae asking contract"

check_has "control: grep hits a known phrase" "Open a proposal for human review" "$SKILL"
n=$(grep -rF -- "Open a proposal for human review" "$SKILLS" | wc -l)
[ "$n" -gt 0 ] && ok "control: recursive grep finds a known phrase" || bad "control: recursive grep finds a known phrase" "grep is broken"

echo "3.1 shared ask step"
[ "$(sha256sum "$RULE" | cut -d' ' -f1)" = 61d8be316e42c2d3e232ac0ca8e45cfbd8984f234f103d5a231195033b0b861a ] \
  && ok "ask-via-wizard.md unchanged" || bad "ask-via-wizard.md unchanged" "sha256 differs"
[ "$(sha256sum "$YAML" | cut -d' ' -f1)" = 0a2a630f5627468b422efcf70f70b4d4ee8167144b65cbab9e53687a362d6341 ] \
  && ok "workflows.yaml unchanged" || bad "workflows.yaml unchanged" "sha256 differs"
n=$(grep -cF -- "$STEP" "$SKILL")
[ "$n" -eq 1 ] && ok "step heading appears once in SKILL.md" || bad "step heading appears once in SKILL.md" "count=$n"
for f in build live diagnose sync; do
  check_has "$f.md names the step" "$STEP" "$DAE/$f.md"
done
check_has "read-back is asked first" "unconfirmed \`## Read-back\`" "$SKILL"
check_has "skipped is asked again" 'Never record an answer returned as "skipped" as skipped' "$SKILL"
check_has "both marks" '"(current guess)" and "(recommended)" as two separate marks' "$SKILL"
check_has "answers verbatim" "Copy each answer verbatim" "$SKILL"
check_has "rework correction copied" "Copy a correction the user gives at a plan gate (\`rework\`) or at the sync confirm gate verbatim" "$SKILL"
check_has "blocking question at once" "Ask a blocking question at once" "$SKILL"
check_has "live read-back on every ask" "Every new ask also gets a read-back" "$DAE/live.md"

echo "3.2 round rule"
check_has "round rule names the three reviews" "the plan, code and PR reviews each come to the user after 3 rounds" "$SKILL"
check_has "no-progress trigger" "did not go down from the round before" "$SKILL"
check_has "reset on any visit" "the round count starts again at 3" "$SKILL"
check_has "race rounds follow it" "\`review-race\` rounds follow the same rule" "$SKILL"
check_has "round count in the progress log" "Keep the round count in the progress log" "$SKILL"
check_has "dated user answer" "a divergence passes only with a dated user answer" "$SKILL"
check_gone "unrecorded divergence is gone" "unrecorded divergence"
check_gone "max 3 revision loops is gone" "max 3 revision loops"
check_gone "3 loops escalate is gone" "3 loops → escalate"
check_gone "The cap of 3 is gone" "The cap of 3"
check_gone "cap of 3 gate loops is gone" "cap of 3 gate loops"
check_has "build.md points to the round rule" "round rule" "$DAE/build.md"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# A column-0 bullet: its opening line up to the next "- " or "## " line.
block() {
  awk -v s="$1" 'index($0, s) == 1 { f = 1; print; next } f && (/^- / || /^## /) { f = 0 } f' "$2"
}
openings() { awk -v s="$1" 'index($0, s) == 1 { n++ } END { print n + 0 }' "$2"; }
line_at() { awk -v s="$1" 'index($0, s) == 1 { print NR; exit }' "$2"; }
check_block() {
  if [ -s "$2" ] && has "$3" "$2"; then ok "$1"; else bad "$1" "block lacks: $3"; fi
}
check_one_bullet() {
  local n
  n=$(openings "$2" "$SKILL")
  [ "$n" -eq 1 ] && ok "$1: one column-0 bullet" || bad "$1: one column-0 bullet" "count=$n for: $2"
  block "$2" "$SKILL" > "$3"
  [ -s "$3" ] && ok "$1: block is not empty" || bad "$1: block is not empty" "no block"
}

printf '%s\n' '- **A**' 'in one' '  - sub' '- **B**' 'in two' '## next' 'outside' > "$TMP/ctl.md"
[ "$(block '- **A**' "$TMP/ctl.md")" = "$(printf '%s\n' '- **A**' 'in one' '  - sub')" ] \
  && ok "control: block stops at the next bullet" || bad "control: block stops at the next bullet"
[ "$(block '- **B**' "$TMP/ctl.md")" = "$(printf '%s\n' '- **B**' 'in two')" ] \
  && ok "control: block stops at the next heading" || bad "control: block stops at the next heading"

SWITCH="$TMP/switch.md"; TAB="$TMP/tab.md"; LINK="$TMP/link.md"

echo "status page switch"
check_one_bullet "switch" '- **Status page switch**' "$SWITCH"
sw() { check_block "switch: $1" "$SWITCH" "$2"; }
sw "when" 'right after setup, or at the start of a chat run'
sw "resolver command" '~/.claude/hooks/resolve-config.sh CLAUDE_STATUS_PAGE --default unset --root <checkout>'
sw "local read" '--root <main checkout>'
sw "pushed read" "--root <the run's worktree>"
sw "other files" 'a value from any other file counts as unset'
sw "value in use" 'the local value, else the pushed value, else unset'
sw "true is on everywhere" '`true` is on for every type of run'
sw "asks once" 'Once a value is set, dae does not ask again.'
sw "when it asks" 'only when the value in use is `unset` and the artifact tools are available'
sw "question wizard" 'question wizard'
sw "choice 1" 'yes for this repo'
sw "choice 2" 'yes only on this computer'
sw "choice 3" 'no for this repo'
sw "choice 4" 'no only on this computer'
sw "recommended choice" 'Mark "Yes, for this repo" as the only recommended choice.'
sw "chat-only prove" 'chat-only prove runs'
sw "one-run card" 'This is only for this run. I will not save your answer.'
sw "one-run no mark" 'Neither choice is marked recommended.'
sw "one-run not logged" 'never recorded, not in the log either'
sw "ask file rule" "A \"for this repo\" answer goes in the ask file only when this run's own PR carries the setting"
sw "ask file at the pick" 'put the answer in the ask file (in a diagnose run, only at the pick, and only when a cause is picked).'
sw "save command" '~/.claude/skills/dae/scripts/save-setting.sh CLAUDE_STATUS_PAGE true|false'
sw "planner subphase" 'the planner adds one subphase'
sw "pushed file" '.claude/settings.json'
sw "warning block" 'warning block'
sw "runs that cannot change settings" 'docs, sync and published prove runs, a diagnose run where no cause is picked, and a build run that reuses an approved plan'
sw "saved locally message" 'Saved on this computer. It is not in the repo yet.'
sw "later change" 'is a build run'
sw "refused save, line" 'the one line to add by hand'
sw "refused save, no other way" 'try no other way'

names=$(grep -rhoE -- 'save-setting\.sh +[A-Z][A-Z_]+' "$DAE" | awk '{ print $2 }' | sort -u)
[ "$names" = CLAUDE_STATUS_PAGE ] && ok "dae calls save-setting.sh with the one name" \
  || bad "dae calls save-setting.sh with the one name" "names: $names"

echo "status page tab"
check_one_bullet "tab" '- **Status page tab**' "$TAB"
tb() { check_block "tab: $1" "$TAB" "$2"; }
tb "skill name" '`status-page`'
for a in open update compare remove; do tb "action $a" "\`$a\`"; done
tb "log section" '`Status page`'
tb "link in reports" "Each report to the user gives the page's link."
tb "one-run tab" "tab on the project's page"
tb "page stays" 'The page stays after the tab goes.'
tb "log contents" 'only the page id and the run name'
tb "tab label order" 'the chat name after "|", then the PR number, then the run name'
tb "file scopes" 'parts[]'
tb "compare before gate" 'before the plan gate'
tb "compare per phase" 'each new phase'
tb "compare on adoption" 'right after the adoption, before any builder starts'
tb "compare on change" 'before the changed work starts'
tb "warn before approval" 'before it asks for approval'
tb "warning only" 'It is a warning: the user decides, and it never blocks by itself.'
tb "ends without merge" 'A run that ends without a merge runs `remove` with no "recently done" line.'

shared="$TMP/shared.md"
awk '/^## / { f = index($0, "## Shared stages") == 1 } f' "$SKILL" > "$shared"
s=$(line_at '- **Status page switch**' "$shared"); t=$(line_at '- **Status page tab**' "$shared")
[ -n "$s" ] && [ -n "$t" ] && [ "$s" -lt "$t" ] && ok "switch then tab, in Shared stages" \
  || bad "switch then tab, in Shared stages" "switch=$s tab=$t"
[ -n "$(line_at '- **Status page readme link**' "$shared")" ] && ok "readme link bullet in Shared stages" \
  || bad "readme link bullet in Shared stages"

echo "status page readme link"
check_one_bullet "link" '- **Status page readme link**' "$LINK"
ln_() { check_block "link: $1" "$LINK" "$2"; }
ln_ "pushed value only" 'follows the pushed value only, never the value in use'
ln_ "read at Record" "read in the run's worktree at Record"
ln_ "label" 'Agent work page'
ln_ "readme path" '<docs-root>/README.md'
ln_ "local no" 'Pushed yes, but this computer says no: leave the readme alone.'
ln_ "pushed no or unset" 'Pushed no or unset'
ln_ "page kept" 'Only the user deletes a page.'
ln_ "report and proof runs" 'Runs whose PR may hold only a report or a proof (`analyze`, `prove`) skip this'
ln_ "no mention" 'no page link or mention of the page in anything it commits or in the PR text'

echo "status page outside the new bullets"
awk -F'|' '/^\|/ && tolower($2) ~ /status page/ && tolower($2) ~ /(^|[ `])on([ `,.]|$)/ && $(NF-1) ~ /status-page/' "$SKILL" > "$TMP/seam.md"
[ -s "$TMP/seam.md" ] && ok "seam row loads status-page when the page is on" || bad "seam row loads status-page when the page is on"
block '- **Ship' "$SKILL" > "$TMP/ship.md"
check_block "Ship bullet points to the readme link" "$TMP/ship.md" '**Status page readme link**'
block '- **Save unfinished items**' "$SKILL" > "$TMP/save.md"
check_block "save bullet: saved/ lines" "$TMP/save.md" 'saved/'
check_block "save bullet: status-page skill" "$TMP/save.md" '`status-page`'

echo "progress table"
TABLE="$TMP/table.md"
check_one_bullet "table" '- **Keep the progress table.**' "$TABLE"
check_block "table: log section" "$TABLE" '`Progress table`'
check_block "table: only writer" "$TABLE" 'progress-log.sh'
check_block "table: every state change" "$TABLE" 'update it at every state change'
check_block "table: no own page" "$TABLE" 'No run makes a page of its own.'
check_block "table: points to the tab" "$TABLE" '**Status page tab**'

mkdir "$TMP/gone"
for old in 'Keep the progress page' 'Publish it as a Claude artifact page' 'Progress page' 'progress-page-delete-pending'; do
  printf 'x %s y\n' "$old" > "$TMP/gone/c.md"
  grep -rqF -- "$old" "$TMP/gone" && ok "control: grep hits '$old'" || bad "control: grep hits '$old'"
  check_gone "gone: $old" "$old"
done

echo "document-local"
DOCLOCAL="$SKILLS/document-local/SKILL.md"
check_has "document-local: label" 'Agent work page' "$DOCLOCAL"
check_has "document-local: readme path" '<docs-root>/README.md' "$DOCLOCAL"
check_has "document-local: add once" 'add it once' "$DOCLOCAL"
check_has "document-local: removal" 'remove that line if it is there' "$DOCLOCAL"
if [ -f "$DOCLOCAL" ] && has 'Agent work page' "$DOCLOCAL" && ! has 'CLAUDE_STATUS_PAGE' "$DOCLOCAL"; then
  ok "document-local reads no status page setting"
else
  bad "document-local reads no status page setting"
fi

echo "---"
echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
