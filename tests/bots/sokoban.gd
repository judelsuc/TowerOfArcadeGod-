extends "res://tests/grid_bot.gd"
## Rejoue la solution du générateur : preuve que le niveau est soluble avec les vraies touches.

var n := 0
var tested_undo := false

func tick(f: int) -> void:
	if f % 8 != 0:
		return
	if not tested_undo and not g.history.is_empty():
		tested_undo = true
		tap("accept")
		return
	var p: Array = g.solution[n]
	if not g.boxes.has(p[0]):
		n += 1
		p = g.solution[n]
	var stand: Vector2i = p[0] - p[1]
	if g.player_cell == stand:
		tap(NAMES[p[1]])
		return
	var way := path(g.player_cell, func(c): return c == stand, func(c, _n): return not g._is_wall(c) and not g.boxes.has(c))
	tap(NAMES[way[0] - g.player_cell])
