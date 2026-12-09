#!/usr/bin/env bash
# Starts a release on Blacksmith (.github/workflows/release.yml) instead of
# building on this Mac. Pushes the current commit, then a release tag naming the
# platforms; the workflow bumps the patch version, commits it to the branch and
# ships each platform with deploy.sh on its own runner.
#
#   ./tool/release_ci.sh                       # every platform
#   ./tool/release_ci.sh ios android           # just these
#   platforms: ios macos android web windows linux
#
# A tag rather than workflow_dispatch: dispatch only works for workflows on the
# default branch (main), and releases ship from dev (same as desktop.yml).
set -euo pipefail
cd "$(dirname "$0")/.."

all="ios macos android web windows linux"
picked="${*:-$all}"
for p in $picked; do
  case " $all " in *" $p "*) ;; *) echo "❌ unknown platform: $p ($all)"; exit 1 ;; esac
done
platforms=$(printf '%s' "$picked" | tr ' ' '+')
branch=$(git rev-parse --abbrev-ref HEAD)

git push -q origin "$branch"
tag="release/$platforms/$(date +%s)"
git tag "$tag" HEAD
git push -q origin "refs/tags/$tag"
git tag -d "$tag" >/dev/null

repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
echo "🚀 Release started for: ${picked}"
echo "   https://github.com/$repo/actions/workflows/release.yml"
echo "   The version bump lands on $branch; run 'git pull' once it is done."
