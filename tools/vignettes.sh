#!/bin/bash
# Fabrique assets/vignettes/<jeu>.jpg depuis les images du banc (tests/run.py --shots) : une image prise en cours de partie.
# tools/vignettes.sh [dossier_du_banc]
set -euo pipefail
cd "$(dirname "$0")/.."; OUT="${1:-tests/out}"; mkdir -p assets/vignettes
for f in tests/bots/*.gd; do
	g=$(basename "$f" .gd); l=("$OUT/$g/${g}"_0*.png)
	[ -f "${l[0]}" ] || continue
	ffmpeg -loglevel error -y -i "${l[$(( ${#l[@]} / 2 ))]}" -vf "crop=960:540:0:0,scale=240:135:flags=lanczos" -q:v 4 "assets/vignettes/$g.jpg"
done
ls assets/vignettes/*.jpg | wc -l
