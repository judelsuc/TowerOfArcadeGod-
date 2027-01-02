extends "res://tests/bots/side_bot.gd"
## Avance en tirant, roule en boule dans les tunnels, foudroie ce qui est en hauteur.

func hit(s: Dictionary, t: float) -> bool:
	if s.pos.y > 512.0:
		return true
	if g.invuln > t:
		return false
	var me: Rect2 = g.box(s.pos, g.hw, 52.0).grow(6)
	for b in g.ebullets:
		if me.has_point(b.pos + b.vel * t):
			return true
	for b in g.beams:
		if absf(s.pos.x - b.x) < 19.0 and absf(s.pos.y - b.y) < 260.0 and g.beam_on(b, g.clock_fx + t):
			return true
	for e in g.foes:
		if e.cold > 0.0:
			continue
		if e.dive != Vector2.ZERO and me.intersects(Rect2(e.pos + e.dive * 430.0 * t - Vector2(28, 22), Vector2(56, 44))):
			return true
		if t < 0.6 and me.intersects(g.body(e)):
			return true
	return g.boss.on and me.intersects(g.boss_box())

func extra(s: Dictionary, r: Dictionary) -> void:
	if r.ground:
		s.pos.x += g.belt_at(s.pos) / 60.0

func tick(f: int) -> void:
	run_speed = g.RUN
	jump_speed = g.jump_v
	goal.x = g.world_len + (400.0 if g.rules.mission != "escape" else 470.0)
	for k in g.keys:
		if k.on:
			goal.x = k.pos.x
			break
	var p: Vector2 = g.feet
	hold("down", false)
	for t in g.tunnels:
		if p.x > t[0] - 50 and p.x < t[1] + 14 and absf(p.y - t[2]) < 30:
			hold("accept", false)
			hold("c", false)
			var blocked: bool = g.foes.any(func(e): return e.pos.x > p.x and e.pos.x < p.x + 90)
			hold("down")
			axis_x(1)
			return
	for k in g.keys:
		if k.on and absf(k.pos.x - p.x) < 16.0 and g.on_ground and not g._under_roof():
			hold("accept", false)
			tap("jump", 24)
			return
	play_side(f)
	var bolt := false
	var shoot: bool = g.boss.on or g.pods.any(func(q): return q.on and not q.open and absf(q.pos.x - p.x) < 300)
	for e in g.foes:
		var d: Vector2 = g.body(e).get_center() - p - Vector2(0, -34)
		if d.length() < 290 and (absf(d.y) > 40 or e.kind == "turret" or g.rules.foes == "armor") and g.energy > 0.45 and e.cold <= 0.0:
			bolt = true
		if absf(d.y) < 60 and absf(d.x) < 480:
			shoot = true
			if g.on_ground and choice.d == 0:
				axis_x(signf(d.x) if signf(d.x) != g.face else 0.0)
	if g.boss.on and g.on_ground and g.face < 0:
		axis_x(1)
	hold("c", bolt)
	var armored: bool = g.rules.foes == "armor" and g.foes.any(func(e: Dictionary) -> bool: return e.kind == "robot" and absf(e.pos.x - p.x) < 290.0 and absf(e.pos.y - p.y) < 90.0)
	if armored and g.energy > 0.1 and g.rules.power != "freeze":
		hold("c")
		hold("accept", false)
		return
	hold("accept", shoot and not bolt and (g.rules.power != "charge" or g.charge < 1.0))
