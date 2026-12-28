extends Node2D

@onready var label: Label = $Label
@onready var ladder_label: Label = $LadderLabel

func _ready() -> void:
	UiTheme.apply(label)
	UiTheme.apply(ladder_label)
	label.text = "THE TEMPLE OF ARCADE GODS\n\n%s\n%s\n%s\n\n%s" % [I18n.t("play"), I18n.t("quit"), I18n.t("options"), I18n.t("record") % SaveSystem.best_score]
	label.add_theme_color_override("font_color", Color("ffee00"))
	ladder_label.add_theme_color_override("font_color", Color("00ffff"))
	MusicManager.play_theme("day")
	_refresh_ladder()

func _refresh_ladder() -> void:
	var lines := [I18n.t("ladder_title")]
	if SaveSystem.ladder.is_empty():
		lines.append(I18n.t("ladder_empty"))
	else:
		for i in mini(5, SaveSystem.ladder.size()):
			var e: Dictionary = SaveSystem.ladder[i]
			lines.append("%d. %d pts — %d étages — seed %d" % [i + 1, e.score, e.floors, e.seed])
	ladder_label.text = "\n".join(lines)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ENTER:
			LevelLoader.start_run(randi())
		elif event.keycode == KEY_O:
			LevelLoader.show_options()
		elif event.keycode == KEY_ESCAPE:
			get_tree().quit()
