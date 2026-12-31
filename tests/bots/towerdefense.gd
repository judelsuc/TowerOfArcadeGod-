extends BotBase
## Pose des canons où ils couvrent le plus de chemin, puis fusées et glace ; améliore ensuite.

const PLAN := [0, 0, 0, 1, 2, 0, 1, 1, 0]

func _best_cell(r: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_n := -1
	for y in g.ROWS:
		for x in g.COLS:
			var c := Vector2i(x, y)
			if not g.can_build(c):
				continue
			var n := 0
			for k in g.road:
				if g.cell_center(k).distance_to(g.cell_center(c)) < r:
					n += 1
			if n > best_n:
				best_n = n
				best = c
	return best

func tick(f: int) -> void:
	if f == 200:
		tap("accept")
	if f % 24 != 0:
		return
	if g.towers.size() < PLAN.size():
		var type: int = PLAN[g.towers.size()]
		if g.money < g.TOWERS[type].cost:
			return
		if g.tool != type or g.chosen >= 0:
			click(g.tool_rect(type).get_center())
		else:
			click(g.cell_center(_best_cell(g.TOWERS[type].range)))
		return
	for i in g.towers.size():
		var t: Dictionary = g.towers[i]
		if t.level < g.MAX_LEVEL and g.money >= g.upgrade_cost(t):
			click(g.cell_center(t.cell) if g.chosen != i else g.upgrade_rect().get_center())
			return
