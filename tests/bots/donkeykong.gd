extends BotBase
## Va d'échelle en échelle, saute les tonneaux au bon moment, attend si un tonneau tombe sur l'échelle.

func _danger(r: Rect2) -> bool:
	for b in g.barrels:
		if r.has_point(b.pos):
			return true
	return false

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	axis_y(0)
	if g.ladder != null:
		axis_x(0)
		# Un tonneau en haut : redescendre un peu ou attendre.
		var top: float = g.fy(g.ladder.f + 1, p.x)
		var wait := false
		for b in g.barrels:
			if b.f == g.ladder.f + 1 and not b.fall and p.y - top < 62:
				var d: float = 1.0 if b.f % 2 == 0 else -1.0
				var dist: float = (p.x - b.pos.x) * d
				if dist > -16 and dist < 100:
					wait = true
		axis_y(0 if wait and p.y - top > 22 else -1)
		if wait and p.y - top > 22 and p.y - top < 38:
			axis_y(1)
		return
	if g.level == 5:
		axis_x(signf(g.lady.x - p.x))
		return
	var best = null
	for l in g.ladders:
		if l.f == g.level and not l.broken and (best == null or absf(l.x - p.x) < absf(best.x - p.x)):
			best = l
	var dir := signf(best.x - p.x)
	if not g.on_ground:
		axis_x(signf(g.vel.x) if absf(g.vel.x) > 20 else 0.0)
		return
	if g.hammer > 0.0:
		axis_x(dir if absf(best.x - p.x) > 8 else 0.0)
		return
	for b in g.barrels:
		if b.fall and b.to == g.level and absf(b.pos.x - p.x) < 40:
			axis_x(-signf(b.pos.x - p.x) if b.pos.x != p.x else 1.0)
			return
		if b.f != g.level or b.fall:
			continue
		var v: float = 140.0 * (1.0 if b.f % 2 == 0 and b.f > 0 else -1.0)
		var dx: float = b.pos.x - p.x
		var close: float = -(v - g.vel.x) * signf(dx)
		if close <= 0:
			continue
		# Le milieu du saut doit tomber sur le tonneau.
		var t := absf(dx) / close
		if t < 0.3:
			tap("b", 3)
			return
	if absf(best.x - p.x) < 9:
		axis_x(0)
		var bar := Rect2(p.x - 16, g.fy(g.level + 1, p.x) - 40, 32, 90)
		if not _danger(bar):
			axis_y(-1)
	else:
		axis_x(dir)

func _near() -> Array:
	var r := []
	for b in g.barrels:
		if b.pos.distance_to(g.feet) < 150:
			r.append([b.pos.round(), b.f, b.fall])
	return r
