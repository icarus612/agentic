#!/usr/bin/env bash
# Contract test: status page and the status-page skill.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="$REPO_ROOT/agent-agnostic/skills/status-page"
PAGE="$DIR/page.html"
SKILL="$DIR/SKILL.md"
ORCH="$REPO_ROOT/agent-agnostic/skills/orchestrate/SKILL.md"
AGENTS="$REPO_ROOT/agent-agnostic/AGENTS.md"

TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
join() { tr '\n' ' ' < "$1" | tr -s ' \t' ' ' > "$2"; }
hit() { grep -qiE -- "$1" "$2"; }
present() { if hit "$2" "$3"; then ok "$1"; else bad "$1" "no match: $2"; fi; }
absent() {
  printf '%s\n' "$4" > "$TMP/control"
  if ! hit "$2" "$TMP/control"; then bad "$1" "control did not hit: $2"; return; fi
  grep -qiE -- "$2" "$3"
  case $? in
    1) ok "$1" ;;
    0) bad "$1" "found: $(grep -oiE -- "$2" "$3" | head -n 3 | tr '\n' ' ')" ;;
    *) bad "$1" "grep failed: $2" ;;
  esac
}

echo "status page contract"

printf 'alpha\n  beta\n' > "$TMP/s"
join "$TMP/s" "$TMP/sj"
if hit 'alpha beta' "$TMP/sj" && ! hit 'gamma' "$TMP/sj"; then
  ok "control: wrapped phrase matches, absent phrase does not"
else
  bad "control: wrapped phrase matches, absent phrase does not" "grep or join broken"
fi

cat > "$TMP/page.js" <<'EOF'
const fs = require('fs');
const vm = require('vm');
const assert = require('assert');
const html = fs.readFileSync(process.argv[2], 'utf8');

const out = (...f) => process.stdout.write(f.join('\t').replace(/\n/g, ' ') + '\n');
const test = (name, fn) => {
  try { fn(); out('ok', name); }
  catch (e) { out('bad', name, String(e && e.message || e).replace(/\s+/g, ' ').slice(0, 400)); }
};
const plain = (v) => v === undefined ? v : JSON.parse(JSON.stringify(v));
const eq = (got, want) => assert.deepStrictEqual(plain(got), want);
const absent = (name, re, sample, text = html) => test(name, () => {
  assert.ok(re.test(sample), 'control did not hit');
  const m = text.match(re);
  assert.ok(!m, 'found: ' + (m && m[0]));
});
const has = (name, re, text = html) => test(name, () => assert.ok(re.test(text), 'no match: ' + re));

test('page starts with the doctype', () => assert.ok(html.startsWith('<!DOCTYPE html>')));
const title = (html.match(/<title>([^<]*)<\/title>/i) || [])[1];
test('page has a title', () => assert.ok(title && title.trim()));
test('claude:search meta directly follows the title', () => {
  const m = html.match(/<\/title>\s*<meta\s+name="claude:search"\s+content="([^"]*)"\s*\/?>/i);
  assert.ok(m, 'meta not directly after title');
  assert.ok(m[1].length < 600, 'content length ' + m[1].length);
  const n = m[1].split(/[.!?](?=\s|$)/).filter((s) => s.trim()).length;
  assert.ok(n >= 2 && n <= 4, 'sentences: ' + n);
});
has('viewport meta', /<meta\s+name="viewport"\s+content="width=device-width,\s*initial-scale=1(\.0)?"/i);

absent('no outside src', /\bsrc\s*=\s*["']?\s*(https?:|\/\/)/i, '<script src="//x.test/a.js">');
absent('no outside link href', /<link\b[^>]*\bhref\s*=\s*["']?\s*(https?:|\/\/)/i,
  '<link rel="stylesheet" href="https://x.test/a.css">');
absent('no outside css import or url', /(@import\s+(url\()?|url\()\s*["']?\s*(https?:|\/\/)/i,
  '@import url("https://x.test/f.css");');
for (const [word, sample] of [['innerHTML', 'a.innerHTML = b'], ['outerHTML', 'a.outerHTML'],
  ['insertAdjacentHTML', 'a.insertAdjacentHTML()'], ['document\\.write', 'document.write(1)']]) {
  absent('no ' + word.replace('\\', ''), new RegExp(word), sample);
}
absent('no form controls in markup', /<(input|textarea|select|form)[\s/>]/i, '<input type="text">');
absent('no form controls created', /createElement\(\s*["'`](input|textarea|select|form)["'`]/i,
  "document.createElement('input')");
absent('no contenteditable', /contenteditable/i, '<div contenteditable>');
absent('no database write call',
  /\b(collection|doc)\([^()]*\)\s*\.\s*(set|add|update|delete|create)\s*\(/,
  'db.collection("runs").doc(id).set({})');
absent('no database call other than collection', /\bdb\s*\.\s*(?!collection\b)[A-Za-z_]\w*\s*\(/, 'db.doc("a")');

const useDb = /claude\??\.use(\?\.)?\(\s*["'`]db["'`]\s*\)/;
const subscribe = /\.onSnapshot(\?\.)?\(/;
test('control: optional chaining matches, another capability does not', () => {
  for (const s of ['claude.use("db")', 'window.claude?.use("db")', 'claude?.use?.("db")']) assert.ok(useDb.test(s), s);
  assert.ok(!useDb.test('window.claude?.use("storage")'), 'other capability matched');
  for (const s of ['q.onSnapshot(f)', 'q?.onSnapshot?.(f)']) assert.ok(subscribe.test(s), s);
});
has('database taken with claude.use("db")', useDb);
has('live subscription', subscribe);
for (const c of ['runs', 'next', 'done', 'saved']) {
  has('names the collection ' + c, new RegExp(`["'\`]${c}["'\`]|\\b${c}\\s*:`));
}
has('timer of 10 seconds', /\b(10000|10_000|1e4|10\s*\*\s*1000)\b/);
has('reads metadata.fromCache', /fromCache/);

const css = html.replace(/\s+/g, '');
has('light tokens on :root', /(^|[>}\/]):root\{[^}]*--[\w-]+:/, css);
has('dark media query guards the light override',
  /@media\(prefers-color-scheme:dark\)\{:root:not\(\[data-theme=["']?light["']?\]\)\{/, css);
has('explicit dark theme tokens', /:root\[data-theme=["']?dark["']?\]/, css);
has('body has a background', /(^|[>}\/,])body(,[^{}]*)?\{[^}]*background/, css);
for (const s of ['Overview', 'Waiting on you', 'Running now', 'Overlap', 'Next up', 'Recently done',
  'Saved for later']) {
  has('page text: ' + s, new RegExp(s, 'i'));
}
test('visible heading is the document title', () => {
  const m = html.match(/<h1\b[^>]*>([\s\S]*?)<\/h1>/i);
  assert.ok(m, 'no h1');
  if (m[1].trim()) assert.strictEqual(m[1].trim(), title.trim());
  else assert.ok(/document\.title/.test(html), 'empty h1 and no document.title');
});

const blocks = [...html.matchAll(/<script id="logic">([\s\S]*?)<\/script>/g)];
test('exactly one logic block', () => assert.strictEqual(blocks.length, 1));
if (blocks.length !== 1) { out('end'); process.exit(0); }
const logic = blocks[0][1];
absent('logic block has no page access',
  /\b(document|window|claude)\s*\.|\b(setTimeout|setInterval)\s*\(/, 'document.title', logic);

const ctx = vm.createContext({});
test('logic block runs alone', () => vm.runInContext(logic, ctx));
const { tabLabel, overlaps, overview } = ctx;
test('logic block declares the three functions', () => {
  for (const f of [tabLabel, overlaps, overview]) assert.strictEqual(typeof f, 'function');
});
const rest = html.replace(blocks[0][0], '');
has('page script uses tabLabel', /\btabLabel\b/, rest);
has('page script uses overview or overlaps', /\b(overview|overlaps)\b/, rest);

const freeze = (v) => {
  if (v && typeof v === 'object') { Object.values(v).forEach(freeze); Object.freeze(v); }
  return v;
};

const tc = (chat, pr) => ({ name: 'tower-cleanup', chat, pr });
const labels = [
  ['chat with PR', tc('ToB', 93), 'ToB'],
  ['chat without PR', tc('ToB'), 'ToB'],
  ['chat is trimmed', tc('  ToB ', 93), 'ToB'],
  ['number PR', tc('', 93), '#93'],
  ['string PR', tc('', '93'), '#93'],
  ['string PR with #', tc('', '#93'), '#93'],
  ['blank chat falls to PR', tc('   ', 93), '#93'],
  ['neither', tc(''), 'tower-cleanup'],
  ['null PR', tc('', null), 'tower-cleanup'],
  ['empty PR', tc('', ''), 'tower-cleanup'],
  ['wrong-typed chat and PR', tc(7, {}), 'tower-cleanup'],
  ['no chat field', { name: 'tower-cleanup' }, 'tower-cleanup'],
];
for (const [n, run, want] of labels) test('tabLabel: ' + n, () => eq(tabLabel(freeze(run)), want));
test('tabLabel: empty record does not throw', () => { tabLabel({}); });

const run = (name, ...parts) => ({ name, parts });
const pair = (a, b, ...parts) => [{ a, b, parts }];
const cases = [
  ['equal file', [run('one', 'src/a.js'), run('two', 'src/a.js')], pair('one', 'two', 'src/a.js')],
  ['folder then file', [run('one', 'src'), run('two', 'src/a.js')], pair('one', 'two', 'src/a.js')],
  ['file then folder', [run('one', 'src/x/a.js'), run('two', 'src/x')], pair('one', 'two', 'src/x/a.js')],
  ['src/a does not hold src/ab', [run('one', 'src/a'), run('two', 'src/ab')], []],
  ['trailing slash', [run('one', 'src/a/'), run('two', 'src/a')], pair('one', 'two', 'src/a')],
  ['folder with slash', [run('one', 'src/'), run('two', 'src/d/')], pair('one', 'two', 'src/d')],
  ['empty parts ignored', [run('one', ''), run('two', 'src/a', '')], []],
  ['single run', [run('one', 'src', 'src/a')], []],
  ['same name is never matched', [run('one', 'src'), run('one', 'src')], []],
  ['empty parts list', [run('one'), run('two', 'src')], []],
  ['missing parts field', [{ name: 'one' }, run('two', 'src')], []],
  ['wrong-typed parts field', [{ name: 'one', parts: 'src' }, run('two', 'src')], []],
  ['unique and sorted', [run('one', 'z.js', 'd', 'd/f', 'a.js'), run('two', 'd/f', 'z.js', 'a.js', 'z.js/')],
    pair('one', 'two', 'a.js', 'd/f', 'z.js')],
  ['a is the earlier record', [run('zed', 'f'), run('abc', 'f')], pair('zed', 'abc', 'f')],
];
const byPair = (l) => plain(l).sort((x, y) => (x.a + ' ' + x.b).localeCompare(y.a + ' ' + y.b));
const verify = (fn, input, want) => assert.deepStrictEqual(byPair(fn(freeze(input))), want);
for (const [n, input, want] of cases) test('overlaps: ' + n, () => verify(overlaps, input, want));
test('overlaps: one entry per overlapping pair', () => verify(overlaps,
  [run('a', 'f', 'g'), run('b', 'f'), run('c', 'g'), run('d', 'h')],
  [{ a: 'a', b: 'b', parts: ['f'] }, { a: 'a', b: 'c', parts: ['g'] }]));
test('overlaps: no runs', () => eq(overlaps([]), []));

const prefixRule = (runs) => {
  const res = [];
  runs.forEach((x, i) => runs.slice(i + 1).forEach((y) => {
    const parts = [];
    (x.parts || []).forEach((p) => y.parts.forEach((q) => {
      if (p.startsWith(q) || q.startsWith(p)) parts.push(p.length > q.length ? p : q);
    }));
    if (parts.length) res.push({ a: x.name, b: y.name, parts });
  }));
  return res;
};
test('control: a plain prefix rule fails the overlap checks', () => {
  const c = cases.find((k) => k[0] === 'src/a does not hold src/ab');
  assert.throws(() => verify(prefixRule, c[1], c[2]), assert.AssertionError);
  const s = cases.find((k) => k[0] === 'same name is never matched');
  assert.throws(() => verify(prefixRule, s[1], s[2]), assert.AssertionError);
});

const day = (n) => `2026-03-${String(n).padStart(2, '0')}T10:00:00Z`;
const item = (n) => ({ id: 'x' + n, text: 't' + n, date: day(n) });
const want = (...ns) => ns.map((n) => ({ text: 't' + n, date: day(n) }));
const input = () => ({
  runs: [
    { name: 'r1', chat: 'ToB', stage: 'build', updated: day(2), waiting: ['w1', 'w2'],
      questions: ['q1'], parts: ['src'] },
    { name: 'r2', chat: '', pr: 93, stage: 'plan', updated: day(1), waiting: ['w3'],
      questions: ['q2'], parts: ['src/a.js'] },
  ],
  next: [item(3), item(1), item(2)],
  saved: [item(9), item(4), item(6)],
  done: [5, 12, 1, 8, 3, 11, 2, 10, 7, 4, 9, 6].map(item),
});
const w = (name, label, kind, text) => ({ name, label, kind, text });
const view = (key, expected) => test('overview: ' + key, () => eq(overview(freeze(input()))[key], expected));
view('waiting', [
  w('r1', 'ToB', 'waiting', 'w1'), w('r1', 'ToB', 'waiting', 'w2'), w('r1', 'ToB', 'question', 'q1'),
  w('r2', '#93', 'waiting', 'w3'), w('r2', '#93', 'question', 'q2'),
]);
view('running', [
  { name: 'r1', label: 'ToB', stage: 'build', updated: day(2) },
  { name: 'r2', label: '#93', stage: 'plan', updated: day(1) },
]);
view('overlap', pair('r1', 'r2', 'src/a.js'));
view('next', want(1, 2, 3));
view('saved', want(4, 6, 9));
view('done', want(12, 11, 10, 9, 8, 7, 6, 5, 4, 3));
test('overview: inputs are not mutated', () => {
  const i = input();
  overview(i);
  eq(i, input());
});
const empty = { waiting: [], running: [], overlap: [], next: [], done: [], saved: [] };
test('overview: missing lists are empty', () => eq(overview({}), empty));
test('overview: wrong-typed lists are empty', () =>
  eq(overview({ runs: 'x', next: 5, done: {}, saved: null }), empty));
test('overview: run with missing and wrong-typed lists', () => {
  const o = overview({ runs: [{ name: 'a' }, { name: 'b', waiting: 'abc', questions: 4, parts: 'src' }] });
  eq(o.waiting, []);
  eq(o.overlap, []);
  eq(o.running.map((r) => r.name), ['a', 'b']);
});
out('end');
EOF

echo "P1 page"
if [ -f "$PAGE" ]; then
  node "$TMP/page.js" "$PAGE" > "$TMP/page.out" 2> "$TMP/page.err"
  rc=$?
  ended=0
  while IFS=$'\t' read -r status name detail; do
    case "$status" in
      ok) ok "$name" ;;
      bad) bad "$name" "$detail" ;;
      end) ended=1 ;;
    esac
  done < "$TMP/page.out"
  if [ "$rc" -eq 0 ] && [ "$ended" -eq 1 ]; then ok "page checks ran to the end"
  else bad "page checks ran to the end" "node exit $rc: $(head -c 600 "$TMP/page.err")"; fi
  absent "page: no CLAUDE_ name" 'CLAUDE_' "$PAGE" 'CLAUDE_STATUS_PAGE'
  absent "page: no repo layout" 'agent-agnostic|agent-specific|tool-based' "$PAGE" 'agent-agnostic/x'
else
  bad "page.html exists" "missing: $PAGE"
fi

section() {
  awk -v want="$1" '
    BEGIN {
      head = "^#+[ \t](.*[^a-z])?"
      bold = "^[ \t]*([-*]|[0-9]+[.])?[ \t]*[*][*]"
      edge = "([^a-z]|$)"
    }
    {
      l = tolower($0)
      mine = (l ~ (head want edge)) || (l ~ (bold want edge))
      other = (l ~ /^#+[ \t]/) || (l ~ (bold "(open|update|compare|remove)" edge))
      if (mine) on = 1
      else if (other) on = 0
      if (on) print
    }' "$SKILL" > "$TMP/raw"
  join "$TMP/raw" "$TMP/$1"
}

echo "P2 skill"
if [ -f "$SKILL" ]; then
  J="$TMP/skill"
  join "$SKILL" "$J"
  awk 'NR==1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$SKILL" > "$TMP/fm"

  present "header: name equals the folder" "^name: *$(basename "$DIR") *$" "$TMP/fm"
  present "header: one-line description" '^description: *[^ >|]' "$TMP/fm"
  absent "header: no ': ' in description" '^description: .*: ' "$TMP/fm" 'description: a: b'
  present "header: domain" '^domain: *universal *$' "$TMP/fm"
  present "header: rules" '^rules: *\[ *verify-dont-assume, *model-policy, *artifact-locations *\] *$' "$TMP/fm"
  present "header: model" '^model: *sonnet *$' "$TMP/fm"
  present "header: model-fallback" '^model-fallback: *\[ *gemini-pro *\] *$' "$TMP/fm"
  absent "header: no context line" '^context:' "$TMP/fm" 'context: fork'

  if [ -f "$ORCH" ]; then
    s=$(wc -w < "$SKILL"); o=$(wc -w < "$ORCH")
    if [ "$s" -le $((o * 22 / 10)) ]; then ok "skill is short"; else bad "skill is short" "$s words, orchestrate $o"; fi
  else
    bad "skill is short" "missing: $ORCH"
  fi

  for a in open update compare remove; do
    section "$a"
    if [ -s "$TMP/$a" ] && hit '[a-z]' "$TMP/$a"; then ok "action section: $a"; else bad "action section: $a" "no heading or bold name"; fi
  done

  present "open: returns id and link" 'id.{0,20}link|link.{0,20}id' "$TMP/open"
  present "open: title rule" 'Agent work: ' "$TMP/open"
  present "open: main checkout folder" 'main checkout' "$TMP/open"
  present "open: lookup readme first, then own artifacts" '<docs-root>/README\.md.*own artifacts' "$TMP/open"
  present "open: publishes page.html" 'page\.html' "$TMP/open"
  present "open: look-only run can do it" 'look-only' "$J"
  present "open: declares the database" '(capability|database).{0,40}`db`|`db`.{0,40}(capability|database)' "$J"
  present "open: never delete a page without a yes" "never delete[^.]*page[^.]*(user.{1,3}s yes|says yes|yes)" "$J"

  present "update: record path" 'runs/<run-name>' "$TMP/update"
  present "update: one record per run" 'one record per run' "$J"
  present "update: version check" 'version' "$TMP/update"
  present "update: parts relative to the repo root" "relative to the repo.{1,3}s root folder" "$TMP/update"
  present "update: no secrets" 'secrets' "$J"
  present "update: never republish for data" '(never|not) republish' "$J"

  present "compare: reads runs/" 'runs/' "$TMP/compare"
  present "compare: whole path segments" 'whole (path )?segments' "$J"
  present "compare: trailing slash" 'trailing slash' "$J"

  present "remove: record path" 'runs/<run-name>' "$TMP/remove"
  present "remove: version check" 'version' "$TMP/remove"
  present "remove: done/ only for merged work" 'done/[^.]*merge|merge[^.]*done/' "$J"

  present "next/ list" 'next/' "$J"
  present "saved/ from unfinished-items.md" 'unfinished-items\.md' "$J"
  present "saved/: add and update only" 'adds? and updates?' "$J"
  present "saved/: remove only its own run's entry" 'own run' "$J"

  present "tab name order" 'chat name.{0,120}PR number.{0,120}run name' "$J"
  present "tab name: after the last |" 'after the last `?\\?\|' "$J"
  present "tab name: chat name wins after a PR opens" 'wins.{0,80}PR|PR.{0,80}wins' "$J"
  present "tab name: example title" 'Dae Games \\?\| ToB' "$J"
  present "tab name: example result" '`ToB`' "$J"
  present "no chat name: no |" '(no|without( a)?) `?\\?\|' "$J"
  present "no chat name: nothing follows" 'nothing (follows|after)' "$J"
  present "no chat name: title cannot be read" '(cannot|can.t) (be )?read' "$J"
  present "no chat name: terminal example" 'terminal' "$J"
  present "reads this session title" 'this session' "$J"
  present "never changes a title" 'never (changes?|renames?|sets?|edits?) (a |the |any )?(session.{1,3}s? )?title' "$J"

  present "names the artifact tools" 'artifact tools' "$J"
  present "names the question wizard" 'question wizard' "$J"
  present "names the app's session tools" 'session tools' "$J"
  present "docs root readme" '<docs-root>/README\.md' "$J"
  present "dae owns the on/off decision" '`?dae`?.{0,40}(skill )?owns' "$J"

  absent "skill: no CLAUDE_ name" 'CLAUDE_' "$SKILL" 'CLAUDE_STATUS_PAGE'
  absent "skill: no Claude-only tool names" \
    'AskUserQuestion|SendMessage|TaskStop|Skill tool|Agent tool|subagent_type|run_in_background' \
    "$SKILL" 'use AskUserQuestion'
  absent "skill: no repo layout" 'agent-agnostic|agent-specific|tool-based' "$SKILL" 'tool-based/x'
else
  bad "SKILL.md exists" "missing: $SKILL"
fi

echo "P2 AGENTS.md row"
if [ -f "$AGENTS" ]; then
  awk '/^#+ |^\*\*/ { on = (tolower($0) ~ /entry points/) } on' "$AGENTS" > "$TMP/entry"
  present "control: Entry points table found" '^\|.*Skill.*\|.*Invoke.*\|.*What it drives.*\|' "$TMP/entry"
  present "status-page row, three columns" '^\|[^|]*status-page[^|]*\|[^|]*/status-page[^|]*\|[^|]+\| *$' "$TMP/entry"
else
  bad "AGENTS.md exists" "missing: $AGENTS"
fi

echo "---"
echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
