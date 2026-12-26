#!/usr/bin/env bash
# PostToolUse on AskUserQuestion: an "Approve art" answer to an [art-ok files=...] or [art-ok manifest=... sha256=...] (pinned list file) question stores the sha256 of each named file's current bytes under ~/.claude/art-approvals/. Exit 0 always.
set -uo pipefail

payload=$(cat 2>/dev/null || true)
[ -n "$payload" ] || exit 0

printf '%s' "$payload" | python3 -c '
import glob, hashlib, json, os, re, sys, tempfile, time

TAG = re.compile(r"\[art-ok files=([^\]\n]+)\]")
LIST_TAG = re.compile(r"\[art-ok manifest=([^\]\n]+?) sha256=([0-9a-f]{64})\]")
MAX_NAMED = 20
LABEL = "Approve art"

def decode(path):
    for code, char in (("%0A", "\n"), ("%2C", ","), ("%5D", "]"), ("%25", "%")):
        path = path.replace(code, char)
    return path

def asked_input(session, use_id):
    config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    for name in glob.glob(os.path.join(glob.escape(config), "projects", "*", session + ".jsonl")):
        with open(name, errors="replace") as fh:
            for line in fh:
                if use_id not in line:
                    continue
                try:
                    msg = json.loads(line).get("message")
                    content = msg.get("content")
                except Exception:
                    continue
                for c in content if isinstance(content, list) else []:
                    if (isinstance(c, dict) and c.get("type") == "tool_use"
                            and c.get("id") == use_id and c.get("name") == "AskUserQuestion"):
                        return c.get("input")
    return None

def report(text):
    print(json.dumps({
        "systemMessage": text,
        "hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": text},
    }))

try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not isinstance(d, dict) or "agent_id" in d or d.get("tool_name") != "AskUserQuestion":
    sys.exit(0)
resp = d.get("tool_response")
if not isinstance(resp, dict) or not isinstance(resp.get("questions"), list) or not isinstance(resp.get("answers"), dict):
    sys.exit(0)

approved = []
for q in resp["questions"]:
    text = q.get("question") if isinstance(q, dict) else q
    if not isinstance(text, str) or resp["answers"].get(text) != LABEL:
        continue
    tags = TAG.findall(text)
    lists = LIST_TAG.findall(text)
    if len(tags) + len(lists) != 1:
        continue
    if tags:
        approved.append((text, [decode(p.strip()) for p in tags[0].split(",") if p.strip()], None))
    else:
        approved.append((text, [], (decode(lists[0][0]), lists[0][1])))
if not approved:
    sys.exit(0)

session = d.get("session_id")
use_id = d.get("tool_use_id")
if not isinstance(session, str) or not re.fullmatch(r"[A-Za-z0-9-]+", session) or not isinstance(use_id, str) or not use_id:
    report("art-approval-record: nothing stored, the question has no session or tool id.")
    sys.exit(0)

asked = None
for attempt in range(10):
    asked = asked_input(session, use_id)
    if asked is not None:
        break
    time.sleep(0.3)
if not isinstance(asked, dict) or "answers" in asked:
    report("art-approval-record: nothing stored, the transcript does not show this question asked without a pre-filled answer.")
    sys.exit(0)
shown = {q.get("question") for q in asked.get("questions") or [] if isinstance(q, dict)}

store = os.path.join(os.path.expanduser("~"), ".claude", "art-approvals")
notes = []

def store_file(path):
    if not os.path.isabs(path) or not os.path.isfile(path):
        return path + " (not an existing absolute path)"
    try:
        with open(path, "rb") as fh:
            digest = hashlib.sha256(fh.read()).hexdigest()
        os.makedirs(store, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=store, prefix=".tmp-")
        with os.fdopen(fd, "w") as fh:
            json.dump({"sha256": digest, "path": path, "session_id": session,
                       "tool_use_id": use_id, "approved_at": int(time.time())}, fh)
        os.replace(tmp, os.path.join(store, digest + ".json"))
    except Exception as exc:
        return "%s (%s)" % (path, exc)
    return None

problems = []
for text, paths, listed in approved:
    if text not in shown:
        problems.append("question not found in the transcript")
        continue
    if listed is None:
        for path in paths:
            problem = store_file(path)
            if problem:
                problems.append(problem)
        continue
    list_path, want = listed
    try:
        if not os.path.isabs(list_path) or not os.path.isfile(list_path):
            raise ValueError("missing")
        with open(list_path, "rb") as fh:
            raw = fh.read()
        if hashlib.sha256(raw).hexdigest() != want:
            raise ValueError("changed")
        lines = [ln for ln in raw.decode("utf-8").split("\n") if ln]
    except Exception:
        problems.append("the list " + list_path + " changed after the question was asked or is missing")
        continue
    failed = []
    stored = 0
    for line in lines:
        problem = store_file(line)
        if problem:
            failed.append(problem)
        else:
            stored += 1
    note = "art-approval-record: stored %d file(s) from the list." % stored
    if failed:
        note += " %d not stored: %s" % (len(failed), "; ".join(failed[:MAX_NAMED]))
        if len(failed) > MAX_NAMED:
            note += "; and %d more" % (len(failed) - MAX_NAMED)
    notes.append(note)
if problems:
    notes.append("art-approval-record: not stored: " + "; ".join(problems))
if notes:
    report(" ".join(notes))
' 2>/dev/null
exit 0
