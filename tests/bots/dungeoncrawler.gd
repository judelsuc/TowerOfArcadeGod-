extends "res://tests/grid_bot.gd"
## Ramasse les objets utiles, frappe ce qui est au contact, se repose s'il est blessé, puis descend.
## Prévoit les glissades sur la glace, attend que les pics rentrent, quitte la ligne des archers, fuit la Mort.

var _plan := Vector2i.ZERO

## Premier pas du plus court chemin vers une case de goals ; les pas glissent comme dans le jeu.
func _step_to(goals: Dictionary, brave := false) -> Vector2i:
	var from: Vector2i = g.me.cell
	brave = brave or g.hp > 18
	var first := {from: Vector2i.ZERO}
	var todo: Array = [from]
	var i := 0
	while i < todo.size():
		var c: Vector2i = todo[i]
		i += 1
		if c != from and goals.has(c):
			return first[c]
		for d: Vector2i in DIRS:
			var n: Vector2i = g.land(c, d)
			if g._foe(c + d) != null and not g.solid(c + d):
				n = c + d  # il aura bougé, ou on le frappera
			if first.has(n) or n == g.stairs and not goals.has(n):
				continue
			if g.reaper and not brave and g.reaper.rest <= 2 and absi(n.x - g.reaper.cell.x) + absi(n.y - g.reaper.cell.y) <= 1:
				continue
			first[n] = d if c == from else first[c]
			todo.append(n)
	return Vector2i.ZERO

func tick(f: int) -> void:
	if g.hp < 9 and g.potions > 0:
		go(Vector2i.ZERO)
		tap("b")
		return
	var haunted: bool = g.reaper and g.field(g.me.cell, 8).has(g.reaper.cell)
	var alert := false
	var line := Vector2i.ZERO
	for m in g.monsters:
		if g.bright.has(m.cell) and (m.awake or m.kind != "mimic"):
			alert = true
		var d: Vector2i = m.cell - g.me.cell
		if absi(d.x) + absi(d.y) == 1 and (m.awake or g.rules.hero == "dagger" and m.kind != "mimic") and not (haunted and m.hp > 4) and m.cell != g.me.cell and not g.solid(m.cell):
			go(d)
			return
		if g.rules.hero == "bow" and m.awake and (d.x == 0 or d.y == 0) and maxi(absi(d.x), absi(d.y)) <= g.BOW and d.sign() == g.facing and g.sight(g.center(m.cell), g.center(g.me.cell)):
			line = d
	if line != Vector2i.ZERO and not haunted:
		go(Vector2i.ZERO)
		if f % 4 == 0:
			tap("accept")
		return
	if not alert and not haunted and g.hp < g.hp_max * 0.6 and g.food > 20 and not g.spikes.has(g.me.cell):
		_wait(f)
		return
	var goals := {}
	for m in g.monsters:
		if m.key and g.locked or m.loot > 0 and g.bright.has(m.cell):
			for d in DIRS:
				if not g.solid(m.cell + d):
					goals[m.cell + d] = true
			goals[m.cell] = true
	if not goals.is_empty() and goals.has(g.me.cell):
		for m in g.monsters:
			var d: Vector2i = m.cell - g.me.cell
			if (m.key or m.loot > 0) and absi(d.x) + absi(d.y) == 1:
				go(d)
				return
	for i in g.items:
		if not (g.rules.law == "hunger" and i.kind == "gold"):
			goals[i.cell] = true
	var s := _step_to(goals) if goals else Vector2i.ZERO
	if s == Vector2i.ZERO:
		s = _step_to({g.stairs: true})
	# La Mort bouche le passage : encaisser un coup et passer pendant qu'elle se repose.
	if s == Vector2i.ZERO and g.hp > 10:
		s = _step_to(goals, true) if goals else Vector2i.ZERO
		if s == Vector2i.ZERO:
			s = _step_to({g.stairs: true}, true)
	var to: Vector2i = g.land(g.me.cell, s)
	if g.spikes_up(g.turns + 1) and g.spikes.has(to) and not g.spikes.has(g.me.cell):
		_wait(f)
		return
	if s == Vector2i.ZERO:
		# Bloqué (la Mort barre la route) : s'éloigner d'elle.
		var best := -1
		var far: Dictionary = g.field(g.reaper.cell) if g.reaper else {}
		for d: Vector2i in DIRS:
			if not g.solid(g.me.cell + d) and far.get(g.me.cell + d, 0) > best:
				best = far.get(g.me.cell + d, 0)
				s = d
	go(s)

func _wait(f: int) -> void:
	go(Vector2i.ZERO)
	if f % 6 == 0:
		tap("accept")
