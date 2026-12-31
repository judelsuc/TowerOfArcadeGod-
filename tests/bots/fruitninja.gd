extends BotBase
## Traverse d'un geste droit un fruit déjà haut, sans passer sur une bombe.

var a := Vector2.ZERO
var b := Vector2.ZERO
var k := -1

func tick(f: int) -> void:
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
	for t in g.things:
		if t.wait > 0.0 or t.kind == "bomb" or t.p.y > 440.0 or t.v.y < -260.0:
			continue
		var c: Vector2 = t.p + t.v * 0.05
		for i in 6:
			var d := Vector2.from_angle(i * PI / 6.0 + 0.3) * 85.0
			var ok := true
			for o in g.things:
				if o.kind == "bomb" and Geometry2D.get_closest_point_to_segment(o.p, c - d, c + d).distance_to(o.p) < 60.0:
					ok = false
			if ok:
				a = c - d
				b = c + d
				k = 0
				move_mouse(a)
				button(true, a)
				return
