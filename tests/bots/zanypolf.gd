extends BotBase
## Prévoit ses coups avec la physique du jeu, garde le meilleur et tire quand la machine laisse passer.
## Va d'abord à l'étoile s'il y en a une, et freine la balle quand elle dépasse le bon endroit.

var cand: Array = []
var best := {}
var idx := 0
var fire := -1
var from := Vector2(480, 300)

func _sim(v: Vector2, t: float) -> Array:
	var b: Dictionary = g.new_ball(g.ball.p, v, g.ball.star)
	var steps := 420 if g.rules.green != "ice" else 600
	for i in steps:
		var r: String = g.step_ball(b, 1.0 / 60.0, t + i / 60.0)
		if r == "hole":
			return [0.0, b.p]
		if r == "water":
			return [99999.0, b.p]
		if g.still(b):
			break
	if g.star != Vector2.INF and b.star and not g.ball.star:
		return [5.0 + _walk(b.p, true) * 0.1, b.p]
	return [_walk(b.p, b.star), b.p]

var field := {}
var field_of := ""

## Distance au trou en marchant de case en case (téléporteurs compris).
func _walk(p: Vector2, got := true) -> float:
	var aim: Vector2 = g.hole if g.star == Vector2.INF or got else g.star
	if field_of != str(g.hole_i, got):
		field_of = str(g.hole_i, got)
		field.clear()
		var h := Vector2i(((aim - g.O) / g.C).floor())
		field[h] = 0.0
		var open: Array = [h]
		while open.size() > 0:
			var q: Vector2i = open.pop_front()
			var next: Array = [q + Vector2i(1, 0), q + Vector2i(-1, 0), q + Vector2i(0, 1), q + Vector2i(0, -1)]
			for o in g.portals:
				for k in 2:
					if Vector2i(((o[k] - g.O) / g.C).floor()) == q:
						next.append(Vector2i(((o[1 - k] - g.O) / g.C).floor()))
			for n in next:
				if n.x < 0 or n.y < 0 or n.x > 19 or n.y > 9 or g.map[n.y][n.x] in ["#", "w"] or field.has(n):
					continue
				field[n] = field[q] + 1.0
				open.append(n)
	return 10.0 + field.get(Vector2i(((p - g.O) / g.C).floor()), 60.0) * g.C + p.distance_to(aim) * 0.3

func tick(f: int) -> void:
	if g.state == "roll" and g.rules.ball == "brake" and not g.braked and f % 5 == 0 and g.ball.v.length() > 90.0:
		var end := _sim(g.ball.v, g.time)
		var here := _walk(g.ball.p, g.ball.star)
		if end[0] > here + 50.0 and _walk(g.ball.p + g.ball.v * 0.08, g.ball.star) > here:
			button(true, from)
		return
	if g.state == "roll":
		button(false, from)
	if g.finished or g.state != "aim":
		cand.clear()
		best = {}
		idx = 0
		fire = -1
		return
	if fire >= 0:
		if f == fire + 1:
			button(true, from)
		elif f == fire + 3:
			move_mouse(from + best.d * 0.5)
		elif f == fire + 6:
			move_mouse(from + best.d)
		elif f == fire + 12:
			button(false, from + best.d)
		elif f > fire + 30:
			fire = -1
		return
	if cand.is_empty():
		for i in 60:
			for k in [0.3, 0.5, 0.7, 1.0]:
				cand.append(Vector2.from_angle(i * TAU / 60.0 + k * 0.03) * g.PULL * k)
	for i in 3:
		if idx < cand.size():
			var r := _sim(g.shot_speed(cand[idx]), g.time + 0.4)
			if best.is_empty() or r[0] < best.s:
				best = {"s": r[0], "d": cand[idx]}
			idx += 1
	if idx < cand.size() and best.s > 0.0:
		return
	# les machines ont bougé pendant la réflexion : on attend que le coup donne encore le même résultat
	var now := _sim(g.shot_speed(best.d), g.time + 12.0 / 60.0)
	if now[0] <= best.s + 25.0:
		fire = f
