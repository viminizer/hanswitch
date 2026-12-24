"""Check local ref updates and tag release commits after merging main."""
import os
import re
import subprocess
import sys


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def version(ref):
    path = "Sources/Hanswitch/main.swift"
    if ref.endswith("^") and not git("ls-tree", ref, "--", path):
        path = "main.swift"  # Parent of the package migration.
    source = git("show", f"{ref}:{path}")
    matches = re.findall(r'^let version = "(\d+)\.(\d+)\.(\d+)"$', source, re.M)
    if len(matches) != 1:
        sys.exit(f"Missing or duplicate version at {ref}")
    if any(str(int(part)) != part for part in matches[0]):
        sys.exit(f"Invalid version at {ref}")
    return tuple(map(int, matches[0]))


def name(numbers):
    return "v" + ".".join(map(str, numbers))


def check_step(commit):
    major, minor, patch = version(commit + "^")
    current = version(commit)
    expected = (major, minor, patch + 1) if patch < 99 else (major, minor + 1, 0)
    if current == (major + 1, 0, 0):
        if os.getenv("HANSWITCH_APPROVED_MAJOR") != name(current):
            sys.exit("Major releases require explicit approval from the maintainer")
    elif current != expected or expected[1] > 99:
        sys.exit(f"Invalid version at {commit}. Expected {name(expected)}")


def ancestor(old, new):
    return subprocess.run(["git", "merge-base", "--is-ancestor", old, new]).returncode == 0


def check_refs(lines):
    for line in lines:
        old, new, ref = line.split()
        if ref.startswith("refs/tags/") and subprocess.run(["git", "show-ref", "--verify", "--quiet", ref]).returncode == 0:
            sys.exit("Existing release tags must stay in place")
        if not new.strip("0"):
            if ref == "refs/heads/main":
                sys.exit("Main must stay in place")
            continue
        if ref.startswith("refs/tags/"):
            commit = git("rev-parse", new + "^{commit}")
            current = version(commit)
            if current[2] or ref != "refs/tags/" + name(current) or not ancestor(commit, "main"):
                sys.exit("Tag only the matching minor or major release on main")
            if git("cat-file", "-t", new) != "tag" or "\n\n" not in git("cat-file", "tag", new):
                sys.exit("Release tags need notes")
        elif ref.startswith("refs/heads/"):
            commits = old + ".." + new if old.strip("0") else new
            if ref == "refs/heads/main":
                if not old.strip("0") or not ancestor(old, new):
                    sys.exit("Main must fast-forward")
                if git("rev-list", "--merges", commits):
                    sys.exit("Main requires a linear history")
                introduced = git("rev-list", commits)
            else:
                # Also check replacements made by amend, rebase or a forced update.
                introduced = git("rev-list", commits, "--not", "main")
            for commit in introduced.splitlines():
                check_step(commit)



def release():
    previous = git("describe", "--tags", "--abbrev=0", "--match", "v[0-9]*", "main") if git("tag", "--merged", "main", "--list", "v[0-9]*") else git("rev-list", "--max-parents=0", "main")
    # The last legacy tag predates the move from main.swift to the package.
    commits = git("rev-list", "--reverse", "--first-parent", previous + "..main",
                  "--", "Sources/Hanswitch/main.swift")
    for commit in commits.splitlines():
        current = version(commit)
        if current[2] == 0:
            tag = name(current)
            notes = git("log", "--reverse", "--format=- %s", previous + ".." + commit)
            subprocess.run(["git", "tag", "-a", tag, commit, "-m", f"{tag} changes since {previous}\n\n{notes}"], check=True)
            previous = tag


if __name__ == "__main__":
    if sys.argv[1:] == ["check"]:
        check_refs(sys.stdin)
    elif sys.argv[1:] == ["release"]:
        release()
    else:
        sys.exit("Usage: releases.py check | release")
