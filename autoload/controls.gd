extends Node
## Touches communes à tous les jeux. Échap est réservé à la pause.
##   ui_left/right/up/down : flèches       ui_accept : Entrée / Espace
##   jump  : flèche haut ou X (jeux où « haut » n'a pas d'autre rôle)
##   btn_b : X                             btn_c : Maj ou C

const MAP := {
	"jump": [KEY_UP, KEY_X],
	"btn_b": [KEY_X],
	"btn_c": [KEY_SHIFT, KEY_C],
	"pause": [KEY_ESCAPE, KEY_P],
}

func _enter_tree() -> void:
	for action in MAP:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in MAP[action]:
			var e := InputEventKey.new()
			e.keycode = key
			InputMap.action_add_event(action, e)
