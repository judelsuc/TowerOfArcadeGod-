extends StyleBase

const INFO := {
	"title": "Wordtris",
	"fr": "Flèches : bouger la lettre, bas : vite   Espace : lâcher",
	"en": "Arrows: move the letter, down: faster   Space: drop",
	"stick4": true,
	"goal_fr": "Forme des mots de 3 à 5 lettres, à l'horizontale ou vers le bas.",
	"goal_en": "Make words of 3 to 5 letters, across or downwards.",
}

const COLS := 7
const ROWS := 10
const CELL := 48.0
const OX := 312.0
const OY := 34.0
const FALL := 0.6
const COMMON := {"fr": "eeeaaiisstnrulodcmp", "en": "eeeaaiisttnrolhdcmp"}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var word_set := {}
var magic_list: PackedStringArray
var grid: Array = []
var cur := "a"
var queue: Array = []  # lettres à venir, les 3 premières sont affichées
var cur_x := 3
var cur_y := 0
var acc := 0.0
var repeat_t := 0.0
var magic := ""
var made := 0
var target := 6
var clearing := {}
var clear_t := 0.0
var last_words: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4747
	palette = data.params.get("palette", {})
	target = 6 + (int(data.params.get("wt_target", 2000)) - 1500) / 500
	for n in [3, 4, 5]:
		for w in WordList.words(SaveSystem.lang, n):
			word_set[w] = true
	magic_list = WordList.words(SaveSystem.lang, 4) + WordList.words(SaveSystem.lang, 5).slice(0, 200)
	for r in ROWS:
		var row: Array = []
		row.resize(COLS)
		row.fill("")
		grid.append(row)
	_new_magic()
	_spawn()

func _new_magic() -> void:
	magic = magic_list[rng.randi_range(0, magic_list.size() - 1)]
	queue.clear()
	_refill()

## Les lettres distribuées sont celles du mot magique, dans le désordre, avec 2 intruses.
func _refill() -> void:
	var bag: Array = magic.split("")
	var common: String = COMMON[SaveSystem.lang]
	for i in 2:
		bag.append(common[rng.randi_range(0, common.length() - 1)])
	while not bag.is_empty():
		queue.append(bag.pop_at(rng.randi_range(0, bag.size() - 1)))

func _spawn() -> void:
	while queue.size() < 4:
		_refill()
	cur = queue.pop_front()
	cur_x = COLS / 2
	cur_y = 0
	acc = 0.0
	if grid[0][cur_x] != "":
		_end(false)

func _physics_process(delta: float) -> void:
	queue_redraw()
	if finished:
		return
	if clear_t > 0.0:
		clear_t -= delta
		if clear_t <= 0.0:
			_apply_clear()
		return
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		repeat_t = 0.22
		_side(dir)
	elif dir != 0:
		repeat_t -= delta
		if repeat_t <= 0.0:
			repeat_t = 0.08
			_side(dir)
	if Input.is_action_just_pressed("ui_accept"):
		while _free(cur_x, cur_y + 1):
			cur_y += 1
		_land()
		return
	acc += delta
	if acc >= (0.05 if Input.is_action_pressed("ui_down") else FALL):
		acc = 0.0
		if _free(cur_x, cur_y + 1):
			cur_y += 1
		else:
			_land()

func _free(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y < ROWS and grid[y][x] == ""

func _side(dir: int) -> void:
	if _free(cur_x + dir, cur_y):
		cur_x += dir

func _land() -> void:
	grid[cur_y][cur_x] = cur
	_resolve()

func _resolve() -> void:
	var found := find_words(grid)
	if found.is_empty():
		if made >= target:
			_end(true)
		else:
			_spawn()
		return
	clear_t = 0.7
	last_words = []
	for e in found:
		last_words.append(e.word)
		for p in e.cells:
			clearing[p] = true
		if e.word == magic:  # comme dans l'original : le mot magique vide le puits
			made += 2
			GameManager.add_score(60)
			for r in ROWS:
				for c in COLS:
					if grid[r][c] != "":
						clearing[Vector2i(c, r)] = true
		else:
			made += 1
			GameManager.add_score(10 * e.word.length())

func _apply_clear() -> void:
	for p in clearing:
		grid[p.y][p.x] = ""
	clearing.clear()
	for c in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			var l: String = grid[r][c]
			if l != "":
				grid[r][c] = ""
				grid[write][c] = l
				write -= 1
	if last_words.has(magic) and made < target:
		_new_magic()
	_resolve()

## Mots lus de gauche à droite ou de haut en bas. Le plus long d'abord, sans chevauchement sur une même ligne.
func find_words(g: Array) -> Array:
	var found: Array = []
	for d in [Vector2i(1, 0), Vector2i(0, 1)]:
		var used := {}
		for n in [5, 4, 3]:
			for r in ROWS - (n - 1) * d.y:
				for c in COLS - (n - 1) * d.x:
					var w := ""
					var cells: Array = []
					for i in n:
						var p: Vector2i = Vector2i(c, r) + d * i
						if g[p.y][p.x] == "" or used.has(p):
							break
						w += g[p.y][p.x]
						cells.append(p)
					if cells.size() == n and word_set.has(w):
						found.append({"word": w, "cells": cells})
						for p in cells:
							used[p] = true
	return found

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _tile(p: Vector2, l: String, s: float, col: Color) -> void:
	draw_rect(Rect2(p + Vector2(2, 2), Vector2(s - 4, s - 4)), col)
	draw_rect(Rect2(p + Vector2(2, s - 7), Vector2(s - 4, 5)), col.darkened(0.3))
	var f := int(s * 0.5)
	draw_string(UiTheme.font(), p + Vector2((s - f) / 2 + 1, s * 0.5 + f * 0.5), l.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color("1a1a2a"))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	var font := UiTheme.font()
	draw_rect(Rect2(0, 0, 960, 540), Color(palette.get("background", "0a0a1a")))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color("0c0c18"))
	for c in range(1, COLS):
		draw_line(Vector2(OX + c * CELL, OY), Vector2(OX + c * CELL, OY + ROWS * CELL), Color(1, 1, 1, 0.07))
	draw_rect(Rect2(OX - 3, OY - 3, COLS * CELL + 6, ROWS * CELL + 6), Color("8899cc"), false, 3.0)
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != "":
				var hot: bool = clearing.has(Vector2i(c, r)) and int(clear_t * 10) % 2 == 0
				_tile(Vector2(OX + c * CELL, OY + r * CELL), grid[r][c], CELL, Color.WHITE if hot else (Color("66ff99") if clearing.has(Vector2i(c, r)) else Color("b9a4e8")))
	if clear_t <= 0.0 and not finished:
		var gy := cur_y
		while _free(cur_x, gy + 1):
			gy += 1
		draw_rect(Rect2(OX + cur_x * CELL + 3, OY + gy * CELL + 3, CELL - 6, CELL - 6), Color(1, 0.9, 0.3, 0.6), false, 2.0)
		_tile(Vector2(OX + cur_x * CELL, OY + cur_y * CELL), cur, CELL, Color("ffd83a"))
	draw_string(font, Vector2(40, 60), "MOTS" if fr else "WORDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	draw_string(font, Vector2(40, 98), "%d/%d" % [made, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	if clear_t > 0.0 or not last_words.is_empty():
		for i in last_words.size():
			draw_string(font, Vector2(40, 170 + i * 26), last_words[i].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("66ff99"))
	var nx := OX + COLS * CELL + 30
	draw_string(font, Vector2(nx, 60), "MOT MAGIQUE" if fr else "MAGIC WORD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	for i in magic.length():
		_tile(Vector2(nx + i * 44, 72), magic[i], 42, Color("ffb347"))
	draw_string(font, Vector2(nx, 142), "Vaut 2 mots et" if fr else "Counts as 2 and", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("aaaacc"))
	draw_string(font, Vector2(nx, 162), "vide le puits" if fr else "clears the well", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("aaaacc"))
	draw_string(font, Vector2(nx, 230), "SUIVANTES" if fr else "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	for i in 3:
		_tile(Vector2(nx + i * 48, 244), queue[i], 44, Color("ffd83a") if i == 0 else Color("a89550"))
