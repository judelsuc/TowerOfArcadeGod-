extends BotBase
## Va au-dessus d'un bon poisson, plonge à sa hauteur, ferre, puis gère la tension. Au harpon, il vise en avance.

var reel := false

func _value(f: Dictionary) -> float:
	if f.shy > 1.0:
		return -400.0
	match g.rules.goal:
		"order":
			return 200.0 if g.order.get(f.kind, 0) > 0 else -300.0
		"old":
			if g.bait != "" or g.rules.gear in ["harpoon", "net"]:
				return 900.0 if f.kind == "old" else -900.0
			return 100.0 - g.KINDS[f.kind][0] * 10.0 if f.kind != "old" else -900.0
	return g.KINDS[f.kind][0] * 30.0

func _stings(x: float, half: float) -> bool:
	return g.jellies.any(func(j): return absf(j.x - x) < 34.0 + half)

func tick(_f: int) -> void:
	match g.state:
		"boat", "lure":
			_seek()
		"bite":
			axis_x(0)
			if g.bite_t < 0.75:
				tap("accept")
			else:
				hold("accept", false)
		"fight":
			var wild: bool = g.rage > 0.0
			if g.rules.gear == "lean":
				axis_x(-g.hooked.dir if wild else 0.0)
			if g.tension > (60.0 if not wild or g.rules.gear == "lean" else 35.0):
				reel = false
			elif g.tension < 28.0:
				reel = true
			hold("accept", reel)
		_:
			hold("accept", false)

func _seek() -> void:
	var gear: String = g.rules.gear
	var tip: float = g.rod_tip().x
	var best := -INF
	var goal: Dictionary = {}
	for f in g.fish:
		if g.haul.has(f):
			continue
		var v: float = _value(f) - absf(f.p.x - tip) * 0.7
		if gear == "net":
			for o in g.fish:
				if o != f and absf(o.p.x - f.p.x) < 70.0 and _value(o) > 0.0:
					v += _value(o) * 0.6
		if f.p.x < 110.0 or _stings(f.p.x, 0.0):
			v -= 250.0
		if v > best:
			best = v
			goal = f
	var ahead: float = goal.p.x + goal.dir * g.KINDS[goal.kind][2] * ((goal.p.y - g.SEA) / 560.0 if gear == "harpoon" else 0.6)
	var dx: float = ahead - g.drift(goal.p.y) - tip
	var tight := 9.0 if gear == "harpoon" else 20.0
	if g.state == "boat":
		axis_x(0.0 if absf(dx) < tight else signf(dx))
		hold("accept", false)
		var safe: bool = g.shark.is_empty() or g.shark.full > 2.0 or g.shark.p.distance_to(goal.p) > (160.0 if gear == "harpoon" else 330.0)
		if absf(dx) < (14.0 if gear == "harpoon" else 60.0) and best > -250.0 and safe and not _stings(tip + g.drift(goal.p.y), g.NET_HALF * 0.6 if gear == "net" else 0.0):
			tap("accept")
		return
	if gear == "harpoon":
		axis_x(0)
		return
	if gear == "net":
		for j in g.jellies:
			var gap: float = g.lure.x - j.x
			if absf(gap) < 100.0 and absf(j.y - g.lure.y) < 80.0:
				# on s'écarte, et on remonte si elle est plus basse
				axis_x(signf(gap))
				hold("accept", j.y > g.lure.y)
				return
		axis_x(0.0 if absf(dx) < tight or not g.haul.is_empty() else signf(dx))
		hold("accept", not g.haul.is_empty() or g.lure.y > minf(goal.p.y + 24.0, g.BED - 9.0) or (absf(goal.p.x - g.lure.x) < 48.0 and g.lure.y > goal.p.y - 20.0))
		return
	# remonter ou s'écarter plutôt que toucher une méduse
	if g.jellies.any(func(j): return absf(j.x - g.lure.x) < 50.0 and absf(j.y - g.lure.y) < 75.0):
		var j: Dictionary = g.jellies.filter(func(q): return absf(q.x - g.lure.x) < 50.0 and absf(q.y - g.lure.y) < 75.0)[0]
		axis_x(signf(g.lure.x - j.x))
		hold("accept", j.y > g.lure.y)
		return
	axis_x(0.0 if absf(dx) < tight else signf(dx))
	hold("accept", g.lure.y > goal.p.y + 6.0)
