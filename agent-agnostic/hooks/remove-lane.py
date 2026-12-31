#!/usr/bin/env python3
import os
import re
import subprocess
import sys
from pathlib import Path


class Refused(Exception):
    pass


def git(cwd, *args):
    return subprocess.run(
        ["git", "-C", str(cwd), *args], capture_output=True, text=True, errors="surrogateescape"
    )


def one_line(text):
    return " ".join(text.split())


def git_out(cwd, *args):
    result = git(cwd, *args)
    if result.returncode != 0:
        raise Refused(f"git {args[0]} failed: {one_line(result.stderr)}")
    return result.stdout


def registered_worktrees(main):
    worktrees = {}
    path = None
    for field in git_out(main, "worktree", "list", "--porcelain").split("\n"):
        if field.startswith("worktree "):
            path = Path(field.removeprefix("worktree ")).resolve()
            worktrees[path] = None
        elif field.startswith("branch refs/heads/"):
            worktrees[path] = field.removeprefix("branch refs/heads/")
    return worktrees


def workflows_dir(main):
    resolver = Path(__file__).resolve().parent / "resolve-config.sh"
    result = subprocess.run(
        [str(resolver), "CLAUDE_WORKFLOWS_DIR", "--default", ".workflows", "--root", str(main)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise Refused(f"cannot resolve the workflows folder: {one_line(result.stderr)}")
    return (main / result.stdout.rstrip("\n")).resolve()


def report_status(report):
    fences = 0
    for line in report.read_text(errors="replace").splitlines():
        if line.startswith("```"):
            fences += 1
            if fences == 2:
                break
        elif fences == 1 and line.startswith("status:"):
            return line.removeprefix("status:").strip()
    return None


def check(argument):
    common = git(Path.cwd(), "rev-parse", "--path-format=absolute", "--git-common-dir")
    if common.returncode != 0:
        raise Refused("the current directory is not in a git repository")
    main = Path(common.stdout.rstrip("\n")).parent.resolve()

    lane = Path(argument).resolve()
    workflows = workflows_dir(main)
    if workflows not in lane.parents:
        raise Refused(f"{lane} is outside the workflows folder {workflows}")

    worktrees = registered_worktrees(main)
    if lane not in worktrees:
        raise Refused(f"{lane} is not a registered worktree of this repo")

    branch = worktrees[lane]
    suffix = re.search(r"-l([0-9]+)$", lane.name)
    if (
        not suffix
        or not branch
        or not branch.endswith(suffix.group())
        or (lane / ".artifacts" / "progress-log.md").exists()
    ):
        raise Refused(f"{lane} is not a lane")
    lane_id = f"l{suffix.group(1)}"

    parent_branch = branch.removesuffix(suffix.group())
    parent = next((path for path, name in worktrees.items() if name == parent_branch), None)
    if parent is None or workflows not in parent.parents or not parent.is_dir():
        raise Refused(f"no parent worktree for {parent_branch} in the workflows folder")

    merged = git(main, "merge-base", "--is-ancestor", f"refs/heads/{branch}", f"refs/heads/{parent_branch}")
    if merged.returncode != 0:
        raise Refused(f"{branch} has commits that are not in the parent branch {parent_branch}")

    status = git(lane, "status", "--porcelain", "--untracked-files=all")
    if status.returncode != 0 or status.stdout:
        raise Refused(f"{lane} has unsaved work or git status failed")

    run_dir = parent / ".artifacts"
    report = run_dir / "reports" / f"{lane_id}-exit.md"
    if not report.is_file() or report_status(report) != "success":
        raise Refused(f"no exit report with status success at {report}")

    binding = run_dir / "lanes" / f"{lane_id}.agent"
    dot_git = lane / ".git"
    if not binding.is_file():
        raise Refused(f"no lane binding at {binding}")
    if not dot_git.is_file():
        raise Refused(f"{dot_git} is missing")

    written = report.stat().st_mtime_ns
    if written <= max(dot_git.stat().st_mtime_ns, binding.stat().st_mtime_ns):
        raise Refused(f"the exit report is older than the worktree or the lane binding: {report}")

    return lane, branch, parent


def main():
    try:
        arguments = sys.argv[1:]
        if len(arguments) != 1 or arguments[0].startswith("-"):
            raise Refused("usage: remove-lane.py <lane-worktree-path>")
        lane, branch, parent = check(arguments[0])
        git_out(parent, "worktree", "remove", str(lane))
    except (Refused, OSError, RuntimeError) as error:
        print(f"remove-lane: refused: {one_line(str(error))}", file=sys.stderr)
        return 1

    git(parent, "worktree", "prune")
    deleted = git(parent, "branch", "-d", branch)
    if deleted.returncode != 0:
        print(
            f"remove-lane: the worktree is removed, but could not delete branch {branch}: "
            f"{one_line(deleted.stderr)}",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
