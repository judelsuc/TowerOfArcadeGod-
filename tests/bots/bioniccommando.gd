extends BotBase
## Court, se balance au-dessus des trous, grimpe sous les passerelles, tire sur les soldats.

func _floor_at(x: float) -> float:
	for w: Rect2 in g.walls:
		if x > w.position.x and x < w.end.x:
			return w.position.y
	return INF

## Où tomberait-on en lâchant maintenant ?
func _lands() -> bool:
	var p: Vector2 = g.feet
	var v: Vector2 = g.vel
	if g.arm == "hook":
		v.y -= 140.0
		if g.rules.arm == "elastic":
			v = Vector2(v.x * 1.25, v.y - 170.0)
	for i in 90:
		v.y += g.gravity / 60.0
		v.x = move_toward(v.x + g.gust / 60.0, minf(v.x + 60, 420), 700.0 / 60.0)
		var n := p + v / 60.0
		for w: Rect2 in g.walls:
			if n.x > w.position.x + 14 and n.x < w.end.x - 8 and p.y <= w.position.y and n.y >= w.position.y:
				return true
			if w.has_point(n):
				return false
		p = n
	return false

## Le grappin lancé d'ici toucherait-il une poutre ?
func _hits() -> bool:
	var h: Vector2 = g.feet + Vector2(0, -42)
	for q: Rect2 in g.plats:
		var up := h.y - q.end.y
		if q.size.y > 20 and up > 10 and up < 186 and h.x + up > q.position.x - 2 and h.x + up < q.end.x + 2:
			return true
	return false

func _medal_on(i: int) -> bool:
	return g.got < 5 and g.medals.any(func(m): return m.on and m.beam == i)

var _wait := 0

func tick(_f: int) -> void:
	_wait = maxi(0, _wait - 1)
	var p: Vector2 = g.feet
	hold("up", false)
	hold("down", false)
	if g.arm == "hook":
		if g.arm_dir.x == 0.0:
			hold("up")
			axis_x(0)
			return
		if _medal_on(g.hook_i):
			hold("up")
			axis_x(0)
			return
		axis_x(1 if g.vel.x > -30 else -1)
		var far: bool = _floor_at(g.tip.x + 180) == INF and _floor_at(g.tip.x + 90) == INF
		if g.vel.x > 0 and g.hook_t > 0.2 and p.x > g.tip.x and (_lands() or far and p.x > g.tip.x + 70):
			tap("accept")
			_wait = 6
		return
	for b in g.ebullets:
		var d: float = (b.pos.x - p.x) * g.face
		if d > 0 and d < 260 and g.arm == "none" and absf(b.pos.y - p.y + 34) < 14 and g.fire_cd <= 0.0 and _wait == 0:
			tap("b")
			_wait = 3
	for e in g.foes:
		var dx: float = (e.pos.x - p.x) * g.face
		if e.fly:
			if not e.dead and dx > 0 and dx < 560 and absf(e.pos.y - p.y + 34) < 15 and g.fire_cd <= 0.0 and _wait == 0:
				tap("b")
				_wait = 3
			continue
		if e.shield and not e.dead and absf(e.pos.y - p.y) < 20 and dx > 0 and dx < 420:
			if dx > 230:
				continue
			axis_x(0)
			hold("down")
			if g.arm == "none" and _wait == 0:
				tap("accept")
				_wait = 12
			return
		if not e.dead and absf(e.pos.y - p.y) < 20 and dx > 0 and dx < 380 and g.fire_cd <= 0.0 and _wait == 0:
			tap("b")
			_wait = 3
	if g.on_ground:
		# Passerelle au-dessus et mur devant : bras vers le haut.
		for q: Rect2 in g.plats:
			if q.size.y < 20 and p.y > q.position.y + 40 and q.end.x > p.x - 10 and q.position.x - p.x < 400:
				var x := q.position.x + 60
				if absf(x - p.x) > 12:
					axis_x(signf(x - p.x))
				else:
					axis_x(0)
					hold("up")
					if g.arm == "none" and _wait == 0:
						tap("accept")
						_wait = 20
				return
		axis_x(1)
		if g.plats.any(func(q: Rect2) -> bool: return absf(p.y - q.position.y) < 4 and p.x > q.position.x - 12 and p.x < q.end.x + 12):
			return
		if _floor_at(p.x + 14) > p.y + 200 and _floor_at(p.x + 60) > p.y + 200:
			axis_x(0)
			if g.foes.any(func(e): return e.fly and not e.dead and e.pos.x > p.x and e.pos.x < p.x + 330):
				return
			if g.arm == "none" and _wait == 0 and _hits():
				tap("accept")
				_wait = 20
	else:
		# Un bouclier attend en bas : ralentir en l'air pour ne pas tomber dessus.
		var held: bool = g.foes.any(func(e): return e.shield and not e.dead and e.pos.x > p.x and e.pos.x < p.x + 320)
		axis_x(-1 if held and g.vel.x > 120 and _floor_at(p.x - 14) < INF else 1)
		if g.arm == "none" and _wait == 0 and g.vel.y > -60 and not _lands() and _hits():
			tap("accept")
			_wait = 8
