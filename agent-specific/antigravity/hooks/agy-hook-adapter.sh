#!/usr/bin/env bash
set -uo pipefail

if [ "$#" -lt 1 ]; then
  printf '{}\n'
  exit 0
fi

exec python3 -c '
import json
import os
import re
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


ID_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}")
LANE_RE = re.compile(r"^(.+)-l[0-9]+$")
CD_RE = re.compile(r"""^\s*cd\s+("[^"]*"|\x27[^\x27]*\x27|[^\s&;"\x27]+)\s*(?:&&|;)""")
STATE = {"event": None, "raw": ""}


def valid_id(value):
    return isinstance(value, str) and ID_RE.fullmatch(value) is not None and ".." not in value


def as_str(value):
    return value if isinstance(value, str) else ""


def cache_root():
    return os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")


def read_cached_agent(conv_id):
    if not valid_id(conv_id):
        return None
    path = os.path.join(cache_root(), "agy-hooks", "agents", conv_id + ".json")
    try:
        with open(path, encoding="utf-8") as fh:
            rec = json.load(fh)
    except (OSError, ValueError):
        return None
    if not isinstance(rec, dict) or not isinstance(rec.get("role"), str) or not rec["role"]:
        return None
    return rec


def find_lane_sibling_run_dir(start_paths):
    for p in start_paths:
        if not isinstance(p, str) or not p:
            continue
        cur = os.path.abspath(p)
        while True:
            m = LANE_RE.match(os.path.basename(cur))
            if m:
                art = os.path.join(os.path.dirname(cur), m.group(1), ".artifacts")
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
    last_path = os.path.join(cache_root(), "agy-hooks", "last-session.json")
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
        if not isinstance(mapping, dict):
            return ""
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
    sys.stdout.write(json.dumps(obj) + "\n")
    sys.stdout.flush()


def parse_json_obj(text):
    text = (text or "").strip()
    if not text:
        return None
    try:
        val = json.loads(text, strict=False)
        return val if isinstance(val, dict) else None
    except ValueError:
        return None


def severity(rc):
    if rc == 2:
        return 2
    return 1 if rc != 0 else 0


def run_guard(cmd, translated, run_cwd):
    payload = json.dumps(translated, ensure_ascii=False).encode("utf-8", errors="backslashreplace")
    proc_cwd = run_cwd if isinstance(run_cwd, str) and os.path.isdir(run_cwd) else None
    proc = subprocess.run(cmd, input=payload, capture_output=True, cwd=proc_cwd, check=False)
    return (
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace").strip(),
        proc.stderr.decode("utf-8", errors="replace").strip(),
    )


def cd_target(command, cwd):
    m = CD_RE.match(command)
    if not m:
        return ""
    folder = m.group(1)
    if folder[0] in ("\"", "\x27"):
        folder = folder[1:-1]
    if not folder or any(ch in folder for ch in "$`*?["):
        return ""
    folder = os.path.normpath(os.path.join(cwd, os.path.expanduser(folder)))
    return folder if os.path.isdir(folder) else ""


def resolve_identity(conv_id, tool_input, cwd):
    file_path = os.path.expanduser(as_str(tool_input.get("file_path")))
    if file_path and not os.path.isabs(file_path):
        file_path = os.path.join(cwd, file_path) if cwd else ""
    agent_type = ""
    run_dir = ""
    try:
        cached = read_cached_agent(conv_id)
        if cached:
            agent_type = cached["role"]
            cached_dir = cached.get("runDir")
            if isinstance(cached_dir, str) and cached_dir and os.path.isdir(cached_dir):
                run_dir = cached_dir
        if not run_dir:
            run_dir = find_lane_sibling_run_dir([file_path, cwd]) or find_run_dir([file_path, cwd])
        if not agent_type:
            agent_type = lookup_agent_type(run_dir, conv_id)
    except (OSError, ValueError):
        pass
    return run_dir, agent_type


def main():
    raw_in = sys.stdin.buffer.read().decode("utf-8", errors="replace")
    STATE["raw"] = raw_in
    data = parse_json_obj(raw_in)
    if data is None:
        if "toolCall" in raw_in or "PreToolUse" in raw_in:
            STATE["event"] = "PreToolUse"
            emit({"decision": "ask", "reason": "agy-hook-adapter: unparseable hook payload"})
        else:
            emit({})
        return

    event = data.get("hookEventName")
    if not isinstance(event, str) or not event:
        event = "PreToolUse" if isinstance(data.get("toolCall"), dict) else "SessionStart"
    STATE["event"] = event

    raw_hook = os.path.expanduser(sys.argv[1])
    hook_args = [os.path.expanduser(a) if a.startswith("~/") else a for a in sys.argv[2:]]

    if not os.path.isfile(raw_hook) or not os.access(raw_hook, os.X_OK):
        emit({"decision": "allow"} if event == "PreToolUse" else {})
        return

    tool_call = data.get("toolCall") if isinstance(data.get("toolCall"), dict) else {}
    raw_tool = as_str(tool_call.get("name"))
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
    payload_cwd = as_str(data.get("cwd")) or as_str(ws_paths[0] if ws_paths else "")
    cwd = payload_cwd or os.getcwd()
    if claude_tool in ("run_command", "Bash"):
        override = tool_input.get("Cwd")
        if isinstance(override, str) and override:
            cwd = os.path.abspath(os.path.join(cwd, override))
            payload_cwd = cwd if payload_cwd else ""
    conv_id = as_str(data.get("conversationId"))
    root_id = data.get("rootConversationId")
    is_worker = isinstance(root_id, str) and bool(root_id) and root_id != conv_id
    transcript_path = as_str(data.get("transcriptPath"))

    run_dir, agent_type = resolve_identity(conv_id, tool_input, payload_cwd)
    try:
        record_session(
            conv_id, transcript_path, cwd, run_dir,
            bool(agent_type) or is_worker, claude_tool == "AskUserQuestion",
        )
    except (OSError, ValueError, TypeError):
        pass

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
    if conv_id:
        translated["conversation_id"] = conv_id
    if isinstance(root_id, str) and root_id:
        translated["root_conversation_id"] = root_id
    if tool_call.get("id"):
        translated["tool_use_id"] = tool_call["id"]
    if event == "SessionStart":
        translated["source"] = "startup"
    if agent_type:
        translated["agent_type"] = agent_type
        if conv_id:
            translated["agent_id"] = conv_id

    cmd = [raw_hook, *hook_args]
    try:
        runs = [run_guard(cmd, translated, cwd)]
        command = tool_input.get("command")
        if target_hook == "parent-tree-guard.sh" and claude_tool == "Bash" and isinstance(command, str):
            folder = cd_target(command, cwd)
            if folder and folder != cwd:
                runs.append(run_guard(cmd, dict(translated, cwd=folder), folder))
    except OSError:
        emit({"decision": "allow"} if event == "PreToolUse" else {})
        return

    returncode, out_str, err_str = max(runs, key=lambda r: severity(r[0]))
    out_obj = parse_json_obj(out_str)
    hso = out_obj.get("hookSpecificOutput") if isinstance(out_obj, dict) else None
    hso = hso if isinstance(hso, dict) else {}

    if event in ("SessionStart", "PreInvocation"):
        ctx = hso.get("additionalContext")
        if not ctx and returncode != 0:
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
        if returncode == 0:
            res = {"decision": "allow"}
            sys_msg = out_obj.get("systemMessage") if isinstance(out_obj, dict) else None
            if isinstance(sys_msg, str) and sys_msg.strip():
                res["reason"] = sys_msg.strip()
            emit(res)
        elif returncode == 2:
            reason = err_str or out_str or "Blocked by hook"
            emit({"decision": "deny", "reason": reason})
        else:
            reason = err_str or out_str or f"Hook exited with status {returncode}"
            emit({"decision": "ask", "reason": reason})
        return

    if event == "PostToolUse":
        if returncode == 2:
            msg = err_str or out_str or "PostToolUse hook reported blocking errors"
            emit({"overwriteResult": msg})
        else:
            emit({})
        return

    if event == "Stop":
        block_decision = isinstance(out_obj, dict) and out_obj.get("decision") == "block"
        if block_decision or returncode == 2:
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


try:
    main()
except Exception as exc:
    event = STATE["event"]
    raw = STATE["raw"]
    if event == "PreToolUse" or (event is None and ("toolCall" in raw or "PreToolUse" in raw)):
        emit({"decision": "ask", "reason": f"agy-hook-adapter: {type(exc).__name__}: {str(exc)[:200]}"})
    else:
        emit({})
' "$@"
