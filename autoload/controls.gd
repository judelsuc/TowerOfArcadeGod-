extends Node
## Touches communes à tous les jeux. Échap est réservé à la pause.
##   ui_left/right/up/down : flèches       ui_accept : Entrée / Espace
##   jump  : flèche haut ou X (jeux où « haut » n'a pas d'autre rôle)
##   F11 ou Alt+Entrée : plein écran (ordinateur)
##   btn_b : X                             btn_c : Maj ou C

const MAP := {
	"jump": [KEY_UP, KEY_X],
	"btn_b": [KEY_X],
	"btn_c": [KEY_SHIFT, KEY_C],
	"pause": [KEY_ESCAPE, KEY_P],
}

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in MAP:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in MAP[action]:
			var e := InputEventKey.new()
			e.keycode = key
			InputMap.action_add_event(action, e)

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or OS.has_feature("web"):
		return
	if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()
