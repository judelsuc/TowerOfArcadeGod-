extends "res://tests/bots/side_bot.gd"
## Fuit le rocher, saute les pics, dynamite les gravats, tire sur les indigènes, descend les échelles.

func hit(s: Dictionary, t: float) -> bool:
	var me: Rect2 = g.box(s.pos)
	for b: Rect2 in g.beds:
		if me.grow(-2).intersects(b.grow(-4)):
			return true
	if g.ball.on and me.intersects(Rect2(g.ball.pos + Vector2(g.ball.v * t - 26, -26), Vector2(60, 60))):
		return true
	if g.invuln > t:
		return false
	for p in g.pops:
		if me.grow(2).intersects(p.rect):
			if g.pop_out(p, t) or p.t <= 0.0 and s.ground:
				return true
	for a in g.darts:
		if me.grow(4).has_point(a.pos + Vector2(a.v * t, 0)):
			return true
	for n in g.natives:
		if not n.dead and me.grow(4).intersects(g.box(n.pos + Vector2(n.v * t, 0), 10, 42)):
			return true
	for b in g.bombs:
		if absf(b.t - t) < 0.1 and s.pos.distance_to(b.pos) < g.BLAST + 8:
			return true
	return false

func tick(f: int) -> void:
	run_speed = g.RUN
	jump_speed = g.JUMP
	jump_key = "b"
	var p: Vector2 = g.feet
	var st := clampi(roundi((p.y - g.TOP) / g.STOREY), 0, g.STOREYS - 1)
	if g.climbing or (st < g.STOREYS - 1 and absf(p.x - g.ladders[st].x) < 11 and g.on_ground):
		axis_x(0)
		hold("down")
		return
	hold("down", false)
	goal.x = g.ladders[st].x if st < g.STOREYS - 1 else g.chest.x
	var d := signf(goal.x - p.x)
	if not g.bombs.is_empty():
		goal.x = g.bombs[0].pos.x - d * 130.0
	play_side(f)
	for r: Rect2 in g.rubble:
		var dx := (r.get_center().x - p.x) * d
		if absf(r.end.y - p.y) < 40 and dx > 0 and dx < 40 and g.bombs.is_empty() and g.dynamite > 0:
			tap("c")
	for n in g.natives:
		var dx: float = (n.pos.x - p.x) * g.face
		if not n.dead and absf(n.pos.y - p.y) < 12 and dx > 0 and dx < 260 and g.shot_cd <= 0.0 and g.ammo > 0:
			tap("accept")
