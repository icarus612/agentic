#!/usr/bin/env bash
# PostToolUse on AskUserQuestion: records answers to [confirm ...]-tagged questions under <run-dir>/confirmations/. Silent, exit 0 always.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import json, os, re, sys, tempfile, time

TAG = re.compile(
    r"\[confirm action=([a-z][a-z0-9-]*) repo=([^\s\]]+) branch=([^\s\]]+) "
    r"pr=(none|[0-9]+) run-dir=([^\s\]]+)\]"
)

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict) or "agent_id" in d or d.get("tool_name") != "AskUserQuestion":
    sys.exit(0)
ti = d.get("tool_input")
if isinstance(ti, dict) and "answers" in ti:
    sys.exit(0)
resp = d.get("tool_response")
if not isinstance(resp, dict) or "questions" not in resp or not isinstance(resp.get("answers"), dict):
    sys.exit(0)
questions = resp["questions"]
if not isinstance(questions, list):
    sys.exit(0)
answers = resp["answers"]
session = d.get("session_id")
use_id = d.get("tool_use_id")
if not isinstance(session, str) or not session or not isinstance(use_id, str) or not use_id:
    sys.exit(0)

for q in questions:
    text = q.get("question") if isinstance(q, dict) else q
    if not isinstance(text, str):
        continue
    m = TAG.search(text)
    answer = answers.get(text)
    if not m or not isinstance(answer, str):
        continue
    action, repo, branch, pr, rundir = m.groups()
    if not os.path.isabs(rundir) or not os.path.isfile(os.path.join(rundir, "progress-log.md")):
        continue
    record = {
        "action": action,
        "repo": repo,
        "branch": branch,
        "pr": pr,
        "answer": answer,
        "tool_use_id": use_id,
        "session_id": session,
        "answered_at": int(time.time()),
    }
    try:
        outdir = os.path.join(rundir, "confirmations")
        os.makedirs(outdir, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=outdir, prefix=".tmp-")
        with os.fdopen(fd, "w") as fh:
            json.dump(record, fh)
        os.replace(tmp, os.path.join(outdir, action + ".json"))
    except Exception:
        continue
' >/dev/null 2>&1
exit 0
