extends StyleBase
## SkiFree : on descend une piste, on passe les portes, on saute, et le yéti finit par se montrer.

const INFO := {
	"title": "Yéti y es-tu ?",
	"title_en": "Yeti or Not",
	"fr": "Flèches : tourner (Bas : foncer, Haut : freiner)   Espace : sauter",
	"en": "Arrows: turn (Down: tuck, Up: brake)   Space: jump",
	"goal_fr": "Atteins l'arrivée à temps et évite les arbres : ce qui te suit a faim !",
	"goal_en": "Reach the finish in time and dodge the trees: what follows you is hungry!",
}

const RULES := {
	"aim": [["down", "", ""], ["gates", "slalom : passe une porte sur deux", "slalom: clear at least half the gates"], ["flips", "trois vrilles aux tremplins", "land three spins off the ramps"], ["rival", "arrive avant le champion", "beat the champion to the finish"]],
	"beast": [["yeti", "", ""], ["avalanche", "pas de yéti : une avalanche !", "no yeti: an avalanche!"], ["ambush", "yétis en embuscade", "yetis ambush you from the woods"], ["clock", "pas de yéti, mais chrono serré", "no yeti, but a tight clock"]],
	"snow": [["packed", "", ""], ["ice", "piste verglacée", "icy slope"], ["fog", "brouillard épais", "thick fog"]],
	"gear": [["skis", "", ""], ["board", "snowboard : jamais tout droit", "snowboard: never goes straight"], ["cast", "2 vies, 4 portes de suite en rendent une", "2 lives, 4 gates in a row give one back"]],
}
const SPINS := 3
const RIVAL_V := 290.0
const AMBUSH_V := 175.0
const PW := 960.0
const PH := 540.0
const T := 48.0
const PY := 150.0
const CRUISE := 290.0
const TUCK := 405.0
const YETI := 325.0
const LIVES := 4
## tuile du haut, tuile du bas (0 = une seule), rayon de choc, hauteur à franchir
const OB := {
	"pine": [6, 18, 15.0, 90.0], "dead": [7, 19, 13.0, 90.0], "bush": [30, 0, 15.0, 22.0], "log": [31, 0, 15.0, 12.0], "stump": [47, 0, 17.0, 14.0],
	"rock": [81, 0, 17.0, 14.0], "snowman": [69, 0, 15.0, 24.0], "net": [10, 0, 18.0, 18.0],
}

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var time := 0.0
var time_left := 90.0
var length := 18000.0
var p := Vector2(480, 0)
var v := Vector2(0, 200)
var z := 0.0
var vz := 0.0
var spin := 0.0
var spun := 0.0
var fall := 0.0
var inv := 0.0
var boost := 0.0
var lives := LIVES
var gates_ok := 0
var combo := 0
var yeti := -1.0
var yeti_x := 480.0
var yeti_on := false
var eaten := 0.0
var edge_l: Array = []
var edge_r: Array = []
var obs: Array = []
var gates: Array = []
var ramps: Array = []
var lifts: Array = []
var skiers: Array = []
var trail: Array = []
var flakes: Array = []

var rules: Dictionary = {}
var lean := 1.0               # côté où glisse le snowboard
var spins := 0
var rival := 200.0
var hunters: Array = []       # yétis embusqués : {x, y, dir, on}

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rng.seed = data.seed + 8585
	length = float(data.params.get("sk_dist", 4000.0)) * 4.6
	rules = data.params.rules
	time_left = length / (215.0 if rules.beast != "clock" else 262.0)
	if rules.gear == "cast":
		lives = 2
	elif rules.snow == "ice":
		lives = 5
	var rows := int(length / T) + 24
	edge_l = _edge(rows, 5, 2, 7, [24, 37, 50], [14, 25, 12], 1)
	edge_r = _edge(rows, 14, 12, 17, [15, 28, 17], [29, 40, 51], 4)
	p.x = 480.0
	_fill(rows)
	if rules.beast == "ambush":
		var y := 1600.0
		while y < length - 700.0:
			var dir := -1.0 if rng.randf() < 0.5 else 1.0
			hunters.append({"x": left_at(y) - 30.0 if dir > 0.0 else right_at(y) + 30.0, "y": y, "dir": dir, "on": false})
			y += rng.randf_range(900, 1500)
	for i in 60:
		flakes.append(Vector3(rng.randf() * PW, rng.randf() * PH, rng.randf_range(0.5, 1.2)))

## Bord de piste : une colonne et une tuile par rangée, avec des virages raccordés.
func _edge(rows: int, start: int, lo: int, hi: int, right: Array, left: Array, straight: int) -> Array:
	var out: Array = []
	var c := start
	while out.size() < rows + 6:
		for i in rng.randi_range(3, 9) if out.size() > 0 else 12:
			out.append([c, straight])
		var s := rng.randi_range(1, 3) * (1 if rng.randf() < 0.5 else -1)
		if c + s < lo or c + s > hi:
			s = -s
		s = clampi(c + s, lo, hi) - c
		if s == 0:
			continue
		var t: Array = right if s > 0 else left
		for i in absi(s) + 1:
			out.append([c + i * signi(s), t[0] if i == 0 else (t[2] if i == absi(s) else t[1])])
		c += s
	return out

func left_at(y: float) -> float:
	return (edge_l[clampi(int(y / T) + 4, 0, edge_l.size() - 1)][0] + 0.7) * T

func right_at(y: float) -> float:
	return (edge_r[clampi(int(y / T) + 4, 0, edge_r.size() - 1)][0] + 0.3) * T

func _fill(rows: int) -> void:
	# portes le long de la piste
	var y := 900.0
	var gx := 480.0
	while y < length - 500.0:
		var a := left_at(y) + 95.0
		var b := right_at(y) - 95.0
		gx = clampf(gx + rng.randf_range(-190, 190), a, b)
		gates.append({"x": gx, "y": y, "st": 0})
		y += rng.randf_range(620, 860)
	y = 2300.0
	while y < length - 900.0:
		if not _near_gate(y, 190.0):
			ramps.append({"x": clampf(480.0 + rng.randf_range(-130, 130), left_at(y) + 80.0, right_at(y) - 80.0), "y": y})
			y += rng.randf_range(1500, 2400)
		else:
			y += 100.0
	y = 1500.0
	while y < length - 400.0:
		lifts.append({"y": y, "o": rng.randf() * 400.0})
		y += rng.randf_range(2600, 3800)
	# hors-piste : forêt ; piste : obstacles isolés, toujours contournables
	for r in range(-4, rows):
		var ry := r * T + 24.0
		for c in 20:
			var x := c * T + 24.0
			if x < left_at(ry) - 40.0 or x > right_at(ry) + 40.0:
				if rng.randf() < 0.2 and not _taken(x, ry, 40.0):
					obs.append({"k": ["pine", "pine", "pine", "bush", "bush", "dead", "log", "stump", "rock", "snowman"][rng.randi_range(0, 9)], "x": x, "y": ry})
	y = 750.0
	var row := 0
	while y < length - 350.0:
		var x := rng.randf_range(left_at(y) + 30.0, right_at(y) - 30.0)
		# un obstacle sur quatre barre la ligne droite : se laisser glisser ne suffit pas
		row += 1
		if row % 4 == 0:
			x = 480.0
		var ok := true
		for g in gates:
			ok = ok and not (absf(g.y - y) < 230.0 and absf(g.x - x) < 120.0)
		for q in ramps:
			ok = ok and not (y > q.y - 200.0 and y < q.y + 680.0 and absf(q.x - x) < 130.0)
		if ok:
			obs.append({"k": ["pine", "bush", "log", "stump", "rock", "rock", "log", "snowman", "net"][rng.randi_range(0, 8)], "x": x, "y": y})
		y += rng.randf_range(130, 260) * lerpf(1.15, 0.8, y / length)
	y = 1700.0
	while y < length - 900.0:
		skiers.append({"x": 480.0, "y": y, "v": rng.randf_range(120, 170), "t": rng.randf() * 6.0, "on": false})
		y += rng.randf_range(1300, 2300)
	obs.sort_custom(func(a, b): return a.y < b.y)

func _near_gate(y: float, d: float) -> bool:
	return gates.any(func(g): return absf(g.y - y) < d)

func _taken(x: float, y: float, d: float) -> bool:
	for i in range(obs.size() - 1, maxi(-1, obs.size() - 26), -1):
		if absf(obs[i].x - x) < d and absf(obs[i].y - y) < d * 1.4:
			return true
	return false

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	for i in flakes.size():
		var f: Vector3 = flakes[i]
		f.y = fposmod(f.y + (60.0 * f.z - v.y * 0.6 * f.z) * delta, PH)
		f.x = fposmod(f.x + (25.0 * sin(time + i) - 20.0) * delta, PW)
		flakes[i] = f
	for s in skiers:
		s.on = s.on or s.y - p.y < 420.0
		if s.on and s.y > p.y - 500.0:
			s.t += delta
			s.y += s.v * delta
			s.x = lerpf(s.x, clampf(480.0 + sin(s.t * 1.1) * 170.0, left_at(s.y) + 40.0, right_at(s.y) - 40.0), 2.0 * delta)
	if finished:
		if eaten > 0.0:
			eaten += delta
		elif p.y > length:
			v = v.move_toward(Vector2.ZERO, 330.0 * delta)
			p += v * delta
		return
	time_left -= delta
	inv = maxf(0.0, inv - delta)
	boost = maxf(0.0, boost - delta)
	if fall > 0.0:
		fall -= delta
		v = v.move_toward(Vector2.ZERO, 700.0 * delta)
		p += v * delta
		if fall <= 0.0:
			inv = 1.5
			v = Vector2(0, 120)
			p.x = clampf(p.x, left_at(p.y) + 30.0, right_at(p.y) - 30.0)
	else:
		_ski(delta)
		_collide()
	if rules.beast in ["yeti", "avalanche"]:
		_yeti(delta)
	_hunters(delta)
	if rules.aim == "rival":
		rival += RIVAL_V * minf(1.0, 0.4 + time * 0.3) * delta
	if finished:
		return
	if p.y >= length and not aim_ok():
		finished = true
		fx.popup(Vector2(PW / 2, 230), {"gates": ["PAS ASSEZ DE PORTES", "NOT ENOUGH GATES"], "flips": ["PAS ASSEZ DE VRILLES", "NOT ENOUGH SPINS"], "rival": ["BATTU !", "BEATEN!"]}[rules.aim][0 if SaveSystem.lang == "fr" else 1], Color("e2333a"), 24)
		level_lost.emit()
	elif p.y >= length:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10 + gates_ok * 20)
		for i in 6:
			fx.burst(Vector2(150 + i * 130, 120), Color.from_hsv(i / 6.0, 0.7, 1.0), 14)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func aim_ok() -> bool:
	match rules.aim:
		"gates":
			return gates_ok * 2 >= gates.size()
		"flips":
			return spins >= SPINS
		"rival":
			return rival < length
	return true

## Yétis embusqués : ils sortent du bois et traversent la piste.
func _hunters(delta: float) -> void:
	for h in hunters:
		if not h.on and h.y - p.y < 330.0:
			h.on = true
			Sfx.play("error", 0.6)
		if h.on and h.y > p.y - 300.0:
			h.x += h.dir * AMBUSH_V * delta
			if inv <= 0.0 and fall <= 0.0 and not finished and z < 40.0 and absf(h.y - p.y) < 24.0 and absf(h.x - p.x) < 36.0:
				_crash()

func _ski(delta: float) -> void:
	var dir := Input.get_axis("ui_left", "ui_right")
	if z > 0.0 or vz > 0.0:
		vz -= 620.0 * delta
		z += vz * delta
		if dir != 0.0 and vz > -150.0 and spun >= 0.0:
			spin += dir * delta * 9.0
			spun += delta * 9.0
		p.x += v.x * 0.5 * delta
		p.y += v.y * delta
		if z <= 0.0:
			z = 0.0
			vz = 0.0
			Sfx.play("skid")
			fx.puff(scr(p), Color(1, 1, 1, 0.9), 8)
			var tours := int(spun / TAU + 0.35)
			if tours > 0:
				GameManager.add_score(tours * 150)
				spins += tours
				fx.popup(scr(p) + Vector2(0, -60), "%d° +%d" % [tours * 360, tours * 150], Color("ff8a2e"), 18)
				boost = 1.0
			spin = 0.0
			spun = 0.0
		return
	var want := CRUISE
	if Input.is_action_pressed("ui_down"):
		want = TUCK
	elif Input.is_action_pressed("ui_up"):
		want = 130.0
	var off := p.x < left_at(p.y) or p.x > right_at(p.y)
	if off:
		want *= 0.62
	if boost > 0.0:
		want += 70.0
	want -= absf(v.x) * 0.12
	v.y = move_toward(v.y, want, (260.0 if want > v.y else 420.0) * delta)
	var side := dir * 285.0
	if rules.gear == "board":
		# la planche part toujours d'un côté : il faut changer de carre sans cesse
		lean = signf(dir) if dir != 0.0 else lean
		side = lean * (285.0 if dir != 0.0 else 150.0)
	v.x = move_toward(v.x, side, (430.0 if rules.snow == "ice" else 1050.0) * delta)
	p += v * delta
	p.x = clampf(p.x, 20.0, PW - 20.0)
	trail.append(p)
	if trail.size() > 60:
		trail.pop_front()
	if absf(v.x) > 200.0 and int(time * 30.0) % 3 == 0:
		fx.puff(scr(p) + Vector2(-signf(v.x) * 12.0, 6), Color(1, 1, 1, 0.8), 1)
	if Input.is_action_just_pressed("ui_accept"):
		Sfx.play("jump")
		vz = 260.0
		z = 1.0
		spun = -1.0 # un petit saut ne permet pas de figure

func _collide() -> void:
	for g in gates:
		if g.st == 0 and p.y >= g.y:
			if p.y - g.y < 60.0 and absf(p.x - g.x) < 74.0:
				g.st = 1
				gates_ok += 1
				combo += 1
				if rules.gear == "cast" and combo % 4 == 0 and lives < LIVES:
					lives += 1
					Sfx.play("life")
					fx.popup(scr(p) + Vector2(0, -90), "+1 VIE" if SaveSystem.lang == "fr" else "+1 LIFE", Color("7dff8a"), 20)
				boost = 1.2
				GameManager.add_score(40 + mini(combo, 8) * 10)
				fx.popup(scr(p) + Vector2(0, -60), "+%d" % (40 + mini(combo, 8) * 10), Color("2f9bff"), 18)
				Sfx.play("coin")
				fx.burst(scr(Vector2(g.x - 74, g.y)), Color("ff5a4e"), 6)
				fx.burst(scr(Vector2(g.x + 74, g.y)), Color("2f9bff"), 6)
			else:
				g.st = 2
				combo = 0
	if z <= 0.0:
		for r in ramps:
			if absf(p.x - r.x) < 58.0 and absf(p.y - r.y) < 20.0:
				z = 2.0
				vz = 420.0
				spun = 0.0
				v.y = maxf(v.y, 380.0)
				fx.puff(scr(p), Color(1, 1, 1, 0.9), 6)
				return
	if inv > 0.0:
		return
	for o in obs:
		if o.y < p.y - 40.0:
			continue
		if o.y > p.y + 40.0:
			break
		if absf(o.y - 4.0 - p.y) < 13.0 and absf(o.x - p.x) < OB[o.k][2] + 9.0 and z < OB[o.k][3]:
			_crash()
			return
	for s in skiers:
		if absf(s.y - p.y) < 18.0 and absf(s.x - p.x) < 28.0 and z < 40.0 and not s.has("hit"):
			# simple bousculade : on perd de la vitesse, l'autre s'écarte
			s.hit = true
			var away := 1.0 if p.x >= s.x else -1.0
			v = Vector2(away * 240.0, 110)
			s.v = 90.0
			boost = 0.0
			fx.shake(5.0)
			fx.puff(scr(p), Color(1, 1, 1, 0.9), 8)
			fx.popup(scr(p) + Vector2(0, -60), "PARDON !" if SaveSystem.lang == "fr" else "SORRY!", Color("8a4fd0"), 14)
			return

func _crash() -> void:
	lives -= 1
	combo = 0
	fall = 1.15
	z = 0.0
	vz = 0.0
	spin = 0.0
	spun = 0.0
	boost = 0.0
	v = Vector2(v.x * 0.3, 130)
	Sfx.play("hit")
	fx.shake(9.0)
	fx.puff(scr(p), Color(1, 1, 1, 0.95), 16)
	fx.burst(scr(p), Color.WHITE, 18, 200.0, 6.0)
	if lives <= 0:
		finished = true
		level_lost.emit()

func _yeti(delta: float) -> void:
	if not yeti_on:
		if p.y > length * (0.3 if rules.beast == "yeti" else 0.06):
			yeti_on = true
			yeti = p.y - 760.0
			yeti_x = p.x
			fx.popup(Vector2(PW / 2, 230), ("LE YÉTI ARRIVE !" if SaveSystem.lang == "fr" else "THE YETI IS COMING!") if rules.beast == "yeti" else ("AVALANCHE !" if SaveSystem.lang == "fr" else "AVALANCHE!"), Color("e2333a"), 26)
		return
	var slide: bool = rules.beast == "avalanche"
	yeti = maxf(yeti + (312.0 if slide else YETI) * delta, p.y - (520.0 if slide else 640.0))
	yeti_x = move_toward(yeti_x, p.x, 190.0 * delta)
	if p.y - yeti < 30.0 and (slide or z < 40.0 and absf(yeti_x - p.x) < 44.0):
		finished = true
		eaten = 0.01
		fx.shake(12.0)
		fx.puff(scr(p), Color(1, 1, 1, 0.95), 18)
		level_lost.emit()
	elif yeti > p.y + 10.0:
		yeti = p.y + 10.0

# ---------------------------------------------------------------- dessin

func scr(w: Vector2) -> Vector2:
	return Vector2(w.x, w.y - cam())

func cam() -> float:
	return p.y - PY

func _tile(i: int, at: Vector2, size := T, mod := Color.WHITE) -> void:
	draw_texture_rect_region(Sprites.tex("res://assets/sprites/ski/tiles.png"), Rect2(at, Vector2(size, size)), Rect2(i % 12 * 16, i / 12 * 16, 16, 16), mod)

func _draw() -> void:
	draw_set_transform(fx.offset)
	var cy := roundf(cam())
	var r0 := int(floorf(cy / T))
	for r in range(r0 - 1, r0 + 13):
		var e := clampi(r + 4, 0, edge_l.size() - 1)
		var l: Array = edge_l[e]
		var g: Array = edge_r[e]
		for c in 20:
			var h := absi((r * 7349 + c * 9151) ^ (r * c)) % 23
			var t: int = [0, 0, 5, 13, 16, 49, 52][h % 7] if h < 14 else 0
			if c == l[0]:
				t = l[1]
			elif c == g[0]:
				t = g[1]
			elif c > l[0] and c < g[0]:
				t = [3, 26, 27, 38, 39][h % 5] if h < 9 else 2
			_tile(t, Vector2(c * T, r * T - cy))
	_draw_marks(cy)
	var items: Array = []
	for o in obs:
		var y: float = o.y - cy
		if y > -40.0 and y < PH + 110.0:
			items.append([o.y, "o", o])
	for s in skiers:
		items.append([s.y, "s", s])
	for g in gates:
		items.append([g.y, "g", g])
	if eaten <= 0.0:
		items.append([p.y, "me", null])
	if rules.aim == "rival":
		items.append([rival, "r", null])
	for h in hunters:
		if h.on:
			items.append([h.y, "h", h])
	if yeti_on:
		items.append([yeti, "y", null])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		var y: float = it[0] - cy
		if y < -80.0 or y > PH + 110.0:
			continue
		match it[1]:
			"o":
				var o: Dictionary = it[2]
				var d: Array = OB[o.k]
				_blob(Vector2(o.x, y), 20.0)
				if d[1] > 0:
					_tile(d[0], Vector2(o.x - 24, y - 90))
					_tile(d[1], Vector2(o.x - 24, y - 42))
				else:
					_tile(d[0], Vector2(o.x - 24, y - 40))
			"s":
				_blob(Vector2(it[2].x, y), 18.0)
				_tile(70 if sin(it[2].t * 5.0) > 0.0 else 71, Vector2(it[2].x - 24, y - 40))
			"g":
				var g: Dictionary = it[2]
				var m := Color.WHITE if g.st != 2 else Color(0.6, 0.62, 0.7)
				var f := 20 if int(time * 6.0) % 2 == 0 else 8
				_tile(f, Vector2(g.x - 104, y - 42), T, m)
				_tile(f + 1, Vector2(g.x + 56, y - 42), T, m)
			"me":
				_draw_me(Vector2(p.x, y))
			"r":
				var x := clampf(480.0 + sin(rival * 0.006) * 150.0, left_at(rival) + 40.0, right_at(rival) - 40.0)
				_blob(Vector2(x, y), 18.0)
				_tile(70 if cos(rival * 0.006) > 0.0 else 71, Vector2(x - 24, y - 40), T, Color(1.0, 0.75, 0.3))
				UiTheme.text(self, Vector2(x, y - 48), "N.1", 15, Color("e2333a"), 0)
			"h":
				var h: Dictionary = it[2]
				_blob(Vector2(h.x, y), 26.0)
				_tile(78 if int(time * 9.0) % 2 == 0 else 79, Vector2(h.x - 36, y - 62), 72.0)
			"y":
				if rules.beast == "yeti":
					_draw_yeti(y)
	for q in lifts:
		_draw_lift(q.y - cy, q.o)
	_draw_finish(cy)
	if yeti_on and rules.beast == "avalanche":
		_draw_avalanche(yeti - cy)
	if rules.snow == "fog":
		for i in 14:
			draw_rect(Rect2(-20, PY + 130 + i * 20.0, PW + 40, 21 if i < 13 else 400), Color(0.9, 0.94, 0.98, minf(0.97, i * 0.085)))
	elif rules.snow == "ice":
		for i in 9:
			var y := fposmod(i * 131.0 - cy, PH + 120.0) - 60.0
			var x := lerpf(left_at(y + cy), right_at(y + cy), 0.15 + 0.1 * (i * 3 % 8))
			for k in 3:
				draw_rect(Rect2(snappedf(x + k * 9.0, 3.0), snappedf(y - k * 9.0, 3.0), 30 - k * 6, 3), Color(0.55, 0.85, 1, 0.8))
	for f in flakes:
		draw_rect(Rect2(Vector2(f.x, f.y).snapped(Vector2(3, 3)), Vector2(3, 3) if f.z < 0.9 else Vector2(6, 6)), Color(1, 1, 1, 0.85))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _blob(at: Vector2, r: float) -> void:
	draw_rect(Rect2(at.x - r, at.y - 3, r * 2, 9), Color("b3cfe8"))
	draw_rect(Rect2(at.x - r + 6, at.y - 6, r * 2 - 12, 15), Color("b3cfe8"))

func _draw_marks(cy: float) -> void:
	for i in range(1, trail.size()):
		var a: Vector2 = trail[i - 1]
		var b: Vector2 = trail[i]
		if a.distance_to(b) > 30.0:
			continue
		for s in [-9.0, 6.0]:
			draw_rect(Rect2(snappedf(b.x + s, 3.0), a.y - cy, 3, b.y - a.y + 1.0), Color("a9c9e6"))
	for r in ramps:
		var y: float = r.y - cy
		if y > -60.0 and y < PH + 60.0:
			draw_rect(Rect2(r.x - 48, y + 20, 96, 12), Color("a9c9e6"))
			_tile(62, Vector2(r.x - 48, y - 24))
			_tile(63, Vector2(r.x, y - 24))
			for k in 2:
				var a := fposmod(time * 1.5 + k * 0.5, 1.0)
				draw_colored_polygon(PackedVector2Array([Vector2(r.x - 15, y - 95 + a * 60), Vector2(r.x + 15, y - 95 + a * 60), Vector2(r.x, y - 80 + a * 60)]), Color(1.0, 0.45, 0.15, sin(a * PI)))

func _draw_me(at: Vector2) -> void:
	if fall > 0.0:
		_blob(at, 20.0)
		draw_set_transform(at + Vector2(0, -14) + fx.offset, (1.15 - maxf(fall, 0.45)) * 9.0)
		_tile(83, Vector2(-24, -24))
		draw_set_transform(fx.offset)
		for i in 3:
			var a := time * 7.0 + i * TAU / 3.0
			draw_rect(Rect2(at + Vector2(cos(a) * 24.0 - 3, -40 + sin(a) * 7.0), Vector2(6, 6)), Color("ffd52e"))
		return
	if inv > 0.0 and int(time * 12.0) % 2 == 0:
		return
	_blob(at, maxf(9.0, 18.0 - z * 0.07))
	draw_set_transform(at + Vector2(0, -16 - z) + fx.offset, spin - clampf(v.x / 285.0, -1.0, 1.0) * 0.32)
	_tile(83 if Input.is_action_pressed("ui_up") or z > 0.0 or v.y < 200.0 else 82, Vector2(-24, -24), T * (1.0 + z / 500.0))
	draw_set_transform(fx.offset)
	if boost > 0.0:
		for i in 3:
			var h := fposmod(time * 4.0 + i * 0.33, 1.0)
			draw_rect(Rect2(at.x - 21 + i * 18, at.y - 50 - h * 40, 3, 24), Color("7fc4ff", 1.0 - h))

func _draw_yeti(y: float) -> void:
	var at := Vector2(yeti_x, y)
	if eaten > 0.0:
		at.x = p.x
		_blob(at, 26.0)
		_tile(80 if int(eaten * 7.0) % 2 == 0 else 79, at - Vector2(36, 62), 72.0)
		if eaten < 0.8:
			draw_set_transform(at + Vector2(0, -50 - 16.0 * sin(eaten * 4.0)) + fx.offset, eaten * 9.0)
			_tile(83, Vector2(-18, -18), 36.0)
			draw_set_transform(fx.offset)
		return
	_blob(at, 26.0)
	_tile(80 if p.y - yeti < 130.0 else (78 if int(time * 9.0) % 2 == 0 else 79), at - Vector2(36, 62), 72.0)

## Un mur de neige large comme l'écran, en gros pixels.
func _draw_avalanche(y: float) -> void:
	if y < -60.0:
		# hors de l'écran : un grondement blanc descend du haut
		for i in 20:
			var h := 16.0 + 14.0 * absf(sin(time * 5.0 + i * 1.3))
			draw_rect(Rect2(i * T, 44, T, snappedf(h, 6.0)), Color(1, 1, 1, 0.75))
		return
	draw_rect(Rect2(-20, -20, PW + 40, y), Color("f4f9ff"))
	for i in 21:
		var k := absf(sin(time * 6.0 + i * 1.9))
		var r := snappedf(30.0 + 22.0 * k, 6.0)
		draw_rect(Rect2(i * T - r / 2 - 6, y - r / 2 - 6, r + 12, r + 12), Color("a9c9e6"))
		draw_rect(Rect2(i * T - r / 2, y - r / 2, r, r), Color.WHITE)
		draw_rect(Rect2(i * T - 30 + 12.0 * k, y - 60.0 - 20.0 * k, 36, 36), Color("d5e6f5"))
	if int(time * 20.0) % 2 == 0:
		fx.puff(Vector2(fposmod(time * 3137.0, PW), y + 20), Color(1, 1, 1, 0.9), 2)

func _draw_lift(y: float, o: float) -> void:
	if y < -200.0 or y > PH + 200.0:
		return
	# ombre au sol, puis pylônes, câble et cabines
	draw_rect(Rect2(0, y + 112, PW, 4), Color("a9c9e6", 0.7))
	draw_rect(Rect2(0, y + 134, PW, 4), Color("a9c9e6", 0.7))
	var run := fposmod(o + time * 55.0, 320.0)
	for i in 5:
		draw_rect(Rect2(-320 + i * 320 + run, y + 112, 48 if i % 2 else 96, 26), Color("a9c9e6", 0.7))
	for x in 20:
		_tile(46, Vector2(x * T, y - 48))
	for x in [0, 19]:
		_tile(42, Vector2(x * T, y - 48))
		_tile(54, Vector2(x * T, y))
		_tile(54, Vector2(x * T, y + 48))
		_tile(66, Vector2(x * T, y + 96))
	for i in 5:
		var x := -320.0 + i * 320.0 + run
		if i % 2:
			_tile(45, Vector2(x, y - 48))
			_tile(57, Vector2(x, y))
		else:
			_tile(43, Vector2(x, y - 48))
			_tile(44, Vector2(x + 48, y - 48))
			_tile(55, Vector2(x, y))
			_tile(56, Vector2(x + 48, y))
			_tile(67, Vector2(x, y + 48))
			_tile(68, Vector2(x + 48, y + 48))

func _draw_finish(cy: float) -> void:
	var y := length - cy
	if y > PH + 120.0:
		return
	var l := left_at(length)
	var r := right_at(length)
	var n := int((r - l) / 24.0)
	for i in n:
		for j in 2:
			draw_rect(Rect2(l + i * 24.0, y + j * 24.0, 24, 24), Color("3b2630") if (i + j) % 2 == 0 else Color.WHITE)
	var k := int((r - l) / 96.0) + 1
	for i in k:
		var t := 22 if i % 2 == 0 else 34
		_tile(t, Vector2(l - 24 + i * 96.0, y - 60))
		_tile(t + 1, Vector2(l + 24 + i * 96.0, y - 60))
	var word := "ARRIVEE" if SaveSystem.lang == "fr" else "FINISH"
	for i in word.length():
		_tile(96 + word.unicode_at(i) - 65, Vector2((l + r) / 2.0 - word.length() * 21.0 + i * 42.0, y - 104))

func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, PW, 44), Color(0.23, 0.15, 0.19, 0.85))
	for i in maxi(LIVES, lives):
		_tile(82, Vector2(8 + i * (38 if lives <= LIVES else 32), 2), 40.0, Color.WHITE if i < lives else Color(0.25, 0.2, 0.25, 0.8))
	_tile(21, Vector2(176, 4), 36.0)
	UiTheme.text(self, Vector2(218, 31), "%d/%d" % [gates_ok, gates.size() if rules.aim != "gates" else ceili(gates.size() / 2.0)], 16, Color("7dff8a") if rules.aim == "gates" and aim_ok() else Color("8fd0ff"))
	if rules.aim == "flips":
		draw_rect(Rect2(0, 46, 190, 34), Color(0.23, 0.15, 0.19, 0.75))
		UiTheme.text(self, Vector2(12, 70), ("VRILLES %d/%d" if SaveSystem.lang == "fr" else "SPINS %d/%d") % [mini(spins, SPINS), SPINS], 17, Color("7dff8a") if aim_ok() else Color("ffe066"))
	elif rules.aim == "rival":
		_tile(70, Vector2(350 + 300 * clampf(rival / length, 0.0, 1.0) - 14, 9), 28.0, Color(1.0, 0.75, 0.3))
	UiTheme.bar(self, Rect2(350, 16, 300, 14), clampf(p.y / length, 0.0, 1.0), Color("ffd52e"))
	if yeti_on:
		_tile(78 if rules.beast == "yeti" else 5, Vector2(350 + 300 * clampf(yeti / length, 0.0, 1.0) - 14, 9), 28.0)
	UiTheme.text(self, Vector2(800, 31), "%d km/h" % int(v.y * 0.2), 14, Color.WHITE, 1)
	UiTheme.text(self, Vector2(PW - 14, 31), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff6b5a"), 1)
