extends BotBase
## Spécial de loin, saute les boules, le scooter et les prises, sort de l'ombre des caisses, pare et punit au corps à corps.

func tick(f: int) -> void:
	var p = g.player
	var e = g.enemy
	if g.pause_t > 0.0 or g.finished:
		axis_x(0)
		return
	var d: float = e.feet.x - p.feet.x
	var dir := signf(d)
	var gap := absf(d)
	for b in g.balls:
		if b.from == e and absf(b.pos.x - p.feet.x) < 130.0 and (p.feet.x - b.pos.x) * b.dir > 0.0:
			axis_x(-b.dir)
			if g.rules.street != "moon":
				tap("jump")
			return
	if not g.scooter.is_empty() and g.scooter.wait <= 0.0:
		var gone: float = (p.feet.x - g.scooter.x) * g.scooter.dir
		if gone > 0.0 and gone < 150.0:
			axis_x(0)
			if gone < 135.0:
				tap("jump")
			return
	for c in g.crates:
		if c.t < 0.75 and absf(c.x - p.feet.x) < 62.0:
			axis_x(1.0 if p.feet.x >= c.x and p.feet.x < 860.0 or p.feet.x < 100.0 else -1.0)
			return
	var tired: bool = g.brain.tired()
	var armed: bool = e.move != "" and e.move_t < e.MOVES[e.move].hit + 0.02
	if g.brain.step_name() in ["tell", "grab"] and g.brain.coming() == "grab" and gap < 190.0:
		if g.brain.t < 0.08:
			axis_x(-dir)
			tap("jump")
		return
	if armed and e.move == "grab" and gap < 140.0:
		axis_x(-dir)
		return
	if armed and e.move != "cast" and gap < 150.0:
		axis_x(-dir)
		return
	if g.ball_cd[0] <= 0.0 and p.is_free() and f % 8 == 0:
		if (g.rules.special in ["ball", "boomerang"] and gap > 220.0) or (g.rules.special == "dash" and gap > 120.0 and gap < 230.0) or (g.rules.special == "mine" and gap > 90.0):
			axis_x(0)
			tap("b")
			return
	if gap > 100.0:
		axis_x(dir)
		return
	axis_x(0)
	if p.is_free() and f % 6 == 0:
		tap("accept" if gap < 80.0 else "c")
