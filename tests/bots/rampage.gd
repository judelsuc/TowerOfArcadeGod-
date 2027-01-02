extends BotBase
## Va à l'immeuble debout le plus proche (ou au drapeau), grimpe et cogne la fenêtre intacte la plus proche.
## Attend que les fenêtres électriques s'éteignent, croque les passants, casse les chars, fuit les bombes.

func tick(f: int) -> void:
	var best := INF
	var goal := Vector2.ZERO
	var hungry: bool = g.rules.aim == "feast" or g.hp < (70.0 if g.rules.town == "hunger" else 45.0)
	for b in g.buildings:
		if b.state != "up" or not g.allowed(b):
			continue
		for k in b.cells.size():
			if b.cells[k].ok:
				var c: Vector2 = g.cell_rect(b, k).get_center()
				var d: float = absf(c.x - g.feet.x) * 1.5 + absf(c.y + 30.0 - g.feet.y)
				if b.cells[k].who == "man" and (hungry or g.rules.town == "hunger"):
					d -= 260.0
				if b.cells[k].get("zap", -1.0) >= 0.0 and not _safe(b.cells[k]):
					d += 90.0
				if d < best:
					best = d
					goal = c
	# passants et chars, quand on est au sol
	if g.on < 0 and g.feet.y >= g.GROUND - 5.0:
		for p in g.people:
			if (hungry or best == INF) and absf(p.x - g.feet.x) < 330.0:
				axis_y(0)
				axis_x(p.x - g.feet.x)
				return
		for t in g.tanks:
			var d: float = t.x - g.feet.x
			if absf(d) < 150.0:
				axis_y(0)
				axis_x(d if absf(d) > 40.0 or d * g.facing < 0.0 else 0.0)
				if absf(d) < 75.0 and f % 4 == 0:
					tap("accept")
				return
	for b in g.bombs:
		if b.t < 0.7 and absf(b.x - g.feet.x) < 90.0:
			axis_y(0)
			axis_x(1.0 if g.feet.x > b.x and g.feet.x < 850.0 or g.feet.x < 110.0 else -1.0)
			return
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
		elif f % 4 == 0 and not _danger(chest):
			tap("accept")
		return
	axis_x(d.x if absf(d.x) > 14.0 else 0.0)
	if absf(d.x) < 40.0 or g.on >= 0:
		axis_y(d.y if absf(d.y) > 14.0 else 0.0)
	else:
		axis_y(0)
	if f % 240 == 60:
		tap("b")


func _safe(c: Dictionary) -> bool:
	var k := fposmod(g.clock + c.zap, g.ZAP)
	return k > g.ZAP_ON and k < g.ZAP - 0.1

## Une fenêtre électrique allumée à portée de poing.
func _danger(chest: Vector2) -> bool:
	for b in g.buildings:
		for k in b.cells.size():
			var c: Dictionary = b.cells[k]
			if c.ok and c.get("zap", -1.0) >= 0.0 and not _safe(c):
				var at: Vector2 = g.cell_rect(b, k).get_center()
				if at.distance_to(chest + Vector2(g.facing * 36.0, 0)) < 66.0:
					return g.clock - floorf(g.clock / 7.0) * 7.0 < 6.0
	return false
