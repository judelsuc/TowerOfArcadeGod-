extends BotBase
## Lance des boules de loin, saute celles du rival, pare et punit au corps à corps.

func tick(f: int) -> void:
	var p = g.player
	var e = g.enemy
	if g.pause_t > 0.0:
		return
	var d: float = e.feet.x - p.feet.x
	var dir := signf(d)
	for b in g.balls:
		if b.from == e and absf(b.pos.x - p.feet.x) < 130.0 and (p.feet.x - b.pos.x) * b.dir > 0.0:
			axis_x(dir)
			tap("jump")
			return
	if e.move in ["punch", "kick"] and e.move_t < e.MOVES[e.move].hit and e.move_t > 0.04 and absf(d) < 130.0:
		axis_x(-dir)
		return
	if absf(d) > 300.0 and g.ball_cd[0] <= 0.0 and f % 400 < 200:
		axis_x(0)
		if f % 8 == 0:
			tap("b")
		return
	if absf(d) > 100.0:
		axis_x(dir)
		if absf(d) < 240.0 and f % 180 < 60:
			tap("jump")
		return
	axis_x(0)
	if p.is_free() and f % 6 == 0:
		tap("accept" if absf(d) < 80.0 else "c")
