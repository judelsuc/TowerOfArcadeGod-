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
const VOWELS := "AEIOUY"

const WORDS := [
	"ARC", "GOD", "TOWER", "STAR", "MOON", "FIRE", "WATER", "LIGHT", "DARK", "PLAY",
	"GAME", "LEVEL", "SEED", "LUCK", "HERO", "KING", "LOVE", "TIME", "CODE", "MATH",
	"NOTE", "BOLT", "COLD", "GOLD", "ITEM", "MANA", "PORT", "RUNE", "SWORD", "ULTRA",
	"VOID", "WIND", "ZONE", "QUEST", "TEMPLE", "BLADE", "CROWN", "DREAM", "FLAME", "GHOST",
	"HEART", "MAGIC", "PIXEL", "POWER", "ROBOT", "STORM", "BRAVE", "CHAOS", "DANCE", "EMBER",
	"FROST", "GLORY", "HASTE", "IVORY", "JUICE", "KARMA", "LASER", "MYTH", "NOBLE", "ORBIT",
	"PRISM", "QUARK", "RAPID", "SOLAR", "TIGER", "UNITY", "VIVID", "WALTZ", "YIELD", "ZESTY",
	"CAT", "DOG", "SUN", "RUN", "FUN", "SKY", "SEA", "CAR", "BUS", "HAT",
	"BAT", "MAP", "PEN", "BOX", "FOX", "OWL", "APE", "ELM", "OAK", "PIE",
	"ARM", "LEG", "EYE", "EAR", "TOE", "HIP", "LIP", "GUM", "TEA", "JAM",
	"HONEY", "APPLE", "GRAPE", "LEMON", "BREAD", "CHEESE", "BUTTER", "SUGAR", "PEPPER", "ONION",
	"STONE", "CLOUD", "RIVER", "OCEAN", "BEACH", "HILL", "MUSIC", "PIANO", "DISCO", "PARTY",
	"HOUSE", "CHAIR", "TABLE", "DOOR", "WATCH", "PHONE", "MONEY", "HAPPY", "SMILE", "ANGEL",
]

var word_set := {}
var grid: Array = []
var cur_letter := "A"
var cur_x := 0
var cur_y := 0
var acc := 0.0
var score := 0
var target := 2000
var time_left := 180.0
var cascades := 0
var last_words: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4747
	palette = data.params.get("palette", {})
	target = int(data.params.get("wt_target", 2000))
	time_left = data.params.get("wt_time", 180.0)
	word_set.clear()
	for w in WORDS:
		word_set[w] = true
		word_set[w.reverse()] = true
	grid.clear()
	for r in ROWS:
		var row: Array = []
		for c in COLS:
			row.append("")
		grid.append(row)
	score = 0
	cascades = 0
	last_words.clear()
	acc = 0.0
	finished = false
	_spawn()

func _spawn() -> void:
	if rng.randf() < 0.45:
		cur_letter = VOWELS[rng.randi_range(0, VOWELS.length() - 1)]
	else:
		cur_letter = char(rng.randi_range(65, 90))
	cur_x = COLS / 2
	cur_y = 0
	if grid[0][cur_x] != "":
		finished = true
		level_lost.emit()

func _land() -> void:
	grid[cur_y][cur_x] = cur_letter
	_resolve()
	if not finished:
		_spawn()

func _resolve() -> void:
	var depth := 0
	while true:
		var found := _find_words()
		if found.is_empty():
			break
		depth += 1
		cascades = maxi(cascades, depth)
		var cells := {}
		var base := 0
		for entry in found:
			var w: String = entry.word
			base += w.length() * w.length() * 50
			for cell in entry.cells:
				cells[cell] = true
		var pts := base * depth
		score += pts
		GameManager.add_score(pts)
		last_words.clear()
		for entry in found:
			last_words.append(entry.word)
		for cell in cells.keys():
			grid[cell.y][cell.x] = ""
		_apply_gravity()
	if score >= target and not finished:
		finished = true
		GameManager.add_score(300)
		level_won.emit()

func _apply_gravity() -> void:
	for c in COLS:
		var stack: Array = []
		for r in range(ROWS - 1, -1, -1):
			if grid[r][c] != "":
				stack.append(grid[r][c])
		for r in ROWS:
			grid[r][c] = ""
		var i := 0
		for r in range(ROWS - 1, ROWS - 1 - stack.size(), -1):
			grid[r][c] = stack[i]
			i += 1

const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]

func _find_words() -> Array:
	var found: Array = []
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == "":
				continue
			for d in DIRS:
				var pr := r - d.y
				var pc := c - d.x
				if pr >= 0 and pr < ROWS and pc >= 0 and pc < COLS and grid[pr][pc] != "":
					continue
				var run := ""
				var cells: Array = []
				var rr := r
				var cc := c
				while rr >= 0 and rr < ROWS and cc >= 0 and cc < COLS and grid[rr][cc] != "":
					run += grid[rr][cc]
					cells.append(Vector2i(cc, rr))
					rr += d.y
					cc += d.x
				_check_run(run, cells, found)
	return found

func _check_run(run: String, cells: Array, found: Array) -> void:
	var n := run.length()
	if n < 3:
		return
	for start in n - 2:
		for l in range(3, n - start + 1):
			var sub := run.substr(start, l)
			if word_set.has(sub):
				var dup := false
				for e in found:
					if e.word == sub:
						dup = true
						break
				if not dup:
					found.append({"word": sub, "cells": cells.slice(start, start + l)})

func _interval() -> float:
	return 0.55

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		level_lost.emit()
		return
	var soft := Input.is_action_pressed("ui_down")
	if Input.is_action_just_pressed("ui_left") and cur_x > 0 and grid[cur_y][cur_x - 1] == "" and (cur_y == ROWS - 1 or grid[cur_y + 1][cur_x - 1] != "" or _can_move_down()):
		cur_x -= 1
	if Input.is_action_just_pressed("ui_right") and cur_x < COLS - 1 and grid[cur_y][cur_x + 1] == "" and (cur_y == ROWS - 1 or grid[cur_y + 1][cur_x + 1] != "" or _can_move_down()):
		cur_x += 1
	if Input.is_action_just_pressed("ui_cancel"):
		while _can_move_down():
			cur_y += 1
		_land()
		queue_redraw()
		return
	acc += delta * (16.0 if soft else 1.0)
	while acc >= _interval():
		acc -= _interval()
		if _can_move_down():
			cur_y += 1
		else:
			_land()
			queue_redraw()
			return
	queue_redraw()

func _can_move_down() -> bool:
	return cur_y + 1 >= ROWS or grid[cur_y + 1][cur_x] == ""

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
				draw_rect(Rect2(OX + c * CELL + 1, OY + r * CELL + 1, CELL - 2, CELL - 2), Color(palette.get("block", "8888ff")))
				draw_string(font, Vector2(OX + c * CELL + 6, OY + r * CELL + 16), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
	if not finished:
		draw_rect(Rect2(OX + cur_x * CELL + 1, OY + cur_y * CELL + 1, CELL - 2, CELL - 2), Color(palette.get("player", "ffee00")))
		draw_string(font, Vector2(OX + cur_x * CELL + 6, OY + cur_y * CELL + 16), cur_letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("111111"))
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(PANEL_X, 40), "WORDTRIS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(palette.get("player", "ffee00")))
	draw_string(font, Vector2(PANEL_X, 70), "Score %d / %d" % [score, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PANEL_X, 92), "Temps %.0f" % maxf(time_left, 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PANEL_X, 114), "Cascades max %d" % cascades, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	var wy := 150
	for w in last_words.slice(maxi(0, last_words.size() - 4)):
		draw_string(font, Vector2(PANEL_X, wy), "MOT: %s" % w, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffee00"))
		wy += 22
	draw_string(font, Vector2(PANEL_X, 500), "G/D = colonne  Bas = vite" % [], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
	draw_string(font, Vector2(PANEL_X, 520), "Echap = lacher  Mots >= 3 lettres, 4 directions" % [], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
