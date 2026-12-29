extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 10
const ROWS := 20
const CELL := 22.0
const OX := 110.0
const OY := 50.0
const PANEL_X := 380.0

const SHAPES := {
	"I": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)],
	"O": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
	"T": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)],
	"S": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)],
	"Z": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)],
	"J": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
	"L": [Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
}

const WORDS := [
	"ARC", "GOD", "TOWER", "STAR", "MOON", "FIRE", "WATER", "LIGHT", "DARK", "PLAY",
	"GAME", "LEVEL", "SEED", "LUCK", "HERO", "KING", "LOVE", "TIME", "CODE", "MATH",
	"NOTE", "BOLT", "COLD", "GOLD", "ITEM", "MANA", "PORT", "RUNE", "SWORD", "ULTRA",
	"VOID", "WIND", "ZONE", "QUEST", "TEMPLE", "BLADE", "CROWN", "DREAM", "FLAME", "GHOST",
	"HEART", "MAGIC", "PIXEL", "POWER", "ROBOT", "STORM", "BRAVE", "CHAOS", "DANCE", "EMBER",
	"FROST", "GLORY", "HASTE", "IVORY", "JUICE", "KARMA", "LASER", "MYTH", "NOBLE", "ORBIT",
	"PRISM", "QUARK", "RAPID", "SOLAR", "TIGER", "UNITY", "VIVID", "WALTZ", "YIELD", "ZESTY",
]

var grid: Array = []
var cur_cells: Array = []
var cur_letters: Array = []
var cur_pos := Vector2i.ZERO
var acc := 0.0
var lock_acc := 0.0
var score := 0
var lines := 0
var level := 1
var target := 2000
var time_left := 180.0
var rack: Array = []
var last_word := ""
var word_flash := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4747
	palette = data.params.get("palette", {})
	target = int(data.params.get("wt_target", 2000))
	time_left = data.params.get("wt_time", 180.0)
	grid.clear()
	for r in ROWS:
		var row: Array = []
		for c in COLS:
			row.append("")
		grid.append(row)
	score = 0
	lines = 0
	level = 1
	acc = 0.0
	lock_acc = 0.0
	rack.clear()
	last_word = ""
	word_flash = 0.0
	finished = false
	_spawn()

func _spawn() -> void:
	var keys := SHAPES.keys()
	var shape: Array = SHAPES[keys[rng.randi_range(0, keys.size() - 1)]]
	cur_cells = shape.duplicate()
	cur_letters.clear()
	for i in cur_cells.size():
		cur_letters.append(char(rng.randi_range(65, 90)))
	cur_pos = Vector2i(COLS / 2 - 2, 0)
	if _collides(cur_cells, cur_pos):
		finished = true
		level_lost.emit()

func _rotate(cells: Array) -> Array:
	var out: Array = []
	for c in cells:
		out.append(Vector2i(-c.y, c.x))
	var mx := 0
	var my := 0
	for c in out:
		mx = mini(mx, c.x)
		my = mini(my, c.y)
	for i in out.size():
		out[i] -= Vector2i(mx, my)
	return out

func _collides(cells: Array, pos: Vector2i) -> bool:
	for c in cells:
		var p: Vector2i = pos + c
		if p.x < 0 or p.x >= COLS or p.y >= ROWS:
			return true
		if p.y >= 0 and grid[p.y][p.x] != "":
			return true
	return false

func _lock_piece() -> void:
	for i in cur_cells.size():
		var p: Vector2i = cur_pos + cur_cells[i]
		if p.y >= 0:
			grid[p.y][p.x] = cur_letters[i]
	_clear_lines()
	_spawn()

func _clear_lines() -> void:
	var n := 0
	var letters: Array = []
	var r := ROWS - 1
	while r >= 0:
		var full := true
		for c in COLS:
			if grid[r][c] == "":
				full = false
				break
		if full:
			for c in COLS:
				letters.append(grid[r][c])
			grid.remove_at(r)
			var row: Array = []
			for c in COLS:
				row.append("")
			grid.insert(0, row)
			n += 1
		else:
			r -= 1
	if n == 0:
		return
	lines += n
	level = 1 + lines / 10
	var pts := [0, 100, 300, 500, 800][mini(n, 4)] * level
	score += pts
	GameManager.add_score(pts)
	for l in letters:
		rack.append(l)
		while rack.size() > 16:
			rack.pop_front()
	_check_word()
	if score >= target and not finished:
		finished = true
		GameManager.add_score(300)
		level_won.emit()

func _check_word() -> void:
	var sorted := WORDS.duplicate()
	sorted.sort_custom(func(a, b): return a.length() > b.length())
	for w in sorted:
		var counts := {}
		for l in rack:
			counts[l] = counts.get(l, 0) + 1
		var ok := true
		for ch in w:
			if counts.get(ch, 0) <= 0:
				ok = false
				break
			counts[ch] -= 1
		if ok:
			for ch in w:
				rack.erase(ch)
			last_word = w
			word_flash = 2.5
			var bonus := w.length() * w.length() * 60
			score += bonus
			GameManager.add_score(bonus)
			return

func _interval() -> float:
	return maxf(0.07, 0.75 - (level - 1) * 0.055)

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		level_lost.emit()
		return
	if word_flash > 0.0:
		word_flash -= delta
	var soft := Input.is_action_pressed("ui_down")
	if Input.is_action_just_pressed("ui_left") and not _collides(cur_cells, cur_pos + Vector2i(-1, 0)):
		cur_pos += Vector2i(-1, 0)
		lock_acc = 0.0
	if Input.is_action_just_pressed("ui_right") and not _collides(cur_cells, cur_pos + Vector2i(1, 0)):
		cur_pos += Vector2i(1, 0)
		lock_acc = 0.0
	if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("ui_accept"):
		var rc := _rotate(cur_cells)
		for k in [0, 1, -1, 2, -2]:
			if not _collides(rc, cur_pos + Vector2i(k, 0)):
				cur_cells = rc
				cur_pos += Vector2i(k, 0)
				lock_acc = 0.0
				break
	if Input.is_action_just_pressed("ui_cancel"):
		var d := 0
		while not _collides(cur_cells, cur_pos + Vector2i(0, 1)):
			cur_pos += Vector2i(0, 1)
			d += 1
		score += d * 2
		GameManager.add_score(d * 2)
		_lock_piece()
		queue_redraw()
		return
	acc += delta * (18.0 if soft else 1.0)
	var step := _interval()
	while acc >= step:
		acc -= step
		if not _collides(cur_cells, cur_pos + Vector2i(0, 1)):
			cur_pos += Vector2i(0, 1)
			if soft:
				score += 1
			lock_acc = 0.0
		else:
			lock_acc += step
			if lock_acc >= 0.25:
				_lock_piece()
				queue_redraw()
				return
	queue_redraw()

func _ghost_pos() -> Vector2i:
	var p := cur_pos
	while not _collides(cur_cells, p + Vector2i(0, 1)):
		p += Vector2i(0, 1)
	return p

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a0a1a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color(palette.get("well", "101028")))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color(palette.get("wall", "00ffff")), false, 2.0)
	var font := UiTheme.font()
	for r in ROWS:
		for c in COLS:
			var l: String = grid[r][c]
			if l != "":
				var cell := Rect2(OX + c * CELL + 1, OY + r * CELL + 1, CELL - 2, CELL - 2)
				draw_rect(cell, Color(palette.get("block", "8888ff")))
				draw_string(font, Vector2(OX + c * CELL + 6, OY + r * CELL + 16), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
	var gp := _ghost_pos()
	if gp != cur_pos:
		for i in cur_cells.size():
			var p: Vector2i = gp + cur_cells[i]
			if p.y >= 0:
				draw_rect(Rect2(OX + p.x * CELL + 1, OY + p.y * CELL + 1, CELL - 2, CELL - 2), Color("ffffff").darkened(0.7), false, 1.0)
	for i in cur_cells.size():
		var p: Vector2i = cur_pos + cur_cells[i]
		if p.y >= 0:
			var cell := Rect2(OX + p.x * CELL + 1, OY + p.y * CELL + 1, CELL - 2, CELL - 2)
			draw_rect(cell, Color(palette.get("player", "ffee00")))
			draw_string(font, Vector2(OX + p.x * CELL + 6, OY + p.y * CELL + 16), cur_letters[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("111111"))
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(PANEL_X, 40), "WORDTRIS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(palette.get("player", "ffee00")))
	draw_string(font, Vector2(PANEL_X, 70), "Score %d / %d" % [score, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PANEL_X, 92), "Temps %.0f" % maxf(time_left, 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PANEL_X, 114), "Lignes %d  Niv %d" % [lines, level], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PANEL_X, 150), "RACK:", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	var rx := PANEL_X
	for l in rack:
		draw_rect(Rect2(rx, 162, 24, 26), Color(palette.get("block", "8888ff")))
		draw_string(font, Vector2(rx + 7, 181), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
		rx += 28
	if last_word != "":
		var wc: Color = Color("ffee00") if word_flash > 0.0 else txt
		draw_string(font, Vector2(PANEL_X, 230), "MOT: %s" % last_word, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, wc)
	draw_string(font, Vector2(PANEL_X, 500), "G/D bouger  Haut/Entree tourner" % [], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
	draw_string(font, Vector2(PANEL_X, 520), "Bas = descente  Echap = hard drop" % [], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
