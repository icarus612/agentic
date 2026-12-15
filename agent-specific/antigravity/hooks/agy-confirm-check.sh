#!/usr/bin/env bash
set -uo pipefail

exec python3 - "$@" <<'PY'
import datetime
import json
import os
import re
import sys
import time


APPROVE_ANSWERS = {
    "Approve",
    "Approve (Recommended)",
    "(Recommended) Approve",
}


def refuse(msg):
    sys.stderr.write("agy-confirm-check: refused: " + msg + "\n")
    sys.exit(1)


def parse_args(argv):
    opts = {"max-age": "900", "transcript": ""}
    consume = False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--consume":
            consume = True
            i += 1
        elif a in ("--run-dir", "--action", "--repo", "--branch", "--pr", "--max-age", "--transcript") and i + 1 < len(argv):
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


def now_ts():
    override = os.environ.get("AGY_CONFIRM_NOW")
    if override:
        try:
            return float(override)
        except ValueError:
            pass
    return time.time()


def parse_iso_ts(val):
    if not val or not isinstance(val, str):
        return None
    s = val.strip()
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    try:
        return datetime.datetime.fromisoformat(s).timestamp()
    except ValueError:
        return None


def resolve_transcripts(explicit, run_dir):
    if explicit:
        return [explicit]
    env_p = os.environ.get("AGY_TRANSCRIPT_PATH")
    if env_p:
        return [env_p]
    out = []
    candidates = [
        os.path.join(run_dir, "confirmations", ".agy-session.json"),
        os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "agy-hooks", "last-session.json"),
    ]
    for path in candidates:
        try:
            with open(path, encoding="utf-8") as fh:
                rec = json.load(fh)
            if not isinstance(rec, dict):
                continue
            tps = rec.get("transcriptPaths")
            if isinstance(tps, list):
                for p in tps:
                    if isinstance(p, str) and p and p not in out:
                        out.append(p)
            tp = rec.get("transcriptPath")
            if isinstance(tp, str) and tp and tp not in out:
                out.append(tp)
        except (OSError, ValueError):
            pass
    return out


def parse_questions(raw_questions):
    if isinstance(raw_questions, list):
        return raw_questions
    if isinstance(raw_questions, str):
        try:
            parsed = json.loads(raw_questions)
            if isinstance(parsed, list):
                return parsed
        except ValueError:
            return []
    return []


def extract_answer_and_time(step):
    content = step.get("content")
    if not isinstance(content, str):
        return {}, None
    answers = {}
    completed_ts = None
    for line in content.splitlines():
        m = re.match(r"^A(\d+):\s*(.*)$", line.strip())
        if m:
            answers[int(m.group(1))] = m.group(2).strip()
        elif line.startswith("Completed At:"):
            completed_ts = parse_iso_ts(line.split(":", 1)[1])
    if completed_ts is None:
        completed_ts = parse_iso_ts(step.get("created_at"))
    return answers, completed_ts


def load_consumed(path):
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        return data if isinstance(data, list) else []
    except (OSError, ValueError):
        return []


def save_consumed(path, entries):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(entries, fh)
    os.replace(tmp, path)


def main():
    opts, consume = parse_args(sys.argv[1:])
    rundir = opts["run-dir"]
    action = opts["action"]
    if not os.path.isabs(rundir) or not re.fullmatch(r"[a-z][a-z0-9-]*", action):
        refuse("bad arguments")

    transcripts = [p for p in resolve_transcripts(opts["transcript"], rundir) if os.path.isfile(p)]
    if not transcripts:
        refuse("Antigravity transcript not found for session")

    tag = "[confirm action=%s repo=%s branch=%s pr=%s run-dir=%s]" % (
        action, opts["repo"], opts["branch"], opts["pr"], rundir
    )

    consumed_path = os.path.join(rundir, "confirmations", "agy-consumed.json")
    consumed = set(load_consumed(consumed_path))
    current = now_ts()

    matched_key = None
    failure_reason = "no matching ask_question confirmation in transcript"

    for transcript in transcripts:
        steps = []
        try:
            with open(transcript, encoding="utf-8", errors="replace") as fh:
                for line in fh:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        obj = json.loads(line)
                        if isinstance(obj, dict):
                            steps.append(obj)
                    except ValueError:
                        continue
        except OSError:
            continue

        for idx in range(len(steps) - 1, -1, -1):
            step = steps[idx]
            if step.get("type") != "PLANNER_RESPONSE":
                continue
            tcalls = step.get("tool_calls")
            if not isinstance(tcalls, list):
                continue
            q_num = None
            for tc in tcalls:
                if not isinstance(tc, dict) or tc.get("name") != "ask_question":
                    continue
                args = tc.get("args") if isinstance(tc.get("args"), dict) else {}
                if "answers" in args:
                    failure_reason = "question carried model-filled answers"
                    continue
                qs = parse_questions(args.get("questions"))
                for qi, q in enumerate(qs, start=1):
                    if isinstance(q, dict) and tag in (q.get("question") or ""):
                        q_num = qi
                        break
                if q_num is not None:
                    break
            if q_num is None:
                continue

            result_step = None
            for j in range(idx + 1, len(steps)):
                nxt = steps[j]
                if nxt.get("type") == "PLANNER_RESPONSE":
                    break
                if nxt.get("type") == "GENERIC" and nxt.get("status") == "DONE":
                    result_step = nxt
                    break

            if result_step is None:
                failure_reason = "ask_question has no completed response"
                continue

            step_id = result_step.get("step_index", idx + 1)
            key = f"{os.path.abspath(transcript)}:{step_id}:{action}"
            if key in consumed:
                failure_reason = "confirmation already consumed"
                continue

            answers, completed_ts = extract_answer_and_time(result_step)
            ans = answers.get(q_num, "")
            if ans not in APPROVE_ANSWERS:
                failure_reason = "not approved"
                continue

            if completed_ts is None:
                failure_reason = "response timestamp missing"
                continue

            age = current - completed_ts
            if age > opts["max-age"] or age < -5:
                failure_reason = "confirmation expired"
                continue

            matched_key = key
            break
        if matched_key:
            break

    if not matched_key:
        refuse(failure_reason)

    if consume:
        entries = list(consumed)
        entries.append(matched_key)
        save_consumed(consumed_path, entries)

    sys.exit(0)


if __name__ == "__main__":
    main()
PY
