extends StyleBase

const INFO := {
	"title": "Solitaire",
	"fr": "Clic : jouer la carte ou piocher   Glisser : la poser où tu veux",
	"en": "Click: play the card or draw   Drag: put it where you want",
	"goal_fr": "Monte assez de cartes sur les 4 piles, de l'as au roi.",
	"goal_en": "Build up enough cards on the 4 piles, from ace to king.",
}

const CW := 84.0
const CH := 108.0
const X0 := 30.0
const STEP := 98.0
const Y_TOP := 14.0
const Y_COL := 136.0
const RED := Color("cc2233")
const BLACK := Color("1c1c28")
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "V", "D", "R"]
const RANKS_EN := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
## Carte = couleur * 13 + rang ; couleurs 0 pique, 1 cœur, 2 carreau, 3 trèfle.
## table : stock, waste, found (4 hauteurs), cols (7 listes), down (7 nombres de cartes cachées)
var table := {}
var target := 16
var round_time := 300.0
var drag := {}  # {cards, from, at, start, moved}
var flash := {}  # carte -> temps restant de mise en valeur
var bad_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6363
	palette = data.params.get("palette", {})
	round_time = data.params.get("sol_time", 300.0)
	# On ne garde qu'une donne qu'un jeu simple mène jusqu'aux 52 cartes : la partie est toujours gagnable.
	for i in 400:
		table = _deal()
		if _simple_play_wins(table.duplicate(true)):
			break

func _deal() -> Dictionary:
	var deck := range(52)
	for i in range(51, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	var s := {"stock": deck, "waste": [], "found": [0, 0, 0, 0], "cols": [], "down": []}
	for c in 7:
		s.cols.append(deck.slice(-c - 1))
		deck.resize(deck.size() - c - 1)
		s.down.append(c)
	return s

static func is_red(card: int) -> bool:
	return card / 13 == 1 or card / 13 == 2

static func fits_found(s: Dictionary, card: int) -> bool:
	return s.found[card / 13] == card % 13

static func fits_col(s: Dictionary, card: int, c: int) -> bool:
	var col: Array = s.cols[c]
	if col.is_empty():
		return card % 13 == 12
	return col[-1] % 13 == card % 13 + 1 and is_red(col[-1]) != is_red(card)

## Coup : [origine, nombre de cartes, arrivée]. origine "w" ou 0..6, arrivée "f" ou 0..6. [] = piocher.
static func simple_move(s: Dictionary) -> Array:
	if not s.waste.is_empty() and fits_found(s, s.waste[-1]):
		return ["w", 1, "f"]
	for c in 7:
		if not s.cols[c].is_empty() and fits_found(s, s.cols[c][-1]):
			return [c, 1, "f"]
	for a in [6, 5, 4, 3, 2, 1, 0]:
		var n: int = s.cols[a].size() - s.down[a]
		if n == 0 or (s.down[a] == 0 and (s.cols[a][0] % 13 == 12 or not _king_waits(s))):
			continue
		for b in 7:
			if a != b and fits_col(s, s.cols[a][s.down[a]], b):
				return [a, n, b]
	if not s.waste.is_empty():
		for b in 7:
			if fits_col(s, s.waste[-1], b):
				return ["w", 1, b]
	return []

static func _king_waits(s: Dictionary) -> bool:
	if not s.waste.is_empty() and s.waste[-1] % 13 == 12:
		return true
	for c in 7:
		if s.down[c] > 0 and s.cols[c][s.down[c]] % 13 == 12:
			return true
	return false

static func apply_move(s: Dictionary, m: Array) -> void:
	var src: Array = s.waste if m[0] is String else s.cols[m[0]]
	var cards := src.slice(-m[1])
	src.resize(src.size() - m[1])
	if m[2] is String:
		s.found[cards[0] / 13] += 1
	else:
		s.cols[m[2]].append_array(cards)
	if m[0] is int and s.down[m[0]] == src.size() and not src.is_empty():
		s.down[m[0]] -= 1

static func draw_card(s: Dictionary) -> void:
	if s.stock.is_empty():
		s.stock = s.waste
		s.stock.reverse()
		s.waste = []
	elif not s.stock.is_empty():
		s.waste.append(s.stock.pop_back())

func _simple_play_wins(s: Dictionary) -> bool:
	var idle := 0
	while idle <= s.stock.size() + s.waste.size() + 1:
		var m := simple_move(s)
		if m.is_empty():
			draw_card(s)
			idle += 1
		else:
			apply_move(s, m)
			idle = 0
	return raised(s) == 52

static func raised(s: Dictionary) -> int:
	return s.found[0] + s.found[1] + s.found[2] + s.found[3]

func _slot(i: int) -> Vector2:
	return Vector2(X0 + i * STEP, Y_TOP)

func card_pos(c: int, i: int) -> Vector2:
	var down: int = table.down[c]
	var up: int = table.cols[c].size() - down
	var gap := minf(28.0, (530.0 - Y_COL - CH - down * 9.0) / maxf(1.0, up - 1))
	return Vector2(X0 + c * STEP, Y_COL + minf(i, down) * 9.0 + maxf(0.0, i - down) * gap)

func _physics_process(delta: float) -> void:
	queue_redraw()
	bad_t = maxf(0.0, bad_t - delta)
	for k in flash.keys():
		flash[k] -= delta
		if flash[k] <= 0.0:
			flash.erase(k)
	if finished:
		return
	round_time -= delta
	if round_time <= 0.0:
		finished = true
		level_lost.emit()

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseMotion and not drag.is_empty():
		drag.at = event.position
		drag.moved = drag.moved or event.position.distance_to(drag.start) > 12.0
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pick(event.position)
		elif not drag.is_empty():
			_release(event.position)

func _pick(p: Vector2) -> void:
	drag = {}
	if Rect2(_slot(0), Vector2(CW, CH)).has_point(p):
		draw_card(table)
		return
	if Rect2(_slot(1), Vector2(CW, CH)).has_point(p) and not table.waste.is_empty():
		drag = {"from": "w", "n": 1, "origin": _slot(1)}
	for c in 7:
		var col: Array = table.cols[c]
		for i in range(col.size() - 1, table.down[c] - 1, -1):
			if drag.is_empty() and Rect2(card_pos(c, i), Vector2(CW, CH)).has_point(p):
				drag = {"from": c, "n": col.size() - i, "origin": card_pos(c, i)}
	if not drag.is_empty():
		drag.merge({"start": p, "at": p, "moved": false})

func _held() -> Array:
	if drag.is_empty():
		return []
	return (table.waste if drag.from is String else table.cols[drag.from]).slice(-drag.n)

func _release(p: Vector2) -> void:
	var card: int = _held()[0]
	var moves: Array = []  # arrivées possibles, la meilleure d'abord
	if drag.n == 1 and fits_found(table, card):
		moves.append("f")
	for empty in [false, true]:
		for c in 7:
			if table.cols[c].is_empty() == empty and not (drag.from is int and drag.from == c) and fits_col(table, card, c):
				moves.append(c)
	if drag.moved:
		var mid: Vector2 = drag.origin + p - drag.start + Vector2(CW, CH) / 2
		moves = moves.filter(func(m): return (mid.y < Y_COL + 10 and mid.x > _slot(3).x - 30) if m is String else (mid.y > Y_COL - 20 and absf(mid.x - card_pos(m, 0).x - CW / 2) < STEP * 0.6))
	if moves.is_empty():
		bad_t = 0.25
		drag = {}
		return
	if moves[0] is String:
		GameManager.add_score(15)
	flash[card] = 0.4
	apply_move(table, [drag.from, drag.n, moves[0]])
	drag = {}
	if raised(table) >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

func _suit(p: Vector2, s: int, r: float) -> void:
	var col := RED if s == 1 or s == 2 else BLACK
	match s:
		1:
			draw_circle(p + Vector2(-0.42, -0.3) * r, r * 0.5, col)
			draw_circle(p + Vector2(0.42, -0.3) * r, r * 0.5, col)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-0.88, -0.08) * r, p + Vector2(0.88, -0.08) * r, p + Vector2(0, r)]), col)
		2:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(0.75 * r, 0), p + Vector2(0, r), p + Vector2(-0.75 * r, 0)]), col)
		0:
			draw_circle(p + Vector2(-0.42, 0.2) * r, r * 0.48, col)
			draw_circle(p + Vector2(0.42, 0.2) * r, r * 0.48, col)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-0.84, 0.0) * r, p + Vector2(0, -r), p + Vector2(0.84, 0.0) * r]), col)
			draw_colored_polygon(PackedVector2Array([p, p + Vector2(0.35, 1.0) * r, p + Vector2(-0.35, 1.0) * r]), col)
		3:
			for d in [Vector2(0, -0.5), Vector2(-0.5, 0.2), Vector2(0.5, 0.2)]:
				draw_circle(p + d * r, r * 0.45, col)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -0.2) * r, p + Vector2(0.35, 1.0) * r, p + Vector2(-0.35, 1.0) * r]), col)

func _card(p: Vector2, card: int) -> void:
	draw_rect(Rect2(p, Vector2(CW, CH)), Color("f6f1e2"))
	draw_rect(Rect2(p, Vector2(CW, CH)), Color("ffee66") if flash.has(card) else Color("555566"), false, 3.0 if flash.has(card) else 1.5)
	var s := card / 13
	draw_string(UiTheme.font(), p + Vector2(6, 25), (RANKS if SaveSystem.lang == "fr" else RANKS_EN)[card % 13], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, RED if is_red(card) else BLACK)
	_suit(p + Vector2(CW - 17, 15), s, 10)
	_suit(p + Vector2(CW / 2, CH * 0.63), s, 24)

func _back(p: Vector2) -> void:
	draw_rect(Rect2(p, Vector2(CW, CH)), Color("2c4494"))
	draw_rect(Rect2(p, Vector2(CW, CH)), Color("8aa0e8"), false, 2.0)
	draw_rect(Rect2(p + Vector2(8, 8), Vector2(CW - 16, CH - 16)), Color("8aa0e8"), false, 1.0)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	var font := UiTheme.font()
	draw_rect(Rect2(0, 0, 960, 540), Color("14502e"))
	for i in [0, 1, 3, 4, 5, 6]:
		draw_rect(Rect2(_slot(i), Vector2(CW, CH)), Color(0, 0, 0, 0.25))
	var held := _held()
	if not table.stock.is_empty():
		_back(_slot(0))
		draw_string(font, _slot(0) + Vector2(CW / 2 - 14, CH / 2 + 8), str(table.stock.size()).pad_zeros(2), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	else:
		draw_arc(_slot(0) + Vector2(CW, CH) / 2, 20, -1.0, 4.0, 24, Color(1, 1, 1, 0.6), 4.0)
	var w: int = table.waste.size() - (1 if not drag.is_empty() and drag.from is String else 0)
	if w > 0:
		_card(_slot(1), table.waste[w - 1])
	for s in 4:
		if table.found[s] > 0:
			_card(_slot(3 + s), s * 13 + table.found[s] - 1)
		else:
			_suit(_slot(3 + s) + Vector2(CW, CH) / 2, s, 22)
			draw_rect(Rect2(_slot(3 + s), Vector2(CW, CH)), Color(0.08, 0.31, 0.18, 0.7))
	for c in 7:
		draw_rect(Rect2(X0 + c * STEP, Y_COL, CW, CH), Color(0, 0, 0, 0.2))
		var col: Array = table.cols[c]
		var n: int = col.size() - (drag.n if not drag.is_empty() and drag.from is int and drag.from == c else 0)
		for i in n:
			if i < table.down[c]:
				_back(card_pos(c, i))
			else:
				_card(card_pos(c, i), col[i])
	draw_string(font, Vector2(735, 40), "CARTES" if fr else "CARDS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("bfe0c8"))
	draw_string(font, Vector2(735, 78), "%d/%d" % [raised(table), target], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	draw_string(font, Vector2(735, 130), "TEMPS" if fr else "TIME", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("bfe0c8"))
	draw_string(font, Vector2(735, 168), "%d" % ceili(maxf(0.0, round_time)), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("ff7766") if round_time < 30 else Color.WHITE)
	var help := ["Sur les colonnes :", "ordre décroissant,", "rouge sur noir.", "Roi (R) sur une", "colonne vide."] if fr else ["On the columns:", "going down,", "red on black.", "King (K) on an", "empty column."]
	for i in help.size():
		draw_string(font, Vector2(735, 230 + i * 20), help[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("bfe0c8"))
	for i in held.size():
		_card(drag.origin + (drag.at - drag.start if drag.moved else Vector2.ZERO) + Vector2(0, i * 28), held[i])
	if bad_t > 0.0:
		draw_rect(Rect2(0, 0, 960, 540), Color(1, 0, 0, bad_t * 0.3))
