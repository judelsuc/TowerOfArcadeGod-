extends StyleBase
## Cambriolage en hélicoptère dans un entrepôt : aimant suspendu, rayonnages, lasers, drones et caisses qui balancent.

const INFO := {
	"title": "Hélico Presto",
	"title_en": "Copter Caper",
	"fr": "Flèches : piloter l'hélicoptère",
	"en": "Arrows: fly the helicopter",
	"goal_fr": "Ramasse le butin avec l'aimant, puis rejoins le camion à droite.",
	"goal_en": "Grab the loot with the magnet, then reach the truck on the right.",
}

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

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 8585
	need = int(data.params.get("sl_loot", 5))
	time_left = float(data.params.get("sl_time", 80.0))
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
			match rng.randi_range(0, 4):
				0:
					lasers.append({"x": x + RACK + gap - 95.0, "t": rng.randf() * LASER})
				1:
					drones.append({"x": mid + 50.0, "y": 270.0, "t": rng.randf() * TAU, "w": rng.randf_range(0.9, 1.3)})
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
	for i in mini(need + 3, slots.size()):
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
	inv = maxf(0.0, inv - delta)
	hint = maxf(0.0, hint - delta)
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	v += dir * Vector2(760, 780) * delta
	v.y += 60.0 * delta
	v *= exp(-2.6 * delta)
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
	if p.x > length - 60.0:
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
				fx.popup(Vector2(PW / 2, 150), "AU CAMION !" if SaveSystem.lang == "fr" else "TO THE TRUCK!", Color("7dff8a"), 26)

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
	_draw_copter()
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
	if x > PW + 50.0:
		return
	draw_texture_rect(_tex("door"), Rect2(x - 40, FLOOR - 330, 250, 332), false)
	draw_texture_rect(_tex("truck"), Rect2(x + 10, FLOOR - 124, 214, 128), false)
	if got >= need:
		for i in 3:
			var a := fposmod(time * 1.4 + i * 0.33, 1.0)
			var q := Vector2(x - 150 + a * 100, FLOOR - 190)
			draw_polyline(PackedVector2Array([q + Vector2(-14, -20), q + Vector2(8, 0), q + Vector2(-14, 20)]), Color(0.49, 1, 0.54, sin(a * PI)), 9.0, true)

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
	if lives <= 0 or inv > 0.0 and int(time * 14.0) % 2 == 0:
		return
	var sx := face if absf(face) > 0.15 else 0.15
	draw_set_transform(at + fx.offset, clampf(v.x / 300.0, -1.0, 1.0) * 0.22, Vector2(sx, 1))
	draw_texture_rect(_tex("copter"), Rect2(-62, -38, 104, 67), false)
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
	if hint > 0.0:
		UiTheme.text(self, Vector2(PW / 2, 130), ("IL MANQUE %d OBJETS : FAIS DEMI-TOUR" if fr else "%d MORE ITEMS NEEDED: GO BACK") % (need - got), 18, Color("ff8a7a"), 0)
