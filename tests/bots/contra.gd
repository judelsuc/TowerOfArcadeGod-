extends "res://tests/bots/side_bot.gd"
## Avance en tirant vers l'ennemi le plus proche, esquive les balles, puis vise le cœur.

var loot := false

func value(s: Dictionary) -> float:
	return -goal.distance_to(s.pos) if loot else -absf(goal.x - s.pos.x)

func hit(s: Dictionary, t: float) -> bool:
	if s.pos.y > 560.0:
		return true
	if g.rules.road == "napalm" and not g.core.on and s.pos.x < g.fire_x + 118.0 * t + 20.0:
		return true
	if g.invuln > t:
		return false
	var me: Rect2 = g.box(s.pos, g.hw, 52.0).grow(5)
	for b in g.ebullets:
		if me.has_point(b.pos + b.vel * t):
			return true
	for m in g.mines:
		if me.intersects(Rect2(m.x - 17, m.y - 11, 34, 11)):
			return true
	for r in g.rocks:
		if t < 0.9 and me.intersects(Rect2(r.pos.x - 200.0 * t - 21, r.pos.y - 43, 42, 43)):
			return true
	for q in g.grenades:
		var left: float = (q.goal.y - q.pos.y) / maxf(60.0, q.vel.y + 350.0)
		if (q.vel.y > 0.0 or g.core.on) and absf(t - left) < 0.12 and absf(s.pos.x - q.goal.x) < 64.0 and s.pos.y > q.goal.y - 60.0:
			return true
	if g.rules.boss == "tank" and g.core.on and me.intersects(Rect2(g.core.pos.x - 64, g.core.y - 68, 128, 68)):
		return true
	for e in g.enemies:
		if e.pos.x < g.cam.x + 1000 and me.intersects(g.body({"kind": e.kind, "pos": e.pos + Vector2(e.vel.x * t, 0)})) and t < 0.5:
			return true
	return false

func tick(f: int) -> void:
	run_speed = g.RUN
	jump_speed = g.JUMP
	jump_key = "b"
	goal.x = g.core.pos.x - (330.0 if g.rules.gun != "flame" else 150.0)
	if g.rules.boss != "core":
		goal.x = g.core.home - 400.0
		if g.rules.gun == "flame":
			goal.x = g.core.pos.x - (160.0 if g.rules.boss == "tank" else 60.0)
	loot = false
	var eye: Vector2 = g.feet + Vector2(0, -36)
	var target := Vector2.INF
	for e in g.enemies:
		var c: Vector2 = e.pos + Vector2(0, -28)
		if c.x < g.cam.x + 940 and c.distance_to(eye) < target.distance_to(eye):
			target = c
	for p in g.pods:
		if not p.open and p.pos.distance_to(eye) < 300 and target == Vector2.INF:
			target = p.pos
		if p.open and not g.spread and absf(p.pos.x - g.feet.x) < 300:
			goal = p.pos + Vector2(0, 14)
			loot = true
	if g.core.on and (target.distance_to(eye) > 220 or g.rules.boss != "core" and target.distance_to(eye) > 120):
		target = g.core.pos
	play_side(f)
	hold("accept", target != Vector2.INF or g.core.on)
	hold("up", false)
	hold("down", false)
	if target == Vector2.INF:
		return
	var d := target - eye
	if absf(d.x) > absf(d.y) * 2.4 or d.y > 0:
		# De face : se tourner vers la cible si l'on est arrêté.
		if choice.d == 0 or absf(goal.x - g.feet.x) < 12:
			if d.x * g.face < 0:
				axis_x(signf(d.x))
		if d.y > 20 and absf(d.x) < absf(d.y) * 2.4 and not g.on_ground:
			hold("down")
	else:
		hold("up")
