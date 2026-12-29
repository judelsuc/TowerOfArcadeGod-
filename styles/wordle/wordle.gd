extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const WORDS := ["arbre", "plage", "route", "fleur", "glace", "route", "piano", "livre", "mouse", "tigre", "chien", "fruit", "vert", "noir", "blanc", "table", " chaise".strip_edges(), "mur", "porte", "lune", "soleil".slice(0, 5), "eau", "feu", "main", "pied", "oeil", "nez", "bras", "jambe".slice(0, 5)]
const ROWS := 6
const COLS := 5

var answer := ""
var grid: Array = []
var row := 0
var cur := ""
var state: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7373
	palette = data.params.get("palette", {})
	var list: Array = WORDS.filter(func(w): return w.length() == 5)
	answer = list[rng.randi_range(0, list.size() - 1)]
	grid.clear()
	state.clear()
	for i in ROWS:
		var r: Array = []
		var s: Array = []
		for j in COLS:
			r.append("")
			s.append(0)
		grid.append(r)
		state.append(s)
	row = 0
	cur = ""
	finished = false

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event.keycode
		if k == KEY_BACKSPACE and cur.length() > 0:
			cur = cur.substr(0, cur.length() - 1)
		elif k == KEY_ENTER:
			_submit()
		elif cur.length() < COLS:
			var c := OS.get_keycode_string(k).to_lower()
			if c.length() == 1 and c >= "a" and c <= "z":
				cur += c

func _submit() -> void:
	if cur.length() != COLS or row >= ROWS:
		return
	var res := []
	var used := []
	for j in COLS:
		used.append(false)
	for j in COLS:
		if cur[j] == answer[j]:
			res.append(2)
			used[j] = true
		else:
			res.append(0)
	for j in COLS:
		if res[j] == 2:
			continue
		for k in COLS:
			if not used[k] and cur[j] == answer[k]:
				res[j] = 1
				used[k] = true
				break
	for j in COLS:
		grid[row][j] = cur[j]
		state[row][j] = res[j]
	if cur == answer:
		finished = true
		GameManager.add_score(100)
		level_won.emit()
		return
	row += 1
	cur = ""
	if row >= ROWS:
		finished = true
		level_lost.emit()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "121218"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var cw := 62.0
	var ch := 62.0
	var x0 := PW / 2 - COLS * (cw + 6) / 2
	var y0 := 70.0
	for r in ROWS:
		for c in COLS:
			var x := x0 + c * (cw + 6)
			var y := y0 + r * (ch + 6)
			var col := Color("3a3a44")
			if state[r][c] == 1:
				col = Color("b59f3b")
			elif state[r][c] == 2:
				col = Color("538d4e")
			draw_rect(Rect2(x, y, cw, ch), col)
			var ch2 := cur[c] if r == row and c < cur.length() else (grid[r][c] if grid[r][c] != "" else "")
			if ch2 != "":
				draw_string(UiTheme.font(), Vector2(x + cw / 2 - 10, y + ch / 2 + 10), ch2, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("ffffff"))
	var font := UiTheme.font()
	draw_string(font, Vector2(PW / 2 - 160, 40), "WORDLE — 6 essais, mot de 5 lettres", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(palette.get("pellet", "ffffff")))
