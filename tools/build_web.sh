#!/bin/bash
# Construit la version web dans export/web. La musique est allégée (49 Mo -> quelques Mo) dans une copie temporaire.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
git -C "$ROOT" ls-files -z --cached --others --exclude-standard | (cd "$ROOT" && tar --null -T - -cf -) | tar -xf - -C "$TMP"
for f in "$TMP"/assets/music/*.mp3; do
	ffmpeg -loglevel error -y -i "$f" -map 0:a -map_metadata -1 -ac 1 -ar 32000 -b:a 48k "$TMP/out.mp3" && mv "$TMP/out.mp3" "$f"
done
mkdir -p "$TMP/export/web"
godot --headless --path "$TMP" --import > /dev/null 2>&1
godot --headless --path "$TMP" --export-release Web "$TMP/export/web/index.html" 2>&1 | grep -E 'ERROR|error' || true
test -s "$TMP/export/web/index.pck"
rm -rf "$ROOT/export/web"; mkdir -p "$ROOT/export"; mv "$TMP/export/web" "$ROOT/export/web"; touch "$ROOT/export/.gdignore"
ls -la "$ROOT/export/web"
