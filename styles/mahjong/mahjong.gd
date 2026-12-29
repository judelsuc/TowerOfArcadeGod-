extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 6
const ROWS := 4
const TW := 130.0
const TH := 76.0
const GAP := 12.0

var tiles: Array = []
var first_idx := -1
var lock := false
var matched := 0
var time_left := 120.0
var score := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5151
	palette = data.params.get("palette", {})
	time_left = data.params.get("mj_time", 120.0)
	var pairs := 28
	var chosen: Array = []
	for i in pairs:
		chosen.append(i)
	chosen.shuffle()
	var vals: Array = []
	for i in (COLS * ROWS) / 2:
		vals.append(chosen[i])
		vals.append(chosen[i])
	vals.shuffle()
	tiles.clear()
	for i in COLS * ROWS:
		var gx := i % COLS
		var gy := i / COLS
		tiles.append({
			"val": vals[i],
			"rect": Rect2((PW - (COLS * TW + (COLS - 1) * GAP)) / 2 + gx * (TW + GAP), 70 + gy * (TH + GAP), TW, TH),
			"face_up": false,
			"done": false,
		})
	matched = 0
	first_idx = -1
	lock = false
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if finished or lock:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_flip_at(event.position)

func _flip_at(pos: Vector2) -> void:
	for i in tiles.size():
		var t: Dictionary = tiles[i]
		if not t.done and not t.face_up and t.rect.has_point(pos):
			t.face_up = true
			if first_idx == -1:
				first_idx = i
			else:
				_check_pair(first_idx, i)
				first_idx = -1
			queue_redraw()
			return

func _check_pair(a: int, b: int) -> void:
	lock = true
	var ta: Dictionary = tiles[a]
	var tb: Dictionary = tiles[b]
	if ta.val == tb.val:
		ta.done = true
		tb.done = true
		matched += 2
		score += 25
		GameManager.add_score(25)
		lock = false
		if matched >= tiles.size():
			finished = true
			level_won.emit()
	else:
		await get_tree().create_timer(0.7).timeout
		if not finished:
			ta.face_up = false
			tb.face_up = false
			lock = false
			queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "101020"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	var font := UiTheme.font()
	for t in tiles:
		_draw_tile(t, font)
	draw_string(font, Vector2(20, 36), "Paires / Pairs: %d/%d   Score %d" % [matched / 2, tiles.size() / 2, score], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(font, Vector2(PW - 90, 36), "%d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, wall_col)

func _draw_tile(t: Dictionary, font: Font) -> void:
	var r: Rect2 = t.rect
	if t.done:
		draw_rect(r, Color(0.1, 0.25, 0.15))
		draw_rect(r, Color("44ff88"), false, 2.0)
		return
	if t.face_up:
		draw_rect(r, Color("f5f0dc"))
		draw_rect(r, Color("222222"), false, 2.0)
		var a := t.val / 7
		var b := t.val % 7
		var half := r.size.x / 2
		draw_line(r.position + Vector2(half, 6), r.position + Vector2(half, r.size.y - 6), Color("222222"), 2.0)
		_draw_pips(r.position + Vector2(half / 2, r.size.y / 2), a, font)
		_draw_pips(r.position + Vector2(half + half / 2, r.size.y / 2), b, font)
	else:
		draw_rect(r, Color("7a1f2b"))
		draw_rect(r, Color("ffcc00"), false, 2.0)
		draw_string(font, r.position + Vector2(r.size.x / 2 - 8, r.size.y / 2 + 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("ffcc00"))

func _draw_pips(center: Vector2, n: int, font: Font) -> void:
	draw_string(font, center + Vector2(-6, 8), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("222222"))
