#!/usr/bin/env bash
# Contract test: scripts/pick-tests.py and the AGENTS.md section that names it.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO_ROOT/scripts/pick-tests.py"

PASS=0
FAIL=0
SCRATCH="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SCRATCH"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
export PYTHONDONTWRITEBYTECODE=1

pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }

if [ ! -f "$SRC" ]; then
  fail "scripts/pick-tests.py exists"
  echo "passed: $PASS failed: $FAIL"
  exit 1
fi

mkrepo() {
  R="$SCRATCH/$1"
  mkdir -p "$R/scripts" "$R/tests"
  git -C "$R" init -q -b main
  cp "$SRC" "$R/scripts/pick-tests.py"
}

files() {
  local f
  for f in "$@"; do
    mkdir -p "$(dirname "$R/$f")"
    echo "$f" >"$R/$f"
  done
}

mk() {
  local name="$1"
  shift
  mkdir -p "$(dirname "$R/tests/$name.test.sh")"
  printf '%s\n' "$@" >"$R/tests/$name.test.sh"
}

run_in() {
  local cwd="$1" script="$2"
  shift 2
  (cd "$cwd" && timeout 60 python3 "$script" "$@") >"$SCRATCH/out" 2>"$SCRATCH/err"
  RC=$?
}

run() { run_in "$R" "$R/scripts/pick-tests.py" "$@"; }

real() { run_in "$REPO_ROOT" "$REPO_ROOT/scripts/pick-tests.py" "$@"; }

show() { echo "  rc=$RC"; sed 's/^/  out: /' "$SCRATCH/out"; sed 's/^/  err: /' "$SCRATCH/err"; }

check() {
  local label="$1"
  shift
  if "$@"; then pass "$label"; else fail "$label"; show; fi
}

out_is() {
  local want="" n
  for n in "$@"; do want+="tests/$n.test.sh"$'\n'; done
  [ "$RC" -eq 0 ] && printf '%s' "$want" | cmp -s - "$SCRATCH/out"
}

out_has() { [ "$RC" -eq 0 ] && grep -Fxq -e "tests/$1.test.sh" "$SCRATCH/out"; }
out_lacks() { [ "$RC" -eq 0 ] && ! grep -Fxq -e "tests/$1.test.sh" "$SCRATCH/out"; }
err_has() { [ "$RC" -eq 0 ] && grep -Fxq -e "$1" "$SCRATCH/err"; }
err_is() { [ "$RC" -eq 0 ] && printf '%s\n' "$1" | cmp -s - "$SCRATCH/err"; }
no_skip_for() { [ "$RC" -eq 0 ] && ! grep -Fq -e "skipped: $1 ->" "$SCRATCH/err"; }
no_skips() { [ "$RC" -eq 0 ] && ! grep -q '^skipped:' "$SCRATCH/err"; }
plain() { echo "skipped: $1 -> no test names this file"; }
wide() { echo "skipped: $1 -> no test names this file; $2 folder-wide tests picked"; }

# 1: by name, sorted, each once
mkrepo byname
files data/alpha.conf data/beta.conf
mk b-two 'cat data/alpha.conf'
mk a-one 'cat "$x/alpha.conf"' 'grep q alpha.conf'
mk c-other 'cat data/beta.conf'
run data/alpha.conf
check "1: two naming tests printed, sorted, once each" out_is a-one b-two
check "1: no skipped line for a named file" no_skips
run data/alpha.conf data/alpha.conf
check "1: a file given twice still prints each test once" out_is a-one b-two
run ./data/alpha.conf
check "CLI: ./ path" out_is a-one b-two
run "$R/data/alpha.conf"
check "CLI: absolute path inside the repo" out_is a-one b-two
run_in "$SCRATCH" "$R/scripts/pick-tests.py" data/alpha.conf
check "CLI: path is relative to the repo root from another folder" out_is a-one b-two
rm "$R/data/alpha.conf"
run data/alpha.conf
check "CLI: a deleted file path is valid" out_is a-one b-two
ln -s beta.conf "$R/data/link.conf"
mk d-link 'cat data/link.conf'
run data/link.conf
check "CLI: a symlink argument is not followed" out_is d-link
run data/nobody.txt
check "CLI: exit 0 and empty stdout when nothing is picked" out_is

# 2: tests are read, never run
mkrepo norun
files data/alpha.conf
MARK="$SCRATCH/norun-marker"
mk marker "touch '$MARK'" 'cat data/alpha.conf'
run data/alpha.conf
check "2: the marker test is picked" out_is marker
check "2: the marker test was not run" test ! -e "$MARK"

# 3: whole-word boundaries
mkrepo words
files lib/foo.sh
mk hit 'bash lib/foo.sh'
mk n-dash 'bash my-foo.sh'
mk n-suffix 'bash foo.sh-old'
mk n-under 'bash my_foo.sh'
mk n-letter 'bash xfoo.sh'
mk n-digit 'bash foo.sh2'
mk n-dot 'bash my.foo.sh'
run lib/foo.sh
check "3: only the whole word matches" out_is hit

mkrepo comment
files data/alpha.conf
mk in-comment '# reads alpha.conf'
run data/alpha.conf
check "A: a name in a comment counts" out_is in-comment

# Reading a test: expansion
mkrepo expand
files data/alpha.conf
mk e-plain 'N=alpha' 'cat "$N.conf"'
mk e-brace '  local N="alpha"' '  cat "${N}.conf"'
mk e-readonly "readonly N='alpha'" 'cat "$N.conf"'
mk e-export 'export N=alpha' 'M="$N.conf"' 'cat "$M"'
mk e-before 'cat "$N.conf"' 'N=alpha'
mk e-unset 'cat "$N.conf"'
run data/alpha.conf
check "read: assignments expand, only downward, only in the same test" out_is e-brace e-export e-plain e-readonly

mkrepo loop
files data/alpha.conf
mk selfref 'P="$P:x"' 'A="$B"' 'B="$A"' 'echo "$P $A $B"' 'cat data/alpha.conf'
run data/alpha.conf
check "read: self-referring values terminate" out_is selfref

# 4: common names need the parent folder
mkrepo skillmd
files skills/a/SKILL.md skills/b/SKILL.md
mk a-direct 'cat a/SKILL.md'
mk b-direct 'cat b/SKILL.md'
mk a-var 'D="$REPO_ROOT/skills/a"' 'cat "$D/SKILL.md"'
mk bare 'echo SKILL.md'
mk near 'cat extra-a/SKILL.md'
run skills/a/SKILL.md
check "4: a/SKILL.md picks only its own tests" out_is a-direct a-var
check "4: no skipped line" no_skips

mkrepo skillvar
files skills/a/SKILL.md
mk a-var 'D="$REPO_ROOT/skills/a"' 'cat "$D/SKILL.md"'
run skills/a/SKILL.md
check "4: the variable form is picked" out_is a-var
check "4: the variable form names the file" no_skips

mkrepo skillquote
files skills/a/SKILL.md
mk a-quoted 'D="$REPO_ROOT/skills/a"' 'cat "$D"/SKILL.md'
run skills/a/SKILL.md
check "read: \"\$D\"/x reads as \"\$D/x\"" out_is a-quoted
check "read: quoted-prefix form names the file" no_skips

for name in AGENTS.md README.md; do
  mkrepo "parent-$name"
  files "sub/$name"
  mk with-parent "cat sub/$name"
  mk bare "cat $name"
  run "sub/$name"
  check "A: nested $name needs its parent folder" out_is with-parent
done

for name in SKILL.md AGENTS.md README.md; do
  mkrepo "top-$name"
  files "$name"
  mk r-repo-root "cat \"\$REPO_ROOT/$name\""
  mk r-root "cat \"\$ROOT/$name\""
  mk bare "cat $name"
  mk nested "cat sub/$name"
  mk other-var "cat \"\$HERE/$name\""
  run "$name"
  check "A: top-level $name matches only \$REPO_ROOT/ or \$ROOT/" out_is r-repo-root r-root
done

# 5: a changed test
mkrepo self
mk z-self 'true'
mk caller 'bash tests/z-self.test.sh'
mk caller-gone 'bash tests/gone.test.sh'
run tests/z-self.test.sh
check "5: a changed test picks itself and its namers" out_is caller z-self
check "5: no skipped line for a changed test" no_skips
run tests/gone.test.sh
check "5: a deleted test is not printed, its namers are" out_is caller-gone

mkrepo lonetest
mk solo 'true'
run tests/solo.test.sh
check "B: a test nothing names picks itself" out_is solo
check "B: and is not reported as unnamed" no_skips

mkrepo nested
files data/alpha.conf
mk top 'cat data/alpha.conf'
mk sub/deep 'cat data/alpha.conf'
printf 'cat data/alpha.conf\n' >"$R/tests/helper.sh"
run data/alpha.conf
check "tests: only tests/*.test.sh directly in tests/" out_is top

# 6: by folder
crepo() {
  mkrepo "$1"
  shift
  files lib/deep/x.md lib/rules/x.md lib/rules/other.md lib/rules/sub/z.md \
    lib/hooks/x.sh lib/any/deep/x.md lib/any/x.md lib/any/y.md lib/any/y.sh \
    lib/any/sub/q.txt lib/any/other/q.txt
  mk folder "$@"
}

covers() {
  run "$2"
  check "$1: picked for $2" out_is folder
  check "$1: folder-wide line for $2" err_has "$(wide "$2" 1)"
}

misses() {
  run "$2"
  check "$1: nothing picked for $2" out_is
  check "$1: plain line for $2" err_has "$(plain "$2")"
}

crepo c-var 'DIR="$REPO_ROOT/lib"' 'find "$DIR"'
covers "6 find \$DIR" lib/deep/x.md

crepo c-root 'find "$root/lib/rules"'
covers "6 unknown \$root" lib/rules/x.md

crepo c-arg 'grep -r x "$1/lib/rules"'
covers "6 unknown \$1" lib/rules/x.md
misses "6 unknown \$1" lib/hooks/x.sh

crepo c-glob 'python3 -c '\''' 'glob.glob(root + "/lib/rules/*.md")' \'
covers "6 python glob" lib/rules/x.md
misses "6 python glob" lib/hooks/x.sh
misses "C: * stays within one part" lib/rules/sub/z.md

crepo c-cd 'LIB="$REPO_ROOT/lib"' 'd="$LIB/$n"' 'cd "$d" && find .'
covers "6 cd then find" lib/any/deep/x.md

crepo c-brace 'LIB="$REPO_ROOT/lib"' 'cat "$LIB/${n}/x.md"'
run lib/any/x.md
check "6 \${n}/x.md: picked for lib/any/x.md" out_is folder

crepo c-brace-glob 'LIB="$REPO_ROOT/lib"' 'ls "$LIB/${n}/*.md"'
covers "C: } does not end the path" lib/any/y.md
misses "C: } does not end the path" lib/any/y.sh

crepo c-brace-dir 'LIB="$REPO_ROOT/lib"' 'ls "$LIB/${n}/sub"'
covers "C: \${n} in the middle" lib/any/sub/q.txt
misses "C: \${n} in the middle" lib/any/other/q.txt

crepo n-comment '# find "$REPO_ROOT/lib/rules"' '  # find lib/rules' 'true'
misses "6 comment" lib/rules/x.md

crepo n-assign 'D="$REPO_ROOT/lib/rules"' '  local E="$REPO_ROOT/lib/rules"' 'readonly F=lib/rules' 'export G=lib/rules'
misses "6 assignment only" lib/rules/x.md

crepo n-mkdir 'mkdir -p "$TMP/lib/rules"' '  mkdir "$REPO_ROOT/lib/rules"'
misses "6 mkdir" lib/rules/x.md

crepo n-file 'cat "$REPO_ROOT/lib/rules/other.md"'
misses "6 one other file" lib/rules/x.md

crepo n-nofolder 'find "$REPO_ROOT/lib/nothere"'
misses "C: a folder that does not exist" lib/nothere/x.md

crepo n-prefix 'find "$REPO_ROOT/library"' 'find my-lib x.lib _lib alib'
files library/a.txt
misses "C: top folder name must be exact" lib/rules/x.md

i=0
for line in 'ls lib/rules x' 'ls "lib/rules"' "ls 'lib/rules'" 'f(lib/rules)' 'echo {lib/rules}' \
  'echo `ls lib/rules`' 'ls lib/rules; true' 'ls lib/rules| cat' 'echo $P:lib/rules:q' 'f lib/rules, 2' \
  'run --dir=lib/rules'; do
  i=$((i + 1))
  crepo "c-end$i" "$line"
  run lib/rules/x.md
  check "C: path ends correctly in: $line" out_is folder
done

mkrepo excluded
files tests/fixtures/q.txt
mk folder 'find "$REPO_ROOT/tests"' 'find "$REPO_ROOT/.git"'
run tests/fixtures/q.txt
check "C: tests/ is not a covering folder" out_is
check "C: tests/ fixture reported as unnamed" err_has "$(plain tests/fixtures/q.txt)"

# 7: the script's own test
own_lines=('cat lib/lonely.md' 'find "$REPO_ROOT/lib"' 'python3 scripts/pick-tests.py' 'cat "$REPO_ROOT/AGENTS.md"')

mkrepo own
files lib/lonely.md AGENTS.md
mk pick-tests "${own_lines[@]}"
run lib/lonely.md
check "7: own test not printed for lib/lonely.md" out_is
check "7: lib/lonely.md reported as unnamed" err_has "$(plain lib/lonely.md)"
run scripts/pick-tests.py
check "7: own test printed for the script" out_is pick-tests
check "7: script counts as named" no_skips
run AGENTS.md
check "7: own test printed for AGENTS.md" out_is pick-tests
check "7: AGENTS.md counts as named" no_skips
run tests/pick-tests.test.sh
check "7: own test printed when it changes" out_is pick-tests

mkrepo own-control
files lib/lonely.md
mk not-own "${own_lines[@]}"
run lib/lonely.md
check "7 control: the same text in another test does pick" out_is not-own

# 8: skipped lines
mkrepo skipped
files lib/a.md other/none.txt data/alpha.conf
mk named 'cat data/alpha.conf'
mk wide-one 'find "$REPO_ROOT/lib"'
mk wide-two 'ls "$REPO_ROOT/lib"'
run lib/a.md other/none.txt data/alpha.conf
check "8: all picks printed, exit 0" out_is named wide-one wide-two
check "8: folder-wide count" err_has "$(wide lib/a.md 2)"
check "8: plain skipped line" err_has "$(plain other/none.txt)"
check "8: no skipped line for the named file" no_skip_for data/alpha.conf
run "$R/other/none.txt"
check "8: skipped path is relative to the repo root" err_has "$(plain other/none.txt)"

# 9: docs and plans
mkrepo docs
files docs/guide.md project-plans/p/plan.md data/alpha.conf
mk names-docs 'cat docs/guide.md project-plans/p/plan.md' 'find "$REPO_ROOT/docs"'
mk named 'cat data/alpha.conf'
run docs/guide.md project-plans/p/plan.md
check "9: docs and plans pick nothing" out_is
check "9: the one docs line" err_is "skipped: docs/ and project-plans/ (2 files) -> docs and plans pick no tests"
run docs/guide.md
check "9: same wording for one file" err_is "skipped: docs/ and project-plans/ (1 files) -> docs and plans pick no tests"
run docs/guide.md data/alpha.conf
check "9: other files still picked beside docs" out_is named
run data/alpha.conf
check "9: no docs line without docs files" no_skips

# 10: --since
mkrepo since
files data/kept.txt data/dirty.txt data/oldname.txt data/gone.txt data/stagedold.txt \
  data/onbase.txt data/still.txt
echo 'data/secret.txt' >"$R/.gitignore"
for n in kept dirty oldname newname gone stagedold stagednew fresh nested secret onbase still; do
  mk "t-$n" "cat $n.txt"
done
git -C "$R" add -A
git -C "$R" commit -q -m base
git -C "$R" checkout -q -b work
echo more >>"$R/data/kept.txt"
git -C "$R" mv data/oldname.txt data/newname.txt
git -C "$R" commit -q -a -m work
git -C "$R" checkout -q main
echo more >>"$R/data/onbase.txt"
git -C "$R" commit -q -a -m ahead
git -C "$R" checkout -q work
echo more >>"$R/data/dirty.txt"
rm "$R/data/gone.txt"
git -C "$R" mv data/stagedold.txt data/stagednew.txt
files data/fresh.txt data/newdir/nested.txt data/secret.txt
since=(t-dirty t-fresh t-gone t-kept t-nested t-newname t-oldname t-stagednew t-stagedold)
run --since main
check "10: committed, uncommitted, untracked, renamed, deleted; not ignored or base-only" out_is "${since[@]}"
mkdir -p "$SCRATCH/elsewhere"
git -C "$SCRATCH/elsewhere" init -q
run_in "$SCRATCH/elsewhere" "$R/scripts/pick-tests.py" --since main
check "10: same list from inside another repo" out_is "${since[@]}"
run_in "$R/data" "$R/scripts/pick-tests.py" --since main
check "10: same list from a subfolder" out_is "${since[@]}"

# 11: exit 2
refuses() {
  local label="$1"
  shift
  run "$@"
  if [ "$RC" -eq 2 ] && [ ! -s "$SCRATCH/out" ] && [ -s "$SCRATCH/err" ] &&
    ! grep -q '^Traceback' "$SCRATCH/err"; then
    pass "11: $label"
  else
    fail "11: $label"
    show
  fi
}
refuses "no arguments"
refuses "--since with files" --since main data/kept.txt
refuses "unknown ref" --since no-such-ref
refuses "absolute path outside the repo" "$SCRATCH/elsewhere/a.txt"
refuses "relative path outside the repo" ../outside.txt

# 12: this repo
row() {
  local file="$1" kind="$2" n
  shift 2
  real "$file"
  for n in "$@"; do
    check "12: $file picks $n" out_has "$n"
  done
  if [ "$kind" = named ]; then
    check "12: $file has no skipped line" no_skip_for "$file"
  else
    check "12: $file reports a folder-wide count" \
      grep -Eq "^skipped: ${file//./\\.} -> no test names this file; [1-9][0-9]* folder-wide tests picked$" "$SCRATCH/err"
  fi
}

row agent-agnostic/rules/push-policy.md named \
  push-policy-rule agent-headers neutral-wording test-scope-wiring
row agent-agnostic/rules/no-unrequested-art.md folder \
  agent-headers neutral-wording test-scope-wiring
row agent-agnostic/hooks/common-helpers.sh folder \
  agy-port neutral-wording test-scope-wiring
row agent-agnostic/skills/explore/SKILL.md folder \
  agy-port caveman-vendored dae-asking neutral-wording review-gates-spec test-scope-wiring
row agent-agnostic/skills/dae/SKILL.md named \
  dae-asking dae-spec-wiring push-pr-confirmation push-pr-gate-refusal review-gates-spec \
  test-scope-wiring agy-port caveman-vendored neutral-wording

# 13
real docs/changelog
check "13: docs/changelog picks no test" out_is

# 1.2
has_text() { grep -Fq -e "$1" "$REPO_ROOT/AGENTS.md"; }
RC=0
: >"$SCRATCH/out"
: >"$SCRATCH/err"
check "1.2: AGENTS.md has the section heading" grep -qx '## Picking tests' "$REPO_ROOT/AGENTS.md"
check "1.2: AGENTS.md holds 'selector'" grep -qw 'selector' "$REPO_ROOT/AGENTS.md"
check "1.2: AGENTS.md holds the command" has_text 'python3 scripts/pick-tests.py --since'
check "1.2: AGENTS.md holds '- skipped:'" has_text '- skipped:'
check "1.2: the folder tree names pick-tests.py" grep -Eq '── scripts/.*pick-tests\.py' "$REPO_ROOT/AGENTS.md"
check "1.2: scripts/pick-tests.py exists" test -f "$REPO_ROOT/scripts/pick-tests.py"
check "1.1: scripts/pick-tests.py is executable" test -x "$REPO_ROOT/scripts/pick-tests.py"
real AGENTS.md
check "1.2: AGENTS.md picks this test" out_has pick-tests
real scripts/pick-tests.py
check "1.2: the script picks this test" out_has pick-tests

echo
echo "passed: $PASS failed: $FAIL"
[ "$FAIL" -eq 0 ]
