extends StyleBase

const INFO := {
	"title": "Le Mot de Cinq",
	"title_en": "Five Letter Word",
	"fr": "Clic sur les lettres, ou clavier : lettres, Entrée, Retour",
	"en": "Click the letters, or type: letters, Enter, Backspace",
	"goal_fr": "Trouve le mot caché. Chaque essai donne des indices.",
	"goal_en": "Find the hidden word. Every try gives you clues.",
}
const RULES := {
	"size": [["five", "", ""], ["four", "4 lettres", "4 letters"]],
	"board": [["one", "", ""], ["duo", "deux mots à la fois", "two words at once"], ["relay", "deux mots à la suite", "two words in a row"]],
	"clue": [["color", "", ""], ["arrows", "flèches vers A ou Z", "arrows to A or Z"], ["count", "indices en nombres", "clues as numbers"], ["liar", "un indice ment par ligne", "one false clue per row"]],
	"limit": [["tries", "", ""], ["clock", "contre la montre", "against the clock"], ["strict", "respecte les indices", "obey the clues"]],
	"gift": [["none", "", ""], ["letter", "une lettre offerte", "one letter given"], ["pool", "clavier réduit", "small keyboard"]],
}
const RULES_OUT := [
	{"board": "duo", "clue": "count"}, {"board": "duo", "clue": "liar"},
	{"clue": "liar", "limit": "strict"},                    # on ne sait pas quel indice croire
	{"clue": "count", "size": "five", "gift": "none"},
]
## Essais permis selon les indices ; en plus avec deux mots.
const TRIES := {"color": 6, "arrows": 5, "count": 9, "liar": 8}
const MORE := {"one": 0, "duo": 3, "relay": 4}
const SHOWN := 8             # lignes visibles au plus
const GRID_H := 324.0
const GY := 12.0
const KW := 62.0
const KH := 54.0
const KY := 368.0
const LAYOUT := {"fr": ["azertyuiop", "qsdfghjklm", "<wxcvbn>"], "en": ["qwertyuiop", "asdfghjkl", "<zxcvbnm>"]}
const COLORS := [Color("8a8f9c"), Color("f0b429"), Color("4cae4f")]
const ART := "res://assets/sprites/wordle/"
const FLIP := 0.18

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var rules: Dictionary = {}
var cols := 5
var answers: Array = []      # mots cherchés en ce moment : un, ou deux côte à côte
var later: Array = []        # mots suivants du relais
var solved: Array = []
var guesses: Array = []      # {word, marks: une liste par mot cherché}
var used := 0                # essais joués
var tries := 6
var time_left := 0.0
var gift := -1               # place de la lettre offerte
var pool := ""               # lettres permises, vide : toutes
var cell := 54.0
var cur := ""
var keys: Array = []         # par mot : lettre -> meilleur indice obtenu
var buttons: Array = []      # {rect, key}
var reveal_t := 0.0
var msg := ""
var msg_t := 0.0
var fx := Fx.new()
var clock := 0.0
var pressed_key := ""
var pressed_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7373
	palette = data.params.get("palette", {})
	rules = data.params.rules
	cols = 4 if rules.size == "four" else 5
	var list := WordList.words(SaveSystem.lang, cols)
	while later.size() < (1 if rules.board == "one" else 2):
		var w := list[rng.randi_range(0, list.size() - 1)]
		if not later.has(w):
			later.append(w)
	tries = TRIES[rules.clue] + MORE[rules.board]
	time_left = (150.0 if rules.clue in ["color", "arrows"] else 210.0) + (80.0 if rules.board != "one" else 0.0)
	if rules.gift == "pool":
		pool = "".join(later)
		while _distinct(pool) < (10 if rules.board == "one" else 13):
			pool += char(97 + rng.randi_range(0, 25))
	_next_words()
	var layout: Array = LAYOUT[SaveSystem.lang]
	for r in 3:
		var line: String = layout[r]
		var w := 0.0
		for k in line:
			w += KW * (1.6 if k in "<>" else 1.0)
		var x := 480.0 - w / 2
		for k in line:
			var kw := KW * (1.6 if k in "<>" else 1.0)
			buttons.append({"rect": Rect2(x, KY + r * KH, kw, KH), "key": k})
			x += kw

func _distinct(s: String) -> int:
	var seen := {}
	for c in s:
		seen[c] = true
	return seen.size()

func _next_words() -> void:
	answers = later.duplicate() if rules.board == "duo" else [later[0]]
	later = later.slice(answers.size())
	solved = answers.map(func(_w: String) -> bool: return false)
	keys = answers.map(func(_w: String) -> Dictionary: return {})
	guesses.clear()
	gift = rng.randi_range(0, cols - 1) if rules.gift == "letter" else -1
	cell = GRID_H / maxi(6, _rows())

func _rows() -> int:
	return SHOWN if rules.limit == "clock" else mini(SHOWN, tries - used + guesses.size())

## Coin haut gauche de la grille d'un mot.
func _grid_x(b: int) -> float:
	var w := cols * cell
	var total := answers.size() * w + (answers.size() - 1) * 26.0 + (64.0 if rules.clue == "count" else 0.0)
	return 480.0 - total / 2 + b * (w + 26.0)

func _unhandled_input(event: InputEvent) -> void:
	if finished or reveal_t > 0.0:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for b in buttons:
			if b.rect.has_point(event.position):
				_press(b.key)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_BACKSPACE:
			_press("<")
		elif event.echo:
			return
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_press(">")
		else:
			var c := char(event.unicode).to_lower() if event.unicode > 32 else ""
			c = {"é": "e", "è": "e", "ê": "e", "à": "a", "ç": "c", "ù": "u"}.get(c, c)
			if c.length() == 1 and c >= "a" and c <= "z":
				_press(c)

func _refuse(fr: String, en: String) -> void:
	Sfx.play("error")
	msg = fr if SaveSystem.lang == "fr" else en
	msg_t = 1.8

func _press(k: String) -> void:
	pressed_key = k
	pressed_t = 0.12
	if k == "<":
		cur = cur.left(-1)
	elif k == ">":
		if cur.length() < cols:
			_refuse("%d lettres !" % cols, "%d letters!" % cols)
		elif rules.limit == "strict" and not range(answers.size()).any(func(b: int) -> bool: return not solved[b] and fits(cur, b)):
			_refuse("Indice oublié !", "Clue ignored!")
		else:
			_submit()
		return
	elif pool != "" and not k in pool:
		_refuse("Lettre absente !", "Not available!")
		return
	elif cur.length() < cols:
		cur += k
	Sfx.play("tap")

## 2 : bien placée, 1 : présente ailleurs, 0 : absente. Une lettre double n'est comptée qu'une fois.
static func marks_of(guess: String, word: String) -> Array:
	var marks: Array = []
	var left := word.split("")
	for i in word.length():
		marks.append(2 if guess[i] == word[i] else 0)
		if guess[i] == word[i]:
			left[i] = ""
	for i in word.length():
		if marks[i] == 0 and left.has(guess[i]):
			marks[i] = 1
			left[left.find(guess[i])] = ""
	return marks

## Indices sans mensonge, selon la règle du jeu :
## flèches : 2 bien placée, 0 la bonne lettre est plus près du A, 1 plus près du Z ; nombres : [bien placées, ailleurs].
func clue(guess: String, word: String) -> Array:
	if rules.clue == "arrows":
		return range(cols).map(func(i: int) -> int: return 2 if guess[i] == word[i] else 0 if word[i] < guess[i] else 1)
	var marks := marks_of(guess, word)
	return [marks.count(2), marks.count(1)] if rules.clue == "count" else marks

## Ce mot peut-il encore être la réponse numéro b, d'après les indices affichés ?
func fits(word: String, b: int) -> bool:
	if gift >= 0 and word[gift] != answers[b][gift]:
		return false
	for e: Dictionary in guesses:
		if e.marks[b].is_empty():
			continue
		var true_clue := clue(e.word, word)
		var wrong := range(true_clue.size()).filter(func(i: int) -> bool: return true_clue[i] != e.marks[b][i]).size()
		if wrong != (1 if rules.clue == "liar" else 0):
			return false
	return true

func _submit() -> void:
	Sfx.play("card")
	var marks: Array = []
	for b in answers.size():
		var m: Array = [] if solved[b] else clue(cur, answers[b])
		if rules.clue == "liar" and cur != answers[b]:
			var i := rng.randi_range(0, cols - 1)
			m[i] = (m[i] + rng.randi_range(1, 2)) % 3
		marks.append(m)
	guesses.append({"word": cur, "marks": marks})
	used += 1
	cur = ""
	reveal_t = cols * FLIP

func _process(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	pressed_t = maxf(0.0, pressed_t - delta)
	clock += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	if rules.limit == "clock":
		time_left -= delta
		if time_left <= 0.0:
			_end(false)
			return
	if reveal_t <= 0.0:
		return
	reveal_t -= delta
	if reveal_t <= 0.0:
		_judge(guesses.back())

func _judge(e: Dictionary) -> void:
	var y := GY + (mini(guesses.size(), _rows()) - 0.5) * cell
	for b in answers.size():
		if solved[b]:
			continue
		if rules.clue == "color":
			for i in cols:
				keys[b][e.word[i]] = maxi(keys[b].get(e.word[i], 0), e.marks[b][i])
		elif rules.clue == "count" and e.marks[b] == [0, 0]:
			for c: String in e.word:
				keys[b][c] = 0
		solved[b] = e.word == answers[b]
		for i in cols:
			if solved[b] or (rules.clue in ["color", "arrows"] and e.marks[b][i] == 2):
				fx.burst(Vector2(_grid_x(b) + (i + 0.5) * cell, y), Color("7be07e"), 24 if solved[b] else 8, 260, 5)
		if solved[b]:
			Sfx.play("gem")
	if solved.all(func(v: bool) -> bool: return v):
		GameManager.add_score(60)
		if later.is_empty():
			_end(true)
		else:
			fx.popup(Vector2(480, 180), "MOT SUIVANT" if SaveSystem.lang == "fr" else "NEXT WORD", Color("ffe66b"), 26)
			_next_words()
	elif rules.limit != "clock" and used >= tries:
		_end(false)

func _end(won: bool) -> void:
	finished = true
	if won:
		GameManager.add_score(60 + (maxi(0, tries - used) * 40 if rules.limit != "clock" else int(time_left)))
		level_won.emit()
	else:
		level_lost.emit()

func _centered(r: Rect2, s: String, size: int, col: Color) -> void:
	draw_string(UiTheme.font(), Vector2(r.position.x + (r.size.x - size * s.length()) / 2 + 1, r.get_center().y + size * 0.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	# Bureau en bois, livres et crayons autour de la feuille
	for y in 3:
		for x in 4:
			Sprites.draw(self, ART + "wood.png", Rect2(x * 256, y * 256, 256, 256))
	Art.vignette(self, 0.5)
	for q in [["book1", 75, 285, -0.2, 1.05], ["pencil", 238, 262, 0.5, 1.5], ["book2", 905, 262, 0.25, 1.0], ["pen", 712, 262, -0.5, 1.4], ["book3", 830, 250, 0.1, 0.9]]:
		Sprites.draw_rotated(self, ART + q[0] + ".png", Vector2(q[1] + 5, q[2] + 7), q[3], q[4], Color(0, 0, 0, 0.25))
		Sprites.draw_rotated(self, ART + q[0] + ".png", Vector2(q[1], q[2]), q[3], q[4])
	# Feuille à carreaux
	var x0 := _grid_x(0)
	var sheet := Rect2(x0 - 34, 2, (480.0 - x0) * 2 + 60, GRID_H + 24)
	Art.panel(self, sheet, Color("fffdf2"), Color("d9cfb0"), 4, 1, 10)
	for i in 21:
		draw_line(Vector2(sheet.position.x + 2, 14 + i * 16), Vector2(sheet.end.x - 2, 14 + i * 16), Color("b9d3ee80"), 1.0)
	draw_line(Vector2(x0 - 12, 4), Vector2(x0 - 12, sheet.end.y - 2), Color("f09a9a"), 2.0)
	for i in 5:
		draw_circle(Vector2(x0 - 23, 36 + i * 68), 5, Color("9a6a3a"))
	for b in answers.size():
		_draw_grid(b)
	for b in buttons:
		var k: String = b.key
		var rect: Rect2 = b.rect.grow(-2)
		if pressed_t > 0.0 and k == pressed_key:
			rect.position.y += 3
		var known: int = keys.map(func(d: Dictionary) -> int: return d.get(k, -1)).max()
		if keys.size() == 2 and not k in "<>":  # une lettre n'est à jeter que si elle manque aux deux mots
			var open: Array = range(2).filter(func(q: int) -> bool: return not solved[q]).map(func(q: int) -> int: return keys[q].get(k, -1))
			known = -1 if open.has(-1) and not open.has(1) and not open.has(2) else open.max() if not open.is_empty() else -1
		if pool != "" and not k in pool and not k in "<>":
			continue
		if rules.clue == "arrows" and not k in "<>" and not _possible(k):
			known = 0
		var col: Color = Color("f4f1e6") if known < 0 else COLORS[known]
		if k == ">":
			col = Color("3f8fe0")
		elif k == "<":
			col = Color("e0705a")
		if known == 0:
			col = Color("6f6a66")
		Art.block(self, rect, col, 9, 6)
		var ink2: Color = Color("2c3550") if known < 0 else Color(1, 1, 1, 0.45 if known == 0 else 1.0)
		if k == ">":
			_centered(rect, "OK", 20, Color.WHITE)
		elif k == "<":
			var m: Vector2 = rect.get_center() + Vector2(0, -2)
			draw_colored_polygon(PackedVector2Array([m + Vector2(-26, 0), m + Vector2(-10, -13), m + Vector2(-10, 13)]), Color.WHITE)
			draw_rect(Rect2(m + Vector2(-10, -5), Vector2(34, 10)), Color.WHITE)
		else:
			_centered(Rect2(rect.position - Vector2(0, 2), rect.size), k.to_upper(), 20, ink2)
	Art.panel(self, Rect2(10, 20, 206, 90), Color("fff3a8"), Color("e8d470"), 4, 1, 8)
	var timed: bool = rules.limit == "clock"
	draw_string(UiTheme.font(), Vector2(28, 52), ("TEMPS" if fr else "TIME") if timed else "ESSAI" if fr else "TRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("6a5a20"))
	draw_string(UiTheme.font(), Vector2(28, 92), "%d s" % ceili(time_left) if timed else "%d/%d" % [mini(used + 1, tries), tries], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("d8402f") if timed and time_left < 20.0 else Color("40360f"))
	if rules.board == "relay":
		UiTheme.text(self, Vector2(113, 134), "MOT %d/2" % (2 - later.size()) if fr else "WORD %d/2" % (2 - later.size()), 14, Color("ffe66b"), 0)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(113, 166), msg, 13, Color("ff8877"), 0)
	_draw_legend(fr)
	if finished and not solved.all(func(v: bool) -> bool: return v):
		var left: Array = range(answers.size()).filter(func(q: int) -> bool: return not solved[q])
		Art.panel(self, Rect2(10, 124, 206, 50 + left.size() * 36), Color("40201ce8"), Color("ff8877"), 8, 3)
		UiTheme.text(self, Vector2(113, 152), "C'ÉTAIT" if fr else "IT WAS", 14, Color("ffd0c0"), 0)
		for i in left.size():
			UiTheme.text(self, Vector2(113, 190 + i * 36), answers[left[i]].to_upper(), 26, Color("ffee66"), 0)
	fx.draw(self)

## Cette lettre est-elle encore possible à la place que l'on remplit ? (règle des flèches)
func _possible(k: String) -> bool:
	var at := mini(cur.length(), cols - 1)
	for b in answers.size():
		if not solved[b] and guesses.all(func(e: Dictionary) -> bool:
				var m: int = e.marks[b][at]
				return k == e.word[at] if m == 2 else k < e.word[at] if m == 0 else k > e.word[at]):
			return true
	return false

func _draw_grid(b: int) -> void:
	var rows := _rows()
	var first := maxi(0, guesses.size() + int(reveal_t <= 0.0 and not finished) - rows)  # la feuille défile
	for row in rows:
		var r := row + first
		for c in cols:
			var rect := Rect2(_grid_x(b) + c * cell + 2, GY + row * cell + 2, cell - 4, cell - 4)
			var l := ""
			var ink := Color("2c3550")
			if r < guesses.size():
				var e: Dictionary = guesses[r]
				if e.marks[b].is_empty():
					continue
				l = e.word[c]
				var turn := 1.0  # 0..0.5 : la lettre se retourne, au-delà : couleur visible
				if r == guesses.size() - 1:
					turn = clampf((cols * FLIP - reveal_t) / FLIP - c, 0.0, 1.0)
				var squash := absf(cos(turn * PI))
				var right: bool = e.word == answers[b]
				var hop := -absf(sin(clock * 6 - c * 0.5)) * 8 if right and solved[b] else 0.0
				var box := Rect2(rect.position + Vector2(0, rect.size.y * (1 - squash) / 2 + hop), Vector2(rect.size.x, rect.size.y * squash))
				if box.size.y < 8:
					continue
				var mark: int = 2 if right else -1 if rules.clue == "count" else e.marks[b][c]
				if turn >= 0.5 and mark >= 0:
					Art.block(self, box, COLORS[mark] if rules.clue != "arrows" or mark == 2 else Color("5b7fd6") if mark == 0 else Color("d6785b"), 7, 3)
					ink = Color.WHITE
				else:
					Art.panel(self, box, Color.WHITE, Color("2c3550"), 7, 2, 0)
				if squash < 0.6:
					continue
				rect = box
				if rules.clue == "arrows" and mark != 2 and turn >= 0.5:
					_arrow(rect, mark)
					rect.position.x += 5.0 if mark == 0 else -5.0
			else:
				var active: bool = r == guesses.size() and reveal_t <= 0.0 and not finished and not solved[b]
				if solved[b]:
					continue
				if active and c < cur.length():
					l = cur[c]
				elif c == gift:
					l = answers[b][c]
					ink = Color("4cae4f")
				Art.panel(self, rect, Color.WHITE if active else Color(1, 1, 1, 0.5), (Color("ff8a3c") if c == cur.length() else Color("2c3550")) if active else Color("b8c0d0"), 7, 3 if active else 2, 0)
			if l != "":
				_centered(rect, l.to_upper(), int(cell * 0.5), ink)
		if rules.clue == "count" and r < guesses.size() and not guesses[r].marks[b].is_empty() and (r < guesses.size() - 1 or reveal_t <= 0.0):
			for q in 2:
				var box := Rect2(_grid_x(b) + cols * cell + 6 + q * 31, GY + row * cell + 5, 28, cell - 10)
				Art.block(self, box, COLORS[2 - q], 6, 3)
				_centered(box, str(guesses[r].marks[b][q]), 16, Color.WHITE)

## Flèche au bord de la case : vers A (à gauche) ou vers Z (à droite).
func _arrow(rect: Rect2, mark: int) -> void:
	var s := -1.0 if mark == 0 else 1.0
	var p := rect.get_center() + Vector2(s * (rect.size.x / 2 - 2), 0)
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(-s * 7, -9), p + Vector2(-s * 7, 9)]), Color.WHITE)

func _draw_legend(fr: bool) -> void:
	var names := ["bien placée", "ailleurs", "absente"] if fr else ["right place", "elsewhere", "absent"]
	match rules.clue:
		"arrows":
			names = ["bien placée", "plus vers A", "plus vers Z"] if fr else ["right place", "closer to A", "closer to Z"]
		"count":
			names = ["bien placées", "mal placées"] if fr else ["right place", "misplaced"]
	var notes: Array = ["sans accents"] if fr else []
	if rules.clue == "liar":
		notes = ["1 case ment", "par ligne !"] if fr else ["1 false clue", "per row!"]
	Art.panel(self, Rect2(744, 20, 206, 30 + names.size() * 38 + notes.size() * 18), Color("fffdf2"), Color("d9cfb0"), 4, 1, 8)
	for i in names.size():
		var box := Rect2(756, 34 + i * 38, 30, 30)
		if rules.clue == "arrows" and i > 0:
			Art.block(self, box, Color("5b7fd6") if i == 1 else Color("d6785b"), 6, 3)
			_arrow(box, i - 1)
		else:
			Art.block(self, box, COLORS[2 - i], 6, 3)
			if rules.clue == "count":
				_centered(box, "n", 14, Color.WHITE)
		draw_string(UiTheme.font(), Vector2(794, 56 + i * 38), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("2c3550"))
	for i in notes.size():
		draw_string(UiTheme.font(), Vector2(758, 54 + names.size() * 38 + i * 18), notes[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("c0392b") if rules.clue == "liar" else Color("7a7f90"))
