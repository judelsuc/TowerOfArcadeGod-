extends StyleBase

const INFO := {
	"title": "Wordle",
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
const COLORS := [Color("4a4a58"), Color("b59f3b"), Color("4f9a4a")]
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
	if k == "<":
		cur = cur.left(-1)
	elif k == ">":
		if cur.length() < COLS:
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
	guesses.append({"word": cur, "marks": marks_of(cur, answer)})
	cur = ""
	reveal_t = COLS * FLIP

func _process(delta: float) -> void:
	msg_t = maxf(0.0, msg_t - delta)
	queue_redraw()
	if finished or reveal_t <= 0.0:
		return
	reveal_t -= delta
	if reveal_t > 0.0:
		return
	var g: Dictionary = guesses.back()
	for i in COLS:
		keys[g.word[i]] = maxi(keys.get(g.word[i], 0), g.marks[i])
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
	draw_rect(Rect2(0, 0, 960, 540), Color("121218"))
	for r in ROWS:
		for c in COLS:
			var rect := Rect2(GX + c * CELL + 2, GY + r * CELL + 2, CELL - 4, CELL - 4)
			var l := ""
			if r < guesses.size():
				l = guesses[r].word[c]
				var shown: bool = r < guesses.size() - 1 or reveal_t <= (COLS - 1 - c) * FLIP
				draw_rect(rect, COLORS[guesses[r].marks[c]] if shown else Color("23232c"))
			else:
				var active: bool = r == guesses.size() and reveal_t <= 0.0 and not finished
				if active and c < cur.length():
					l = cur[c]
				draw_rect(rect, Color("23232c"))
				draw_rect(rect, Color("8888a0") if active else Color("3a3a48"), false, 2.0)
			if l != "":
				_centered(rect, l.to_upper(), 28, Color.WHITE)
	for b in buttons:
		var rect: Rect2 = b.rect.grow(-2)
		var k: String = b.key
		draw_rect(rect, COLORS[keys[k]].darkened(0.45 if keys[k] == 0 else 0.0) if keys.has(k) else Color("7c7c90"))
		if k == ">":
			_centered(rect, "OK", 20, Color.WHITE)
		elif k == "<":
			var m: Vector2 = rect.get_center()
			draw_colored_polygon(PackedVector2Array([m + Vector2(-26, 0), m + Vector2(-10, -13), m + Vector2(-10, 13)]), Color.WHITE)
			draw_rect(Rect2(m + Vector2(-10, -5), Vector2(34, 10)), Color.WHITE)
		else:
			_centered(rect, k.to_upper(), 20, Color(1, 1, 1, 0.45) if keys.get(k, 1) == 0 else Color.WHITE)
	var font := UiTheme.font()
	draw_string(font, Vector2(40, 50), "ESSAI" if fr else "TRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	draw_string(font, Vector2(40, 88), "%d/%d" % [mini(guesses.size() + 1, ROWS), ROWS], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	if msg_t > 0.0:
		draw_string(font, Vector2(40, 180), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ff8877"))
	var legend := ["absente", "ailleurs", "bien placée"] if fr else ["absent", "elsewhere", "right place"]
	for i in 3:
		draw_rect(Rect2(690, 40 + i * 40, 26, 26), COLORS[2 - i])
		draw_string(font, Vector2(728, 60 + i * 40), legend[2 - i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ccccdd"))
	draw_string(font, Vector2(690, 190), "mots sans accents" if fr else "", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("aaaacc"))
	if finished and guesses.back().word != answer:
		draw_string(font, Vector2(40, 180), "C'ÉTAIT" if fr else "IT WAS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
		draw_string(font, Vector2(40, 215), answer.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("ffee66"))
