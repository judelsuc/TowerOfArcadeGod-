extends BotBase
## Essaie plusieurs détours en l'air (aller vers xa, puis revenir à la toile), garde le plus payant,
## et fait les saltos que la durée du saut permet.

var _way := 480.0      # où aller maintenant
var _home := 480.0     # où retomber
var _spin := true      # assez loin des bombes pour tourner

func _air() -> float:
	var h: float = g.BED_Y - g.pos.y
	return (-g.vel.y + sqrt(maxf(0.0, g.vel.y * g.vel.y + 2.0 * g.grav * h))) / g.grav

## Point de chute : le milieu d'une toile, un morceau intact si elle est usée.
func _spots(at: float) -> Array:
	var out := []
	if g.rules.bed == "worn":
		for i in g.PANELS:
			if not g.holed(i, at):
				out.append([g.bed_x(0) + g.bed_w() * (i + 0.5 - g.PANELS / 2.0) / g.PANELS, 60.0 if g.wear[i] > 0.5 and g.wear[i] < 1.5 else 0.0])
	else:
		for i in g.bed_count():
			var dull := 900.0 if i == g.last_bed and g.rules.bed == "two" else 0.0
			out.append([g.bed_x(i, at), dull])
			if g.rules.bed == "two":
				out.append([g.bed_x(i, at) + (75.0 if i == 0 else -75.0), dull + 10.0])
	for o in out:  # ne pas retomber sous une bombe
		for t in g.toys:
			if t.kind == "bomb" and absf(t.home.x - o[0]) < 80.0:
				o[1] += 500.0
	return out

func _value(t: Dictionary) -> float:
	match t.kind:
		"bomb": return -900.0
		"star": return 320.0
		"duck": return 220.0
	return 120.0 if g.rules.sky != "color" else (260.0 if t.hue == g.want else -260.0)

func _try(via: float, home: float, air: float) -> float:
	var p: Vector2 = g.pos
	var v: Vector2 = g.vel
	var t := 0.0
	var gain := 0.0
	var taken := {}
	var dt := 1.0 / 30.0
	while t < air:
		var goal := via if t < air - absf(home - p.x) / 235.0 - 0.18 else home
		v.x = move_toward(v.x, (0.0 if absf(goal - p.x) < 12.0 else signf(goal - p.x)) * 250.0, 900.0 * dt)
		v.y += g.grav * dt
		p += (v + Vector2(g.wind(g.clock + t), 0)) * dt
		t += dt
		for i in g.toys.size():
			var q: Dictionary = g.toys[i]
			var at: Vector2 = g.toy_at(q, g.clock + t) + Vector2(0, g.FEET)
			var d := at.distance_to(p)
			if q.kind == "bomb":  # corps et tête, avec de la marge
				d = minf(d, at.distance_to(p + Vector2(0, -50))) - (46.0 if _spin else 12.0)
			if not taken.has(i) and d < 40.0 and not (q.kind == "bomb" and q.age + t < g.ARMED):
				taken[i] = true
				gain += _value(q)
		if g.rules.goal == "bell" and not taken.has("bell") and p.distance_to(Vector2(g.bell_x, g.BELL_Y + g.FEET)) < 55.0:
			taken["bell"] = true
			gain += 800.0
	return gain - (1000.0 if absf(p.x - home) > 32.0 else absf(p.x - home))

func _choose(air: float) -> float:
	var best := -INF
	for spot in _spots(g.clock + air):
		for i in 18:
			var via := lerpf(130.0, 830.0, i / 17.0)
			var s: float = _try(via, spot[0], air) - spot[1] - absf(via - g.pos.x) * 0.05
			if s > best:
				best = s
				_way = via
				_home = spot[0]
	return best

func tick(f: int) -> void:
	if g.crash_t > 0.0:
		axis_x(0)
		hold("accept", false)
		return
	var air := _air()
	if f % 5 == 0 and air > 0.12:
		_spin = g.rules.sky != "bombs" or absf(g.turned) > 0.3 or g.vel.y < 0.0
		if _choose(air) < -300.0 and _spin and g.rules.sky == "bombs" and absf(g.turned) < 0.3:
			_spin = false
			_choose(air)
	var goal := _way if air > absf(_home - g.pos.x) / 235.0 + 0.18 else _home
	axis_x(0.0 if absf(goal - g.pos.x) < 12.0 else signf(goal - g.pos.x))
	_flip(air)

func _flip(air: float) -> void:
	var n := 0
	while 0.25 + 0.76 * (n + 1) < 2.0 * g.bounce * g.spring / g.grav - 0.15:
		n += 1
	n = mini(n, 3)
	if g.rules.show == "jury":
		n = mini(n, g.ask)
	if not _spin:
		n = 0
	while n > 0 and absf(g.turned) < (n - 1) * TAU + 0.5 and (n * TAU - absf(g.turned)) / 8.4 + 0.25 > air:
		n -= 1
	var left: float = n * TAU - absf(g.turned)
	hold("accept", left > 0.95 and (absf(g.turned) > 0.3 or air > 0.3 + left / 8.4))
