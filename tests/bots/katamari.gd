extends BotBase
## Roule vers l'objet collable le plus rentable, contourne les trop gros.

var goal: Variant = null
var until := 0
var from := Vector2.INF
var flee := 0
var away := Vector2.RIGHT
var skip: Array = []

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
			if o.s > g.r * 0.9 or o.s < g.r * 0.2 or o in skip:
				continue
			var d: float = o.p.distance_to(p) - g.r
			var s: float = pow(o.s, 2.2) / (maxf(d, 0.0) + g.r * 1.5)
			if s > best:
				best = s
				goal = o
		until = f + 180
		if skip.size() > 4:
			skip.pop_front()
	if goal == null:
		return
	var dir: Vector2 = (goal.p - p).normalized()
	for o in g.items:
		if o.s <= g.r * 0.92:
			continue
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
