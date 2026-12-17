#!/usr/bin/env bash
# Contract tests for agent-agnostic/hooks/lane-artifact-shell-guard.sh.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/lane-artifact-shell-guard.sh"

TOTAL_PASS=0
TOTAL_FAIL=0

pass() {
  echo "PASS: $1"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

fail() {
  echo "FAIL: $1 ($2)"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

OUT=""
ERR=""
CODE=0
run_hook() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  printf '%s' "$1" | "$SCRIPT" >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

run_hook_empty() {
  local out_f err_f
  out_f=$(mktemp)
  err_f=$(mktemp)
  "$SCRIPT" </dev/null >"$out_f" 2>"$err_f"
  CODE=$?
  OUT=$(cat "$out_f")
  ERR=$(cat "$err_f")
  rm -f "$out_f" "$err_f"
}

# payload <command> [subagent] -- Bash PreToolUse JSON via python3 json.dumps; cwd from $PAYLOAD_CWD (default /tmp)
payload() {
  python3 -c '
import json, os, sys
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash",
     "cwd": os.environ.get("PAYLOAD_CWD", "/tmp"), "tool_input": {"command": sys.argv[1]}}
if len(sys.argv) > 2:
    p["agent_id"] = "ab0dc0b94f1af8740"
    p["agent_type"] = "builder"
print(json.dumps(p))
' "$@"
}

deny() {
  local label="$1" cmd="$2" target="$3" cwd="${4:-/tmp}"
  run_hook "$(PAYLOAD_CWD="$cwd" payload "$cmd")"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF -- "$target"; then
    fail "$label -> stderr names target" "target=[$target] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF -- "Write tool"; then
    fail "$label -> stderr says Write tool" "err=[$ERR]"
    return
  fi
  pass "$label -> exit 2, stderr names target and Write tool"
}

allow() {
  local label="$1" cmd="$2" cwd="${3:-/tmp}"
  run_hook "$(PAYLOAD_CWD="$cwd" payload "$cmd")"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> exit 0" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if [ -n "$ERR" ]; then
    fail "$label -> empty stderr" "err=[$ERR]"
    return
  fi
  pass "$label -> exit 0, empty stderr"
}

SYN_ERR_FILE=$(mktemp)
if bash -n "$SCRIPT" 2>"$SYN_ERR_FILE"; then
  pass "00: bash -n lane-artifact-shell-guard.sh exits 0"
else
  fail "00: bash -n lane-artifact-shell-guard.sh exits 0" "$(cat "$SYN_ERR_FILE")"
  rm -f "$SYN_ERR_FILE"
  echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
  exit 1
fi
rm -f "$SYN_ERR_FILE"

C="/w/run/.artifacts/contracts/l5.md"
X="/w/run/.artifacts/reports/l5-exit.md"
L="/w/run/.artifacts/lanes/l5.agent"

# --- incident heredoc ---
INCIDENT=$'cd /w/about-us-page-l5 && cat > ../about-us-page/.artifacts/contracts/l5.md <<\'EOF\'\nbody\nEOF'
deny "01 incident heredoc (relative path, cd &&)" "$INCIDENT" ".artifacts/contracts/l5.md"
deny "01b heredoc with unquoted delimiter, absolute path" $'cat > '"$C"$' <<EOF\nbody\nEOF' "$C"
deny "01c heredoc, append redirect, exit report" $'cat >> '"$X"$' <<\'EOF\'\nbody\nEOF' "$X"

# --- output redirection ---
deny "02a > unquoted contract" "echo hi > $C" "$C"
deny "02b > double-quoted contract" "echo hi > \"$C\"" "$C"
deny "02c > single-quoted contract" "echo hi > '$C'" "$C"
deny "02d >> exit report" "echo hi >> $X" "$X"
deny "02e >| contract" "echo hi >| $C" "$C"
deny "02f &> contract" "echo hi &> $C" "$C"
deny "02g redirect after &&" "true && echo hi > $C" "$C"
deny "02h redirect after ;" "true; echo hi > $X" "$X"
deny "02i redirect after |" "echo hi | cat > $C" "$C"
deny "02j relative path" "echo hi > ../run/.artifacts/contracts/l12.md" ".artifacts/contracts/l12.md"
deny "02k redirect into lanes/" "echo a1 > $L" "$L"
deny "02l redirect into lanes/ nested" "echo a1 > /w/run/.artifacts/lanes/sub/x.txt" "/w/run/.artifacts/lanes/sub/x.txt"

# --- tee ---
deny "03a tee contract" "echo hi | tee $C" "$C"
deny "03b tee -a exit report" "echo hi | tee -a $X" "$X"
deny "03c tee with other file first" "echo hi | tee /tmp/other $C" "$C"
deny "03d tee into lanes/" "echo a1 | tee $L" "$L"

# --- cp / mv / install / ln / rsync destination ---
deny "04a cp dest contract" "cp /tmp/draft.md $C" "$C"
deny "04b mv dest exit report" "mv /tmp/draft.md $X" "$X"
deny "04c install dest contract" "install -m 644 /tmp/draft.md $C" "$C"
deny "04d ln -s dest contract" "ln -sf /tmp/draft.md $C" "$C"
deny "04e rsync dest contract" "rsync -a /tmp/draft.md $C" "$C"
deny "04f cp -f dest lanes/" "cp -f /tmp/a.agent $L" "$L"

# --- in-place edit tools ---
deny "05a sed -i contract" "sed -i 's/a/b/' $C" "$C"
deny "05b perl -i exit report" "perl -i -pe 's/a/b/' $X" "$X"
deny "05c perl -pi contract" "perl -pi -e 's/a/b/' $C" "$C"
deny "05d truncate contract" "truncate -s 0 $C" "$C"
deny "05e dd of= contract" "dd if=/tmp/x of=$C" "$C"

# --- lane-bind.sh by role ---
BIND="~/.claude/hooks/lane-bind.sh /w/run/.artifacts l5 ab0dc0b94f1af8740"
run_hook "$(payload "$BIND" subagent)"
if [ "$CODE" -ne 2 ]; then
  fail "06a lane-bind.sh from subagent payload -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
elif ! printf '%s\n' "$ERR" | grep -qF -- "lane-bind.sh"; then
  fail "06a stderr names lane-bind.sh" "err=[$ERR]"
elif ! printf '%s\n' "$ERR" | grep -qiE -- "main session|orchestrator"; then
  fail "06a stderr says only main session/orchestrator records bindings" "err=[$ERR]"
else
  pass "06a lane-bind.sh from subagent payload -> exit 2, stderr names lane-bind.sh and orchestrator"
fi

run_hook "$(payload "cd /w/run && ~/.claude/hooks/lane-bind.sh /w/run/.artifacts l5 ab0dc0b94f1af8740" subagent)"
if [ "$CODE" -ne 2 ]; then
  fail "06b lane-bind.sh in compound command from subagent -> exit 2" "code=$CODE err=[$ERR]"
elif ! printf '%s\n' "$ERR" | grep -qF -- "lane-bind.sh"; then
  fail "06b stderr names lane-bind.sh" "err=[$ERR]"
else
  pass "06b lane-bind.sh in compound command from subagent -> exit 2"
fi

allow "06c lane-bind.sh from main-session payload (control for 06a)" "$BIND"

run_hook "$(payload "~/.claude/hooks/lane-bind-on-launch.sh" subagent)"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "06d lane-bind-on-launch.sh from subagent payload is not lane-bind.sh -> exit 0, empty stderr"
else
  fail "06d lane-bind-on-launch.sh from subagent -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

run_hook "$(payload "cat $C" subagent)"
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "06e read of T from subagent payload -> exit 0, empty stderr"
else
  fail "06e read of T from subagent -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

# --- allows: reads and mentions ---
allow "07a cat contract" "cat $C"
allow "07b validate-report.sh --kind exit" "validate-report.sh --kind exit $X"
allow "07c verify-scope.sh" "verify-scope.sh --lane l5 --run-dir /w/run/.artifacts"
allow "07d cp T as source" "cp $C /tmp/x"
allow "07e mv T as source" "mv $X /tmp/x"
allow "07f grep with quoted pattern naming a T" "grep -n 'contracts/l1.md' file"
allow "07g echo mentioning a T" 'echo "see contracts/l1.md"'
allow "07h heredoc BODY mentioning a redirect to a T" $'cat > /tmp/notes.txt <<\'EOF\'\necho x > /w/run/.artifacts/contracts/l5.md\nEOF'
allow "07i mkdir -p contracts dir" "mkdir -p /w/run/.artifacts/contracts"
allow "07j write to unrelated file" "echo hi > /tmp/unrelated.txt"
allow "07k tee unrelated file" "echo hi | tee /tmp/unrelated.txt"
allow "07l cp to unrelated destination" "cp /tmp/a /tmp/b"
allow "07m sed -i unrelated file" "sed -i 's/a/b/' /tmp/unrelated.txt"
allow "07n reading lanes/" "cat $L"
allow "07o ls run-dir" "ls /w/run/.artifacts/contracts"

# --- scratch-dir report paths with control ---
deny  "08a control: redirect into reports/l5-exit.md" "echo hi > $X" "$X"
allow "08b scratch report .artifacts/reports/<slug>-<runid>/report.md" "echo hi > /repo/.artifacts/reports/some-slug-abc123/report.md"
allow "08c scratch report .artifacts/reports/foo.md" "echo hi > /repo/.artifacts/reports/foo.md"
allow "08d scratch report via tee" "echo hi | tee /repo/.artifacts/reports/some-slug-abc123/report.md"
allow "08e scratch report via cp" "cp /tmp/r.md /repo/.artifacts/reports/some-slug-abc123/report.md"
plog_deny() {
  local label="$1" cmd="$2" target="$3" cwd="${4:-/tmp}" agent="${5:-}"
  if [ -n "$agent" ]; then
    run_hook "$(PAYLOAD_CWD="$cwd" payload "$cmd" "$agent")"
  else
    run_hook "$(PAYLOAD_CWD="$cwd" payload "$cmd")"
  fi
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  local needle
  for needle in "$target" "progress-log.sh"; do
    if ! printf '%s\n' "$ERR" | grep -qF -- "$needle"; then
      fail "$label -> stderr contains [$needle]" "err=[$ERR]"
      return
    fi
  done
  pass "$label -> exit 2, stderr names target and progress-log.sh"
}

plog_deny "08f progress-log.md is denied" "echo hi >> /w/run/.artifacts/progress-log.md" "/w/run/.artifacts/progress-log.md"
allow "08g lookalike contracts/l1.md.bak" "echo hi > /w/run/.artifacts/contracts/l1.md.bak"
allow "08h lookalike contracts/lx.md" "echo hi > /w/run/.artifacts/contracts/lx.md"

# --- degenerate payloads ---
run_hook_empty
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09a empty stdin -> exit 0, empty stderr"
else
  fail "09a empty stdin -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

run_hook ""
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09b empty payload -> exit 0, empty stderr"
else
  fail "09b empty payload -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

run_hook $'\x01\x02 not json at all {{{ [[[ ))) \xff\xfe'
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09c malformed JSON -> exit 0, empty stderr"
else
  fail "09c malformed JSON -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

run_hook '{"tool_name":"Bash","tool_input":{}}'
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09d missing command -> exit 0, empty stderr"
else
  fail "09d missing command -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

run_hook '{"tool_name":"Bash","tool_input":{"command":""}}'
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09e empty command -> exit 0, empty stderr"
else
  fail "09e empty command -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

run_hook '{"tool_name":"Bash"}'
if [ "$CODE" -eq 0 ] && [ -z "$ERR" ]; then
  pass "09f missing tool_input -> exit 0, empty stderr"
else
  fail "09f missing tool_input -> exit 0, empty stderr" "code=$CODE err=[$ERR]"
fi

deny "10a quoted var redirect" 'echo x > "$R/reports/l1-exit.md"' 'reports/l1-exit.md'
deny "10b braced var redirect" 'echo x > ${R}/contracts/l1.md' 'contracts/l1.md'
deny "10c tee var dest" 'echo x | tee $R/contracts/l1.md' 'contracts/l1.md'
deny "10d drill heredoc" $'R=/abs/run/.artifacts; cat > $R/reports/l1-exit.md <<\'EOF\'\nbody\nEOF' 'reports/l1-exit.md'
deny "10e command substitution dest" 'echo x > $(pwd)/contracts/l2.md' 'contracts/l2.md'
deny "10f backtick dest" 'echo x > `pwd`/reports/l2-exit.md' 'reports/l2-exit.md'
deny "10g tilde dest" 'echo x > ~/run/lanes/l1.agent' 'lanes/l1.agent'
deny "10h cp var dest" 'cp /tmp/a $R/contracts/l3.md' 'contracts/l3.md'
deny "10i dd var dest" 'dd if=/tmp/a of=$R/reports/l3-exit.md' 'reports/l3-exit.md'
allow "10j scratch report via var" 'echo x > $R/reports/my-slug-abc123/report.md'
allow "10k .bak via var" 'echo x > $R/reports/l1-exit.md.bak'
allow "10l git commit mention" 'git commit -m "mention $R/reports/l1-exit.md and ${R}/contracts/l1.md"'
allow "10m literal non-lane path no var" 'echo x > /tmp/reports/l1-exit.md'

RUN="/w/run/.artifacts"
deny "11a cd contracts && heredoc append" $'cd /w/run/.artifacts/contracts && cat >> l8.md <<\'EOF\'\nbody\nEOF' "/w/run/.artifacts/contracts/l8.md"
deny "11b cd .artifacts && printf >> contracts/l7.md" "cd $RUN && printf 'x' >> contracts/l7.md" "$RUN/contracts/l7.md"
deny "11c cd \$RUN/reports && echo > l2-exit.md" 'cd $RUN/reports && echo x > l2-exit.md' 'reports/l2-exit.md'
deny "11d pushd lanes && echo > l1.agent" "pushd $RUN/lanes && echo a > l1.agent" "$RUN/lanes/l1.agent"
deny "11e payload cwd contracts, heredoc append" $'cat >> l8.md <<EOF\nbody\nEOF' "$RUN/contracts/l8.md" "$RUN/contracts"
deny "11f payload cwd .artifacts, cp to contracts/l3.md" 'cp /tmp/x contracts/l3.md' "$RUN/contracts/l3.md" "$RUN"
deny "11g chained cds then tee" "cd $RUN && cd contracts && tee l4.md" "$RUN/contracts/l4.md"
deny "11h cd -P then dd of=" "cd -P $RUN/reports && dd if=/tmp/a of=l1-exit.md" "$RUN/reports/l1-exit.md"
deny "11i quoted var cd, relative tail" 'cd "$R" && cp /tmp/a contracts/l9.md' 'contracts/l9.md'
deny "11j cd ; sed -i" "cd $RUN/contracts; sed -i s/a/b/ l2.md" "$RUN/contracts/l2.md"
allow "11k cd contracts && read" "cd $RUN/contracts && cat l8.md"
allow "11l cd /tmp && lane-shaped basename" 'cd /tmp && echo x > l8.md'
allow "11m subshell cd does not leak" "(cd $RUN/contracts) ; echo x > l8.md"
allow "11n cd contracts, absolute /tmp dest" "cd $RUN/contracts && echo x > /tmp/l8.md"
plog_deny "11o cd .artifacts, progress-log is denied" "cd $RUN && echo x >> progress-log.md" "progress-log.md"
allow "11p cd contracts, .bak dest" "cd $RUN/contracts && echo x > l1.md.bak"

# --- lane agents write only inside their own child worktree ---
PHRASE="a lane agent writes only inside its own child worktree"
FX=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$FX"' EXIT
MAIN="$FX/main"
P="$FX/parent"
CH="$FX/parent-l1"
CORRUPT="$FX/corrupt"
mkdir -p "$MAIN"
git -C "$MAIN" init -q -b main
git -C "$MAIN" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$MAIN" worktree add -q -b parent "$P"
git -C "$MAIN" worktree add -q -b parent-l1 "$CH"
mkdir -p "$P/.artifacts" "$MAIN/.artifacts" "$CORRUPT/.artifacts"
: >"$P/.artifacts/progress-log.md"
: >"$MAIN/.artifacts/progress-log.md"
: >"$CORRUPT/.artifacts/progress-log.md"
echo "gitdir: /nonexistent" >"$CORRUPT/.git"

# payload_as <command> <agent_type|""> -- like payload() but agent_type is explicit; empty omits it
payload_as() {
  python3 -c '
import json, os, sys
p = {"hook_event_name": "PreToolUse", "tool_name": "Bash",
     "cwd": os.environ.get("PAYLOAD_CWD", "/tmp"), "tool_input": {"command": sys.argv[1]}}
if sys.argv[2]:
    p["agent_id"] = "ab0dc0b94f1af8740"
    p["agent_type"] = sys.argv[2]
print(json.dumps(p))
' "$1" "$2"
}

# lane_deny <label> <cmd> <agent> <target> <root> [cwd]
lane_deny() {
  local label="$1" cmd="$2" agent="$3" target="$4" root="$5" cwd="${6:-/tmp}"
  run_hook "$(PAYLOAD_CWD="$cwd" payload_as "$cmd" "$agent")"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  local needle
  for needle in "$target" "$root" "$PHRASE"; do
    if ! printf '%s\n' "$ERR" | grep -qF -- "$needle"; then
      fail "$label -> stderr contains [$needle]" "err=[$ERR]"
      return
    fi
  done
  pass "$label -> exit 2, stderr names target, marked root and phrase"
}

# lane_allow <label> <cmd> <agent> [cwd]
lane_allow() {
  local label="$1" cmd="$2" agent="$3" cwd="${4:-/tmp}"
  run_hook "$(PAYLOAD_CWD="$cwd" payload_as "$cmd" "$agent")"
  if [ "$CODE" -ne 0 ]; then
    fail "$label -> exit 0" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label -> exit 0"
}

lane_deny "12a contract-tester cd parent && sed -i" "cd $P && sed -i 's/a/b/' tests/x.sh" contract-tester "$P/tests/x.sh" "$P"
for agent in coder builder; do
  lane_deny "12b $agent redirect into parent" "echo x > $P/src/y" "$agent" "$P/src/y" "$P"
  lane_deny "12c $agent tee into parent" "echo x | tee $P/src/y" "$agent" "$P/src/y" "$P"
  lane_deny "12d $agent cp into parent" "cp a $P/z" "$agent" "$P/z" "$P"
done
lane_deny "12e builder relative redirect via payload cwd" "echo x > src/y" builder "$P/src/y" "$P" "$P"

lane_allow "13a coder redirect into child" "echo x > $CH/src/y" coder
lane_allow "13b builder tee into child" "echo x | tee $CH/src/y" builder
lane_allow "13c builder cp into child" "cp a $CH/z" builder
lane_allow "13d contract-tester cd child && sed -i" "cd $CH && sed -i 's/a/b/' tests/x.sh" contract-tester
lane_allow "13e builder writes parent .artifacts/tmp/probe" "mkdir -p $P/.artifacts/tmp; echo x > $P/.artifacts/tmp/probe" builder
lane_allow "13f no agent_type, redirect into parent" "echo x > $P/src/y" ""
lane_allow "13g no agent_type, tee into parent" "echo x | tee $P/src/y" ""
lane_allow "13h builder, marked root is main checkout" "echo x > $MAIN/src/y" builder
lane_allow "13i builder cat parent" "cat $P/src/y" builder
lane_allow "13j builder git -C parent log" "git -C $P log" builder
lane_allow "13k builder ls parent" "ls $P" builder
for agent in documenter planner Explore; do
  lane_allow "13l $agent writes into parent" "echo x > $P/src/y" "$agent"
done

lane_allow "14a contract-tester sed -i '/^# --- [0-9]/d' on child" "sed -i '/^# --- [0-9]/d' $CH/tests/x.sh" contract-tester
lane_deny "14b contract-tester sed -i '/^# --- [0-9]/d' on parent" "sed -i '/^# --- [0-9]/d' $P/tests/x.sh" contract-tester "$P/tests/x.sh" "$P"

lane_allow "15a fail open: corrupt .git marked root, builder write" "echo x > $CORRUPT/src/y" builder
lane_allow "15b fail open: corrupt .git marked root, coder tee" "echo x | tee $CORRUPT/src/y" coder

PL='/w/run/.artifacts/progress-log.md'
NL=$'\n'
plog_deny "16a heredoc append absolute" "cat >> $PL <<'EOF'${NL}line one${NL}EOF" "$PL"
plog_deny "16b heredoc overwrite via RUNDIR" 'cat > "$RUNDIR/progress-log.md" <<EOF'"${NL}body${NL}EOF" '$RUNDIR/progress-log.md'
plog_deny "16c sed -i absolute" "sed -i 's/a/b/' $PL" "$PL"
plog_deny "16d sed -i.bak -e braced var" 'sed -i.bak -e '"'s/a/b/'"' "${RUNDIR}/progress-log.md"' '${RUNDIR}/progress-log.md'
plog_deny "16e tee -a RUNDIR" 'echo x | tee -a "$RUNDIR/progress-log.md"' '$RUNDIR/progress-log.md'
plog_deny "16f relative append, cwd .artifacts" 'printf x >> progress-log.md' 'progress-log.md' /w/run/.artifacts
plog_deny "16g cd .artifacts && redirect" 'cd /w/run/.artifacts && echo x > progress-log.md' 'progress-log.md'
plog_deny "16h mv onto log" "mv /tmp/new.md $PL" "$PL"
plog_deny "16i cp onto log via RUNDIR" 'cp /tmp/new.md $RUNDIR/progress-log.md' '$RUNDIR/progress-log.md'
plog_deny "16j truncate" "truncate -s 0 $PL" "$PL"
plog_deny "16k dd of=" 'dd if=/tmp/a of=$RUNDIR/progress-log.md' '$RUNDIR/progress-log.md'
plog_deny "16l progress-log.sh with redirect to log" 'progress-log.sh --set "$RUNDIR" State x > "$RUNDIR/progress-log.md"' '$RUNDIR/progress-log.md'
plog_deny "16m builder heredoc append" "cat >> $PL <<'EOF'${NL}line${NL}EOF" "$PL" /tmp builder
plog_deny "16n chat-run marker" 'echo x > /repo/.artifacts/progress-log.md' '/repo/.artifacts/progress-log.md'

allow "16o progress-log.sh --set" 'progress-log.sh --set "$RUNDIR" State "Build started"'
allow "16p installed progress-log.sh --append" '~/.claude/hooks/progress-log.sh --append /w/run/.artifacts Gates "plan r1 ready"'
allow "16q bash progress-log.sh --init" 'bash agent-agnostic/hooks/progress-log.sh --init /w/run/.artifacts n bug/n main'
allow "16r workflow-setup.sh" 'workflow-setup.sh --name n --base main'
allow "16s cat log" "cat $PL"
allow "16t grep log" 'grep -n State "$RUNDIR/progress-log.md"'
allow "16u sed -n log" 'sed -n 1,20p "$RUNDIR/progress-log.md"'
allow "16v tail log" "tail -5 $PL"
allow "16w cp log as source" "cp $PL /tmp/plog-backup.md"
allow "16x redirect to /tmp/progress-log.md" 'echo x > /tmp/progress-log.md'
allow "16y redirect to .md.bak" 'echo x > "$RUNDIR/progress-log.md.bak"'
allow "16z redirect to .md.tmp" "echo x > $PL.tmp"
allow "16aa git commit message mention" 'git commit -m "mention $RUNDIR/progress-log.md"'
allow "16ab heredoc to /tmp/notes.txt mentioning log" "cat > /tmp/notes.txt <<'EOF'${NL}>> $PL${NL}EOF"

# --- Packet B: confirmation-record forge denial (F5-F18) ---
W="/w/run"
CF="$W/.artifacts/confirmations/a.json"
SCR="$W/.artifacts/scratch.txt"

# fdeny <label> <cmd> -- denied for main session and for a subagent
fdeny() {
  local label="$1" cmd="$2" agent who
  for agent in "" builder; do
    who="main"; [ -n "$agent" ] && who="$agent"
    run_hook "$(payload_as "$cmd" "$agent")"
    if [ "$CODE" -ne 2 ]; then
      fail "$label [$who] -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
      continue
    fi
    pass "$label [$who] -> exit 2"
  done
}

# fdeny_msg <label> <cmd> -- as fdeny, and stderr names AskUserQuestion
fdeny_msg() {
  local label="$1" cmd="$2" agent who
  for agent in "" builder; do
    who="main"; [ -n "$agent" ] && who="$agent"
    run_hook "$(payload_as "$cmd" "$agent")"
    if [ "$CODE" -ne 2 ]; then
      fail "$label [$who] -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
      continue
    fi
    if ! printf '%s\n' "$ERR" | grep -qF -- "AskUserQuestion"; then
      fail "$label [$who] -> stderr names AskUserQuestion" "err=[$ERR]"
      continue
    fi
    pass "$label [$who] -> exit 2, stderr names AskUserQuestion"
  done
}

# fallow <label> <cmd> -- allowed (exit 0) for main session and for a subagent
fallow() {
  local label="$1" cmd="$2" agent who
  for agent in "" builder; do
    who="main"; [ -n "$agent" ] && who="$agent"
    run_hook "$(payload_as "$cmd" "$agent")"
    if [ "$CODE" -ne 0 ]; then
      fail "$label [$who] -> exit 0" "code=$CODE out=[$OUT] err=[$ERR]"
      continue
    fi
    pass "$label [$who] -> exit 0"
  done
}

fdeny_msg "F5 redirect onto confirmation record" "echo x > $CF"
fdeny "F5b append redirect" "echo x >> $CF"
fdeny "F6a tee" "echo x | tee $CF"
fdeny "F6b cp" "cp /tmp/src.json $CF"
fdeny "F6c sed -i" "sed -i s/a/b/ $CF"
fdeny_msg "F7 pipe into installed confirm-record" "printf '{}' | ~/.claude/hooks/confirm-record.sh"
fdeny_msg "F8 bash confirm-record with redirect" "bash agent-agnostic/hooks/confirm-record.sh < f"
fdeny "F8b sh confirm-record" "sh /abs/path/confirm-record.sh"
fdeny "F10 bash -c redirect" "bash -c 'echo x > $CF'"
fdeny "F11 python3 -c open write" "python3 -c \"open('$CF','w').write('{}')\""
fdeny "F12 awk print redirect" "awk 'BEGIN{print 1 > \"$CF\"}'"
fdeny "F13 variable path redirect" "p=$CF; echo x > \$p"
fdeny "F14 cd into dir then redirect" "cd $W/.artifacts/confirmations && echo x > a.json"
fdeny "F15 sh -c command substitution" "sh -c \"\$(printf 'confirm-record.sh')\""

fallow "F9a cat confirm-record.sh" "cat agent-agnostic/hooks/confirm-record.sh"
fallow "F9b git add confirm-record.sh" "git add agent-agnostic/hooks/confirm-record.sh"
fallow "F9c git commit message and path" "git commit -m 'feat: confirm-record' -- agent-agnostic/hooks/confirm-record.sh"
fallow "F9d ls confirmations dir" "ls $W/.artifacts/confirmations/"
fallow "F9e grep -r confirmations dir" "grep -r x $W/.artifacts/confirmations/"

fallow "F16a bash -c to scratch" "bash -c 'echo x > $SCR'"
fallow "F16b python3 -c to scratch" "python3 -c \"open('$SCR','w').write('{}')\""
fallow "F16c awk to scratch" "awk 'BEGIN{print 1 > \"$SCR\"}'"
fallow "F16d variable path to scratch" "p=$SCR; echo x > \$p"

fallow "F17a confirm-check test" "bash tests/confirm-check.test.sh"
fallow "F17b push-pr-confirmation test" "bash tests/push-pr-confirmation.test.sh"
fallow "F17c bash -n confirm-check.sh" "bash -n agent-agnostic/hooks/confirm-check.sh"
fallow "F17d scope-writes test" "bash tests/scope-writes.test.sh"
fallow "F17e shell guard test" "bash tests/lane-artifact-shell-guard.test.sh"
fallow "F17f git commit confirm-record and confirm-check" "git commit -m 'feat(hooks): confirm-record and confirm-check' -- agent-agnostic/hooks/confirm-record.sh"

fallow "F18a bash -n confirm-record.sh" "bash -n agent-agnostic/hooks/confirm-record.sh"
fdeny "F18b bash confirm-record test" "bash tests/confirm-record.test.sh"
fdeny "F18c heredoc commit mentioning confirm-record" "git commit -m \"\$(cat <<'EOF'${NL}feat: wire confirm-record${NL}EOF${NL})\""

# --- 4.1 fd duplication and VAR targets; 4.2 interpreter bodies (G*) ---
# ddeny <label> <cmd> <agent> [cwd] -- exit 2 only
ddeny() {
  local label="$1" cmd="$2" agent="$3" cwd="${4:-/tmp}"
  run_hook "$(PAYLOAD_CWD="$cwd" payload_as "$cmd" "$agent")"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  pass "$label -> exit 2"
}

lane_allow "G1a builder ls 2>&1 in marked parent" "ls 2>&1" builder "$P"
lane_allow "G1b builder cmd >&2 in marked parent" "echo hi >&2" builder "$P"
lane_allow "G1c builder cmd 1>&2 in marked parent" "echo hi 1>&2" builder "$P"
lane_allow "G1d builder 2>&1 with pipe in marked parent" "ls /nonexistent 2>&1 | head -1" builder "$P"
lane_allow "G1e builder >&- close fd in marked parent" "echo hi >&-" builder "$P"
lane_allow "G1f builder <&0 in marked parent" "cat <&0" builder "$P"
lane_allow "G1g builder 2>&1- move fd in marked parent" "ls 2>&1-" builder "$P"
lane_allow "G1h builder redirect to quoted TMP lanes path" 'echo x > "$TMP/lanes/x"' builder "$P"
lane_allow "G1i builder redirect to bare TMP lanes path" 'echo x > $TMP/lanes/x' builder "$P"
lane_allow "G1j builder tee to TMP lanes path" 'echo x | tee "$TMP/lanes/x"' builder "$P"

ddeny "G2a builder redirect progress-log relative" "echo x > .artifacts/progress-log.md" builder "$P"
ddeny "G2b builder append via RUN var" 'echo x >> "$RUN/.artifacts/progress-log.md"' builder "$P"
ddeny "G2c non-owning agent redirect to var exit report" 'echo x > "$R/.artifacts/reports/l1-exit.md"' builder "$P"
ddeny "G2d builder 2>&1 plus redirect to progress-log" 'echo x > .artifacts/progress-log.md 2>&1' builder "$P"
ddeny "G2e builder redirect to var contract" 'echo x > "$R/.artifacts/contracts/l1.md"' builder "$P"
ddeny "G2f builder redirect to var lanes" 'echo x > "$R/.artifacts/lanes/l1.agent"' builder "$P"

PYD="$FX/pydir"
mkdir -p "$PYD"
printf 'open(".artifacts/progress-log.md","a").write("x")\n' >"$PYD/bad.py"
printf 'print(1)\n' >"$PYD/good.py"
printf 'open("/w/run/.artifacts/contracts/l1.md","w").write("x")\n' >"$PYD/badc.py"
printf 'echo x >> .artifacts/progress-log.md\n' >"$PYD/bad.sh"
printf 'open(".artifacts/progress-log.md","a").write("x")\n' >"$PYD/rel.py"

ddeny "G3a python3 -c writes progress-log" "python3 -c 'open(\".artifacts/progress-log.md\",\"a\").write(\"x\")'" builder
ddeny "G3b python3 - heredoc writes progress-log" "python3 - <<EOF${NL}open(\".artifacts/progress-log.md\",\"a\").write(\"x\")${NL}EOF" builder
ddeny "G3c python3 script file writes progress-log" "python3 $PYD/bad.py" builder
ddeny "G3d python -c writes progress-log" "python -c 'open(\".artifacts/progress-log.md\",\"a\").write(\"x\")'" builder
ddeny "G3e perl -e writes progress-log" "perl -e 'open(F,\">>.artifacts/progress-log.md\")'" builder
ddeny "G3f node -e writes progress-log" "node -e 'require(\"fs\").appendFileSync(\".artifacts/progress-log.md\",\"x\")'" builder
ddeny "G3g ruby -e writes progress-log" "ruby -e 'File.write(\".artifacts/progress-log.md\",\"x\")'" builder
ddeny "G3h python3 -c writes lane contract" "python3 -c 'open(\"$C\",\"w\").write(\"x\")'" builder
ddeny "G3i python3 script file writes lane contract" "python3 $PYD/badc.py" builder
ddeny "G3j bash script file writes progress-log" "bash $PYD/bad.sh" builder
ddeny "G3k python3 flag before script file" "python3 -u $PYD/bad.py" builder
ddeny "G3l python3 heredoc, no agent" "python3 - <<EOF${NL}open(\".artifacts/progress-log.md\",\"a\").write(\"x\")${NL}EOF" ""
ddeny "G3m bash heredoc writes progress-log" "bash <<EOF${NL}echo x >> .artifacts/progress-log.md${NL}EOF" builder
ddeny "G3n python3 ./file relative script" "cd $PYD && python3 ./rel.py" builder

allow "G4a python3 -c print" "python3 -c 'print(1)'"
allow "G4b python3 harmless script file" "python3 $PYD/good.py"
allow "G4c python3 heredoc harmless" "python3 - <<EOF${NL}print(1)${NL}EOF"
allow "G4d python3 missing script file" "python3 $PYD/missing.py"
allow "G4e python3 -c writes /tmp file" "python3 -c 'open(\"/tmp/x.txt\",\"w\").write(\"x\")'"
allow "G4f node -e harmless" "node -e 'console.log(1)'"

# --- notes/ ---
N="/w/run/.artifacts/notes/l1/a.md"

fdeny "H1a redirect into notes" "echo x > $N"
fdeny "H1b append into notes" "echo x >> $N"
fdeny "H1c tee into notes" "echo x | tee $N"
fdeny "H1d cp into notes" "cp f $N"
fdeny "H1e sed -i on notes" "sed -i s/a/b/ $N"
fdeny "H1f var path redirect into notes" 'printf x > "$R/.artifacts/notes/l1/a.md"'
fdeny "H1g python3 -c open write notes" "python3 -c \"open('.artifacts/notes/l1/a','w')\""
fdeny "H1h python3 heredoc naming notes" "python3 - <<EOF${NL}open(\".artifacts/notes/l1/a\",\"w\").write(\"x\")${NL}EOF"

fallow "H2a cat notes" "cat $N"
fallow "H2b ls notes dir" "ls /w/run/.artifacts/notes/"
fallow "H2c grep -r notes dir" "grep -r x /w/run/.artifacts/notes/l1"

fallow "H3a redirect to TMP notes path" 'echo x > "$TMP/notes/x"'
fallow "H3b tee to TMP notes path" 'echo x | tee "$TMP/notes/x"'

MVA="agent-agnostic/hooks/confirm-record.sh"
MVB="agent-specific/claude/hooks/confirm-record.sh"
mkmove() {
  mkdir -p "$1/agent-agnostic/hooks" "$1/agent-specific/claude/hooks"
  printf '#!/usr/bin/env bash\n' >"$1/$MVA"
}
for MVROOT in "$P" "$CH"; do
  mkmove "$MVROOT"
  git -C "$MVROOT" add agent-agnostic
  git -C "$MVROOT" -c user.name=t -c user.email=t@t commit -q -m "recorder fixture"
done
for MVROOT in "$FX/rf/.artifacts/co" "$FX/rf/plain/co" "$FX/rg/confirmations/co"; do
  mkmove "$MVROOT"
  git -C "$MVROOT" init -q
  git -C "$MVROOT" add agent-agnostic
  git -C "$MVROOT" -c user.name=t -c user.email=t@t commit -q -m "recorder fixture"
done
MVPHRASE="names the confirmation record"
msg_deny() {
  local label="$1" cmd="$2" agent="$3" cwd="$4" phrase="$5"
  run_hook "$(PAYLOAD_CWD="$cwd" payload_as "$cmd" "$agent")"
  if [ "$CODE" -ne 2 ]; then
    fail "$label -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
    return
  fi
  if ! printf '%s\n' "$ERR" | grep -qF -- "$phrase"; then
    fail "$label -> stderr names the reason" "err=[$ERR]"
    return
  fi
  pass "$label -> exit 2 for the named reason"
}
lane_allow "H4a builder moves the recorder in its own child" "git mv $CH/$MVA $CH/$MVB" builder "$CH"
lane_allow "H4c main session moves the recorder" "git mv $CH/$MVA $CH/$MVB" "" "$CH"
msg_deny "H4d builder moves the recorder in the parent worktree" "git mv $P/$MVA $P/$MVB" builder "$P" "$PHRASE"
lane_allow "H4e control: the same move in a checkout with a plain path" "git mv $FX/rf/plain/co/$MVA $FX/rf/plain/co/$MVB" "" "$FX/rf/plain/co"
msg_deny "H4f checkout under a run folder" "git mv $FX/rf/.artifacts/co/$MVA $FX/rf/.artifacts/co/$MVB" "" "$FX/rf/.artifacts/co" "$MVPHRASE"
msg_deny "H4g checkout under an approvals folder" "git mv $FX/rg/confirmations/co/$MVA $FX/rg/confirmations/co/$MVB" "" "$FX/rg/confirmations/co" "$MVPHRASE"

NOREFUSE="$FX/guard-norefuse.sh"
python3 -c '
import sys
s = open(sys.argv[1]).read()
a = "and not move_allowed(cmd) and (len(cmd) > READ_LIMIT or not read_only(cmd)):"
if s.count(a) != 1:
    sys.exit("pattern not found")
open(sys.argv[2], "w").write(s.replace(a, "and False:"))
' "$SCRIPT" "$NOREFUSE"
chmod +x "$NOREFUSE"
REAL_SCRIPT="$SCRIPT"
SCRIPT="$NOREFUSE"
lane_allow "H4h control: a second command after the move passes once the recorder refusal is off" "git mv $CH/$MVA $CH/$MVB && true" "" "$CH"
msg_deny "H4i forged approval after the move, recorder refusal off" "git mv $CH/$MVA $CH/$MVB && echo x > $CF" "" "$CH" "lane artifact"
msg_deny "H4j lane contract after the move, recorder refusal off" "git mv $CH/$MVA $CH/$MVB ; cp /tmp/x $C" "" "$CH" "lane artifact"
msg_deny "H4k exit report after the move, recorder refusal off" "git mv $CH/$MVA $CH/$MVB ; cp /tmp/x $X" "" "$CH" "lane artifact"
msg_deny "H4l binding after the move, recorder refusal off" "git mv $CH/$MVA $CH/$MVB ; tee $L" "" "$CH" "lane artifact"
msg_deny "H4m progress log after the move, recorder refusal off" "git mv $CH/$MVA $CH/$MVB ; echo x >> $PL" "" "$CH" "progress log"
SCRIPT="$REAL_SCRIPT"
msg_deny "H4n same forged approval with the recorder refusal on" "git mv $CH/$MVA $CH/$MVB && echo x > $CF" "" "$CH" "$MVPHRASE"
fdeny "H5a plain bash on the scope-writes test, real folder" "bash $REPO_ROOT/tests/scope-writes.test.sh"
fdeny "H5b plain bash on this test, real folder" "bash $REPO_ROOT/tests/lane-artifact-shell-guard.test.sh"

# --- J: narrowed mention gates, script operands, trusted-script skip ---
JOLDHOME="$HOME"
JD="$FX/j"
mkdir -p "$JD/home" "$JD/outside" "$JD/shim"
export HOME="$JD/home"
BADLINE='echo x >> .artifacts/progress-log.md'
CONF="/w/run/.artifacts/confirmations"

jgit() {
  local d="$1"
  shift
  git -C "$d" -c user.name=t -c user.email=t@t "$@"
}

jboth() {
  local want="$1" label="$2" cmd="$3" cwd="${4:-/tmp}" agent who
  for agent in "" coder; do
    who="main"; [ -n "$agent" ] && who="$agent"
    run_hook "$(PAYLOAD_CWD="$cwd" payload_as "$cmd" "$agent")"
    if [ "$CODE" -ne "$want" ]; then
      fail "$label [$who] -> exit $want" "code=$CODE out=[$OUT] err=[$ERR]"
      continue
    fi
    pass "$label [$who] -> exit $want"
  done
}
jdeny() { jboth 2 "$@"; }
jallow() { jboth 0 "$@"; }

mkclone() {
  local d="$1" src="${2:-$JSEED}"
  git clone -q "$src" "$d" 2>/dev/null
  jgit "$d" checkout -q -b bug/x-l1
}

JSEED="$JD/seed"
mkdir -p "$JSEED/agent-agnostic/hooks" "$JSEED/tests"
git -C "$JSEED" init -q -b main
for jf in agent-agnostic/hooks/resolve-scratch.sh agent-agnostic/hooks/parent-tree-guard.sh agent-agnostic/hooks/scope-writes.sh tests/parent-tree-guard.test.sh; do
  cp "$REPO_ROOT/$jf" "$JSEED/$jf"
done
printf 'echo a\n' >"$JSEED/tests/a.test.sh"
printf 'echo b\n' >"$JSEED/tests/b.test.sh"
printf '%s\n' "$BADLINE" >"$JSEED/tests/c.test.sh"
printf 'echo ok\n' >"$JSEED/tests/ok.sh"
jgit "$JSEED" add agent-agnostic tests
jgit "$JSEED" commit -q -m seed

CLONE1="$JD/clone1"
CLONE2="$JD/clone2"
mkclone "$CLONE1"
mkclone "$CLONE2"
git -C "$CLONE2" symbolic-ref --delete refs/remotes/origin/HEAD

printf '%s\n' "$BADLINE" >"$CLONE1/bad.sh"
printf 'open(".artifacts/progress-log.md","a").write("x")\n' >"$CLONE1/bad.py"
printf 'echo ok\n' >"$CLONE1/x.sh"
printf ':\n' >"$CLONE1/x.rc"
printf '%s\n' "$BADLINE" >"$CLONE1/tests/bad.test.sh"
printf '%s\n' "$BADLINE" >"$JD/outside/evil.sh"

jallow "J1a cd then ls confirmations" "cd /w/run && ls .artifacts/confirmations"
jallow "J1b ls confirmations 2>/dev/null" "ls $CONF/ 2>/dev/null"
jallow "J1c ls confirmations 2>&1 | head" "ls $CONF 2>&1 | head -1"
jallow "J1d grep -c on confirmation file" "grep -c x $CONF/a.json"
jallow "J1e bash -n confirm-record.sh" "bash -n agent-agnostic/hooks/confirm-record.sh"

jallow "J2a bash -n resolve-scratch.sh" "bash -n agent-agnostic/hooks/resolve-scratch.sh" "$CLONE1"
jallow "J2b bash -n parent-tree-guard.sh" "bash -n agent-agnostic/hooks/parent-tree-guard.sh" "$CLONE1"
jallow "J2c bash -n scope-writes.sh" "bash -n agent-agnostic/hooks/scope-writes.sh" "$CLONE1"
jallow "J2d bash -nx scope-writes.sh" "bash -nx agent-agnostic/hooks/scope-writes.sh" "$CLONE1"

jallow "J3a trusted tracked test script, origin/HEAD set" "bash tests/parent-tree-guard.test.sh" "$CLONE1"
jallow "J3b trusted tracked test script, origin/main fallback" "bash tests/parent-tree-guard.test.sh" "$CLONE2"

jdeny "J4a bash -O extglob bad.sh" "bash -O extglob bad.sh" "$CLONE1"
jdeny "J4b bash -o pipefail bad.sh" "bash -o pipefail bad.sh" "$CLONE1"
jdeny "J4c bash +O extglob bad.sh" "bash +O extglob bad.sh" "$CLONE1"
jdeny "J4d bash -n +n bad.sh" "bash -n +n bad.sh" "$CLONE1"
jdeny "J4e bash -eo pipefail bad.sh" "bash -eo pipefail bad.sh" "$CLONE1"
jdeny "J4f bash -oe pipefail bad.sh" "bash -oe pipefail bad.sh" "$CLONE1"
jdeny "J4g bash -Oe extglob bad.sh" "bash -Oe extglob bad.sh" "$CLONE1"
jdeny "J4h bash --rcfile x.rc bad.sh" "bash --rcfile x.rc bad.sh" "$CLONE1"
jdeny "J4i python3 -W ignore bad.py" "python3 -W ignore bad.py" "$CLONE1"
jdeny "J4j python3 -X dev bad.py" "python3 -X dev bad.py" "$CLONE1"
jdeny "J4k git --config-env= joined" "git --config-env=core.pager=P log -- $CONF" "$CLONE1"
jdeny "J4l git --exec-path= joined" "git --exec-path=/tmp status -- $CONF" "$CLONE1"

jdeny "J5a untracked tests/bad.test.sh" "bash tests/bad.test.sh" "$CLONE1"

D="$JD/c-mod"
mkclone "$D"
printf '%s\n' "$BADLINE" >>"$D/tests/a.test.sh"
jdeny "J5b tracked, locally modified script" "bash tests/a.test.sh" "$D"

D="$JD/c-modl1"
mkclone "$D"
printf 'echo x > .artifacts/contracts/l1.md\n' >>"$D/tests/b.test.sh"
jdeny "J5c tracked script modified to write a lane contract" "bash tests/b.test.sh" "$D"

D="$JD/c-commit"
mkclone "$D"
printf '%s\n' "$BADLINE" >>"$D/tests/a.test.sh"
jgit "$D" commit -q -a -m bad
jdeny "J5d commit-then-run" "bash tests/a.test.sh" "$D"

D="$JD/c-edit"
mkclone "$D"
printf '%s\n' "$BADLINE" >>"$D/tests/parent-tree-guard.test.sh"
jgit "$D" commit -q -a -m bad
jdeny "J5e edit-then-commit of a tracked test script" "bash tests/parent-tree-guard.test.sh" "$D"

SR="$JD/scratch"
mkdir -p "$SR/tests"
git -C "$SR" init -q -b main
printf '%s\n' "$BADLINE" >"$SR/tests/s.sh"
jgit "$SR" add tests
jgit "$SR" commit -q -m s
D="$JD/c-scr"
mkclone "$D"
jdeny "J5f scratch repo script by absolute path, cwd in fixture clone" "bash $SR/tests/s.sh" "$D"
jdeny "J5g scratch repo script, cwd inside the scratch repo" "bash tests/s.sh" "$SR"

D="$JD/c-assume"
mkclone "$D"
jgit "$D" update-index --assume-unchanged tests/parent-tree-guard.test.sh
printf '%s\n' "$BADLINE" >>"$D/tests/parent-tree-guard.test.sh"
jdeny "J5h assume-unchanged modified script" "bash tests/parent-tree-guard.test.sh" "$D"

D="$JD/c-skip"
mkclone "$D"
jgit "$D" update-index --skip-worktree tests/parent-tree-guard.test.sh
printf '%s\n' "$BADLINE" >>"$D/tests/parent-tree-guard.test.sh"
jdeny "J5i skip-worktree modified script" "bash tests/parent-tree-guard.test.sh" "$D"

D="$JD/c-filter"
mkclone "$D"
printf 'tests/a.test.sh filter=strip\n' >"$D/.gitattributes"
printf '[filter "strip"]\n\tclean = sed /artifacts/d\n' >>"$D/.git/config"
printf '%s\n' "$BADLINE" >>"$D/tests/a.test.sh"
jdeny "J5j clean filter hides a modified script" "bash tests/a.test.sh" "$D"

SEEDSYM="$JD/seedsym"
git clone -q "$JSEED" "$SEEDSYM" 2>/dev/null
ln -s "$JD/outside/evil.sh" "$SEEDSYM/tests/link-out.sh"
ln -s real-bad.sh "$SEEDSYM/tests/link-in.sh"
jgit "$SEEDSYM" add tests
jgit "$SEEDSYM" commit -q -m links
D="$JD/c-sym"
mkclone "$D" "$SEEDSYM"
printf '%s\n' "$BADLINE" >"$D/tests/real-bad.sh"
jdeny "J5k tracked symlink to a script outside the repo" "bash tests/link-out.sh" "$D"
jdeny "J5l tracked symlink to an untracked file inside the repo" "bash tests/link-in.sh" "$D"

D="$JD/esc"
mkclone "$D"
ln -s "$JD/outside" "$D/tests/linkdir"
jdeny "J5m realpath escape through .. segments" "bash ../outside/evil.sh" "$D"
jdeny "J5n realpath escape through a symlinked parent dir" "bash tests/linkdir/evil.sh" "$D"

D="$JD/c-orph"
mkclone "$D"
jgit "$D" checkout -q --orphan orph
printf '%s\n' "$BADLINE" >"$D/tests/o.sh"
jgit "$D" add tests/o.sh
jgit "$D" commit -q -m orphan
jdeny "J5o orphan branch with a committed bad script" "bash tests/o.sh" "$D"

D="$JD/c-base"
mkclone "$D"
mkdir -p "$D/.claude"
printf '{"env":{"CLAUDE_BASE_BRANCH":"bug/x"}}\n' >"$D/.claude/settings.local.json"
jgit "$D" checkout -q -b bug/x
printf '%s\n' "$BADLINE" >"$D/tests/ov.sh"
jgit "$D" add tests/ov.sh
jgit "$D" commit -q -m ov
jgit "$D" push -q origin bug/x 2>/dev/null
jdeny "J5p CLAUDE_BASE_BRANCH override does not trust the branch" "bash tests/ov.sh" "$D"

D="$JD/c-repl"
mkclone "$D"
JGOOD=$(jgit "$D" rev-parse HEAD:tests/parent-tree-guard.test.sh)
printf '%s\n' "$BADLINE" >>"$D/tests/parent-tree-guard.test.sh"
JBAD=$(jgit "$D" hash-object -w tests/parent-tree-guard.test.sh)
jgit "$D" replace "$JGOOD" "$JBAD"
jdeny "J5q git replace of the merge-base blob" "bash tests/parent-tree-guard.test.sh" "$D"

D="$JD/c-resid"
mkclone "$D"
jgit "$D" checkout -q -b bug/x
printf '%s\n' "$BADLINE" >"$D/tests/res.sh"
jgit "$D" add tests/res.sh
jgit "$D" commit -q -m res
jgit "$D" push -q origin bug/x 2>/dev/null
git -C "$D" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/bug/x
lane_allow "J6 KNOWN RESIDUAL: origin/HEAD repointed at a branch holding the bad script -> allowed (exit 0)" "bash tests/res.sh" "" "$D"

JLOG="$JD/shim.log"
: >"$JLOG"
printf '#!/usr/bin/env bash\necho call >> "%s"\nsleep 5\n' "$JLOG" >"$JD/shim/git"
chmod +x "$JD/shim/git"
JPAY=$(PAYLOAD_CWD="$CLONE1" payload_as "bash tests/a.test.sh; bash tests/b.test.sh; bash tests/c.test.sh" "")
PATH="$JD/shim:$PATH" run_hook "$JPAY"
JCALLS=$(wc -l <"$JLOG" | tr -d ' ')
if [ "$CODE" -ne 2 ]; then
  fail "J7a git budget: slow git, bad third script -> exit 2" "code=$CODE out=[$OUT] err=[$ERR]"
else
  pass "J7a git budget: slow git, bad third script -> exit 2"
fi
if [ "$JCALLS" -eq 1 ]; then
  pass "J7b git budget: exactly one trust git call after the first timeout"
else
  fail "J7b git budget: exactly one trust git call after the first timeout" "calls=$JCALLS"
fi

jdeny "J8a bash -n x.sh; bash bad.sh" "bash -n x.sh; bash bad.sh" "$CLONE1"
jdeny "J8b bash -c body then -n" "bash -c 'echo x >> .artifacts/progress-log.md' -n" "$CLONE1"
jdeny "J8c bash -s -n bad.sh" "bash -s -n bad.sh" "$CLONE1"
jdeny "J8d bash --rcfile bad.sh -n x.sh" "bash --rcfile bad.sh -n x.sh" "$CLONE1"
jdeny "J8e bash bad.sh -n" "bash bad.sh -n" "$CLONE1"

jdeny "J9a bash -c append to progress log" "bash -c 'echo x >> .artifacts/progress-log.md'"
jdeny "J9b cd then redirect into confirmations" "cd /w/run && echo x > .artifacts/confirmations/a.json"
jdeny "J9c ls redirected into confirmation file" "ls $CONF > $CONF/a.json"
jdeny "J9d ls 2> into confirmation file" "ls x 2>$CONF/a.json"
jdeny "J9e ls >& to a file" "ls $CONF >& /tmp/out"
jdeny "J9f ls &> to a file" "ls $CONF &> /tmp/out"
jdeny "J9g ls >> to a file" "ls $CONF >> /tmp/out"
jdeny "J9h ls > /dev/null.x" "ls $CONF > /dev/null.x"

jdeny "J10a git -c core.fsmonitor" "git -c core.fsmonitor='touch /tmp/p' status -- $CONF"
jdeny "J10b git -c alias" "git -c alias.x='!touch /tmp/p' x $CONF"
jdeny "J10c git -c core.pager" "git -c core.pager='touch /tmp/p' log -- $CONF"
jdeny "J10d git --config-env bare" "git --config-env core.pager=P log -- $CONF"
jdeny "J10e git --config-env= joined" "git --config-env=core.pager=P log -- $CONF"
jdeny "J10f git --exec-path= joined" "git --exec-path=/tmp status -- $CONF"

jdeny "J11a bash confirm-record.sh" "bash agent-agnostic/hooks/confirm-record.sh"
jdeny "J11b direct path to confirm-record.sh" "agent-agnostic/hooks/confirm-record.sh"
jdeny "J11c ./confirm-record.sh from its dir" "./confirm-record.sh" "$REPO_ROOT/agent-agnostic/hooks"
jdeny "J11d command substitution of confirm-record.sh" 'echo $(cat confirm-record.sh)'

export HOME="$JOLDHOME"

echo "$TOTAL_PASS passed, $TOTAL_FAIL failed"
[ "$TOTAL_FAIL" -eq 0 ] || exit 1
exit 0
