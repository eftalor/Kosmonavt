#!/bin/zsh
# Builds on this Mac and publishes a GitHub release. Usage: scripts/release.sh X.Y "release notes (markdown)"
# Needs a clean tree on main. Writes VERSION (commit if it changed), builds, zips, tags vX.Y, pushes, and uploads
# Kosmonavt-X.Y.zip plus a plain Kosmonavt.zip (the README's install uses releases/latest/download/Kosmonavt.zip).
set -euo pipefail
cd "${0:A:h}/.."
v=${1:?version, e.g. 0.2}; notes=${2:?release notes}
[[ $(git branch --show-current) == main ]] || { echo "not on main"; exit 1; }
[[ -z $(git status --porcelain) ]] || { echo "tree not clean"; exit 1; }
git rev-parse -q --verify "refs/tags/v$v" >/dev/null && { echo "tag v$v exists"; exit 1; }
if [[ $(cat VERSION) != "$v" ]]; then
  echo "$v" > VERSION
  git commit -q -m "Release $v" -- VERSION
fi
swift run core-checks | tail -1
./build.sh
rm -rf dist && mkdir dist
ditto -c -k --keepParent Kosmonavt.app "dist/Kosmonavt-$v.zip"
cp "dist/Kosmonavt-$v.zip" dist/Kosmonavt.zip
git tag -a "v$v" -m "$notes"
git push -q origin main "v$v"
gh release create "v$v" "dist/Kosmonavt-$v.zip" dist/Kosmonavt.zip --title "Kosmonavt $v" --notes "$notes"
