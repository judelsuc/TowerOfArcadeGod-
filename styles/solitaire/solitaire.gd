extends StyleBase

const INFO := {
	"title": "Solitaire",
	"fr": "Clic : jouer la carte ou piocher   Glisser : la poser où tu veux",
	"en": "Click: play the card or draw   Drag: put it where you want",
	"goal_fr": "Débarrasse-toi d'assez de cartes avant la fin du temps.",
	"goal_en": "Get rid of enough cards before time runs out.",
}
const RULES := {
	"game": [["color", "rouge sur noir, de l'as au roi", "red on black, ace to king"], ["suit", "colonnes d'une même famille", "columns of a single suit"],
		["any", "colonnes de toutes couleurs", "columns of any suit"], ["golf", "golf : une de plus ou de moins", "golf: one up or one down"],
		["thirteen", "paires qui font 13", "pairs that make 13"]],
	"layout": [["stairs", "", ""], ["open", "toutes les cartes visibles", "all cards face up"], ["valley", "en vallée", "valley deal"], ["gaps", "trois colonnes vides", "three empty columns"]],
	"stock": [["one", "", ""], ["three", "pioche trois par trois", "draw three at a time"], ["pass", "repasser la pioche coûte 30 s", "redealing costs 30 s"]],
	"extra": [["none", "", ""], ["joker", "trois jokers", "three jokers"], ["cell", "une case libre", "one free cell"], ["lock", "colonne cadenassée", "padlocked column"]],
}

const CW := 84.0
const CH := 114.0
const X0 := 30.0
const STEP := 98.0
const Y_TOP := 14.0
const Y_COL := 136.0
const ART := "res://assets/sprites/solitaire/"
const SUITS := ["Spades", "Hearts", "Diamonds", "Clubs"]
const LAYOUTS := {  # cartes par colonne, puis cartes visibles en bas de chacune
	"stairs": [[1, 2, 3, 4, 5, 6, 7], 1], "open": [[4, 4, 4, 4, 4, 4, 4], 9], "valley": [[7, 4, 2, 2, 2, 4, 7], 2], "gaps": [[0, 7, 0, 7, 0, 7, 7], 3],
}
const JOKER := 52
const LOCK_AT := 8          # cartes sorties pour ouvrir le cadenas
const PASS_COST := 30.0
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
## Carte = couleur * 13 + rang ; couleurs 0 pique, 1 cœur, 2 carreau, 3 trèfle.
## table : stock, waste, found (4 hauteurs), cols (7 listes), down (7 nombres de cartes cachées), cell (-1 ou carte), out (cartes sorties)
var table := {}
var target := 16
var round_time := 300.0
var drag := {}  # {cards, from, at, start, moved}
var flash := {}  # carte -> temps restant de mise en valeur
var bad_t := 0.0
var fx := Fx.new()
var rules: Dictionary = {}
var lock := -1  # colonne fermée au départ

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6363
	palette = data.params.get("palette", {})
	round_time = data.params.get("sol_time", 300.0)
	rules = data.params.rules
	if rules.extra == "lock":
		lock = rng.randi_range(3, 6)
	target = {"color": 16, "suit": 12, "any": 22, "golf": 25, "thirteen": 36}[rules.game]
	# On garde une donne qu'un jeu simple mène bien plus loin que l'objectif : la partie est toujours gagnable.
	var best := -1
	for i in 60:
		var deal := _deal()
		var got := _simple_play(deal.duplicate(true))
		if got > best:
			best = got
			table = deal
		if best >= target + (2 if rules.game == "golf" else 4):
			break
	target = mini(target, maxi(6, best - 2))

func _deal() -> Dictionary:
	var deck := range(52)
	_shuffle(deck)
	var s := {"stock": deck, "waste": [], "found": [0, 0, 0, 0], "cols": [], "down": [], "cell": -1, "out": 0}
	var plan: Array = LAYOUTS[rules.layout]
	for c in 7:
		var n: int = plan[0][c]
		s.cols.append(deck.slice(deck.size() - n))
		deck.resize(deck.size() - n)
		s.down.append(maxi(0, n - plan[1]))
	if rules.extra == "joker":
		for k in 3:
			deck.append(JOKER + k)
		_shuffle(deck)
	if rules.game == "golf":
		s.waste.append(deck.pop_back())
	return s

func _shuffle(deck: Array) -> void:
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = deck[i]
		deck[i] = deck[j]
		deck[j] = t

static func is_red(card: int) -> bool:
	return card / 13 == 1 or card / 13 == 2

func builds() -> bool:
	return rules.game in ["color", "suit", "any"]

func locked(s: Dictionary, c: int) -> bool:
	return c == lock and s.out < LOCK_AT

## Carte jouable d'un endroit : "w" la pioche retournée, "r" la case libre, ou une colonne. -1 : rien.
func top(s: Dictionary, src: Variant) -> int:
	if src is String:
		return s.cell if src == "r" else -1 if s.waste.is_empty() else s.waste[-1]
	return -1 if s.cols[src].is_empty() or locked(s, src) else s.cols[src][-1]

## Une carte déjà dépassée par un joker peut toujours partir.
func fits_found(s: Dictionary, card: int) -> bool:
	return card >= JOKER or card % 13 <= s.found[card / 13]

func fits_col(s: Dictionary, card: int, c: int) -> bool:
	var col: Array = s.cols[c]
	if card >= JOKER or locked(s, c):
		return false
	if col.is_empty():
		return card % 13 == 12
	if col[-1] % 13 != card % 13 + 1:
		return false
	return rules.game == "any" or (col[-1] / 13 == card / 13 if rules.game == "suit" else is_red(col[-1]) != is_red(card))

static func near(a: int, b: int) -> bool:
	return a >= JOKER or b >= JOKER or absi(a % 13 - b % 13) in [1, 12]

static func makes_13(a: int, b: int) -> bool:
	return a >= JOKER or b >= JOKER or a % 13 + b % 13 == 11

## Arrivées possibles d'une carte seule ou d'un paquet, la meilleure d'abord. Coup : [origine, nombre de cartes, arrivée].
## Arrivées : "f" les piles du haut (ou la défausse), "w" la pile du golf, "r" la case libre, sinon une colonne ;
## au jeu des 13, l'arrivée est l'endroit de l'autre carte de la paire.
func targets(s: Dictionary, src: Variant, n: int) -> Array:
	var out: Array = []
	var card: int = s.cols[src][-n] if src is int else top(s, src)
	if builds():
		if n == 1 and fits_found(s, card):
			out.append("f")
		for empty in [false, true]:
			for c in 7:
				if s.cols[c].is_empty() == empty and not (src is int and src == c) and fits_col(s, card, c):
					out.append(c)
	elif n == 1 and rules.game == "golf":
		if not (src is String and src == "w") and near(card, top(s, "w")):
			out.append("w")
	elif n == 1:
		if card < JOKER and card % 13 == 12:
			out.append("f")
		for b: Variant in [6, 5, 4, 3, 2, 1, 0, "w", "r"]:
			if not is_same(b, src) and top(s, b) >= 0 and makes_13(card, top(s, b)):
				out.append(b)
	if n == 1 and rules.extra == "cell" and s.cell < 0 and not (src is String and src == "r"):
		out.append("r")
	return out

## Le coup d'un joueur qui va au plus évident. [] = piocher.
func simple_move(s: Dictionary) -> Array:
	match rules.game:
		"golf":
			return _simple_golf(s)
		"thirteen":
			return _simple_pair(s)
	for src: Variant in ["w", "r", 0, 1, 2, 3, 4, 5, 6]:
		if top(s, src) >= 0 and fits_found(s, top(s, src)):
			return [src, 1, "f"]
	for a in [6, 5, 4, 3, 2, 1, 0]:
		var n: int = s.cols[a].size() - s.down[a]
		if n == 0 or locked(s, a) or (s.down[a] == 0 and (s.cols[a][0] % 13 == 12 or not _king_waits(s))):
			continue
		for b in 7:
			if a != b and fits_col(s, s.cols[a][s.down[a]], b) and _ordered(s, a):
				return [a, n, b]
	for src in ["w", "r"]:
		for b in 7:
			if top(s, src) >= 0 and fits_col(s, top(s, src), b):
				return [src, 1, b]
	# Colonnes visibles en désordre : descendre le paquet rangé du bout s'il libère une carte utile.
	for a in 7:
		var n := run_length(s, a)
		if n == 0 or n >= s.cols[a].size():
			continue
		var under: int = s.cols[a][-n - 1]
		for b in 7:
			if a != b and not s.cols[b].is_empty() and fits_col(s, s.cols[a][-n], b) and (fits_found(s, under) or n == s.cols[a].size() - s.down[a]):
				return [a, n, b]
	if rules.extra == "cell" and s.cell < 0:
		for a in 7:
			if top(s, a) >= 0 and s.cols[a].size() - s.down[a] > 1 and fits_found(s, s.cols[a][-2]):
				return [a, 1, "r"]
	return []

## Longueur du paquet déplaçable d'un bloc au bout d'une colonne.
func run_length(s: Dictionary, c: int) -> int:
	var col: Array = s.cols[c]
	if col.is_empty() or locked(s, c):
		return 0
	var n := 1
	while n < col.size() - s.down[c]:
		var low: int = col[-n]
		var up: int = col[-n - 1]
		if up % 13 != low % 13 + 1 or (rules.game == "suit" and up / 13 != low / 13) or (rules.game == "color" and is_red(up) == is_red(low)):
			break
		n += 1
	return n

func _ordered(s: Dictionary, c: int) -> bool:
	return run_length(s, c) == s.cols[c].size() - s.down[c]

func _king_waits(s: Dictionary) -> bool:
	if top(s, "w") >= 0 and s.waste[-1] % 13 == 12:
		return true
	for c in 7:
		if s.down[c] > 0 and s.cols[c][s.down[c]] % 13 == 12:
			return true
	return false

## Golf : la plus longue suite qu'on peut voir d'avance.
func _simple_golf(s: Dictionary) -> Array:
	var ends: Array = []
	for c in 7:
		ends.append(s.cols[c].size() if top(s, c) >= 0 else 0)
	var best := [0, null]
	for src: Variant in ["r", 6, 5, 4, 3, 2, 1, 0]:
		if top(s, src) >= 0 and near(top(s, src), top(s, "w")):
			var n := _golf_chain(s, ends, top(s, src), src, 6)
			if n > best[0]:
				best = [n, src]
	if best[1] != null:
		return [best[1], 1, "w"]
	if rules.extra == "cell" and s.cell < 0:
		for c in 7:
			if top(s, c) >= 0 and s.cols[c].size() - 1 > s.down[c] and near(s.cols[c][-2], top(s, "w")):
				return [c, 1, "r"]
	return []

func _golf_chain(s: Dictionary, ends: Array, card: int, src: Variant, depth: int) -> int:
	if depth == 0:
		return 1
	if src is int:
		ends[src] -= 1
	var best := 0
	for c in 7:
		if ends[c] > s.down[c] and near(s.cols[c][ends[c] - 1], card):
			best = maxi(best, _golf_chain(s, ends, s.cols[c][ends[c] - 1], c, depth - 1))
	if src is int:
		ends[src] += 1
	return best + 1

func _simple_pair(s: Dictionary) -> Array:
	var best: Array = []
	var score := 0
	for src: Variant in [0, 1, 2, 3, 4, 5, 6, "r", "w"]:
		if top(s, src) < 0:
			continue
		for to: Variant in targets(s, src, 1):
			if to is String and to == "r" and s.cell < 0:
				continue
			var v: int = 10 + (s.cols[src].size() if src is int else 0) + (s.cols[to].size() if to is int else 0)
			if v > score:
				score = v
				best = [src, 1, to]
	return best

func apply_move(s: Dictionary, m: Array) -> void:
	var cards := _take(s, m[0], m[1])
	var to: Variant = m[2]
	if rules.game == "thirteen" and not (to is String and (to == "f" or (to == "r" and s.cell < 0))):
		_take(s, to, 1)
		s.out += 2
	elif to is String:
		match to:
			"r":
				s.cell = cards[0]
			"w":
				s.waste.append(cards[0])
				s.out += 1
			"f":
				s.out += 1
				if builds():
					var suit: int = cards[0] / 13 if cards[0] < JOKER else s.found.find(s.found.min())
					if cards[0] >= JOKER or cards[0] % 13 == s.found[suit]:
						s.found[suit] = mini(13, s.found[suit] + 1)
	else:
		s.cols[to].append_array(cards)

## Enlève n cartes d'un endroit et retourne celle du dessous.
func _take(s: Dictionary, src: Variant, n: int) -> Array:
	if src is String and src == "r":
		var card: int = s.cell
		s.cell = -1
		return [card]
	var from: Array = s.waste if src is String else s.cols[src]
	var cards := from.slice(-n)
	from.resize(from.size() - n)
	if src is int and s.down[src] == from.size() and not from.is_empty():
		s.down[src] -= 1
	return cards

func draw_card(s: Dictionary) -> void:
	if s.stock.is_empty():
		s.stock = s.waste
		s.stock.reverse()
		s.waste = []
		if rules.game == "golf" and not s.stock.is_empty():
			s.waste.append(s.stock.pop_back())
		return
	for k in 3 if rules.stock == "three" else 1:
		if not s.stock.is_empty():
			s.waste.append(s.stock.pop_back())

## Cartes sorties par un jeu simple, avec trois passages de pioche sans rien trouver au plus.
func _simple_play(s: Dictionary) -> int:
	var idle := 0
	var turns := 0
	while idle <= s.stock.size() + s.waste.size() + 3 and turns < 260:
		turns += 1
		var m := simple_move(s)
		if m.is_empty():
			draw_card(s)
			idle += 1
		else:
			apply_move(s, m)
			idle = 0 if not (m[2] is String and m[2] == "r") else idle
	return s.out

func _slot(i: int) -> Vector2:
	return Vector2(X0 + i * STEP, Y_TOP)

func card_pos(c: int, i: int) -> Vector2:
	var down: int = table.down[c]
	var up: int = table.cols[c].size() - down
	var gap := minf(28.0, (530.0 - Y_COL - CH - down * 9.0) / maxf(1.0, up - 1))
	return Vector2(X0 + c * STEP, Y_COL + minf(i, down) * 9.0 + maxf(0.0, i - down) * gap)

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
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
		Sfx.play("card")
		if table.stock.is_empty() and rules.stock == "pass":
			round_time = maxf(1.0, round_time - PASS_COST)
			fx.popup(_slot(0) + Vector2(CW / 2, CH), "-%d s" % PASS_COST, Color("ff7a6a"), 20)
			Sfx.play("error")
		draw_card(table)
		return
	if Rect2(_slot(1), Vector2(CW, CH)).has_point(p) and not table.waste.is_empty() and rules.game != "golf":
		drag = {"from": "w", "n": 1, "origin": _slot(1)}
	if Rect2(_slot(2), Vector2(CW, CH)).has_point(p) and table.cell >= 0:
		drag = {"from": "r", "n": 1, "origin": _slot(2)}
	for c in 7:
		var col: Array = table.cols[c]
		for i in range(col.size() - 1, table.down[c] - 1, -1):
			if drag.is_empty() and not locked(table, c) and Rect2(card_pos(c, i), Vector2(CW, CH)).has_point(p):
				# On prend la carte touchée et ce qui la couvre ; au golf et aux paires, seulement celle du bout.
				var n := col.size() - i
				if n == 1 or (builds() and n <= run_length(table, c)):
					drag = {"from": c, "n": n, "origin": card_pos(c, i)}
				else:
					Sfx.play("error")
					return
	if not drag.is_empty():
		Sfx.play("card")
		drag.merge({"start": p, "at": p, "moved": false})

func _held() -> Array:
	if drag.is_empty():
		return []
	return [table.cell] if is_same(drag.from, "r") else (table.waste if drag.from is String else table.cols[drag.from]).slice(-drag.n)

## Là où il faut lâcher une carte pour l'arrivée m.
func target_rect(m: Variant) -> Rect2:
	if m is String:
		if m == "f":
			return Rect2(_slot(3), Vector2(STEP * 4, CH))
		return Rect2(_slot(1 if m == "w" else 2), Vector2(CW, CH))
	return Rect2(Vector2(X0 + m * STEP, Y_COL), Vector2(CW, 530 - Y_COL))

func _release(p: Vector2) -> void:
	var card: int = _held()[0]
	var moves := targets(table, drag.from, drag.n)
	if drag.moved:
		var mid: Vector2 = drag.origin + p - drag.start + Vector2(CW, CH) / 2
		moves = moves.filter(func(m: Variant) -> bool: return target_rect(m).grow(24).has_point(mid))
	else:
		moves = moves.filter(func(m: Variant) -> bool: return not (is_same(m, "r") and table.cell < 0))  # ranger une carte se fait en la glissant
	if moves.is_empty():
		Sfx.play("error")
		bad_t = 0.25
		drag = {}
		return
	flash[card] = 0.4
	Sfx.play("card_place")
	var before: int = table.out
	apply_move(table, [drag.from, drag.n, moves[0]])
	drag = {}
	if table.out > before:
		var at := target_rect(moves[0]).get_center() if moves[0] is String and moves[0] == "w" else _slot(3 + mini(card / 13, 3)) + Vector2(CW, CH) / 2
		GameManager.add_score(15 * (table.out - before))
		fx.burst(at, Color("ffe66b"), 16)
		fx.popup(at + Vector2(0, CH / 2), "+%d" % (15 * (table.out - before)))
		if before < LOCK_AT and table.out >= LOCK_AT and lock >= 0:
			Sfx.play("door")
			fx.burst(Vector2(X0 + lock * STEP + CW / 2, Y_COL + 60), Color("ffd34d"), 24)
	if table.out >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

func _card(p: Vector2, card: int) -> void:
	if flash.has(card):
		Art.glow(self, p + Vector2(CW, CH) / 2, CH * 0.95, Color(1, 0.9, 0.3, flash[card] * 2.5))
	draw_rect(Rect2(p + Vector2(2, 3), Vector2(CW, CH)).grow(-1), Color(0, 0, 0, 0.25))
	if card >= JOKER:
		Art.panel(self, Rect2(p, Vector2(CW, CH)), Color("fff6e0"), Color("b040d0"), 7, 3, 0)
		var m := p + Vector2(CW / 2, 52)
		for k in [-1, 0, 1]:
			draw_colored_polygon([m + Vector2(k * 14 - 12, 0), m + Vector2(k * 14 + 12, 0), m + Vector2(k * 24, -30 + absi(k) * 8)], Color("d03a8a") if k else Color("4a6cf0"))
			draw_circle(m + Vector2(k * 24, -32 + absi(k) * 8), 5, Color("ffc830"))
		draw_circle(m + Vector2(0, 12), 16, Color("ffd9b0"))
		for x in [-6, 6]:
			draw_circle(m + Vector2(x, 9), 2.5, Color("30203a"))
		draw_arc(m + Vector2(0, 12), 9, 0.3, PI - 0.3, 12, Color("c02a3a"), 3.0)
		UiTheme.text(self, p + Vector2(CW / 2, CH - 10), "JOKER", 11, Color("ffd0ff"), 0)
		return
	Sprites.draw(self, ART + "card%s%s.png" % [SUITS[card / 13], RANKS[card % 13]], Rect2(p, Vector2(CW, CH)))

func _back(p: Vector2) -> void:
	Sprites.draw(self, ART + "back.png", Rect2(p, Vector2(CW, CH)))

## Rappel de la règle à la place des quatre piles : suite au golf, total de 13 pour les paires.
func _draw_goal_hint(fr: bool) -> void:
	var box := Rect2(_slot(3), Vector2(STEP * 4 - 14, CH))
	Art.panel(self, box, Color(0, 0, 0, 0.28), Color(1, 1, 1, 0.3), 10, 2, 0)
	var at := box.get_center()
	if rules.game == "golf":
		var v: int = top(table, "w") % 13
		var names := [RANKS[posmod(v - 1, 13)], RANKS[v], RANKS[(v + 1) % 13]] if top(table, "w") < JOKER else ["?", "JOKER", "?"]
		UiTheme.text(self, at + Vector2(0, -14), "POSE SUR LA PILE" if fr else "PLAY ON THE PILE", 12, Color("ffe9c4"), 0)
		UiTheme.text(self, at + Vector2(0, 32), "%s < %s > %s" % names, 24, Color("ffe66b"), 0)
	else:
		UiTheme.text(self, at + Vector2(0, -28), "TOTAL 13", 20, Color("ffe66b"), 0)
		UiTheme.text(self, at + Vector2(0, 4), "A+Q 2+J 3+10", 14, Color.WHITE, 0)
		UiTheme.text(self, at + Vector2(0, 32), "4+9 5+8 6+7 K", 14, Color.WHITE, 0)

func _help(fr: bool) -> Array:
	match rules.game:
		"golf":
			return ["Touche une carte", "du bas qui suit", "ou précède la", "pile éclairée.", "", "Roi et as se", "suivent aussi.", "", "Bloqué ? Pioche."] if fr else ["Tap a bottom", "card one above", "or below the", "glowing pile.", "", "King and ace", "also connect.", "", "Stuck? Draw."]
		"thirteen":
			return ["Touche une carte", "du bas : elle", "part avec une", "autre qui", "complète 13.", "", "Glisse-la pour", "choisir.", "Roi : tout seul."] if fr else ["Tap a bottom", "card: it leaves", "with another", "that makes 13.", "", "Drag to choose", "the pair.", "", "Kings go alone."]
	var how: Array = {"color": ["rouge sur noir.", "black."], "suit": ["même famille.", "same suit."], "any": ["peu importe.", "any suit."]}[rules.game]
	return ["Colonnes : on", "descend,", how[0], "", "Roi (K) sur", "colonne vide.", "", "En haut : de", "l'as (A) au roi."] if fr else ["Columns: going", "down, red on" if rules.game == "color" else "down,", how[1], "", "King (K) on an", "empty column.", "", "On top: from", "ace to king."]

func _place_mark(p: Vector2) -> void:
	Art.panel(self, Rect2(p, Vector2(CW, CH)), Color(0, 0, 0, 0.18), Color(1, 1, 1, 0.25), 8, 2, 0)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.gradient(self, Rect2(0, 0, 960, 540), Color("1f7a48"), Color("0f4a2c"))
	for i in 220:  # grain du feutre
		draw_rect(Rect2(fposmod(i * 137.5, 960), fposmod(i * 91.3, 540), 9, 1), Color(1, 1, 1, 0.045))
	Art.vignette(self, 0.55)
	for i in [0, 1, 3, 4, 5, 6] if builds() else [0, 1]:
		_place_mark(_slot(i))
	var held := _held()
	if not table.stock.is_empty():
		for k in mini(3, table.stock.size()):
			_back(_slot(0) + Vector2(2 - k, -2 * k))
		UiTheme.text(self, _slot(0) + Vector2(CW / 2, CH / 2 + 4), str(table.stock.size()), 16, Color.WHITE, 0)
	else:
		draw_arc(_slot(0) + Vector2(CW, CH) / 2, 20, -1.0, 4.0, 24, Color(1, 1, 1, 0.7), 5.0, true)
		draw_colored_polygon(PackedVector2Array([_slot(0) + Vector2(CW / 2 + 22, 44), _slot(0) + Vector2(CW / 2 + 2, 42), _slot(0) + Vector2(CW / 2 + 14, 27)]), Color(1, 1, 1, 0.7))
	var w: int = table.waste.size() - (1 if not drag.is_empty() and drag.from is String else 0)
	if rules.game == "golf":
		Art.glow(self, _slot(1) + Vector2(CW, CH) / 2, 84, Color(1, 0.9, 0.4, 0.55))
	if w > 0:
		_card(_slot(1), table.waste[w - 1])
	if rules.extra == "cell":
		Art.panel(self, Rect2(_slot(2), Vector2(CW, CH)), Color(0.1, 0.3, 0.6, 0.35), Color("8fd0ff"), 8, 3, 0)
		if table.cell >= 0 and not is_same(drag.get("from"), "r"):
			_card(_slot(2), table.cell)
		else:
			UiTheme.text(self, _slot(2) + Vector2(CW / 2, CH / 2 + 4), "LIBRE" if fr else "FREE", 11, Color("c8e8ff"), 0)
	if not builds():
		_draw_goal_hint(fr)
	for s in 4 if builds() else 0:
		if table.found[s] > 0:
			_card(_slot(3 + s), s * 13 + table.found[s] - 1)
		else:
			Sprites.draw(self, ART + "card%sA.png" % SUITS[s], Rect2(_slot(3 + s), Vector2(CW, CH)), Color(1, 1, 1, 0.22))
	for c in 7:
		_place_mark(Vector2(X0 + c * STEP, Y_COL))
		var col: Array = table.cols[c]
		var n: int = col.size() - (drag.n if not drag.is_empty() and drag.from is int and drag.from == c else 0)
		for i in n:
			if i < table.down[c]:
				_back(card_pos(c, i))
			else:
				_card(card_pos(c, i), col[i])
		if locked(table, c):
			var at := Vector2(X0 + c * STEP + CW / 2, Y_COL + 74)
			draw_rect(Rect2(X0 + c * STEP, Y_COL, CW, card_pos(c, maxi(0, col.size() - 1)).y + CH - Y_COL), Color(0.05, 0.03, 0.1, 0.5))
			draw_arc(at + Vector2(0, -16), 15, PI, TAU, 20, Color("dfe6f0"), 7.0)
			Art.block(self, Rect2(at + Vector2(-24, -16), Vector2(48, 42)), Color("e0a62a"), 7, 6)
			UiTheme.text(self, at + Vector2(0, 12), str(LOCK_AT - table.out), 18, Color.WHITE, 0)
	Art.panel(self, Rect2(716, 14, 230, 512), Color(0.24, 0.12, 0.07, 0.92), Color("d9a45a"), 14, 4)
	Art.stat(self, Vector2(738, 54), "CARTES" if fr else "CARDS", "%d/%d" % [table.out, target])
	UiTheme.bar(self, Rect2(740, 106, 180, 14), float(table.out) / target, Color("6ee05a"))
	Art.stat(self, Vector2(738, 160), "TEMPS" if fr else "TIME", str(ceili(maxf(0.0, round_time))), Color("ff9080") if round_time < 30 else Color.WHITE)
	var help := _help(fr)
	for i in help.size():
		UiTheme.text(self, Vector2(738, 260 + i * 24), help[i], 12, Color("ffe9c4"))
	fx.draw(self)
	for i in held.size():
		_card(drag.origin + (drag.at - drag.start if drag.moved else Vector2.ZERO) + Vector2(0, i * 28), held[i])
	if bad_t > 0.0:
		draw_rect(Rect2(0, 0, 960, 540), Color(1, 0, 0, bad_t * 0.3))
