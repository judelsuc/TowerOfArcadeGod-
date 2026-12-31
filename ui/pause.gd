extends CanvasLayer

@onready var label: Label = $Label

func _ready() -> void:
	UiTheme.apply(label)
	label.text = "%s\n\n%s\n\n%s\n\n%s" % [I18n.t("pause_title"), I18n.t("pause_resume"), I18n.t("pause_retry"), I18n.t("pause_menu")]
	if TouchControls.active:  # les boutons disent déjà le reste
		label.text = "%s\n\n%s" % [I18n.t("pause_title"), I18n.t("pause_cost")]

func _close() -> void:
	Sfx.play("back")
	get_tree().paused = false
	queue_free()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	match event.keycode:
		KEY_ESCAPE, KEY_P:
			_close()
		KEY_R:
			_close()
			var level := LevelLoader.current_level
			if is_instance_valid(level) and level.state == level.State.PLAY:
				level._on_lost()
		KEY_M:
			_close()
			LevelLoader.show_menu()
