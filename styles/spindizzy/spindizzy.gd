extends IsoLand
## Une toupie explore un archipel suspendu dans l'espace et ramasse tous les joyaux avant la panne d'énergie.

const INFO := {
	"title": "Toupie or not Toupie",
	"title_en": "To Spin or Not to Spin",
	"fr": "Flèches : diriger la toupie   Espace : turbo",
	"en": "Arrows: steer the top   Space: turbo",
	"goal_fr": "Ramasse tous les joyaux avant la panne d'énergie. Tomber coûte 3 s.",
	"goal_en": "Collect every jewel before the energy runs out. Falling costs 3 s.",
}

const ART := "res://assets/sprites/spindizzy/"
const STEP := 10
const SIZE := 6

var time_left := 60.0
var full := 60.0
var me := {}
var rooms: Array = []
var jewels: Array = []
var props: Array = []
var got := 0
var safe := Vector2.ZERO
var dead := 0.0
var inv := 0.0
var spin := 0.0
var stars: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 3434
	time_left = float(data.params.get("sp_time", 60.0))
	full = time_left
	skins = {
		"a": [Color("37d3c0"), Color("22b5b0"), Color("5a2f9a"), Color("7a45c4")],
		"b": [Color("ff8ac2"), Color("f56aae"), Color("5a2f9a"), Color("7a45c4")],
		"c": [Color("ffd66b"), Color("fbc34a"), Color("a8522e"), Color("d0743a")],
		"ice": [Color("d5f6ff"), Color("b5e9fa"), Color("4a6fc4"), Color("6a92e0")],
		"bridge": [Color("8f86d8"), Color("7f74cf"), Color("3f2f80"), Color("5545a0")],
	}
	abyss = Color("140c2e")
	deep = 4.0
	_build(3, 3 if time_left < 65.0 else 4)
	finish_land()
	me = body(safe, 0.3)
	for i in 110:
		stars.append(Vector3(rng.randf() * PW, rng.randf() * PH, rng.randf_range(0.6, 2.4)))
	follow(me.p, me.z, 0.0)

func _build(nx: int, ny: int) -> void:
	var zs := {}
	for gx in nx:
		for gy in ny:
			var z := 7.0 - (gx + gy) * 1.0 + rng.randi_range(-1, 1) * 0.75
			zs[Vector2i(gx, gy)] = z
	var kinds: Array = ["pyramid", "bowl", "hole", "pillars", "ice", "deck", "waves", "pyramid", "deck", "bowl", "pillars", "hole"]
	for i in range(kinds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: String = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	var n := 0
	for gx in nx:
		for gy in ny:
			var g := Vector2i(gx, gy)
			var first := gx == 0 and gy == 0
			_room(gx * STEP, gy * STEP, zs[g], "start" if first else kinds[n % kinds.size()])
			rooms.append({"g": g, "c": Vector2(gx * STEP + SIZE / 2.0, gy * STEP + SIZE / 2.0)})
			n += 1
	# ponts : un peigne garantit que tout est relié, le reste au hasard
	for gx in nx:
		for gy in ny:
			var z: float = zs[Vector2i(gx, gy)]
			if gy + 1 < ny:
				_bridge(gx * STEP + 2, gy * STEP + SIZE, false, z, zs[Vector2i(gx, gy + 1)])
			if gx + 1 < nx and (gy == 0 or rng.randf() < 0.6):
				_bridge(gx * STEP + SIZE, gy * STEP + 2, true, z, zs[Vector2i(gx + 1, gy)])
	safe = Vector2(3, 3)

func _bridge(x: int, y: int, along_x: bool, z0: float, z1: float) -> void:
	var n := STEP - SIZE
	for i in n:
		var a := lerpf(z0, z1, i / float(n))
		var b := lerpf(z0, z1, (i + 1) / float(n))
		for j in 2:
			if along_x:
				put(x + i, y + j, [a, b, b, a], "bridge")
			else:
				put(x + j, y + i, [a, a, b, b], "bridge")

func _room(x: int, y: int, z: float, kind: String) -> void:
	var skin: String = {"start": "c", "pyramid": "b", "bowl": "a", "hole": "a", "pillars": "b", "ice": "ice", "deck": "c", "waves": "a"}[kind]
	var hv := func(i: int, j: int) -> float:
		var d := maxf(absf(i - 3.0), absf(j - 3.0))
		match kind:
			"pyramid":
				return z + maxf(0.0, 2.0 - d) * 0.8
			"bowl":
				return z - maxf(0.0, 2.0 - d) * 0.7
			"waves":
				return z + (0.5 if i in [2, 4] and j > 0 and j < 6 else 0.0)
		return z
	for i in SIZE:
		for j in SIZE:
			if kind == "hole" and i in [2, 3] and j in [2, 3]:
				continue
			put(x + i, y + j, [hv.call(i, j), hv.call(i + 1, j), hv.call(i + 1, j + 1), hv.call(i, j + 1)], skin)
	var at := Vector2(x + 3, y + 3)
	match kind:
		"hole":
			at = Vector2(x + (0.8 if rng.randf() < 0.5 else 5.2), y + (0.8 if rng.randf() < 0.5 else 5.2))
		"pillars":
			for q in [Vector2i(1, 1), Vector2i(4, 1), Vector2i(1, 4), Vector2i(4, 4)]:
				flat(x + q.x, y + q.y, z + 1.3, "c")
		"deck":
			# plateau surélevé avec sa rampe d'accès
			for i in range(1, 5):
				for j in range(1, 4):
					flat(x + i, y + j, z + 0.9, "b")
			for i in [2, 3]:
				put(x + i, y + 4, [z + 0.9, z + 0.9, z, z], "bridge")
			at = Vector2(x + 3, y + 2.2)
		"ice":
			at = Vector2(x + rng.randf_range(1.2, 4.8), y + rng.randf_range(1.2, 4.8))
	if kind != "start":
		jewels.append({"p": at, "got": false, "z": height(at)})
	if kind != "deck":
		for q in [Vector2(0.5, 0.5), Vector2(5.5, 0.5), Vector2(0.5, 5.5)]:
			if rng.randf() < 0.5 and Vector2(x, y).distance_to(at - q) > 1.0:
				props.append({"p": Vector2(x, y) + q, "k": "tree" if rng.randf() < 0.5 else "crystal"})

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	spin += delta * (14.0 + me.v.length() * 3.0)
	if finished:
		roll(me, Vector2.ZERO, 3.0, delta)
		follow(me.p, me.z, delta)
		return
	time_left -= delta
	inv = maxf(0.0, inv - delta)
	if dead > 0.0:
		dead -= delta
		me.vz -= G * delta
		me.z += me.vz * delta
		me.p += me.v * delta
		if dead <= 0.0:
			me.p = safe
			me.z = height(safe)
			me.v = Vector2.ZERO
			me.vz = 0.0
			me.air = false
			inv = 1.5
	else:
		_play(delta)
		follow(me.p, me.z, delta, Vector2((me.v.x - me.v.y) * HW, (me.v.x + me.v.y) * HH) * 0.3)
	if finished:
		return
	if time_left <= 0.0:
		time_left = 0.0
		finished = true
		fx.popup(Vector2(PW / 2, 180), "PANNE D'ÉNERGIE" if SaveSystem.lang == "fr" else "OUT OF ENERGY", Color("ff6b8a"), 22)
		level_lost.emit()

func _play(delta: float) -> void:
	var turbo := Input.is_action_pressed("ui_accept")
	var c: Variant = cell_at(me.p)
	var icy: bool = c != null and c.k == "ice"
	roll(me, input_iso() * (15.0 if not turbo else 23.0) * (0.55 if icy else 1.0), 2.4 if not icy else 0.7, delta)
	for q in props:
		var d: Vector2 = me.p - q.p
		if d.length() < 0.55 and not me.air:
			me.p = q.p + d.normalized() * 0.56
			me.v = me.v.bounce(d.normalized()) * 0.5 if me.v.dot(d) < 0.0 else me.v
	if turbo and me.v.length() > 2.0 and not me.air:
		fx.puff(scr(me.p, me.z), Color(1, 0.7, 0.9, 0.6), 1)
	if me.bump > 3.0:
		fx.shake(3.0)
		fx.burst(scr(me.p, me.z) + Vector2(0, -14), Color("ffd52e"), 6, 150.0)
	if me.landed > 0.5:
		Sfx.play("bump")
		fx.puff(scr(me.p, me.z), Color(1, 1, 1, 0.6), 5)
	if me.air and me.z < me.drop - 4.5:
		dead = 1.0
		time_left = maxf(0.0, time_left - 3.0)
		fx.shake(6.0)
		fx.popup(Vector2(PW / 2, 200), "-3 s", Color("ff5a7a"), 28)
		return
	if not me.air and c != null and not icy:
		var inside := true
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var h := height(me.p + d)
			inside = inside and absf(h - me.z) < 0.1
		if inside:
			safe = me.p
	for j in jewels:
		if not j.got and j.p.distance_to(me.p) < 0.75 and absf(j.z - me.z) < 0.9:
			j.got = true
			got += 1
			time_left = minf(full, time_left + 2.0)
			GameManager.add_score(100)
			var at := scr(j.p, j.z) + Vector2(0, -20)
			Sfx.play("gem")
			fx.ring(at, Color("4af0e0"), 60.0)
			fx.burst(at, Color("4af0e0"), 16)
			fx.popup(at + Vector2(0, -20), "%d/%d" % [got, jewels.size()], Color("b5fff6"), 20)
	if got >= jewels.size():
		finished = true
		GameManager.add_score(500 + int(time_left) * 15)
		for i in 7:
			fx.burst(Vector2(120 + i * 120, 130), Color.from_hsv(i / 7.0, 0.6, 1.0), 14)
		level_won.emit()

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

func _draw() -> void:
	draw_set_transform(fx.offset)
	draw_polygon(PackedVector2Array([Vector2(-20, -20), Vector2(PW + 20, -20), Vector2(PW + 20, PH + 20), Vector2(-20, PH + 20)]), PackedColorArray([Color("1a0f3d"), Color("2a1450"), Color("4a1f6a"), Color("1f1548")]))
	for i in 5:
		var o := Vector2(fposmod(i * 263.0 - cam.x * 0.04, 1300.0) - 170.0, fposmod(i * 171.0 - cam.y * 0.04, 800.0) - 130.0)
		draw_circle(o, 130.0 + i * 14.0, Color.from_hsv(0.78 + i * 0.035, 0.7, 0.8, 0.07))
		draw_circle(o + Vector2(40, 20), 80.0, Color.from_hsv(0.8 + i * 0.035, 0.6, 0.9, 0.07))
	for s in stars:
		var at := Vector2(fposmod(s.x - cam.x * 0.03 * s.z, PW), fposmod(s.y - cam.y * 0.03 * s.z, PH))
		draw_circle(at, s.z * (0.8 + 0.3 * sin(time * 2.0 + s.x)), Color(1, 1, 1, 0.75))
	draw_texture_rect(_tex("planet"), Rect2(640 - cam.x * 0.06, 70 - cam.y * 0.06, 220, 160), false)
	draw_texture_rect(_tex("moon"), Rect2(110 - cam.x * 0.1, 240 - cam.y * 0.1, 64, 64), false)
	var things: Array = []
	for j in jewels:
		if not j.got:
			things.append([j.p, j.z, func(at):
				shadow(at, 13.0)
				var w := absf(cos(time * 2.2 + j.p.x))
				draw_circle(at + Vector2(0, -30), 26.0, Color(0.3, 1, 0.9, 0.13 + 0.05 * sin(time * 5.0)))
				draw_texture_rect(_tex("jewel"), Rect2(at + Vector2(-17 * w - 2, -52 + sin(time * 3.0) * 4.0), Vector2(34 * w + 4, 40)), false)])
	for q in props:
		things.append([q.p, height(q.p), func(at):
			shadow(at, 17.0)
			draw_texture_rect(_tex(q.k), Rect2(at + Vector2(-26, -70), Vector2(52, 72)), false)])
	things.append([me.p, me.z, _draw_me])
	draw_land(things)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	if not finished:
		_draw_arrow()
	_draw_hud()

func _draw_me(at: Vector2) -> void:
	var g := height(me.p)
	if g > -INF:
		shadow(scr(me.p, g), 14.0)
	if inv > 0.0 and int(time * 14.0) % 2 == 0:
		return
	var lean: float = clampf((me.v.x - me.v.y) * 0.05, -0.35, 0.35)
	draw_set_transform(at + fx.offset, lean + sin(spin * 0.7) * 0.05)
	draw_texture_rect(_tex("gyro%d" % (int(spin * 1.6) % 4)), Rect2(-23, -47, 46, 50), false)
	draw_set_transform(fx.offset)

## Flèche autour de la toupie vers le joyau le plus proche, s'il est hors de vue.
func _draw_arrow() -> void:
	var best: Variant = null
	for j in jewels:
		if not j.got and (best == null or j.p.distance_to(me.p) < best.p.distance_to(me.p)):
			best = j
	if best == null:
		return
	var a := scr(me.p, me.z) + Vector2(0, -20)
	var d := scr(best.p, best.z) - a
	if d.length() < 150.0:
		return
	var q := a + d.normalized() * (74.0 + sin(time * 6.0) * 5.0)
	draw_set_transform(q, d.angle())
	draw_colored_polygon(PackedVector2Array([Vector2(20, 0), Vector2(-10, -15), Vector2(-3, 0), Vector2(-10, 15)]), Color("1a1626"))
	draw_colored_polygon(PackedVector2Array([Vector2(15, 0), Vector2(-6, -10), Vector2(0, 0), Vector2(-6, 10)]), Color("4af0e0"))
	draw_set_transform(Vector2.ZERO)

func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, PW, 40), Color(0.08, 0.04, 0.18, 0.8))
	draw_texture_rect(_tex("jewel"), Rect2(12, 4, 29, 32), false)
	UiTheme.text(self, Vector2(48, 29), "%d/%d" % [got, jewels.size()], 18, Color("b5fff6"))
	UiTheme.text(self, Vector2(330, 28), "ÉNERGIE" if SaveSystem.lang == "fr" else "ENERGY", 14, Color.WHITE, 1)
	UiTheme.bar(self, Rect2(345, 13, 400, 14), clampf(time_left / full, 0.0, 1.0), Color("ff5a9e") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color.WHITE)
	UiTheme.text(self, Vector2(PW - 14, 29), "%d s" % int(ceil(time_left)), 18, Color("ffe066"), 1)
	# plan de l'archipel
	var o := Vector2(PW - 95, 62)
	draw_rect(Rect2(PW - 176, 50, 164, 96), Color(0.08, 0.04, 0.18, 0.6))
	for r in rooms:
		var at: Vector2 = o + Vector2(r.g.x - r.g.y, r.g.x + r.g.y) * Vector2(22, 12)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(15, 0), at + Vector2(0, 8), at + Vector2(-15, 0)]), Color("7a5fc4"))
	for j in jewels:
		if not j.got:
			var q: Vector2 = j.p / STEP - Vector2(0.3, 0.3)
			draw_circle(o + Vector2(q.x - q.y, q.x + q.y) * Vector2(22, 12), 4.0, Color("4af0e0"))
	var m: Vector2 = me.p / STEP - Vector2(0.3, 0.3)
	draw_circle(o + Vector2(m.x - m.y, m.x + m.y) * Vector2(22, 12), 4.5, Color("ff5a9e") if int(time * 5) % 2 == 0 else Color.WHITE)
