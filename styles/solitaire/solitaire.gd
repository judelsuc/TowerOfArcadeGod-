extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var deck: Array = []
var waste: Array = []
var foundations: Array = [[], [], [], []]
var columns: Array = [[], [], [], [], [], [], []]
var held: Array = []
var held_from := ""
var cursor := Vector2i(0, 0)
var moves := 0
var round_time := 300.0

const CW := 64.0
const CH := 88.0
const SUITS := ["♠", "♥", "♦", "♣"]
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6363
	palette = data.params.get("palette", {})
	round_time = data.params.get("sol_time", 300.0)
	_deal()

func _deal() -> void:
	deck.clear()
	for s in 4:
		for r in 13:
			deck.append({"s": s, "r": r})
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	waste.clear()
	foundations = [[], [], [], []]
	columns = [[], [], [], [], [], [], []]
	for c in 7:
		for k in c + 1:
			var card: Dictionary = deck.pop_back()
			card.face_up = k == c
			columns[c].append(card)

func _slot_pos(c: Vector2i) -> Vector2:
	if c.y == 0:
		return Vector2(40 + c.x * (CW + 12), 40)
	return Vector2(40 + c.x * (CW + 12), 160)

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
		return
	if Input.is_action_just_pressed("ui_left"):
		cursor.x = posmod(cursor.x - 1, 7)
	elif Input.is_action_just_pressed("ui_right"):
		cursor.x = posmod(cursor.x + 1, 7)
	elif Input.is_action_just_pressed("ui_up"):
		cursor.y = 0 if cursor.y == 1 else 1
	elif Input.is_action_just_pressed("ui_down"):
		cursor.y = 1 if cursor.y == 0 else 0
	elif Input.is_action_just_pressed("ui_accept"):
		_activate()
	var total := 0
	for f in foundations:
		total += f.size()
	if total >= 52:
		_end(true)
		return
	queue_redraw()

func _activate() -> void:
	if not held.is_empty():
		_place()
		return
	if cursor.y == 0:
		if cursor.x == 0:
			if not deck.is_empty():
				var card: Dictionary = deck.pop_back()
				card.face_up = true
				waste.append(card)
				moves += 1
			elif not waste.is_empty():
				for c in waste:
					c.face_up = false
					deck.append(c)
				waste.clear()
		elif cursor.x >= 2 and cursor.x <= 5 and not waste.is_empty():
			held = [waste[waste.size() - 1]]
			held_from = "waste"
			waste.pop_back()
	else:
		var col: Array = columns[cursor.x]
		if col.is_empty():
			return
		for i in range(col.size() - 1, -1, -1):
			if col[i].face_up:
				held = col.slice(i)
				held_from = "col%d" % cursor.x
				columns[cursor.x] = col.slice(0, i)
				break

func _place() -> void:
	var ok := false
	if cursor.y == 0 and cursor.x >= 2 and cursor.x <= 5:
		var f: Array = foundations[cursor.x - 2]
		var c: Dictionary = held[0]
		if held.size() == 1 and (f.is_empty() and c.r == 0 or (not f.is_empty() and f[f.size() - 1].s == c.s and c.r == f[f.size() - 1].r + 1)):
			f.append(c)
			ok = true
	elif cursor.y == 1:
		var col: Array = columns[cursor.x]
		var c: Dictionary = held[0]
		if col.is_empty():
			if c.r == 12:
				col.append_array(held)
				ok = true
		elif col[col.size() - 1].face_up:
			var top: Dictionary = col[col.size() - 1]
			if top.r == c.r + 1 and (top.s % 2) != (c.s % 2):
				col.append_array(held)
				ok = true
	if ok:
		held = []
		moves += 1
		GameManager.add_score(10)
	else:
		_return_held()

func _return_held() -> void:
	if held_from == "waste":
		waste.append_array(held)
	elif held_from.begins_with("col"):
		var ci := int(held_from.substr(3))
		columns[ci].append_array(held)
	held = []

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(1000 + int(round_time))
		level_won.emit()
	else:
		level_lost.emit()

func _draw_card(p: Vector2, card: Dictionary, face_up: bool) -> void:
	if face_up:
		draw_rect(Rect2(p, Vector2(CW, CH)), Color(0.95, 0.93, 0.85))
		draw_rect(Rect2(p, Vector2(CW, CH)), Color(0.2, 0.2, 0.25), false, 2.0)
		var red := card.s == 1 or card.s == 2
		var col := Color("cc2222") if red else Color("222228")
		draw_string(ThemeDB.fallback_font, p + Vector2(5, 18), RANKS[card.r], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		draw_string(ThemeDB.fallback_font, p + Vector2(5, 36), SUITS[card.s], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
	else:
		draw_rect(Rect2(p, Vector2(CW, CH)), Color(0.2, 0.25, 0.5))
		draw_rect(Rect2(p, Vector2(CW, CH)), Color(0.4, 0.5, 0.8), false, 2.0)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	draw_rect(Rect2(0, 0, 960, 540), Color(0.1, 0.35, 0.2))
	for i in 7:
		var top := _slot_pos(Vector2i(i, 0))
		draw_rect(Rect2(top, Vector2(CW, CH)), Color(0, 0, 0, 0.3))
		var coltop := _slot_pos(Vector2i(i, 1))
		draw_rect(Rect2(coltop, Vector2(CW, CH)), Color(0, 0, 0, 0.3))
	if not deck.is_empty():
		_draw_card(_slot_pos(Vector2i(0, 0)), deck[deck.size() - 1], false)
	else:
		draw_string(ThemeDB.fallback_font, _slot_pos(Vector2i(0, 0)) + Vector2(18, 40), "↻", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, pellet_col)
	if not waste.is_empty():
		_draw_card(_slot_pos(Vector2i(1, 0)), waste[waste.size() - 1], true)
	for fi in 4:
		if not foundations[fi].is_empty():
			_draw_card(_slot_pos(Vector2i(fi + 2, 0)), foundations[fi][foundations[fi].size() - 1], true)
	for ci in 7:
		for k in columns[ci].size():
			_draw_card(_slot_pos(Vector2i(ci, 1)) + Vector2(0, k * 18), columns[ci][k], columns[ci][k].face_up)
	if not held.is_empty():
		for k in held.size():
			_draw_card(_slot_pos(cursor) + Vector2(0, k * 18), held[k], true)
	var cp := _slot_pos(cursor)
	draw_rect(Rect2(cp, Vector2(CW, CH)), Color("ffee66"), false, 3.0)
	var total := 0
	for f in foundations:
		total += f.size()
	draw_string(ThemeDB.fallback_font, Vector2(40, 530), "Fondations: %d/52  |  Coups: %d  |  Flèches: naviguer · Entrée: piocher/déplacer" % [total, moves] if SaveSystem.lang == "fr" else "Foundations: %d/52  |  Moves: %d  |  Arrows: navigate · Enter: draw/move" % [total, moves], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
