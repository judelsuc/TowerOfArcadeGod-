extends BotBase
## Suit le milieu de la piste en freinant avant les virages, contourne l'acide.

func tick(_f: int) -> void:
	if g.me.is_empty() or g.dead > 0.0:
		axis_x(0)
		axis_y(0)
		return
	var p: Vector2 = g.me.p
	var i: int = g.reach
	# reculer si on est revenu en arrière
	while i > 0 and p.distance_to(g.path[i]) > 5.0:
		i -= 1
	var to: Vector2 = g.path[i]
	for a in g.acids:
		var d: float = a.p.distance_to(p)
		if d < 3.2 and p.distance_to(a.o) < 4.0:
			var side: Vector2 = a.o - a.p
			if side.length() < 0.35 and d < 2.4:
				to = p - (a.o - p).normalized() * 0.3
			else:
				to += side.normalized() * 1.0
	var want: Vector2 = (to - p).limit_length(1.0) * 4.6
	var e: Vector2 = want - g.me.v
	# repère écran
	var s := Vector2(e.x - e.y, e.x + e.y)
	axis_x(signf(s.x) if absf(s.x) > 0.7 else 0.0)
	axis_y(signf(s.y) if absf(s.y) > 0.7 else 0.0)
