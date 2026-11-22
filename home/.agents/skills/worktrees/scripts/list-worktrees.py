"""List checkout status without fetching or refreshing worktree indexes."""

import json
import os
import subprocess
import sys


def read_worktree_git(*args):
    return subprocess.run(
        ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", *args],
        env={**os.environ, "GIT_NO_LAZY_FETCH": "1"},
        capture_output=True,
    )


def worktree_git_path(*args):
    result = read_worktree_git(*args)
    if result.returncode != 0:
        return None
    return os.path.realpath(os.fsdecode(result.stdout.removesuffix(b"\n")))


def worktree_changes(path, common_dir):
    # A stale path could fall back to a parent or belong to a different repository.
    if not os.path.exists(os.path.join(path, ".git")):
        return "unavailable"
    checkout_common_dir = worktree_git_path(
        "-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"
    )
    if checkout_common_dir != common_dir:
        return "unavailable"
    status = read_worktree_git(
        "-C", path, "status", "--porcelain=v1", "-z",
        "--untracked-files=normal", "--ignore-submodules=none",
    )
    if status.returncode != 0:
        return "unavailable"
    return "dirty" if status.stdout else "clean"


def list_worktrees():
    common_dir = worktree_git_path("rev-parse", "--path-format=absolute", "--git-common-dir")
    if common_dir is None:
        print("dot worktrees: Git リポジトリ内で実行してください", file=sys.stderr)
        return 1
    inventory = read_worktree_git("worktree", "list", "--porcelain", "-z")
    if inventory.returncode != 0:
        sys.stderr.buffer.write(inventory.stderr)
        return inventory.returncode

    current = worktree_git_path("rev-parse", "--show-toplevel")
    print("CURRENT\tBRANCH\tCHANGES\tLOCK\tWORKTREE")
    for record in os.fsdecode(inventory.stdout).split("\0\0"):
        fields = {}
        for field in record.split("\0"):
            name, _, value = field.partition(" ")
            fields[name] = value
        if "worktree" not in fields or "bare" in fields:
            continue

        path = fields["worktree"]
        marker = "*" if current == os.path.realpath(path) else "-"
        branch = fields.get("branch", "(detached)").removeprefix("refs/heads/")
        changes = "unavailable" if "prunable" in fields else worktree_changes(path, common_dir)
        lock = "locked" if "locked" in fields else "unlocked"
        display_path = path if path.isprintable() else json.dumps(path)
        print(marker, branch, changes, lock, display_path, sep="\t")
    return 0


if __name__ == "__main__":
    sys.exit(list_worktrees())
