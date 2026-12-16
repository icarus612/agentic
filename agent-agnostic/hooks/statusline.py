#!/usr/bin/env python3
import datetime
import json
import os
import shutil
import subprocess
import sys
import time


RESET = "\033[0m"
DIM = "\033[2m"
CYAN = "\033[36m"
GREEN = "\033[32m"
YELLOW = "\033[33m"
RED = "\033[31m"


def use_color():
    return "NO_COLOR" not in os.environ


def paint(text, code):
    if not use_color() or not code:
        return text
    return f"{code}{text}{RESET}"


def pct_color(used_pct):
    if used_pct >= 80:
        return RED
    if used_pct >= 60:
        return YELLOW
    return GREEN


def now_ts():
    override = os.environ.get("STATUSLINE_NOW")
    if override:
        try:
            return float(override)
        except ValueError:
            pass
    return time.time()


def parse_reset_ts(val):
    if val is None or val == "":
        return None
    if isinstance(val, (int, float)):
        return float(val)
    if isinstance(val, str):
        s = val.strip()
        if s.isdigit():
            return float(s)
        try:
            if s.endswith("Z"):
                s = s[:-1] + "+00:00"
            return datetime.datetime.fromisoformat(s).timestamp()
        except ValueError:
            return None
    return None


def fmt_delta(reset_ts, current_ts):
    if reset_ts is None:
        return ""
    secs = max(0, int(round(reset_ts - current_ts)))
    days, rem = divmod(secs, 86400)
    hours, rem = divmod(rem, 3600)
    mins = rem // 60
    if days > 0:
        return f"{days}d{hours}h"
    if hours > 0:
        return f"{hours}h{mins}m"
    return f"{mins}m"


def fmt_window(label, used_pct, reset_ts, current_ts, mode, compact):
    used = max(0.0, min(100.0, float(used_pct)))
    display = (100.0 - used) if mode == "remaining" else used
    suffix = " left" if mode == "remaining" else ""
    pct_str = paint(f"{round(display)}%{suffix}", pct_color(used))
    delta = "" if compact else fmt_delta(reset_ts, current_ts)
    tail = f" {paint(f'({delta})', DIM)}" if delta else ""
    return f"{paint(label, DIM)} {pct_str}{tail}"


def read_git_branch(path):
    if not path:
        return ""
    cur = os.path.abspath(path)
    while True:
        git_entry = os.path.join(cur, ".git")
        if os.path.exists(git_entry):
            head_path = None
            if os.path.isdir(git_entry):
                head_path = os.path.join(git_entry, "HEAD")
            elif os.path.isfile(git_entry):
                try:
                    raw = open(git_entry, encoding="utf-8").read().strip()
                    if raw.startswith("gitdir:"):
                        gdir = raw.split(":", 1)[1].strip()
                        if not os.path.isabs(gdir):
                            gdir = os.path.normpath(os.path.join(cur, gdir))
                        head_path = os.path.join(gdir, "HEAD")
                except OSError:
                    return ""
            if head_path and os.path.isfile(head_path):
                try:
                    head = open(head_path, encoding="utf-8").read().strip()
                    if head.startswith("ref: refs/heads/"):
                        return head[len("ref: refs/heads/"):]
                    return head[:7]
                except OSError:
                    return ""
            return ""
        parent = os.path.dirname(cur)
        if parent == cur:
            return ""
        cur = parent


def agy_cache_path():
    override = os.environ.get("STATUSLINE_AGY_CACHE")
    if override:
        return override
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "agy-statusline", "usage.json")


def find_agy_bin():
    override = os.environ.get("STATUSLINE_AGY_BIN")
    if override:
        return override
    found = shutil.which("agy")
    if found:
        return found
    candidate = os.path.expanduser("~/.local/bin/agy")
    return candidate if os.path.isfile(candidate) else ""


def refresh_agy_cache():
    cache_file = agy_cache_path()
    lock_file = cache_file + ".lock"
    os.makedirs(os.path.dirname(cache_file), exist_ok=True)
    try:
        agy_bin = find_agy_bin()
        if not agy_bin:
            return False
        proc = subprocess.run(
            [agy_bin, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return False
        payload = json.loads(proc.stdout)
        groups = payload.get("command", {}).get("data", {}).get("groups")
        if payload.get("status") != "SUCCESS" or not isinstance(groups, list):
            return False
        tmp = f"{cache_file}.tmp.{os.getpid()}"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump({"fetched_at": time.time(), "groups": groups}, fh)
        os.replace(tmp, cache_file)
        return True
    except (OSError, ValueError, subprocess.SubprocessError):
        return False
    finally:
        try:
            os.remove(lock_file)
        except OSError:
            pass


def trigger_agy_refresh(cache_file, current_ts):
    if os.environ.get("STATUSLINE_AGY_SYNC") == "1":
        refresh_agy_cache()
        return
    lock_file = cache_file + ".lock"
    try:
        os.makedirs(os.path.dirname(cache_file), exist_ok=True)
        if os.path.exists(lock_file):
            age = current_ts - os.path.getmtime(lock_file)
            if 0 <= age < 30:
                return
        with open(lock_file, "w", encoding="utf-8") as fh:
            fh.write(str(os.getpid()))
        subprocess.Popen(
            [sys.executable, os.path.abspath(__file__), "--refresh-agy-cache"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
            close_fds=True,
        )
    except OSError:
        pass


def load_agy_groups(current_ts):
    cache_file = agy_cache_path()
    ttl = float(os.environ.get("STATUSLINE_AGY_TTL", "60"))
    max_stale = float(os.environ.get("STATUSLINE_AGY_MAX_STALE", "1800"))

    cached_groups = None
    stale = True
    if os.path.isfile(cache_file):
        try:
            with open(cache_file, encoding="utf-8") as fh:
                doc = json.load(fh)
            fetched_at = float(doc.get("fetched_at", os.path.getmtime(cache_file)))
            age = current_ts - fetched_at
            groups = doc.get("groups")
            if isinstance(groups, list):
                if age <= max_stale:
                    cached_groups = groups
                if age <= ttl:
                    stale = False
        except (OSError, ValueError):
            pass

    if stale:
        trigger_agy_refresh(cache_file, current_ts)
        if os.environ.get("STATUSLINE_AGY_SYNC") == "1" and os.path.isfile(cache_file):
            try:
                with open(cache_file, encoding="utf-8") as fh:
                    doc = json.load(fh)
                if isinstance(doc.get("groups"), list):
                    cached_groups = doc["groups"]
            except (OSError, ValueError):
                pass

    return cached_groups


def is_third_party_model(model_info):
    text = f"{model_info.get('id', '')} {model_info.get('display_name', '')}".lower()
    return any(tok in text for tok in ("claude", "opus", "sonnet", "haiku", "gpt", "openai", "o1", "o3", "o4"))


def is_third_party_group(group):
    name = (group.get("name") or "").lower()
    if any(tok in name for tok in ("claude", "gpt", "3p", "third")):
        return True
    for b in group.get("buckets") or []:
        if (b.get("id") or "").lower().startswith("3p"):
            return True
    return False


def pick_agy_group(groups, model_info):
    if not groups:
        return None
    want_3p = is_third_party_model(model_info)
    for g in groups:
        if is_third_party_group(g) == want_3p:
            return g
    return groups[0]


def extract_bucket_windows(group):
    out = {}
    for b in group.get("buckets") or []:
        win = (b.get("window") or "").lower()
        bid = (b.get("id") or "").lower()
        rem = b.get("remaining_fraction")
        if rem is None:
            continue
        used_pct = (1.0 - float(rem)) * 100.0
        reset_ts = parse_reset_ts(b.get("reset_time"))
        if win == "5h" or bid.endswith("-5h"):
            out["5h"] = (used_pct, reset_ts)
        elif win in ("weekly", "1w", "7d") or bid.endswith("-weekly"):
            out["1w"] = (used_pct, reset_ts)
    return out


def render(data):
    current_ts = now_ts()
    mode = os.environ.get("STATUSLINE_QUOTA_MODE", "used").strip().lower()
    if mode not in ("used", "remaining"):
        mode = "used"

    width = data.get("terminal_width")
    compact = isinstance(width, (int, float)) and 0 < width < 85

    is_agy = (
        data.get("product") == "antigravity"
        or "agent_state" in data
        or "vcs" in data
    )

    row1 = []
    row2 = []

    model_info = data.get("model") if isinstance(data.get("model"), dict) else {}
    model_name = model_info.get("display_name") or model_info.get("id") or ""
    if model_name:
        row1.append(paint(model_name, CYAN))

    vcs = data.get("vcs") if isinstance(data.get("vcs"), dict) else {}
    if vcs.get("branch"):
        dirty = "*" if vcs.get("dirty") else ""
        row1.append(f"{vcs['branch']}{dirty}")
    else:
        ws = data.get("workspace") if isinstance(data.get("workspace"), dict) else {}
        cwd = ws.get("current_dir") or data.get("cwd") or ""
        if cwd:
            branch = read_git_branch(cwd)
            base = os.path.basename(os.path.normpath(cwd))
            row1.append(f"{base} ({branch})" if branch and not compact else (branch or base))

    ctx = data.get("context_window") if isinstance(data.get("context_window"), dict) else {}
    ctx_used = ctx.get("used_percentage")
    if isinstance(ctx_used, (int, float)):
        row2.append(f"{paint('ctx', DIM)} {paint(f'{round(ctx_used)}%', pct_color(ctx_used))}")

    rate_limits = data.get("rate_limits") if isinstance(data.get("rate_limits"), dict) else {}
    rendered_limits = False

    for key, label in (("five_hour", "5h"), ("seven_day", "1w")):
        win = rate_limits.get(key)
        if isinstance(win, dict) and isinstance(win.get("used_percentage"), (int, float)):
            reset_ts = parse_reset_ts(win.get("resets_at"))
            row2.append(fmt_window(label, win["used_percentage"], reset_ts, current_ts, mode, compact))
            rendered_limits = True

    if not rendered_limits and is_agy:
        groups = load_agy_groups(current_ts)
        if groups:
            if os.environ.get("STATUSLINE_AGY_ALL_GROUPS") == "1":
                for g in groups:
                    tag = "3p" if is_third_party_group(g) else "G"
                    wins = extract_bucket_windows(g)
                    parts = []
                    for lbl in ("5h", "1w"):
                        if lbl in wins:
                            used_pct, reset_ts = wins[lbl]
                            parts.append(fmt_window(f"{tag}:{lbl}", used_pct, reset_ts, current_ts, mode, compact))
                    row2.extend(parts)
            else:
                group = pick_agy_group(groups, model_info)
                wins = extract_bucket_windows(group) if group else {}
                for lbl in ("5h", "1w"):
                    if lbl in wins:
                        used_pct, reset_ts = wins[lbl]
                        row2.append(fmt_window(lbl, used_pct, reset_ts, current_ts, mode, compact))
        else:
            row2.append(paint("5h … │ 1w …", DIM))

    sep = paint(" │ ", DIM)
    rows = [sep.join(r) for r in (row1, row2) if r]
    return "\n".join(rows)


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--refresh-agy-cache":
        refresh_agy_cache()
        return

    raw = sys.stdin.read().strip()
    if not raw:
        return
    try:
        data = json.loads(raw)
    except ValueError:
        return
    if not isinstance(data, dict):
        return

    line = render(data)
    if line:
        sys.stdout.write(line + "\n")


if __name__ == "__main__":
    main()
