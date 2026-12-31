extends "res://tests/grid_bot.gd"
## Ramasse les objets utiles, frappe ce qui est au contact, se repose s'il est blessé, puis descend.

var goal := Vector2i(-1, -1)

func tick(f: int) -> void:
	if g.hp < 9 and g.potions > 0:
		go(Vector2i.ZERO)
		tap("b")
		return
	var alert := false
	for m in g.monsters:
		if g.bright.has(m.cell) and (m.awake or m.kind != "mimic"):
			alert = true
		var d: Vector2i = m.cell - g.me.cell
		if absi(d.x) + absi(d.y) == 1 and m.awake:
			go(d)
			return
	if not alert and g.hp < g.hp_max * 0.6:
		go(Vector2i.ZERO)
		if f % 6 == 0:
			tap("accept")
		return
	var goals := {}
	for i in g.items:
		goals[i.cell] = true
	var free := func(c, _n): return not g.solid(c)
	if not goals.has(goal) and goal != g.stairs or (goals and goal == g.stairs):
		var first := path(g.me.cell, func(c): return goals.has(c) if goals else c == g.stairs, func(c, _n): return not g.solid(c) and (c != g.stairs or goals.is_empty()))
		goal = first.back() if first else g.stairs
	var p := path(g.me.cell, func(c): return c == goal, func(c, _n): return not g.solid(c) and (c != g.stairs or goal == g.stairs))
	if p.is_empty():
		goal = g.stairs
		p = path(g.me.cell, func(c): return c == goal, free)
	go(p[0] - g.me.cell if p else Vector2i.ZERO)
