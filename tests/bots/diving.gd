extends BotBase
## Descend par le couloir central, ramasse, remonte quand le sac est plein ou que l'air baisse.

func tick(f: int) -> void:
	var goal := Vector2(480, g.SEA + 30)
	var depth: float = g.pos.y - g.SEA
	var need: float = depth / 180.0 * 100.0 / g.BREATH + 32.0
	var full: bool = g.bag.size() >= g.BAG or g.brought + g.bag.size() >= g.goal
	if g.at_boat() and g.air < 95.0:
		pass
	elif not full and g.air > need:
		var best := INF
		for t in g.loot:
			var d: float = g.pos.distance_to(t.p)
			if d < best:
				best = d
				goal = t.p + Vector2(0, -14)
	var to: Vector2 = goal - g.pos
	# passer par le couloir quand il faut changer d'étage
	if absf(to.y) > 50.0 and (g.pos.x < 290.0 or g.pos.x > 670.0):
		to = Vector2(480 - g.pos.x, 0)
	elif absf(to.y) > 50.0:
		to = Vector2(0, to.y)
	axis_x(0.0 if absf(to.x) < 12.0 else signf(to.x))
	axis_y(0.0 if absf(to.y) < 12.0 else signf(to.y))
	if f % 6 == 0:
		for s in g.sharks + g.jellies:
			var d: Vector2 = s.p - g.pos
			if d.length() < 280.0 and absf(d.angle_to(g.aim)) < 0.22:
				tap("accept")
