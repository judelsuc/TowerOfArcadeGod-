extends StyleBase
## Rue vue de biais : u = le long de la rue (vers le haut à droite), v = en travers (vers la droite), z = hauteur.

const INFO := {
	"title": "Pages Jaunes d'Œuf",
	"title_en": "Extra! Extra! Crash!",
	"fr": "Flèches : diriger (Haut : pédaler, Bas : freiner)   Espace : lancer un journal",
	"en": "Arrows: steer (Up: pedal, Down: brake)   Space: throw a paper",
	"goal_fr": "Lance tes journaux sur les maisons marquées : la boîte ou la porte.",
	"goal_en": "Throw your papers at the marked houses: mailbox or door.",
}

const RULES := {
	"order": [["both", "", ""], ["mail", "boîte aux lettres seulement", "mailbox only"], ["grudge", "casse leurs vitres !", "no delivery: smash their windows!"]],
	"paper": [["light", "", ""], ["heavy", "annuaires : lance de près", "phone books: throw from the pavement"], ["few", "journaux comptés, rien à ramasser", "papers are counted, no refills"]],
	"street": [["calm", "", ""], ["night", "tournée de nuit", "night round"], ["ice", "verglas", "black ice"], ["rush", "heure de pointe", "rush hour"], ["dogs", "tous les chiens sont lâchés", "every dog is loose"], ["wind", "gros vent : vise à côté", "strong wind: aim off"]],
	"bike": [["fine", "", ""], ["brakeless", "plus de freins", "no brakes"], ["bees", "un essaim te poursuit : ne traîne pas", "a swarm is after you: keep moving"]],
}
## Vol d'un journal : vitesse en travers, élan vers le haut, pesanteur.
const LIGHT := [390.0, 70.0, 190.0]
const HEAVY := [310.0, 12.0, 300.0]
const WIND := 190.0
const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/paperboy/"
const LOT := 340.0
const V_HOUSE := -190.0
const V_MAIL := -84.0
const V_WALK := -62.0
const V_ROAD := 190.0
const V_FAR := 250.0
const LIVES := 4
const BAG := 10
## largeur dessinée, point au sol dans l'image (pixels d'origine), rayon de choc
const K := {
	"house": [308.0, Vector2(135, 288)], "hedge": [115.0, Vector2(20, 40)], "mail": [44.0, Vector2(22, 67)],
	"bin": [40.0, Vector2(23, 53), 15.0, 46.0], "hydrant": [34.0, Vector2(20, 50), 12.0, 40.0], "cone": [34.0, Vector2(20, 40), 12.0, 40.0], "drain": [96.0, Vector2(48, 28), 22.0],
	"car": [150.0, Vector2(8, 112)], "boy": [92.0, Vector2(38, 120), 11.0, 104.0], "skater": [84.0, Vector2(46, 100), 14.0, 92.0], "dog": [62.0, Vector2(38, 66), 14.0, 84.0],
	"bundle": [46.0, Vector2(28, 42), 26.0, 56.0], "tree": [120.0, Vector2(55, 140)], "lamp": [50.0, Vector2(16, 144)], "flowers": [44.0, Vector2(22, 22)],
}

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var time := 0.0
var time_left := 100.0
var quota := 10
var delivered := 0
var papers := BAG
var lives := LIVES
var pu := 0.0
var pv := -30.0
var speed := 150.0
var lat := 0.0
var crash := 0.0
var inv := 0.0
var cd := 0.0
var length := 8000.0
var cam_u := 0.0
var houses: Array = []
var objs: Array = []
var decor: Array = []
var flying: Array = []

var rules: Dictionary = {}
var flight: Array = LIGHT
var wind := 0.0
var bees := -420.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 4242
	quota = int(data.params.get("pb_quota", 10))
	rules = data.params.rules
	if rules.order == "mail":
		quota = int(ceil(quota * 0.8))
	elif rules.order == "grudge":
		quota = int(ceil(quota * 0.8))
	if rules.street == "wind":
		wind = WIND if rng.randf() < 0.5 else -WIND
	if rules.paper == "heavy":
		flight = HEAVY
	var subs := int(ceil(quota * 1.45))
	if rules.paper == "few":
		papers = subs + 4
	var n := int(ceil(subs * 1.4))
	length = n * LOT + 500.0
	time_left = minf(float(data.params.get("pb_time", 90.0)), length / 120.0)
	# abonnés répartis sur toute la rue
	var is_sub: Array = []
	for i in n:
		is_sub.append(int((i + 1) * subs / float(n)) > int(i * subs / float(n)))
	for i in n:
		var u := 420.0 + i * LOT
		houses.append({"u": u, "sub": is_sub[i], "k": ["a", "b", "c", "d"][rng.randi_range(0, 3)] if is_sub[i] != (rules.order == "grudge") else "x", "ok": false, "miss": false, "broken": [], "mail": 0.0})
		objs.append({"k": "hedge", "u": u - 60.0, "v": V_HOUSE + 14.0, "t": 0.0})
		if rng.randf() < 0.8:
			decor.append({"k": "tree", "s": ["tree_a", "tree_b", "tree_c"][rng.randi_range(0, 2)], "u": u + 225.0, "v": V_HOUSE + rng.randf_range(-40, 12)})
		for j in 3:
			decor.append({"k": "flowers", "s": "flowers", "u": u + rng.randf_range(-40, 250), "v": rng.randf_range(V_HOUSE + 40, V_WALK - 14)})
		if i % 2 == 0:
			decor.append({"k": "lamp", "s": "lamp", "u": u + 250.0, "v": V_ROAD + 14.0})
		_hazards(u, i, n)
	for i in int(length / 95.0) + 14:
		for j in 4:
			if rng.randf() < 0.75:
				decor.append({"k": "tree", "s": ["tree_a", "tree_b", "tree_c"][rng.randi_range(0, 2)], "u": -200.0 + i * 95.0 + rng.randf_range(-35, 35), "v": V_FAR + 70.0 + j * 120.0 + rng.randf_range(-35, 35)})
			else:
				decor.append({"k": "flowers", "s": "flowers", "u": -200.0 + i * 95.0, "v": V_FAR + 60.0 + j * 120.0})

## Au plus deux dangers par parcelle, jamais côte à côte.
func _hazards(u: float, i: int, n: int) -> void:
	if i == 0:
		return
	if i % 4 == 3 and rules.paper != "few":
		objs.append({"k": "bundle", "u": u + 40.0, "v": rng.randf_range(-40, 40), "t": 0.0})
	var hard := 0.45 + 0.4 * i / float(n)
	if rng.randf() < hard:
		objs.append({"k": ["bin", "hydrant", "bin"][rng.randi_range(0, 2)], "u": u + 190.0 + rng.randf_range(0, 60), "v": rng.randf_range(-52, -14), "t": 0.0})
	if rng.randf() < hard:
		objs.append({"k": ["drain", "cone"][rng.randi_range(0, 1)], "u": u + rng.randf_range(0, 130), "v": rng.randf_range(30, 160), "t": 0.0})
	var roll := rng.randi_range(0, 4)
	match rules.street:
		"rush":
			roll = 2 + i % 2
		"dogs":
			roll = 0
	match roll:
		0:
			objs.append({"k": "dog", "u": u + 20.0, "v": V_HOUSE + 40.0, "t": 0.0, "on": false})
		1:
			objs.append({"k": "skater", "u": u + 260.0, "v": -30.0, "t": 0.0, "on": false})
		2:
			objs.append({"k": "car", "s": ["car_red_far", "car_yellow_far"][rng.randi_range(0, 1)], "u": u - 60.0, "v": 118.0, "t": 0.0, "on": false, "vu": 95.0})
		3:
			objs.append({"k": "car", "s": ["car_blue_near", "car_green_near"][rng.randi_range(0, 1)], "u": u + 420.0, "v": 28.0, "t": 0.0, "on": false, "vu": -110.0})

func iso(u: float, v: float, z := 0.0) -> Vector2:
	var du := u - cam_u
	return Vector2(320.0 + (du + v) * 0.86, 392.0 + (v - du) * 0.5 - z)

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	cam_u = lerpf(cam_u, pu + (speed - 150.0) * 0.12, 1.0 - exp(-6.0 * delta))
	for h in houses:
		h.mail = maxf(0.0, h.mail - delta)
	_move_objs(delta)
	_move_papers(delta)
	if finished:
		if crash <= 0.0:
			speed = move_toward(speed, 0.0, 160.0 * delta)
			pu += speed * delta
		return
	time_left -= delta
	inv = maxf(0.0, inv - delta)
	cd -= delta
	_bees(delta)
	if finished:
		return
	if crash > 0.0:
		crash -= delta
		if crash <= 0.0:
			inv = 2.2
			speed = 120.0
			pv = clampf(pv, V_WALK + 12.0, V_ROAD - 14.0)
	else:
		_ride(delta)
	for h in houses:
		if h.sub and not h.ok and not h.miss and h.u + 190.0 < pu - 60.0:
			h.miss = true
	if finished:
		return
	if pu >= length:
		finished = true
		if delivered >= quota:
			GameManager.add_score(500 + int(time_left) * 5 + papers * 10)
			for i in 5:
				fx.burst(Vector2(200 + i * 140, 150), Color.from_hsv(i / 5.0, 0.7, 1.0), 14)
			level_won.emit()
		else:
			level_lost.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

## L'essaim avance sans se fatiguer ; une piqûre coûte une vie et le fait reculer.
func _bees(delta: float) -> void:
	if rules.bike != "bees":
		return
	bees = maxf(bees + (142.0 if crash <= 0.0 else 40.0) * delta, pu - 470.0)
	if bees > pu - 24.0:
		bees = pu - 470.0
		inv = 0.0
		crash = 0.0
		_hit()

func _ride(delta: float) -> void:
	var want := 170.0
	if Input.is_action_pressed("ui_up"):
		want = 275.0
	elif Input.is_action_pressed("ui_down"):
		want = 85.0
	if rules.bike == "brakeless":
		want = maxf(want, 225.0)
	elif pv < V_WALK:
		want = minf(want, 170.0)
	speed = move_toward(speed, want, 260.0 * delta)
	var dir := Input.get_axis("ui_left", "ui_right")
	lat = move_toward(lat, dir * 165.0, (300.0 if rules.street == "ice" else 900.0) * delta)
	pu += speed * delta
	pv = clampf(pv + lat * delta, V_HOUSE + 40.0, V_ROAD - 8.0)
	if Input.is_action_just_pressed("ui_accept") and cd <= 0.0:
		Sfx.play("throw")
		if papers > 0:
			papers -= 1
			cd = 0.22
			flying.append({"u": pu + 14.0, "v": pv - 10.0, "z": 48.0, "vu": speed * 0.45, "vz": flight[1], "t": 0.0, "rest": 0.0})
		else:
			fx.popup(iso(pu, pv, 110), "PLUS DE JOURNAUX" if SaveSystem.lang == "fr" else "NO PAPERS", Color("ff6b5a"))
			cd = 0.5

func _hit() -> void:
	if inv > 0.0 or crash > 0.0 or finished:
		return
	lives -= 1
	crash = 1.3
	lat = 0.0
	fx.shake(9.0)
	fx.puff(iso(pu, pv, 10), Color(1, 1, 1, 0.7), 8)
	fx.burst(iso(pu, pv, 40), Color("ffd52e"), 14)
	fx.popup(iso(pu, pv, 120), "AÏE !" if SaveSystem.lang == "fr" else "OUCH!", Color("ff6b5a"), 20)
	if lives <= 0:
		finished = true
		level_lost.emit()

func _move_objs(delta: float) -> void:
	for o in objs:
		if absf(o.u - pu) > 900.0:
			continue
		o.t += delta
		match o.k:
			"dog":
				if not o.on and o.u - pu < 330.0:
					o.on = true
				if o.on and o.v < V_FAR + 300.0:
					o.v += 135.0 * delta
			"skater":
				if o.u - pu < 620.0:
					o.u -= 95.0 * delta
					o.v = -28.0 + sin(o.t * 1.6) * 20.0
			"car":
				if o.vu > 0.0 and o.u - pu < 420.0 or o.vu < 0.0 and o.u - pu < 760.0:
					o.u += o.vu * delta
		if finished or crash > 0.0:
			continue
		if o.k == "car":
			if pu > o.u - 14.0 and pu < o.u + 120.0 and pv > o.v - 8.0 and pv < o.v + 60.0:
				_hit()
		elif o.k == "hedge":
			if absf(pu - o.u) < 18.0 and pv < o.v + 98.0:
				_hit()
		elif o.k == "bundle":
			if Vector2(o.u - pu, o.v - pv).length() < 34.0:
				o.k = "gone"
				papers = mini(BAG + 5, papers + 7)
				fx.popup(iso(pu, pv, 110), "+7", Color("7dff8a"), 20)
		elif o.k != "gone" and Vector2(o.u - pu, o.v - pv).length() < K[o.k][2] + 9.0:
			_hit()

func _move_papers(delta: float) -> void:
	for p in flying:
		p.t += delta
		if p.rest > 0.0:
			p.rest += delta
			continue
		var v0: float = p.v
		p.u += p.vu * delta
		p.v -= flight[0] * delta
		p.vu += wind * delta
		p.z += p.vz * delta
		p.vz -= flight[2] * delta
		var i := int(floorf((p.u - 420.0 + 60.0) / LOT))
		if i >= 0 and i < houses.size():
			var h: Dictionary = houses[i]
			var x: float = p.u - h.u
			if v0 > V_MAIL and p.v <= V_MAIL and absf(x - 30.0) < 25.0 and p.z < 75.0 and (h.sub and not h.ok) and rules.order != "grudge":
				h.mail = 0.5
				_deliver(h, iso(h.u + 30.0, V_MAIL, 60), 200)
				p.rest = 9.0
				continue
			if p.v <= V_HOUSE + 8.0 and x > 0.0 and x < 170.0:
				p.v = V_HOUSE + 10.0
				var wall := iso(p.u, V_HOUSE, p.z)
				if x > 55.0 and x < 115.0:
					p.v = V_HOUSE + 14.0
					p.z = 9.0
					p.rest = 0.01
					if h.sub and not h.ok and rules.order == "both":
						_deliver(h, wall, 100)
					elif h.sub and not h.ok:
						fx.popup(wall, ("LA BOÎTE !" if SaveSystem.lang == "fr" else "MAILBOX!") if rules.order == "mail" else ("LES VITRES !" if SaveSystem.lang == "fr" else "WINDOWS!"), Color("ffb05a"), 16)
				else:
					var w := 0 if x < 60.0 else 1
					if not w in h.broken and (x > 6.0 and x < 60.0 or x > 110.0 and x < 164.0):
						h.broken.append(w)
						Sfx.play("glass")
						fx.burst(iso(h.u + (33.0 if w == 0 else 137.0), V_HOUSE, 52), Color("bfeaff"), 16, 170.0, 5.0)
						if h.sub and rules.order == "grudge":
							if not h.ok:
								_deliver(h, wall, 150)
						elif h.sub:
							GameManager.add_score(-50)
							fx.popup(wall, "-50", Color("ff6b5a"))
						elif rules.order == "grudge":
							GameManager.add_score(-50)
							fx.popup(wall, "-50", Color("ff6b5a"))
						else:
							GameManager.add_score(50)
							fx.popup(wall, "+50 !", Color("ffe66b"))
					p.rest = 0.01
					p.z = 0.0
				continue
		if p.z <= 0.0:
			p.z = 0.0
			p.rest = 0.01
		elif p.v < V_HOUSE - 200.0:
			p.rest = 9.0
	flying = flying.filter(func(p): return p.rest < 3.0)

func _deliver(h: Dictionary, at: Vector2, pts: int) -> void:
	h.ok = true
	if finished:
		return
	delivered += 1
	GameManager.add_score(pts)
	Sfx.play("ok")
	fx.ring(at, Color("7dff8a"), 50.0)
	fx.burst(at, Color("7dff8a"), 12)
	fx.popup(at + Vector2(0, -30), "+%d" % pts, Color("7dff8a"), 20)
	if delivered == quota:
		fx.popup(Vector2(PW / 2, 180), "QUOTA OK ! FINIS LA RUE" if SaveSystem.lang == "fr" else "QUOTA MET! FINISH THE STREET", Color("7dff8a"), 22)

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

func _spr(n: String, kind: String, at: Vector2, k := 1.0, mod := Color.WHITE) -> void:
	var t := _tex(n)
	var w: float = K[kind][0]
	var orig: float = K[kind][3] if K[kind].size() > 3 else ({"tree": 110.0}.get(kind, w) as float)
	var s := w / orig * k
	draw_texture_rect(t, Rect2(at - K[kind][1] * s, Vector2(orig, orig * t.get_height() / t.get_width()) * s), false, mod)

func _quad(u0: float, u1: float, v0: float, v1: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([iso(u0, v0), iso(u1, v0), iso(u1, v1), iso(u0, v1)]), col)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_ground()
	var list: Array = []
	for h in houses:
		if absf(h.u - cam_u - 100.0) < 900.0:
			_draw_house(h)
	for d in decor:
		var at := iso(d.u, d.v)
		if at.x > -80.0 and at.x < PW + 80.0 and at.y > -20.0 and at.y < PH + 150.0:
			list.append([at.y, d.k, d.s, at, d])
	for o in objs:
		if o.k == "gone" or absf(o.u - cam_u) > 800.0:
			continue
		var at := iso(o.u, o.v)
		var s: String = o.get("s", o.k)
		var y := at.y
		if o.k == "dog":
			s = "dog%d" % (int(o.t * 9.0) % 2)
		elif o.k == "car":
			y = iso(o.u + 50.0, o.v + 26.0).y
		elif o.k == "drain":
			y = -1000.0
		elif o.k == "hedge":
			y = iso(o.u, o.v + 45.0).y
		list.append([y, o.k, s, at, o])
	for h in houses:
		if absf(h.u - cam_u - 100.0) < 900.0:
			var at := iso(h.u + 30.0, V_MAIL)
			list.append([at.y, "mail", "mail_off" if not h.sub else ("mail_ok" if h.ok else "mail_on"), at, h])
	for p in flying:
		list.append([iso(p.u, p.v).y, "paper", "paper", iso(p.u, p.v, p.z), p])
	list.append([iso(pu, pv).y, "me", "", iso(pu, pv), null])
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		match e[1]:
			"me":
				_draw_me(e[3])
			"paper":
				var p: Dictionary = e[4]
				_shadow(iso(p.u, p.v), 11.0)
				draw_set_transform(e[3] + fx.offset, 0.0 if p.rest > 0.0 else p.t * 14.0)
				draw_texture_rect(_tex("paper"), Rect2(-15, -11, 30, 21), false)
				draw_set_transform(fx.offset)
			"car":
				draw_colored_polygon(PackedVector2Array([e[3] + Vector2(-4, 4), e[3] + Vector2(92, -52), e[3] + Vector2(146, -20), e[3] + Vector2(48, 36)]), Color(0, 0, 0, 0.25))
				_spr(e[2], "car", e[3])
			"dog", "skater":
				_shadow(e[3], 24.0)
				_spr(e[2], e[1], e[3])
			"bundle":
				draw_arc(e[3], 34.0 + sin(time * 5.0) * 4.0, 0, TAU, 28, Color(1, 1, 1, 0.5), 3.0, true)
				_spr(e[2], e[1], e[3] - Vector2(0, 4.0 + absf(sin(time * 4.0)) * 8.0))
			_:
				_spr(e[2], e[1], e[3])
	if rules.bike == "bees":
		_draw_bees()
	if rules.street == "night":
		var t := Art._texture("paperboy_night", [[0.0, Color(0.03, 0.03, 0.2, 0)], [0.1, Color(0.03, 0.03, 0.2, 0.1)], [0.2, Color(0.03, 0.03, 0.2, 0.86)], [1.0, Color(0.03, 0.03, 0.2, 0.9)]], true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), Vector2i(256, 256))
		draw_texture_rect(t, Rect2(iso(pu + 60.0, pv - 40.0, 30.0) - Vector2(1250, 1250), Vector2(2500, 2500)), false)
		for d in decor:
			if d.k == "lamp" and absf(d.u - cam_u) < 800.0:
				Art.glow(self, iso(d.u, d.v, 92), 74, Color(1, 0.9, 0.5, 0.75))
		for o in objs:
			if o.k == "car" and absf(o.u - cam_u) < 800.0:
				var front := iso(o.u + (118.0 if o.vu > 0.0 else -6.0), o.v + 26.0, 20.0)
				Art.glow(self, front, 46, Color(1, 1, 0.7, 0.9))
			elif o.k in ["dog", "skater"] and absf(o.u - cam_u) < 800.0:
				Art.glow(self, iso(o.u, o.v, 16), 22, Color(0.6, 1, 0.5, 0.9))
	for h in houses:
		if h.sub and absf(h.u - cam_u - 100.0) < 800.0:
			var at := iso(h.u + 30.0, V_MAIL, 100.0 + (sin(time * 5.0 + h.u) * 5.0 if not h.ok and not h.miss else 0.0))
			draw_texture_rect(_tex("done" if h.ok else ("miss" if h.miss else "want")), Rect2(at - Vector2(21, 40), Vector2(42, 42)), false)
	if wind != 0.0:
		for i in 12:
			var u := cam_u - 500.0 + fposmod(i * 211.0 + time * 420.0 * signf(wind) - cam_u, 1300.0)
			var q := iso(u, -250.0 + i * 47.0, 60.0)
			draw_line(q, q + Vector2(50, -29) * signf(wind), Color(1, 1, 1, 0.55), 3.0, true)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _shadow(at: Vector2, r: float) -> void:
	draw_set_transform(at + fx.offset, 0.0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.25))
	draw_set_transform(fx.offset)

func _draw_bees() -> void:
	_shadow(iso(bees, pv), 30.0)
	for i in 16:
		var a := time * (5.0 + i % 4) + i * 1.7
		var q := iso(bees, pv, 50.0) + Vector2(cos(a) * (14.0 + i * 2.2), sin(a * 1.3) * (10.0 + i * 1.6))
		draw_circle(q + Vector2(0, -4), 4.5, Color(1, 1, 1, 0.55))
		draw_circle(q, 5.0, Color("1a1626"))
		draw_circle(q, 3.6, Color("ffd02e"))

func _draw_house(h: Dictionary) -> void:
	_quad(h.u + 66.0, h.u + 104.0, V_HOUSE + 18.0, V_WALK, Color("d9cbb0") if h.sub else Color("a39a8f"))
	for j in 4:
		_quad(h.u + 66.0, h.u + 104.0, V_HOUSE + 40.0 + j * 25.0, V_HOUSE + 42.0 + j * 25.0, Color(0, 0, 0, 0.14))
	_spr("house_" + h.k, "house", iso(h.u, V_HOUSE))
	for w in h.broken:
		var at := iso(h.u + (18.0 if w == 0 else 122.0), V_HOUSE, 38.0)
		draw_texture_rect(_tex("broken"), Rect2(at - Vector2(6, 64), Vector2(40, 72)), false)

func _draw_me(at: Vector2) -> void:
	_shadow(iso(pu + 24.0, pv), 28.0)
	if crash > 0.0:
		var k := clampf((1.3 - crash) * 3.0, 0.0, 1.0)
		draw_set_transform(at + fx.offset + Vector2(18, -22.0 * sin(k * PI)), 1.5 * k)
		_spr("boy0", "boy", Vector2(-8, 16))
		draw_set_transform(fx.offset)
		for i in 4:
			var a := time * 6.0 + i * TAU / 4.0
			UiTheme.text(self, at + Vector2(40 + cos(a) * 26.0, -46 + sin(a) * 9.0), "*", 18, Color("ffe66b"), 0)
		return
	if inv > 0.0 and int(time * 12.0) % 2 == 0:
		return
	draw_set_transform(at + fx.offset, lat * 0.0011)
	_spr("boy%d" % (int(pu / 22.0) % 3), "boy", Vector2.ZERO)
	draw_set_transform(fx.offset)

func _draw_ground() -> void:
	draw_rect(Rect2(-20, -20, PW + 40, PH + 40), Color("5fb85c"))
	var a := floorf((cam_u - 700.0) / 56.0) * 56.0
	var b := cam_u + 1000.0
	var u := a
	while u < b:
		if int(roundf(u / 56.0)) % 2 == 0:
			_quad(u, u + 56.0, -900.0, V_WALK, Color("6cc566"))
			_quad(u, u + 56.0, V_FAR, 900.0, Color("6cc566"))
		u += 56.0
	_quad(a, b, V_WALK - 6.0, V_WALK, Color("4a9a4c"))
	_quad(a, b, V_WALK, 0.0, Color("d9d3dc"))
	_quad(a, b, V_ROAD + 8.0, V_FAR, Color("d9d3dc"))
	u = a
	while u < b:
		_quad(u, u + 2.5, V_WALK, 0.0, Color("b5adbb"))
		_quad(u, u + 2.5, V_ROAD + 8.0, V_FAR, Color("b5adbb"))
		u += 56.0
	_quad(a, b, 0.0, 8.0, Color("f2eef4"))
	_quad(a, b, 8.0, 14.0, Color("8d8795"))
	_quad(a, b, 14.0, V_ROAD, Color("5b5f70") if rules.street != "ice" else Color("9cc8e4"))
	if rules.street == "ice":
		var g := floorf(a / 90.0) * 90.0
		while g < b:
			for k in 3:
				_quad(g + k * 31.0, g + k * 31.0 + 26.0, 34.0 + fposmod(g * 0.37 + k * 57.0, 130.0), 38.0 + fposmod(g * 0.37 + k * 57.0, 130.0), Color(1, 1, 1, 0.65))
			g += 90.0
	_quad(a, b, V_ROAD, V_ROAD + 8.0, Color("f2eef4"))
	_quad(a, b, 22.0, 25.0, Color("6c7184"))
	u = floorf(a / 112.0) * 112.0
	while u < b:
		_quad(u, u + 56.0, 98.0, 104.0, Color("ffe08a"))
		u += 112.0
	if absf(length - cam_u) < 900.0:
		for i in 12:
			for j in 2:
				_quad(length + j * 16.0, length + j * 16.0 + 16.0, V_WALK + i * 21.0, V_WALK + i * 21.0 + 21.0, Color.WHITE if (i + j) % 2 == 0 else Color("1a1626"))

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 44), Color(0.05, 0.05, 0.12, 0.62))
	for i in LIVES:
		draw_texture_rect(_tex("heart"), Rect2(12 + i * 30, 9, 28, 26), false, Color.WHITE if i < lives else Color(0.1, 0.1, 0.15, 0.7))
	draw_texture_rect(_tex("paper"), Rect2(152, 10, 36, 25), false)
	UiTheme.text(self, Vector2(194, 31), "x%d" % papers, 18, Color.WHITE if papers > 2 else Color("ff6b5a"))
	draw_texture_rect(_tex("mail_on"), Rect2(270, 5, 22, 36), false)
	UiTheme.text(self, Vector2(300, 31), ("LIVRÉS %d/%d" if fr else "DELIVERED %d/%d") % [delivered, quota], 18, Color("7dff8a") if delivered >= quota else Color("ffe66b"))
	UiTheme.bar(self, Rect2(590, 16, 230, 14), clampf(pu / length, 0.0, 1.0), Color("ffd52e"))
	UiTheme.text(self, Vector2(PW - 14, 31), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5050"), 1)
