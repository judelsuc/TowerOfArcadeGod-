extends "res://tests/bots/nav_bot.gd"
## Éclate les bulles pleines, sinon va souffler sur le monstre le plus proche.

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	# Le roi : souffler dessus à sa hauteur, s'écarter s'il vient trop près.
	if g.king:
		var k: Vector2 = g.king.pos - p + Vector2(0, 26)
		if absf(k.x) < 105 and absf(k.y) < 90:
			axis_x(-signf(k.x) if p.x > 130 and p.x < 830 else signf(480.0 - p.x))
			if p.x < 130 or p.x > 830:
				tap("jump", 20)
			return
		if absf(k.y) < 60 and absf(k.x) < 220:
			axis_x(signf(k.x) if signf(k.x) != g.face else 0.0)
			if g.blow_cd <= 0.0 and signf(k.x) == g.face:
				tap("accept")
			return
	# Menace proche au même étage : se tourner et souffler.
	for e in g.foes:
		var d: Vector2 = e.pos - p
		if e.dead or absf(d.y) > 34 or absf(d.x) > 165:
			continue
		if signf(d.x) == g.face:
			axis_x(0 if absf(d.x) > 60 else -signf(d.x))
			if absf(d.x) <= 60:
				axis_x(0)
			if g.blow_cd <= 0.0:
				tap("accept")
		else:
			axis_x(signf(d.x))
		return
	var goal := Vector2.INF
	for b in g.bubbles:
		if (b.foe != null and not g.king or b.has("letter")) and b.go <= 0 and b.pos.distance_to(p) < goal.distance_to(p):
			goal = b.pos
	if goal != Vector2.INF:
		if go_to(goal + Vector2(0, -20) if goal.y > 420 else goal + Vector2(0, 30)) and absf(goal.x - p.x) < 20 and goal.y < p.y - 60:
			tap("jump", 22)
		return
	if g.king:
		go_to(Vector2(clampf(g.king.pos.x + (170.0 if p.x > g.king.pos.x else -170.0), 110, 850), g.king.pos.y + 10))
		return
	for e in g.foes:
		if e.pos.distance_to(p) < goal.distance_to(p):
			goal = e.pos
	if goal == Vector2.INF:
		if not g.fruits.is_empty():
			go_to(g.fruits[0].pos)
		return
	go_to(goal + Vector2(0, -4))

## Tomber d'un bord n'atteint que le premier étage en dessous.
func _link(a: Rect2, b: Rect2, x: float) -> Variant:
	var l: Variant = super._link(a, b, x)
	if l == null or l[0]:
		return l
	var fl := _floors()
	for e: float in [a.position.x - 14, a.end.x + 14]:
		if e > 84 and e < 876 and fl[_under(fl, Vector2(e, a.position.y + 20))] == b:
			return [false, e]
	return null
