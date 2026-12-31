extends StyleBase

const INFO := {
	"title": "La Ferme !",
	"title_en": "Silence of the Yams",
	"fr": "Flèches ou Clic : aller   Espace : agir   Maj : graine   X : dormir",
	"en": "Arrows or Click: walk   Space: act   Shift: seed   X: sleep",
	"goal_fr": "Laboure, sème, arrose chaque jour, récolte : gagne assez de pièces.",
	"goal_en": "Till, sow, water every day, harvest: earn enough coins.",
}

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
var clock := 0.0
var fx := Fx.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8686
	palette = data.params.get("palette", {})
	target = 260 + clampi(data.params.get("gd_target", 500) - 400, 0, 400) / 40 * 10
	for i in COLS * ROWS:
		cells.append({"tilled": false, "crop": -1, "growth": 0, "wet": false})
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
	if day_t >= DAY_LEN or Input.is_action_just_pressed("btn_b"):
		_sleep()
		return
	if Input.is_action_just_pressed("btn_c"):
		Sfx.play("tick")
		seed_idx = (seed_idx + 1) % CROPS.size()
	if Input.is_action_just_pressed("ui_accept") and busy <= 0.0:
		_act(cell_at(man))
	_walk(delta)
	_animals(delta)

func _walk(delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	walking = false
	if busy > 0.0:
		return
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
	if gold >= target and not finished:
		finished = true
		GameManager.add_score(200 + (max_days - day) * 20)
		level_won.emit()

## Une seule touche : l'action dépend de l'état de la case.
func _act(i: int) -> void:
	if i < 0:
		return
	var c: Dictionary = cells[i]
	var p := cell_center(i)
	busy = 0.22
	if not c.tilled:
		tool = 87
		c.tilled = true
		c.wet = rain
		Sfx.play("chop")
		fx.burst(p, Color("c07a4a"), 8, 130, 4)
	elif ripe(c):
		tool = 84
		var crop: Dictionary = CROPS[c.crop]
		fx.popup(p - Vector2(0, 24), "+%d" % crop.price, Color("ffe27a"), 22)
		fx.burst(p, Color("ffe27a"), 12, 190, 4)
		if crop.again > 0:
			c.growth -= crop.again
		else:
			c.crop = -1
			c.growth = 0
		GameManager.add_score(6)
		_earn(crop.price)
	elif c.crop < 0:
		var crop: Dictionary = CROPS[seed_idx]
		if gold < crop.cost:
			busy = 0.0
			Sfx.play("error")
			fx.popup(p - Vector2(0, 24), "TROP CHER" if SaveSystem.lang == "fr" else "TOO EXPENSIVE", Color("ff8a7a"), 14)
			return
		tool = crop.bag
		gold -= crop.cost
		c.crop = seed_idx
		c.growth = 0
		Sfx.play("pluck")
		fx.popup(p - Vector2(0, 24), "-%d" % crop.cost, Color("ffb09a"), 14)
	elif not c.wet:
		tool = 73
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
		if c.crop >= 0 and c.wet:
			c.growth = mini(c.growth + 1, CROPS[c.crop].days)
		c.wet = false
	day += 1
	day_t = 0.0
	if day > max_days:
		finished = true
		level_lost.emit()
		return
	rain = rng.randf() < 0.25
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
		if not c.tilled:
			draw_rect(Rect2(at + Vector2(3, 3), Vector2(T - 6, T - 6)), Color(1, 1, 0.8, 0.10 if (i % COLS + i / COLS) % 2 else 0.17))
			continue
		var l: bool = i % COLS > 0 and cells[i - 1].tilled
		var r: bool = i % COLS < COLS - 1 and cells[i + 1].tilled
		var n := 1 if l and r else (2 if l else (0 if r else 3))
		_spr((48 if c.wet else 60) + n, at)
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
	things.sort_custom(func(a, b): return a[0] < b[0])
	for t in things:
		t[1].call()
	if rain:
		for i in 90:
			var p := Vector2(fposmod(i * 71.0 - clock * 130, 820) - 10, fposmod(i * 131.0 + clock * 620, 560) - 10)
			draw_line(p, p + Vector2(-3, 14), Color(0.75, 0.9, 1, 0.55), 2)
		draw_rect(Rect2(0, 0, 800, 540), Color(0.2, 0.3, 0.6, 0.14))
	var dusk := clampf((day_t / DAY_LEN - 0.6) / 0.4, 0, 1)
	draw_rect(Rect2(0, 0, 800, 540), Color(0.45, 0.15, 0.35, 0.36 * dusk))
	fx.draw(self)
	_hud()
	if fade > 0.0:
		draw_rect(Rect2(0, 0, 960, 540), Color(0.05, 0.05, 0.16, clampf(1.6 - absf(fade - 0.6) * 2.6, 0, 1)))
		if fade < 0.95 and fade > 0.25 and day <= max_days:
			UiTheme.text(self, Vector2(480, 270), ("JOUR %d" if SaveSystem.lang == "fr" else "DAY %d") % (day + (1 if fade > 0.6 else 0)), 36, Color("ffe9a0"), 0)

func _farmer() -> void:
	draw_set_transform(man, 0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, 16, Color(0, 0, 0, 0.22))
	var hop := absf(sin(clock * 11)) * 5 if walking else 0.0
	draw_set_transform(man + Vector2(0, -hop), 0, Vector2(-facing, 1))
	_spr(109, Vector2(-24, -46))
	draw_set_transform(Vector2.ZERO)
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
		UiTheme.text(self, r.position + Vector2(54, 27), c.fr if fr else c.en, 11)
		UiTheme.text(self, r.position + Vector2(54, 46), "%d > %d" % [c.cost, c.price], 11, Color("ffe27a") if gold >= c.cost else Color("ff9a8a"))
		UiTheme.text(self, r.position + Vector2(54, 65), ("%d jours" if fr else "%d days") % c.days + (" +" if c.again else ""), 10, Color("bfe8a0"))
	_board(bed_rect())
	UiTheme.text(self, bed_rect().get_center() + Vector2(0, 8), "DORMIR" if fr else "SLEEP", 16, Color("cfd6ff"), 0)
