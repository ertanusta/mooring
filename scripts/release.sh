#!/bin/sh
# Publishes a release: tags the version in scripts/build.sh and uploads the installer to GitHub.
# First raise VERSION there and commit, then: scripts/release.sh "Release notes"
set -eu
cd "$(dirname "$0")/.."
version=$(sed -n 's/^VERSION=//p' scripts/build.sh)
tag="v$version"
notes=${1:?"Write the release notes: scripts/release.sh \"What changed\""}
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first."; exit 1; }
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { echo "$tag already exists; raise VERSION in scripts/build.sh."; exit 1; }
scripts/test.sh
scripts/build.sh
git tag -a "$tag" -m "Mooring $version"
git push origin HEAD "$tag"
gh release create "$tag" "dist/Mooring-$version.dmg" --title "Mooring $version" --notes "$notes"
