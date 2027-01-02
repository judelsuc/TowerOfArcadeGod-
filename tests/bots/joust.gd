extends BotBase
## Prend de la hauteur, fond sur le cavalier le plus proche, ramasse les œufs quand la voie est libre.

func _dx(a: float, b: float) -> float:
	return fposmod(b - a + 500.0, 1000.0) - 500.0

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	var near = null
	for e in g.foes:
		if near == null or Vector2(_dx(p.x, e.pos.x), e.pos.y - p.y).length() < Vector2(_dx(p.x, near.pos.x), near.pos.y - p.y).length():
			near = e
	var egg = null
	for o in g.eggs:
		if egg == null or absf(_dx(p.x, o.pos.x)) < absf(_dx(p.x, egg.pos.x)):
			egg = o
	var want := Vector2(480, 330)
	var d := 999.0
	if near != null:
		d = absf(_dx(p.x, near.pos.x))
		want = near.pos + Vector2(near.vel.x * 0.25, -34 + minf(near.vel.y * 0.15, 0.0))
	if egg != null and g.rules.eggs != "bombs" and (near == null or d > 120 or p.y < near.pos.y - 25 and d > 70):
		want = egg.pos + Vector2(0, -6)
		if p.y < egg.pos.y - 40 and absf(_dx(p.x, want.x)) > 60:
			want.y = egg.pos.y - 40
	if g.rules.foes == "backs" and near != null and want.y != 330.0 and egg == null or g.rules.foes == "backs" and near != null and d < 200.0:
		# Passer derrière lui, à sa hauteur, puis le rattraper.
		var way := signf(near.vel.x) if near.vel.x != 0.0 else 1.0
		var back: bool = _dx(p.x, near.pos.x) * way > 0.0
		want = near.pos + Vector2(way * 20.0, -6) if back else near.pos + Vector2(-way * 90.0, -95)
	if g.rules.eggs == "nest" and g.carried and (d > 150.0 or near == null) and (egg == null or g.carried.size() >= 2):
		want = g.nest + Vector2(0, -4)
	if g.rules.eggs == "bombs":
		for o in g.eggs:
			if o.pos.distance_to(p) < g.BOOM + 50.0 and o.t > 0.4:
				want = p + Vector2(-_dx(p.x, o.pos.x) * 4.0, -60)
	if g.beast.on and absf(p.y - 30.0 - g.beast.y) < 90.0:
		want.y = g.beast.y - 90.0 if g.beast.y > 260.0 else g.beast.y + 150.0
	var dx := _dx(p.x, want.x)
	# Trop bas et tout près : s'écarter en montant.
	if near != null and d < 95 and p.y > near.pos.y - 10 and not g.galloping() and g.rules.foes != "backs":
		dx = -_dx(p.x, near.pos.x)
		want.y = near.pos.y - 70
	axis_x(signf(dx) if absf(dx) > 8 else 0.0)
	var floor_y: float = g.lava - 68.0 if p.x < 215 or p.x > 745 or g.lava < 470.0 else 999.0
	hold("down", g.rules.mount == "dive" and near != null and d < 22.0 and near.pos.y > p.y + 50.0 and near.pos.y < g.lava - 40.0)
	hold("accept", p.y + g.vel.y * 0.16 > minf(maxf(want.y, 92.0), floor_y) and not (g.on_ground and want.y > p.y - 12))
