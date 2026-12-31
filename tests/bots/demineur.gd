extends BotBase
## Raisonne comme un joueur : seulement avec les cases ouvertes et ses propres drapeaux.

func _at(i: int) -> Vector2:
	return Vector2(g.OX + (i % g.COLS + 0.5) * g.CELL, g.OY + (i / g.COLS + 0.5) * g.CELL)

func tick(f: int) -> void:
	if f % 10 != 0:
		return
	if not g.started:
		click(_at(5 * g.COLS + 7))
		return
	var known: Array = []
	for i in g.opened.size():
		known.append(g.number[i] if g.opened[i] else (g.MINE if g.flags[i] else g.UNKNOWN))
	var d: Dictionary = g.deduce(known)
	var todo: Array = d.safe if not d.safe.is_empty() else d.mines
	if todo.is_empty():
		return
	if g.flag_mode != d.safe.is_empty():
		tap("accept")
	else:
		click(_at(todo[0]))
