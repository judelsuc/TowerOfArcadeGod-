extends BotBase
## Va à l'immeuble debout le plus proche, grimpe et cogne la fenêtre intacte la plus proche.

func tick(f: int) -> void:
	var best := INF
	var goal := Vector2.ZERO
	for b in g.buildings:
		if b.state != "up":
			continue
		for k in b.cells.size():
			if b.cells[k].ok:
				var c: Vector2 = g.cell_rect(b, k).get_center()
				var d: float = absf(c.x - g.feet.x) * 1.5 + absf(c.y + 30.0 - g.feet.y)
				if d < best:
					best = d
					goal = c
	if best == INF:
		axis_x(0)
		axis_y(0)
		return
	var chest: Vector2 = g.feet - Vector2(0, 50)
	var d := goal - chest
	if absf(d.x) < 60.0 and absf(d.y) < 34.0:
		axis_x(0)
		axis_y(0)
		if d.x * g.facing < -12.0:
			axis_x(d.x)
		elif f % 4 == 0:
			tap("accept")
		return
	axis_x(d.x if absf(d.x) > 14.0 else 0.0)
	if absf(d.x) < 40.0 or g.on >= 0:
		axis_y(d.y if absf(d.y) > 14.0 else 0.0)
	else:
		axis_y(0)
	if f % 240 == 60:
		tap("b")
