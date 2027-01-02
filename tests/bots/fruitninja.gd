extends BotBase
## Traverse d'un geste droit un fruit déjà haut (ou deux d'un coup), sans passer sur ce qu'il faut éviter.

var a := Vector2.ZERO
var b := Vector2.ZERO
var k := -1

func _wanted(t: Dictionary) -> bool:
	return g.FRUITS.has(t.kind) and (g.wanted == "" or t.kind == g.wanted)

func _ready_to_cut(t: Dictionary) -> bool:
	if t.wait > 0.0 or t.p.x < 30.0 or t.p.x > 930.0 or t.p.y < 20.0:
		return false
	return t.p.y < 470.0 and (g.rules.toss in ["sides", "rain"] or (t.p.y < 440.0 and t.v.y > -260.0))

func _clear(from: Vector2, to: Vector2) -> bool:
	for o in g.things:
		if not _wanted(o) and o.kind != "chilli" and o.wait <= 0.0:
			var c: Vector2 = o.p + o.v * 0.05
			if Geometry2D.get_closest_point_to_segment(c, from, to).distance_to(c) < o.r + 24.0:
				return false
	return true

func _swipe(from: Vector2, to: Vector2) -> void:
	a = from
	b = to
	k = 0
	move_mouse(a)
	button(true, a)

func tick(_f: int) -> void:
	if k >= 0:
		k += 1
		move_mouse(a.lerp(b, minf(1.0, k / 6.0)))
		if k >= 6:
			button(false)
			k = -8
		return
	if k < -1:
		k += 1
		return
	var fruits: Array = g.things.filter(func(t: Dictionary) -> bool: return _wanted(t) and _ready_to_cut(t))
	if g.rules.goal == "combo":
		for i in fruits.size():
			for j in i:
				var p: Vector2 = fruits[i].p + fruits[i].v * 0.06
				var q: Vector2 = fruits[j].p + fruits[j].v * 0.06
				var d := (q - p).normalized() * 45.0
				if p.distance_to(q) < 225.0 and fruits[i].hp == fruits[j].hp and _clear(p - d, q + d):
					_swipe(p - d, q + d)
					return
	for t in fruits:
		if g.rules.goal == "combo" and t.hp == 1 and not (t.v.y > 0.0 and t.p.y > 380.0) and not (absf(t.p.x - 480.0) > 380.0 and t.v.x * (t.p.x - 480.0) > 0.0):
			continue
		var c: Vector2 = t.p + t.v * 0.05
		for i in 6:
			var angle := i * PI / 6.0 + 0.3
			if t.way >= 0:
				angle = t.way * PI / 2 + (i - 2.5) * 0.12
			var d := Vector2.from_angle(angle) * 85.0
			if _clear(c - d, c + d):
				_swipe(c - d, c + d)
				return
