#!/usr/bin/env bash
# PostToolUse on Bash: records the session's dae run (type, mode, repo, scratch/worktree). Fail-open.
set -uo pipefail

hookdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

# shellcheck disable=SC1091
source "$hookdir/dae-run-detect.sh" 2>/dev/null || exit 0

parsed=$(printf '%s' "$payload" | python3 -c '
import json, os, re, sys

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict) or "agent_id" in d or d.get("tool_name") != "Bash":
    sys.exit(0)
sid = d.get("session_id")
if not isinstance(sid, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,128}", sid):
    sys.exit(0)
ti = d.get("tool_input")
cmd = ti.get("command") if isinstance(ti, dict) else None
if not isinstance(cmd, str) or re.search(r"[;|&`\n\r]|\$\(", cmd):
    sys.exit(0)
words = cmd.split()
if not words:
    sys.exit(0)
name = os.path.basename(words[0])
if name not in ("resolve-type.sh", "resolve-scratch.sh", "workflow-setup.sh"):
    sys.exit(0)
cwd = d.get("cwd") if isinstance(d.get("cwd"), str) else ""

resp = d.get("tool_response")
out = None
if isinstance(resp, dict) and isinstance(resp.get("stdout"), str):
    out = resp["stdout"]
elif isinstance(resp, str):
    out = resp
if out is None:
    if name == "resolve-type.sh":
        print("nostdout\t" + sid + "\t" + cwd + "\t")
    sys.exit(0)
lines = out.splitlines()

act = ""
val = ""
if name == "resolve-type.sh":
    if "--end" in words[1:]:
        if "END=1" in lines:
            act = "end"
    elif any(l.startswith("TYPE=") for l in lines) and any(l.startswith("PIPELINE=") for l in lines) and "END=1" not in lines:
        act = "type"
elif name == "resolve-scratch.sh":
    if "--slug" in words[1:]:
        for l in lines:
            if l.startswith("SCRATCHDIR:"):
                val = l[len("SCRATCHDIR:"):].strip()
                break
        if val:
            act = "scratch"
else:
    run = wt = ""
    for l in lines:
        if l.startswith("RUNDIR:") and not run:
            run = l[len("RUNDIR:"):].strip()
        elif l.startswith("WORKTREE:") and not wt:
            wt = l[len("WORKTREE:"):].strip()
    if run:
        val = run[:-len("/.artifacts")] if run.endswith("/.artifacts") else run
    else:
        val = wt
    if val:
        act = "setup"
if not act:
    sys.exit(0)
print(act + "\t" + sid + "\t" + cwd + "\t" + val)
sys.stdout.write("\n".join(lines) + "\n")
' 2>/dev/null) || exit 0
[ -n "$parsed" ] || exit 0

meta=${parsed%%$'\n'*}
body=${parsed#*$'\n'}
[ "$body" = "$parsed" ] && body=""
IFS=$'\t' read -r act sid cwd val <<< "$meta"

if [ "$act" = "nostdout" ]; then
  echo "dae-run-record: no stdout in the Bash tool_response; run not recorded" >&2
  exit 1
fi

replace_line() {
  local key="$1" value="$2" rec
  rec=$(dae_run_read "$sid" 2>/dev/null) || return 1
  { printf '%s\n' "$rec" | grep -v "^${key}="; printf '%s=%s\n' "$key" "$value"; } | dae_run_write "$sid"
}

case "$act" in
  type)
    pipeline=$(printf '%s\n' "$body" | dae_run_get PIPELINE) || exit 0
    mode=$(dae_run_mode "$pipeline")
    repo=""
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
      common=$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || common=""
      [ -n "$common" ] && repo=$(dirname "$common")
    fi
    {
      printf '%s\n' "$body" | grep -E '^[A-Za-z_][A-Za-z0-9_]*=' | grep -Ev '^(MODE|REPO)='
      printf 'MODE=%s\n' "$mode"
      [ -n "$repo" ] && printf 'REPO=%s\n' "$repo"
    } | dae_run_write "$sid" || exit 0
    if [ -n "$repo" ]; then
      dae_run_seed_record_baseline "$repo" "$sid" >/dev/null 2>&1 || true
    else
      rm -f "$(dae_run_path "$sid").baseline" 2>/dev/null || true
    fi
    ;;
  scratch)
    replace_line SCRATCHDIR "$val" >/dev/null 2>&1 || true
    dae_run_touch "$sid" >/dev/null 2>&1 || true
    ;;
  setup)
    replace_line WORKTREE "$val" >/dev/null 2>&1 || true
    ;;
  end)
    rec=$(dae_run_read "$sid" 2>/dev/null) || exit 0
    mode=$(printf '%s\n' "$rec" | dae_run_get MODE) || mode=""
    wt=$(printf '%s\n' "$rec" | dae_run_get WORKTREE) || wt=""
    if [ "$mode" = "building" ] && [ -n "$wt" ]; then
      dae_run_clear "$sid" >/dev/null 2>&1 || true
    fi
    ;;
esac
exit 0
