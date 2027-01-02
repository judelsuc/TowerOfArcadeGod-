extends BotBase
## Raisonne comme un joueur : seulement avec les cases ouvertes et ses propres drapeaux.

func tick(f: int) -> void:
	if f % 10 != 0:
		return
	if not g.started:
		click(g.center(5 * g.cols + 6))
		return
	var d: Dictionary = g.deduce(g.seen())
	# Un chemin : creuser d'abord vers les bords. Des drapeaux : marquer d'abord.
	var flag: bool = d.safe.is_empty() or (g.rules.goal == "flags" and not d.mines.is_empty())
	var todo: Array = d.mines if flag else d.safe
	if todo.is_empty():
		return
	if g.flag_mode != flag:
		tap("accept")
	else:
		click(g.center(todo[0]))
