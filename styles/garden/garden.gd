extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 10
const ROWS := 6
const TILE := 52.0
const OX := (PW - COLS * TILE) / 2
const OY := 110.0
const SEASONS := ["Printemps", "Été", "Automne", "Hiver"]
const CROPS := [
	{"name": "navet", "price": 60, "days": 3, "seasons": [0], "color": "dddddd"},
	{"name": "tomate", "price": 90, "days": 5, "seasons": [1], "color": "ff5533"},
	{"name": "citrouille", "price": 150, "days": 7, "seasons": [2], "color": "ff9933"},
	{"name": "fraise", "price": 120, "days": 6, "seasons": [0, 1], "color": "ff4477"},
	{"name": "blé", "price": 70, "days": 4, "seasons": [0, 1, 2], "color": "ffdd55"},
]

var grid: Array = []
var cursor := Vector2i(0, 0)
var seed_idx := 0
var gold := 50
var target := 500
var day := 1
var max_days := 30
var season := 0
var sprinklers := 1
var chickens: Array = []
var cow := {"pos": Vector2(), "milk_t": 0.0}
var eggs: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8686
	palette = data.params.get("palette", {})
	target = data.params.get("gd_target", 500)
	max_days = data.params.get("gd_days", 30)
	grid.clear()
	for i in COLS * ROWS:
		grid.append({"crop": -1, "growth": 0, "watered": false})
	cursor = Vector2i(0, 0)
	seed_idx = 0
	gold = 50
	day = 1
	season = 0
	sprinklers = 1
	chickens.clear()
	for i in 3:
		chickens.append({"pos": Vector2(rng.randf_range(OX, OX + COLS * TILE), rng.randf_range(OY, OY + ROWS * TILE)), "t": rng.randf() * 4})
	cow = {"pos": Vector2(OX - 70, OY + ROWS * TILE / 2), "milk_t": 0.0}
	eggs.clear()
	finished = false

func _cell(c: int, r: int) -> Dictionary:
	return grid[r * COLS + c]

func _process(delta: float) -> void:
	if finished:
		return
	for c in chickens:
		c.t += delta
		if c.t > 3.0:
			c.t = 0.0
			c.pos += Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
			c.pos.x = clamp(c.pos.x, OX, OX + COLS * TILE)
			c.pos.y = clamp(c.pos.y, OY, OY + ROWS * TILE)
			if rng.randf() < 0.4:
				eggs.append(c.pos + Vector2(10, 10))
	cow.milk_t += delta
	if cow.milk_t > 20.0:
		cow.milk_t = 0.0
	for e in eggs:
		if man_dist(e) < 20:
			e.got = true
			gold += 25
			GameManager.add_score(25)
	eggs = eggs.filter(func(e): return not e.get("got", false))
	if cow.milk_t > 18.0 and man_dist(cow.pos + Vector2(0, -20)) < 40:
		cow.milk_t = 0.0
		gold += 40
		GameManager.add_score(40)
	queue_redraw()

func man_dist(p: Vector2) -> float:
	return p.distance_to(Vector2(OX + (cursor.x + 0.5) * TILE, OY + (cursor.y + 0.5) * TILE))

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventKey and event.pressed:
		pass
	if Input.is_action_just_pressed("ui_left"):
		cursor.x = (cursor.x - 1 + COLS) % COLS
	elif Input.is_action_just_pressed("ui_right"):
		cursor.x = (cursor.x + 1) % COLS
	elif Input.is_action_just_pressed("ui_up"):
		cursor.y = (cursor.y - 1 + ROWS) % ROWS
	elif Input.is_action_just_pressed("ui_down"):
		cursor.y = (cursor.y + 1) % ROWS
	elif Input.is_action_just_pressed("ui_select"):
		seed_idx = (seed_idx + 1) % CROPS.size()
	elif Input.is_action_just_pressed("ui_accept"):
		_action()
	elif Input.is_action_just_pressed("ui_cancel"):
		_sleep()

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var c := int((event.position.x - OX) / TILE)
		var r := int((event.position.y - OY) / TILE)
		if c >= 0 and c < COLS and r >= 0 and r < ROWS and sprinklers > 0:
			var cell := _cell(c, r)
			if cell.crop == -1 and not cell.get("sprinkler", false):
				cell.sprinkler = true
				sprinklers -= 1

func _action() -> void:
	var cell := _cell(cursor.x, cursor.y)
	if cell.crop >= 0 and cell.growth >= CROPS[cell.crop].days:
		gold += CROPS[cell.crop].price
		GameManager.add_score(CROPS[cell.crop].price)
		cell.crop = -1
		cell.growth = 0
		cell.watered = false
	elif cell.crop == -1:
		var crop: Dictionary = CROPS[seed_idx]
		if season in crop.seasons and gold >= crop.price / 2:
			gold -= int(crop.price / 2)
			cell.crop = seed_idx
			cell.growth = 0
			cell.watered = false
	elif not cell.watered:
		cell.watered = true

func _sleep() -> void:
	day += 1
	season = (day / 8) % 4
	for i in grid.size():
		var cell: Dictionary = grid[i]
		if cell.crop >= 0:
			if cell.watered:
				cell.growth += 1
				cell.watered = false
			elif season == 3:
				cell.crop = -1
				cell.growth = 0
	for r in ROWS:
		for c in COLS:
			var cell := _cell(c, r)
			if _near_sprinkler(c, r):
				cell.watered = true
	if day > max_days:
		finished = true
		if gold >= target:
			GameManager.add_score(300)
			level_won.emit()
		else:
			level_lost.emit()

func _near_sprinkler(c: int, r: int) -> bool:
	for i in grid.size():
		var cell: Dictionary = grid[i]
		if cell.get("sprinkler", false):
			var sc := Vector2i(i % COLS, i / COLS)
			if abs(sc.x - c) <= 1 and abs(sc.y - r) <= 1:
				return true
	return false

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a2a12"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			var cell := _cell(c, r)
			var rect := Rect2(OX + c * TILE, OY + r * TILE, TILE - 4, TILE - 4)
			draw_rect(rect, Color("5a4028") if cell.watered else Color("7a5a38"))
			if cell.crop >= 0:
				var crop: Dictionary = CROPS[cell.crop]
				var frac := float(cell.growth) / crop.days
				draw_circle(rect.get_center(), 6 + 10 * frac, Color(crop.color))
			elif cell.get("sprinkler", false):
				draw_circle(rect.get_center(), 10, Color("66ccff"))
	for e in eggs:
		draw_circle(e, 5, Color("fff8dd"))
	draw_circle(cow.pos, 14, Color("8a6a4a"))
	for c in chickens:
		draw_circle(c.pos, 6, Color("ffffff"))
	var crect := Rect2(OX + cursor.x * TILE, OY + cursor.y * TILE, TILE - 4, TILE - 4)
	draw_rect(crect, Color(palette.get("player", "ffee00")), false, 3.0)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Jour %d/%d  Saison: %s   Or: %d/%d" % [day, max_days, SEASONS[season], gold, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	var crop: Dictionary = CROPS[seed_idx]
	draw_string(font, Vector2(16, 56), "Graine (Shift): %s  coût %d  vente %d  jours %d  saisons OK: %s" % [crop.name, int(crop.price / 2), crop.price, crop.days, str(crop.seasons)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, pellet_col)
	draw_string(font, Vector2(16, PH - 14), "Entree=planter/tomber/récolter Echap=dormir (nuit)  Case dorée = arrosoir auto (1 posée, clic case vide en haut à droite pour poser)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, pellet_col)
