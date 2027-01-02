extends BotBase
## Essaie tous les angles à pleine puissance, garde celui qui touche un cochon en traversant le moins de blocs,
## et se sert du pouvoir de l'oiseau près de la cible. Épargne le poussin et compte avec le vent.

var tried: Array = []
var wait := 0
var aim := Vector2.ZERO
var mark := Vector2.ZERO

func _targets() -> Array:
	var out: Array = []
	if g.clear_t > 0.0 or not g.king.is_empty() and g.king.hp <= 0.0:
		return out
	for p in g.pigs if g.king.is_empty() else [g.king]:
		out.append([p.body.position, p.r, 0.0])
	for b in g.blocks:
		if b.mat == "tnt":
			out.append([b.body.position, 20.0, 0.8 if g.king.is_empty() else 0.5])
	return out

## Meilleur coup de cet angle : [coût, cible]. Un joueur voit aussi ce qui gêne.
func _try(pull: Vector2, targets: Array) -> Array:
	var p: Vector2 = g.SLING - pull
	var v: Vector2 = pull * g.POWER
	var seen := {}
	var cost := 0.0
	var best := [INF, Vector2.ZERO]
	for i in 260:
		v += Vector2(g.wind, g.grav) / 60.0
		p += v / 60.0
		if not g.chick.is_empty() and p.distance_to(g.chick.body.position) < 46.0:
			cost += 2.0
		for t in targets:
			var d: float = p.distance_to(t[0])
			if d < 13.0 + t[1]:
				var c: float = cost + t[2] + d * 0.01
				if c < best[0]:
					best = [c, t[0]]
		if p.y > g.GROUND - 10.0 or p.x > g.PW:
			break
		for k in g.blocks.size():
			var b: Dictionary = g.blocks[k]
			if seen.has(k):
				continue
			var q: Vector2 = b.body.global_transform.affine_inverse() * p
			if Rect2(-b.size / 2, b.size).grow(12.0).has_point(q):
				seen[k] = true
				cost += {"glass": 0.3, "wood": 1.0, "stone": 3.0, "tnt": 0.2}[b.mat]
	return best

func _best() -> Vector2:
	var targets := _targets()
	var best := INF
	var out := Vector2(g.MAX_PULL, 0)
	for i in 50:
		var u: Vector2 = Vector2.from_angle(0.12 - i * 0.028) * g.MAX_PULL
		var r := _try(u, targets)
		var c: float = r[0] + 0.35 * tried.count(Vector2i(u))
		if c < best:
			best = c
			out = u
			mark = r[1]
	tried.append(Vector2i(out))
	return out

func _fly() -> void:
	if g.used or g.clear_t > 0.0:
		return
	var p: Vector2 = g.bird.position
	var near := INF
	for t in _targets():
		near = minf(near, p.distance_to(t[0]))
	var safe: bool = g.chick.is_empty() or p.distance_to(g.chick.body.position) > 125.0
	match g.rules.bird:
		"dash":
			if near < 120.0 and g.bird_v.dot(mark - p) > 0.9 * g.bird_v.length() * (mark - p).length():
				button(true, p)
		"split":
			if near < 210.0 and safe:
				button(true, p)
		"bomb":
			if safe and (near < 50.0 or near < 100.0 and g.bird_v.length() < 260.0):
				button(true, p)

func tick(f: int) -> void:
	if g.bird != null:
		wait = f + 40
		_fly()
		return
	if g.shots <= 0 or g.pigs.is_empty() or g.clear_t > 0.0:
		wait = f + 40
		return
	if f < wait:
		if f == wait - 20:
			button(false, Vector2(400, 250))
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
