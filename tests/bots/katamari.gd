extends BotBase
## Roule vers l'objet collable le plus rentable, contourne les trop gros.

var goal: Variant = null
var until := 0
var from := Vector2.INF
var flee := 0
var away := Vector2.RIGHT
var skip: Array = []
var last: Variant = null
var since := 0

func tick(f: int) -> void:
	if g.finished:
		return
	var p: Vector2 = g.p
	# coincé : on part ailleurs un moment et on oublie cette cible
	if f % 80 == 0:
		if from.distance_to(p) < g.r * 1.5 and goal != null:
			skip.append(goal)
			away = (p - goal.p).normalized().rotated(sin(f) * 0.9)
			flee = f + 45
			goal = null
		from = p
	if f < flee:
		axis_x(signf(away.x) if absf(away.x) > 0.38 else 0.0)
		axis_y(signf(away.y) if absf(away.y) > 0.38 else 0.0)
		return
	if goal == null or not goal in g.items or f > until:
		var best := -1.0
		for o in g.items:
			if o.s > g.r * 0.9 or (o.s < g.r * 0.2 and o.k != "crown.svg") or (o in skip and not (o.k == "crown.svg" and g.r > o.s * 2.0)):
				continue
			var d: float = o.p.distance_to(p) - g.r
			var s: float = pow(o.s, 2.2) / (maxf(d, 0.0) + g.r * 1.5)
			if g.rules.goal == "crowns" and o.k == "crown.svg" and o.s < g.r * 0.9:
				s = 1e7 / (d + g.r * 4.0)
			elif g.rules.goal == "hunt" and o.w and o.s < g.r * 0.9:
				s *= 6.0 if o.s < g.r * 0.75 else 3.0
			if g.rival and g.rival.r > g.r and o.p.distance_to(g.rival.p) < g.rival.r * 2.0 + g.r:
				s *= 0.1
			if s > best:
				best = s
				goal = o
		until = f + 180
		# une proie qui échappe trop longtemps : on va grossir ailleurs
		if goal != last:
			last = goal
			since = f
		elif f - since > 420 and goal != null:
			skip.append(goal)
			goal = null
			until = f
		if skip.size() > 4:
			skip.pop_front()
	if goal == null:
		return
	var dir: Vector2 = (goal.p - p).normalized()
	if g.rules.ball == "slick" or g.rules.ground == "wind":
		dir = ((goal.p - p).normalized() * 1.4 - g.v * g._zoom_for(g.r) / 290.0 * 0.7).normalized()
	var big: Array = g.items.filter(func(o): return o.s > g.r * 0.92)
	for h in g.holes:
		if h.r > g.r:
			big.append({"p": h.p, "s": h.r})
	if g.rival and g.rival.r > g.r * 1.02:
		big.append({"p": g.rival.p, "s": g.rival.r * 1.3})
	for o in big:
		var d: Vector2 = o.p - p
		var gap: float = d.length() - g.r - o.s
		if gap < g.r * 1.6 and d.dot(dir) > 0.0 and absf(d.cross(dir)) < g.r + o.s * 0.8:
			var t := d.orthogonal().normalized()
			if t.dot(dir) < 0.0:
				t = -t
			dir = (t - d.normalized() * (0.5 if gap < g.r * 0.4 else 0.0)).normalized()
	axis_x(signf(dir.x) if absf(dir.x) > 0.38 else 0.0)
	axis_y(signf(dir.y) if absf(dir.y) > 0.38 else 0.0)
	if f % 170 == 100 and goal.p.distance_to(p) > g.r * 6.0:
		tap("accept")
