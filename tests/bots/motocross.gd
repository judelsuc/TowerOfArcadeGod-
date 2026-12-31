extends BotBase
## Accélère, garde le turbo froid, se remet dans l'axe du sol avant de retomber.

func tick(_f: int) -> void:
	var b: Dictionary = g.me
	if not b.air:
		hold("left", false)
		hold("right", true)
		var ahead := false
		for m in g.mud:
			ahead = ahead or (b.x > m.x - 150.0 and b.x < m.y)
		hold("accept", g.hot <= 0.0 and not ahead and g.heat < (0.8 if used.has("accept") and _down.get(KEY_SPACE, false) else 0.35))
		return
	hold("accept", false)
	# point de chute prévu
	var p := Vector2(b.x, b.y)
	var v := Vector2(b.vx, b.vy)
	for i in 120:
		v.y += g.G / 60.0
		p += v / 60.0
		if p.y >= g.gy(p.x):
			break
	var diff: float = wrapf(atan(g.slope(p.x)) - b.a - b.w * 0.1, -PI, PI)
	axis_x(signf(diff) if absf(diff) > 0.12 else 0.0)
