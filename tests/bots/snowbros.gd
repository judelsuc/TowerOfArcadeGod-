extends "res://tests/bots/nav_bot.gd"
## Enneige le monstre le plus proche, puis lance la boule ; évite les monstres libres.

## Le plus proche d'abord, les monstres déjà englués ensuite.
func _risk(e: Dictionary, p: Vector2) -> float:
	return absf(e.pos.x - p.x) + (90.0 if e.snow > 0.6 else 0.0)

## Sur le verglas, on roule doucement et on freine en contre-appui.
func axis_x(v: float) -> void:
	if g.rules.place == "ice" and g.on_ground:
		if v == 0.0 and absf(g.vel.x) > 30.0:
			v = -g.vel.x
		elif v * g.vel.x > 0.0 and absf(g.vel.x) > 150.0:
			v = 0.0
		for e in g.foes:
			var gap: float = e.pos.x - g.feet.x
			if e.snow <= 0.0 and absf(e.pos.y - g.feet.y) < 34 and absf(gap) < 75 and gap * g.vel.x > 0.0 and absf(g.vel.x) > 70.0:
				v = -g.vel.x
	super.axis_x(v)

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	hold("accept", false)
	# Le glaçon du siège : sortir du trait rouge.
	if g.rules.goal == "siege" and (g.icicle.still > 2.8 or g.icicle.y >= 0.0) and absf(g.icicle.x - p.x) < 50:
		axis_x(1.0 if p.x > g.icicle.x and p.x < 820 or p.x < 140 else -1.0)
		return
	# Sauter par-dessus les crachats, la boule géante et le roi.
	for s in g.fires:
		if absf(s.pos.y - p.y + 26) < 34 and absf(s.pos.x - p.x) < 95 and (p.x - s.pos.x) * s.vel.x > 0 and g.on_ground:
			tap("jump", 20)
	for b in g.balls:
		if b.roll and g.rules.ball == "giant" and b.t > 0.5 and absf(b.pos.y - p.y) < 30 and absf(b.pos.x - p.x) < 130 and (p.x - b.pos.x) * b.vel.x > 0 and g.on_ground:
			tap("jump", 24)
	if g.king and g.king.hit <= 0.0 and g.king.stun <= 0.0 and absf(g.king.pos.y - p.y) < 75 and absf(g.king.pos.x - p.x) < 185 and absf(g.king.pos.x - p.x) > 60 and g.near_ball() == null:
		# L'engourdir de loin plutôt que fuir dans un coin.
		var side := signf(g.king.pos.x - p.x)
		axis_x(side if side != g.face else 0.0)
		hold("accept", side == g.face)
		return
	if g.king and g.king.hit <= 0.0 and g.king.stun <= 0.0 and absf(g.king.pos.y - p.y) < 100 and absf(g.king.pos.x - p.x) < 130 and g.near_ball() == null:
		axis_x(signf(p.x - g.king.pos.x) if p.x > 130 and p.x < 830 else signf(480.0 - p.x))
		if p.x < 130 or p.x > 830:
			tap("jump", 24)
		return
	var ball = g.near_ball()
	if ball != null and (not g.king or (g.king.pos.x - p.x) * g.face > 0.0 or ball.t > 5.0):
		axis_x(0)
		tap("accept")
		return
	# Abeille au-dessus : sauter et tirer à sa hauteur.
	for e in g.foes:
		if e.fly and e.snow <= 0.0:
			var d: Vector2 = e.pos - p
			if absf(d.x) < 150 and absf(d.x) > 30 and d.y < 10 and d.y > -125:
				axis_x(signf(d.x) if signf(d.x) != g.face else 0.0)
				if g.on_ground and d.y < -34:
					tap("jump", 20)
				hold("accept", absf(d.y) < 46 and signf(d.x) == g.face)
				return
	# Un monstre arrive dans le dos : sauter par-dessus.
	for e in g.foes:
		var d: Vector2 = e.pos - p
		if e.snow <= 0.0 and not e.fly and e.wait <= 0.0 and absf(d.y) < 30 and absf(d.x) < 62 and signf(d.x) != g.face and d.x * e.dir < 0.0 and g.on_ground and clear_up():
			axis_x(signf(d.x))
			tap("jump", 20)
			return
	var aim = null
	for e in g.foes:
		var d: Vector2 = e.pos - p
		if absf(d.y) < 30 and absf(d.x) < 150 and (aim == null or _risk(e, p) < _risk(aim, p)):
			aim = e
	if aim != null:
		var d: Vector2 = aim.pos - p
		if signf(d.x) != g.face:
			axis_x(signf(d.x))
			return
		axis_x(-signf(d.x) if absf(d.x) < 24 and aim.snow < 1.0 else 0.0)
		hold("accept")
		return
	var goal := Vector2.INF
	for b in g.balls:
		if not b.roll and b.pos.distance_to(p) < goal.distance_to(p):
			goal = b.pos
	if goal == Vector2.INF:
		for e in g.foes:
			if e.pos.distance_to(p) < goal.distance_to(p):
				goal = e.pos
	if goal == Vector2.INF:
		if not g.fruits.is_empty():
			go_to(g.fruits[0].pos)
		else:
			axis_x(0)
		return
	go_to(goal + Vector2(0, -4))

## Tomber d'un bord n'atteint que le premier étage en dessous.
func _link(a: Rect2, b: Rect2, x: float) -> Variant:
	var l: Variant = super._link(a, b, x)
	if l == null or l[0]:
		return l
	var fl := _floors()
	for e: float in [a.position.x - 14, a.end.x + 14]:
		if e > 84 and e < 876 and fl[_under(fl, Vector2(e, a.position.y + 20))] == b:
			return [false, e]
	return null
