#!/usr/bin/env bash
# PreToolUse guard: the main session must not read a `context: fork` skill itself.
# Stdin: translated payload. exit 0 = allow, exit 2 = deny (reason on stderr).
exec python3 -I -c '
import json, os, re, shlex, sys

MESSAGE = (
    "Do not read this skill in your own session: it is marked context: fork. "
    "Launch a subagent with Workspace \"inherit\" whose prompt gives the skill path, "
    "the arguments and the report path; wait for it; read only its result."
)


def is_fork_skill(path):
    path = os.path.normpath(path)
    if os.path.basename(path) != "SKILL.md":
        return False
    home = os.path.expanduser("~")
    installed = path.startswith(os.path.join(home, ".gemini", "config", "skills") + os.sep)
    if not installed:
        parts = path.split(os.sep)
        installed = any(a == ".agents" and b == "skills" for a, b in zip(parts, parts[1:]))
    if not installed:
        return False
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            lines = handle.read().splitlines()
    except OSError:
        return False
    if not lines or lines[0].strip() != "---":
        return False
    for line in lines[1:]:
        if line.strip() == "---":
            return False
        if re.fullmatch(r"context:\s*([\"\x27]?)fork\1\s*", line.strip()):
            return True
    return False


def resolve(word, base):
    word = os.path.expanduser(word.replace("${HOME}", "$HOME").replace("$HOME", os.path.expanduser("~")))
    return os.path.normpath(word if os.path.isabs(word) else os.path.join(base, word))


def command_hits(command, cwd):
    base = cwd
    cd_step = re.compile(r"\s*cd\s+(\"[^\"]*\"|\x27[^\x27]*\x27|[^\s;&|]+)\s*(?:&&|;)\s*")
    while True:
        match = cd_step.match(command)
        if not match:
            break
        base = resolve(match.group(1).strip("\"\x27"), base)
        command = command[match.end():]
    try:
        words = shlex.split(command)
    except ValueError:
        words = command.split()
    for word in words:
        word = word.lstrip("<>").strip("\"\x27")
        if word.endswith("SKILL.md") and is_fork_skill(resolve(word, base)):
            return True
    return False


try:
    data = json.load(sys.stdin)
    conversation = data.get("conversation_id")
    root = data.get("root_conversation_id")
    if not conversation or not root or conversation != root:
        sys.exit(0)
    tool = data.get("tool_name")
    args = data.get("tool_input") or {}
    cwd = data.get("cwd") if isinstance(data.get("cwd"), str) and data.get("cwd") else os.getcwd()
    if tool in ("Read", "read_file", "view_file"):
        target = args.get("file_path")
        denied = isinstance(target, str) and target != "" and is_fork_skill(resolve(target, cwd))
    elif tool == "run_command":
        command = args.get("command")
        denied = isinstance(command, str) and command_hits(command, cwd)
    else:
        denied = False
except Exception:
    sys.exit(0)

if denied:
    sys.stderr.write(MESSAGE + "\n")
    sys.exit(2)
sys.exit(0)
'
