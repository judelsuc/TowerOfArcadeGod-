extends BotBase
## Suit la piste, évite mines et huile, ramasse les caisses, tire sur la voiture de devant.
## Quand il faut tout détruire, il se laisse doubler pour garder ses cibles devant lui.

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
	var gap := INF
	if g.rules.race == "wreck":
		for c in g.cars:
			if not c.me and c.alive:
				gap = minf(gap, absf(g.progress(c) - g.progress(p)))
	for s in g.spots:
		var ahead := posmod(s.i - p.i, g.N)
		if ahead < 18 and g.rules.track == "pads":
			# en chasse, le tremplin ne sert qu'à revenir de loin
			lane = s.off if gap > 30.0 else (70.0 if s.off < 0.0 else -70.0 if s.off > 0.0 else 62.0)
		elif ahead < 18:
			lane = s.off + (58.0 if s.off <= 0.0 else -58.0)
	var prey: Dictionary = {}
	for c in g.cars:
		if not c.me and c.alive and (prey.is_empty() or g.progress(c) > g.progress(prey)):
			prey = c
	var hunt: bool = (g.rules.race == "wreck" or g.rules.arms == "ram") and not prey.is_empty()
	var wait: bool = g.rules.race == "wreck" and hunt and g.progress(p) > g.progress(prey) - 2.0
	if hunt and g.rules.arms == "ram":
		for c in g.cars:
			var d: Vector2 = c.p - p.p
			if not c.me and c.alive and d.length() < 260.0 and d.dot(g._dir(p.i)) > 0.0:
				lane = clampf((c.p - g.line[c.i]).dot(g.norm[c.i]), -75.0, 75.0)
	var aside: bool = wait and g.rules.arms == "ram"
	if aside:
		# s'écarter et freiner pour le laisser passer
		lane = -62.0 if (prey.p - g.line[prey.i]).dot(g.norm[prey.i]) > 0.0 else 62.0
	for m in g.mines:
		var d: Vector2 = m.p - p.p
		if d.length() < 240.0 and d.dot(g._dir(p.i)) > 0.0:
			lane = -50.0 if (m.p - g.line[p.i]).dot(g.norm[p.i]) > 0.0 else 50.0
	var i: int = (p.i + 8) % g.N
	var diff := wrapf((g.line[i] + g.norm[i] * lane - p.p).angle() - p.a, -PI, PI)
	axis_x(signf(diff) if absf(diff) > 0.06 else 0.0)
	hold("up", (absf(diff) < 0.9 or p.v < 120.0) and not (wait and p.v > minf(210.0, prey.v - 50.0)))
	hold("down", (absf(diff) > 1.1 and p.v > 200.0) or (aside and p.v > 150.0))
	hold("c", p.fuel > 0.3 and not wait and absf(diff) < 0.12 and g.vlim[p.i] > 0.95)
	for c in g.cars:
		if c.me or not c.alive:
			continue
		var d: Vector2 = c.p - p.p
		var a := absf(wrapf(d.angle() - p.a, -PI, PI))
		var far := 320.0 if g.rules.race != "wreck" else 520.0
		if d.length() < far and a < 0.12 and p.miss > 0 and g.missiles.is_empty():
			tap("accept")
		elif d.length() < 200.0 and a > 2.7 and p.mines > 0:
			tap("b")
