extends StyleBase
## Session de skate au bord de la mer : on roule, on enchaîne les figures, on encaisse en retombant sur ses roues.

const INFO := {
	"title": "Planche à Bobos",
	"title_en": "Scraped Knees",
	"fr": "Flèches : pousser, freiner, s'équilibrer   Espace : ollie   X en l'air : figure",
	"en": "Arrows: push, brake, balance   Space: ollie   X in the air: trick",
	"goal_fr": "Remplis la jauge du haut : enchaîne figures et barres sans tomber.",
	"goal_en": "Fill the bar at the top: chain tricks and grinds without bailing.",
}

const RULES := {
	"spot": [["mix", "", ""], ["rails", "parc de barres", "rail park"], ["bowls", "cuvettes et tremplins", "bowls and kickers"], ["market", "trottoir encombré", "cluttered pavement"]],
	"rule": [["score", "", ""], ["pairs", "une figure seule ne vaut rien : enchaîne", "single tricks are worthless: combo"], ["list", "figures imposées", "called tricks"], ["letters", "attrape S-K-A-T-E en l'air", "grab S-K-A-T-E mid-air"]],
	"board": [["wood", "", ""], ["moon", "gravité lunaire", "moon gravity"], ["rocket", "planche à réaction : toujours à fond", "jet board: always flat out"], ["spring", "double saut", "double jump"]],
	"jury": [["kind", "", ""], ["fresh", "répéter une figure = 0 point", "repeating a trick = 0 points"], ["knees", "quatre chutes maximum", "four falls at most"]],
}
## Terrains permis par décor (voir setup) : tremplin, table, barre, cuvette, escalier, bancs, muret, plat.
const SPOTS := {"mix": [0, 1, 2, 3, 4, 5, 6, 7], "rails": [1, 2, 4, 5, 6, 2, 5, 7], "bowls": [0, 3, 0, 3, 1, 3, 0, 7], "market": [7, 2, 7, 0, 7, 6, 7, 7]}
const LIST_LEN := 15
const WORD := "SKATE"
const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/skate/"
const G := 1350.0
const OLLIE := 540.0
const BASE := 440.0
const ME := 300.0
## nom, points, durée
const TRICKS := {
	"flip": ["KICKFLIP", 100, 0.40], "shove": ["360 SHOVE-IT", 140, 0.46], "heel": ["HEELFLIP", 120, 0.40], "back": ["BACKFLIP", 300, 0.62], "grab": ["GRAB", 90, 0.36],
}

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var time := 0.0
var time_left := 70.0
var target := 3000
var points := 0
var px := 100.0
var py := BASE
var vx := 260.0
var vy := 0.0
var ang := 0.0
var state := "ride"
var fall := 0.0
var inv := 0.0
var trick := ""
var trick_t := 0.0
var grind := {}
var bal := 0.0
var bal_v := 0.0
var grind_acc := 0.0
var combo: Array = []
var combo_pts := 0
var push_t := 0.0
var cam := Vector2.ZERO
var pts := PackedVector2Array()
var kinds: Array = []
var rails: Array = []
var obs: Array = []
var stairs: Array = []
var decor: Array = []
var spot := 0

var rules: Dictionary = {}
var grav := G
var orders: Array = []        # figures imposées, dans l'ordre
var done := 0                 # figures imposées réussies
var letters: Array = []       # {x, got}
var last_trick := ""
var falls := 4
var spare := false            # second saut encore disponible

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 9091
	time_left = float(data.params.get("skate_time", 70.0))
	var n := int(data.params.get("skate_features", 8))
	target = int(round(time_left * (36.0 + n * 1.5) / 100.0)) * 100
	rules = data.params.rules
	if rules.jury != "fresh":
		target = int(target * 1.6 / 100.0) * 100
	match rules.rule:
		"pairs":
			target = int(target * (0.55 if rules.jury == "fresh" else 0.9) / 100.0) * 100
		"letters":
			target = int(target * 0.5 / 100.0) * 100
			for i in WORD.length():
				letters.append({"x": 1900.0 + i * 1500.0, "got": false})
		"list":
			var names := TRICKS.keys()
			for i in LIST_LEN:
				var t: String = names[rng.randi_range(0, names.size() - 1)]
				orders.append(t if i == 0 or t != orders[-1] else names[(names.find(t) + 1) % names.size()])
	if rules.spot == "market":
		target = int(target * 0.8 / 100.0) * 100
	if rules.board == "rocket" and rules.spot == "bowls":
		target = int(target * (0.6 if rules.jury == "fresh" else 0.35) / 100.0) * 100
	if rules.board == "moon":
		grav = G * 0.62
	pts.append(Vector2(-900, BASE))
	_go(1500.0, 0.0, "flat")
	var y := BASE
	var last := -1
	while pts[-1].x < time_left * 440.0 + 2500.0:
		_go(rng.randf_range(250, 380), 0.0, "flat")
		var pick := rng.randi_range(0, 7)
		var k: int = SPOTS[rules.spot][pick]
		if k == last:
			k = SPOTS[rules.spot][(pick + 3) % 8]
		last = k
		y = pts[-1].y
		if k == 4 and y > BASE + 60.0:
			k = 7
		var x := pts[-1].x
		match k:
			0: # tremplin
				_go(140, -66, "wood")
				_go(2, 66, "wood")
				_go(330, 0, "flat")
			1: # table avec barre
				_go(130, -56, "wood")
				rails.append({"a": Vector2(pts[-1].x + 40, y - 56 - 34), "b": Vector2(pts[-1].x + 230, y - 56 - 34), "k": "rail"})
				_go(270, 0, "wood")
				_go(150, 56, "wood")
			2: # barre au sol
				rails.append({"a": Vector2(x + 60, y - 44), "b": Vector2(x + 340, y - 44), "k": "rail"})
				_go(400, 0, "flat")
			3: # cuvette
				for i in 12:
					var h := (1.0 - cos((i + 1) / 12.0 * TAU)) * 38.0 - (1.0 - cos(i / 12.0 * TAU)) * 38.0
					_go(36, h, "bowl")
			4: # escalier et sa rampe
				stairs.append({"x": x, "y": y})
				rails.append({"a": Vector2(x - 24, y - 44), "b": Vector2(x + 184, y + 72 - 44), "k": "hand"})
				_go(160, 72, "stairs")
				_go(200, 0, "flat")
			5: # bancs
				rails.append({"a": Vector2(x + 50, y - 46), "b": Vector2(x + 220, y - 46), "k": "bench"})
				if rng.randf() < 0.6:
					rails.append({"a": Vector2(x + 430, y - 46), "b": Vector2(x + 600, y - 46), "k": "bench"})
				_go(640, 0, "flat")
			6: # muret
				rails.append({"a": Vector2(x + 40, y - 42), "b": Vector2(x + 270, y - 42), "k": "ledge"})
				_go(320, 0, "flat")
			7:
				if y > BASE:
					_go(230, BASE - y, "flat")
				else:
					_go(150, 0, "flat")
		if rng.randf() < 0.3 + n * 0.035 or rules.spot == "market":
			_go(230, 0, "flat")
			obs.append({"k": ["cone", "bin", "barrier"][rng.randi_range(0, 2)], "x": pts[-1].x, "y": pts[-1].y, "hit": 0.0})
			_go(170, 0, "flat")
	var bx := -900.0
	while bx < pts[-1].x * 0.5:
		decor.append({"k": ["shop_a", "shop_b", "shop_c", "shop_d"][rng.randi_range(0, 3)], "x": bx})
		bx += rng.randf_range(215, 330)

func _go(w: float, h: float, kind: String) -> void:
	pts.append(pts[-1] + Vector2(w, h))
	kinds.append(kind)

func _seg(x: float) -> int:
	var lo := 0
	var hi := pts.size() - 2
	while lo < hi:
		var m := (lo + hi + 1) / 2
		if pts[m].x <= x:
			lo = m
		else:
			hi = m - 1
	return lo

func gy(x: float) -> float:
	var i := _seg(x)
	return lerpf(pts[i].y, pts[i + 1].y, clampf((x - pts[i].x) / (pts[i + 1].x - pts[i].x), 0.0, 1.0))

func slope(x: float) -> float:
	var i := _seg(x)
	var d := pts[i + 1] - pts[i]
	return 0.0 if d.x < 10.0 else d.y / d.x

func rail_y(r: Dictionary, x: float) -> float:
	return lerpf(r.a.y, r.b.y, (x - r.a.x) / (r.b.x - r.a.x))

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	for o in obs:
		if o.hit > 0.0:
			o.hit += delta
	if not finished:
		time_left -= delta
	inv = maxf(0.0, inv - delta)
	push_t = maxf(0.0, push_t - delta)
	match state:
		"ride":
			_ride(delta)
		"air":
			_air(delta)
		"grind":
			_grind(delta)
		"fall":
			fall -= delta
			vx = move_toward(vx, 0.0, 420.0 * delta)
			px += vx * delta
			vy += grav * delta
			py = minf(py + vy * delta, gy(px))
			if fall <= 0.0 and not finished:
				state = "ride"
				inv = 1.6
				vx = 160.0
				ang = 0.0
	var want := Vector2(px - ME + clampf(vx - 260.0, -60.0, 160.0) * 0.4, lerpf(gy(px), py, 0.35) - 420.0)
	cam = cam.lerp(want, 1.0 - exp(-7.0 * delta)) if time > 0.1 else want
	if finished:
		return
	_letters()
	if _done():
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		for i in 7:
			fx.burst(Vector2(120 + i * 120, 140), Color.from_hsv(i / 7.0, 0.7, 1.0), 14)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _done() -> bool:
	match rules.rule:
		"list":
			return done >= orders.size()
		"letters":
			return points >= target and letters.all(func(l: Dictionary) -> bool: return l.got)
	return points >= target

## Les lettres flottent à hauteur de saut ; une lettre ratée revient plus loin.
func _letters() -> void:
	for i in letters.size():
		var l: Dictionary = letters[i]
		if l.got:
			continue
		if absf(l.x - px) < 46.0 and absf(letter_y(l) - (py - 50.0)) < 54.0 and state != "fall":
			l.got = true
			Sfx.play("gem", 1.0 + i * 0.08)
			fx.ring(_scr(Vector2(l.x, letter_y(l))), Color("ffe066"), 60.0)
			GameManager.add_score(50)
		elif l.x < px - 260.0:
			var far := px + 900.0
			for o in letters:
				if not o.got:
					far = maxf(far, o.x + 900.0)
			l.x = far

func letter_y(l: Dictionary) -> float:
	return gy(l.x) - 158.0

func _ride(delta: float) -> void:
	var dir := 0.0 if finished else Input.get_axis("ui_left", "ui_right")
	var want := 270.0 + (130.0 * dir if dir > 0.0 else 130.0 * dir)
	if rules.board == "rocket":
		want = 440.0
		fx.burst(_scr(Vector2(px - 42, py - 8)), Color("ffa02e"), 1, 120.0, 5.0, 0.0)
	if finished:
		want = 0.0
	if dir > 0.0 and push_t <= 0.0 and vx < 390.0:
		push_t = 0.55
	vx = move_toward(vx, want, 240.0 * delta)
	var s0 := slope(px)
	vx = clampf(vx + s0 * 330.0 * delta, 60.0, 470.0)
	var py0 := py
	px += vx * delta
	var g := gy(px)
	var up := s0 * vx
	ang = lerp_angle(ang, atan(slope(px)), 1.0 - exp(-16.0 * delta))
	if g > py0 + up * delta + 7.0:
		state = "air"
		vy = minf(up * 1.35, -40.0)
		if s0 < -0.3:
			vy = minf(vy, -330.0)
			Sfx.play("jump")
			fx.puff(_scr(Vector2(px, py)), Color(1, 1, 1, 0.6), 4)
		py = py0
		return
	py = g
	if not finished and Input.is_action_just_pressed("ui_accept"):
		_jump(minf(up, 0.0))
		return
	if inv <= 0.0:
		for o in obs:
			if o.hit == 0.0 and absf(o.x - px) < (44.0 if o.k == "barrier" else 24.0):
				o.hit = 0.01
				_bail()
				return

func _jump(carry := 0.0) -> void:
	state = "air"
	spare = rules.board == "spring"
	vy = -OLLIE + carry * 0.6
	Sfx.play("jump")
	fx.puff(_scr(Vector2(px - 20, py)), Color(1, 1, 1, 0.7), 4)

func _air(delta: float) -> void:
	var y0 := py
	var x0 := px
	vy += grav * (0.82 if vy < 0.0 and Input.is_action_pressed("ui_accept") else 1.0) * delta
	px += vx * delta
	py += vy * delta
	ang = lerp_angle(ang, 0.0, 1.0 - exp(-5.0 * delta))
	if spare and not finished and Input.is_action_just_pressed("ui_accept"):
		spare = false
		vy = -OLLIE * 0.85
		Sfx.play("jump_high")
		fx.ring(_scr(Vector2(px, py)), Color("8fe8ff"), 46.0)
	if trick != "":
		trick_t += delta
		if trick_t >= TRICKS[trick][2]:
			_add(TRICKS[trick][0], TRICKS[trick][1])
			trick = ""
	elif not finished and Input.is_action_just_pressed("btn_b"):
		Sfx.play("swish")
		trick_t = 0.0
		if Input.is_action_pressed("ui_up"):
			trick = "back"
		elif Input.is_action_pressed("ui_down"):
			trick = "grab"
		elif Input.is_action_pressed("ui_left"):
			trick = "shove"
		elif Input.is_action_pressed("ui_right"):
			trick = "heel"
		else:
			trick = "flip"
	if vy > 0.0:
		for r in rails:
			if px >= r.a.x - 6.0 and px <= r.b.x - 10.0 and y0 <= rail_y(r, x0) + 5.0 and py >= rail_y(r, px) - 3.0:
				if trick != "" and trick_t < TRICKS[trick][2] * 0.62:
					_bail()
					return
				if trick != "":
					_add(TRICKS[trick][0], TRICKS[trick][1])
					trick = ""
				state = "grind"
				grind = r
				bal = 0.0
				bal_v = 0.35 if rng.randf() < 0.5 else -0.35
				grind_acc = 0.0
				vx = maxf(vx, 250.0)
				_add("GRIND" if r.k in ["rail", "hand"] else "SLIDE", 60)
				return
	for o in obs:
		if o.hit == 0.0 and inv <= 0.0 and absf(o.x - px) < (38.0 if o.k == "barrier" else 18.0) and py > o.y - 34.0:
			o.hit = 0.01
			_bail()
			return
	var g := gy(px)
	if py >= g and vy > slope(px) * vx - 60.0:
		py = g
		if trick != "" and trick_t < TRICKS[trick][2] * 0.72:
			_bail()
			return
		if trick != "":
			_add(TRICKS[trick][0], TRICKS[trick][1])
			trick = ""
		_land()

func _land() -> void:
	state = "ride"
	Sfx.play("bump", 1.0, -3.0)
	fx.puff(_scr(Vector2(px, py)), Color(1, 1, 1, 0.7), 5)
	if combo_pts > 0:
		var total := combo_pts * combo.size()
		if rules.rule == "pairs" and combo.size() < 2:
			fx.popup(_scr(Vector2(px, py - 130)), "SEULE : 0" if SaveSystem.lang == "fr" else "SINGLE: 0", Color("ff8a7a"), 18)
			combo.clear()
			combo_pts = 0
			return
		points += total
		GameManager.add_score(total)
		fx.popup(_scr(Vector2(px, py - 130)), "+%d" % total, Color("ffe066") if combo.size() < 3 else Color("ff5a8a"), 22 if combo.size() < 3 else 28)
		if combo.size() >= 3:
			Sfx.play("gem")
			fx.ring(_scr(Vector2(px, py - 40)), Color("ffe066"), 70.0)
	combo.clear()
	combo_pts = 0

func _add(n: String, p: int) -> void:
	if rules.jury == "fresh" and n == last_trick:
		fx.popup(_scr(Vector2(px + 20, py - 110)), "DÉJÀ VU !" if SaveSystem.lang == "fr" else "SEEN IT!", Color("ff8a7a"), 16)
		return
	last_trick = n
	combo.append(n)
	combo_pts += p
	fx.popup(_scr(Vector2(px + 20, py - 110)), n, Color.WHITE, 14)
	if done < orders.size() and TRICKS[orders[done]][0] == n:
		done += 1
		Sfx.play("ok", 1.0 + done * 0.04)
		fx.ring(_scr(Vector2(px, py - 40)), Color("7dff8a"), 60.0)

func _grind(delta: float) -> void:
	px += vx * delta
	py = rail_y(grind, px)
	ang = lerp_angle(ang, (grind.b - grind.a).angle(), 1.0 - exp(-20.0 * delta))
	grind_acc += 260.0 * delta
	combo_pts += int(grind_acc)
	grind_acc -= int(grind_acc)
	bal_v += (bal * 5.0 + sin(time * 2.7) * 0.6) * delta
	bal_v += Input.get_axis("ui_left", "ui_right") * 6.5 * delta
	bal_v = clampf(bal_v, -1.6, 1.6)
	bal += bal_v * delta
	if int(time * 60.0) % 2 == 0:
		Sfx.play("skid")
		fx.burst(_scr(Vector2(px - 24, py)), Color("ffd52e"), 2, 150.0, 3.0)
	if absf(bal) > 1.0:
		_bail()
	elif not finished and Input.is_action_just_pressed("ui_accept"):
		_jump()
	elif px > grind.b.x:
		state = "air"
		vy = -150.0

func _bail() -> void:
	state = "fall"
	if rules.jury == "knees" and not finished:
		falls -= 1
		if falls <= 0:
			finished = true
			level_lost.emit()
	fall = 1.15
	trick = ""
	vy = minf(vy, -120.0) if vy < 0.0 else -160.0
	vx = minf(vx, 230.0)
	fx.shake(8.0)
	fx.puff(_scr(Vector2(px, py)), Color(1, 1, 1, 0.8), 8)
	var lost := combo_pts > 0
	combo.clear()
	combo_pts = 0
	fx.popup(_scr(Vector2(px, py - 110)), ("COMBO PERDU" if lost else "AÏE !") if SaveSystem.lang == "fr" else ("COMBO LOST" if lost else "OUCH!"), Color("ff5a4e"), 18)

# ---------------------------------------------------------------- dessin

func _scr(w: Vector2) -> Vector2:
	return w - cam

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

## Image posée au sol, centrée en x, de hauteur h.
func _stand(n: String, at: Vector2, h: float, rot := 0.0) -> void:
	var t := _tex(n)
	var w := h * t.get_width() / t.get_height()
	draw_set_transform(at + fx.offset, rot)
	draw_texture_rect(t, Rect2(-w / 2, -h, w, h), false)
	draw_set_transform(fx.offset)

func _draw() -> void:
	draw_set_transform(fx.offset)
	draw_polygon(PackedVector2Array([Vector2(-20, -20), Vector2(PW + 20, -20), Vector2(PW + 20, 330), Vector2(-20, 330)]), PackedColorArray([Color("35b6d6"), Color("35b6d6"), Color("d9f6ee"), Color("d9f6ee")]))
	draw_circle(Vector2(770, 110), 62, Color(1, 1, 0.85, 0.25))
	draw_circle(Vector2(770, 110), 44, Color("fff6c9"))
	for i in 5:
		var cx := fposmod(i * 260.0 - cam.x * 0.03 - time * 5.0, 1240.0) - 140.0
		var cy := 70.0 + (i * 53) % 90
		for q in [[0, 0, 26], [28, -10, 32], [58, 0, 24], [30, 8, 26]]:
			draw_circle(Vector2(cx + q[0], cy + q[1]), q[2], Color(1, 1, 1, 0.85))
	var oy := -cam.y
	var cs := fposmod(cam.x * 0.06, 1024.0)
	draw_texture_rect(_tex("city"), Rect2(-cs, 150 + oy * 0.2, 2048, 182), true)
	draw_rect(Rect2(-20, 318 + oy * 0.2, PW + 40, 160), Color("2fa3c4"))
	for i in 14:
		draw_rect(Rect2(fposmod(i * 83.0 - cam.x * 0.08, PW + 80.0) - 40.0, 328 + (i * 37) % 40 + oy * 0.2, 34, 3), Color(1, 1, 1, 0.5))
	for i in 3:
		var bx := fposmod(i * 400.0 - cam.x * 0.1 + time * 20.0, PW + 200.0) - 100.0
		draw_texture_rect(_tex("gull"), Rect2(bx, 120 + i * 34 + sin(time * 2.0 + i) * 8.0, 34, 18), false)
	for d in decor:
		var x: float = d.x - cam.x * 0.45
		if x > -300.0 and x < PW + 60.0:
			var t := _tex(d.k)
			draw_texture_rect(t, Rect2(x, 412 + oy * 0.5 - t.get_height() / 1.2, t.get_width() / 1.2, t.get_height() / 1.2), false)
	for i in 5:
		var k := int(floorf((cam.x * 0.7) / 260.0)) + i
		_stand("palm_a" if k % 2 == 0 else "palm_b", Vector2(k * 260.0 - cam.x * 0.7 + (k * 97) % 90, 440 + oy * 0.7), 270 if k % 2 == 0 else 220)
	_draw_wall()
	_draw_ground()
	for r in rails:
		if r.b.x > cam.x - 60.0 and r.a.x < cam.x + PW + 60.0:
			_draw_rail(r)
	for o in obs:
		var at := _scr(Vector2(o.x, o.y))
		if at.x > -80.0 and at.x < PW + 80.0:
			var h: float = {"cone": 46.0, "bin": 58.0, "barrier": 50.0}[o.k]
			if o.hit > 0.0:
				at += Vector2(o.hit * 240.0, -sin(minf(o.hit * 3.0, PI)) * 90.0)
			_stand(o.k, at + Vector2(0, 4), h, minf(o.hit * 5.0, 1.57))
	for i in letters.size():
		var l: Dictionary = letters[i]
		if not l.got and absf(l.x - cam.x - PW / 2) < PW / 2 + 50.0:
			var q := _scr(Vector2(l.x, letter_y(l) + sin(time * 4.0 + i) * 6.0))
			draw_circle(q, 31, Color("1a1626"))
			draw_circle(q, 27, Color("ffd52e"))
			UiTheme.text(self, q + Vector2(1, 13), WORD[i], 34, Color("d83a6a"), 0)
	_draw_me()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, Vector2.ZERO)
	_draw_hud()

func _draw_wall() -> void:
	var w := 640.0
	var x := -fposmod(cam.x * 0.85, w)
	draw_texture_rect(_tex("wall"), Rect2(x, 306 - cam.y * 0.85, w * 3, 148), true)
	draw_rect(Rect2(-20, 451 - cam.y * 0.85, PW + 40, 300), Color("b9c4c9"))

func _draw_ground() -> void:
	var i0 := _seg(cam.x - 40.0)
	var line := PackedVector2Array()
	for i in range(i0, pts.size() - 1):
		var a := pts[i] - cam
		var b := pts[i + 1] - cam
		if a.x > PW + 40.0:
			break
		if b.x - a.x > 3.0:
			var top := Color("dfe4e2")
			var low := Color("8f9ba6")
			if kinds[i] == "wood":
				top = Color("f0b56a")
				low = Color("a8703a")
			elif kinds[i] == "bowl":
				top = Color("bfe6ea")
				low = Color("5f9fb0")
			draw_polygon(PackedVector2Array([a, b, Vector2(b.x, maxf(PH, maxf(a.y, b.y)) + 40), Vector2(a.x, maxf(PH, maxf(a.y, b.y)) + 40)]), PackedColorArray([top, top, low, low]))
		if line.is_empty():
			line.append(a)
		line.append(b)
	# joints des dalles
	var sx := floorf(cam.x / 120.0) * 120.0
	while sx < cam.x + PW + 120.0:
		if kinds[_seg(sx)] != "stairs":
			var y := gy(sx) - cam.y
			draw_line(Vector2(sx - cam.x, y + 6), Vector2(sx - cam.x - 26, PH + 30), Color(0, 0, 0, 0.13), 2.5)
			var h := int(sx / 120.0) * 7919
			draw_line(Vector2(sx - cam.x + 30 + h % 40, y + 34 + h % 23), Vector2(sx - cam.x + 58 + h % 40, y + 34 + h % 23), Color(1, 1, 1, 0.35), 3.0)
		sx += 120.0
	for s in stairs:
		var at := _scr(Vector2(s.x, s.y))
		if at.x > -200.0 and at.x < PW + 40.0:
			for j in 6:
				var q := at + Vector2(j * 160.0 / 6.0, j * 12.0)
				draw_rect(Rect2(q, Vector2(160.0 / 6.0 + 1, 100)), Color("f2efe6").darkened(j * 0.03))
				draw_rect(Rect2(q, Vector2(160.0 / 6.0 + 1, 4)), Color.WHITE)
				draw_line(q + Vector2(160.0 / 6.0, 0), q + Vector2(160.0 / 6.0, 12), Color("8a8f9c"), 3.0)
	draw_polyline(line, Color("1a1626"), 4.0, true)

func _draw_rail(r: Dictionary) -> void:
	var a := _scr(r.a)
	var b := _scr(r.b)
	match r.k:
		"bench":
			draw_texture_rect(_tex("bench"), Rect2(a.x - 4, a.y - 5, b.x - a.x + 8, 56), false)
		"ledge":
			draw_texture_rect(_tex("ledge"), Rect2(a.x - 4, a.y - 4, b.x - a.x + 8, 50), false)
		_:
			for k in 3:
				var q := a.lerp(b, 0.08 + k * 0.42)
				var g := gy(q.x + cam.x) - cam.y + 3.0
				draw_line(q, Vector2(q.x, g), Color("1a1626"), 11.0)
				draw_line(q, Vector2(q.x, g), Color("ffd52e"), 5.0)
			draw_line(a - Vector2(4, 0), b + Vector2(4, 0), Color("1a1626"), 14.0)
			draw_line(a, b, Color("ff5a8a"), 8.0)
			draw_line(a + Vector2(0, -2), b + Vector2(0, -2), Color("ffc2d6"), 2.5)

func _draw_me() -> void:
	var at := _scr(Vector2(px, py))
	var g := gy(px) - cam.y
	draw_set_transform(Vector2(at.x, g + 2) + fx.offset, atan(slope(px)), Vector2(1, 0.25))
	draw_circle(Vector2.ZERO, clampf(38.0 - (g - at.y) * 0.1, 14.0, 38.0), Color(0, 0, 0, 0.28))
	draw_set_transform(fx.offset)
	if inv > 0.0 and int(time * 14.0) % 2 == 0:
		return
	if state == "fall":
		var k := clampf((1.15 - fall) * 2.2, 0.0, 1.0)
		draw_set_transform(at + Vector2(60.0 * k + 20, -8 - 60.0 * sin(k * PI)) + fx.offset, k * 5.0)
		draw_texture_rect(_tex("board"), Rect2(-34, -9, 68, 18), false)
		draw_set_transform(at + Vector2(0, 16.0 * k) + fx.offset, 0.5 * k)
		draw_texture_rect(_tex("fall"), Rect2(-66, -110, 114, 123), false)
		for i in 3:
			var a := time * 7.0 + i * TAU / 3.0
			draw_texture_rect(_tex("star"), Rect2(Vector2(20 + cos(a) * 28.0 - 8, -92 + sin(a) * 9.0), Vector2(16, 16)), false)
		draw_set_transform(fx.offset)
		return
	var pose := "ride"
	var board_r := 0.0
	var sq := Vector2.ONE
	var under := false
	var lift := 0.0
	var body_r := ang
	if state == "ride":
		if push_t > 0.28:
			pose = "push"
		elif vx > 380.0:
			pose = "crouch"
	elif state == "grind":
		pose = "crouch"
		body_r += bal * 0.6
	else:
		pose = "air" if vy < 120.0 else "crouch"
		if trick != "":
			var k: float = clampf(trick_t / TRICKS[trick][2], 0.0, 1.0)
			pose = "air"
			match trick:
				"flip", "heel":
					var c := cos(k * TAU * (1.0 if trick == "flip" else -1.0))
					sq.y = maxf(0.25, absf(c)) if c > 0.0 else 1.0
					under = c < 0.0
					lift = 14.0 * sin(k * PI)
				"shove":
					sq.x = cos(k * TAU)
					lift = 8.0 * sin(k * PI)
				"back":
					body_r = -k * TAU
				"grab":
					pose = "grab"
	draw_set_transform(at + Vector2(0, -44) + fx.offset, body_r)
	var bt := _tex("board_under" if under else "board")
	draw_set_transform(at + Vector2(0, -44) + Vector2(0, 34 + lift).rotated(body_r) + fx.offset, body_r + board_r, sq)
	draw_texture_rect(bt, Rect2(-38, -9 if not under else -13, 76, 20 if not under else 27), false)
	draw_set_transform(at + Vector2(0, -44) + fx.offset, body_r)
	draw_texture_rect(_tex(pose), Rect2(-57, -85 - lift * 0.5, 114, 123), false)
	draw_set_transform(fx.offset)
	if state == "grind":
		var c := at + Vector2(0, -150)
		draw_arc(c + Vector2(0, 46), 60, PI * 1.2, PI * 1.8, 24, Color("1a1626"), 13.0, true)
		draw_arc(c + Vector2(0, 46), 60, PI * 1.2, PI * 1.8, 24, Color("ff5a4e"), 7.0, true)
		draw_arc(c + Vector2(0, 46), 60, PI * 1.33, PI * 1.67, 24, Color("5fe08a"), 7.0, true)
		var a := PI * 1.5 + bal * PI * 0.3
		draw_circle(c + Vector2(0, 46) + Vector2.from_angle(a) * 60.0, 9, Color("1a1626"))
		draw_circle(c + Vector2(0, 46) + Vector2.from_angle(a) * 60.0, 6, Color.WHITE)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 44), Color(0.1, 0.08, 0.15, 0.7))
	draw_texture_rect(_tex("star"), Rect2(12, 7, 30, 30), false)
	var listed: bool = rules.rule == "list"
	UiTheme.text(self, Vector2(50, 32), "%d / %d" % ([done, orders.size()] if listed else [points, target]), 18, Color("ffe066"))
	UiTheme.bar(self, Rect2(330, 16, 330, 14), clampf(done / float(orders.size()) if listed else points / float(target), 0.0, 1.0), Color("ff5a8a"))
	if listed and done < orders.size():
		draw_rect(Rect2(270, 48, 420, 38), Color(0.1, 0.08, 0.15, 0.75))
		UiTheme.text(self, Vector2(480, 75), TRICKS[orders[done]][0] + " : " + {"flip": "X", "shove": "← + X", "heel": "→ + X", "back": "↑ + X", "grab": "↓ + X"}[orders[done]], 20, Color("7dff8a"), 0)
	for i in letters.size():
		UiTheme.text(self, Vector2(400 + i * 40, 80), WORD[i], 28, Color("ffd52e") if letters[i].got else Color(0.1, 0.08, 0.15, 0.5), 0)
	if rules.jury == "knees":
		for i in 4:
			draw_texture_rect(_tex("board"), Rect2(PW - 76 - i * 66, 54, 56, 15), false, Color.WHITE if i < falls else Color(0, 0, 0, 0.35))
	UiTheme.text(self, Vector2(PW - 14, 32), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5a4e"), 1)
	if combo_pts > 0:
		var s := " + ".join(combo.slice(-3))
		draw_rect(Rect2(0, 488, PW, 40), Color(0.1, 0.08, 0.15, 0.6))
		UiTheme.text(self, Vector2(PW / 2, 516), "%s   %d x %d" % [s, combo_pts, combo.size()], 18, Color.WHITE, 0)
	elif time < 5.0:
		UiTheme.text(self, Vector2(PW / 2, 120), "ESPACE PUIS X EN L'AIR !" if fr else "SPACE THEN X IN THE AIR!", 20, Color.WHITE, 0)
