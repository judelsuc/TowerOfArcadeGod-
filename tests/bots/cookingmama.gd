extends BotBase
## Fait chaque geste demandé par la recette.

var a := 0.0
var k := 0
var recipe: Array = []
var way := 1.0

func tick(f: int) -> void:
	if g.phase == "recall":  # apprend la recette affichée
		recipe = g.steps.map(func(s: Dictionary) -> String: return s.kind)
		return
	if g.phase == "choose":
		if g.phase_t > 0.5 and f % 20 == 0:
			var i: int = g.cards.find(recipe[g.index] if g.index < recipe.size() else g.step().kind)
			if i >= 0:
				click(g.card_at(i).get_center())
		return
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
				if g.rules.tools == "strict" and m != g.next_mark():
					continue
				if not m.cut and absf(m.x + g.sway - g.knife_x) < 7.0 and g.chop <= 0.0:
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
			a += g.stir_way * TAU * 1.4 / 60.0
			var p: Vector2 = g.C + Vector2.from_angle(a) * 90.0
			move_mouse(p)
			if not mouse_down:
				button(true, p)
		"knead":
			var end: Vector2 = g.C + Vector2(way * 115.0, 10)
			if not mouse_down:
				move_mouse(end)
				button(true, end)
			move_mouse(mouse.move_toward(end, 14.0))
			if mouse.distance_to(end) < 8.0:
				way = -way
		"season":
			if g.count < g.step().salt and f % 18 == 0:
				click(g.C)
		"sort":
			for t in g.things:
				if not t.bad and t.p.x < 800.0 and t.p.x > 300.0 and f % 12 == 0:
					click(t.p)
					return
		"flies":
			for t in g.things:
				if not t.bad and t.wait > 0.1 and t.wait < t.stay - 0.25 and f % 10 == 0:
					click(t.p)
					return
