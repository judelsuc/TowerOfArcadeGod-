extends StyleBase
## Des cellules se mangent entre elles dans une goutte d'eau. La plus grosse avale la plus petite.

const INFO := {
	"title": "Cellule Vorace",
	"title_en": "Hungry Blob",
	"fr": "Flèches ou Glisser vers un point : nager   Espace : se diviser ou foncer",
	"en": "Arrows or Drag towards a point: swim   Space: split or dash",
	"goal_fr": "Mange pour grossir. Avale les plus petites, fuis les plus grosses.",
	"goal_en": "Eat to grow. Swallow the smaller cells, flee the bigger ones.",
}
const RULES := {
	"goal": [["mass", "", ""], ["hunt", "avale 5 rivales", "swallow 5 rivals"], ["titan", "grossis, puis avale le Titan", "grow, then swallow the Titan"], ["crown", "porte la couronne 20 s", "wear the crown for 20 s"]],
	"foes": [["mix", "", ""], ["wolves", "deux louves te traquent", "two she-wolves track you"], ["shy", "tout le monde te fuit", "everybody flees you"], ["lunge", "les grosses te bondissent dessus", "the big ones pounce"]],
	"world": [["open", "", ""], ["stream", "courants", "currents"], ["stones", "cailloux", "pebbles"]],
	"body": [["normal", "", ""], ["melt", "tu fonds : mange sans arrêt", "you melt: keep eating"], ["slick", "ça glisse", "slippery"], ["jet", "Espace : un jet de masse te propulse", "Space: spit mass to dash"]],
}
const PREY := 5
const CROWN_TIME := 20.0
const WINDUP := 0.55         # la grosse gonfle avant de bondir
const TITAN := 13            # rang du Titan dans foes

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/agario/"
const WORLD := Vector2(2700, 1900)
const LIVES := 3
const EAT := 1.2
const COLORS := ["ff6b8a", "ffb02e", "b58cff", "6fe08a", "ff8a3c", "4ad0e8", "f56ad0", "c8e05a"]
const NAMES := ["Bob", "Zorg", "Mimi", "Glouton", "Pixel", "Tata", "Gobi", "Nono", "Blop", "Kiki", "Ragnar", "Lulu", "Max", "Zaza"]

var rng := RandomNumberGenerator.new()
var fx := Fx.new()
var finished := false
var rules: Dictionary = {}
var stones: Array = []          # {p, r}
var caught := 0
var crown := 0.0
var jet_cd := 0.0
var time := 0.0
var time_left := 120.0
var target := 200.0
var lives := LIVES
var cells: Array = []
var foes: Array = []
var food: Array = []
var virus: Array = []
var bubbles: Array = []
var cam := Vector2.ZERO
var zoom := 1.0
var aim := Vector2.ZERO
var face := Vector2.RIGHT
var pointer := Vector2.INF
var inv := 2.0
var dead := 0.0
var best_mass := 20.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 9393
	target = float(data.params.get("ag_target", 200.0))
	time_left = float(data.params.get("ag_time", 120.0))
	rules = data.params.rules
	if rules.goal == "hunt":
		time_left *= 1.2
	if rules.body == "melt":
		time_left *= 1.25
		target *= 0.85
	var c := WORLD / 2.0
	if rules.world == "stones":
		for i in 16:
			var q := _spot()
			while q.distance_to(c) < 300.0 or stones.any(func(o: Dictionary) -> bool: return o.p.distance_to(q) < 330.0):
				q = _spot()
			stones.append({"p": q, "r": rng.randf_range(60.0, 105.0)})
	cells = [_cell(c, 20.0)]
	for i in 420:
		food.append({"p": _spot(), "k": rng.randi_range(0, 4), "a": rng.randf() * TAU})
	for i in 13:
		var f := _cell(Vector2.ZERO, 12.0)
		f.name = NAMES[i]
		f.col = Color(COLORS[i % COLORS.size()])
		f.dir = Vector2.RIGHT.rotated(rng.randf() * TAU)
		f.think = 0.0
		foes.append(f)
		_respawn(f, i)
	if rules.goal == "titan":
		var t := _cell(c + Vector2(900, 600), target * 0.66)
		t.name = "TITAN"
		t.col = Color("8a5cff")
		t.dir = Vector2.ZERO
		t.think = 0.0
		foes.append(t)
	for i in 6:
		var p := _spot()
		while p.distance_to(c) < 420.0:
			p = _spot()
		virus.append({"p": p, "a": rng.randf() * TAU})
	for i in 26:
		bubbles.append(Vector3(rng.randf() * 1200.0, rng.randf() * 800.0, rng.randf_range(0.3, 1.0)))
	cam = c

func _spot() -> Vector2:
	for i in 20:
		var p := Vector2(rng.randf_range(40, WORLD.x - 40), rng.randf_range(40, WORLD.y - 40))
		if not stones.any(func(o: Dictionary) -> bool: return o.p.distance_to(p) < o.r + 12.0):
			return p
	return WORLD / 2.0

## Courant : des bandes horizontales qui coulent chacune dans leur sens.
func flow(p: Vector2) -> Vector2:
	return Vector2(signf(sin(p.y / WORLD.y * TAU * 2.5)) * 105.0 * smoothstep(0.0, 0.35, absf(sin(p.y / WORLD.y * TAU * 2.5))), 0) if rules.world == "stream" else Vector2.ZERO

## Courant, cailloux et bords : pareil pour tout le monde.
func _carry(c: Dictionary, delta: float, margin: float) -> void:
	c.p += flow(c.p) * delta
	for o in stones:
		var d: Vector2 = c.p - o.p
		var need: float = o.r + radius(c.m) * 0.8
		if d.length() < need:
			c.p = o.p + (d.normalized() if d != Vector2.ZERO else Vector2.UP) * need
	c.p = c.p.clamp(Vector2(margin, margin), WORLD - Vector2(margin, margin))

func _cell(p: Vector2, m: float) -> Dictionary:
	return {"p": p, "v": Vector2.ZERO, "m": m, "sm": m, "merge": 0.0, "wind": 0.0, "rest": 2.0, "col": Color("ffe14a"), "ph": rng.randf() * TAU, "gulp": 0.0, "look": Vector2.RIGHT}

## Une cellule rivale revient loin du joueur, plus petite ou plus grosse selon son rang.
func _respawn(f: Dictionary, rank: int) -> void:
	var me := mass()
	for i in 20:
		f.p = _spot()
		if f.p.distance_to(center()) > (700.0 if rank % 3 == 2 else 420.0):
			break
	var most := target * (0.65 if rules.goal == "crown" else 1.1)
	f.m = clampf(me * ([0.45, 0.7, 1.7][rank % 3] as float) * rng.randf_range(0.8, 1.2), 9.0, most)
	f.sm = f.m
	f.v = Vector2.ZERO

func mass() -> float:
	var t := 0.0
	for c in cells:
		t += c.m
	return maxf(t, 1.0) if not cells.is_empty() else 20.0

func center() -> Vector2:
	if cells.is_empty():
		return cam
	var t := Vector2.ZERO
	for c in cells:
		t += c.p * c.m
	return t / mass()

func radius(m: float) -> float:
	return 5.2 * sqrt(m)

func top_speed(m: float) -> float:
	return 235.0 * pow(20.0 / maxf(m, 10.0), 0.16)

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		pointer = _local(e.position) if e.pressed else Vector2.INF
	elif e is InputEventMouseMotion and pointer != Vector2.INF:
		pointer = _local(e.position)

func _local(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	for c in cells + foes:
		c.sm = lerpf(c.sm, c.m, 1.0 - exp(-8.0 * delta))
		c.gulp = maxf(0.0, c.gulp - delta)
	if finished:
		_foes(delta)
		return
	time_left -= delta
	inv = maxf(0.0, inv - delta)
	if dead > 0.0:
		dead -= delta
		if dead <= 0.0:
			var p := _spot()
			for i in 30:
				var ok := true
				for f in foes:
					ok = ok and f.p.distance_to(p) > radius(f.m) + 330.0
				if ok:
					break
				p = _spot()
			cells = [_cell(p, maxf(20.0, best_mass * 0.6))]
			inv = 2.5
	else:
		_steer(delta)
	_foes(delta)
	_eat()
	if finished:
		return
	best_mass = maxf(best_mass, mass()) if dead <= 0.0 else best_mass
	var r := radius(mass())
	zoom = lerpf(zoom, clampf(pow(26.0 / r, 0.42) * 1.25, 0.6, 1.3), 1.0 - exp(-2.0 * delta))
	cam = cam.lerp(center(), 1.0 - exp(-7.0 * delta))
	if rules.goal == "crown" and dead <= 0.0 and foes.all(func(f: Dictionary) -> bool: return hunts(f) or f.m < mass()):
		crown += delta
	if dead <= 0.0 and progress() >= 1.0:
		finished = true
		GameManager.add_score(500 + int(time_left) * 8)
		for i in 7:
			fx.burst(Vector2(120 + i * 120, 130), Color.from_hsv(i / 7.0, 0.6, 1.0), 14)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

## Avancée vers la victoire, de 0 à 1.
func progress() -> float:
	match rules.goal:
		"hunt":
			return float(caught) / PREY
		"titan":
			return 1.0 if foes.size() <= TITAN else minf(0.99, mass() / (foes[TITAN].m * EAT))
		"crown":
			return crown / CROWN_TIME
	return mass() / target

func _steer(delta: float) -> void:
	aim = Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")).limit_length(1.0)
	if aim == Vector2.ZERO and pointer != Vector2.INF:
		var d := pointer - scr(center())
		if d.length() > 12.0:
			aim = d / maxf(d.length(), 70.0)
	if aim != Vector2.ZERO:
		face = aim.normalized()
	if Input.is_action_just_pressed("ui_accept"):
		Sfx.play("cloth")
		if rules.body == "jet":
			_jet()
		else:
			_split()
	jet_cd = maxf(0.0, jet_cd - delta)
	var mid := center()
	for c in cells:
		var want := aim * top_speed(c.m) * (1.2 if rules.body == "slick" else 1.0)
		if cells.size() > 1:
			want += (mid - c.p) * 1.1
		c.v = c.v.lerp(want, 1.0 - exp(-(0.9 if rules.body == "slick" else 5.0) * delta))
		if rules.body == "melt" and c.m > 20.0:
			c.m -= c.m * 0.011 * delta
		c.p += c.v * delta
		c.look = face
		c.merge = maxf(0.0, c.merge - delta)
		_carry(c, delta, 0.0)
	# morceaux : ils se repoussent, puis se recollent
	for i in range(cells.size() - 1, -1, -1):
		for j in range(i - 1, -1, -1):
			var a: Dictionary = cells[i]
			var b: Dictionary = cells[j]
			var d: Vector2 = a.p - b.p
			var need := radius(a.m) + radius(b.m)
			if a.merge <= 0.0 and b.merge <= 0.0:
				if d.length() < need * 0.75:
					b.p = (a.p * a.m + b.p * b.m) / (a.m + b.m)
					b.m += a.m
					b.gulp = 0.25
					cells.remove_at(i)
					break
			elif d.length() < need and d.length() > 0.01:
				var push := d.normalized() * (need - d.length()) * 0.5
				a.p += push * b.m / (a.m + b.m)
				b.p -= push * a.m / (a.m + b.m)

## Crache un peu de soi vers l'arrière pour filer vers l'avant. Ce qui est craché se remange.
func _jet() -> void:
	if jet_cd > 0.0 or mass() < 24.0:
		return
	jet_cd = 0.7
	for c in cells:
		c.v = face * 760.0
		var lost: float = c.m * 0.07
		c.m -= lost
		for i in ceili(lost / 2.0):
			var q: Dictionary = food[rng.randi_range(0, food.size() - 1)]
			q.p = (c.p - face.rotated(rng.randf_range(-0.5, 0.5)) * (radius(c.m) + rng.randf_range(25, 90))).clamp(Vector2(20, 20), WORLD - Vector2(20, 20))
		fx.burst(scr(c.p - face * radius(c.m)), c.col, 10, 240.0)

func _split() -> void:
	for c in cells.duplicate():
		if c.m >= 34.0 and cells.size() < 6:
			_cut(c, c.m / 2.0, face, 760.0)

func _cut(c: Dictionary, m: float, dir: Vector2, speed: float) -> void:
	c.m -= m
	var n := _cell(c.p + dir * radius(c.m) * 0.6, m)
	n.v = dir * speed
	n.merge = 5.0
	c.merge = 5.0
	cells.append(n)

func _foes(delta: float) -> void:
	for f in foes:
		f.think -= delta
		if f.think <= 0.0:
			f.think = rng.randf_range(0.18, 0.4)
			f.dir = _brain(f)
		var k := 0.8
		if f.name == "TITAN":
			k = 0.45
		elif rules.foes == "shy":
			k = 0.68
		if rules.foes == "lunge":
			_pounce(f, delta)
			k *= 0.15 if f.wind > 0.0 else 1.0
		f.v = f.v.lerp(f.dir * top_speed(f.m) * k, 1.0 - exp(-(1.6 if f.v.length() > 300.0 else 3.5) * delta))
		f.p += f.v * delta
		_carry(f, delta, 20.0)
		if f.dir != Vector2.ZERO:
			f.look = f.look.slerp(f.dir.normalized(), 1.0 - exp(-6.0 * delta)) if f.look.dot(f.dir) > -0.95 else f.dir.normalized()

## Une grosse toute proche gonfle un instant, puis bondit là où était le joueur.
func _pounce(f: Dictionary, delta: float) -> void:
	f.rest -= delta
	if f.wind > 0.0:
		f.wind -= delta
		if f.wind <= 0.0:
			f.v = f.p.direction_to(center()) * 640.0
			f.rest = 4.0
			Sfx.play("swish")
	elif f.rest <= 0.0 and dead <= 0.0 and inv <= 0.0 and f.m > mass() * EAT and f.p.distance_to(center()) < radius(f.m) + 250.0:
		f.wind = WINDUP
		Sfx.play("slime", 0.7)

func hunts(f: Dictionary) -> bool:
	return rules.foes == "wolves" and (f.name == NAMES[2] or f.name == NAMES[5])

## Fuir plus gros, chasser plus petit, sinon brouter.
func _brain(f: Dictionary) -> Vector2:
	var me := center() - (f.p as Vector2)
	if hunts(f) and dead <= 0.0 and inv <= 0.0:
		f.m = clampf(f.m, mass() * 1.3, mass() * 2.0)   # jamais mangeable : il faut les semer
		return me.normalized()
	if rules.foes == "shy" and dead <= 0.0 and me.length() < radius(f.m) + radius(mass()) + 170.0:
		return (-me.normalized() + f.p.direction_to(WORLD / 2.0) * 0.45).normalized()
	var flee := Vector2.ZERO
	var prey := Vector2.ZERO
	var near := 360.0
	var others: Array = foes.duplicate()
	if inv <= 0.0 and dead <= 0.0:
		others.append_array(cells)
	for o in others:
		if o == f:
			continue
		var d: Vector2 = o.p - f.p
		var gap := d.length() - radius(o.m) - radius(f.m)
		if o.m > f.m * EAT and gap < 170.0:
			flee -= d.normalized() * (190.0 - gap)
		elif f.m > o.m * EAT and gap < near and gap < 210.0:
			near = gap
			prey = d.normalized()
	if flee != Vector2.ZERO:
		# ne pas se coincer contre un bord
		flee += (WORLD / 2.0 - f.p) * 0.06
		return flee.normalized()
	if prey != Vector2.ZERO:
		return prey
	var best := INF
	var to := Vector2.ZERO
	for q in food:
		var d: float = q.p.distance_squared_to(f.p)
		if d < best:
			best = d
			to = q.p - f.p
	return to.normalized() * 0.8

func _eat() -> void:
	for c in cells + foes:
		var r := radius(c.m)
		for q in food:
			var d: Vector2 = q.p - c.p
			if absf(d.x) < r and absf(d.y) < r and d.length() < r:
				c.m += 2.0 if not c.has("name") else 0.5
				c.gulp = 0.16
				if not c.has("name"):
					GameManager.add_score(2)
					Sfx.play("tap", 1.3, -3.0)
				q.p = _spot()
	for i in foes.size():
		for j in foes.size():
			if i != j and _swallow(foes[i], foes[j]):
				if foes[i].name != "TITAN":
					foes[i].m = minf(foes[i].m + foes[j].m * 0.35, target * (0.75 if rules.goal == "crown" else 1.25))
				if foes[j].name == "TITAN":
					foes[j].p = _spot()
				else:
					_respawn(foes[j], j)
	for i in range(foes.size() - 1, -1, -1):
		var f: Dictionary = foes[i]
		for k in range(cells.size() - 1, -1, -1):
			var c: Dictionary = cells[k]
			if _swallow(c, f):
				c.m += f.m * 0.8
				c.gulp = 0.35
				GameManager.add_score(int(f.m) + 20)
				fx.popup(scr(f.p), "+%d" % int(f.m), Color("ffe066"), 20)
				Sfx.play("pluck")
				fx.burst(scr(f.p), f.col, 14, 200.0)
				caught += 1
				if f.name == "TITAN":
					fx.boom(scr(f.p), 2.0)
					foes.remove_at(i)
					break
				_respawn(f, i)
			elif inv <= 0.0 and _swallow(f, c):
				f.gulp = 0.4
				Sfx.play("slime")
				fx.burst(scr(c.p), c.col, 16, 220.0)
				cells.remove_at(k)
				if cells.is_empty():
					_eaten()
					return
	for q in virus:
		for c in cells.duplicate():
			if c.m > 90.0 and q.p.distance_to(c.p) < radius(c.m) * 0.8:
				c.m += 12.0
				fx.shake(8.0)
				fx.burst(scr(q.p), Color("5fdc4a"), 20, 260.0)
				var n := mini(5, 7 - cells.size())
				for i in n:
					_cut(c, c.m / (n - i + 1.0), Vector2.from_angle(i * TAU / n + time), 520.0)
				q.p = _spot()
				break

func _swallow(a: Dictionary, b: Dictionary) -> bool:
	return a.m > b.m * EAT and a.p.distance_to(b.p) < radius(a.m) - radius(b.m) * 0.35

func _eaten() -> void:
	lives -= 1
	dead = 1.3
	fx.shake(10.0)
	fx.popup(Vector2(PW / 2, 200), "GOBÉ !" if SaveSystem.lang == "fr" else "SWALLOWED!", Color("ff6b8a"), 28)
	if lives <= 0:
		finished = true
		level_lost.emit()

func scr(p: Vector2) -> Vector2:
	return (p - cam) * zoom + Vector2(PW / 2, PH / 2 + 14)

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

func _mid(n: String, at: Vector2, w: float, rot := 0.0) -> void:
	var t := _tex(n)
	var h := w * t.get_height() / t.get_width()
	draw_set_transform(at + fx.offset, rot)
	draw_texture_rect(t, Rect2(-w / 2, -h / 2, w, h), false)
	draw_set_transform(fx.offset)

func _draw() -> void:
	draw_set_transform(fx.offset)
	draw_rect(Rect2(-20, -20, PW + 40, PH + 40), Color("0a3a4e"))
	var a := scr(Vector2.ZERO)
	var b := scr(WORLD)
	# motif du fond, à l'échelle de la vue
	draw_set_transform(a + fx.offset, 0.0, Vector2(zoom, zoom))
	draw_texture_rect(_tex("cells"), Rect2(Vector2.ZERO, WORLD), true)
	draw_set_transform(fx.offset)
	for i in 22:
		var w := Vector2((i * 733) % int(WORLD.x), (i * 487) % int(WORLD.y))
		_mid("germ%d" % (i % 2), scr(w) + Vector2(sin(time * 0.4 + i), cos(time * 0.3 + i)) * 12.0, (190.0 + (i * 37) % 120) * zoom, i * 1.3 + time * 0.03)
	if rules.world == "stream":
		for i in 90:
			var q := Vector2(fposmod(i * 373.0, WORLD.x), fposmod(i * 211.0, WORLD.y))
			var v := flow(q)
			q.x = fposmod(q.x + v.x * time, WORLD.x)
			var w := scr(q)
			if v.length() > 20.0 and w.x > -60.0 and w.x < PW + 60.0:
				draw_line(w, w - v * 0.55 * zoom, Color(0.75, 1, 1, 0.45), 4.0 * zoom, true)
				draw_polyline([w - Vector2(signf(v.x) * 12, 9) * zoom, w, w - Vector2(signf(v.x) * 12, -9) * zoom], Color(0.75, 1, 1, 0.6), 4.0 * zoom, true)
	for o in stones:
		var w := scr(o.p)
		draw_circle(w + Vector2(6, 12) * zoom, o.r * zoom, Color(0, 0.08, 0.14, 0.35))
		for q in [[Vector2.ZERO, 1.0, "3d4f63"], [Vector2(-0.03, -0.05), 0.92, "6f8699"], [Vector2(-0.14, -0.2), 0.66, "8aa2b3"], [Vector2(-0.28, -0.36), 0.26, "b4c8d4"]]:
			draw_circle(w + q[0] * o.r * zoom, q[1] * o.r * zoom, Color(q[2]))
	draw_rect(Rect2(a, b - a), Color("8ff0ff", 0.25), false, 26.0 * zoom)
	draw_rect(Rect2(a, b - a), Color("d8fbff"), false, 6.0 * zoom)
	for i in food.size():
		var q: Dictionary = food[i]
		var at := scr(q.p)
		if at.x > -20.0 and at.x < PW + 20.0 and at.y > -20.0 and at.y < PH + 20.0:
			_mid("food%d" % q.k, at + Vector2(0, sin(time * 2.0 + q.a) * 2.0), 21.0 * maxf(zoom, 0.8), sin(time + q.a) * 0.4)
	var all: Array = foes + cells
	all.sort_custom(func(m, n): return m.m < n.m)
	var top := mass()
	for f in foes:
		top = maxf(top, f.m)
	var biggest := 0.0
	for c in cells:
		biggest = maxf(biggest, c.m)
	for c in all:
		if c.m < 90.0:
			_draw_cell(c, top, biggest)
	for q in virus:
		_mid("virus", scr(q.p), 118.0 * zoom, time * 0.25 + q.a)
	for c in all:
		if c.m >= 90.0:
			_draw_cell(c, top, biggest)
	for i in bubbles.size():
		var u: Vector3 = bubbles[i]
		var at := Vector2(fposmod(u.x - cam.x * u.z * 0.5 * zoom, 1100.0) - 70.0, fposmod(u.y - cam.y * u.z * 0.5 * zoom - time * 30.0 * u.z, 700.0) - 60.0)
		_mid("bubble", at, 16.0 + 30.0 * u.z)
	if pointer != Vector2.INF and dead <= 0.0:
		draw_arc(pointer, 24.0, 0, TAU, 28, Color(1, 1, 1, 0.6), 3.0, true)
		draw_dashed_line(scr(center()), pointer, Color(1, 1, 1, 0.3), 3.0, 10.0)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _draw_cell(c: Dictionary, top: float, mine: float) -> void:
	var at := scr(c.p)
	var R: float = radius(c.sm) * zoom * (1.0 + sin(c.gulp * 20.0) * c.gulp * 0.4)
	if at.x < -R or at.x > PW + R or at.y < -R or at.y > PH + R:
		return
	var me: bool = not c.has("name")
	if me and inv > 0.0 and int(time * 12.0) % 2 == 0:
		return
	var danger: bool = not me and c.m > mine * EAT
	var easy: bool = not me and mine > c.m * EAT
	var col: Color = c.col
	var n := 30
	var pts := PackedVector2Array()
	var stretch: float = clampf(c.v.length() / 900.0, 0.0, 0.25)
	var dir: Vector2 = c.v.normalized() if c.v.length() > 5.0 else Vector2.RIGHT
	for i in n:
		var a := i * TAU / n
		var w := 1.0 + 0.035 * sin(a * 3.0 + time * 4.0 + c.ph) + 0.025 * sin(a * 5.0 - time * 5.3 + c.ph)
		var q := Vector2.from_angle(a) * R * w
		q += dir * q.dot(dir) * stretch
		pts.append(q)
	draw_set_transform(at + Vector2(0, R * 0.12) + fx.offset)
	draw_colored_polygon(pts, Color(0, 0.08, 0.14, 0.25))
	draw_set_transform(at + fx.offset)
	if c.wind > 0.0 or (not me and hunts(c)):
		draw_arc(Vector2.ZERO, R * 1.2 + (0.5 - c.wind) * 30.0, 0.0, TAU, 30, Color("ff3b4a"), 6.0, true)
	if c.wind > 0.0:
		draw_set_transform(at + fx.offset + Vector2(sin(time * 70.0), cos(time * 55.0)) * 4.0)
	if danger:
		draw_circle(Vector2.ZERO, R * 1.12 + 5.0 + sin(time * 6.0) * 3.0, Color(1, 0.25, 0.3, 0.28))
	draw_colored_polygon(pts, col.darkened(0.38))
	var inner := PackedVector2Array()
	var core := PackedVector2Array()
	var edge := maxf(3.0, R * 0.09)
	for q in pts:
		inner.append(q * (1.0 - edge / R))
		core.append(q * 0.72 + Vector2(-R, -R) * 0.05)
	draw_colored_polygon(inner, col)
	draw_colored_polygon(core, col.lightened(0.16))
	for i in 4:
		var o := Vector2.from_angle(c.ph + i * 1.7 + time * 0.2) * R * (0.5 + 0.07 * i)
		draw_circle(o, R * (0.07 + 0.02 * (i % 3)), Color(col.darkened(0.16), 0.8))
	draw_arc(Vector2.ZERO, R * 0.78, PI * 1.1, PI * 1.42, 10, Color(1, 1, 1, 0.65), R * 0.08, true)
	# visage : fâché s'il peut nous manger, apeuré si on peut le manger
	var look: Vector2 = c.look * R * 0.16
	var e := R * (0.2 if not easy else 0.23)
	for s in [-1.0, 1.0]:
		var o := look + Vector2(s * R * 0.27, -R * 0.08)
		draw_circle(o, e + maxf(1.5, R * 0.035), Color("1a1626"))
		draw_circle(o, e, Color.WHITE)
		draw_circle(o + c.look * e * 0.4, e * (0.52 if not easy else 0.36), Color("1a1626"))
		if danger:
			draw_line(o + Vector2(s * e * 1.1, -e * 1.25), o + Vector2(-s * e * 0.9, -e * 0.55), Color("1a1626"), maxf(3.0, R * 0.09), true)
	var m := look + Vector2(0, R * 0.27)
	if c.gulp > 0.0:
		draw_circle(m, R * 0.16, Color("1a1626"))
	elif easy:
		draw_arc(m + Vector2(0, R * 0.1), R * 0.11, PI * 1.1, PI * 1.9, 10, Color("1a1626"), maxf(2.0, R * 0.05), true)
	else:
		draw_arc(m - Vector2(0, R * 0.06), R * 0.16, 0.25, PI - 0.25, 12, Color("1a1626"), maxf(2.0, R * 0.055), true)
	draw_set_transform(fx.offset)
	if c.m >= top - 0.01:
		_mid("crown", at + Vector2(0, -R * 1.12), R * 0.75)
	if not me and R > 18.0:
		UiTheme.text(self, at + Vector2(0, R + 18.0), c.name, 12, Color.WHITE if not danger else Color("ff9aa8"), 0)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 40), Color(0.02, 0.12, 0.18, 0.85))
	for i in LIVES:
		draw_texture_rect(_tex("heart"), Rect2(12 + i * 30, 7, 28, 26), false, Color.WHITE if i < lives else Color(0.2, 0.25, 0.3, 0.7))
	var m := mass() if dead <= 0.0 else 0.0
	var label: String = {
		"mass": ("MASSE %d/%d" if fr else "MASS %d/%d") % [int(m), ceili(target)],
		"hunt": ("RIVALES %d/%d" if fr else "RIVALS %d/%d") % [caught, PREY],
		"titan": ("MASSE %d/%d" if fr else "MASS %d/%d") % [int(m), ceili(target * 0.8 * EAT)],
		"crown": ("COURONNE %d/%d s" if fr else "CROWN %d/%d s") % [int(crown), int(CROWN_TIME)],
	}[rules.goal]
	UiTheme.text(self, Vector2(110, 29), label, 18, Color("ffe066"))
	UiTheme.bar(self, Rect2(410, 13, 380, 14), clampf(progress() if dead <= 0.0 or rules.goal != "mass" else 0.0, 0.0, 1.0), Color("ffe14a"))
	if rules.goal == "titan" and foes.size() > TITAN:
		var d: Vector2 = scr(foes[TITAN].p) - Vector2(PW / 2, PH / 2)
		if absf(d.x) > PW / 2 or absf(d.y) > PH / 2 - 20:
			var at := Vector2(PW / 2, PH / 2 + 10) + (d / maxf(absf(d.x) / 430.0, absf(d.y) / 215.0))
			var n := d.normalized()
			draw_colored_polygon([at + n * 20, at - n * 8 + n.orthogonal() * 14, at - n * 8 - n.orthogonal() * 14], Color("b58cff"))
	UiTheme.text(self, Vector2(PW - 14, 29), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5a4e"), 1)
	# classement
	var list: Array = [["VOUS" if fr else "YOU", m, true]]
	for f in foes:
		list.append([f.name, f.m, false])
	list.sort_custom(func(a, b): return a[1] > b[1])
	draw_rect(Rect2(PW - 172, 48, 164, 112), Color(0.02, 0.12, 0.18, 0.55))
	for i in 5:
		var e: Array = list[i]
		UiTheme.text(self, Vector2(PW - 162, 70 + i * 20), "%d %s" % [i + 1, e[0]], 12, Color("ffe14a") if e[2] else Color.WHITE)
		UiTheme.text(self, Vector2(PW - 16, 70 + i * 20), str(int(e[1])), 12, Color("ffe14a") if e[2] else Color("a9dcea"), 1)
