extends "res://tests/bots/platformer.gd"
## Fuit ce qui le suit, saute les pièges, casse les murs avec ce qu'il a, descend (ou remonte) les échelles.

const WHIP := 88.0

func shelves(_t: float) -> Array:
	return []

func mind(_s: Dictionary, _dx: int, _h: bool, _p: bool) -> void:
	pass

func _pace(n: Dictionary) -> void:
	var s: Dictionary = g.slide(n.pos, Vector2(n.v, 10), 10, 40, DT)
	if s.wall != 0 or absf(s.pos.x - n.home) > 80:
		n.v = absf(n.v) * (1.0 if n.home > s.pos.x else -1.0)
	n.pos.x = s.pos.x

func danger(s: Dictionary) -> bool:
	var t: float = s.f * DT
	var me: Rect2 = g.box(s.pos)
	for i in g.keys.size():
		if not s.won & (1 << i) and me.grow(7).has_point(g.keys[i]):
			s.won |= 1 << i
			s.cost -= 260.0
	for b: Rect2 in g.beds:
		if me.grow(-2).intersects(b.grow(-4)):
			return true
	if g.ball.on and me.intersects(Rect2(g.ball.pos + Vector2(g.ball.v * t - 26, -26), Vector2(60, 60))):
		return true
	for b in g.balls:
		if t > b.wait - 0.1 and me.intersects(Rect2(b.pos + Vector2(b.dir * b.v * maxf(0.0, t - maxf(0.0, b.wait)), 0) - Vector2(28, 26), Vector2(56, 60))):
			return true
	if not g.mummy.is_empty() and g.mummy.stun < t:
		var to: float = g.walked(s.pos)
		var m: Vector2 = g.walk_at(move_toward(g.mummy.u, to, 98.0 * t))
		if g.mummy.u > 0.0 and me.grow(5).intersects(g.box(m, 9, 44)):
			return true
	for p in g.pops:
		if me.grow(2).intersects(p.rect) and (g.pop_out(p, t) or p.t <= 0.0 and s.ground):
			return true
	for i in g.bats.size():
		var b: Dictionary = g.bats[i]
		if b.dead or s.won & (1 << (i + 20)):
			continue
		var p: Vector2 = g.bat_at(b, g.clock + t)
		if not me.grow(4).has_point(p):
			continue
		if g.rules.arms == "hat" and s.vel.y > 0.0 and absf(p.x - s.pos.x) < 20 and s.pos.y < p.y + 6:
			s.vel.y = -380.0
			s.won |= 1 << (i + 20)
		else:
			return true
	for i in _paths.size():
		if s.won & (1 << (i + 8)):
			continue
		var p: Vector2 = _paths[i][1][mini(s.f / 2, _paths[i][1].size() - 1)]
		if not me.grow(3).intersects(g.box(p, 9, 40)):
			continue
		if g.rules.arms == "hat" and s.vel.y > 0.0 and s.pos.y < p.y - 20:
			s.vel.y = -380.0
			s.won |= 1 << (i + 8)
			s.cost -= 30.0
		else:
			return true
	for a in g.darts:
		if me.grow(4).has_point(a.pos + Vector2(a.v * t, 0)):
			return true
	for i in g.idols:
		if i.t > 0.0 and t > i.t and me.grow(4).has_point(i.pos + Vector2(i.dir * (20 + 260.0 * (t - i.t)), 0)):
			return true
	for b in g.bombs:
		if absf(b.t - t) < 0.1 and s.pos.distance_to(_bomb_at(b, t)) < g.BLAST + 12:
			return true
	return _beast(s, me, t)

## Une bombe lancée roule, freine et s'arrête contre un mur.
func _bomb_at(b: Dictionary, t: float) -> Vector2:
	if b.v == 0.0:
		return b.pos
	var k := minf(t, absf(b.v) / 150.0)
	var x: float = b.pos.x + b.v * k - signf(b.v) * 75.0 * k * k
	for r: Rect2 in g.rubble:
		if absf(r.end.y - b.pos.y) < 30 and (r.get_center().x - b.pos.x) * b.v > 0:
			x = minf(x, r.position.x - 8) if b.v > 0 else maxf(x, r.end.x + 8)
	return Vector2(x, b.pos.y)

func _beast(s: Dictionary, me: Rect2, t: float) -> bool:
	var b: Dictionary = g.boss
	if b.is_empty() or b.hp <= 0:
		return false
	var p: Vector2 = b.pos
	var away := 0.0
	if b.state == "aim":
		away = maxf(0.0, t - b.t)
	elif b.state == "run":
		away = t
	p.x += b.dir * 290.0 * away
	if not me.grow(4).intersects(g.box(p, 20, 56)):
		return false
	if b.state == "stun" and b.t > t:
		if g.rules.arms == "hat" and s.vel.y > 0.0 and s.pos.y < p.y - 32 and not s.won & 128:
			s.vel.y = -400.0
			s.won |= 128
			s.cost -= 300.0
		return false
	return true

func tick(_f: int) -> void:
	jump_name = "b"
	leap = g.JUMP
	run_speed = g.RUN
	horizon = 84
	if g.rules.light == "oil":
		run_speed += 15.0
		grip = 600.0
		slip = 260.0
	var p: Vector2 = g.feet
	var st := clampi(roundi((p.y - g.TOP) / g.STOREY), 0, g.STOREYS - 1)
	var l := {}
	if g.idol and st > 0:
		l = g.ladders[st - 1]
	elif not g.idol and st < g.STOREYS - 1 and not g.keys.any(func(k: Vector2) -> bool: return absf(k.y + 88 - g.floor_y(st)) < 20):
		l = g.ladders[st]
	if g.climbing or (not l.is_empty() and absf(p.x - l.x) < 11 and g.on_ground):
		axis_x(0)
		hold("b", false)
		hold("up" if g.idol else "down")
		_n = 999
		return
	hold("down", false)
	hold("up", false)
	with_y = false
	target = Vector2(l.x if not l.is_empty() else (90.0 if g.idol else g.chest.x), p.y)
	for k in g.keys:
		if absf(k.y + 88 - g.floor_y(st)) < 20:
			target = k + Vector2(0, 20)
			with_y = absf(k.x - p.x) < 120
	var d := signf(target.x - p.x)
	if not g.bombs.is_empty() and (g.boss.is_empty() or st < g.STOREYS - 1):
		target = Vector2(_bomb_at(g.bombs[0], g.bombs[0].t).x - d * 130.0, p.y)
	if not g.boss.is_empty() and g.boss.hp > 0 and st == g.STOREYS - 1 and absf(g.boss.pos.x - p.x) < 440:
		_duel(p)
	_strike(p, d)
	if _n >= mini(redo, plan.size()) * slice:
		foresee(g.natives.filter(func(n: Dictionary) -> bool: return not n.dead and absf(n.pos.y - p.y) < 90 and absf(n.pos.x - p.x) < 400), _pace)
	plan_moves()
	play_moves()

func _strike(p: Vector2, d: float) -> void:
	var arm: String = g.rules.arms
	for r: Rect2 in g.rubble:
		var dx := (r.get_center().x - p.x) * d
		if absf(r.end.y - p.y) > 40 or dx < 0 or dx > (70.0 if arm != "bombs" else 190.0) or int(d) != g.face:
			continue
		if arm == "whip":
			tap("accept")
		elif g.bombs.is_empty() and g.dynamite > 0 and g.on_ground and dx < 190:
			tap("accept" if arm == "bombs" else "c")
	var foes: Array = []
	for n in g.natives:
		if not n.dead:
			foes.append(n.pos + Vector2(0, -20))
	for b in g.bats:
		if not b.dead:
			foes.append(g.bat_at(b, g.clock + 0.15))
	if not g.mummy.is_empty() and g.mummy.stun <= 0.0 and g.mummy.u > 0.0:
		foes.append(g.walk_at(g.mummy.u) + Vector2(0, -20))
	if not g.boss.is_empty() and g.boss.hp > 0 and g.boss.state == "stun" and g.boss.hit <= 0.0:
		foes.append(g.boss.pos + Vector2(0, -25))
	for q: Vector2 in foes:
		var dx: float = (q.x - p.x) * g.face
		if dx < 0 or g.shot_cd > 0.0 or absf(q.y - p.y + 26) > (26.0 if arm != "whip" else 34.0):
			continue
		if arm == "whip" and dx < WHIP or arm == "gun" and g.ammo > 0 and dx < 260:
			tap("accept")
		elif arm == "bombs" and dx > 60 and dx < 230 and g.bombs.is_empty() and g.dynamite > 1 and g.on_ground:
			tap("accept")

func _duel(p: Vector2) -> void:
	var b: Dictionary = g.boss
	var side := signf(p.x - b.pos.x)
	var far := 240.0
	if b.state == "stun":
		far = {"whip": 66.0, "hat": 0.0, "bombs": 120.0, "gun": 180.0}[g.rules.arms]
		if g.rules.arms == "gun" and g.ammo == 0 and absf(p.x - b.pos.x) < 75 and g.bombs.is_empty():
			tap("c")
	target = Vector2(clampf(b.pos.x + side * far, 70, g.W - 70), p.y)
	# se retourner vers lui
	if b.state == "stun" and g.rules.arms != "hat" and absf(target.x - p.x) < 20 and int(-side) != g.face:
		target.x -= side * 30.0
