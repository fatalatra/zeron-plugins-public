#!/bin/bash
# Save the live template's state back into template/ and commit it.
# Usage: scripts/save.sh "commit message"
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$HOME/.zeron/templates/fatal-claude"
DEST="$HERE/template"

rsync -a --delete --exclude .base.json --exclude README.md "$SRC/" "$DEST/"

cd "$HERE"
git add -A -- template
if git diff --cached --quiet -- template; then
	echo "Nothing changed."
else
	git commit --only -m "${1:-Save template state}" -- template
fi
