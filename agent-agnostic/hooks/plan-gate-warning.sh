#!/usr/bin/env bash
# PreToolUse on AskUserQuestion: for a [plan-gate plan=<abs path>]-tagged question whose plan has a pre-syllabus
# `> [!WARNING]` block, prints a systemMessage banner naming the listed subphases. Never blocks, exit 0 always.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import json, os, re, sys

TAG = re.compile(r"\[plan-gate plan=([^\s\]]+)\]")
ID = re.compile(r"\b\d+\.\d+\b")

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict) or d.get("tool_name") != "AskUserQuestion":
    sys.exit(0)
ti = d.get("tool_input")
questions = ti.get("questions") if isinstance(ti, dict) else None
if not isinstance(questions, list):
    sys.exit(0)

plan = None
for q in questions:
    text = q.get("question") if isinstance(q, dict) else q
    m = TAG.search(text) if isinstance(text, str) else None
    if m:
        plan = m.group(1)
        break
if not plan or not os.path.isabs(plan) or not os.path.isfile(plan):
    sys.exit(0)

try:
    with open(plan, encoding="utf-8") as fh:
        lines = fh.read().splitlines()
except Exception:
    sys.exit(0)

ids = []
in_block = False
for line in lines:
    if line.startswith("## Phase syllabus"):
        break
    stripped = line.strip()
    if not in_block:
        in_block = stripped.startswith(">") and "[!WARNING]" in stripped
        continue
    if not stripped.startswith(">"):
        in_block = False
        continue
    for found in ID.findall(stripped):
        if found not in ids:
            ids.append(found)
if not ids:
    sys.exit(0)

banner = "GUARD-HOOK EDITS NEED AUTHORIZATION: subphases " + ", ".join(ids)
if os.environ.get("NO_COLOR"):
    message = banner
else:
    message = "\x1b[1;33m" + banner + "\x1b[0m"
print(json.dumps({"systemMessage": message}))
' 2>/dev/null
exit 0
