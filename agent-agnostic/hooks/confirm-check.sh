#!/usr/bin/env bash
# Verifies a hook-written confirmation record (and its transcript entry) before an outward push-pr action. Exit 0 pass, 1 refuse.
set -uo pipefail

python3 -c '
import glob, json, os, re, sys, time

def refuse(msg):
    sys.stderr.write("confirm-check: refused: " + msg + "\n")
    sys.exit(1)

def parse(argv):
    opts = {"max-age": "900"}
    consume = False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--consume":
            consume = True
            i += 1
        elif a in ("--run-dir", "--action", "--repo", "--branch", "--pr", "--max-age") and i + 1 < len(argv):
            opts[a[2:]] = argv[i + 1]
            i += 2
        else:
            refuse("bad arguments")
    for k in ("run-dir", "action", "repo", "branch", "pr"):
        if not opts.get(k):
            refuse("bad arguments: missing --" + k)
    try:
        opts["max-age"] = int(opts["max-age"])
    except ValueError:
        refuse("bad arguments: --max-age")
    return opts, consume

def main():
    opts, consume = parse(sys.argv[1:])
    rundir = opts["run-dir"]
    action = opts["action"]
    if not os.path.isabs(rundir) or not re.fullmatch(r"[a-z][a-z0-9-]*", action):
        refuse("bad arguments")
    path = os.path.join(rundir, "confirmations", action + ".json")
    if not os.path.isfile(path):
        refuse("no confirmation record for " + action + " (missing or already consumed)")
    try:
        with open(path) as fh:
            rec = json.load(fh)
    except Exception:
        refuse("confirmation record is invalid")
    if not isinstance(rec, dict):
        refuse("confirmation record is invalid")
    for field in ("action", "repo", "branch", "pr"):
        if not isinstance(rec.get(field), str):
            refuse("confirmation record is invalid: " + field)
        if rec[field] != opts[field]:
            refuse(field + " mismatch")
    answer = rec.get("answer")
    if answer not in ("Approve", "Approve (Recommended)"):
        refuse("not approved")
    stamp = rec.get("answered_at")
    if isinstance(stamp, bool) or not isinstance(stamp, int):
        refuse("confirmation record is invalid: answered_at")
    age = time.time() - stamp
    if age > opts["max-age"] or age < -5:
        refuse("confirmation expired")
    session = rec.get("session_id")
    use_id = rec.get("tool_use_id")
    if not isinstance(session, str) or not re.fullmatch(r"[A-Za-z0-9-]+", session):
        refuse("confirmation record is invalid: session_id")
    if not isinstance(use_id, str) or not use_id:
        refuse("confirmation record is invalid: tool_use_id")
    config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    matches = glob.glob(os.path.join(glob.escape(config), "projects", "*", session + ".jsonl"))
    if not matches:
        refuse("transcript not found for session")
    if len(matches) > 1:
        refuse("ambiguous transcript for session")
    tag = "[confirm action=%s repo=%s branch=%s pr=%s run-dir=%s]" % (
        action, opts["repo"], opts["branch"], opts["pr"], rundir)
    found = False
    use_input = None
    try:
        with open(matches[0], errors="replace") as fh:
            for line in fh:
                if use_id not in line:
                    continue
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                if not isinstance(obj, dict):
                    continue
                msg = obj.get("message")
                content = msg.get("content") if isinstance(msg, dict) else None
                if not isinstance(content, list):
                    continue
                for c in content:
                    if isinstance(c, dict) and c.get("type") == "tool_use" and c.get("id") == use_id:
                        use_input = c.get("input")
                if not any(isinstance(c, dict) and c.get("type") == "tool_result"
                           and c.get("tool_use_id") == use_id for c in content):
                    continue
                result = obj.get("toolUseResult")
                answers = result.get("answers") if isinstance(result, dict) else None
                if not isinstance(answers, dict):
                    continue
                if any(isinstance(q, str) and tag in q and a == answer for q, a in answers.items()):
                    found = True
                    break
    except OSError:
        refuse("transcript unreadable")
    if use_input is None:
        refuse("originating tool_use not found in transcript")
    if not isinstance(use_input, dict) or "answers" in use_input:
        refuse("question carried model-filled answers")
    if not found:
        refuse("confirmation not in transcript")
    if consume:
        try:
            os.unlink(path)
        except OSError:
            refuse("could not consume confirmation record")

try:
    main()
except SystemExit:
    raise
except Exception as exc:
    refuse("unexpected error: %s" % exc)
' "$@"
