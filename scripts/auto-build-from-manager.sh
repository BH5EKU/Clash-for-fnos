#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FORK="BH5EKU/Clash-for-fnos"
MANAGER="chenpingonline/Clash-Manager"

old_commit="$(python3 scripts/read-upstream.py upstream.lock | awk '{print $3}')"
newest_commit="$(git ls-remote "$MANAGER.git" HEAD | awk '{print $1}')"

if [ "$old_commit" = "$newest_commit" ]; then
  echo "Clash-Manager unchanged at $newest_commit"
  exit 0
fi

echo "Clash-Manager changed: $old_commit -> $newest_commit"
./scripts/update-upstream.sh "$newest_commit"

old_version="$(awk -F= '/^version[[:space:]]*=/{gsub(/[[:space:]]/,"",$2);print $2;exit}' fpk/manifest)"
IFS=. read -r major minor patch <<< "$old_version"
new_version="${major}.${minor}.$((patch+1))"
tag="v${new_version}"
sed -i -E "s/^version[[:space:]]*=.*/version = ${new_version}/" fpk/manifest

python3 - <<'PY'
import json
from pathlib import Path
p = Path('update-source.json')
data = json.loads(p.read_text())
data['repository'] = 'BH5EKU/Clash-for-fnos'
p.write_text(json.dumps(data, indent=2) + '\n')
PY

./scripts/check.sh

sudo apt-get update
sudo apt-get install -y --no-install-recommends jq

curl -fsSL --retry 3 https://static2.fnnas.com/fnpack/fnpack-1.3.3-linux-amd64 -o "$RUNNER_TEMP/fnpack"
echo "1464d6aa9b995ebecb263c5ec60f0f4a7cbf45e0ce887836755fd65abd647d1e $RUNNER_TEMP/fnpack" | sha256sum -c -
sudo install -m 0755 "$RUNNER_TEMP/fnpack" /usr/local/bin/fnpack

export CLASH_CI_UNSIGNED_DIR="$RUNNER_TEMP/clash-ci-packages"
mkdir -p "$CLASH_CI_UNSIGNED_DIR"
for arch in x86 arm all; do
  ./scripts/build-manual.sh "$arch"
done
python3 scripts/audit-fpk.py

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add upstream.lock fpk/manifest update-source.json
git commit -m "chore: follow Clash-Manager $newest_commit ($tag)"
git push origin HEAD:refs/heads/master

if ! git ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
  git tag "$tag"
  git push origin "refs/tags/$tag"
fi

cd "$CLASH_CI_UNSIGNED_DIR"
gh release create "$tag" *.fpk *.fpk.sha256 \
  --repo "$FORK" \
  --title "Clash for fnos v$new_version" \
  --notes "Auto-built from Clash-Manager $newest_commit. Packages are unsigned CI builds."

echo "changed=true newest=$newest_commit version=$new_version tag=$tag" >> "$GITHUB_STEP_SUMMARY"
