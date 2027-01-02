extends StyleBase

const INFO := {
	"title": "Lettres Tombantes",
	"title_en": "Falling Letters",
	"fr": "Flèches : bouger, bas : vite, haut : réserve   Espace : lâcher",
	"en": "Arrows: move, down: faster, up: hold   Space: drop",
	"stick4": true,
	"goal_fr": "Forme des mots de 3 à 5 lettres, à l'horizontale ou vers le bas.",
	"goal_en": "Make words of 3 to 5 letters, across or downwards.",
}

const RULES := {
	"goal": [["words", "", ""], ["magic", "seuls les mots magiques comptent", "only magic words count"], ["crates", "casse les caisses", "break the crates"]],
	"helper": [["none", "", ""], ["hold", "une lettre en réserve", "hold one letter"], ["wild", "des lettres joker", "wild letters"]],
	"well": [["still", "", ""], ["loop", "les bords se touchent", "the sides are joined"], ["belt", "la pile glisse", "the pile slides"]],
	"read": [["plain", "", ""], ["back", "à l'envers aussi", "backward too"], ["diag", "en diagonale aussi", "diagonals too"]],
	"pace": [["calm", "", ""], ["rush", "de plus en plus vite", "faster and faster"], ["masked", "la pile se cache", "the pile hides"]],
}
const CRATE := "#"
const WILD := "*"
const WILD_EVERY := 9
const BELT_EVERY := 5        # lettres posées entre deux glissements
const MASK_T := 5.0          # secondes avant qu'une lettre posée se retourne
const COLS := 7
const ROWS := 10
const CELL := 48.0
const OX := 312.0
const OY := 34.0
const FALL := 0.6
const ART := "res://assets/sprites/wordtris/"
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
var fx := Fx.new()
var clock := 0.0
var rules: Dictionary = {}
var dirs: Array = []         # sens de lecture
var born: Array = []         # heure de pose de chaque case, pour la règle « la pile se cache »
var kept := ""               # lettre en réserve
var landed := 0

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
		born.append(row.map(func(_v: Variant) -> float: return 0.0))
	rules = data.params.rules
	dirs = [Vector2i(1, 0), Vector2i(0, 1)]
	if rules.read == "diag":
		dirs += [Vector2i(1, 1), Vector2i(1, -1)]
	if rules.goal == "magic":
		target = 3 if target < 8 else 4
	elif rules.goal == "crates":
		grid[ROWS - 1].fill(CRATE)
		for i in 3:
			grid[ROWS - 2][rng.randi_range(0, COLS - 1)] = CRATE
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
	landed += 1
	cur = queue.pop_front() if rules.helper != "wild" or landed % WILD_EVERY != 0 else WILD
	cur_x = COLS / 2
	cur_y = 0
	acc = 0.0
	if grid[0][cur_x] != "":
		_end(false)

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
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
		Sfx.play("tick")
		_side(dir)
	elif dir != 0:
		repeat_t -= delta
		if repeat_t <= 0.0:
			repeat_t = 0.08
			_side(dir)
	if rules.helper == "hold" and Input.is_action_just_pressed("ui_up"):
		_swap_kept()
	if Input.is_action_just_pressed("ui_accept"):
		while _free(cur_x, cur_y + 1):
			cur_y += 1
		_land()
		return
	acc += delta
	if acc >= (0.05 if Input.is_action_pressed("ui_down") else maxf(0.2, FALL * pow(0.88, made)) if rules.pace == "rush" else FALL):
		acc = 0.0
		if _free(cur_x, cur_y + 1):
			cur_y += 1
		else:
			_land()

func _free(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y < ROWS and grid[y][x] == ""

func _joined() -> bool:
	return rules.well != "still"

func _side(dir: int) -> void:
	var x := posmod(cur_x + dir, COLS) if _joined() else cur_x + dir
	if _free(x, cur_y):
		cur_x = x

func _swap_kept() -> void:
	Sfx.play("switch")
	var old := kept
	kept = cur
	if old != "":
		cur = old
	else:
		while queue.size() < 4:
			_refill()
		cur = queue.pop_front()

## Toute la pile avance d'une colonne ; ce qui sort à droite revient à gauche.
func _slide() -> void:
	Sfx.play("bump")
	for r in ROWS:
		grid[r].push_front(grid[r].pop_back())
		born[r].push_front(born[r].pop_back())

func _land() -> void:
	grid[cur_y][cur_x] = cur
	born[cur_y][cur_x] = clock
	if rules.well == "belt" and landed % BELT_EVERY == 0:
		_slide()
	Sfx.play("card_place")
	fx.puff(_at(cur_x, cur_y) + Vector2(CELL / 2, CELL), Color(1, 0.95, 0.8, 0.6))
	_resolve()

func _resolve() -> void:
	var found := find_words(grid)
	if found.is_empty():
		if _won():
			_end(true)
		else:
			_spawn()
		return
	Sfx.play("gem")
	clear_t = 0.7
	last_words = []
	for e in found:
		last_words.append(e.word)
		var mid: Vector2i = e.cells[e.cells.size() / 2]
		fx.popup(_at(mid.x, mid.y), e.word.to_upper(), Color("8affa0") if e.word != magic else Color("ffd23f"), 26)
		for p in e.cells:
			clearing[p] = true
		if e.word == magic:  # comme dans l'original : le mot magique vide le puits
			made += 1 if rules.goal == "magic" else 2
			GameManager.add_score(60)
			for r in ROWS:
				for c in COLS:
					if not grid[r][c] in ["", CRATE]:
						clearing[Vector2i(c, r)] = true
		else:
			made += int(rules.goal != "magic")
			GameManager.add_score(10 * e.word.length())
		for p: Vector2i in e.cells:  # le mot casse les caisses voisines
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var q: Vector2i = p + d
				if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS and grid[q.y][q.x] == CRATE:
					clearing[q] = true

func crates() -> int:
	return grid.reduce(func(sum: int, row: Array) -> int: return sum + row.count(CRATE), 0)

func _won() -> bool:
	return crates() == 0 if rules.goal == "crates" else made >= target

func _apply_clear() -> void:
	for p in clearing:
		fx.burst(_at(p.x, p.y) + Vector2(CELL, CELL) / 2, Color("e8b070"), 8, 240, 6)
		grid[p.y][p.x] = ""
	clearing.clear()
	for c in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			var l: String = grid[r][c]
			if l != "":
				var since: float = born[r][c]
				grid[r][c] = ""
				grid[write][c] = l
				born[write][c] = since
				write -= 1
	if last_words.has(magic) and not _won():
		_new_magic()
	_resolve()

## Mots lus dans tous les sens permis. Le plus long d'abord, sans chevauchement sur une même ligne.
func find_words(g: Array) -> Array:
	var found: Array = []
	for d: Vector2i in dirs:
		var used := {}
		for n in [5, 4, 3]:
			for r in ROWS:
				if r + (n - 1) * d.y >= ROWS or r + (n - 1) * d.y < 0:
					continue
				for c in COLS if d.x == 0 or _joined() else COLS - n + 1:
					var w := ""
					var cells: Array = []
					for i in n:
						var p := Vector2i((c + d.x * i) % COLS, r + d.y * i)
						if g[p.y][p.x] in ["", CRATE] or used.has(p):
							break
						w += g[p.y][p.x]
						cells.append(p)
					if cells.size() < n:
						continue
					w = _word_in(w)
					if w != "":
						found.append({"word": w, "cells": cells})
						for p in cells:
							used[p] = true
	return found

## Mot formé par ces lettres, ou "" ; un joker au plus remplace n'importe quelle lettre.
func _word_in(w: String) -> String:
	for s: String in [w, w.reverse()] if rules.read == "back" else [w]:
		if word_set.has(s):
			return s
		if s.count(WILD) == 1:
			if s.length() == magic.length() and range(s.length()).all(func(i: int) -> bool: return s[i] in [WILD, magic[i]]):
				return magic
			for i in 26:
				var t := s.replace(WILD, char(97 + i))
				if word_set.has(t):
					return t
	return ""

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _at(x: int, y: int) -> Vector2:
	return Vector2(OX + x * CELL, OY + y * CELL)

## Jeton de bois gravé.
func _tile(p: Vector2, l: String, s: float, col: Color) -> void:
	if l == CRATE:
		Art.panel(self, Rect2(p + Vector2(1, 1), Vector2(s - 2, s - 3)), Color("8a929e"), Color("3a4250"), 4, 3, 2)
		for k in [-1, 1]:
			draw_line(p + Vector2(7, s / 2 - k * (s / 2 - 8)), p + Vector2(s - 7, s / 2 + k * (s / 2 - 8)), Color("525c6c"), 6.0)
		return
	if l == WILD:
		col = Color.from_hsv(fposmod(clock * 0.4, 1.0), 0.45, 1.0)
	Art.panel(self, Rect2(p + Vector2(1, 2), Vector2(s - 2, s - 3)), col.darkened(0.5), col.darkened(0.65), 8, 1, 3)
	Art.panel(self, Rect2(p + Vector2(1, 1), Vector2(s - 2, s - 7)), col, col.lightened(0.4), 8, 2, 0)
	for k in 3:
		var y := s * (0.22 + 0.22 * k)
		draw_line(p + Vector2(6, y), p + Vector2(s - 8, y + (k - 1) * 3), Color(0.35, 0.18, 0.05, 0.13), 2.0)
	if l == " ":  # lettre retournée
		draw_circle(p + Vector2(s, s - 4) / 2, s * 0.16, Color(0.35, 0.18, 0.05, 0.35))
		return
	var f := int(s * 0.5)
	var at := p + Vector2(s / 2 + 1, s * 0.46 + f * 0.5)
	draw_string(UiTheme.font(), at + Vector2(-f / 2.0 + 1, 2), l.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color(1, 1, 1, 0.55))
	draw_string(UiTheme.font(), at + Vector2(-f / 2.0, 0), l.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, f, Color("4a2408"))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 260)
	for i in 14:  # feuilles d'automne
		var leaf := Vector2(fposmod(i * 137.0 + clock * 18, 1000) - 20, fposmod(i * 71.0 + clock * (22 + i % 4 * 6), 580) - 20)
		draw_set_transform(leaf, clock + i, Vector2(1, 0.55))
		draw_circle(Vector2.ZERO, 7, [Color("e8743a"), Color("f2b03a"), Color("c94f3a")][i % 3])
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(OX - 14, OY - 14, COLS * CELL + 28, ROWS * CELL + 24), Color("6b3d1c"), Color("f0c078"), 14, 4, 14)
	for y in 4:
		for x in 3:
			var size := Vector2(minf(128, COLS * CELL - x * 128), minf(128, ROWS * CELL - y * 128))
			draw_texture_rect_region(Sprites.tex(ART + "wood.png"), Rect2(Vector2(OX + x * 128, OY + y * 128), size), Rect2(Vector2.ZERO, size), Color(0.42, 0.32, 0.36))
	for c in COLS:
		if c % 2 == 0:
			draw_rect(Rect2(OX + c * CELL, OY, CELL, ROWS * CELL), Color(1, 1, 1, 0.05))
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != "":
				var hot: bool = clearing.has(Vector2i(c, r))
				if hot:
					Art.glow(self, _at(c, r) + Vector2(CELL, CELL) / 2, 40, Color("ffe68a"))
				var face: String = grid[r][c]
				if rules.pace == "masked" and face != CRATE and not hot and not finished and clock - born[r][c] > MASK_T:
					face = " "
				_tile(_at(c, r), face, CELL, Color("a8f08a") if hot and int(clear_t * 10) % 2 == 0 else (Color("ffe27a") if hot else Color("e6b273")))
	if clear_t <= 0.0 and not finished:
		var gy := cur_y
		while _free(cur_x, gy + 1):
			gy += 1
		Art.panel(self, Rect2(_at(cur_x, gy) + Vector2(3, 3), Vector2(CELL - 6, CELL - 6)), Color(1, 0.9, 0.4, 0.15), Color(1, 0.9, 0.4, 0.9), 8, 3, 0)
		_tile(_at(cur_x, cur_y), cur, CELL, Color("ffd45a"))
	Art.panel(self, Rect2(30, 34, 240, 130), Color("4a2612e8"), Color("f0c078"), 14, 3)
	if rules.goal == "crates":
		Art.stat(self, Vector2(50, 68), "CAISSES" if fr else "CRATES", str(crates()))
		_tile(Vector2(200, 86), CRATE, 44, Color.WHITE)
	else:
		var label := "MOTS" if fr else "WORDS"
		if rules.goal == "magic":
			label = "MAGIQUES" if fr else "MAGIC"
		Art.stat(self, Vector2(50, 68), label, "%d/%d" % [made, target])
		UiTheme.bar(self, Rect2(50, 128, 200, 14), clampf(float(made) / target, 0, 1), Color("ffb347"))
	if not last_words.is_empty():
		Art.panel(self, Rect2(30, 184, 240, 34 + last_words.size() * 30), Color("4a2612e8"), Color("f0c078"), 14, 3)
		for i in last_words.size():
			UiTheme.text(self, Vector2(150, 218 + i * 30), last_words[i].to_upper(), 20, Color("8affa0"), 0)
	var nx := OX + COLS * CELL + 34
	Art.panel(self, Rect2(nx - 14, 34, 248, 154), Color("4a2612e8"), Color("ffd23f"), 14, 3)
	UiTheme.text(self, Vector2(nx, 64), "MOT MAGIQUE" if fr else "MAGIC WORD", 16, Color("ffd23f"))
	for i in magic.length():
		_tile(Vector2(nx + i * 44, 76 + sin(clock * 3 + i * 0.7) * 2), magic[i], 43, Color("ffb347"))
	if rules.goal == "words":
		UiTheme.text(self, Vector2(nx, 148), "Vaut 2 mots et" if fr else "Counts as 2 and", 12, Color("f5dcc0"))
	UiTheme.text(self, Vector2(nx, 168), "vide le puits" if fr else "clears the well", 12, Color("f5dcc0"))
	Art.panel(self, Rect2(nx - 14, 208, 248, 112), Color("4a2612e8"), Color("f0c078"), 14, 3)
	UiTheme.text(self, Vector2(nx, 238), "SUIVANTES" if fr else "NEXT", 14, Color("f5dcc0"))
	for i in 3:
		_tile(Vector2(nx + i * 52, 252), queue[i], 48 if i == 0 else 42, Color("ffd45a") if i == 0 else Color("c89a68"))
	if rules.helper == "hold":
		Art.panel(self, Rect2(nx - 14, 340, 248, 72), Color("4a2612e8"), Color("9fd0ff"), 14, 3)
		UiTheme.text(self, Vector2(nx, 382), "RÉSERVE" if fr else "HOLD", 14, Color("f5dcc0"))
		if kept != "":
			_tile(Vector2(nx + 150, 352), kept, 48, Color("9fd0ff"))
		else:
			Art.panel(self, Rect2(nx + 152, 354, 44, 44), Color(1, 1, 1, 0.08), Color("9fd0ff"), 8, 2, 0)
	if rules.well == "belt":
		Art.panel(self, Rect2(nx - 14, 432, 248, 54), Color("4a2612e8"), Color("f0c078"), 14, 3)
		var left := BELT_EVERY - landed % BELT_EVERY if landed % BELT_EVERY != 0 else 0
		UiTheme.text(self, Vector2(nx, 466), ("GLISSE DANS %d" if fr else "SLIDES IN %d") % (left + 1), 12, Color("ffe27a") if left == 0 else Color("f5dcc0"))
		for k in 3:
			var p := Vector2(nx + 176 + k * 16 + fposmod(clock * 16, 16.0), 460)
			draw_polyline(PackedVector2Array([p + Vector2(-5, -8), p + Vector2(4, 0), p + Vector2(-5, 8)]), Color("ffe27a"), 4.0)
	if _joined():
		for x in [OX - 7, OX + COLS * CELL + 7]:
			for k in 8:
				Art.glow(self, Vector2(x, OY + fposmod(k * 60.0 + clock * 30, ROWS * CELL)), 16, Color(0.4, 1, 1, 0.9))
	fx.draw(self)
