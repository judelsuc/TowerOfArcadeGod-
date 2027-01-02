extends StyleBase

const INFO := {
	"title": "Boue Royale",
	"title_en": "Mud Royale",
	"fr": "Flèches : Droite accélère, Gauche freine, en l'air pencher   Espace : turbo",
	"en": "Arrows: Right gas, Left brake, lean in the air   Space: turbo",
	"goal_fr": "Atteins l'arrivée à temps. Retombe à plat, gare à la surchauffe.",
	"goal_en": "Reach the finish in time. Land level and don't overheat.",
}

const RULES := {
	"goal": [["clock", "", ""], ["flips", "fais aussi 2 saltos", "also land 2 flips"], ["stars", "attrape assez d'étoiles en vol", "catch enough stars mid-air"], ["first", "premier ou rien", "first place or nothing"]],
	"ground": [["dirt", "", ""], ["moon", "gravité lunaire", "moon gravity"], ["swamp", "marécage : saute la boue", "swamp: jump the mud"]],
	"engine": [["turbo", "", ""], ["earned", "turbo à gagner : sauts parfaits, saltos", "earn turbo: perfect jumps, flips"], ["jammed", "turbo coincé : Espace pour souffler", "turbo stuck on: Space to cool down"]],
	"risk": [["none", "", ""], ["boulder", "un rocher géant te poursuit", "a giant boulder chases you"], ["eggs", "six œufs à bord : atterris à plat", "six eggs: land level"], ["fragile", "trois chutes et c'est fini", "three crashes and it's over"]],
}
const FLIPS := 2
const STAR_R := 58.0
const BOULDER_R := 120.0
const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/motocross/"
const BASE := 440.0
const G := 800.0
const VMAX := 390.0
const TURBO := 590.0
const CELL := 10.0
const WHEEL := 30.0

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var time := 0.0
var time_left := 60.0
var length := 15000.0
var ground := PackedFloat32Array()
var mud: Array = []
var props: Array = []
var me := {}
var rivals: Array = []
var heat := 0.0
var hot := 0.0
var turbo := false
var cam := Vector2.ZERO
var man := StickMan.new()

var rules: Dictionary = {}
var grav := G
var spin := 3.9               # vitesse de rotation en l'air
var flips_done := 0
var stars: Array = []         # {p, got}
var stars_got := 0
var stars_need := 0
var lives := 6                # œufs ou chutes permises
var boulder := -1100.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 6060
	time_left = data.params.get("mx_time", 60.0)
	rules = data.params.rules
	length = time_left * 300.0
	match rules.ground:
		"moon":
			grav = G * 0.55
			spin = 3.1
		"swamp":
			length *= 0.85
	if rules.engine == "earned":
		length *= 0.84 if rules.goal != "flips" else 0.95
		heat = 1.0 if rules.goal != "flips" else 0.4
	if rules.goal == "flips":
		spin *= 2.25
		length *= 0.95
	if rules.risk == "fragile":
		lives = 3
	_build()
	me = _bike(140.0, "hero.svg", VMAX)
	for i in 3:
		rivals.append(_bike(200.0 + i * 60.0, ["rival_blue.svg", "rival_green.svg", "rival_violet.svg"][i], rng.randf_range(350, 420) if rules.goal != "first" else rng.randf_range(325, 372)))
	cam = _cam_target()

func _bike(x: float, img: String, top: float) -> Dictionary:
	return {"x": x, "y": gy(x), "vx": 0.0, "vy": 0.0, "a": 0.0, "w": 0.0, "air": false, "turn": 0.0, "crash": 0.0, "roll": 0.0, "img": img, "top": top}

# --- terrain : hauteur du sol tous les CELL pixels ---

func _build() -> void:
	var pts: Array = [Vector2(0, 0), Vector2(700, 0)]
	var kinds := [0, 1, 2, 3, 4, 5, 6]
	if rules.ground == "swamp":
		kinds = [0, 2, 3, 4, 6] if rules.goal != "flips" else [0, 7, 4, 7, 6]
	elif rules.goal == "flips":
		kinds = [7, 3, 4, 7, 5, 6, 7]
	var bag: Array = []
	while pts[-1].x < length - 1200.0:
		if bag.is_empty():
			bag = kinds.duplicate()
			for i in range(bag.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp: int = bag[i]
				bag[i] = bag[j]
				bag[j] = tmp
		var s := rng.randf_range(0.85, 1.2)
		var add: Array = []
		match bag.pop_back():
			0: add = [[75, 40], [100, 0]]
			1:
				for i in rng.randi_range(3, 5):
					add.append_array([[75, 26], [75, 0]])
			2: add = [[150, 100], [230, 100], [190, 0]]
			3: add = [[140, 92], [120, 10], [90, 10], [120, 78], [180, 0]]
			4: add = [[250, 145], [130, 145], [440, 0]]
			5:
				mud.append(Vector2(pts[-1].x + 40.0, pts[-1].x + 40.0 + 240.0 * s))
				add = [[330, 0]]
			7: add = [[240, 185], [70, 30], [330, 0]]
			6: add = [[190, 125], [250, 40], [140, 105], [240, 0]]
		for i in add.size():
			# étoiles au-dessus de chaque lèvre de tremplin
			var high: float = add[i][1]
			var next: float = add[i + 1][1] if i + 1 < add.size() else 0.0
			if rules.goal == "stars" and high > 60.0 and next <= high:
				var lip: float = pts[-1].x
				for j in i + 1:
					lip += add[j][0] * s
				if stars.is_empty() or lip - stars[-1].p.x > 260.0:
					for j in 2:
						stars.append({"p": Vector2(lip + 50.0 + j * 75.0, BASE - high * minf(s, 1.1) - 78.0 - j * 16.0), "got": false})
		if rules.ground == "swamp" and add.size() > 1:
			var total := 0.0
			for a in add:
				total += a[0] * s
			mud.append(Vector2(pts[-1].x + total - 40.0, pts[-1].x + total + 130.0))
		for a in add:
			pts.append(Vector2(pts[-1].x + a[0] * s, a[1] * minf(s, 1.1)))
		pts.append(Vector2(pts[-1].x + rng.randf_range(160, 340), 0))
	pts.append(Vector2(length + 2000.0, 0))
	stars_need = int(stars.size() * 0.4)
	var raw := PackedFloat32Array()
	var k := 0
	for i in int((length + 1900.0) / CELL):
		var x := i * CELL
		while pts[k + 1].x < x:
			k += 1
		raw.append(lerpf(pts[k].y, pts[k + 1].y, (x - pts[k].x) / maxf(1.0, pts[k + 1].x - pts[k].x)))
	for i in raw.size():
		var sum := 0.0
		for j in range(-2, 3):
			sum += raw[clampi(i + j, 0, raw.size() - 1)]
		ground.append(BASE - sum / 5.0)
	var x := 200.0
	while x < length + 1200.0:
		var r := rng.randf()
		props.append({"x": x, "k": "flag_red.svg" if r < 0.2 else "flag_blue.svg" if r < 0.4 else "bushorange1.png" if r < 0.7 else "bale.svg", "s": rng.randf_range(0.85, 1.15)})
		x += rng.randf_range(130, 330)

func gy(x: float) -> float:
	var f := clampf(x / CELL, 0.0, ground.size() - 2.0)
	return lerpf(ground[int(f)], ground[int(f) + 1], f - int(f))

func slope(x: float) -> float:
	return (gy(x + 14.0) - gy(x - 14.0)) / 28.0

func in_mud(x: float) -> bool:
	return mud.any(func(m): return x > m.x and x < m.y)

# --- jeu ---

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	for r in rivals:
		_step(r, delta, 1.0, 0.0, r.top)
		if r.air:
			r.a = lerp_angle(r.a, atan(slope(r.x + r.vx * 0.25)), 4.0 * delta)
	if finished:
		_step(me, delta, 0.0 if me.x < length else -0.4, 0.0, VMAX)
		cam = cam.lerp(_cam_target(), 1.0 - exp(-8.0 * delta))
		return
	time_left -= delta
	hot = maxf(0.0, hot - delta)
	var key := Input.is_action_pressed("ui_accept")
	match rules.engine:
		"earned":
			# la jauge est une réserve : elle ne se remplit qu'avec de beaux sauts
			turbo = key and heat < 1.0 and me.crash <= 0.0
			heat = minf(1.0, heat + (0.4 * delta if turbo else 0.0))
		_:
			turbo = (key != (rules.engine == "jammed")) and hot <= 0.0 and me.crash <= 0.0
			heat = clampf(heat + (0.34 if turbo else -0.3) * delta, 0.0, 1.0)
			if heat >= 1.0 and turbo:
				hot = 2.0
				fx.popup(_scr(Vector2(me.x, me.y - 100)), "SURCHAUFFE !" if SaveSystem.lang == "fr" else "OVERHEAT!", Color("ff6b4a"), 18)
	var dir := Input.get_axis("ui_left", "ui_right")
	var gas := maxf(dir, 1.0 if turbo else dir)
	if rules.engine == "jammed" and dir <= 0.0:
		gas = dir           # le moteur hurle, mais il faut embrayer pour avancer
	if hot > 0.0:
		gas = minf(gas, 0.0)
	_step(me, delta, gas, dir, TURBO if turbo else VMAX)
	Sfx.engine(me.vx / VMAX, 1.3)
	cam = cam.lerp(_cam_target(), 1.0 - exp(-8.0 * delta))
	_extras(delta)
	if finished:
		return
	if me.x >= length and not _goal_met():
		_lose("IL EN MANQUAIT !" if SaveSystem.lang == "fr" else "NOT ENOUGH!")
	elif me.x >= length:
		finished = true
		var place := 1 + rivals.filter(func(r): return r.x > me.x).size()
		GameManager.add_score(500 + int(time_left) * 10 + (4 - place) * 100)
		for i in 6:
			fx.burst(Vector2(200 + i * 110, 160), Color.from_hsv(i / 6.0, 0.7, 1.0), 14)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		_lose("")

func _goal_met() -> bool:
	match rules.goal:
		"flips":
			return flips_done >= FLIPS
		"stars":
			return stars_got >= stars_need
		"first":
			return rivals.all(func(r: Dictionary) -> bool: return r.x <= me.x)
	return true

func _lose(why: String) -> void:
	finished = true
	if why != "":
		fx.popup(Vector2(PW / 2, 200), why, Color("ff6b4a"), 28)
	level_lost.emit()

## Étoiles et rocher.
func _extras(delta: float) -> void:
	for s in stars:
		if not s.got and s.p.distance_to(Vector2(me.x, me.y - 30.0)) < STAR_R:
			s.got = true
			stars_got += 1
			Sfx.play("gem", 1.0 + stars_got % 5 * 0.08)
			fx.burst(_scr(s.p), Color("ffe14a"), 10, 200.0, 4.0)
			GameManager.add_score(25)
	if rules.risk == "boulder":
		boulder = maxf(boulder + 292.0 * delta, me.x - 950.0)
		if boulder + BOULDER_R * 0.75 > me.x:
			fx.boom(_scr(Vector2(me.x, me.y - 30)), 2.0)
			fx.shake(18.0)
			_lose("ÉCRASÉ !" if SaveSystem.lang == "fr" else "FLATTENED!")

## Un œuf cassé ou une chute de trop.
func _hurt(n: int) -> void:
	if finished or not rules.risk in ["eggs", "fragile"]:
		return
	lives = maxi(0, lives - n)
	if rules.risk == "eggs":
		Sfx.play("glass")
		fx.burst(_scr(Vector2(me.x - 30, me.y - 50)), Color("ffd94a"), 12, 220.0, 5.0)
		fx.popup(_scr(Vector2(me.x, me.y - 120)), "CRAC !" if SaveSystem.lang == "fr" else "CRACK!", Color("fff4d0"), 20)
	if lives <= 0:
		_lose("PLUS D'ŒUFS !" if rules.risk == "eggs" and SaveSystem.lang == "fr" else "NO EGGS LEFT!" if rules.risk == "eggs" else "")

func _refill(part: float) -> void:
	if rules.engine == "earned":
		heat = maxf(0.0, heat - part)

func _step(b: Dictionary, delta: float, gas: float, lean: float, top: float) -> void:
	b.roll += b.vx * delta / 15.0
	if b.crash > 0.0:
		b.crash -= delta
		b.vx = move_toward(b.vx, 0.0, 420.0 * delta)
		b.x += b.vx * delta
		b.y = gy(b.x)
		b.a = atan(slope(b.x))
		b.vy = 0.0
		return
	if b.air:
		b.vy += grav * delta
		b.x += b.vx * delta
		b.y += b.vy * delta
		b.w = lerpf(b.w, lean * spin, 1.0 - exp(-9.0 * delta))
		if lean == 0.0 and b == me:
			# sans action, la moto suit doucement sa trajectoire
			b.a += clampf(wrapf(atan2(b.vy, b.vx) * 0.6 - b.a, -PI, PI), -0.8, 0.8) * delta
		b.a += b.w * delta
		b.turn += b.w * delta
		if b.y >= gy(b.x):
			_land(b)
		return
	var s := slope(b.x)
	var a := 0.0
	if gas > 0.0 and b.vx < top:
		a = 360.0 if top <= VMAX else 560.0
	elif gas < 0.0:
		a = -560.0
	else:
		a = -60.0 if b.vx <= top else -240.0
	b.vx += (a + s * 420.0) * delta
	if in_mud(b.x) and b.vx > 170.0:
		b.vx -= 1100.0 * delta
		fx.burst(_scr(Vector2(b.x - 22, b.y - 4)), Color("6b3d1c"), 2, 190.0, 4.0)
	elif b.vx > 120.0 and gas > 0.0 and int(time * 30) % 2 == 0:
		fx.puff(_scr(Vector2(b.x - 34, b.y - 4)), Color(0.72, 0.5, 0.28, 0.45), 1)
	b.vx = clampf(b.vx, 0.0, TURBO)
	b.x += b.vx * delta
	b.vy = b.vx * s + grav * delta
	var free: float = b.y + b.vy * delta
	var g := gy(b.x)
	if g > free + 0.15 and b.vx > 120.0:
		b.air = true
		b.y = free
		b.w = 0.0
		b.turn = 0.0
	else:
		b.y = g
		b.a = lerp_angle(b.a, atan(slope(b.x)), 1.0 - exp(-18.0 * delta))

func _land(b: Dictionary) -> void:
	b.y = gy(b.x)
	b.air = false
	var s := slope(b.x)
	var diff := absf(wrapf(b.a - atan(s), -PI, PI))
	var at := _scr(Vector2(b.x, b.y))
	if b != me:
		b.a = atan(s)
		return
	var flips := int((absf(b.turn) + 1.3) / TAU)
	if diff > 0.95:
		b.crash = 1.7
		b.vx *= 0.35
		fx.boom(at, 0.8)
		fx.shake(9.0)
		fx.popup(at + Vector2(0, -90), "CHUTE !" if SaveSystem.lang == "fr" else "CRASH!", Color("ff6b4a"), 20)
		man.angles = StickMan.FALL_A.duplicate()
		_hurt(2 if rules.risk == "eggs" else 1)
		return
	Sfx.play("bump", 0.9, -3.0)
	fx.puff(at + Vector2(-20, 0), Color(0.72, 0.5, 0.28, 0.6), 7)
	if flips > 0:
		GameManager.add_score(150 * flips)
		flips_done += flips
		heat = 0.0
		fx.popup(at + Vector2(0, -100), "SALTO x%d" % flips if SaveSystem.lang == "fr" else "FLIP x%d" % flips, Color("9dffb0"), 20)
	elif diff < 0.22 and b.vy > 220.0:
		GameManager.add_score(20)
		b.vx = minf(b.vx + 60.0, TURBO)
		_refill(0.4)
		fx.popup(at + Vector2(0, -90), "PARFAIT" if SaveSystem.lang == "fr" else "PERFECT", Color("ffe66b"), 16)
	elif diff > 0.5:
		b.vx *= 0.7
	if diff > 0.42 and rules.risk == "eggs":
		_hurt(1)

func _cam_target() -> Vector2:
	return Vector2(clampf(me.x - 300.0 + me.vx * 0.12, 0.0, length + 500.0), clampf(me.y - 330.0, -170.0, 0.0))

func _scr(p: Vector2) -> Vector2:
	return p - cam

# --- dessin ---

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n)

func _layer(img: String, top: float, h: float, factor: float, col: Color) -> void:
	var t := _tex(img)
	var w := h * t.get_width() / t.get_height()
	var ox := -fposmod(cam.x * factor, w)
	while ox < PW:
		draw_texture_rect(t, Rect2(ox, top - cam.y * factor, w + 1.0, h), false, col)
		ox += w

func _stand(img: String, x: float, bottom: float, h: float, mod := Color.WHITE) -> void:
	var t := _tex(img)
	var w := h * t.get_width() / t.get_height()
	if x > -w and x < PW + w:
		draw_texture_rect(t, Rect2(x - w / 2, bottom - h, w, h), false, mod)

func _draw() -> void:
	for i in 24:
		draw_rect(Rect2(0, i * 20.0, PW, 21), Color("f4a04a").lerp(Color("fff0cc"), i / 23.0))
	if rules.ground == "moon":
		_draw_space()
	draw_circle(Vector2(700, 150), 90, Color(1, 1, 0.85, 0.25))
	draw_circle(Vector2(700, 150), 60, Color("fff6d0"))
	for i in 4:
		_stand(["cloud2.png", "cloud6.png"][i % 2], fposmod(i * 330.0 - cam.x * 0.03, 1320.0) - 180.0, 130.0 + i * 24.0, 64.0, Color(1, 0.95, 0.85, 0.9))
	_layer("mountains.png", 215, 230, 0.06, Color("e09a6a"))
	_layer("hillslarge.png", 290, 210, 0.12, Color("c9703f"))
	for i in 9:
		_stand(["treepineorange.png", "treeorange.png", "treelongorange.png"][i % 3], fposmod(i * 157.0 - cam.x * 0.22, 1413.0) - 200.0, 440.0 - cam.y * 0.3, 120.0 + (i * 37) % 60, Color(0.95, 0.85, 0.8))
	_layer("hills.png", 385, 160, 0.3, Color("a85a2c"))
	# tribunes derrière la piste
	for i in 5:
		var span := 1560.0
		var x := fposmod(i * 312.0 - cam.x * 0.6, span) - 300.0
		if i % 5 != 3:
			_stand("stand.svg", x, 452.0 - cam.y * 0.6, 118.0)
		else:
			_stand("treeorange.png", x, 455.0 - cam.y * 0.6, 200.0)
	draw_set_transform(fx.offset)
	_draw_ground()
	for s in stars:
		if not s.got and absf(s.p.x - cam.x - PW / 2) < PW / 2 + 40.0:
			var q := _scr(s.p) + Vector2(0, sin(time * 4.0 + s.p.x) * 4.0)
			draw_circle(q, 27, Color(1, 0.9, 0.3, 0.25))
			draw_colored_polygon(_star(q, 21.0), Color("7a4a08"))
			draw_colored_polygon(_star(q, 16.0), Color("ffe14a"))
	for r in rivals:
		_draw_bike(r)
	_draw_bike(me)
	if rules.risk == "boulder":
		_draw_boulder()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _star(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(c + Vector2.from_angle(i * TAU / 10 - PI / 2 + sin(time * 2.0) * 0.2) * (r if i % 2 == 0 else r * 0.45))
	return pts

func _draw_space() -> void:
	for i in 24:
		draw_rect(Rect2(0, i * 20.0, PW, 21), Color("120c30").lerp(Color("8a4a7a"), i / 23.0))
	for i in 70:
		draw_circle(Vector2(fposmod(i * 211.0 - cam.x * 0.02, PW), fmod(i * 67.0, 330.0)), 1.0 + i % 2, Color(1, 1, 1, 0.5 + 0.5 * sin(time * 2.0 + i)))
	draw_circle(Vector2(250, 130), 56, Color("3f8fe8"))
	for q in [Vector2(-18, -14), Vector2(14, 10), Vector2(-6, 28)]:
		draw_circle(Vector2(250, 130) + q, 14, Color("5cc86a"))

func _draw_boulder() -> void:
	var c := Vector2(boulder, gy(boulder) - BOULDER_R * 0.9) - cam
	if c.x < -BOULDER_R:
		# hors de l'écran : une alerte dit à quelle distance il est
		var near := clampf(1.0 - (me.x - boulder - 300.0) / 650.0, 0.0, 1.0)
		var q := Vector2(34, 300)
		draw_circle(q, 24 + 6 * near * sin(time * 14.0), Color(0.9, 0.2, 0.1, 0.5 + 0.5 * near))
		UiTheme.text(self, q + Vector2(0, 10), "!", 26, Color.WHITE, 0)
		return
	var rot := boulder / BOULDER_R
	draw_circle(c, BOULDER_R, Color("2c2224"))
	draw_circle(c, BOULDER_R - 6, Color("7a6a62"))
	draw_circle(c + Vector2(-22, -26), BOULDER_R * 0.66, Color("93827a"))
	for i in 7:
		var q := c + Vector2.from_angle(rot + i * 0.9) * BOULDER_R * (0.35 + 0.08 * (i % 5))
		draw_circle(q, 15 - i % 3 * 3, Color("5c4e48"))
	for i in 3:
		var q := c + Vector2.from_angle(rot + i * TAU / 3) * BOULDER_R * 0.7
		draw_line(q, q + Vector2.from_angle(rot + i * 2.0) * 36, Color("4a3e3a"), 5.0)
	if int(time * 30) % 2 == 0:
		fx.puff(Vector2(c.x + 60, gy(boulder) - cam.y), Color(0.6, 0.5, 0.4, 0.5), 1)

func _draw_ground() -> void:
	for p in props:
		var x: float = p.x - cam.x
		if x > -120.0 and x < PW + 120.0:
			var h: float = {"bale.svg": 40.0, "bushorange1.png": 46.0}.get(p.k, 84.0) * p.s
			_stand(p.k, x, gy(p.x) - cam.y + 5.0, h)
	_gate(length)
	var t := _tex("dirt.svg")
	var i0 := int(cam.x / CELL)
	for i in range(i0, mini(i0 + int(PW / CELL) + 2, ground.size() - 1), 2):
		var x0 := i * CELL
		var x1 := x0 + CELL * 2
		var a := Vector2(x0, ground[i])
		var b := Vector2(x1, ground[mini(i + 2, ground.size() - 1)])
		var low := cam.y + PH + 20.0
		var pts := PackedVector2Array([a - cam, b - cam, Vector2(x1, low) - cam, Vector2(x0, low) - cam])
		var uv := PackedVector2Array([a / 128.0, b / 128.0, Vector2(x1, low) / 128.0, Vector2(x0, low) / 128.0])
		draw_primitive(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color(0.62, 0.55, 0.55), Color(0.62, 0.55, 0.55)]), uv, t)
		var wet := in_mud(x0 + CELL)
		_band(a - cam, b - cam, 0.0, 9.0, Color("5a3216") if wet else Color("dba05c"))
		_band(a - cam, b - cam, 9.0, 15.0, Color("41220d") if wet else Color("7d4720"))
		if wet:
			var s := sin(x0 * 0.05 + time * 3.0) * 2.0
			_band(a - cam, b - cam, 1.0 + s, 4.0 + s, Color("8a5a34"))

func _band(a: Vector2, b: Vector2, d0: float, d1: float, col: Color) -> void:
	draw_primitive(PackedVector2Array([a + Vector2(0, d0), b + Vector2(0, d0), b + Vector2(0, d1), a + Vector2(0, d1)]), PackedColorArray([col, col, col, col]), PackedVector2Array())

func _gate(x: float) -> void:
	var p := Vector2(x, gy(x)) - cam
	if p.x > PW + 200.0:
		return
	for k in [-70.0, 70.0]:
		draw_rect(Rect2(p.x + k - 8, p.y - 210, 16, 212), Color("1a1626"))
		for i in 7:
			draw_rect(Rect2(p.x + k - 5, p.y - 208 + i * 30, 10, 30), Color("e23b4e") if i % 2 == 0 else Color.WHITE)
	draw_rect(Rect2(p.x - 92, p.y - 256, 184, 56), Color("1a1626"))
	for i in 18:
		for j in 5:
			draw_rect(Rect2(p.x - 88 + i * 9.8, p.y - 252 + j * 9.8, 9.8, 9.8), Color.WHITE if (i + j) % 2 == 0 else Color("2c2838"))

func _draw_bike(b: Dictionary) -> void:
	var p := Vector2(b.x, b.y) - cam
	if p.x < -120.0 or p.x > PW + 120.0:
		return
	var gp := gy(b.x) - cam.y
	draw_set_transform(Vector2(p.x, gp + 3.0) + fx.offset, atan(slope(b.x)), Vector2(1, 0.22))
	draw_circle(Vector2.ZERO, 44.0 * clampf(1.0 - (gp - p.y) / 400.0, 0.4, 1.0), Color(0, 0, 0, 0.3))
	var ang: float = b.a
	var img: String = b.img
	if b.crash > 0.0:
		var k: float = 1.7 - b.crash
		ang += minf(k * 9.0, TAU)
		p.y -= absf(sin(k * 4.0)) * 40.0 * exp(-k * 2.0)
		img = "bike_empty.svg"
		draw_set_transform(p + Vector2(60.0 * minf(k, 1.0), -46.0 - absf(sin(k * 3.6)) * 90.0 * exp(-k * 1.6)) + fx.offset, k * 6.5 if k < 0.95 else 0.0, Vector2(0.85, 0.85))
		man.pos = Vector2.ZERO
		man.draw_on(self, Color("ffd52e"), 5.0)
	draw_set_transform(p + fx.offset, ang)
	for k in [-1.0, 1.0]:
		draw_set_transform(p + Vector2(k * WHEEL, -14.0).rotated(ang) + fx.offset, ang + b.roll)
		draw_texture_rect(_tex("wheel.svg"), Rect2(-15, -15, 30, 30), false)
	draw_set_transform(p + fx.offset, ang)
	if b == me and rules.risk == "eggs":
		draw_rect(Rect2(-56, -64, 34, 22), Color("3a2410"))
		draw_rect(Rect2(-54, -62, 30, 18), Color("b07a3c"))
		for i in mini(3, lives):
			draw_circle(Vector2(-48 + i * 9, -65), 6, Color("fff4e0"))
	if b == me and turbo:
		var f := 18.0 + 10.0 * sin(time * 50.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-42, -32), Vector2(-42, -24), Vector2(-46 - f, -29)]), Color("ffb02e"))
		draw_colored_polygon(PackedVector2Array([Vector2(-42, -30), Vector2(-42, -26), Vector2(-44 - f * 0.5, -28)]), Color("fff2b0"))
	# les roues du dessin sont en (30,118) et (120,118), le sol en y = 140
	var h := 80.0 if img == "bike_empty.svg" else 140.0
	draw_texture_rect(_tex(img), Rect2(-50, -h * 0.667, 100, h * 0.667), false)
	draw_set_transform(fx.offset)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 46), Color(0.04, 0.04, 0.1, 0.6))
	var place := 1 + rivals.filter(func(r): return r.x > me.x).size()
	UiTheme.text(self, Vector2(14, 33), "%d/4" % place, 20, Color("ffe066") if place == 1 else Color.WHITE)
	UiTheme.bar(self, Rect2(120, 16, 320, 14), me.x / length, Color("ffd52e"))
	for r in rivals:
		draw_circle(Vector2(120 + 320 * clampf(r.x / length, 0, 1), 23), 4, Color("1a1626"))
	UiTheme.text(self, Vector2(470, 32), "TURBO", 14, Color("ff6b4a") if hot > 0.0 and int(time * 8) % 2 == 0 else Color.WHITE)
	UiTheme.bar(self, Rect2(552, 16, 130, 14), 1.0 if hot > 0.0 else 1.0 - heat if rules.engine == "earned" else heat, Color("60d0ff") if rules.engine == "earned" else Color("4fd07a").lerp(Color("ff4a3a"), heat) if hot <= 0.0 else Color("ff4a3a"))
	UiTheme.text(self, Vector2(815, 32), "%d km/h" % int(me.vx * 0.25), 14, Color.WHITE, 1)
	UiTheme.text(self, Vector2(PW - 14, 33), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 8.0 or int(time * 4) % 2 == 0 else Color("ff5050"), 1)
	var goal_txt := ""
	match rules.goal:
		"flips":
			goal_txt = ("SALTOS %d/%d" if fr else "FLIPS %d/%d") % [mini(flips_done, FLIPS), FLIPS]
		"stars":
			goal_txt = ("ÉTOILES %d/%d" if fr else "STARS %d/%d") % [stars_got, stars_need]
		"first":
			goal_txt = "1er OBLIGATOIRE" if fr else "MUST BE 1st"
	if goal_txt != "":
		UiTheme.text(self, Vector2(14, 72), goal_txt, 18, Color("7dff8a") if _goal_met() else Color("ffe066"))
	if rules.risk in ["eggs", "fragile"]:
		for i in lives:
			var q := Vector2(PW - 24 - i * 28, 66)
			if rules.risk == "eggs":
				draw_set_transform(q, 0.0, Vector2(0.8, 1.05))
				draw_circle(Vector2.ZERO, 13, Color("3a2410"))
				draw_circle(Vector2.ZERO, 10.5, Color("fff4e0"))
				draw_set_transform(Vector2.ZERO)
			else:
				_heart(q)
	if time < 2.0:
		UiTheme.text(self, Vector2(PW / 2, 170), "GO !", 34, Color("7dff8a"), 0)

func _heart(q: Vector2) -> void:
	for s in [[1.35, Color("3a1020")], [1.0, Color("ff5060")]]:
		var k: float = s[0]
		draw_circle(q + Vector2(-5, -3) * k, 6 * k, s[1])
		draw_circle(q + Vector2(5, -3) * k, 6 * k, s[1])
		draw_colored_polygon(PackedVector2Array([q + Vector2(-10.5, 0) * k, q + Vector2(10.5, 0) * k, q + Vector2(0, 12) * k]), s[1])
