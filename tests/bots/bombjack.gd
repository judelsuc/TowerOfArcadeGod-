extends BotBase
## Imagine huit façons de bouger (gauche, droite, rien ; planer ou non), garde la meilleure vers la bombe visée.

var _plan := [0, false]
var _target := Vector2.INF
var _t := 0

func _sim(d: int, held: bool) -> float:
	var p: Vector2 = g.feet
	var v: Vector2 = g.vel
	var ground: bool = g.on_ground
	var best := INF
	var dt := 1.0 / 60.0
	for i in 70:
		v.x = move_toward(v.x, d * g.RUN, (3200.0 if ground else 2000.0) * dt)
		if held and ground and i == 1 and g.on_ground:
			v.y = -g.JUMP
		if not held and v.y < -g.JUMP * 0.45:
			v.y = -g.JUMP * 0.45
		if held and v.y > g.GLIDE - 40.0 and not ground:
			v.y = minf(v.y, g.GLIDE - g.gravity * dt)
		v.y = minf(v.y + g.gravity * dt, g.max_fall)
		var r: Dictionary = g.slide(p, v, g.hw, g.tall, dt)
		p = r.pos
		p.x = clampf(p.x, 14, 946)
		v = r.vel
		ground = r.ground
		if p.y - 52 < 30:
			p.y = 82
			v.y = maxf(v.y, 0)
		if g.gold <= 0.0 and g.invuln < i * dt and i < 55:
			for e in g.foes:
				var o: Rect2 = g.body(e)
				if e.wait < i * dt:
					o.position += e.vel * Vector2(1, 0 if e.kind == "mummy" else 1) * i * dt
				if g.box(p, g.hw, g.tall).grow(12).intersects(o):
					return 5000.0 - i * 20.0 + best
		var c := p + Vector2(0, -26)
		var m := Vector2(absf(c.x - _target.x), maxf(0.0, absf(c.y - _target.y) - 26.0)).length()
		best = minf(best, m + i * 1.2)
	return best

func tick(f: int) -> void:
	_t += 1
	if g.lit >= 0 and _t < 300:
		_target = g.bombs[g.lit].pos
	else:
		# La mèche résiste : prendre d'abord la plus proche.
		_target = Vector2.INF
		for b in g.bombs:
			if b.on and b.pos.distance_to(g.feet) < _target.distance_to(g.feet):
				_target = b.pos
		if _t > 420:
			var left: Array = g.bombs.filter(func(b): return b.on)
			_target = left[(_t / 200) % left.size()].pos
	if g.taken != _last:
		_last = g.taken
		_t = 0
	if f % 4 == 0:
		var best := INF
		for o in [[0, false], [-1, false], [1, false], [0, true], [-1, true], [1, true]]:
			var s := _sim(o[0], o[1])
			if s < best:
				best = s
				_plan = o
	axis_x(_plan[0])
	# Resté appuyé en touchant le sol : relâcher pour pouvoir rebondir.
	_stuck = _stuck + 1 if g.on_ground and _down.get(KEYS.jump, false) else 0
	hold("jump", _plan[1] and _stuck < 4)

var _stuck := 0
var _last := 0
