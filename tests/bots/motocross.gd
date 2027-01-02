extends BotBase
## Accélère, garde le turbo froid, se remet dans l'axe du sol avant de retomber. Tente un salto quand le saut est assez long.

var flip := false

func tick(_f: int) -> void:
	var b: Dictionary = g.me
	var cool: bool = g.hot <= 0.0 and g.heat < (0.8 if g.turbo else 0.35)
	if not b.air:
		flip = false
		hold("left", false)
		hold("right", true)
		var ahead := false
		for m in g.mud:
			ahead = ahead or (b.x > m.x - 150.0 and b.x < m.y)
		match g.rules.engine:
			"earned":
				hold("accept", g.heat < 1.0 and not ahead and b.vx < 380.0)
			"jammed":
				hold("accept", not cool)
			_:
				hold("accept", cool and not ahead)
		return
	hold("accept", g.rules.engine == "jammed")
	# point de chute prévu
	var p := Vector2(b.x, b.y)
	var v := Vector2(b.vx, b.vy)
	var left := 0.0
	for i in 200:
		left += 1.0 / 60.0
		v.y += g.grav / 60.0
		p += v / 60.0
		if p.y >= g.gy(p.x):
			break
	var diff: float = wrapf(atan(g.slope(p.x)) - b.a - b.w * 0.1, -PI, PI)
	# un tour complet, s'il reste le temps de le finir
	if g.rules.goal == "flips" and not g._goal_met():
		var todo: float = TAU - wrapf(atan(g.slope(p.x)) - b.a, -PI, PI) if not flip else 0.0
		if not flip and absf(b.turn) < 0.5 and left > todo / g.spin + 0.16:
			flip = true
		if flip and absf(b.turn) < 4.4:
			axis_x(-1.0)
			return
	axis_x(signf(diff) if absf(diff) > 0.12 else 0.0)
