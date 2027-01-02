extends "res://tests/grid_bot.gd"
## Rejoue la solution du générateur : preuve que le niveau est soluble avec les vraies touches.

var n := 0
var tested_undo := false
var expect := -1

func tick(f: int) -> void:
	if f % 8 != 0 or g.solution.is_empty():
		return
	if not tested_undo and not g.history.is_empty():
		tested_undo = true
		tap("accept")
		return
	if expect >= 0 and g.history.size() > expect:
		n += 1
	expect = -1
	if n >= g.solution.size():
		return
	var stand: Vector2i = g.solution[n][0]
	var d: Vector2i = g.solution[n][1]
	if g.player_cell == stand:
		# Le chat dort sur la caisse : attendre qu'il s'en aille.
		if g.cat != stand + d and g.cat != stand - d and g.cat != stand + d * 2:
			expect = g.history.size()
			tap(NAMES[d])
		return
	var prev := {g.player_cell: null}
	var todo: Array = [g.player_cell]
	while todo and not prev.has(stand):
		var c: Vector2i = todo.pop_front()
		for k: Vector2i in DIRS:
			if not prev.has(c + k) and g.walks(c, k, g.boxes, g.pits):
				prev[c + k] = c
				todo.append(c + k)
	var at := stand
	while prev[at] != g.player_cell:
		at = prev[at]
	tap(NAMES[at - g.player_cell])
