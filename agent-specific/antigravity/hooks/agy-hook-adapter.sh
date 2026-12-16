#!/usr/bin/env bash
set -uo pipefail

if [ "$#" -lt 1 ]; then
  printf '{}\n'
  exit 0
fi

exec python3 -c '
import json
import os
import subprocess
import sys
import time


TOOL_MAP = {
    "run_command": "run_command",
    "default_api:run_command": "run_command",
    "write_file": "Write",
    "write_to_file": "Write",
    "edit_file": "Edit",
    "replace_file_content": "Edit",
    "multi_replace_file_content": "Edit",
    "read_file": "Read",
    "view_file": "Read",
    "invoke_subagent": "Agent",
    "ask_question": "AskUserQuestion",
}


def find_run_dir(start_paths):
    seen = set()
    for p in start_paths:
        if not p:
            continue
        cur = os.path.abspath(p)
        if os.path.isfile(cur):
            cur = os.path.dirname(cur)
        while cur and cur not in seen:
            seen.add(cur)
            art = os.path.join(cur, ".artifacts")
            if os.path.isdir(art):
                return art
            parent = os.path.dirname(cur)
            if parent == cur:
                break
            cur = parent
    return ""


def record_session(conv_id, transcript_path, cwd, run_dir, is_subagent, is_ask):
    if not transcript_path:
        return
    rec = {
        "conversationId": conv_id,
        "transcriptPath": transcript_path,
        "cwd": cwd,
        "updatedAt": int(time.time()),
    }
    cache_root = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    last_path = os.path.join(cache_root, "agy-hooks", "last-session.json")
    if not is_subagent:
        try:
            os.makedirs(os.path.dirname(last_path), exist_ok=True)
            tmp = f"{last_path}.tmp.{os.getpid()}"
            with open(tmp, "w", encoding="utf-8") as fh:
                json.dump(rec, fh)
            os.replace(tmp, last_path)
        except OSError:
            pass
    if run_dir:
        run_sess = os.path.join(run_dir, "confirmations", ".agy-session.json")
        try:
            os.makedirs(os.path.dirname(run_sess), exist_ok=True)
            existing = {}
            if os.path.isfile(run_sess):
                try:
                    existing = json.load(open(run_sess, encoding="utf-8"))
                    if not isinstance(existing, dict):
                        existing = {}
                except (OSError, ValueError):
                    existing = {}
            paths = existing.get("transcriptPaths")
            paths = [p for p in paths if isinstance(p, str)] if isinstance(paths, list) else []
            if is_ask:
                paths = [transcript_path] + [p for p in paths if p != transcript_path]
            elif transcript_path not in paths:
                if not is_subagent:
                    paths.insert(0, transcript_path)
                else:
                    paths.append(transcript_path)
            if not is_subagent or is_ask or not existing.get("transcriptPath"):
                existing["conversationId"] = conv_id
                existing["transcriptPath"] = transcript_path
                existing["cwd"] = cwd
            existing["transcriptPaths"] = paths[:16]
            existing["updatedAt"] = rec["updatedAt"]
            tmp = f"{run_sess}.tmp.{os.getpid()}"
            with open(tmp, "w", encoding="utf-8") as fh:
                json.dump(existing, fh)
            os.replace(tmp, run_sess)
        except OSError:
            pass


def lookup_agent_type(run_dir, conv_id):
    if not run_dir or not conv_id:
        return ""
    reg = os.path.join(run_dir, "lanes", "agy-agents.json")
    try:
        with open(reg, encoding="utf-8") as fh:
            mapping = json.load(fh)
        val = mapping.get(conv_id)
        return val if isinstance(val, str) else ""
    except (OSError, ValueError):
        return ""


def normalize_args(raw_args):
    args = dict(raw_args) if isinstance(raw_args, dict) else {}
    if "CommandLine" in args and "command" not in args:
        args["command"] = args["CommandLine"]
    for key in ("Path", "TargetFile", "AbsolutePath"):
        if key in args and "file_path" not in args:
            args["file_path"] = args[key]
            break
    for key in ("Content", "CodeContent"):
        if key in args and "content" not in args:
            args["content"] = args[key]
            break
    if "Prompt" in args and "prompt" not in args:
        args["prompt"] = args["Prompt"]
    if "TypeName" in args and "subagent_type" not in args:
        args["subagent_type"] = args["TypeName"]
    if "Role" in args and "description" not in args:
        args["description"] = args["Role"]
    if isinstance(args.get("questions"), str):
        try:
            parsed = json.loads(args["questions"])
            if isinstance(parsed, list):
                args["questions"] = parsed
        except ValueError:
            pass
    return args


def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")


def parse_json_obj(text):
    text = (text or "").strip()
    if not text:
        return None
    try:
        val = json.loads(text)
        return val if isinstance(val, dict) else None
    except ValueError:
        return None


def main():
    raw_hook = os.path.expanduser(sys.argv[1])
    hook_args = [os.path.expanduser(a) if a.startswith("~/") else a for a in sys.argv[2:]]

    raw_in = sys.stdin.read()
    data = parse_json_obj(raw_in) or {}

    event = data.get("hookEventName")
    if not event:
        event = "PreToolUse" if isinstance(data.get("toolCall"), dict) else "SessionStart"

    if not os.path.isfile(raw_hook) or not os.access(raw_hook, os.X_OK):
        emit({"decision": "allow"} if event == "PreToolUse" else {})
        return

    tool_call = data.get("toolCall") if isinstance(data.get("toolCall"), dict) else {}
    raw_tool = tool_call.get("name") or ""
    if raw_tool in TOOL_MAP:
        claude_tool = TOOL_MAP[raw_tool]
    elif raw_tool.startswith("default_api:"):
        stripped = raw_tool[len("default_api:"):]
        claude_tool = TOOL_MAP.get(stripped, stripped)
    else:
        claude_tool = raw_tool

    target_hook = (
        os.path.basename(hook_args[0])
        if os.path.basename(raw_hook) == "guard-run.sh" and hook_args
        else os.path.basename(raw_hook)
    )
    if target_hook == "parent-tree-guard.sh" and claude_tool == "run_command":
        claude_tool = "Bash"

    raw_args = tool_call.get("args")
    if not isinstance(raw_args, dict):
        raw_args = tool_call.get("arguments")
    tool_input = normalize_args(raw_args)

    ws_paths = data.get("workspacePaths") if isinstance(data.get("workspacePaths"), list) else []
    cwd = (
        data.get("cwd")
        or (tool_input.get("Cwd") if isinstance(tool_input.get("Cwd"), str) else "")
        or (ws_paths[0] if ws_paths else "")
        or os.getcwd()
    )
    conv_id = data.get("conversationId") or ""
    transcript_path = data.get("transcriptPath") or ""

    run_dir = find_run_dir([tool_input.get("file_path", ""), cwd])
    agent_type = lookup_agent_type(run_dir, conv_id)
    record_session(conv_id, transcript_path, cwd, run_dir, bool(agent_type), claude_tool == "AskUserQuestion")

    translated = {
        "hook_event_name": event,
        "cwd": cwd,
        "session_id": conv_id,
        "transcript_path": transcript_path,
        "stop_hook_active": bool(data.get("continuationActive", False)),
    }
    if claude_tool:
        translated["tool_name"] = claude_tool
        translated["tool_input"] = tool_input
        translated["arguments"] = tool_input
    if tool_call.get("id"):
        translated["tool_use_id"] = tool_call["id"]
    if event == "SessionStart":
        translated["source"] = "startup"
    if agent_type:
        translated["agent_type"] = agent_type
        if conv_id:
            translated["agent_id"] = conv_id

    proc_cwd = cwd if os.path.isdir(cwd) else None
    try:
        proc = subprocess.run(
            [raw_hook, *hook_args],
            input=json.dumps(translated, ensure_ascii=False),
            capture_output=True,
            text=True,
            cwd=proc_cwd,
            check=False,
        )
    except OSError:
        emit({"decision": "allow"} if event == "PreToolUse" else {})
        return

    out_str = (proc.stdout or "").strip()
    err_str = (proc.stderr or "").strip()
    out_obj = parse_json_obj(out_str)
    hso = out_obj.get("hookSpecificOutput") if isinstance(out_obj, dict) else None
    hso = hso if isinstance(hso, dict) else {}

    if event in ("SessionStart", "PreInvocation"):
        ctx = hso.get("additionalContext")
        if not ctx and proc.returncode != 0:
            ctx = err_str or out_str
        if isinstance(ctx, str) and ctx.strip():
            emit({"injectSteps": [{"systemMessage": {"systemMessage": ctx.strip()}}]})
        else:
            emit({})
        return

    if event == "PreToolUse":
        perm = hso.get("permissionDecision")
        if perm in ("allow", "deny", "ask"):
            res = {"decision": perm}
            reason = hso.get("permissionDecisionReason") or err_str
            if reason and perm != "allow":
                res["reason"] = reason
            emit(res)
            return
        if proc.returncode == 0:
            res = {"decision": "allow"}
            sys_msg = out_obj.get("systemMessage") if isinstance(out_obj, dict) else None
            if isinstance(sys_msg, str) and sys_msg.strip():
                res["reason"] = sys_msg.strip()
            emit(res)
        elif proc.returncode == 2:
            reason = err_str or out_str or "Blocked by hook"
            emit({"decision": "deny", "reason": reason})
        else:
            reason = err_str or out_str or f"Hook exited with status {proc.returncode}"
            emit({"decision": "ask", "reason": reason})
        return

    if event == "PostToolUse":
        if proc.returncode == 2:
            msg = err_str or out_str or "PostToolUse hook reported blocking errors"
            emit({"overwriteResult": msg})
        else:
            emit({})
        return

    if event == "Stop":
        block_decision = isinstance(out_obj, dict) and out_obj.get("decision") == "block"
        if block_decision or proc.returncode == 2:
            reason = (
                (out_obj.get("reason") if isinstance(out_obj, dict) else "")
                or err_str
                or out_str
                or "Blocked by Stop hook"
            )
            emit({"decision": "continue", "reason": reason})
        else:
            emit({})
        return

    emit({})


main()
' "$@"
