#!/bin/bash
set -euo pipefail
root=$(git rev-parse --show-toplevel)
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
git init -q -b main "$tmp"
cd "$tmp"
git config user.name Test
git config user.email test@example.invalid
mkdir -p Sources/Hanswitch
cp -R "$root/.githooks" "$root/Scripts" .
commit_version() {
    echo "let version = \"$1\"" > Sources/Hanswitch/main.swift
    git add Sources/Hanswitch/main.swift
    git commit --allow-empty -qm "change $1"
}
reject() {
    if "$@" >output 2>error; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
    grep -E 'Invalid version|Tag only|explicit approval|stay in place|need notes|linear history|Main must' error
}
echo 'let version = "0.2.95"' > main.swift
git add main.swift
git commit -qm legacy
git tag v0.2.95
echo 'let version = "0.2.96"' > main.swift
git commit -qam setup
git config core.hooksPath .githooks
git rm -q main.swift
commit_version 0.2.97
git switch -qc feature
reject git update-ref -d refs/heads/main
bad=$(git commit-tree HEAD^{tree} -p HEAD -m "no increment")
reject git update-ref refs/heads/invalid "$bad"
reject commit_version 0.02.98
reject commit_version 0.2.97
reject commit_version 0.3.0
commit_version 0.2.98
reject git tag v0.2.98
echo 'let version = "0.3.0"' > Sources/Hanswitch/main.swift
git add Sources/Hanswitch/main.swift
reject git commit --amend -qm invalid
git restore --source=HEAD --worktree --staged Sources/Hanswitch/main.swift
git commit --amend -qm "change 0.2.98 amended"
commit_version 0.2.99
commit_version 0.3.0
reject git tag v0.3.0
commit_version 0.3.1
git switch -q main
merge=$(git commit-tree feature^{tree} -p main -p feature -m merge)
reject git update-ref refs/heads/main "$merge" "$(git rev-parse main)"
git merge -q --ff-only feature
test "$(git rev-list -1 v0.3.0)" = "$(git rev-parse HEAD^)"
git tag -l --format='%(contents)' v0.3.0 | grep 'change 0.2.98'
python3 Scripts/releases.py release
reject git tag v0.5.0 HEAD^
reject git tag -d v0.3.0
git -c core.hooksPath=/dev/null tag -d v0.3.0
reject git tag v0.3.0 HEAD^
python3 Scripts/releases.py release
reject commit_version 1.0.0
git switch -qc stable
HANSWITCH_APPROVED_MAJOR=v1.0.0 commit_version 1.0.0
git switch -q main
HANSWITCH_APPROVED_MAJOR=v1.0.0 git merge -q --ff-only stable
git tag --points-at HEAD | grep -x v1.0.0
