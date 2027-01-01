#!/usr/bin/env python3
import argparse
import os
import posixpath
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
SELF_TEST = "tests/pick-tests.test.sh"
SELF_TEST_FILES = {"scripts/pick-tests.py", "AGENTS.md"}
DOC_DIRS = {"docs", "project-plans"}
UNSCANNED_DIRS = DOC_DIRS | {"tests", ".git"}
COMMON_NAMES = {"SKILL.md", "AGENTS.md", "README.md"}

ASSIGNMENT = re.compile(
    r"""\s*(?:(?:local|readonly|export)\s+)?([A-Za-z_]\w*)=("[^"\s]*"|'[^'\s]*'|\S*)\s*$"""
)
REFERENCE = re.compile(r"\$(?:\{([A-Za-z_]\w*)\}|([A-Za-z_]\w*))")
UNKNOWN = re.compile(r"\$(?:\{\w+\}|\d|[A-Za-z_]\w*)")
QUOTED_PREFIX = re.compile(
    r""""(\$(?:\{\w+\}|\w+))"(/(?:\$\{\w+\}|[^\s"'`;|:,(){}\[\]])*)"""
)
PATH_END = r"""\s"'`;|:,(){}\[\]"""


def fail(message):
    sys.stderr.write(f"pick-tests: {message}\n")
    sys.exit(2)


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], capture_output=True, check=False)


def git_paths(*args):
    result = git(*args)
    if result.returncode != 0:
        fail(os.fsdecode(result.stderr).strip())
    return [os.fsdecode(path) for path in result.stdout.split(b"\0") if path]


def changed_since(ref):
    base = git("merge-base", "--end-of-options", ref, "HEAD")
    if base.returncode != 0:
        fail(f"unknown ref, or no common history with HEAD: {ref}")
    commit = os.fsdecode(base.stdout).strip()
    tracked = git_paths("diff", "--name-only", "--no-renames", "-z", commit, "--")
    untracked = git_paths("ls-files", "--others", "--exclude-standard", "-z")
    return tracked + untracked


def repo_path(given):
    path = os.path.normpath(os.path.join(ROOT, given))
    if not path.startswith(ROOT + os.sep):
        path = os.path.join(
            os.path.realpath(os.path.dirname(path)), os.path.basename(path)
        )
    if not given or not path.startswith(ROOT + os.sep):
        fail(f"not a file inside the repo: {given!r}")
    return os.path.relpath(path, ROOT)


def expand(text, variables, seen=frozenset()):
    def value(match):
        name = match.group(1) or match.group(2)
        if name in seen or name not in variables:
            return match.group(0)
        return expand(variables[name], variables, seen | {name})

    return REFERENCE.sub(value, text)


def folder_paths(lines, top_dirs):
    if not top_dirs:
        return set()
    names = "|".join(map(re.escape, top_dirs))
    pattern = re.compile(rf"(?<![\w.\-])(?:{names})(?=$|[/{PATH_END}])[^{PATH_END}]*")
    kept = set()
    for line in lines:
        for found in pattern.findall(UNKNOWN.sub("*", line)):
            path = posixpath.normpath(found)
            if path.split("/")[0] not in top_dirs:
                continue
            if "*" in path or os.path.isdir(os.path.join(ROOT, path)):
                kept.add(path)
    return kept


class Test:
    def __init__(self, path, top_dirs):
        self.path = path
        with open(
            os.path.join(ROOT, path), encoding="utf-8", errors="replace"
        ) as handle:
            self.plain = handle.read()
        variables = {}
        expanded = []
        commands = []
        for line in self.plain.split("\n"):
            line = QUOTED_PREFIX.sub(r'"\1\2"', line)
            assignment = ASSIGNMENT.match(line)
            if assignment:
                name, value = assignment.groups()
                variables[name] = expand(re.sub("[\"']", "", value), variables)
            filled = expand(line, variables)
            expanded.append(filled)
            if not (
                assignment
                or line.lstrip().startswith("#")
                or re.search(r"\bmkdir\b", line)
            ):
                commands.append(filled)
        self.expanded = "\n".join(expanded)
        self.folders = folder_paths(commands, top_dirs)

    def names(self, changed):
        parent, name = posixpath.split(changed)
        if name in COMMON_NAMES:
            if not parent:
                pattern = rf"\$(?:REPO_ROOT|ROOT)/{re.escape(name)}(?![\w\-])"
                return re.search(pattern, self.plain) is not None
            name = f"{posixpath.basename(parent)}/{name}"
        pattern = re.compile(rf"(?<![\w.\-]){re.escape(name)}(?![\w\-])")
        return any(pattern.search(text) for text in (self.plain, self.expanded))

    def covers(self, changed):
        parts = changed.split("/")
        for folder in self.folders:
            wanted = folder.split("/")
            if len(wanted) <= len(parts) and all(
                re.fullmatch(re.escape(want).replace(r"\*", ".*"), part)
                for want, part in zip(wanted, parts)
            ):
                return True
        return False


def read_tests():
    top_dirs = [
        entry.name
        for entry in os.scandir(ROOT)
        if entry.is_dir() and entry.name not in UNSCANNED_DIRS
    ]
    test_dir = os.path.join(ROOT, "tests")
    if not os.path.isdir(test_dir):
        return []
    return [
        Test(f"tests/{name}", top_dirs)
        for name in os.listdir(test_dir)
        if name.endswith(".test.sh")
        and not name.startswith(".")
        and os.path.isfile(os.path.join(test_dir, name))
    ]


def pick(changed_files):
    tests = read_tests()
    test_paths = {test.path for test in tests}
    picked = set()
    docs = 0
    for changed in sorted(set(changed_files)):
        if changed.split("/")[0] in DOC_DIRS:
            docs += 1
            continue
        searched = [
            test
            for test in tests
            if test.path != SELF_TEST or changed in SELF_TEST_FILES
        ]
        named = {test.path for test in searched if test.names(changed)}
        if changed in test_paths:
            named.add(changed)
        folder_wide = {test.path for test in searched if test.covers(changed)}
        picked |= named | folder_wide
        if not named:
            line = f"skipped: {changed} -> no test names this file"
            if folder_wide:
                line += f"; {len(folder_wide)} folder-wide tests picked"
            print(line, file=sys.stderr)
    if docs:
        print(
            f"skipped: docs/ and project-plans/ ({docs} files) -> docs and plans pick no tests",
            file=sys.stderr,
        )
    return sorted(picked)


def main():
    parser = argparse.ArgumentParser(
        prog="pick-tests",
        description="Print the tests a set of changed files reaches.",
    )
    parser.add_argument(
        "--since", metavar="ref", help="files changed since the merge-base with ref"
    )
    parser.add_argument(
        "files", nargs="*", help="changed files, relative to the repo root"
    )
    args = parser.parse_args()
    if (args.since is None) == (not args.files):
        parser.error("give either --since <ref> or file paths")
    if args.since is None:
        changed = [repo_path(given) for given in args.files]
    else:
        changed = changed_since(args.since)
    for path in pick(changed):
        print(path)


if __name__ == "__main__":
    main()
