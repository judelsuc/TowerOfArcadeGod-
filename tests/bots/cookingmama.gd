extends BotBase
## Fait chaque geste demandé par la recette.

var a := 0.0
var k := 0

func tick(f: int) -> void:
	if g.phase != "play":
		if mouse_down:
			button(false)
		k = 0
		return
	k += 1
	if k < 20:
		return
	match g.step().kind:
		"cut":
			for m in g.marks:
				if not m.cut and absf(m.x - g.knife_x) < 7.0 and g.chop <= 0.0:
					click(Vector2(500, 300))
					return
		"fry":
			if g.heat > g.step().zone + 0.07 and g.flip_t <= 0.0:
				click(Vector2(500, 300))
		"pour":
			if not mouse_down and f % 20 == 0:
				button(true, g.C)
			elif mouse_down and g.level >= g.step().drink - 0.01:
				button(false)
		"peel":
			for q in g.peel:
				if q.on:
					var to: Vector2 = g.C + q.p
					if not mouse_down:
						move_mouse(to)
						button(true, to)
					move_mouse(mouse.move_toward(to, 9.0))
					return
		"stir":
			a += TAU * 1.4 / 60.0
			var p: Vector2 = g.C + Vector2.from_angle(a) * 90.0
			move_mouse(p)
			if not mouse_down:
				button(true, p)
