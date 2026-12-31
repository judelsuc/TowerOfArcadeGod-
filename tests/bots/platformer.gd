extends "res://tests/bots/side_bot.gd"
## Court vers le drapeau, prend les objets des blocs « ? » et tire avec la fleur.

func hit(s: Dictionary, t: float) -> bool:
	if s.pos.y > 600.0:
		return true
	if g.star > 0.5:
		return false
	for e in g.enemies:
		if e.dead > 0.0 or e.pos.x > g.cam.x + 1020:
			continue
		var p: Vector2 = e.pos + Vector2(e.vel.x * t, 0)
		if g.box(s.pos).grow(3).intersects(Rect2(p - Vector2(15, 28), Vector2(30, 28))):
			if s.vel.y > 0.0 and s.pos.y < p.y - 12:
				s.vel.y = -400.0
			else:
				return true
	return false

func tick(f: int) -> void:
	jump_speed = 840.0
	goal.x = g.flag_x + 50
	var under := false
	for it in g.items:
		if absf(it.pos.x - g.feet.x) < 420 and it.pos.y < 520:
			goal.x = it.pos.x + it.vel.x * 0.1
	if g.power < 2 and g.items.is_empty():
		for c in g.content:
			var x: float = (c.x + 0.5) * 40.0
			if g.grid[c.x][c.y] == g.QUESTION and x > g.feet.x - 60 and x < g.feet.x + 250 and g.feet.y > (c.y + 1) * 40:
				goal.x = x
				under = absf(x - g.feet.x) < 14
	play_side(f)
	if under and g.on_ground and choice.j == 0:
		tap("jump", 22)
	for e in g.enemies:
		var dx: float = (e.pos.x - g.feet.x) * g.face
		if g.power == 2 and g.fire_cd <= 0.0 and e.dead == 0.0 and absf(e.pos.y - g.feet.y) < 50 and dx > 0 and dx < 300:
			tap("accept")
