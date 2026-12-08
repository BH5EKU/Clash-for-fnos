#!/bin/bash
set -euo pipefail


ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"


FORK="BH5EKU/Clash-for-fnos"
MANAGER="https://github.com/chenpingonline/Clash-Manager.git"


old_commit="$(python3 scripts/read-upstream.py upstream.lock | awk '{print $3}')"
newest_commit="$(git ls-remote "$MANAGER" HEAD | awk '{print $1}')"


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
