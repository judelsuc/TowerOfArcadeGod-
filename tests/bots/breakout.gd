extends BotBase
## Calcule où retombe chaque balle et se place dessous, en visant une brique utile (et de la bonne couleur).

var target := 480.0

func tick(f: int) -> void:
	if g.balls.is_empty():
		return
	if g.balls.any(func(b: Dictionary) -> bool: return b.stuck):
		if f % 40 == 20:
			tap("accept")
		if g.balls.all(func(b: Dictionary) -> bool: return b.stuck):
			axis_x(0)
			return
	elif g.laser_t > 0.0 and f % 20 == 0:
		tap("accept")
	if f % 3 == 0:
		_choose(f)
	# Au doigt une partie du temps, au clavier le reste
	if f / 300 % 2 == 1:
		axis_x(0)
		if not mouse_down:
			button(true, Vector2(target, 450))
		move_mouse(Vector2(target, 450))
	else:
		if mouse_down:
			button(false)
		axis_x(0.0 if absf(target - g.paddle_x) < 8 else target - g.paddle_x)

func _choose(f: int) -> void:
	var first := INF
	for b in g.balls:
		if b.stuck:
			continue
		var l := _landing(b)
		if l.z < first:
			first = l.z
			target = l.x - _aim(b, l, f) * g.paddle_w / 2
	if first > 0.9 and g.laser_t > 0.0 and not g.bricks.is_empty():
		target = _prey(f, {}).rect.get_center().x + g.paddle_w / 2 - 12

## x et y du prochain contact avec une raquette, z = dans combien de temps.
func _landing(b: Dictionary) -> Vector3:
	var p: Vector2 = b.pos
	var v: Vector2 = b.vel * g.speed * (0.65 if g.slow_t > 0.0 else 1.0) * (1.3 if g.fast_t > 0.0 else 1.0)
	var t := 0.0
	var dt := 1.0 / 60.0
	while t < 4.0:
		t += dt
		if g.rules.ball == "moon":
			v.y += g.MOON_G * dt
		p += v * dt
		if g.rules.sides == "loop":
			p.x = g.L + fposmod(p.x - g.L, g.RIGHT - g.L)
		elif (p.x < g.L + 9 and v.x < 0) or (p.x > g.RIGHT - 9 and v.x > 0):
			v.x = -v.x
		if g.rules.sides == "bumper":
			for c: Vector2 in g.BUMPERS:
				if p.distance_to(c) < 29 and v.dot(p - c) < 0:
					v = (p - c).normalized() * v.length()
		if v.y > 0 and p.y >= g.PADDLE_Y - 9:
			return Vector3(p.x, p.y, t)
		if v.y < 0 and p.y < (g.TOP_Y if g.rules.paddle == "top" else g.TOP) + 9:
			if g.rules.paddle == "top":
				return Vector3(p.x, p.y, t)
			v.y = -v.y
	return Vector3(p.x, p.y, t)

func _prey(f: int, b: Dictionary) -> Dictionary:
	var left: Array = g.bricks.filter(func(br: Dictionary) -> bool: return g.rules.wall != "gems" or br.kind == "gem")
	if g.rules.ball == "paint" and not b.is_empty():
		var mine := left.filter(func(br: Dictionary) -> bool: return br.paint < 0 or br.paint != b.paint)
		left = mine if not mine.is_empty() else left
	return left[f / 600 % left.size()] if not left.is_empty() else {"rect": Rect2(480, 100, 1, 1)}

## Où toucher la raquette, de -0,8 à 0,8, pour renvoyer vers une brique. La raquette trouée impose un côté.
func _aim(b: Dictionary, l: Vector3, f: int) -> float:
	var to: Vector2 = _prey(f, b).rect.get_center()
	var a := clampf(atan2(to.x - l.x, absf(l.y - to.y)) / g._tilt(), -0.8, 0.8)
	if g.rules.paddle == "split":
		a = clampf(absf(a), 0.5, 0.75) * (1.0 if a >= 0.0 else -1.0)
		if l.x - a * g.paddle_w / 2 < g.L + g.paddle_w / 2:
			a = -absf(a)
		elif l.x - a * g.paddle_w / 2 > g.RIGHT - g.paddle_w / 2:
			a = absf(a)
	return a
