extends BotBase
## Vise un cochon par la balistique, tir tendu ou en cloche selon les blocs qui gênent.

var tried: Array = []
var wait := 0
var aim := Vector2.ZERO

func _pull(to: Vector2, high: bool) -> Vector2:
	var v: float = g.MAX_PULL * g.POWER
	var dir := Vector2(1, 0)
	for i in 4:
		var d: Vector2 = to - (g.SLING - dir * g.MAX_PULL)
		var a: float = g.G * d.x * d.x / (2.0 * v * v)
		var disc := maxf(0.0, d.x * d.x - 4.0 * a * (a - d.y))
		var t := (d.x + (sqrt(disc) if high else -sqrt(disc))) / (2.0 * a)
		dir = Vector2(1.0, -t).normalized()
	return dir * g.MAX_PULL

## Blocs solides traversés avant d'atteindre x : un joueur voit aussi ce qui gêne.
func _cost(pull: Vector2, goal: Vector2) -> float:
	var p: Vector2 = g.SLING - pull
	var v: Vector2 = pull * g.POWER
	var seen := {}
	var cost := 0.0
	for i in 200:
		v.y += g.G / 60.0
		p += v / 60.0
		if p.distance_to(goal) < 24.0:
			return cost
		if p.y > g.GROUND - 10.0 or p.x > goal.x + 60.0:
			return cost + 3.0
		for k in g.blocks.size():
			var b: Dictionary = g.blocks[k]
			var q: Vector2 = b.body.global_transform.affine_inverse() * p
			if not seen.has(k) and Rect2(-b.size / 2, b.size).grow(12.0).has_point(q):
				seen[k] = true
				cost += {"glass": 0.3, "wood": 1.0, "stone": 3.0}[b.mat]
	return cost + 5.0

func _best() -> Vector2:
	var best := INF
	var out := Vector2.ZERO
	for pig in g.pigs:
		for high in [false, true]:
			for dy in [-10.0, 0.0, 8.0]:
				var u := _pull(pig.body.position + Vector2(0, dy), high)
				var c := _cost(u, pig.body.position) + 0.35 * tried.count(Vector2i(u))
				if c < best:
					best = c
					out = u
	tried.append(Vector2i(out))
	return out

func tick(f: int) -> void:
	if g.bird != null or g.shots <= 0 or g.pigs.is_empty():
		wait = f + 40
		return
	if f < wait:
		return
	var step := f - wait
	var from := Vector2(400, 250)
	if step == 0:
		aim = _best()
		move_mouse(from)
		button(true, from)
	elif step < 20:
		move_mouse(from - aim * step / 19.0)
	elif step == 25:
		button(false, from - aim)
