#!/usr/bin/env bash
# PreToolUse on Agent: denies a builder launch inside a dae build run unless its prompt carries lane-id and run-dir lines.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

msg=$(printf '%s' "$payload" | python3 -c '
import json, os, re, subprocess, sys

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict) or "agent_id" in d:
    sys.exit(0)
ti = d.get("tool_input")
if not isinstance(ti, dict) or ti.get("subagent_type") != "builder":
    sys.exit(0)
prompt = ti.get("prompt")
if not isinstance(prompt, str):
    sys.exit(0)

def git_dir(path, flag):
    try:
        r = subprocess.run(
            ["git", "-C", path, "rev-parse", "--path-format=absolute", flag],
            capture_output=True, text=True, timeout=5)
    except Exception:
        return None
    out = r.stdout.strip()
    return os.path.realpath(out) if r.returncode == 0 and out else None

def in_build_run(start):
    cur = os.path.normpath(start)
    while True:
        if os.path.isfile(cur + "/.artifacts/progress-log.md"):
            gd = git_dir(cur, "--git-dir")
            common = git_dir(cur, "--git-common-dir")
            return gd is not None and common is not None and gd != common
        up = os.path.dirname(cur)
        if up == cur:
            return False
        cur = up

cands = []
cwd = d.get("cwd")
if isinstance(cwd, str) and cwd.startswith("/"):
    cands.append(cwd)
cands += re.findall(r"/[^\s\"\x27`<>|;&()]+", prompt)
if not any(in_build_run(c) for c in cands):
    sys.exit(0)

problems = []
if not re.search(r"^lane-id:[ \t]*l[0-9]+[ \t]*$", prompt, re.M):
    problems.append("lane-id is missing or malformed (need l<n>)")
run = re.search(r"^run-dir:[ \t]*(/\S+)[ \t]*$", prompt, re.M)
if not run:
    problems.append("run-dir is missing or not an absolute path")
elif not os.path.isfile(os.path.join(run.group(1), "progress-log.md")):
    problems.append("run-dir has no progress-log.md")
if problems:
    print("; ".join(problems))
' 2>/dev/null) || exit 0
[ -n "$msg" ] || exit 0

{
  echo "builder-launch-guard: builder launch refused inside a dae build run: $msg."
  echo "The prompt must carry these two own-line forms:"
  echo "  lane-id: l<n>"
  echo "  run-dir: <absolute path of the run's .artifacts dir, holding progress-log.md>"
  echo "Template: build-dispatch.md."
} >&2
exit 2
