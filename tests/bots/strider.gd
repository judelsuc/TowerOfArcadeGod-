extends "res://tests/bots/side_bot.gd"
## Court, grimpe, glisse sous les barrières et tranche tout ce qui passe à portée.

func extra(s: Dictionary, r: Dictionary) -> void:
	if r.wall != 0 and not r.ground and g.climbable(s.pos, r.wall):
		s.vel.y = minf(s.vel.y, -g.CLIMB)
	if g.rules.way == "wind":
		s.pos.x += g.gust * (95.0 if r.ground else 130.0) / 60.0

func value(s: Dictionary) -> float:
	return -absf(goal.x - s.pos.x) - s.pos.y * 0.2

func hit(s: Dictionary, t: float) -> bool:
	if s.pos.y > 590.0:
		return true
	if g.invuln > t:
		return false
	var me: Rect2 = g.box(s.pos).grow(4)
	for b in g.shots:
		if me.has_point(b.pos + b.vel * t):
			return true
	for e in g.guards:
		if e.dead or e.open > t:
			continue
		if g.rules.guards == "rats":
			var q: Vector2 = e.pos + Vector2(e.vel.x * t, minf(0.0, e.vel.y * t + 750.0 * t * t) if not e.get("ground", true) else 0.0)
			if t < 0.5 and me.intersects(g.box(q, 12, 26)):
				return true
		elif t < (0.15 if g.rules.guards == "gun" else 0.3) and me.intersects(g.box(e.pos, 9, 50)):
			return true
	for b in g.beams:
		if me.intersects(g.beam_box(b)) and g.beam_state(b, t) == "on":
			return true
	if g.rules.final == "chase" and s.pos.x < g.fire + 260.0 * t:
		return true
	var b: Dictionary = g.boss
	if b.on:
		var p: Vector2 = b.pos + Vector2(b.vel.x * t, 0)
		if b.state == "leap":
			p.y = minf(p.y + b.vel.y * t + 750.0 * t * t, g.walls[-1].position.y)
		return me.intersects(g.box(p, 24, 92))
	return false

func _floor_below() -> bool:
	for r: Rect2 in g.walls + g.plats:
		if r.position.y >= g.feet.y - 4.0 and g.feet.x + g.vel.x * 0.2 > r.position.x - 8.0 and g.feet.x + g.vel.x * 0.2 < r.end.x + 8.0:
			return true
	return false

func tick(f: int) -> void:
	run_speed = g.RUN
	jump_speed = g.JUMP
	goal.x = g.world_len - 60.0
	hold("c", false)
	if g.boss.on:
		goal.x = g.boss.pos.x - signf(g.boss.pos.x - g.feet.x) * 75.0
	# Un bouclier debout devant : on se lance en glissade dedans, puis on tranche.
	if g.rules.guards == "shields":
		for e in g.guards:
			var d: float = e.pos.x - g.feet.x
			if not e.dead and e.open <= 0.0 and absf(e.pos.y - g.feet.y) < 20.0 and absf(d) < 150.0 and g.on_ground and e.face * d < 0.0:
				axis_x(signf(d))
				if absf(d) < 135.0 and g.face * d > 0.0 and g.slide_cd <= 0.0:
					tap("c")
				return
	play_side(f)
	if g.rules.blade == "double" and not g.on_ground and g.vel.y > 260.0 and g.air_jump and not _down.get(KEYS.jump, false) and not _floor_below():
		tap("jump", 20)
	if g.rules.blade == "dash" and not g.on_ground and g.vel.y > 260.0 and g.air_dash and not _floor_below() and (goal.x - g.feet.x) * g.face > 0.0:
		tap("c")
	var reach: Rect2 = g.slash_box()
	if g.slash_cd <= 0.0:
		for e in g.guards:
			if not e.dead and (reach.intersects(g.box(e.pos, 12, 54)) or g.rules.blade == "wave" and absf(e.pos.y - g.feet.y) < 40.0 and (e.pos.x - g.feet.x) * g.face > 0.0 and absf(e.pos.x - g.feet.x) < 300.0):
				if g.rules.guards != "shields" or e.open > 0.0 or e.face == g.face:
					tap("accept")
		for b in g.shots:
			if reach.has_point(b.pos + b.vel * 0.05):
				tap("accept")
		if g.boss.on and reach.intersects(g.box(g.boss.pos, 26, 90)):
			tap("accept")
	if g.boss.on and absf(g.boss.pos.x - g.feet.x) > 20 and g.slide_t <= 0.0 and (g.boss.pos.x - g.feet.x) * g.face < 0 and absf(goal.x - g.feet.x) < 20:
		axis_x(signf(g.boss.pos.x - g.feet.x))
	for w: Rect2 in g.gates:
		if g.on_ground and w.position.x - g.feet.x > 0 and w.position.x - g.feet.x < 60:
			tap("c")
