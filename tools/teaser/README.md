# Bande-annonce

`plan.py` écrit le scénario (plans, textes, sons), `film.gd` filme de vraies parties jouées par les robots, `montage.gd` compose les images, `mix.py` fait le son (numpy et ffmpeg requis).

1. `godot --path . --fixed-fps 30 --resolution 1920x1160 res://tools/teaser/film.tscn -- <clips> 68:400:60 summit-glory:0:170 …` (durées : voir `plan.py`, 30 images par seconde)
2. `python3 tools/teaser/plan.py plan.json`
3. `godot --path . --fixed-fps 30 --resolution 1920x1080 res://tools/teaser/montage.tscn -- plan.json <clips> <images>`
4. `python3 tools/teaser/mix.py plan.json <clips> son.wav`
5. `ffmpeg -framerate 30 -i <images>/%05d.jpg -i son.wav -af loudnorm=I=-15:TP=-1.5 -c:v libx264 -crf 21 -pix_fmt yuv420p -c:a aac teaser.mp4`
