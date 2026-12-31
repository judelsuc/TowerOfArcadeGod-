#!/bin/bash
# Construit les versions Windows et Mac (et Linux, pour tester ici) dans export/desktop.
# Même moteur de rendu que la version web (OpenGL), fenêtre agrandie au lancement.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
git -C "$ROOT" ls-files -z --cached --others --exclude-standard | (cd "$ROOT" && tar --null -T - -cf -) | tar -xf - -C "$TMP"
sed -i 's#^\[rendering\]$#[rendering]\n\nrenderer/rendering_method="gl_compatibility"\ntextures/vram_compression/import_etc2_astc=true#; s#^\[display\]$#[display]\n\nwindow/size/mode=2#' "$TMP/project.godot"
OUT="$TMP/export"; mkdir -p "$OUT/win" "$OUT/linux"; touch "$OUT/.gdignore"
godot --headless --path "$TMP" --import > /dev/null 2>&1
build() { godot --headless --path "$TMP" --export-release "$1" "$2" 2>&1 | grep -E 'ERROR|WARNING|error' || true; test -s "$2"; }
build Windows "$OUT/win/TowerOfArcadeGod.exe"
build Linux "$OUT/linux/TowerOfArcadeGod.x86_64"
build macOS "$OUT/TowerOfArcadeGod-Mac.zip"
(cd "$OUT/win" && zip -q -9 ../TowerOfArcadeGod-Windows.zip TowerOfArcadeGod.exe)
rm -rf "$ROOT/export/desktop"; mkdir -p "$ROOT/export/desktop"; touch "$ROOT/export/.gdignore"
mv "$OUT"/*.zip "$OUT/linux/TowerOfArcadeGod.x86_64" "$ROOT/export/desktop/"
ls -la "$ROOT/export/desktop"
