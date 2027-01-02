extends "res://tests/bots/platformer.gd"
## Marche sur les pics, attend les lames, pare ou esquive les gardes puis riposte, ramasse ce qu'il faut.

func shelves(_t: float) -> Array:
	return []

func mind(s: Dictionary, _dx: int, held: bool, press: bool) -> void:
	if s.ground:
		s.air = 1
		s.hover = 0.7
	elif press and g.rules.power == "double" and s.air > 0 and s.coy <= 0.0:
		s.air = 0
		s.vel.y = -g.leap * 0.85
	elif g.rules.power == "feather" and held and s.hover > 0.0 and s.vel.y > 0.0:
		s.hover -= DT
		s.vel.y = 30.0 - g.gravity * DT

func danger(s: Dictionary) -> bool:
	var t: float = s.f * DT
	if s.pos.y > 590.0:
		return true
	var me: Rect2 = g.box(s.pos)
	for i in g.gems.size():
		if not s.won & (1 << i) and me.grow(9).has_point(g.gems[i]):
			s.won |= 1 << i
			s.cost -= 260.0
	for b in g.blades:
		if absf(b.x - s.pos.x) < g.hw + 12 and s.pos.y > b.y - 140 and (g.blade_closed(b, t) or g.blade_closed(b, t + 0.05)):
			return true
	for k in g.spikes:
		if s.ground and absf(s.vel.x) > g.WALK + 5 and k.rect.grow(6).intersects(me):
			return true
	for q in g.tiles:
		if q.t >= 0.0 and q.vy == 0.0 and t > q.t and s.ground and absf(s.pos.y - q.rect.position.y) < 2 and absf(s.pos.x - q.rect.get_center().x) < 27 + g.hw:
			return true
	for a in g.arrows:
		if not a.mine and me.grow(5).has_point(a.pos + Vector2(a.v * t, 0)):
			return true
	return false

func tick(_f: int) -> void:
	leap = g.leap
	horizon = 84 if g.rules.power in ["none", "armor"] else 130
	run_speed = g.speed
	air_speed = g.speed
	keep = true
	grip = 3200.0
	slip = 3200.0
	if g.rules.light == "marble":
		run_speed += 15.0
		grip = 560.0
		slip = 240.0
	var p: Vector2 = g.feet
	for k in g.spikes:
		var dx: float = k.rect.get_center().x - p.x
		if dx > -62 and dx < 100 and absf(k.rect.end.y - p.y) < 20 and g.on_ground:
			run_speed = g.WALK
			grip = 3200.0
			slip = 3200.0
	hold("c", run_speed == g.WALK)
	if _duel(p):
		_n = 999
		return
	hold("down", false)
	target = Vector2(g.world_len + 400.0, p.y)
	with_y = false
	if g.rules.goal == "hour" or g.got < g.need:
		var best := INF
		for m: Vector2 in g.gems:
			if _shun.get(m, 0) > _frame or g.rules.goal == "hour" and m.x < p.x - 60.0:
				continue
			var d := absf(m.x - p.x) + (200.0 if m.x < p.x else 0.0)
			if d < best:
				best = d
				target = m + Vector2(0, 30)
				with_y = absf(m.x - p.x) < 130.0
		if best < INF and _n >= mini(redo, plan.size()) * slice:
			_near = 0 if g.gems.size() != _left else _near + 1
			_left = g.gems.size()
			if _near > 20 and best < 300.0:
				_shun[target - Vector2(0, 30)] = _frame + 500
				_near = 0
	for q in g.gates:
		var d: float = q.rect.position.x - p.x
		if q.open <= 0.0 and d > -10 and d < 290 and target.x > q.rect.position.x:
			target = Vector2(q.plate.get_center().x, p.y)
			with_y = false
	plan_moves()
	play_moves()

## Un garde tout près : on ne court plus, on se bat.
func _duel(p: Vector2) -> bool:
	for e in g.guards:
		var dx: float = e.pos.x - p.x
		var gap := absf(dx)
		if e.hp <= 0 or gap > 150 or absf(e.pos.y - p.y) > 40 or dx < 0 and target.x > p.x and gap > 60:
			continue
		hold("jump", false)
		if g.rules.light == "marble":
			hold("c")  # à petits pas, on ne glisse pas
		var to := signf(dx)
		match g.rules.foes:
			"archers":
				var coming: bool = g.arrows.any(func(a: Dictionary) -> bool: return not a.mine and a.v * to < 0 and absf(a.pos.x - p.x) < 75)
				hold("down", coming and g.face == int(to))
				axis_x(to if gap > 54 and not coming or g.face != int(to) else 0.0)
				if gap < 60 and not coming and g.atk_cd <= 0.0 and g.face == int(to) and not _down.get(KEYS.down, false):
					tap("accept")
			"giants":
				if e.state == "stun" and e.t > 0.1:
					axis_x(to if gap > 56 or g.face != int(to) else 0.0)
					if gap < 62 and g.face == int(to) and g.atk_cd <= 0.0:
						tap("accept")
				elif e.state == "aim":
					axis_x(-to if gap < 112 else 0.0)
				else:
					axis_x(to if gap > 62 and e.t < 0.25 else (-to if gap < 60 else 0.0))
			_:
				hold("down", e.state == "aim" and g.face == int(to))
				axis_x(to if gap > 58 and e.state != "aim" or g.face != int(to) else 0.0)
				if e.state == "stun" and g.atk_cd <= 0.0 and not _down.get(KEYS.down, false):
					tap("accept")
		return true
	return false
