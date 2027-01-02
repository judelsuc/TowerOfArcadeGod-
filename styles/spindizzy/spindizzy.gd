extends IsoLand
## Une toupie explore un archipel suspendu dans l'espace et ramasse tous les joyaux avant la panne d'énergie.

const INFO := {
	"title": "Toupie or not Toupie",
	"title_en": "To Spin or Not to Spin",
	"fr": "Flèches : diriger la toupie   Espace : turbo (ou saut, ou frein)",
	"en": "Arrows: steer the top   Space: turbo (or jump, or brake)",
	"goal_fr": "Ramasse tous les joyaux avant la panne d'énergie. Tomber coûte 3 s.",
	"goal_en": "Collect every jewel before the energy runs out. Falling costs 3 s.",
}

const RULES := {
	"quest": [["all", "", ""], ["order", "joyaux dans l'ordre", "jewels in numbered order"], ["home", "puis rentre à la base", "then get back to base"]],
	"land": [["firm", "", ""], ["crumble", "les ponts tombent sous toi", "bridges drop under you, then return"], ["ice", "archipel gelé", "frozen islands"], ["dark", "éclipse totale", "total eclipse"]],
	"foe": [["none", "", ""], ["patrol", "boules de bowling en patrouille", "bowling balls on patrol"], ["ghost", "ton fantôme refait ton trajet", "your ghost retraces your path"]],
	"top": [["turbo", "", ""], ["jump", "Espace fait sauter", "Space makes you jump"], ["crazy", "toupie emballée : Espace freine", "runaway top: Space brakes"]],
}
const CRUMBLE := 0.7          # un pont tient ce temps après le premier contact
const GONE := 4.5
const LAG := 3.0              # retard du fantôme
const PATROL_R := 1.9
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

var rules: Dictionary = {}
var base := Vector2(3, 3)
var shaky := {}               # case de pont -> temps restant (positif : tremble, négatif : tombée)
var flats := {}               # hauteurs d'origine des ponts tremblants
var balls: Array = []         # boules : {c, a, w, p}
var path: Array = []          # trajet récent du joueur : [instant, position, hauteur]
var was_hit := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 3434
	time_left = float(data.params.get("sp_time", 60.0))
	rules = data.params.rules
	time_left *= {"order": 1.5, "home": 1.15}.get(rules.quest, 1.0) * {"ice": 1.15, "crumble": 1.2}.get(rules.land, 1.0) * (1.1 if rules.foe != "none" else 1.0)
	full = time_left
	skins = {
		"a": [Color("37d3c0"), Color("22b5b0"), Color("5a2f9a"), Color("7a45c4")],
		"b": [Color("ff8ac2"), Color("f56aae"), Color("5a2f9a"), Color("7a45c4")],
		"c": [Color("ffd66b"), Color("fbc34a"), Color("a8522e"), Color("d0743a")],
		"frost": [Color("e8fbff"), Color("cdeffa"), Color("4a6fc4"), Color("6a92e0")],
		"ice": [Color("d5f6ff"), Color("b5e9fa"), Color("4a6fc4"), Color("6a92e0")],
		"bridge": [Color("8f86d8"), Color("7f74cf"), Color("3f2f80"), Color("5545a0")],
	}
	abyss = Color("140c2e")
	deep = 4.0
	_build(3, 3 if float(data.params.get("sp_time", 60.0)) < 65.0 or rules.quest == "order" else 4)
	if rules.quest == "order":
		_number()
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
	if rules.land == "ice":
		skin = "frost" if skin != "ice" else "ice"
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
	if rules.foe == "patrol" and kind in ["bowl", "ice", "hole", "waves", "pyramid"] and rng.randf() < 0.75:
		var w := rng.randf_range(0.9, 1.3) * (1.0 if rng.randf() < 0.5 else -1.0)
		balls.append({"c": Vector2(x + 3, y + 3), "a": rng.randf() * TAU, "w": w, "p": Vector2.ZERO, "basis": Basis()})
	if kind != "start":
		jewels.append({"p": at, "got": false, "z": height(at)})
	if kind != "deck":
		for q in [Vector2(0.5, 0.5), Vector2(5.5, 0.5), Vector2(0.5, 5.5)]:
			if rng.randf() < 0.5 and Vector2(x, y).distance_to(at - q) > 1.0:
				props.append({"p": Vector2(x, y) + q, "k": "tree" if rng.randf() < 0.5 else "crystal"})

## Numérote les joyaux de proche en proche, avec quelques détours.
func _number() -> void:
	var left := jewels.duplicate()
	var at := Vector2(3, 3)
	jewels.clear()
	while not left.is_empty():
		left.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.p.distance_to(at) < b.p.distance_to(at))
		var k := 1 if left.size() > 1 and rng.randf() < 0.3 else 0
		jewels.append(left[k])
		at = left[k].p
		left.remove_at(k)

## Le seul joyau qu'on peut prendre maintenant, ou null si tous sont libres.
func wanted(j: Dictionary) -> bool:
	return rules.quest != "order" or jewels.find(j) == got

func heading_home() -> bool:
	return rules.quest == "home" and got >= jewels.size()

func _lose_time(why: String) -> void:
	dead = 1.0
	time_left = maxf(0.0, time_left - 3.0)
	path.clear()
	fx.shake(6.0)
	fx.popup(Vector2(PW / 2, 200), why, Color("ff5a7a"), 28)

func _crumble(delta: float) -> void:
	if rules.land != "crumble":
		return
	var q := Vector2i(me.p.floor())
	if not me.air and cells.has(q) and cells[q].k == "bridge" and not shaky.has(q):
		shaky[q] = CRUMBLE
		flats[q] = cells[q].h
		Sfx.play("tick", 0.6)
	for k in shaky.keys():
		var was: float = shaky[k]
		shaky[k] = was - delta
		var h: Array = flats[k]
		if was > 0.0 and shaky[k] <= 0.0:
			put(k.x, k.y, h.map(func(z: float) -> float: return z - 9.0), "bridge")
			fx.puff(scr(Vector2(k) + Vector2(0.5, 0.5), h[0]), Color(0.7, 0.65, 0.95, 0.7), 4)
		elif shaky[k] <= -GONE:
			put(k.x, k.y, h, "bridge")
			shaky.erase(k)
			flats.erase(k)

func _foes(delta: float) -> void:
	was_hit = maxf(0.0, was_hit - delta)
	for b in balls:
		var old: Vector2 = b.p
		b.a += b.w * delta
		b.p = b.c + Vector2.from_angle(b.a) * PATROL_R
		var d: Vector2 = (b.p - old) / 0.45
		var s := Vector2(d.x - d.y, (d.x + d.y) * 0.7)
		if d.length() < 1.0 and s.length() > 0.0001:
			b.basis = (Basis(Vector3(-s.y, s.x, 0).normalized(), s.length() * 0.8) * b.basis).orthonormalized()
		var to: Vector2 = me.p - b.p
		if was_hit <= 0.0 and to.length() < 0.8 and absf(height(b.p) - me.z) < 0.9:
			was_hit = 0.5
			me.v = to.normalized() * 7.0
			fx.shake(6.0)
			fx.burst(scr(me.p, me.z), Color("ff5a5a"), 10, 200.0)
			Sfx.play("bump")
	if rules.foe == "ghost":
		path.append([time, me.p, me.z])
		while path.size() > 1 and path[1][0] < time - LAG:
			path.pop_front()
		if path[0][0] <= time - LAG + 0.05 and inv <= 0.0 and path[0][1].distance_to(me.p) < 0.5 and absf(path[0][2] - me.z) < 0.8:
			Sfx.play("hurt")
			_lose_time("BOUH ! -3 s" if SaveSystem.lang == "fr" else "BOO! -3 s")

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
	var key := Input.is_action_pressed("ui_accept")
	var turbo: bool = key and rules.top == "turbo"
	var c: Variant = cell_at(me.p)
	var icy: bool = c != null and c.k == "ice"
	var push := 15.0 if not turbo else 23.0
	var drag := 2.4
	if rules.land == "ice":
		push *= 0.75
		drag = 1.2
	if rules.top == "crazy":
		push = push * 1.3 if not key else 6.0
		drag = drag * 0.75 if not key else 7.0
	if icy:
		push *= 0.55
		drag = minf(drag, 0.7)
	if rules.top == "jump" and not me.air and Input.is_action_just_pressed("ui_accept"):
		me.air = true
		me.drop = me.z
		me.vz = 8.0
		me.z += 0.05
		Sfx.play("jump")
		fx.puff(scr(me.p, me.z), Color(1, 1, 1, 0.6), 4)
	roll(me, input_iso() * push, drag, delta)
	_crumble(delta)
	_foes(delta)
	if dead > 0.0:
		return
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
		_lose_time("-3 s")
		return
	if not me.air and c != null and not icy:
		var inside := true
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var h := height(me.p + d)
			inside = inside and absf(h - me.z) < 0.1
		if inside and c.k != "bridge":
			safe = me.p
	for j in jewels:
		if not j.got and wanted(j) and j.p.distance_to(me.p) < 0.75 and absf(j.z - me.z) < 0.9:
			j.got = true
			got += 1
			time_left = minf(full, time_left + 2.0)
			GameManager.add_score(100)
			var at := scr(j.p, j.z) + Vector2(0, -20)
			Sfx.play("gem")
			fx.ring(at, Color("4af0e0"), 60.0)
			fx.burst(at, Color("4af0e0"), 16)
			fx.popup(at + Vector2(0, -20), "%d/%d" % [got, jewels.size()], Color("b5fff6"), 20)
	if got >= jewels.size() and (rules.quest != "home" or me.p.distance_to(base) < 1.1):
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
				draw_texture_rect(_tex("jewel"), Rect2(at + Vector2(-17 * w - 2, -52 + sin(time * 3.0) * 4.0), Vector2(34 * w + 4, 40)), false, Color.WHITE if wanted(j) else Color(0.5, 0.45, 0.6, 0.75))
				if rules.quest == "order":
					UiTheme.text(self, at + Vector2(0, -60), str(jewels.find(j) + 1), 20, Color("ffe066") if wanted(j) else Color("c0b8e0"), 0)])
	for q in props:
		things.append([q.p, height(q.p), func(at):
			shadow(at, 17.0)
			draw_texture_rect(_tex(q.k), Rect2(at + Vector2(-26, -70), Vector2(52, 72)), false)])
	for b in balls:
		things.append([b.p, height(b.p), func(at):
			shadow(at, 15.0)
			draw_ball(at, 17.0, b.basis, Color("d83048"), Color("ffe0e0"))])
	if rules.foe == "ghost" and not path.is_empty() and path[0][0] <= time - LAG + 0.05:
		things.append([path[0][1], path[0][2], func(at):
			draw_circle(at + Vector2(0, -22), 27.0, Color(0.7, 0.3, 1.0, 0.25))
			draw_texture_rect(_tex("gyro%d" % (int(spin) % 4)), Rect2(at + Vector2(-23, -47), Vector2(46, 50)), false, Color(0.75, 0.3, 1.0, 0.75))])
	if rules.quest == "home":
		things.append([base, height(base), func(at):
			var on := heading_home()
			for i in 3:
				var k := fposmod(time * 0.8 + i / 3.0, 1.0)
				draw_set_transform(at + fx.offset, 0.0, Vector2(1, 0.5))
				draw_arc(Vector2.ZERO, 16.0 + 30.0 * k, 0, TAU, 32, Color(Color("ffe066") if on else Color("8a7ac0"), 1.0 - k), 4.0)
				draw_set_transform(fx.offset)])
	things.append([me.p, me.z, _draw_me])
	draw_land(things)
	draw_set_transform(Vector2.ZERO)
	if rules.land == "dark":
		_draw_eclipse()
	fx.draw(self, fx.offset)
	if not finished:
		_draw_arrow()
	_draw_hud()

## Éclipse : un halo autour de la toupie, et les joyaux qui luisent.
func _draw_eclipse() -> void:
	var at := scr(me.p, me.z) + Vector2(0, -20)
	var t := Art._texture("spindizzy_dark", [[0.0, Color(0.02, 0.0, 0.08, 0)], [0.07, Color(0.02, 0.0, 0.08, 0.05)], [0.17, Color(0.02, 0.0, 0.08, 0.92)], [1.0, Color(0.02, 0.0, 0.08, 0.95)]], true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), Vector2i(256, 256))
	draw_texture_rect(t, Rect2(at - Vector2(1150, 1150), Vector2(2300, 2300)), false)
	for j in jewels:
		if not j.got:
			Art.glow(self, scr(j.p, j.z) + Vector2(0, -30), 30, Color(0.3, 1, 0.9, 0.8))
	for b in balls:
		Art.glow(self, scr(b.p, height(b.p)) + Vector2(0, -16), 26, Color(1, 0.25, 0.3, 0.8))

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
	var best: Variant = {"p": base, "z": height(base)} if heading_home() else null
	for j in jewels:
		if not j.got and wanted(j) and (best == null or j.p.distance_to(me.p) < best.p.distance_to(me.p)):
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
