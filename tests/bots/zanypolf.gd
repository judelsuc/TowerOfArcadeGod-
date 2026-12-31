extends BotBase
## Prévoit ses coups avec la physique du jeu, garde le meilleur et tire quand la machine laisse passer.

var cand: Array = []
var best := {}
var idx := 0
var fire := -1
var from := Vector2(480, 300)

func _sim(v: Vector2, t: float) -> Array:
	var b := {"p": g.ball.p, "v": v, "tp": 0.0, "hit": -1}
	for i in 420:
		var r: String = g.step_ball(b, 1.0 / 60.0, t + i / 60.0)
		if r == "hole":
			return [0.0, b.p]
		if r == "water":
			return [99999.0, b.p]
		if g.still(b):
			break
	return [_walk(b.p), b.p]

var field := {}
var field_of := -1

## Distance au trou en marchant de case en case (téléporteurs compris).
func _walk(p: Vector2) -> float:
	if field_of != g.hole_i:
		field_of = g.hole_i
		field.clear()
		var h := Vector2i(((g.hole - g.O) / g.C).floor())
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
	return 10.0 + field.get(Vector2i(((p - g.O) / g.C).floor()), 60.0) * g.C + p.distance_to(g.hole) * 0.3

func tick(f: int) -> void:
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
