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
	var todo: Array = [[g.row, g.x, 0, Vector2i(9, 9)]]
	var i := 0
	var best := Vector2i.ZERO
	var best_score := -1e9
	while i < todo.size() and i < 1500:
		var s: Array = todo[i]
		i += 1
		var score: float = -s[0] * 10.0 - s[2] * 0.2 - (absf(s[1] - 480.0) * 0.01 if s[0] < 6 else 0.0)
		if s[2] >= 6 and score > best_score and s[3] != Vector2i(9, 9):
			best_score = score
			best = s[3]
		if s[2] > 60:
			continue
		for m: Vector2i in MOVES:
			var r: int = s[0] + m.y
			var steps := 1 if m == Vector2i.ZERO else 2
			var x: float = s[1]
			var v: float = g.lanes[s[0]].v if g.lanes.has(s[0]) and s[0] < 6 else 0.0
			if m == Vector2i.ZERO:
				x += v * DT
			else:
				x += v * 0.02 + m.x * g.STEP
			if r > 11:
				continue
			if r == 0:
				if g.pad_at(x) and absf(g.pad_at(x).x - x) < 26.0:
					return s[3] if s[3] != Vector2i(9, 9) else m
				continue
			var v2: float = g.lanes[r].v if r < 6 else 0.0
			if m != Vector2i.ZERO:
				x += v2 * DT * steps
			var t: int = s[2] + steps
			var ok := x > 24.0 and x < 936.0
			for k in ([0.0, 0.1] if m == Vector2i.ZERO else [-0.07, 0.0, 0.08]):
				for e in ([-9.0, 9.0] if r < 6 else [-8.0, 8.0]):
					ok = ok and g.safe(r, x + v2 * k + e, t * DT + k)
			var key := Vector3i(r, int(x / 16.0), t)
			if ok and not seen.has(key):
				seen[key] = true
				todo.append([r, x, t, s[3] if s[3] != Vector2i(9, 9) else m])
	return best
