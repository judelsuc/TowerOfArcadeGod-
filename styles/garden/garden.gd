extends StyleBase

const INFO := {
	"title": "La Ferme !",
	"title_en": "Silence of the Yams",
	"fr": "Flèches ou Clic : aller   Espace : agir   Maj : graine   X : dormir",
	"en": "Arrows or Click: walk   Space: act   Shift: seed   X: sleep",
	"goal_fr": "Laboure, sème, arrose chaque jour, puis récolte.",
	"goal_en": "Till, sow, water every day, then harvest.",
}
const RULES := {
	"land": [["open", "", ""], ["rocks", "cailloux, parfois un trésor", "rocky field, maybe treasure"], ["canal", "un canal arrose ses bords", "a canal waters its banks"]],
	"sky": [["normal", "", ""], ["drought", "sécheresse : va au puits", "drought: refill at the well"], ["storm", "prends la foudre à la place des plants", "take the lightning for your crops"]],
	"pest": [["none", "", ""], ["crows", "chasse les corbeaux", "chase the crows"], ["mole", "tape sur la taupe", "whack the mole"], ["weeds", "arrache les mauvaises herbes", "pull the weeds"]],
	"market": [["normal", "", ""], ["daily", "chaque jour un légume vaut double", "one crop sells double each day"], ["order", "remplis la commande", "fill the order"], ["mystery", "graines surprises", "surprise seeds"]],
}
const WELL := Vector2(560, 500)
const BUCKET := 7
const MYSTERY_COST := 20
const BOLT_WARN := 2.6
const PEST_TIME := 5.5       # ce qu'on a pour chasser l'intrus

const Kit := preload("res://styles/kit.gd")
const ART := "res://assets/sprites/garden/"
const T := 48.0
const COLS := 9
const ROWS := 5
const FIELD := Vector2(240, 222)
const DOOR := Vector2(120, 356)
const DAY_LEN := 16.0
const SPEED := 200.0
const GRASS := Color("84c669")
const HENS := Rect2(40, 400, 170, 110)
## stages : images de la pousse ; again : jours pour redonner après la récolte, 0 = une seule récolte.
const CROPS := [
	{"fr": "carotte", "en": "carrot", "cost": 10, "price": 25, "days": 2, "again": 0, "stages": [4, 5, 6], "bag": 9, "fruit": 8},
	{"fr": "navet", "en": "turnip", "cost": 15, "price": 45, "days": 3, "again": 0, "stages": [16, 17, 18], "bag": 21, "fruit": 20},
	{"fr": "maïs", "en": "corn", "cost": 25, "price": 85, "days": 4, "again": 0, "stages": [28, 29, 30], "bag": 33, "fruit": 32},
	{"fr": "tomate", "en": "tomato", "cost": 35, "price": 40, "days": 3, "again": 1, "stages": [40, 41, 42], "bag": 45, "fruit": 44},
]
const TREES := [[27, 16, 100], [15, 208, 130], [27, 262, 100], [39, 300, 150], [27, 352, 112], [15, 420, 96], [27, 470, 120], [39, 540, 110], [15, 590, 102], [27, 650, 124], [27, 726, 100], [39, 770, 100], [39, 214, 196], [77, 700, 250], [89, 766, 470], [80, 690, 520], [83, 226, 520], [83, 700, 200], [15, 760, 536], [80, 20, 356], [83, 196, 372], [77, 470, 150]]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var cells: Array = []  # {tilled, crop, growth, wet}
var man := Vector2(330, 200)  # pieds du fermier
var facing := 1.0
var walking := false
var goal := Vector2.INF  # but du dernier clic
var goal_act := ""  # "cell" ou "sleep" : à faire en arrivant
var seed_idx := 0
var gold := 60
var target := 260
var day := 1
var max_days := 7
var day_t := 0.0
var rain := false
var fade := 0.0  # nuit : 1.2 -> 0, le jour change au milieu
var busy := 0.0
var tool := -1  # outil montré pendant l'action
var hens: Array = []
var eggs: Array = []
var rules: Dictionary = {}
var water := BUCKET
var bolt := -1               # case que la foudre va frapper
var bolt_t := 0.0
var stun := 0.0
var pest := -1               # case du corbeau ou de la taupe
var pest_t := 0.0
var deal := 0                # légume qui vaut double aujourd'hui
var order := {}              # légume -> nombre encore attendu
var clock := 0.0
var fx := Fx.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8686
	palette = data.params.get("palette", {})
	target = 260 + clampi(data.params.get("gd_target", 500) - 400, 0, 400) / 40 * 10
	for i in COLS * ROWS:
		cells.append({"tilled": false, "crop": -1, "growth": 0, "wet": false, "rock": 0, "weed": false, "canal": false})
	rules = data.params.rules
	if rules.land == "canal":
		for x in COLS:
			cells[2 * COLS + x].canal = true
	elif rules.land == "rocks":
		for i in 26:
			cells[rng.randi_range(0, cells.size() - 1)].rock = 2
	deal = rng.randi_range(0, 3)
	bolt_t = rng.randf_range(3.0, 5.0)
	pest_t = rng.randf_range(2.0, 4.0)
	if rules.market == "order":
		max_days += 1
		order = {rng.randi_range(0, 1): rng.randi_range(4, 6), rng.randi_range(2, 3): rng.randi_range(2, 3)}
	_wet_banks()
	for i in 2:
		hens.append({"pos": Vector2(80 + i * 80, 450), "to": Vector2(80 + i * 80, 450), "wait": 1.0})
	eggs.append(Vector2(120, 470))

static func cell_center(i: int) -> Vector2:
	return FIELD + Vector2(i % COLS + 0.5, i / COLS + 0.5) * T

static func cell_at(p: Vector2) -> int:
	var c := Vector2i(((p - FIELD) / T).floor())
	return c.y * COLS + c.x if Rect2i(0, 0, COLS, ROWS).has_point(c) else -1

static func seed_rect(i: int) -> Rect2:
	return Rect2(806, 128 + i * 84, 146, 78)

static func bed_rect() -> Rect2:
	return Rect2(806, 466, 146, 62)

## Les bords du canal n'ont jamais soif.
func _wet_banks() -> void:
	if rules.land == "canal":
		for x in COLS:
			cells[COLS + x].wet = true
			cells[3 * COLS + x].wet = true

func price(crop: int) -> int:
	return CROPS[crop].price * (2 if rules.market == "daily" and crop == deal else 1)

func cost(crop: int) -> int:
	return MYSTERY_COST if rules.market == "mystery" else CROPS[crop].cost

func ripe(c: Dictionary) -> bool:
	return c.crop >= 0 and c.growth >= CROPS[c.crop].days

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	if finished:
		return
	if fade > 0.0:
		var before := fade
		fade -= delta
		if before > 0.6 and fade <= 0.6:
			_new_day()
		return
	day_t += delta
	busy -= delta
	stun -= delta
	_troubles(delta)
	if day_t >= DAY_LEN or Input.is_action_just_pressed("btn_b"):
		_sleep()
		return
	if Input.is_action_just_pressed("btn_c"):
		Sfx.play("tick")
		seed_idx = (seed_idx + 1) % CROPS.size()
	if Input.is_action_just_pressed("ui_accept") and busy <= 0.0 and stun <= 0.0:
		_act(cell_at(man))
	_walk(delta)
	_animals(delta)

func _walk(delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	walking = false
	if busy > 0.0 or stun > 0.0:
		return
	if rules.sky == "drought" and water < BUCKET and man.distance_to(WELL) < 44.0:
		water = BUCKET
		Sfx.play("splash")
		fx.burst(WELL - Vector2(0, 20), Color("7fd0ff"), 12, 150, 4)
	if dir != Vector2.ZERO:
		goal = Vector2.INF
	elif goal != Vector2.INF:
		if man.distance_to(goal) < SPEED * delta:
			man = goal
			goal = Vector2.INF
			if goal_act == "cell":
				_act(cell_at(man))
			elif goal_act == "sleep":
				_sleep()
			return
		dir = (goal - man).normalized()
	if dir != Vector2.ZERO:
		walking = true
		man += dir * SPEED * delta
		if absf(dir.x) > 0.1:
			facing = signf(dir.x)
		man = man.clamp(Vector2(30, 130), Vector2(780, 526))
		if Rect2(40, 60, 160, 286).has_point(man):  # on ne traverse pas la grange
			man = Vector2(man.x, 346) if man.y > 320 else Vector2(200, man.y)
		if fmod(clock, 0.22) < delta:
			fx.puff(man, Color(0.95, 0.9, 0.7, 0.35), 1)

func _planted() -> Array:
	return range(cells.size()).filter(func(i: int) -> bool: return cells[i].crop >= 0)

func _lose_crop(i: int) -> void:
	cells[i].crop = -1
	cells[i].growth = 0
	Sfx.play("down")

## Foudre, corbeau ou taupe : chacun annonce sa case et laisse le temps d'accourir.
func _troubles(delta: float) -> void:
	if rules.sky == "storm":
		bolt_t -= delta
		if bolt >= 0 and bolt_t <= 0.0:
			var p := cell_center(bolt)
			fx.shake(9.0)
			fx.burst(p, Color("fff6a0"), 22, 300, 5)
			Sfx.play("boom")
			if cell_at(man) == bolt:
				stun = 0.9
				fx.popup(man - Vector2(0, 60), "AÏE" if SaveSystem.lang == "fr" else "OUCH", Color("fff6a0"), 20)
			elif cells[bolt].crop >= 0:
				_lose_crop(bolt)
			bolt = -1
			bolt_t = rng.randf_range(2.5, 4.5)
		elif bolt < 0 and bolt_t <= 0.0:
			var all := _planted()
			if not all.is_empty():
				bolt = all[rng.randi_range(0, all.size() - 1)]
				Sfx.play("zap", 0.6, -4.0)
			bolt_t = BOLT_WARN
	if not (rules.pest in ["crows", "mole"]):
		return
	pest_t -= delta
	if pest >= 0:
		if rules.pest == "crows" and man.distance_to(cell_center(pest)) < 52.0:
			Sfx.play("flap")
			fx.burst(cell_center(pest), Color("2b2b3a"), 10, 200, 4)
			_pest_gone()
		elif pest_t <= 0.0:
			_lose_crop(pest)
			fx.puff(cell_center(pest), Color(0.6, 0.4, 0.2, 0.8), 8)
			_pest_gone()
		elif cells[pest].crop < 0:
			_pest_gone()
	elif pest_t <= 0.0:
		var all := _planted().filter(func(i: int) -> bool: return man.distance_to(cell_center(i)) > 80.0)
		pest_t = 1.0
		if not all.is_empty():
			pest = all[rng.randi_range(0, all.size() - 1)]
			pest_t = PEST_TIME
			Sfx.play("error", 0.7, -4.0)

func _pest_gone() -> void:
	pest = -1
	pest_t = rng.randf_range(4.0, 7.0)

func _animals(delta: float) -> void:
	for h in hens:
		h.wait -= delta
		if h.wait <= 0.0:
			h.pos = h.pos.move_toward(h.to, 40 * delta)
			if h.pos == h.to:
				h.wait = rng.randf_range(0.5, 2.5)
				h.to = HENS.position + Vector2(rng.randf(), rng.randf()) * HENS.size
	for i in range(eggs.size() - 1, -1, -1):
		if man.distance_to(eggs[i]) < 26:
			fx.popup(eggs[i] - Vector2(0, 20), "+12", Color("ffe27a"), 18)
			eggs.remove_at(i)
			GameManager.add_score(4)
			_earn(12)

func _earn(n: int) -> void:
	gold += n
	var done := gold >= target
	if rules.market == "order":
		done = order.values().all(func(k: int) -> bool: return k <= 0)
	if done and not finished:
		finished = true
		GameManager.add_score(200 + (max_days - day) * 20)
		level_won.emit()

## Une seule touche : l'action dépend de l'état de la case.
func _act(i: int) -> void:
	if i < 0:
		return
	var c: Dictionary = cells[i]
	var p := cell_center(i)
	if c.canal:
		return
	busy = 0.22
	if i == pest and rules.pest == "mole":
		tool = 87
		Sfx.play("hit")
		fx.burst(p, Color("8a5a3a"), 14, 220, 5)
		fx.popup(p - Vector2(0, 24), "+10", Color("ffe27a"), 18)
		_pest_gone()
		_earn(10)
	elif c.rock > 0:
		tool = 87
		c.rock -= 1
		Sfx.play("metal")
		fx.burst(p, Color("b8c0cc"), 9, 170, 4)
		if c.rock == 0 and rng.randf() < 0.3:
			fx.popup(p - Vector2(0, 24), "+15", Color("7df0ff"), 20)
			Sfx.play("gem")
			_earn(15)
	elif c.weed:
		tool = 84
		c.weed = false
		Sfx.play("pluck")
		fx.burst(p, Color("7a9a3a"), 10, 150, 4)
	elif not c.tilled:
		tool = 87
		c.tilled = true
		c.wet = rain or c.wet
		Sfx.play("chop")
		fx.burst(p, Color("c07a4a"), 8, 130, 4)
	elif ripe(c):
		tool = 84
		var crop: Dictionary = CROPS[c.crop]
		var gain := price(c.crop)
		if order.has(c.crop):
			order[c.crop] -= 1
		fx.popup(p - Vector2(0, 24), "+%d" % gain, Color("ffe27a"), 22)
		fx.burst(p, Color("ffe27a"), 12, 190, 4)
		if crop.again > 0:
			c.growth -= crop.again
		else:
			c.crop = -1
			c.growth = 0
		GameManager.add_score(6)
		_earn(gain)
	elif c.crop < 0:
		var crop: Dictionary = CROPS[seed_idx]
		if gold < cost(seed_idx):
			busy = 0.0
			Sfx.play("error")
			fx.popup(p - Vector2(0, 24), "TROP CHER" if SaveSystem.lang == "fr" else "TOO EXPENSIVE", Color("ff8a7a"), 14)
			return
		tool = crop.bag
		gold -= cost(seed_idx)
		c.crop = seed_idx if rules.market != "mystery" else rng.randi_range(0, 3)
		c.growth = 0
		Sfx.play("pluck")
		fx.popup(p - Vector2(0, 24), "-%d" % cost(seed_idx), Color("ffb09a"), 14)
	elif not c.wet and rules.sky == "drought" and water <= 0:
		busy = 0.0
		Sfx.play("error")
		fx.popup(p - Vector2(0, 24), "SEAU VIDE" if SaveSystem.lang == "fr" else "EMPTY BUCKET", Color("ff8a7a"), 14)
	elif not c.wet:
		tool = 73
		water -= int(rules.sky == "drought")
		c.wet = true
		Sfx.play("splash", 1.2, -4.0)
		fx.burst(p, Color("7fd0ff"), 10, 130, 4)
	else:
		busy = 0.0

func _sleep() -> void:
	Sfx.play("down")
	fade = 1.2
	goal = Vector2.INF
	walking = false

func _new_day() -> void:
	for c in cells:
		if c.crop >= 0 and c.wet and not c.weed:
			c.growth = mini(c.growth + 1, CROPS[c.crop].days)
		c.wet = false
	day += 1
	day_t = 0.0
	if day > max_days:
		finished = true
		level_lost.emit()
		return
	rain = rng.randf() < 0.25 and rules.sky == "normal"
	deal = (deal + rng.randi_range(1, 3)) % 4
	pest = -1
	bolt = -1
	if rules.pest == "weeds":
		for i in 5:
			var c: Dictionary = cells[rng.randi_range(0, cells.size() - 1)]
			var all := _planted()
			if i < 3 and not all.is_empty():
				c = cells[all[rng.randi_range(0, all.size() - 1)]]
			c.weed = not c.canal and c.rock == 0
	_wet_banks()
	if rain:
		for c in cells:
			c.wet = c.tilled
	for h in hens:
		Sfx.play("pluck")
		eggs.append(h.pos + Vector2(rng.randf_range(-20, 20), 14))
	man = DOOR

func _unhandled_input(event: InputEvent) -> void:
	if finished or fade > 0.0 or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var p: Vector2 = event.position
	for i in CROPS.size():
		if seed_rect(i).has_point(p):
			seed_idx = i
	if bed_rect().has_point(p):
		_sleep()
	elif Rect2(48, 60, 144, 290).has_point(p):
		goal = DOOR
		goal_act = "sleep"
	elif p.x < 790:
		var i := cell_at(p)
		goal = cell_center(i) if i >= 0 else p.clamp(Vector2(30, 130), Vector2(780, 526))
		goal_act = "cell" if i >= 0 else ""

func _spr(n: int, at: Vector2, s := 3.0, tint := Color.WHITE) -> void:
	Sprites.draw(self, ART + "t%d.png" % n, Rect2(at.round(), Vector2(16, 16) * s), tint)

func _barn() -> void:
	var o := Vector2(48, 60)
	draw_set_transform(Vector2(120, 350), 0, Vector2(1, 0.25))
	draw_circle(Vector2.ZERO, 88, Color(0, 0, 0, 0.18))
	draw_set_transform(Vector2.ZERO)
	for r in [[4, 90, 91, 92], [5, 102, 127, 104]]:
		for k in 3:
			_spr(r[k + 1], o + Vector2(k, r[0]) * T)
	_spr(82, o + Vector2(1, 0) * T)
	for r in [[1, 93, 94, 95], [2, 105, 106, 107], [3, 117, 118, 119], [4, 129, 0, 131]]:
		for k in 3:
			if r[k + 1] > 0:
				_spr(r[k + 1], o + Vector2(k, r[0]) * T)

func _draw() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	draw_rect(Rect2(0, 0, 960, 540), GRASS)
	for i in 90:  # touffes d'herbe et fleurs
		var p := Vector2(fposmod(i * 173.0, 800), 60 + fposmod(i * 97.0, 480))
		var c := GRASS.darkened(0.16)
		draw_rect(Rect2(p, Vector2(3, 6)), c)
		draw_rect(Rect2(p + Vector2(6, -3), Vector2(3, 9)), c)
		draw_rect(Rect2(p + Vector2(12, 0), Vector2(3, 6)), c)
		if i % 6 == 0:
			var f := p + Vector2(24, 0)
			for d in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
				draw_rect(Rect2(f + d, Vector2(3, 3)), Color("fff2c0") if i % 12 else Color("ffc2d8"))
			draw_rect(Rect2(f, Vector2(3, 3)), Color("ffb03a"))
	# Chemin de la grange au champ
	for k in 3:
		_spr([60, 61, 62][k], Vector2(144 + k * 32, 342), 3.0)
	for i in cells.size():
		var c: Dictionary = cells[i]
		var at := FIELD + Vector2(i % COLS, i / COLS) * T
		if c.canal:
			draw_rect(Rect2(at, Vector2(T, T)), Color("3a8fc8"))
			draw_rect(Rect2(at, Vector2(T, 6)), Color("2a6a9a"))
			for k in 2:
				var x := fposmod(i * 13.0 + k * 24.0 + clock * 22.0, T - 12.0)
				draw_rect(Rect2(at + Vector2(x, 15 + k * 15), Vector2(12, 3)), Color(1, 1, 1, 0.55))
			continue
		if c.rock > 0:
			_pixel("rock%d" % c.rock, ["..####..", ".#oooo#.", "#owooox#", "#oooxoo#" if c.rock == 2 else "#o##xoo#", "#xoooox#", ".######."], {"#": "4a5060", "o": "98a2b0", "w": "d8e0ea", "x": "6e7788"}, at + Vector2(T / 2, T / 2), 5.0)
			continue
		if c.weed and not c.tilled:
			_weed(at)
		if not c.tilled:
			draw_rect(Rect2(at + Vector2(3, 3), Vector2(T - 6, T - 6)), Color(1, 1, 0.8, 0.10 if (i % COLS + i / COLS) % 2 else 0.17))
			continue
		var l: bool = i % COLS > 0 and cells[i - 1].tilled
		var r: bool = i % COLS < COLS - 1 and cells[i + 1].tilled
		var n := 1 if l and r else (2 if l else (0 if r else 3))
		_spr((48 if c.wet else 60) + n, at)
		if c.weed:
			_weed(at)
		if c.crop >= 0:
			var crop: Dictionary = CROPS[c.crop]
			var done := ripe(c)
			var stage: int = 2 if done else mini(1, c.growth * 2 / crop.days)
			var lift := absf(sin(clock * 4 + i)) * 4 if done else 0.0
			_spr(crop.stages[stage], at - Vector2(0, 8 + lift))
			if done:
				var q := at + Vector2(38, 0)
				draw_rect(Rect2(q - Vector2(1.5, 6), Vector2(3, 12)), Color(1, 1, 0.7, 0.5 + 0.5 * sin(clock * 6 + i)))
				draw_rect(Rect2(q - Vector2(6, 1.5), Vector2(12, 3)), Color(1, 1, 0.7, 0.5 + 0.5 * sin(clock * 6 + i)))
			elif not c.wet:
				# Goutte : cette plante a soif
				var d := at + Vector2(38, 4 + sin(clock * 5 + i) * 2)
				draw_colored_polygon(PackedVector2Array([d + Vector2(0, -9), d + Vector2(6, 2), d + Vector2(0, 7), d + Vector2(-6, 2)]), Color("1c4f8f"))
				draw_colored_polygon(PackedVector2Array([d + Vector2(0, -6), d + Vector2(4, 2), d + Vector2(0, 5), d + Vector2(-4, 2)]), Color("7fd0ff"))
	var here := cell_at(goal if goal != Vector2.INF else man)
	if here >= 0:
		var at := FIELD + Vector2(here % COLS, here / COLS) * T
		draw_rect(Rect2(at + Vector2(1, 1), Vector2(T - 2, T - 2)), Color(1, 1, 1, 0.85), false, 3.0)
	if bolt >= 0:
		var at := cell_center(bolt)
		draw_rect(Rect2(at - Vector2(T, T) / 2, Vector2(T, T)), Color(1, 0.95, 0.3, 0.35 + 0.25 * sin(clock * 22.0)))
		draw_rect(Rect2(at - Vector2(T, T) / 2, Vector2(T, T)), Color("fff6a0"), false, 4.0)
	# Tout ce qui est debout, du fond vers l'avant
	var things: Array = [[346.0, _barn]]
	for t in TREES:
		things.append([float(t[2]), _spr.bind(t[0], Vector2(t[1] - 24, t[2] - 48))])
	for k in 2:
		things.append([150.0, _spr.bind([98, 99][k], Vector2(660 + k * 48, 108))])
		things.append([306.0, _spr.bind([110, 111][k], Vector2(696 + k * 48, 330))])
	things.append([392.0, _spr.bind(85, Vector2(0, 300))])
	things.append([400.0, _spr.bind(121, Vector2(716 + sin(clock * 0.3) * 20, 380 - absf(sin(clock * 2)) * 2))])
	for e in eggs:
		things.append([e.y - 30, _spr.bind(125, e - Vector2(16, 28), 2.0)])
	for h in hens:
		var hop := absf(sin(clock * 9)) * 4 if h.wait <= 0.0 else 0.0
		things.append([h.pos.y, _spr.bind(122, h.pos - Vector2(24, 44 + hop))])
	things.append([man.y, _farmer])
	if rules.sky == "drought":
		things.append([WELL.y, _well])
	if pest >= 0:
		things.append([cell_center(pest).y + 12.0, _crow if rules.pest == "crows" else _mole])
	things.sort_custom(func(a, b): return a[0] < b[0])
	for t in things:
		t[1].call()
	if rain:
		for i in 90:
			var p := Vector2(fposmod(i * 71.0 - clock * 130, 820) - 10, fposmod(i * 131.0 + clock * 620, 560) - 10)
			draw_line(p, p + Vector2(-3, 14), Color(0.75, 0.9, 1, 0.55), 2)
		draw_rect(Rect2(0, 0, 800, 540), Color(0.2, 0.3, 0.6, 0.14))
	if rules.sky == "storm":
		draw_rect(Rect2(0, 0, 800, 540), Color(0.12, 0.14, 0.35, 0.3))
		if bolt >= 0 and bolt_t < 0.12:
			var at := cell_center(bolt)
			draw_polyline([Vector2(at.x + 40, 0), Vector2(at.x - 20, at.y * 0.4), Vector2(at.x + 24, at.y * 0.45), at], Color("fffbd0"), 9.0)
	elif rules.sky == "drought":
		draw_rect(Rect2(0, 0, 800, 540), Color(1.0, 0.6, 0.1, 0.13))
	var dusk := clampf((day_t / DAY_LEN - 0.6) / 0.4, 0, 1)
	draw_rect(Rect2(0, 0, 800, 540), Color(0.45, 0.15, 0.35, 0.36 * dusk))
	fx.draw(self)
	_hud()
	if fade > 0.0:
		draw_rect(Rect2(0, 0, 960, 540), Color(0.05, 0.05, 0.16, clampf(1.6 - absf(fade - 0.6) * 2.6, 0, 1)))
		if fade < 0.95 and fade > 0.25 and day <= max_days:
			UiTheme.text(self, Vector2(480, 270), ("JOUR %d" if SaveSystem.lang == "fr" else "DAY %d") % (day + (1 if fade > 0.6 else 0)), 36, Color("ffe9a0"), 0)

func _pixel(name: String, rows: Array, colors: Dictionary, at: Vector2, k := 3.0, flip := false) -> void:
	var t := Kit.art("garden_" + name, rows, colors)
	var size := t.get_size() * k
	draw_texture_rect(t, Rect2((at - size / 2.0).round(), Vector2(-size.x if flip else size.x, size.y)), false)

func _weed(at: Vector2) -> void:
	_pixel("weed", ["#...#...#", ".#..#..#.", "#.#.#.#.#", ".#.###.#.", "..#####..", "...###..."], {"#": "4d6b1e"}, at + Vector2(T / 2, T / 2 + 10 + sin(clock * 3.0 + at.x) * 1.5), 4.0)

func _well() -> void:
	_pixel("well", ["...######...", "..#rrrrrr#..", ".#rrrrrrrr#.", "############", "..#......#..", "..#..##..#..", "..#..##..#..", "############", "#ssbbbbbbss#", "#s#ss#ss#s##", "#ss#ss#ss#s#", "############"], {"#": "3f2832", "r": "b0503a", "s": "98a2b0", "b": "5ab8f0"}, WELL - Vector2(0, 30), 5.0)

func _crow() -> void:
	var drop := clampf((pest_t - PEST_TIME + 1.6) / 1.6, 0.0, 1.0)
	var at := cell_center(pest) + Vector2(-drop * 130.0, -drop * 190.0 - 14.0)
	draw_rect(Rect2(cell_center(pest) + Vector2(-14, 8), Vector2(28, 6)), Color(0, 0, 0, 0.3))
	if drop > 0.0 and fmod(clock, 0.24) < 0.12:
		_pixel("crow_up", ["##.....##", ".##...##.", "..#####..", "...###wy", "....##..."].map(func(q: String) -> String: return q.rpad(9, ".")), {"#": "23202e", "w": "ffffff", "y": "ffb02e"}, at, 5.0)
	else:
		_pixel("crow", ["....###..", "....#w#yy", "#.#####..", ".######..", "..####...", "...#.#..."], {"#": "23202e", "w": "ffffff", "y": "ffb02e"}, at + Vector2(0, 5 if fmod(clock, 0.4) < 0.2 and drop <= 0.0 else 0), 5.0)
	_countdown(pest_t / PEST_TIME)

func _mole() -> void:
	_pixel("mole", ["..####..", ".#mmmm#.", ".#wmmw#.", "#mmppmm#", "#mmmmmm#", "dddddddd", ".dddddd."], {"#": "3f2832", "m": "7a6a78", "w": "ffffff", "p": "ff8aa8", "d": "8f563b"}, cell_center(pest) - Vector2(0, 8.0 + sin(clock * 10.0) * 2.0), 5.0)
	_countdown(pest_t / PEST_TIME)

func _countdown(k: float) -> void:
	var at := cell_center(pest) - Vector2(22, 44)
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(48, 9)), Color("3f2832"))
	draw_rect(Rect2(at, Vector2(44 * clampf(k, 0.0, 1.0), 5)), Color("ff6a5a"))

func _farmer() -> void:
	draw_set_transform(man, 0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, 16, Color(0, 0, 0, 0.22))
	var hop := absf(sin(clock * 11)) * 5 if walking else 0.0
	draw_set_transform(man + Vector2(0, -hop), 0, Vector2(-facing, 1))
	_spr(109, Vector2(-24, -46))
	draw_set_transform(Vector2.ZERO)
	if stun > 0.0:
		for i in 3:
			draw_rect(Rect2(man + Vector2(-12 + i * 10, -62 - fposmod(clock * 40.0 + i * 9, 22.0)), Vector2(6, 6)), Color(0.3, 0.3, 0.35, 0.7))
	if rules.sky == "drought":
		for i in BUCKET:
			draw_rect(Rect2(man + Vector2(-25 + i * 7, -62), Vector2(6, 7)), Color("3f2832"))
			draw_rect(Rect2(man + Vector2(-24 + i * 7, -61), Vector2(4, 5)), Color("5ab8f0") if i < water else Color("6b5a5a"))
	if busy > 0.0:
		_spr(tool, man + Vector2(-16 + facing * 24, -58 + sin(busy * 16) * 14), 2.0)

## Planche de bois pour les compteurs.
func _board(r: Rect2, on := false) -> void:
	draw_rect(r, Color("3f2832"))
	draw_rect(r.grow(-3), Color("ffcf7a") if on else Color("b86f50"))
	draw_rect(r.grow(-6), Color("8f563b") if not on else Color("a8683f"))
	draw_rect(Rect2(r.position + Vector2(6, 6), Vector2(r.size.x - 12, 3)), Color(1, 1, 1, 0.16))

func _hud() -> void:
	var fr := SaveSystem.lang == "fr"
	_board(Rect2(-6, -8, 972, 60))
	UiTheme.text(self, Vector2(16, 34), ("JOUR %d/%d" if fr else "DAY %d/%d") % [mini(day, max_days), max_days], 18)
	var bar := Rect2(200, 18, 220, 16)
	UiTheme.bar(self, bar, day_t / DAY_LEN, Color("ffb52e") if day_t < DAY_LEN * 0.75 else Color("8a6ad8"))
	var sun := Vector2(bar.position.x + bar.size.x * day_t / DAY_LEN, 26)
	draw_rect(Rect2(sun - Vector2(9, 9), Vector2(18, 18)), Color("7a4a10"))
	draw_rect(Rect2(sun - Vector2(6, 6), Vector2(12, 12)), Color("ffe27a"))
	UiTheme.text(self, Vector2(436, 33), ("IL PLEUT !" if fr else "RAIN!") if rain else "", 14, Color("aee2ff"))
	if rules.market == "order":
		var x := 950.0
		for k: int in order:
			UiTheme.text(self, Vector2(x, 34), "x%d" % maxi(0, order[k]), 18, Color("ffe27a") if order[k] > 0 else Color("7dffa0"), 1)
			_spr(CROPS[k].fruit, Vector2(x - 84, 2), 2.5)
			x -= 96.0
		UiTheme.text(self, Vector2(x - 6, 34), str(gold), 16, Color("ffe27a"), 1)
	else:
		UiTheme.text(self, Vector2(944, 34), ("PIÈCES %d/%d" if fr else "COINS %d/%d") % [gold, target], 18, Color("ffe27a"), 1)
	draw_rect(Rect2(798, 52, 162, 488), Color("5a3a30"))
	draw_rect(Rect2(798, 52, 4, 488), Color("3f2832"))
	UiTheme.text(self, Vector2(879, 84), "GRAINES" if fr else "SEEDS", 14, Color("ffe9c0"), 0)
	UiTheme.text(self, Vector2(879, 108), "prix, vente" if fr else "cost, sale", 11, Color("e0b898"), 0)
	for i in CROPS.size():
		var r := seed_rect(i)
		var c: Dictionary = CROPS[i]
		_board(r, i == seed_idx)
		_spr(c.bag, r.position + Vector2(4, 16))
		if rules.market == "mystery":
			UiTheme.text(self, r.position + Vector2(96, 54), "?", 32, Color("ffe27a"), 0)
			UiTheme.text(self, r.position + Vector2(28, 24), str(MYSTERY_COST), 12, Color("ffe27a"), 0)
			continue
		UiTheme.text(self, r.position + Vector2(54, 27), c.fr if fr else c.en, 11)
		UiTheme.text(self, r.position + Vector2(54, 46), "%d > %d" % [c.cost, price(i)], 11, Color("7dffa0") if rules.market == "daily" and i == deal else Color("ffe27a") if gold >= c.cost else Color("ff9a8a"))
		UiTheme.text(self, r.position + Vector2(54, 65), ("%d jours" if fr else "%d days") % c.days + (" +" if c.again else ""), 10, Color("bfe8a0"))
		if rules.market == "daily" and i == deal:
			draw_rect(Rect2(r.end - Vector2(40, 76), Vector2(38, 24)), Color("e8402f"))
			UiTheme.text(self, r.end - Vector2(21, 58), "x2", 14, Color.WHITE, 0)
	_board(bed_rect())
	UiTheme.text(self, bed_rect().get_center() + Vector2(0, 8), "DORMIR" if fr else "SLEEP", 16, Color("cfd6ff"), 0)
