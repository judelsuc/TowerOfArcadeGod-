extends StyleBase

const INFO := {
	"title": "Snake",
	"stick4": true,
	"fr": "Flèches : tourner",
	"en": "Arrows: turn",
	"goal_fr": "Mange assez de pommes sans te cogner la tête.",
	"goal_en": "Eat enough apples without bumping your head.",
}
const RULES := {
	"edges": [["wall", "", ""], ["loop", "les bords se traversent", "edges wrap around"]],
	"yard": [["open", "", ""], ["bushes", "buissons", "bushes"], ["rooms", "quatre pièces", "four rooms"], ["stones", "chaque pomme laisse une pierre", "every apple leaves a stone"]],
	"food": [["one", "", ""], ["gold", "la pomme d'or, brève, vaut triple", "the brief golden apple counts triple"], ["mice", "des souris qui fuient", "mice that run away"], ["shrooms", "champignons : flèches à l'envers", "mushrooms flip your arrows"]],
	"body": [["grow", "", ""], ["flip", "ta queue devient ta tête", "your tail becomes your head"], ["hungry", "ventre vide : mange vite", "starving: eat fast"], ["cut", "te mordre te raccourcit", "biting yourself cuts you short"]],
	"foe": [["none", "", ""], ["rival", "serpent rival", "rival snake"], ["hawk", "gare au faucon", "beware of the hawk"]],
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 24
const ROWS := 16
const CELL := 30.0
const OX := (PW - COLS * CELL) / 2
const OY := (PH - ROWS * CELL) / 2
const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const NOWHERE := Vector2i(-99, -99)
const GOLD_STEPS := 34       # durée de la pomme d'or, en pas du serpent
const BELLY_STEPS := 62      # ce qu'une pomme permet de parcourir à jeun
const DIZZY := 5.0
const HAWK_EVERY := 32       # pas entre deux piqués
const HAWK_WARN := 9         # l'ombre se pose tant de pas avant les serres

var rules: Dictionary = {}
var body: Array = []
var dir := Vector2i(1, 0)
var queue: Array = []
var foods: Array = []        # cases des pommes ou des souris
var gold := NOWHERE
var gold_left := 0
var shrooms: Array = []
var blocks: Dictionary = {}  # buissons, murs et pierres
var score := 0
var target := 10
var acc := 0.0
var speed := 6.0
var steps := 0
var tail := Vector2i()     # case que la queue vient de quitter, pour glisser d'une case à l'autre
var belly := 1.0
var dizzy := 0.0
var wait := 0.0            # arrêt après un demi-tour, le temps de retrouver sa tête
var rival: Array = []
var rival_tail := Vector2i()
var rival_back := 0        # pas avant le retour du rival
var hawk := NOWHERE        # centre des 9 cases visées
var hawk_in := 0
var fx := Fx.new()
var clock := 0.0
var gulp := 1.0            # avancée de la pomme avalée le long du corps
var deco: Array = []       # [position, sorte, taille]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9292
	palette = data.params.get("palette", {})
	rules = data.params.rules
	target = data.params.get("sn_target", 10)
	if rules.food == "gold":
		target = int(target * 1.5)
	var y := 10 if rules.yard == "rooms" else 8   # face à une porte
	body = [Vector2i(3, y), Vector2i(2, y), Vector2i(1, y)]
	tail = Vector2i(0, y)
	for i in 46:
		deco.append([Vector2(rng.randf_range(0, PW), rng.randf_range(0, PH)), rng.randi_range(0, 3), rng.randf_range(0.7, 1.2)])
	_plant_yard()
	for i in 2 if rules.food == "mice" else 1:
		foods.append(_free_cell())
	if rules.food == "shrooms":
		for i in 7:
			shrooms.append(_free_cell())
	if rules.foe == "rival":
		_hatch()
	hawk_in = HAWK_EVERY

# ---------------------------------------------------------------- terrain

func _plant_yard() -> void:
	if rules.yard == "rooms":
		for x in COLS:
			if not (x in [5, 6, 17, 18]):
				blocks[Vector2i(x, 5)] = true
		for y in ROWS:
			if y != 5 and not (y in [2, 3, 10, 11]):
				blocks[Vector2i(12, y)] = true
	elif rules.yard == "bushes":
		while blocks.size() < 34:
			var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
			var d: Vector2i = DIRS[rng.randi_range(0, 3)]
			for i in rng.randi_range(1, 4):
				_block(c + d * i)

## Pose un obstacle s'il ne coupe pas le terrain et ne crée pas de cul-de-sac.
func _block(c: Vector2i) -> bool:
	if not inside(c) or not is_free(c) or absi(c.y - 8) < 2 and c.x < 22 and steps == 0 or away(c, body[0]) < 4:
		return false
	blocks[c] = true
	var ok := true
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := c + Vector2i(x, y)
			if inside(n) and not blocks.has(n):
				ok = ok and DIRS.filter(func(d: Vector2i) -> bool: return not blocks.has(next_cell(n, d)) and inside(next_cell(n, d))).size() >= 2
	if ok:
		var seen := {body[0]: true}
		var todo: Array = [body[0]]
		while todo:
			var q: Vector2i = todo.pop_back()
			for d: Vector2i in DIRS:
				var n := next_cell(q, d)
				if inside(n) and not blocks.has(n) and not seen.has(n):
					seen[n] = true
					todo.append(n)
		ok = seen.size() == COLS * ROWS - blocks.size()
	if not ok:
		blocks.erase(c)
	return ok

static func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS

func next_cell(c: Vector2i, d: Vector2i) -> Vector2i:
	var n := c + d
	return Vector2i(posmod(n.x, COLS), posmod(n.y, ROWS)) if rules.edges == "loop" else n

## Cases à parcourir entre deux cases, en passant par les bords si c'est permis.
func away(a: Vector2i, b: Vector2i) -> int:
	var d := (a - b).abs()
	return mini(d.x, COLS - d.x) + mini(d.y, ROWS - d.y) if rules.edges == "loop" else d.x + d.y

## Ce qui tue la tête : bord, obstacle, rival. Le corps est à part, car on peut parfois se mordre.
func deadly(c: Vector2i) -> bool:
	return not inside(c) or blocks.has(c) or rival.has(c)

func is_free(c: Vector2i) -> bool:
	return not deadly(c) and not body.has(c) and not foods.has(c) and not shrooms.has(c) and c != gold

func _free_cell() -> Vector2i:
	for i in 900:
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		if is_free(c) and away(c, body[0]) > 3 and (steps > 18 or c.y != body[0].y):
			return c
	return Vector2i(1, 1)

# ---------------------------------------------------------------- jeu

func _process(delta: float) -> void:
	clock += delta
	gulp = minf(1.0, gulp + delta * 1.6)
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	dizzy = maxf(0.0, dizzy - delta)
	for k in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
		if Input.is_action_just_pressed(k[0]) and queue.size() < 3:
			queue.append(-k[1] if dizzy > 0.0 else k[1])
			break
	if wait > 0.0:
		wait -= delta
		return
	acc += delta * speed
	while acc >= 1.0 and not finished and wait <= 0.0:
		acc -= 1.0
		_step()

func _die(where: Vector2i) -> void:
	finished = true
	acc = 1.0
	fx.burst(_center(Vector2(where)), Color("ffe27a"), 20)
	fx.shake(9.0)
	level_lost.emit()

func _step() -> void:
	steps += 1
	if not queue.is_empty():
		var nd: Vector2i = queue.pop_front()
		if nd != -dir:
			Sfx.play("tick")
			dir = nd
	var head := next_cell(body[0], dir)
	var bite := body.find(head)
	if deadly(head) or (bite >= 0 and rules.body != "cut"):
		_die(body[0])
		return
	if bite > 0:
		_lose_tail(bite)
	body.push_front(head)
	var meal := 1 if foods.has(head) else 3 if head == gold else 0
	if meal:
		_swallow(head, meal)
		if finished:
			return
	else:
		tail = body.pop_back()
	if shrooms.has(head):
		shrooms.erase(head)
		shrooms.append(_free_cell())
		dizzy = DIZZY
		Sfx.play("down")
		fx.burst(_center(Vector2(head)), Color("c77dff"), 16)
		fx.popup(_center(Vector2(head)) + Vector2(0, -18), "?!", Color("e2b0ff"), 22)
	if rules.body == "hungry":
		belly -= 1.0 / BELLY_STEPS
		if belly <= 0.0:
			_die(head)
			return
	if gold != NOWHERE:
		gold_left -= 1
		if gold_left <= 0:
			gold = NOWHERE
	elif rules.food == "gold" and steps % 26 == 0:
		gold = _free_cell()
		gold_left = GOLD_STEPS
		Sfx.play("gem")
	if rules.food == "mice":
		_mice()
	if rules.foe == "rival":
		_rival()
	elif rules.foe == "hawk":
		_hawk()

func _swallow(head: Vector2i, meal: int) -> void:
	score = mini(target, score + meal)
	gulp = 0.0
	belly = 1.0
	tail = body[-1]
	fx.burst(_center(Vector2(head)), Color("ff5a4a") if meal == 1 else Color("ffd84a"), 14)
	fx.popup(_center(Vector2(head)) + Vector2(0, -18), "+%d" % (meal * 30))
	GameManager.add_score(30 * meal)
	if score >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()
		return
	if head == gold:
		gold = NOWHERE
	else:
		foods.erase(head)
		foods.append(_free_cell())
	if rules.yard == "stones":
		for i in 40:
			var c := Vector2i(rng.randi_range(0, COLS - 1), rng.randi_range(0, ROWS - 1))
			if _block(c):
				fx.puff(_center(Vector2(c)))
				break
	if rules.body == "flip":
		body.reverse()
		var d: Vector2i = body[0] - body[1]
		dir = Vector2i(signi(d.x), signi(d.y)) if absi(d.x) + absi(d.y) == 1 else -Vector2i(signi(d.x), signi(d.y))
		tail = body[-1]
		acc = 0.0
		wait = 0.55
		queue.clear()
		Sfx.play("teleport")
		fx.ring(_center(Vector2(body[0])), Color("ffe27a"), 46.0)

## Le bout de queue coupé est perdu, avec ses pommes.
func _lose_tail(at: int) -> void:
	var lost := body.size() - at
	for i in range(at, body.size()):
		fx.burst(_center(Vector2(body[i])), Color("35c06b"), 5)
	body.resize(at)
	tail = body[-1]
	score = maxi(0, score - lost)
	Sfx.play("slice")
	fx.popup(_center(Vector2(body[0])) + Vector2(0, -22), "-%d" % lost, Color("ff9a94"), 20)

## Une souris sur deux pas s'écarte de la tête ; coincée, elle se fait prendre.
func _mice() -> void:
	for i in foods.size():
		if (steps + i) % 3 != 0:
			continue
		var from: Vector2i = foods[i]
		var best := from
		var far := away(from, body[0]) + (0 if away(from, body[0]) < 7 else 99)
		for d: Vector2i in DIRS:
			var n := next_cell(from, d)
			if is_free(n) and away(n, body[0]) > far:
				far = away(n, body[0])
				best = n
		if far >= 99 and steps % 2 == 0:
			var n := next_cell(from, DIRS[rng.randi_range(0, 3)])
			best = n if is_free(n) and n.y != body[0].y else from
		foods[i] = best

func _hatch() -> void:
	for y in [13, 2, 7, 10]:
		var all := range(5).map(func(i: int) -> Vector2i: return Vector2i(22 - i, y))
		if all.all(func(c: Vector2i) -> bool: return is_free(c) and away(c, body[0]) > 5):
			rival = all
			rival.reverse()
			rival_tail = rival[-1]
			return
	rival_back = 6

## Le rival va à la pomme la plus proche, un pas sur deux. S'il se cogne, il éclate et laisse deux pommes.
func _rival() -> void:
	if rival.is_empty():
		rival_back -= 1
		if rival_back <= 0:
			_hatch()
		return
	if steps % 2 or steps < 19:
		return
	var goal: Vector2i = foods[0]
	for f: Vector2i in foods + ([gold] if gold != NOWHERE else []):
		if away(f, rival[0]) < away(goal, rival[0]):
			goal = f
	var to := NOWHERE
	for d: Vector2i in DIRS:
		var n := next_cell(rival[0], d)
		if not deadly(n) and not body.has(n) and (to == NOWHERE or away(n, goal) < away(to, goal)):
			to = n
	if to == NOWHERE:
		for c: Vector2i in rival:
			fx.burst(_center(Vector2(c)), Color("ff8a3c"), 8)
		foods.append(rival[0])
		if foods.size() < 5:
			foods.append(rival[-1])
		rival.clear()
		rival_back = 30
		Sfx.play("vanish")
		return
	rival.push_front(to)
	rival_tail = rival.pop_back()
	if to == gold:
		gold = NOWHERE
	shrooms.erase(to)
	if foods.has(to):
		Sfx.play("pluck", 0.7)
		foods.erase(to)
		if foods.is_empty():
			foods.append(_free_cell())
		if rival.size() < 11:
			rival.append(rival_tail)

func in_claws(c: Vector2i) -> bool:
	return absi(c.x - hawk.x) < 2 and absi(c.y - hawk.y) < 2

func _hawk() -> void:
	hawk_in -= 1
	if hawk_in == HAWK_WARN:
		hawk = (body[0] + dir * 5).clamp(Vector2i(1, 1), Vector2i(COLS - 2, ROWS - 2))
		Sfx.play("flap")
	elif hawk_in <= 0:
		fx.shake(5.0)
		fx.puff(_center(Vector2(hawk)), Color(1, 1, 1, 0.7), 9)
		Sfx.play("swish")
		var hit := body.find_custom(func(c: Vector2i) -> bool: return in_claws(c))
		var at := hawk
		hawk = NOWHERE
		hawk_in = HAWK_EVERY
		if hit == 0:
			_die(at)
		elif hit > 0:
			_lose_tail(maxi(hit, body.size() - 2))

func _center(cell: Vector2) -> Vector2:
	return Vector2(OX, OY) + (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	draw_set_transform(fx.offset)
	Art.gradient(self, Rect2(-20, -20, PW + 40, PH + 40), Color("2f7d43"), Color("1b5a37"))
	for d in deco:
		_plant(d[0], d[1], d[2])
	# Pelouse tondue en damier, dans un cadre de bois.
	var yard := Rect2(OX, OY, COLS * CELL, ROWS * CELL)
	Art.panel(self, yard.grow(12), Color("8a5a34"), Color("5b3820"), 10, 3, 14)
	draw_rect(yard.grow(5), Color("6d4527"))
	if rules.edges == "loop":
		for i in range(0, 48):
			var on := (i + int(clock * 5.0)) % 4 < 2
			var c := Color("7df0ff", 0.9 if on else 0.25)
			draw_rect(Rect2(OX + i * 15.0, OY - 10, 15, 7), c)
			draw_rect(Rect2(OX + i * 15.0, OY + ROWS * CELL + 3, 15, 7), c)
			if i < 32:
				draw_rect(Rect2(OX - 10, OY + i * 15.0, 7, 15), c)
				draw_rect(Rect2(OX + COLS * CELL + 3, OY + i * 15.0, 7, 15), c)
	draw_rect(yard, Color("9bd45a"))
	for y in ROWS:
		for x in COLS:
			if (x + y) % 2 == 0:
				draw_rect(Rect2(OX + x * CELL, OY + y * CELL, CELL, CELL), Color("8fca50"))
	draw_rect(Rect2(OX, OY, COLS * CELL, 7), Color(0, 0.15, 0, 0.18))
	draw_rect(Rect2(OX, OY, 5, ROWS * CELL), Color(0, 0.15, 0, 0.12))
	for c: Vector2i in blocks:
		_obstacle(_center(Vector2(c)), c)
	for c: Vector2i in shrooms:
		_shroom(_center(Vector2(c)))
	for c: Vector2i in foods:
		if rules.food == "mice":
			_mouse(_center(Vector2(c)), signf(c.x - body[0].x + 0.1))
		else:
			_apple(_center(Vector2(c)) + Vector2(0, sin(clock * 4.0) * 1.5))
	if gold != NOWHERE and (gold_left > 10 or fmod(clock, 0.3) < 0.18):
		Art.glow(self, _center(Vector2(gold)), 34.0, Color(1, 0.9, 0.3, 0.8))
		_apple(_center(Vector2(gold)) + Vector2(0, sin(clock * 9.0) * 2.5), 1.1, Color("f0b41e"))
		draw_arc(_center(Vector2(gold)), 20.0, -PI / 2, -PI / 2 + TAU * gold_left / GOLD_STEPS, 24, Color.WHITE, 3.0)
	if hawk != NOWHERE:
		var r := Rect2(OX + (hawk.x - 1) * CELL, OY + (hawk.y - 1) * CELL, CELL * 3, CELL * 3)
		draw_rect(r, Color(0.9, 0.1, 0.05, 0.22 + 0.12 * sin(clock * 16.0)))
		draw_rect(r, Color("ff5a3c"), false, 3.0)
	if not rival.is_empty():
		_snake(rival, rival_tail, clampf((acc + (steps % 2)) / 2.0, 0.0, 1.0), [Color("5a1f0c"), Color("ff9a3c"), Color("e8702a"), Color("ffb25e")])
	_snake(body, tail, clampf(acc, 0.0, 1.0), [Color("123d2a"), Color("35c06b"), Color("27a65a"), Color("4ad67d")] if dizzy <= 0.0 else [Color("3b1457"), Color("b06be0"), Color("8f4cc4"), Color("cf96ff")])
	if hawk != NOWHERE:
		_bird(_center(Vector2(hawk)) + Vector2(-1, -1) * (hawk_in - acc) * 24.0)
	fx.draw(self)
	Art.panel(self, Rect2(8, 14, 104, 44), Color(0.04, 0.12, 0.07, 0.85))
	if rules.food == "mice":
		_mouse(Vector2(34, 38), 1.0)
	else:
		_apple(Vector2(34, 38), 0.8)
	UiTheme.text(self, Vector2(54, 43), "%d/%d" % [score, target], 14)
	if rules.body == "hungry":
		UiTheme.bar(self, Rect2(12, 64, 94, 14), belly, Color("ffb02e") if belly > 0.35 else Color("ff5a4a"))
	if dizzy > 0.0:
		UiTheme.text(self, Vector2(PW / 2, 44), "← ? →", 24, Color("e2b0ff"), 0)
	draw_set_transform(Vector2.ZERO)

func _plant(p: Vector2, kind: int, k: float) -> void:
	if kind == 0:
		for a in 5:
			draw_circle(p + Vector2.from_angle(a * TAU / 5.0) * 4.5 * k, 3.4 * k, Color("ffd9ec"))
		draw_circle(p, 3.0 * k, Color("ffcf4a"))
	else:
		for a in 3:
			var tip := p + Vector2((a - 1) * 6.0, -13.0 + absf(a - 1) * 4.0) * k + Vector2(sin(clock * 1.5 + p.x) * 1.5, 0)
			draw_colored_polygon([p + Vector2(-2.5, 0) * k, tip, p + Vector2(2.5, 0) * k], Color("4aa85a"))

func _obstacle(p: Vector2, c: Vector2i) -> void:
	draw_circle(p + Vector2(3, 6), 15.0, Color(0, 0.12, 0, 0.22))
	if rules.yard == "rooms":
		Art.block(self, Rect2(p - Vector2(15, 15), Vector2(30, 30)), Color("b9805a") if (c.x + c.y) % 2 else Color("a9714d"), 4)
	elif rules.yard == "stones":
		for q in [[Vector2(0, 2), 14.0, "5c6470"], [Vector2(0, 1), 12.0, "98a2b0"], [Vector2(-3, -3), 6.0, "c3ccd6"]]:
			draw_circle(p + q[0], q[1], Color(q[2]))
	else:
		for pass_i in 3:
			for a in 5:
				var o := Vector2.from_angle(a * TAU / 5.0 + c.x) * 7.0
				draw_circle(p + o + Vector2(-1, -2) * pass_i, [9.5, 8.0, 4.0][pass_i], [Color("14502a"), Color("2b8a43"), Color("49b25a")][pass_i])

func _shroom(p: Vector2) -> void:
	draw_circle(p + Vector2(0, 9), 9.0, Color(0, 0.1, 0, 0.2))
	draw_circle(p + Vector2(0, -2), 12.5, Color("4b1d6b"))
	draw_circle(p + Vector2(0, -3), 11.0, Color("a84fe0"))
	draw_rect(Rect2(p + Vector2(-13, 2), Vector2(26, 10)), Color("9bd45a"))
	draw_rect(Rect2(p + Vector2(-12, 1), Vector2(24, 2)), Color("4b1d6b"))
	draw_rect(Rect2(p + Vector2(-5, 2), Vector2(10, 9)), Color("f4e6d8"))
	for q in [Vector2(-5, -6), Vector2(4, -8), Vector2(6, -2)]:
		draw_circle(p + q, 2.4, Color.WHITE)

func _mouse(p: Vector2, side: float) -> void:
	var hop := absf(sin(clock * 10.0)) * 2.0
	draw_circle(p + Vector2(0, 8), 9.0, Color(0, 0.1, 0, 0.2))
	p.y -= hop
	draw_polyline([p + Vector2(-9 * side, 3), p + Vector2(-16 * side, 1 + hop), p + Vector2(-20 * side, -4)], Color("f0a0b0"), 2.5, true)
	draw_circle(p + Vector2(-2 * side, 1), 10.0, Color("4a4f5e"))
	draw_circle(p + Vector2(7 * side, -1), 7.5, Color("4a4f5e"))
	draw_circle(p + Vector2(-2 * side, 1), 8.5, Color("c5cbd8"))
	draw_circle(p + Vector2(7 * side, -1), 6.0, Color("c5cbd8"))
	draw_circle(p + Vector2(3 * side, -8), 5.0, Color("4a4f5e"))
	draw_circle(p + Vector2(3 * side, -8), 3.5, Color("f0a0b0"))
	draw_circle(p + Vector2(9 * side, -3), 1.7, Color("14201a"))
	draw_circle(p + Vector2(13.5 * side, 0), 1.9, Color("f0728a"))

func _bird(p: Vector2) -> void:
	var up := 0.35 + 0.25 * sin(clock * 12.0)
	for pass_i in 2:
		var q := p + (Vector2(10, 16) if pass_i == 0 else Vector2.ZERO)
		for s in [-1.0, 1.0]:
			var wing := PackedVector2Array([q + Vector2(6 * s, -10), q + Vector2(34 * s, -24 - 20 * up), q + Vector2(62 * s, -6 - 26 * up), q + Vector2(40 * s, 2), q + Vector2(8 * s, 14)])
			draw_colored_polygon(wing, Color("6b4226") if pass_i else Color(0, 0.05, 0, 0.3))
			if pass_i:
				draw_polyline(wing, Color("3a2212"), 2.5, true)
		draw_circle(q, 15.0, Color("8a5a34") if pass_i else Color(0, 0.05, 0, 0.3))
	draw_circle(p + Vector2(9, 9), 9.0, Color("f4ead8"))
	draw_colored_polygon([p + Vector2(13, 8), p + Vector2(24, 20), p + Vector2(8, 17)], Color("ffb02e"))
	draw_circle(p + Vector2(12, 6), 2.2, Color("14201a"))

func _apple(p: Vector2, k := 1.0, skin := Color("e8333f")) -> void:
	draw_circle(p + Vector2(0, 9) * k, 8.0 * k, Color(0, 0.1, 0, 0.18))
	for q in [Vector2(-3.5, 0), Vector2(3.5, 0)]:
		draw_circle(p + q * k, 9.5 * k, skin.darkened(0.5))
	for q in [Vector2(-3.5, 0), Vector2(3.5, 0)]:
		draw_circle(p + q * k, 8.0 * k, skin)
	draw_circle(p + Vector2(-5, -3) * k, 2.6 * k, skin.lightened(0.5))
	draw_line(p + Vector2(0, -6) * k, p + Vector2(2, -13) * k, Color("5b3820"), 2.5 * k)
	draw_colored_polygon([p + Vector2(2, -10) * k, p + Vector2(7, -15) * k, p + Vector2(12, -11) * k, p + Vector2(7, -8) * k], Color("4fbf4a"))

## inks : contour, deux verts des anneaux, tête.
func _snake(cells: Array, last: Vector2i, t: float, inks: Array) -> void:
	# Chaque anneau glisse de la case du suivant vers la sienne. Les cases sont dépliées : un corps qui
	# traverse le bord continue tout droit, puis on le dessine aussi de l'autre côté.
	var pts: Array[Vector2] = []
	var at := Vector2(cells[0])
	for i in cells.size():
		var from: Vector2i = cells[i + 1] if i + 1 < cells.size() else last
		var d := Vector2(from - (cells[i] as Vector2i))
		if absf(d.x) > 1.0:
			d.x = -signf(d.x)
		if absf(d.y) > 1.0:
			d.y = -signf(d.y)
		pts.append(_center(at + d * (1.0 - t)))
		pts.append(_center(at + d))   # passe par le centre des cases : virages nets
		at += d
	pts.remove_at(pts.size() - 1)
	var yard := Rect2(OX, OY, COLS * CELL, ROWS * CELL).grow(3.0)
	for x in [-COLS, 0, COLS]:
		for y in [-ROWS, 0, ROWS]:
			if rules.edges == "loop" or (x == 0 and y == 0):
				_coil(pts, Vector2(x, y) * CELL, yard, inks, cells == body)

func _coil(from: Array[Vector2], shift: Vector2, yard: Rect2, inks: Array, me: bool) -> void:
	var pts: Array[Vector2] = []
	pts.assign(from.map(func(p: Vector2) -> Vector2: return p + shift))
	if not pts.any(func(p: Vector2) -> bool: return yard.has_point(p)):
		return
	var n := pts.size()
	for pass_id in 3:
		for i in range(n - 1, -1, -1):
			var k := float(i) / maxf(1.0, n - 1)
			var r := lerpf(12.5, 6.5, k * k)
			if me and gulp < 1.0:
				r += 4.0 * maxf(0.0, 1.0 - absf(k - gulp) * 6.0)
			var col: Color = inks[0]
			var p := pts[i]
			if not yard.has_point(p):
				continue
			if pass_id == 0:
				p += Vector2(3, 5)
				col = Color(0, 0.12, 0, 0.2)
			elif pass_id == 1:
				r += 2.5
			else:
				@warning_ignore("integer_division")
				col = inks[1] if (i / 2) % 2 == 0 else inks[2]
			if pass_id > 0 or i % 2 == 0:
				draw_circle(p, r, col)
			if i > 0 and pass_id > 0 and yard.has_point(pts[i - 1]):
				draw_line(p, pts[i - 1], col, r * 2.0)
	for i in range(1, n):
		if yard.has_point(pts[i]):
			draw_circle(pts[i] + Vector2(-3, -4), 2.4, Color(1, 1, 1, 0.28))
	var h := pts[0]
	if not yard.has_point(h):
		return
	var f := Vector2(dir) if me or n < 2 else pts[1].direction_to(h) if pts[1] != h else Vector2.RIGHT
	var side := f.orthogonal()
	if fmod(clock, 1.3) < 0.35 and not finished:
		var tip := h + f * 24.0
		draw_line(h + f * 12.0, tip, Color("e8333f"), 2.5)
		draw_line(tip, tip + (f + side) * 4.0, Color("e8333f"), 2.0)
		draw_line(tip, tip + (f - side) * 4.0, Color("e8333f"), 2.0)
	draw_circle(h + f * 2.0, 16.5, inks[0])
	draw_circle(h + f * 2.0, 14.0, inks[3])
	for sgn in [-1.0, 1.0]:
		var e: Vector2 = h + f * 5.0 + side * 7.0 * sgn
		draw_circle(e, 5.5, Color.WHITE)
		if me and finished and score < target:
			draw_line(e - Vector2(3, 3), e + Vector2(3, 3), Color("14201a"), 2.0)
			draw_line(e - Vector2(3, -3), e + Vector2(3, -3), Color("14201a"), 2.0)
		else:
			draw_circle(e + f * 1.8, 2.8, Color("14201a"))
