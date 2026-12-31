extends "res://tests/bots/side_bot.gd"
## Court, grimpe, glisse sous les barrières et tranche tout ce qui passe à portée.

func extra(s: Dictionary, r: Dictionary) -> void:
	if r.wall != 0 and not r.ground and g.climbable(s.pos, r.wall):
		s.vel.y = minf(s.vel.y, -g.CLIMB)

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
		if not e.dead and t < 0.15 and me.intersects(g.box(e.pos, 9, 50)):
			return true
	var b: Dictionary = g.boss
	if b.on:
		var p: Vector2 = b.pos + Vector2(b.vel.x * t, 0)
		if b.state == "leap":
			p.y = minf(p.y + b.vel.y * t + 750.0 * t * t, g.walls[-1].position.y)
		return me.intersects(g.box(p, 24, 92))
	return false

func tick(f: int) -> void:
	run_speed = g.RUN
	jump_speed = g.JUMP
	goal.x = g.world_len - 60.0
	if g.boss.on:
		goal.x = g.boss.pos.x - signf(g.boss.pos.x - g.feet.x) * 75.0
	play_side(f)
	var reach: Rect2 = g.slash_box()
	if g.slash_cd <= 0.0:
		for e in g.guards:
			if not e.dead and reach.intersects(g.box(e.pos, 12, 54)):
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
