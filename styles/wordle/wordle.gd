extends StyleBase

const INFO := {
	"title": "Le Mot de Cinq",
	"title_en": "Five Letter Word",
	"fr": "Clic sur les lettres, ou clavier : lettres, Entrée, Retour",
	"en": "Click the letters, or type: letters, Enter, Backspace",
	"goal_fr": "Trouve le mot en 6 essais. Vert : bien placée. Jaune : ailleurs.",
	"goal_en": "Find the word in 6 tries. Green: right place. Yellow: elsewhere.",
}

const ROWS := 6
const COLS := 5
const CELL := 54.0
const GX := 480.0 - COLS * CELL / 2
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
var answer := ""
var guesses: Array = []  # {word, marks}
var cur := ""
var keys := {}  # lettre -> meilleur indice obtenu
var buttons: Array = []  # {rect, key}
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
	var list := WordList.words(SaveSystem.lang, COLS)
	answer = list[rng.randi_range(0, list.size() - 1)]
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

func _press(k: String) -> void:
	pressed_key = k
	pressed_t = 0.12
	Sfx.play("tap")
	if k == "<":
		cur = cur.left(-1)
	elif k == ">":
		if cur.length() < COLS:
			Sfx.play("error")
			msg = "5 lettres !" if SaveSystem.lang == "fr" else "5 letters!"
			msg_t = 1.5
		else:
			_submit()
	elif cur.length() < COLS:
		cur += k

## 2 : bien placée, 1 : présente ailleurs, 0 : absente. Une lettre double n'est comptée qu'une fois.
static func marks_of(guess: String, word: String) -> Array:
	var marks := [0, 0, 0, 0, 0]
	var left := word.split("")
	for i in COLS:
		if guess[i] == word[i]:
			marks[i] = 2
			left[i] = ""
	for i in COLS:
		if marks[i] == 0 and left.has(guess[i]):
			marks[i] = 1
			left[left.find(guess[i])] = ""
	return marks

func _submit() -> void:
	Sfx.play("card")
	guesses.append({"word": cur, "marks": marks_of(cur, answer)})
	cur = ""
	reveal_t = COLS * FLIP

func _process(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	pressed_t = maxf(0.0, pressed_t - delta)
	clock += delta
	fx.update(delta)
	queue_redraw()
	if finished or reveal_t <= 0.0:
		return
	reveal_t -= delta
	if reveal_t > 0.0:
		return
	var g: Dictionary = guesses.back()
	for i in COLS:
		keys[g.word[i]] = maxi(keys.get(g.word[i], 0), g.marks[i])
	for i in COLS:
		if g.marks[i] == 2:
			fx.burst(Vector2(GX + (i + 0.5) * CELL, GY + (guesses.size() - 0.5) * CELL), Color("7be07e"), 8 if g.word != answer else 24, 260, 5)
	if g.word == answer:
		finished = true
		GameManager.add_score(100 + (ROWS - guesses.size()) * 60)
		level_won.emit()
	elif guesses.size() >= ROWS:
		finished = true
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
	var sheet := Rect2(GX - 34, 2, COLS * CELL + 60, ROWS * CELL + 24)
	Art.panel(self, sheet, Color("fffdf2"), Color("d9cfb0"), 4, 1, 10)
	for i in 21:
		draw_line(Vector2(sheet.position.x + 2, 14 + i * 16), Vector2(sheet.end.x - 2, 14 + i * 16), Color("b9d3ee80"), 1.0)
	draw_line(Vector2(GX - 12, 4), Vector2(GX - 12, sheet.end.y - 2), Color("f09a9a"), 2.0)
	for i in 5:
		draw_circle(Vector2(GX - 23, 36 + i * 68), 5, Color("9a6a3a"))
	for r in ROWS:
		for c in COLS:
			var rect := Rect2(GX + c * CELL + 3, GY + r * CELL + 3, CELL - 6, CELL - 6)
			var l := ""
			var ink := Color("2c3550")
			if r < guesses.size():
				l = guesses[r].word[c]
				var turn := 1.0  # 0..0.5 : la lettre se retourne, au-delà : couleur visible
				if r == guesses.size() - 1:
					turn = clampf((COLS * FLIP - reveal_t) / FLIP - c, 0.0, 1.0)
				var squash := absf(cos(turn * PI))
				var hop := 0.0
				if finished and guesses[r].word == answer:
					hop = -absf(sin(clock * 6 - c * 0.5)) * 10
				var box := Rect2(rect.position + Vector2(0, rect.size.y * (1 - squash) / 2 + hop), Vector2(rect.size.x, rect.size.y * squash))
				if box.size.y < 8:
					continue
				if turn >= 0.5:
					Art.block(self, box, COLORS[guesses[r].marks[c]], 8, 4)
					ink = Color.WHITE
				else:
					Art.panel(self, box, Color.WHITE, Color("2c3550"), 8, 3, 2)
				if squash < 0.6:
					continue
				rect = box
			else:
				var active: bool = r == guesses.size() and reveal_t <= 0.0 and not finished
				if active and c < cur.length():
					l = cur[c]
				Art.panel(self, rect, Color.WHITE if active else Color(1, 1, 1, 0.5), (Color("ff8a3c") if c == cur.length() else Color("2c3550")) if active else Color("b8c0d0"), 8, 3 if active else 2, 0)
			if l != "":
				_centered(rect, l.to_upper(), 28, ink)
	for b in buttons:
		var k: String = b.key
		var rect: Rect2 = b.rect.grow(-2)
		if pressed_t > 0.0 and k == pressed_key:
			rect.position.y += 3
		var known: int = keys.get(k, -1)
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
	Art.panel(self, Rect2(28, 20, 236, 90), Color("fff3a8"), Color("e8d470"), 4, 1, 8)
	draw_string(UiTheme.font(), Vector2(46, 52), "ESSAI" if fr else "TRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("6a5a20"))
	draw_string(UiTheme.font(), Vector2(46, 92), "%d/%d" % [mini(guesses.size() + 1, ROWS), ROWS], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("40360f"))
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(146, 160), msg, 18, Color("ff8877"), 0)
	var legend := ["absente", "ailleurs", "bien placée"] if fr else ["absent", "elsewhere", "right place"]
	Art.panel(self, Rect2(690, 20, 246, 176 if fr else 146), Color("fffdf2"), Color("d9cfb0"), 4, 1, 8)
	for i in 3:
		Art.block(self, Rect2(706, 36 + i * 40, 30, 32), COLORS[2 - i], 6, 3)
		draw_string(UiTheme.font(), Vector2(748, 60 + i * 40), legend[2 - i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("2c3550"))
	if fr:
		draw_string(UiTheme.font(), Vector2(706, 180), "mots sans accents", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("7a7f90"))
	if finished and guesses.back().word != answer:
		Art.panel(self, Rect2(28, 124, 236, 84), Color("40201ce8"), Color("ff8877"), 8, 3)
		UiTheme.text(self, Vector2(146, 152), "C'ÉTAIT" if fr else "IT WAS", 14, Color("ffd0c0"), 0)
		UiTheme.text(self, Vector2(146, 192), answer.to_upper(), 28, Color("ffee66"), 0)
	fx.draw(self)
