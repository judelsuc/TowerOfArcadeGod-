extends StyleBase
## Cambriolage en hélicoptère dans un entrepôt : aimant suspendu, rayonnages, lasers, drones et caisses qui balancent.

const INFO := {
	"title": "Hélico Presto",
	"title_en": "Copter Caper",
	"fr": "Flèches : piloter l'hélicoptère",
	"en": "Arrows: fly the helicopter",
	"goal_fr": "Ramasse le butin avec l'aimant, puis rejoins le camion.",
	"goal_en": "Grab the loot with the magnet, then reach the truck.",
}
const RULES := {
	"goal": [["truck", "", ""], ["back", "le camion t'attend au départ : reviens !", "the truck waits at the start: come back!"], ["chase", "la police te suit : pas de demi-tour", "police behind you: no turning back"]],
	"craft": [["normal", "", ""], ["heavy", "le butin pèse lourd", "the loot is heavy"], ["balloon", "hélium : tu remontes tout seul", "helium: you float up"], ["soap", "pas de freins", "no brakes"]],
	"air": [["calm", "", ""], ["fans", "souffleries", "giant fans"], ["dark", "noir : suis ton phare", "dark: follow your lamp"]],
	"trouble": [["mix", "", ""], ["hunters", "les drones te suivent", "drones follow you"], ["guns", "des canons te visent", "cannons aim at you"], ["lasers", "lasers partout", "lasers everywhere"]],
}
const SHOT_EVERY := 2.6

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/shoplifter/"
const FLOOR := 500.0
const ROOF := 44.0
const RACK := 128.0
const LIVES := 5
const ROPE := 58.0
const LASER_ON := 1.3
const LASER := 3.4

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var time := 0.0
var time_left := 90.0
var need := 5
var got := 0
var length := 7000.0
var p := Vector2(180, 300)
var v := Vector2.ZERO
var face := 1.0
var mag := Vector2(180, 358)
var mag_v := Vector2.ZERO
var lives := LIVES
var inv := 0.0
var hint := 0.0
var cam := 0.0
var racks: Array = []
var loot: Array = []
var lasers: Array = []
var drones: Array = []
var crates: Array = []
var rules: Dictionary = {}
var fans: Array = []           # {x, up}
var guns: Array = []           # {x, t}
var shots: Array = []          # {p, v}
var police := -600.0
var police_v := 0.0
var night: GradientTexture2D

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 8585
	need = int(data.params.get("sl_loot", 5))
	time_left = float(data.params.get("sl_time", 80.0))
	rules = data.params.rules
	var n := need + 7
	var x := 640.0
	var c := 270.0
	# passages : la hauteur libre se décale doucement d'un rayonnage au suivant
	for i in n:
		c = clampf(c + rng.randf_range(-150, 150), 165.0, 380.0)
		var h := lerpf(112.0, 92.0, i / float(n))
		racks.append({"x": x, "c": c, "top": c - h, "bot": c + h, "k": rng.randi_range(0, 3)})
		var gap := rng.randf_range(330, 430)
		var mid := x + RACK + gap / 2.0
		if i > 0:
			var kind := rng.randi_range(0, 4)
			if rules.trouble == "lasers":
				kind = 0 if kind < 4 else 2
			elif rules.trouble == "hunters":
				kind = 1 if kind < 3 else 9
			elif rules.trouble == "guns":
				kind = 5 if kind < 3 else 9
			if rules.air == "fans" and i % 2 == 0:
				kind = 6
			match kind:
				5:
					guns.append({"x": mid + 30.0, "t": rng.randf_range(0.0, SHOT_EVERY)})
				6:
					fans.append({"x": mid + 20.0, "up": rng.randf() < 0.5})
				0:
					lasers.append({"x": x + RACK + gap - 95.0, "t": rng.randf() * LASER})
				1:
					drones.append({"x": mid + (50.0 if rules.trouble != "hunters" else 15.0), "y": 270.0, "t": rng.randf() * TAU, "w": rng.randf_range(0.9, 1.3)})
				2:
					crates.append({"x": mid, "t": rng.randf() * TAU, "l": rng.randf_range(110, 170)})
				_:
					pass
		x += RACK + gap
	length = x + 260.0
	# butin : au sol entre deux rayonnages, ou posé sur un rayonnage, dans le passage
	var slots: Array = range(n - 1)
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = slots[i]
		slots[i] = slots[j]
		slots[j] = t
	if rules.goal == "back":
		slots = slots.filter(func(i: int) -> bool: return i > 3)   # tout est au fond
		time_left = time_left * 1.5 + 15.0
	elif rules.goal == "chase":
		police_v = length / maxf(50.0, time_left * 0.9)
		need = mini(need, slots.size() - 4)
	for i in slots.size() if rules.goal == "chase" else mini(need + 3, slots.size()):
		var r: Dictionary = racks[slots[i]]
		var nx: float = racks[slots[i] + 1].x
		var on_rack: bool = rng.randf() < 0.4 and r.bot < FLOOR - 40.0
		var at := Vector2(r.x + RACK / 2.0, r.bot - 24.0) if on_rack else Vector2(r.x + RACK + 85.0, FLOOR - 26.0)
		if at.x > nx - 60.0:
			at.x = (r.x + RACK + nx) / 2.0
		loot.append({"p": at, "k": rng.randi_range(0, 5), "t": 0.0, "got": false})

func laser_on(l: Dictionary) -> bool:
	return fposmod(l.t, LASER) < LASER_ON

## Temps avant que le laser se rallume (0 s'il est allumé).
func laser_wait(l: Dictionary) -> float:
	return LASER - fposmod(l.t, LASER) if not laser_on(l) else 0.0

func crate_pos(c: Dictionary) -> Vector2:
	var a := sin(c.t * 1.5) * 0.5
	return Vector2(c.x + sin(a) * c.l, ROOF + cos(a) * c.l)

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	for l in lasers:
		l.t += delta
	for d in drones:
		d.t += delta
		if rules.trouble == "hunters":
			# Il se cale à la hauteur de l'hélicoptère quand celui-ci approche, mais lentement.
			# Entre deux rayons, il te perd de vue et remonte au plafond.
			if absf(p.x - d.x) < 420.0:
				var lost: bool = racks.any(func(r: Dictionary) -> bool: return p.x > r.x - 50.0 and p.x < r.x + RACK + 50.0)
				d.y = move_toward(d.y, 100.0 if lost else clampf(p.y, 100.0, 440.0), (90.0 if lost else 52.0) * delta)
		else:
			d.y = 272.0 + sin(d.t * d.w) * 165.0
	for c in crates:
		c.t += delta
	for l in loot:
		if l.got:
			l.t += delta
	if finished:
		if lives > 0 and got >= need:
			v = v.lerp(Vector2(230, -20), 2.0 * delta)
			p += v * delta
		_magnet(delta)
		return
	time_left -= delta
	_guns(delta)
	inv = maxf(0.0, inv - delta)
	hint = maxf(0.0, hint - delta)
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	v += dir * Vector2(760, 780) * (0.5 if rules.craft == "soap" else 1.0) * delta
	v.y += (60.0 + (34.0 * got if rules.craft == "heavy" else 0.0) if rules.craft != "balloon" else -260.0) * delta
	for f in fans:
		if absf(p.x - f.x) < 62.0:
			v.y += (-620.0 if f.up else 620.0) * delta
	v *= exp(-(1.1 if rules.craft == "soap" else 2.6) * delta)
	if dir.x != 0.0:
		face = move_toward(face, dir.x, 7.0 * delta)
	p += v * delta
	p.x = clampf(p.x, 50.0, length + 60.0)
	if p.y > FLOOR - 26.0:
		p.y = FLOOR - 26.0
		v.y = minf(v.y, 0.0)
		v.x *= exp(-4.0 * delta)
	_magnet(delta)
	_grab()
	_hits()
	cam = lerpf(cam, clampf(p.x - 380.0 + v.x * 0.35, 0.0, length + 160.0 - PW), 1.0 - exp(-4.0 * delta))
	if finished:
		return
	if rules.goal == "chase":
		police += police_v * delta
		if p.x < police + 40.0:
			p.x = police + 42.0
			_hurt(Vector2(330, 0))
			if finished:
				return
	if p.x < 130.0 if rules.goal == "back" and got >= need else p.x > length - 60.0 and rules.goal != "back":
		if got >= need:
			finished = true
			GameManager.add_score(500 + int(time_left) * 10)
			for i in 6:
				fx.burst(Vector2(150 + i * 130, 120), Color.from_hsv(i / 6.0, 0.7, 1.0), 14)
			level_won.emit()
		elif hint <= 0.0:
			hint = 2.0
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _guns(delta: float) -> void:
	for g in guns:
		if absf(g.x - p.x) > 560.0:
			continue
		g.t += delta
		if g.t >= SHOT_EVERY:
			g.t = 0.0
			var from := Vector2(g.x, FLOOR - 40.0)
			shots.append({"p": from, "v": from.direction_to(p) * 215.0})
			Sfx.play("gun", 0.7, -4.0)
			fx.puff(from - Vector2(cam, 0), Color(1, 0.9, 0.7, 0.7), 4)
	for s in shots:
		s.p += s.v * delta
	shots = shots.filter(func(s: Dictionary) -> bool: return s.p.y > ROOF and absf(s.p.x - p.x) < 800.0)

func _magnet(delta: float) -> void:
	var rest := p + Vector2(4.0 * face, 26.0)
	mag_v.y += 900.0 * delta
	mag_v *= exp(-2.4 * delta)
	mag += mag_v * delta
	var d := mag - rest
	if d.length() > ROPE:
		mag = rest + d.normalized() * ROPE
		var n := d.normalized()
		var rel := mag_v - v
		if rel.dot(n) > 0.0:
			mag_v -= n * rel.dot(n)
	if mag.y > FLOOR - 14.0:
		mag.y = FLOOR - 14.0
		mag_v.y = 0.0

func _grab() -> void:
	for l in loot:
		if not l.got and (l.p.distance_to(mag + Vector2(0, 14)) < 40.0 or l.p.distance_to(p) < 46.0):
			l.got = true
			got += 1
			GameManager.add_score(150)
			var at: Vector2 = l.p - Vector2(cam, 0)
			fx.ring(at, Color("ffe066"), 50.0)
			fx.burst(at, Color("ffe066"), 12)
			fx.popup(at + Vector2(0, -26), "+150", Color("ffe066"), 18)
			if got == need:
				fx.popup(Vector2(PW / 2, 150), "FAIS DEMI-TOUR !" if rules.goal == "back" and SaveSystem.lang == "fr" else "TURN BACK!" if rules.goal == "back" else "AU CAMION !" if SaveSystem.lang == "fr" else "TO THE TRUCK!", Color("7dff8a"), 26)

func _hits() -> void:
	# coque de l'hélicoptère : un rectangle arrondi de 68 x 40
	for r in racks:
		if absf(p.x - r.x - RACK / 2.0) > RACK / 2.0 + 34.0:
			continue
		for box in [Rect2(r.x, ROOF, RACK, r.top - ROOF), Rect2(r.x, r.bot, RACK, FLOOR - r.bot)]:
			var near := Vector2(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y))
			var d: Vector2 = (p - near) / Vector2(34, 21)
			if d.length() < 1.0:
				var n := d.normalized() if d.length() > 0.01 else Vector2(-1, 0)
				p = near + n * Vector2(35, 22)
				_hurt(n * 190.0)
				return
	if p.y < ROOF + 20.0:
		p.y = ROOF + 20.0
		v.y = maxf(v.y, 30.0)
	for l in lasers:
		if laser_on(l) and absf(p.x - l.x) < 32.0:
			_hurt(Vector2(signf(p.x - l.x) * 200.0, 0))
			return
	for d in drones:
		if absf(p.x - d.x) < 56.0 and absf(p.y - d.y) < 34.0:
			_hurt((p - Vector2(d.x, d.y)).normalized() * 230.0)
			return
	for s in shots:
		if absf(p.x - s.p.x) < 42.0 and absf(p.y - s.p.y) < 29.0:
			_hurt(s.v.normalized() * 200.0)
			shots.erase(s)
			return
	for c in crates:
		var q := crate_pos(c) + Vector2(0, 20)
		if absf(p.x - q.x) < 58.0 and absf(p.y - q.y) < 44.0:
			_hurt((p - q).normalized() * 230.0)
			return

func _hurt(push: Vector2) -> void:
	v = push
	if inv > 0.0:
		return
	inv = 1.6
	lives -= 1
	var at := p - Vector2(cam, 0)
	fx.shake(8.0)
	fx.burst(at, Color("ffb02e"), 14)
	fx.puff(at, Color(0.5, 0.5, 0.6, 0.6), 6)
	if lives <= 0:
		finished = true
		fx.boom(at, 2.0)
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

func _mid(n: String, at: Vector2, w: float) -> void:
	var t := _tex(n)
	var h := w * t.get_height() / t.get_width()
	draw_texture_rect(t, Rect2(at - Vector2(w, h) / 2.0, Vector2(w, h)), false)

func _draw() -> void:
	draw_set_transform(fx.offset)
	draw_texture_rect(_tex("back"), Rect2(-fposmod(cam * 0.3, 512.0), 42, 512 * 4, 460), true)
	draw_texture_rect(_tex("far"), Rect2(-fposmod(cam * 0.55, 640.0), FLOOR - 206, 640 * 3, 205), true)
	draw_rect(Rect2(-20, 300, PW + 40, 200), Color(0.13, 0.1, 0.26, 0.35))
	# lampes et cônes de lumière
	for i in 6:
		var k := int(cam * 0.8 / 330.0) + i
		var x := k * 330.0 - cam * 0.8 + 60.0
		draw_polygon(PackedVector2Array([Vector2(x - 26, 94), Vector2(x + 26, 94), Vector2(x + 150, FLOOR), Vector2(x - 150, FLOOR)]), PackedColorArray([Color(1, 0.93, 0.65, 0.24), Color(1, 0.93, 0.65, 0.24), Color(1, 0.93, 0.65, 0.02), Color(1, 0.93, 0.65, 0.02)]))
		_mid("lamp", Vector2(x, 70), 116.0)
	_draw_floor()
	_draw_exit()
	for r in racks:
		if r.x - cam > -200.0 and r.x - cam < PW + 60.0:
			_draw_rack(r)
	for f in fans:
		_draw_fan(f)
	for g in guns:
		_draw_gun(g)
	for l in lasers:
		_draw_laser(l)
	for l in loot:
		if not l.got:
			var at: Vector2 = l.p - Vector2(cam, 0)
			if at.x > -60.0 and at.x < PW + 60.0:
				draw_circle(at, 34.0 + sin(time * 4.0) * 3.0, Color(1, 0.9, 0.4, 0.18))
				_mid("loot%d" % l.k, at + Vector2(0, sin(time * 3.0 + l.p.x) * 3.0), 44.0)
	for c in crates:
		var q := crate_pos(c) - Vector2(cam, 0)
		if q.x > -200.0 and q.x < PW + 200.0:
			draw_line(Vector2(c.x - cam, ROOF), q, Color("1a1626"), 7.0, true)
			draw_line(Vector2(c.x - cam, ROOF), q, Color("8a93a8"), 3.0, true)
			_mid("crate", q + Vector2(0, 22), 76.0)
	for d in drones:
		var at := Vector2(d.x - cam, d.y)
		if at.x > -80.0 and at.x < PW + 80.0:
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, 14), at + Vector2(-46, 100), at + Vector2(46, 100)]), Color(1, 0.25, 0.25, 0.14 + 0.05 * sin(time * 9.0)))
			_mid("drone", at + Vector2(0, 4), 78.0)
			for s in [-1.0, 1.0]:
				draw_set_transform(at + Vector2(s * 27, -14) + fx.offset, 0.0, Vector2(1, 0.22))
				draw_circle(Vector2.ZERO, 17.0, Color(0.85, 0.9, 1, 0.35 + 0.25 * sin(time * 60.0)))
				draw_set_transform(fx.offset)
	for s in shots:
		Art.ball(self, s.p - Vector2(cam, 0), 11.0, Color("ff7a3a"))
	if rules.air == "dark":
		_draw_dark()
	_draw_copter()
	if rules.goal == "chase":
		_draw_police()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _draw_floor() -> void:
	draw_rect(Rect2(-20, FLOOR, PW + 40, 80), Color("5a5488"))
	draw_rect(Rect2(-20, FLOOR, PW + 40, 5), Color("8f88c4"))
	var x := -fposmod(cam, 96.0)
	while x < PW:
		draw_colored_polygon(PackedVector2Array([Vector2(x, FLOOR + 16), Vector2(x + 48, FLOOR + 16), Vector2(x + 38, FLOOR + 26), Vector2(x - 10, FLOOR + 26)]), Color("ffd52e", 0.75))
		x += 96.0
	draw_rect(Rect2(-20, -20, PW + 40, 64), Color("1d1a38"))
	draw_rect(Rect2(-20, ROOF - 6, PW + 40, 6), Color("4a4580"))

func _draw_rack(r: Dictionary) -> void:
	var x: float = r.x - cam
	var y := FLOOR
	var j := 0
	while y > r.bot + 1.0:
		var h := minf(68.0, y - r.bot)
		var t := _tex("rack%d" % ((r.k + j) % 4))
		draw_texture_rect_region(t, Rect2(x - 2, y - h, 132, h), Rect2(0, t.get_height() * (1.0 - h / 70.0), t.get_width(), t.get_height() * h / 70.0))
		y -= h
		j += 1
	draw_texture_rect(_tex("rack_top"), Rect2(x - 6, r.bot - 4, 140, 15), false)
	y = ROOF
	while y < r.top - 34.0:
		var h := minf(68.0, r.top - 34.0 - y)
		draw_texture_rect_region(_tex("duct"), Rect2(x - 2, y, 132, h), Rect2(0, 0, 211, 112.0 * h / 70.0))
		y += h
	draw_texture_rect(_tex("duct_end"), Rect2(x - 6, r.top - 50, 140, 52), false)

func _draw_laser(l: Dictionary) -> void:
	var x: float = l.x - cam
	if x < -60.0 or x > PW + 60.0:
		return
	var wait := laser_wait(l)
	if laser_on(l):
		draw_rect(Rect2(x - 11, ROOF + 24, 22, FLOOR - ROOF - 48), Color(1, 0.2, 0.25, 0.25))
		draw_rect(Rect2(x - 5, ROOF + 24, 10, FLOOR - ROOF - 48), Color("ff3b4e"))
		draw_rect(Rect2(x - 2, ROOF + 24, 4, FLOOR - ROOF - 48), Color.WHITE)
	elif wait < 0.7:
		if int(time * 16.0) % 2 == 0:
			draw_rect(Rect2(x - 1.5, ROOF + 24, 3, FLOOR - ROOF - 48), Color(1, 0.4, 0.4, 0.8))
	_mid("laser", Vector2(x, ROOF + 14), 46.0)
	draw_set_transform(Vector2(x, FLOOR - 14) + fx.offset, PI)
	_mid("laser", Vector2.ZERO, 46.0)
	draw_set_transform(fx.offset)

func _draw_exit() -> void:
	var x := length - cam - 60.0
	if rules.goal == "back":
		x = -60.0 - cam
	if x > PW + 50.0 or x < -300.0:
		return
	draw_texture_rect(_tex("door"), Rect2(x - 40, FLOOR - 330, 250, 332), false)
	draw_texture_rect(_tex("truck"), Rect2(x + (60 if rules.goal == "back" else 10), FLOOR - 124, 214, 128), false)
	if got >= need:
		for i in 3:
			var a := fposmod(time * 1.4 + i * 0.33, 1.0)
			var k := -1.0 if rules.goal == "back" else 1.0
			var q := Vector2(x + (350.0 if k < 0.0 else -150.0) + k * a * 100, FLOOR - 190)
			draw_polyline(PackedVector2Array([q + Vector2(-14 * k, -20), q + Vector2(8 * k, 0), q + Vector2(-14 * k, 20)]), Color(0.49, 1, 0.54, sin(a * PI)), 9.0, true)

func _draw_copter() -> void:
	var at := p - Vector2(cam, 0)
	draw_set_transform(Vector2(at.x, FLOOR + 6) + fx.offset, 0.0, Vector2(1, 0.2))
	draw_circle(Vector2.ZERO, clampf(20.0 + p.y * 0.07, 20.0, 52.0), Color(0, 0, 0, 0.35))
	draw_set_transform(fx.offset)
	var m := mag - Vector2(cam, 0)
	if lives > 0:
		draw_line(at + Vector2(4.0 * face, 24), m, Color("1a1626"), 5.0, true)
		draw_line(at + Vector2(4.0 * face, 24), m, Color("c9cfdb"), 2.0, true)
		_mid("magnet", m + Vector2(0, 10), 32.0)
		for l in loot:
			if l.got and l.t < 0.5:
				_mid("loot%d" % l.k, m.lerp(at, l.t * 2.0) + Vector2(0, 26 * (1.0 - l.t * 2.0)), 40.0 * (1.0 - l.t))
	if rules.craft == "heavy":
		for i in mini(got, 8):
			_mid("loot%d" % (i % 6), m + Vector2((i % 3 - 1) * 20.0, 26.0 + i / 3 * 16.0), 26.0)
	if lives <= 0 or inv > 0.0 and int(time * 14.0) % 2 == 0:
		return
	var sx := face if absf(face) > 0.15 else 0.15
	draw_set_transform(at + fx.offset, clampf(v.x / 300.0, -1.0, 1.0) * 0.22, Vector2(sx, 1))
	draw_texture_rect(_tex("copter"), Rect2(-62, -38, 104, 67), false)
	if rules.craft == "balloon":
		for b in [[Vector2(-26, -66), "ff5a7a"], [Vector2(22, -70), "ffd23f"], [Vector2(-2, -84), "5ad0ff"]]:
			draw_line(Vector2(0, -28), b[0] + Vector2(0, 18), Color("1a1626"), 2.0, true)
			Art.ball(self, b[0], 20.0, Color(b[1]))
	# rotors flous
	draw_set_transform(at + Vector2(1.5 * face, -35).rotated(v.x / 300.0 * 0.22) + fx.offset, clampf(v.x / 300.0, -1.0, 1.0) * 0.22, Vector2(1, 0.12))
	draw_circle(Vector2.ZERO, 62.0, Color(0.9, 0.95, 1, 0.35))
	draw_set_transform(at + Vector2(1.5 * face, -35).rotated(v.x / 300.0 * 0.22) + fx.offset, clampf(v.x / 300.0, -1.0, 1.0) * 0.22)
	var w := 62.0 * cos(time * 47.0)
	draw_line(Vector2(-w, 0), Vector2(w, 0), Color("1a1626"), 5.0, true)
	draw_set_transform(at + Vector2(-54.0 * face, -16) + fx.offset, time * 40.0)
	draw_line(Vector2(-12, 0), Vector2(12, 0), Color("1a1626"), 4.0, true)
	draw_set_transform(fx.offset)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 40), Color(0.07, 0.06, 0.14, 0.9))
	for i in LIVES:
		draw_texture_rect(_tex("heart"), Rect2(12 + i * 30, 7, 28, 26), false, Color.WHITE if i < lives else Color(0.3, 0.3, 0.4, 0.6))
	_mid("loot4", Vector2(200, 20), 28.0)
	UiTheme.text(self, Vector2(222, 29), ("BUTIN %d/%d" if fr else "LOOT %d/%d") % [got, need], 18, Color("7dff8a") if got >= need else Color("ffe066"))
	UiTheme.bar(self, Rect2(460, 14, 330, 12), clampf(p.x / length, 0.0, 1.0), Color("ff6a5a"))
	for l in loot:
		if not l.got:
			draw_circle(Vector2(460 + 330 * l.p.x / length, 20), 4.0, Color("ffe066"))
	UiTheme.text(self, Vector2(PW - 14, 29), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5a4e"), 1)
	if rules.goal == "back" and got < need and p.x > length - 120.0 and hint <= 0.0:
		UiTheme.text(self, Vector2(PW / 2, 130), ("IL MANQUE %d OBJETS" if fr else "%d MORE ITEMS NEEDED") % (need - got), 18, Color("ff8a7a"), 0)
	if hint > 0.0:
		UiTheme.text(self, Vector2(PW / 2, 130), ("IL MANQUE %d OBJETS : FAIS DEMI-TOUR" if fr else "%d MORE ITEMS NEEDED: GO BACK") % (need - got), 18, Color("ff8a7a"), 0)

func _draw_fan(f: Dictionary) -> void:
	var x: float = f.x - cam
	if x < -100.0 or x > PW + 100.0:
		return
	var y := FLOOR - 8.0 if f.up else ROOF + 10.0
	var way := -1.0 if f.up else 1.0
	for i in 12:
		var t := fposmod(time * 1.1 + i * 0.37, 1.0)
		var q := Vector2(x - 52 + (i * 29) % 104, y + way * t * 430.0)
		draw_line(q, q + Vector2(0, -way * 38.0), Color(0.8, 0.97, 1, 0.85 * (1.0 - t)), 4.0, true)
	Art.panel(self, Rect2(x - 58, y - 11, 116, 22), Color("3a4a6a"), Color("9fb4d8"), 6, 2, 0)
	for k in 2:
		var w := 48.0 * sin(time * 18.0 + k * PI / 2.0)
		draw_line(Vector2(x - w, y + way * 12.0), Vector2(x + w, y + way * 12.0), Color("dfe9ff"), 5.0, true)

func _draw_gun(g: Dictionary) -> void:
	var x: float = g.x - cam
	if x < -80.0 or x > PW + 80.0:
		return
	var from := Vector2(x, FLOOR - 40.0)
	var d := from.direction_to(p - Vector2(cam, 0))
	var soon: bool = g.t > SHOT_EVERY - 0.6
	if soon:
		draw_dashed_line(from, from + d * 300.0, Color(1, 0.35, 0.3, 0.7), 2.0, 9.0)
	draw_line(from, from + d * 34.0, Color("1a1626"), 20.0, true)
	draw_line(from, from + d * 32.0, Color("ff7a5a") if soon else Color("8a93a8"), 13.0, true)
	Art.panel(self, Rect2(x - 30, FLOOR - 30, 60, 30), Color("5a5488"), Color("1a1626"), 6, 3, 0)
	Art.ball(self, from, 17.0, Color("d8503c"))

func _draw_police() -> void:
	var x := police - cam
	if x < -40.0:
		UiTheme.text(self, Vector2(14, 76), "< %d m" % int((p.x - police) / 20.0), 16, Color("ff8a7a"))
		return
	var blue := fmod(time, 0.5) < 0.25
	Art.gradient(self, Rect2(-20, 40, x + 20, FLOOR - 20), Color(0.1, 0.2, 0.9, 0.55) if blue else Color(0.9, 0.1, 0.15, 0.55), Color(0.05, 0.05, 0.2, 0.75))
	draw_rect(Rect2(x - 5, 40, 10, FLOOR - 40), Color("5a8aff") if blue else Color("ff4a4a"))
	for i in 4:
		_mid("drone", Vector2(x - 20, 110 + i * 105 + sin(time * 4.0 + i) * 8.0), 74.0)
		Art.ball(self, Vector2(x - 20, 88 + i * 105 + sin(time * 4.0 + i) * 8.0), 9.0, Color("5a8aff") if (i % 2 == 0) == blue else Color("ff4a4a"))

func _draw_dark() -> void:
	if night == null:
		night = GradientTexture2D.new()
		night.width = 256
		night.height = 256
		night.fill = GradientTexture2D.FILL_RADIAL
		night.fill_from = Vector2(0.5, 0.5)
		night.fill_to = Vector2(1.0, 0.5)
		night.gradient = Gradient.new()
		night.gradient.offsets = PackedFloat32Array([0.0, 0.1, 0.24, 1.0])
		night.gradient.colors = PackedColorArray([Color(0, 0, 0.05, 0), Color(0, 0, 0.05, 0.05), Color(0, 0, 0.05, 0.93), Color(0, 0, 0.05, 0.93)])
	var at := p - Vector2(cam, 0) + Vector2(70.0 * face, 10)
	draw_texture_rect(night, Rect2(at - Vector2(1100, 1100), Vector2(2200, 2200)), false)
	for d in drones:
		draw_circle(Vector2(d.x - cam, d.y + 6), 5.0, Color("ff4a4a"))
