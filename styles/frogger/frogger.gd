extends StyleBase
## Frogger : quatre voies de voitures, cinq bras de rivière, des nénuphars à remplir.

const INFO := {
	"title": "Grenouille Express",
	"title_en": "Frog Crossing",
	"fr": "Flèches : sauter d'une case",
	"en": "Arrows: hop one step",
	"goal_fr": "Traverse la route, puis la rivière sur les troncs, et remplis les nénuphars.",
	"goal_en": "Cross the road, ride the logs over the river, and fill the lily pads.",
	"stick4": true,
}

const Kit := preload("res://styles/kit.gd")
const DIR := "res://assets/sprites/frogger/"
const LANE := 42.0
const STEP := 48.0
const TOP := 36.0
const ROWS := 12  # 0 : nénuphars, 1-5 : rivière, 6 : herbe, 7-10 : route, 11 : départ
const HOP := 0.13
const REPEAT := 0.24
const LOOP := 1200.0  # longueur du tapis roulant d'une voie
const FROG_TIME := 32.0
const FROG := ["....WW..WW....", "...WKGGGGKW...", "GG.GGGGGGGG.GG", "GDGGGLGGLGGGDG", ".GG.GGLLGG.GG.", "....GGLLGG....", "...GGGLLGGG...", "...GDGLLGDG...", ".GGGGGGGGGGGG.", "GG.GDGGGGDG.GG", "GD..GGGGGG..DG", "GG...GDDG...GG", ".GG........GG.", "GG..........GG"]
const LEAP := ["....WW..WW....", "GG.WKGGGGKW.GG", ".GGGGGGGGGGGG.", "...GGLGGLGG...", "....GGLLGG....", "....GGLLGG....", "....GGLLGG....", "....GDLLDG....", "....GGGGGG....", "...GG.GG.GG...", "...GD....DG...", "..GG......GG..", "..G........G..", ".GG........GG."]
const SKIN := {"G": "4fc23f", "L": "b6f08a", "D": "2c8a38", "W": "f4ffe0", "K": "18301c"}
const LOG := ["KKKKKKKKKKKKKKKK", "LLLLLLLLLLLLLLLL", "LLBBBLLLLLLBBBLL", "BBBBBBBBBBBBBBBB", "BBBDDDDBBBBBBBBB", "BBBBBBBBBBDDDDBB", "BBBBBBBBBBBBBBBB", "BDDDBBBBBBBBBDDB", "BBBBBBBDDDBBBBBB", "DBBBBBBBBBBBDDDD", "DDDDDDDDDDDDDDDD", "KKKKKKKKKKKKKKKK"]
const LOG_L := ["..KKKKKKKKKKKKKK", ".KLLLLLLLLLLLLLL", "KLLBBBLLLLLBBBLL", "KLBBBBBBBBBBBBBB", "KBBDDDDBBBBBBBBB", "KBBBBBBBBBDDDDBB", "KBBBBBBBBBBBBBBB", "KDDDBBBBBBBBBDDB", "KBBBBBBDDDBBBBBB", "KDBBBBBBBBBBDDDD", ".KDDDDDDDDDDDDDD", "..KKKKKKKKKKKKKK"]
const LOG_R := ["KKKKKKKKKKKKKK..", "LLLLLLLLLLKKKKK.", "LLBBBLLLLKYYYYYK", "BBBBBBBBBKYRRRYK", "BBBDDDDBKYRYYYRY", "BBBBBBBBKYRYRYRY", "BBBBBBBBKYRYYYRY", "BDDDBBBBBKYRRRYK", "BBBBBBBDDKYYYYYK", "DBBBBBBBBBKKKKK.", "DDDDDDDDDDDDDK..", "KKKKKKKKKKKKK..."]
const BARK := {"K": "3f2832", "L": "d9905c", "B": "b86f50", "D": "8a4b3a", "Y": "eab484", "R": "b86f50"}
const TURTLE := [["....KKKKKK....", "GG.KRRRRRRK.GG", ".GKRRYRRYRRKG.", "..KRYRRRRYRK..", "GGKRRRYYRRRK..", "GWGRRYRRYRRKGG", "GKGRRYRRYRRKGG", "GGKRRRYYRRRK..", "..KRYRRRRYRK..", ".GKRRYRRYRRKG.", "GG.KRRRRRRK.GG", "....KKKKKK...."], ["....KKKKKK....", "...KRRRRRRK...", ".GKRRYRRYRRKG.", ".GKRYRRRRYRKG.", "GGKRRRYYRRRK..", "GWGRRYRRYRRKG.", "GKGRRYRRYRRKG.", "GGKRRRYYRRRK..", ".GKRYRRRRYRKG.", ".GKRRYRRYRRKG.", "...KRRRRRRK...", "....KKKKKK...."]]
const SHELL := {"K": "4a2030", "R": "d8503c", "Y": "ffb45a", "G": "7ac96a", "W": "ffffff"}
const PAD := ["....GGGGGG....", "..GGGLGGGGGG..", ".GGGGGLGGLGGG.", "GGGLGGGLLGGGGG", "GGGGLGGLGGLGGG", "GLLGGLLLLLGGGG", "GGGLLLLL......", "GGGGLLLLLGG...", "GGLLGGLGGLLGGG", "GGGGGLGGGGGGGG", ".GGGLGGLGGLGG.", "..GGGGGLGGGG..", "....GGGGGG...."]

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var clock := 0.0
var lanes := {}  # rangée -> {v, items: [{x, len, kind}]}
var pads: Array = []  # {x, full}
var target := 3
var homes := 0
var lives := 5
var row := ROWS - 1
var x := 480.0
var hop_t := 1.0
var hop_from := Vector2.ZERO
var look := Vector2i.UP
var frog_t := FROG_TIME
var wait_t := 0.0
var dead_t := 0.0
var dead_how := ""
var best_row := ROWS - 1
var last_key := Vector2i.ZERO

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1981
	texture_filter = TEXTURE_FILTER_NEAREST
	target = clampi(data.params.get("fg_target", 4), 4, 5)
	for i in 5:
		pads.append({"x": 96.0 + i * 192.0, "full": false})
	var cars := [["sedan", "taxi", "sedan_blue", "police"], ["sports_green", "sports_yellow", "rounded_red"], ["van", "suv_travel", "ambulance"], ["bus", "truck", "firetruck", "trucktank"]]
	for i in 4:
		var way := 1 if i % 2 else -1
		var items: Array = []
		var n := [4, 3, 3, 3][i] as int
		var at := rng.randf_range(0.0, 200.0)
		for k in n:
			var name: String = cars[3 - i][rng.randi_range(0, cars[3 - i].size() - 1)]
			items.append({"x": at, "len": Sprites.tex(DIR + name + ".png").get_width() * 2.0, "kind": name})
			at += LOOP / n + rng.randf_range(-30.0, 30.0)
		lanes[7 + i] = {"v": way * [78.0, 120.0, 92.0, 66.0][i] * rng.randf_range(0.9, 1.15), "items": items}
	for i in 5:
		var way := -1 if i % 2 else 1
		var turtles := i in [1, 4]
		var n := 4 if turtles else 3 + rng.randi_range(0, 1)
		var items: Array = []
		var at := rng.randf_range(0.0, 200.0)
		for k in n:
			items.append({"x": at, "len": STEP * (rng.randi_range(3, 4) if turtles else rng.randi_range(4, 5) if n == 3 else rng.randi_range(3, 4)), "kind": ("dive" if k == 0 else "turtle") if turtles else "log"})
			at += LOOP / n
		lanes[1 + i] = {"v": way * [50.0, 62.0, 74.0, 46.0, 58.0][i] * rng.randf_range(0.9, 1.1), "items": items}

func y_of(r: int) -> float:
	return TOP + (r + 0.5) * LANE

## Bord gauche d'un objet après dt secondes.
func item_x(r: int, i: Dictionary, dt := 0.0) -> float:
	return fposmod(i.x + lanes[r].v * (clock + dt), LOOP) - 200.0

## Une tortue plongeuse disparaît une partie du temps : 1 = en surface, 0 = sous l'eau.
func afloat(dt := 0.0) -> float:
	var t := fmod(clock + dt, 6.0)
	return 1.0 if t < 3.6 else (1.0 - (t - 3.6) / 0.8 if t < 4.4 else (0.0 if t < 5.4 else (t - 5.4) / 0.6))

func support(r: int, px: float, dt := 0.0) -> bool:
	for i in lanes[r].items:
		var a := item_x(r, i, dt)
		if px > a + 6.0 and px < a + i.len - 6.0 and (i.kind != "dive" or afloat(dt) > 0.35):
			return true
	return false

func safe(r: int, px: float, dt := 0.0) -> bool:
	if px < 10.0 or px > 950.0:
		return false
	if r >= 1 and r <= 5:
		return support(r, px, dt)
	if r >= 7 and r <= 10:
		for i in lanes[r].items:
			var a := item_x(r, i, dt)
			if px > a - 13.0 and px < a + i.len + 13.0:
				return false
	return true

func pad_at(px: float) -> Variant:
	for p in pads:
		if absf(p.x - px) < 34.0 and not p.full:
			return p
	return null

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	if dead_t > 0.0:
		dead_t -= delta
		if dead_t <= 0.0:
			_new_frog()
		return
	frog_t -= delta
	wait_t -= delta
	hop_t = minf(1.0, hop_t + delta / HOP)
	if row >= 1 and row <= 5:
		x += lanes[row].v * delta
	_hop()
	if hop_t < 1.0:
		return
	if row == 0:
		_home()
	elif not safe(row, x):
		_die("water" if row < 6 else "car")
	elif frog_t <= 0.0:
		_die("time")

func _hop() -> void:
	var d := Vector2i.ZERO
	for k in [["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN], ["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT]]:
		if Input.is_action_just_pressed(k[0]):
			d = k[1]
			last_key = d
			wait_t = 0.0
		elif Input.is_action_pressed(k[0]) and last_key == k[1] and d == Vector2i.ZERO and wait_t <= 0.0:
			d = k[1]
	if d == Vector2i.ZERO or hop_t < 0.8:
		return
	look = d
	wait_t = REPEAT
	var to := row + d.y
	var tx := clampf(x + d.x * STEP, 14.0, 946.0)
	# La berge entre deux nénuphars arrête la grenouille au lieu de la tuer.
	if to > ROWS - 1 or (to == 0 and pad_at(x) == null):
		return
	Sfx.play("jump", 1.4, -4.0)
	hop_from = Vector2(x, y_of(row))
	row = to
	x = tx
	hop_t = 0.0
	if row < best_row:
		best_row = row
		GameManager.add_score(2)
	if row >= 1 and row <= 5:
		fx.puff(Vector2(x, y_of(row)), Color(0.8, 0.95, 1.0, 0.4), 2)

func _home() -> void:
	var p: Variant = pad_at(x)
	if p == null:
		return
	p.full = true
	homes += 1
	GameManager.add_score(30 + int(frog_t))
	var at := Vector2(p.x, y_of(0))
	fx.burst(at, Color("ffe66b"), 24)
	Sfx.play("ok")
	fx.ring(at, Color("b6f08a"), 60.0)
	fx.popup(at + Vector2(0, 20), "%d/%d" % [homes, target])
	if homes >= target:
		finished = true
		GameManager.add_score(60)
		level_won.emit()
		return
	_new_frog()

func _new_frog() -> void:
	row = ROWS - 1
	x = 480.0
	look = Vector2i.UP
	hop_t = 1.0
	best_row = ROWS - 1
	frog_t = FROG_TIME
	last_key = Vector2i.ZERO

func _die(how: String) -> void:
	lives -= 1
	dead_t = 1.0
	dead_how = how
	fx.shake(6.0)
	var at := Vector2(x, y_of(row))
	if how == "water":
		Sfx.play("splash")
		fx.burst(at, Color("d6f4ff"), 26, 200.0)
		fx.ring(at, Color("d6f4ff"), 50.0)
	else:
		Sfx.play("hit")
		fx.burst(at, Color("4fc23f"), 22)
		fx.burst(at, Color("d8503c"), 10)
	if how == "time":
		fx.popup(at, "Trop lent !" if SaveSystem.lang == "fr" else "Too slow!", Color("ff8a5a"))
	if lives <= 0:
		finished = true
		level_lost.emit()

func _farm(t: Vector2i, p: Vector2, size := 48.0) -> void:
	Kit.tile(self, DIR + "farm.png", Rect2(t * 16, Vector2(16, 16)), p, Vector2(size, size))

func _pic(name: String, rows: Array, colors: Dictionary, p: Vector2, k := 3.0, tint := Color.WHITE) -> void:
	var t := Kit.art(name, rows, colors)
	draw_texture_rect(t, Rect2(p - t.get_size() * k / 2.0, t.get_size() * k), false, tint)

func _grass(r: int) -> void:
	var y := TOP + r * LANE
	draw_rect(Rect2(0, y, 960, LANE), Color("85c76b"))
	for i in 40:
		var n := absi(i * 37 + r * 91) % 100
		draw_rect(Rect2(snappedf(i * 24.0 + n % 9, 3.0), snappedf(y + 4 + n % 33, 3.0), 3, 6), Color("5fa653"))
		draw_rect(Rect2(snappedf(i * 24.0 + n % 9 + 3, 3.0), snappedf(y + 7 + n % 33, 3.0), 3, 3), Color("b2e08c"))

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("1c2430"))
	draw_set_transform(fx.offset)
	_grass(0)
	_grass(6)
	_grass(11)
	var river := Rect2(0, TOP + LANE, 960, LANE * 5)
	draw_rect(river, Color("3f9fd8"))
	for r in range(1, 6):
		var v: float = lanes[r].v
		for i in 26:
			var n := absi(i * 53 + r * 71) % 97
			var px := fposmod(i * 41.0 + n + clock * v * 0.6, 1000.0) - 20.0
			var py := y_of(r) - 18.0 + n % 36
			draw_rect(Rect2(snappedf(px, 3.0), snappedf(py, 3.0), 12 + n % 15, 3), Color("7cc8ee") if n % 3 else Color("2f86c0"))
	# Berge du haut avec ses criques.
	draw_rect(Rect2(0, TOP + LANE - 6, 960, 9), Color("5b8f4a"))
	for p in pads:
		draw_rect(Rect2(p.x - 36, TOP + 3, 72, LANE), Color("3f9fd8"))
		draw_rect(Rect2(p.x - 36, TOP, 72, 6), Color("5b8f4a"))
		_pic("pad", PAD, {"G": "3f9a4a", "L": "7ad07a"}, Vector2(p.x, y_of(0) + sin(clock * 2.0 + p.x) * 1.5), 2.8)
		if p.full:
			_pic("frog", FROG, SKIN, Vector2(p.x, y_of(0) - 2), 2.5)
	for i in 4:
		_farm(Vector2i(3, 3), Vector2(168 + i * 192, y_of(0) - 2), 40)
		_farm(Vector2i(3, 2), Vector2(212 + i * 192, y_of(0) - 4), 40)
	draw_rect(Rect2(0, TOP + 6 * LANE - 4, 960, 6), Color("d9b27a"))
	for i in 5:
		_farm([Vector2i(11, 6), Vector2i(6, 6), Vector2i(8, 6), Vector2i(3, 3), Vector2i(11, 6)][i], Vector2(60 + i * 210, y_of(6)), 36)
		_farm([Vector2i(6, 6), Vector2i(11, 6), Vector2i(5, 7), Vector2i(11, 6), Vector2i(8, 6)][i], Vector2(30 + i * 222, y_of(11) + 1), 36)
	var road := Rect2(0, TOP + 7 * LANE, 960, LANE * 4)
	draw_rect(road, Color("454b5c"))
	for i in 120:
		var n := absi(i * 7919) % 9973
		draw_rect(Rect2(snappedf(n % 960, 3.0), road.position.y + snappedf(float(n * 7 % 165), 3.0), 3, 3), Color("525a6e"))
	draw_rect(Rect2(0, road.position.y, 960, 5), Color("c9ccd6"))
	draw_rect(Rect2(0, road.end.y - 5, 960, 5), Color("c9ccd6"))
	for r in range(1, 4):
		for i in 14:
			draw_rect(Rect2(i * 72 + 12, road.position.y + r * LANE - 2, 36, 4), Color("f4f0c8") if r != 2 else Color("ffc94a"))
	for r in range(1, 6):
		for i in lanes[r].items:
			_float(r, i)
	for r in range(7, 11):
		for i in lanes[r].items:
			var a := item_x(r, i)
			var t := Sprites.tex(DIR + i.kind + ".png")
			var size := t.get_size() * 2.0
			var y := y_of(r) + 15.0
			draw_rect(Rect2(a + 3, y - 4, i.len, 8), Color(0, 0, 0, 0.35))
			var bump := 1.0 if fmod(clock * 9.0 + i.x, 2.0) < 1.0 else 0.0
			var flip: bool = lanes[r].v < 0
			draw_texture_rect(t, Rect2(a, y - size.y + 2.0 - bump, -size.x if flip else size.x, size.y), false)
	if dead_t <= 0.0 and not finished:
		_draw_frog()
	elif dead_t > 0.0 and dead_how != "water":
		_pic("frog", FROG, SKIN, Vector2(x, y_of(row)), 3.0, Color(0.5, 0.35, 0.35, dead_t))
	fx.draw(self, fx.offset)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0, 0, 960, TOP), Color("1c2430"))
	for i in lives:
		_pic("frog", FROG, SKIN, Vector2(24 + i * 34, 18), 2.0)
	UiTheme.bar(self, Rect2(330, 10, 300, 16), frog_t / FROG_TIME, Color("ff6b4a") if frog_t < 9.0 else Color("7ad07a"))
	_pic("pad", PAD, {"G": "3f9a4a", "L": "7ad07a"}, Vector2(870, 18), 2.0)
	UiTheme.text(self, Vector2(944, 26), "%d/%d" % [homes, target], 16, Color("ffe66b"), 1)

func _float(r: int, i: Dictionary) -> void:
	var a := item_x(r, i)
	var n := int(i.len / STEP)
	var y := y_of(r) + sin(clock * 2.2 + i.x) * 1.5
	for k in n:
		var p := Vector2(a + (k + 0.5) * STEP, y)
		if i.kind == "log":
			_pic("logl" if k == 0 else ("logr" if k == n - 1 else "log"), LOG_L if k == 0 else (LOG_R if k == n - 1 else LOG), BARK, p)
			draw_rect(Rect2(p + Vector2(-24, 18), Vector2(48, 3)), Color(0.85, 0.96, 1.0, 0.5))
			continue
		var up := afloat() if i.kind == "dive" else 1.0
		var f := int(clock * 4.0 + k) % 2
		var t := Kit.art("turtle%d" % f, TURTLE[f], SHELL)
		var s := Vector2(42, 36) * lerpf(0.6, 1.0, up)
		draw_rect(Rect2(p - Vector2(20, 14) * up, Vector2(40, 32) * up), Color(0.1, 0.3, 0.5, 0.25))
		draw_texture_rect(t, Rect2(p - s / 2.0, Vector2(s.x if lanes[r].v < 0 else -s.x, s.y)), false, Color(1, 1, 1).lerp(Color(0.3, 0.6, 0.9, 0.25), 1.0 - up))

func _draw_frog() -> void:
	var to := Vector2(x, y_of(row))
	var p := hop_from.lerp(to, hop_t) if hop_t < 1.0 else to
	var lift := sin(hop_t * PI) if hop_t < 1.0 else 0.0
	Kit.glow(self, p + Vector2(0, 8 + lift * 10), 24, Color(0, 0, 0, 0.45))
	draw_set_transform(fx.offset + p - Vector2(0, lift * 9.0), Vector2(look).angle() + PI / 2.0, Vector2.ONE * (1.0 + lift * 0.22))
	var air := hop_t < 0.9
	for d in [Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		_pic("leap" if air else "frog", LEAP if air else FROG, SKIN, d, 2.8, Color("12261a"))
	_pic("leap" if air else "frog", LEAP if air else FROG, SKIN, Vector2.ZERO, 2.8, Color(1.15, 1.15, 0.9))
	draw_set_transform(fx.offset)
