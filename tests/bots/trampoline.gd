extends BotBase
## Va vers le ballon le plus proche en montant, revient au centre en tombant, salto si le temps suffit.

func tick(_f: int) -> void:
	if g.crash_t > 0.0:
		axis_x(0)
		hold("accept", false)
		return
	# temps restant avant la toile
	var h: float = g.BED_Y - g.pos.y
	var t: float = (g.vel.y * -1.0 + sqrt(maxf(0.0, g.vel.y * g.vel.y + 2.0 * g.G * h))) / g.G
	var goal := 480.0
	if t > 0.75:
		var best := INF
		for q in g.toys:
			var d: float = absf(q.p.x - g.pos.x) + absf(q.p.y - g.body().y) * 0.3 - (80.0 if q.star else 0.0)
			if d < best:
				best = d
				goal = q.p.x
	axis_x(0.0 if absf(goal - g.pos.x) < 14.0 else signf(goal - g.pos.x))
	var rest := fposmod(-g.angle * signf(g.omega if g.omega != 0.0 else float(g.man.facing)), TAU)
	var spinning: bool = absf(g.omega) > 1.0
	if spinning:
		hold("accept", rest > 1.0 and rest < TAU - 0.5 or t > 1.2)
	else:
		hold("accept", t > 1.0 and g.bounce > 700.0)
