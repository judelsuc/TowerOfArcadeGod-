extends Node2D

@onready var label: Label = $Label
@onready var ladder_label: Label = $LadderLabel

func _ready() -> void:
	UiTheme.apply(label)
	UiTheme.apply(ladder_label)
	label.text = "THE TEMPLE OF ARCADE GODS\n\nEntrée : commencer une run (100 étages)\nÉchap : quitter\n\nRecord : %d" % SaveSystem.best_score
	label.add_theme_color_override("font_color", Color("ffee00"))
	ladder_label.add_theme_color_override("font_color", Color("00ffff"))
	MusicManager.play_theme("day")
	_refresh_ladder()

func _refresh_ladder() -> void:
	var lines := ["LADDER (local) :"]
	if SaveSystem.ladder.is_empty():
		lines.append("aucune run enregistrée")
	else:
		for i in mini(5, SaveSystem.ladder.size()):
			var e: Dictionary = SaveSystem.ladder[i]
			lines.append("%d. %d pts — %d étages — seed %d" % [i + 1, e.score, e.floors, e.seed])
	ladder_label.text = "\n".join(lines)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ENTER:
			LevelLoader.start_run(randi())
		elif event.keycode == KEY_ESCAPE:
			get_tree().quit()
