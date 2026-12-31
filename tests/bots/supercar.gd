extends BotBase
## Suit la piste, évite les mines, ramasse les caisses, tire sur la voiture de devant.

func tick(_f: int) -> void:
	var p: Dictionary = g.player
	var lane := 0.0
	for b in g.boxes:
		var ahead := posmod(b.i - p.i, g.N)
		if b.t <= 0.0 and ahead > 3 and ahead < 24:
			lane = b.off
	for c in g.cars:
		var d: Vector2 = c.p - p.p
		if not c.me and c.alive and d.length() < 130.0 and d.dot(g._dir(p.i)) > 20.0 and c.v < p.v + 40.0:
			lane = -52.0 if d.dot(g.norm[p.i]) + (p.p - g.line[p.i]).dot(g.norm[p.i]) > 0.0 else 52.0
	for m in g.mines:
		var d: Vector2 = m.p - p.p
		if d.length() < 240.0 and d.dot(g._dir(p.i)) > 0.0:
			lane = -50.0 if (m.p - g.line[p.i]).dot(g.norm[p.i]) > 0.0 else 50.0
	var i: int = (p.i + 8) % g.N
	var diff := wrapf((g.line[i] + g.norm[i] * lane - p.p).angle() - p.a, -PI, PI)
	axis_x(signf(diff) if absf(diff) > 0.06 else 0.0)
	hold("up", absf(diff) < 0.9 or p.v < 120.0)
	hold("down", absf(diff) > 1.1 and p.v > 200.0)
	hold("c", p.fuel > 0.3 and absf(diff) < 0.12 and g.vlim[p.i] > 0.95)
	for c in g.cars:
		if c.me or not c.alive:
			continue
		var d: Vector2 = c.p - p.p
		var a := absf(wrapf(d.angle() - p.a, -PI, PI))
		if d.length() < 320.0 and a < 0.12 and p.miss > 0 and g.missiles.is_empty():
			tap("accept")
		elif d.length() < 200.0 and a > 2.7 and p.mines > 0:
			tap("b")
