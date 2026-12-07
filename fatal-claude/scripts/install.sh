#!/bin/bash
# Restore the fataL Claude template into ~/.zeron/templates/fatal-claude.
# Backs up an existing live copy first, then activates the template.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$HERE/template"
DEST="$HOME/.zeron/templates/fatal-claude"
ZERON="/Applications/Zeron.app/Contents/MacOS/zeron"
BACKUPS="$HERE/backups"

if [ -d "$DEST" ]; then
	mkdir -p "$BACKUPS"
	STAMP="$(date +%Y%m%d-%H%M%S)"
	tar -czf "$BACKUPS/fatal-claude-$STAMP.tar.gz" -C "$(dirname "$DEST")" "$(basename "$DEST")"
	echo "Existing template backed up to backups/fatal-claude-$STAMP.tar.gz"
	rsync -a --delete --exclude .base.json --exclude README.md "$SRC/" "$DEST/"
else
	mkdir -p "$DEST"
	rsync -a "$SRC/" "$DEST/"
fi

"$ZERON" template status fatal-claude
"$ZERON" template use fatal-claude

echo ""
echo "Done. Now press Keep in Zeron — until then the template runs as a preview and sending is blocked."
