extends "res://tests/grid_bot.gd"
## Cherche dans le futur proche une suite de sauts sûre jusqu'à un nénuphar libre, et la suit.

const DT := 0.1
const MOVES := [Vector2i.ZERO, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]
var plan: Array = []
var next_f := 0

func tick(f: int) -> void:
	if g.dead_t > 0.0 or f < next_f or g.hop_t < 1.0:
		return
	var m := _search()
	next_f = f + 6
	if m != Vector2i.ZERO:
		tap(NAMES[m], 2)
		next_f = f + 12

## Largeur d'abord sur (rangée, x, temps) ; un saut dure deux pas de temps.
func _search() -> Vector2i:
	var seen := {}
	var patience := 99   # pas de temps sans bouger qu'on peut se permettre
	if g.rules.frog == "heron":
		patience = 24
	elif g.rules.river == "sink":
		patience = 16
	var todo: Array = [[g.row, g.x, 0, Vector2i(9, 9), int(g.still / DT)]]
	var fetch: bool = g.rules.goal == "babies" and not g.carried
	var mid: float = g.pads[g.lit].x if g.rules.goal == "lit" else 480.0
	var i := 0
	var best := Vector2i.ZERO
	var best_score := -1e9
	while i < todo.size() and i < 1500:
		var s: Array = todo[i]
		i += 1
		var score: float = -s[0] * 10.0 - s[2] * 0.2 - (absf(s[1] - mid) * 0.01 if s[0] < 6 else 0.0) - (absf(s[1] - g.baby.x) * 0.1 if fetch else 0.0)
		if s[2] >= 6 and score > best_score and s[3] != Vector2i(9, 9):
			best_score = score
			best = s[3]
		if s[2] > 60:
			continue
		for m: Vector2i in MOVES:
			var r: int = s[0] + (g.up_step(s[0]) if m == Vector2i.UP else m.y)
			if (m == Vector2i.DOWN and g.rules.frog == "noback") or (fetch and r < 6):
				continue
			if m == Vector2i.ZERO and s[4] >= patience and (s[0] < 6 or g.rules.frog == "heron"):
				continue
			var steps := 1 if m == Vector2i.ZERO else 2
			var x: float = s[1]
			var now: float = g.clock + s[2] * DT
			if s[0] < 6 and g.lanes.has(s[0]):
				x += g.travel(s[0], now + (DT if m == Vector2i.ZERO else 0.02)) - g.travel(s[0], now)
			x += m.x * g.STEP
			if r > 11:
				continue
			if r == 0:
				if g.pad_at(x) and absf(g.pad_at(x).x - x) < 26.0:
					return s[3] if s[3] != Vector2i(9, 9) else m
				continue
			var t: int = s[2] + steps
			if m != Vector2i.ZERO and r < 6:
				x += g.travel(r, now + DT * steps) - g.travel(r, now)
			var then: float = g.clock + t * DT
			var ok := x > 24.0 and x < 936.0
			for k in ([0.0, 0.1] if m == Vector2i.ZERO else [-0.07, 0.0, 0.08]):
				for e in ([-9.0, 9.0] if r < 6 else [-8.0, 8.0]):
					ok = ok and g.safe(r, x + e + (g.travel(r, then + k) - g.travel(r, then) if r < 6 else 0.0), t * DT + k)
			var key := Vector3i(r, int(x / 16.0), t)
			if ok and not seen.has(key):
				seen[key] = true
				var first: Vector2i = s[3] if s[3] != Vector2i(9, 9) else m
				if fetch and r == 6 and absf(x - g.baby.x) < 26.0:
					return first
				todo.append([r, x, t, first, s[4] + 1 if m == Vector2i.ZERO else 0])
	return best
