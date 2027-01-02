extends StyleBase
## Le mille-pattes du jardin. La variation choisit la bête, le potager, l'arme, les autres nuisibles et ce qui pousse.

const INFO := {
	"title": "Mille-Pattes Pressé",
	"title_en": "Hurried Millipede",
	"fr": "Flèches : bouger   Espace (maintenu) : tirer",
	"en": "Arrows: move   Space (hold): shoot",
	"goal_fr": "Détruis tous les segments. Chaque segment touché devient un champignon.",
	"goal_en": "Destroy every segment. Each segment hit turns into a mushroom.",
}
const RULES := {
	"beast": [["long", "", ""], ["litter", "une portée de petits", "a litter of little ones"], ["tail", "blindé sauf la queue", "armoured except its tail"], ["eater", "il mange et grandit", "it eats and grows"]],
	"field": [["wild", "", ""], ["maze", "champignons en labyrinthe", "a maze of mushrooms"], ["toxic", "champignons violets : il fonce", "purple mushrooms: it dives"], ["loop", "les bords se rejoignent", "the edges connect"]],
	"gun": [["dart", "", ""], ["pierce", "tir à travers les champignons", "darts fly through mushrooms"], ["vee", "double tir en biais", "two slanted shots"]],
	"pests": [["usual", "", ""], ["nest", "nid d'araignées", "spider nest"], ["fleas", "pluie de puces", "raining fleas"], ["wasps", "guêpes qui piquent", "diving wasps"]],
	"extra": [["none", "", ""], ["spray", "bidons à faire exploser", "cans to blow up"], ["flowers", "protège tes cinq fleurs", "protect your five flowers"]],
}
const BLAST := 88.0

const PW := 960.0
const PH := 540.0
const COLS := 32
const ROWS := 20
const CELL := 24.0
const OX := (PW - COLS * CELL) / 2
const OY := 44.0
const ZONE := 15  ## première rangée accessible au joueur
const DIR := "res://assets/sprites/centipede/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var shrooms := {}  ## cellule -> points de vie (1 à 4)
var cents: Array = []  ## {"cells", "prev", "dir", "v", "acc"} ; la tête est cells[0]
var bullets: Array = []
var spiders: Array = []
var fleas: Array = []
var wasps: Array = []     ## {"p","v","t"} ; t > 0 : elle vise encore
var wasp_t := 4.0
var rules: Dictionary = {}
var toxic := {}           ## champignons violets
var cans := {}
var can_t := 9.0
var flowers: Array = []   ## colonne, rangée, bouchées restantes
var bitten := {}
var fx := Fx.new()
var glow := Node2D.new()
var man := StickMan.new()
var pos := Vector2(PW / 2, OY + 18.5 * CELL)
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var spider_t := 6.0
var flea_t := 8.0
var wave := 0
var waves := 3
var speed := 8.0
var t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5858
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	add_child(glow)
	hits = data.params.get("player_hits", 3) + 1
	waves = 3 if data.params.get("cp_time", 90.0) < 100.0 else 4
	rules = data.params.rules
	if rules.field == "maze":
		_maze()
	else:
		for i in 34:
			shrooms[Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(2, ROWS - 3))] = 4
	if rules.field == "toxic":
		for c in shrooms:
			if rng.randf() < 0.4:
				toxic[c] = true
	if rules.extra == "spray":
		for i in 5:
			_add_can()
	elif rules.extra == "flowers":
		for i in 5:
			flowers.append(Vector3i(3 + i * 6 + rng.randi_range(0, 2), rng.randi_range(ZONE + 1, ROWS - 2), 4))
		for c in flowers:
			shrooms.erase(Vector2i(c.x, c.y))
	_spawn_wave()

## Trois plans de labyrinthe : colonnes, diagonales ou chicanes, avec des trous au hasard.
func _maze() -> void:
	var plan := rng.randi_range(0, 2)
	var shift := rng.randi_range(0, 4)
	for y in range(2, ZONE):
		for x in range(1, COLS - 1):
			var on := false
			match plan:
				0: on = (x + shift) % 5 == 0 and (y + x / 5) % 5 != 0
				1: on = (x + y + shift) % 7 == 0 and y % 5 != 2
				2: on = y % 3 == 0 and (x + (y / 3) * 6) % 12 > 3
			if on and rng.randf() < 0.9:
				shrooms[Vector2i(x, y)] = 2

func _add_can() -> void:
	var c := Vector2i(rng.randi_range(2, COLS - 3), rng.randi_range(3, ZONE - 3))
	shrooms.erase(c)
	cans[c] = true

func _spawn_wave() -> void:
	wave += 1
	speed = 6.5 + wave * 1.2
	if rules.beast == "litter":
		for i in 3 + wave:
			var small: Array = []
			for k in 3:
				small.append(Vector2i(3 + i * 27 / (2 + wave), -k - (i % 2) * 2))
			cents.append(_cent(small, 1 if i % 2 else -1))
		return
	var n := 9 + wave if rules.beast != "tail" else 6 + wave
	var cells: Array = []
	for i in n:
		cells.append(Vector2i(COLS / 2, -i))
	cents.append(_cent(cells, 1 if wave % 2 else -1))
	for i in (wave - 1 if rules.beast != "tail" else 0):
		cents.append(_cent([Vector2i(4 + i * 10, -2)], 1))

func _cent(cells: Array, dir: int) -> Dictionary:
	return {"cells": cells, "prev": cells.duplicate(), "dir": dir, "v": 1, "acc": 0.0, "dive": false}

func center(c: Vector2) -> Vector2:
	return Vector2(OX + (c.x + 0.5) * CELL, OY + (c.y + 0.5) * CELL)

func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - OX) / CELL), floori((p.y - OY) / CELL))

## Position affichée d'un segment, entre deux cases.
func seg_pos(cp: Dictionary, i: int) -> Vector2:
	if absi(cp.prev[i].x - cp.cells[i].x) > 1:
		return center(Vector2(cp.cells[i]))  # passe d'un bord à l'autre
	return center(Vector2(cp.prev[i]).lerp(Vector2(cp.cells[i]), cp.acc))

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	queue_redraw()
	glow.queue_redraw()
	man.update(delta)
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	_move_player(delta)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and bullets.size() < (3 if rules.gun != "vee" else 6):
		fire_cd = 0.15
		Sfx.play("laser", 1.2)
		for a in ([0.0] if rules.gun != "vee" else [-0.33, 0.33]):
			bullets.append({"p": pos + Vector2(0, -20), "v": Vector2(sin(a), -cos(a)) * 860.0})
	_step_bullets(delta)
	if rules.extra == "spray":
		can_t -= delta
		if can_t <= 0.0:
			can_t = 9.0
			if cans.size() < 5:
				_add_can()
	for cp in cents:
		cp.acc += delta * speed
		while cp.acc >= 1.0:
			cp.acc -= 1.0
			_move_cent(cp)
	_step_spiders(delta)
	_step_fleas(delta)
	if rules.pests == "wasps":
		_step_wasps(delta)
	_check_hit()
	_eat_flowers()
	if finished:
		return
	if cents.is_empty() and not finished:
		if wave >= waves:
			finished = true
			man.play("win")
			GameManager.add_score(120)
			level_won.emit()
		else:
			_spawn_wave()

func _move_player(delta: float) -> void:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized() * 270.0 * delta
	for step in [Vector2(v.x, 0), Vector2(0, v.y)]:
		var np: Vector2 = (pos + step).clamp(Vector2(OX + 10, OY + ZONE * CELL + 12), Vector2(PW - OX - 10, OY + ROWS * CELL - 18))
		var c := cell_of(np)
		if not shrooms.has(c) or c == cell_of(pos):
			pos = np
	man.play("walk" if v != Vector2.ZERO else "idle")
	if v.x != 0.0:
		man.facing = 1 if v.x > 0.0 else -1

func _step_bullets(delta: float) -> void:
	for b in bullets:
		# Deux demi-pas : une balle ne saute jamais par-dessus une case.
		for half in 2:
			b.p += b.v * delta / 2.0
			if b.p.y > OY and _bullet_hits(b.p):
				b.p.y = -99.0
				break
	bullets = bullets.filter(func(b): return b.p.y > OY and absf(b.p.x - PW / 2) < COLS * CELL / 2)

func _bullet_hits(b: Vector2) -> bool:
	for cp in cents:
		for i in cp.cells.size():
			if absf(seg_pos(cp, i).x - b.x) < 14 and absf(seg_pos(cp, i).y - b.y) < 13:
				if rules.beast == "tail" and i < cp.cells.size() - 1:
					Sfx.play("metal", 1.2, -6.0)
					fx.burst(b, Color("dfe8f4"), 4, 120, 3)
				else:
					_split(cp, i)
				return true
	for q in spiders + fleas + wasps:
		if q.p.distance_to(b) < 21:
			_squash(q)
			return true
	var c := cell_of(b)
	if cans.has(c):
		_blast(c)
		return true
	if shrooms.has(c) and rules.gun != "pierce":
		shrooms[c] -= 1
		Sfx.play("tap")
		fx.burst(center(c), Color("ff8a7a"), 4, 90, 3)
		if shrooms[c] <= 0:
			shrooms.erase(c)
			toxic.erase(c)
			GameManager.add_score(1)
		return true
	return false

func _squash(q: Dictionary) -> void:
	var pts: int = 20 if q in spiders else 15
	_boom(q.p, Color("ff66cc") if q in spiders else Color("66ccff"))
	fx.popup(q.p, "+%d" % pts)
	GameManager.add_score(pts)
	spiders.erase(q)
	fleas.erase(q)
	wasps.erase(q)

## Un bidon d'insecticide explose : tout ce qui est autour disparaît, et le nuage passe les blindages.
func _blast(c: Vector2i) -> void:
	cans.erase(c)
	var at := center(c)
	fx.boom(at, 1.4)
	fx.ring(at, Color("a6ff7a"), BLAST)
	fx.shake(7.0)
	for q in spiders + fleas + wasps:
		if q.p.distance_to(at) < BLAST:
			_squash(q)
	for s in shrooms.keys():
		if center(s).distance_to(at) < BLAST:
			shrooms.erase(s)
			toxic.erase(s)
	for other in cans.keys():
		if center(other).distance_to(at) < BLAST:
			_blast(other)
	for cp in cents.duplicate():
		var parts: Array = []
		var run := -1
		for i in cp.cells.size() + 1:
			var out: bool = i < cp.cells.size() and seg_pos(cp, i).distance_to(at) >= BLAST
			if out and run < 0:
				run = i
			elif not out and run >= 0:
				parts.append([run, i])
				run = -1
			if not out and i < cp.cells.size():
				GameManager.add_score(5)
				fx.burst(seg_pos(cp, i), Color("66ff66"), 6, 160, 4)
		if parts.size() == 1 and parts[0] == [0, cp.cells.size()]:
			continue
		cents.erase(cp)
		for p in parts:
			var piece := _cent(cp.cells.slice(p[0], p[1]), cp.dir)
			piece.merge({"prev": cp.prev.slice(p[0], p[1]), "v": cp.v, "acc": cp.acc}, true)
			cents.append(piece)

func _eat_flowers() -> void:
	if flowers.is_empty():
		return
	for c in flowers.duplicate():
		var at := center(Vector2(c.x, c.y))
		var eater := Vector2i(c.x, c.y)
		if cents.any(func(cp): return cp.cells[0] == eater) or (spiders + fleas).any(func(q): return q.p.distance_to(at) < 15.0):
			if t - bitten.get(eater, -9.0) < 1.8:
				continue
			bitten[eater] = t
			flowers.erase(c)
			if c.z > 1:  # il en reste un bout
				flowers.append(Vector3i(c.x, c.y, c.z - 1))
			Sfx.play("error")
			fx.burst(at, Color("ff8ad0"), 12, 150, 4)
			fx.popup(at, "MIAM" if SaveSystem.lang == "fr" else "YUM", Color("ff8ad0"), 14)
	if flowers.is_empty():
		finished = true
		level_lost.emit()

func _split(cp: Dictionary, i: int) -> void:
	var c: Vector2i = cp.cells[i]
	_boom(seg_pos(cp, i), Color("66ff66"))
	# Chaque anneau détruit fait repousser la fleur la plus abîmée.
	var weak := -1
	for k in flowers.size():
		if flowers[k].z < 4 and (weak < 0 or flowers[k].z < flowers[weak].z):
			weak = k
	if weak >= 0:
		flowers[weak] += Vector3i(0, 0, 1)
	GameManager.add_score(10 if i == 0 else 5)
	fx.popup(seg_pos(cp, i), "+10" if i == 0 else "+5", Color("ffe66b"), 11)
	if c.y >= 0 and c.y < ROWS and c != cell_of(pos):
		shrooms[c] = 4 if rules.field != "maze" else 2
		if rules.field == "toxic" and rng.randf() < 0.3:
			toxic[c] = true
	cents.erase(cp)
	if i > 0:
		var head := _cent(cp.cells.slice(0, i), cp.dir)
		head.merge({"prev": cp.prev.slice(0, i), "v": cp.v, "acc": cp.acc}, true)
		cents.append(head)
	if i + 1 < cp.cells.size():
		var dx: int = signi(c.x - cp.cells[i + 1].x)
		var tail := _cent(cp.cells.slice(i + 1), dx if dx != 0 else -cp.dir)
		tail.merge({"prev": cp.prev.slice(i + 1), "v": cp.v, "acc": cp.acc}, true)
		cents.append(tail)

func _move_cent(cp: Dictionary) -> void:
	cp.prev = cp.cells.duplicate()
	var head: Vector2i = cp.cells[0]
	var nxt := head + Vector2i(cp.dir, 0)
	if rules.field == "loop" and head.y >= 0 and (nxt.x < 0 or nxt.x >= COLS):
		nxt = Vector2i(posmod(nxt.x, COLS), head.y + cp.v)
		if nxt.y >= ROWS or nxt.y < ZONE and cp.v < 0:
			cp.v = -cp.v
			nxt.y = head.y
		shrooms.erase(nxt)
		cp.cells.push_front(nxt)
		cp.cells.pop_back()
		return
	if cp.dive:
		nxt = head + Vector2i(0, 1)
		cp.dive = nxt.y < ROWS - 1
		shrooms.erase(nxt)
	elif head.y < 0:
		nxt = head + Vector2i(0, 1)
	elif nxt.x < 0 or nxt.x >= COLS or shrooms.has(nxt):
		if toxic.has(nxt) and shrooms.has(nxt):
			cp.dive = true
			cp.v = 1
			toxic.erase(nxt)
			Sfx.play("vanish", 0.7)
			fx.burst(center(nxt), Color("c65af0"), 10, 150, 4)
		if rules.beast == "eater" and shrooms.has(nxt) and cp.cells.size() in range(3, 12) and t - cp.get("fed", -9.0) > 2.0:
			cp.fed = t
			cp.cells.append(cp.cells.back())
			cp.prev.append(cp.cells.back())
			shrooms.erase(nxt)
			Sfx.play("chop", 1.3)
			fx.burst(center(nxt), Color("ff8a7a"), 6, 110, 3)
		# Obstacle : change de rangée et de sens. En bas, le mille-pattes remonte dans la zone du joueur.
		if head.y >= ROWS - 1:
			cp.v = -1
		elif head.y <= ZONE and cp.v < 0:
			cp.v = 1
		nxt = head + Vector2i(0, cp.v)
		cp.dir = -cp.dir
		shrooms.erase(nxt)
	cp.cells.push_front(nxt)
	cp.cells.pop_back()

func _step_spiders(delta: float) -> void:
	var nest: bool = rules.pests == "nest"
	if spiders.size() < (3 if nest else 1):
		spider_t -= delta
		if spider_t <= 0.0:
			spider_t = rng.randf_range(6.0, 10.0) * (0.4 if nest else 1.0)
			var side := 1 if rng.randf() < 0.5 else -1
			spiders.append({"p": Vector2(PW / 2 - side * (COLS * CELL / 2 - 5), OY + 16 * CELL), "vx": side * 90.0, "vy": 150.0, "cd": 0.5})
	for q in spiders:
		_step_spider(q, delta)
	spiders = spiders.filter(func(q): return absf(q.p.x - PW / 2) <= COLS * CELL / 2)

func _step_spider(spider: Dictionary, delta: float) -> void:
	spider.cd -= delta
	if spider.cd <= 0.0:
		spider.cd = rng.randf_range(0.3, 0.8)
		spider.vy = 150.0 if rng.randf() < 0.5 else -150.0
	spider.p += Vector2(spider.vx, spider.vy) * delta
	if spider.p.y < OY + 13 * CELL or spider.p.y > OY + ROWS * CELL - 14:
		spider.vy = 150.0 if spider.p.y < OY + 14 * CELL else -150.0
	shrooms.erase(cell_of(spider.p))

func _step_fleas(delta: float) -> void:
	var rain: bool = rules.pests == "fleas"
	if fleas.size() < (4 if rain else 1):
		flea_t -= delta
		if flea_t <= 0.0:
			flea_t = 7.0 if not rain else 1.5
			if rain or shrooms.keys().filter(func(c): return c.y >= ZONE - 2).size() < 6:
				fleas.append({"p": center(Vector2(rng.randi_range(1, COLS - 2), 0))})
	for flea in fleas:
		var before := cell_of(flea.p)
		flea.p.y += (230.0 if not rain else 190.0) * delta
		var c := cell_of(flea.p)
		if c != before and c.y < ROWS - 2 and rng.randf() < (0.35 if not rain else 0.1) and not shrooms.has(before) and not flowers.any(func(w): return Vector2i(w.x, w.y) == before):
			shrooms[before] = 4
	fleas = fleas.filter(func(q): return q.p.y < OY + ROWS * CELL)

## La guêpe descend en vrombissant, s'arrête pour viser, puis pique droit sur le joueur.
func _step_wasps(delta: float) -> void:
	wasp_t -= delta
	if wasp_t <= 0.0 and wasps.size() < 2:
		wasp_t = rng.randf_range(2.6, 4.2)
		wasps.append({"p": Vector2(rng.randf_range(OX + 40, PW - OX - 40), OY), "v": Vector2.ZERO, "t": 1.9})
	for q in wasps:
		q.t -= delta
		if q.t > 0.6:
			q.p += Vector2(cos(t * 3.0 + q.p.y * 0.02) * 120.0, 130.0) * delta
		elif q.t > 0.0:
			q.v = (pos - q.p).normalized() * 330.0
		else:
			q.p += q.v * delta
	wasps = wasps.filter(func(q): return q.p.y < PH and absf(q.p.x - PW / 2) < COLS * CELL / 2 + 20)

func _check_hit() -> void:
	if invuln > 0.0:
		return
	var hit: bool = spiders.any(func(q): return q.p.distance_to(pos) < 23) or (fleas + wasps).any(func(q): return q.p.distance_to(pos) < 20)
	for cp in cents:
		for i in cp.cells.size():
			hit = hit or seg_pos(cp, i).distance_to(pos) < 17
	if not hit:
		return
	hits -= 1
	invuln = 2.5
	spiders = spiders.filter(func(q): return q.p.distance_to(pos) > 60)
	_boom(pos, Color("ffee66"))
	fx.shake(10.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2, c: Color) -> void:
	Sfx.play("boom", 1.4, -4.0)
	fx.burst(p, c, 14, 190, 5, 200)
	fx.ring(p, c.lightened(0.5), 26)

const INK := Color("2c2a3c")

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, rot := 0.0, on: CanvasItem = self) -> void:
	on.draw_set_transform(p, rot)
	on.draw_texture_rect(Sprites.tex(DIR + name + ".png"), Rect2(-size / 2, size), false, col)
	on.draw_set_transform(Vector2.ZERO)

## Rond cerné et ombré, dans le style des sprites.
func _ball(p: Vector2, r: float, c: Color) -> void:
	draw_circle(p, r + 2.5, INK)
	draw_circle(p, r, c.darkened(0.22))
	draw_circle(p + Vector2(-0.5, -1.5), r - 1.8, c)
	draw_circle(p + Vector2(-r * 0.3, -r * 0.42), r * 0.3, c.lightened(0.5))

func _leg(a: Vector2, b: Vector2, c: Vector2, col: Color, w: float) -> void:
	draw_polyline(PackedVector2Array([a, b, c]), INK, w + 3.0, true)
	draw_polyline(PackedVector2Array([a, b, c]), col, w, true)

func _garden() -> void:
	var night := Color(0.30, 0.42, 0.56)
	for y in 9:
		for x in 15:
			draw_texture_rect(Sprites.tex(DIR + ("tileGrass1" if (x * 5 + y * 3) % 4 else "tileGrass2") + ".png"), Rect2(x * 64 - 4, y * 64 - 10, 64, 64), false, night)
	# Herbes éparses, plus claires près du joueur.
	for i in 90:
		var p := Vector2(fposmod(sin(i * 12.9898) * 43758.5, COLS * CELL) + OX, fposmod(sin(i * 78.233) * 24634.6, ROWS * CELL) + OY)
		_spr("grass" if i % 5 else "grass_purple", p, Vector2(40, 40), Color(0.42, 0.56, 0.66, 0.8))
	draw_rect(Rect2(OX, OY + ZONE * CELL, COLS * CELL, (ROWS - ZONE) * CELL), Color(0.55, 0.9, 0.7, 0.09))
	for i in 33:
		_spr("grass", Vector2(OX + i * 24.0, OY + ZONE * CELL - 9), Vector2(34, 34), Color(0.55, 0.75, 0.75, 0.55))
	# Haies de chaque côté.
	for k in 2:
		for i in 15:
			for j in 2:
				var x := 26.0 + j * 42.0 + (i % 2) * 10.0
				var sway := sin(t * 1.2 + i * 0.8 + j) * 1.5
				_spr("bush" if (i + j) % 6 else "rock", Vector2((x if k == 0 else PW - x) + sway, i * 40.0 + 2), Vector2(82, 82), Color(0.34 + j * 0.1, 0.5 + j * 0.1, 0.62 + j * 0.06))

func _draw() -> void:
	draw_set_transform(fx.offset)
	_garden()
	for c in shrooms:
		var k: float = shrooms[c] / 4.0
		var p := center(c)
		draw_circle(p + Vector2(0, 8), 8, Color(0, 0, 0, 0.25))
		# Rétrécit et brunit à chaque tir reçu.
		var s := 64.0 * (0.6 + 0.4 * k)
		_spr("mushroom_red" if k > 0.5 else "mushroom_brown", p + Vector2(0, 11 - s * 0.5), Vector2(s, s), Color.WHITE if not toxic.has(c) else Color(0.55, 0.45, 1.6))
		if toxic.has(c):
			draw_circle(p + Vector2(sin(t * 3.0 + c.x) * 6.0, -12 - fmod(t * 12.0 + c.y * 5, 12.0)), 2.5, Color("d88aff"))
	for c in cans:
		var p := center(c)
		draw_rect(Rect2(p - Vector2(10, 11), Vector2(20, 24)), INK)
		draw_rect(Rect2(p - Vector2(8, 9), Vector2(16, 20)), Color("5fd84e") if fmod(t, 1.0) < 0.8 else Color("c8ff8a"))
		draw_rect(Rect2(p - Vector2(8, 3), Vector2(16, 8)), Color("fff6c0"))
		draw_line(p + Vector2(-4, 4), p + Vector2(4, -2), Color("e0322e"), 3.0)
		draw_line(p + Vector2(-4, -2), p + Vector2(4, 4), Color("e0322e"), 3.0)
		draw_rect(Rect2(p - Vector2(4, 16), Vector2(8, 6)), INK)
	for c in flowers:
		var p := center(Vector2(c.x, c.y)) + Vector2(0, -4)
		draw_line(p, p + Vector2(0, 15), INK, 6.0)
		draw_line(p, p + Vector2(0, 14), Color("5fd84e"), 3.0)
		for i in c.z * 2:
			_ball(p + Vector2.from_angle(i * TAU / 6.0 + sin(t * 2.0 + c.x) * 0.2) * 8.0, 4.5, Color("ff8ad0"))
		_ball(p, 4.5, Color("ffe04a"))
	for cp in cents:
		for i in range(cp.cells.size() - 1, -1, -1):
			var p := seg_pos(cp, i)
			if p.y < OY - 14:
				continue
			var w := sin(t * 18.0 + i * 1.3) * 4.0
			for k in [-1, 1]:
				_leg(p + Vector2(k * 6, 4), p + Vector2(k * 10, 9), p + Vector2(k * 11 + w * k, 14), Color("ffb347"), 2.0)
			p.y += sin(t * 14.0 - i * 0.9) * 1.5
			var skin := Color("ff5a4a") if i == 0 else (Color("5fd84e") if i % 2 else Color("a6e84a"))
			if rules.beast == "tail":
				skin = Color("7a8aa0") if i < cp.cells.size() - 1 else (Color("ff5ab0") if fmod(t, 0.3) < 0.2 else Color("ffc0e0"))
			elif rules.beast == "eater" and i > 0:
				skin = Color("ffa03a") if i % 2 else Color("ffd05a")
			if cp.dive and i == 0:
				skin = Color("c65af0")
			_ball(p, 11.0 if rules.beast != "litter" else 9.5, skin)
			if i == 0:
				for k in [-1, 1]:
					_leg(p + Vector2(k * 4, -9), p + Vector2(k * 7, -15), p + Vector2(k * 10 + w * 0.4, -17), Color("ffb347"), 1.5)
					draw_circle(p + Vector2(k * 4.5 + cp.dir * 2, 0), 4.6, INK)
					draw_circle(p + Vector2(k * 4.5 + cp.dir * 2, 0), 3.6, Color.WHITE)
					draw_circle(p + Vector2(k * 4.5 + cp.dir * 3.4, 0.6), 1.8, INK)
	for s in spiders:
		var q: Vector2 = s.p
		for i in 4:
			for k in [-1, 1]:
				var lift := sin(t * 20 + i * 1.7) * 4.0
				_leg(q, q + Vector2(k * (14 + i), -16 + i * 8 + lift), q + Vector2(k * (22 + i % 2 * 3), -4 + i * 8 + lift), Color("b04ad8"), 2.5)
		_ball(q + Vector2(0, 2), 13.0, Color("c65af0"))
		for k in [-1, 1]:
			draw_circle(q + Vector2(k * 5, -1), 4.6, INK)
			draw_circle(q + Vector2(k * 5, -1), 3.7, Color("ffe04a"))
			draw_circle(q + Vector2(k * 4, 0), 1.7, INK)
		draw_polyline(PackedVector2Array([q + Vector2(-4, 8), q + Vector2(-2, 11), q + Vector2(0, 8), q + Vector2(2, 11), q + Vector2(4, 8)]), INK, 2.0)
	for q in fleas:
		_spr("fly_a" if fmod(t, 0.12) < 0.06 else "fly_b", q.p, Vector2(48, 48), Color.WHITE, 0.5)
	for q in wasps:
		var aim: bool = q.t <= 0.6 and q.t > 0.0
		if aim:
			draw_line(q.p, q.p + (pos - q.p) * 0.9, Color(1, 0.3, 0.2, 0.5), 2.0)
		_spr("fly_a" if fmod(t, 0.08) < 0.04 else "fly_b", q.p, Vector2(56, 56), Color(1.0, 0.85, 0.2) if not aim or fmod(t, 0.12) < 0.06 else Color(1, 0.3, 0.2), 0.0)
		for k in 2:
			draw_line(q.p + Vector2(-6, 2 + k * 5), q.p + Vector2(6, 2 + k * 5), INK, 2.5)
	if rules.field == "loop":
		for i in 12:
			for x in [OX - 4, PW - OX]:
				draw_rect(Rect2(x, OY + 8 + i * 40, 4, 22), Color(0.4, 1.0, 0.9, 0.4 + 0.3 * sin(t * 5.0 - i)))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		draw_set_transform(pos + fx.offset, 0.0, Vector2(0.46, 0.46))
		man.draw_on(self, Color("f4f6ff"), 8.0)
		draw_set_transform(fx.offset)
		# Sarbacane.
		draw_line(pos + Vector2(4, -6), pos + Vector2(4, -31), INK, 8.0)
		draw_line(pos + Vector2(4, -7), pos + Vector2(4, -30), Color("e0a050"), 4.5)
		draw_line(pos + Vector2(4, -26), pos + Vector2(4, -29), Color("ff5a4a"), 5.0)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0, 0, PW, 40), Color(0.05, 0.07, 0.14, 0.72))
	var left := 0
	for cp in cents:
		left += cp.cells.size()
	var fr := SaveSystem.lang == "fr"
	for i in hits:
		UiTheme.text(self, Vector2(20 + i * 28, 30), "♥", 20, Color("ff4a6a"))
	UiTheme.text(self, Vector2(480, 28), ("VAGUE %d/%d" if fr else "WAVE %d/%d") % [wave, waves], 14, Color("a6f07a"), 0)
	UiTheme.text(self, Vector2(PW - 18, 28), "SEGMENTS %d" % left, 14, Color.WHITE, 1)
	fx.draw(self)

func _draw_glow() -> void:
	for b in bullets:
		var u: Vector2 = b.v.normalized() * 8.0
		var p: Vector2 = b.p + Vector2(4, 0)
		_spr("glow", p, Vector2(26, 60), Color(1.0, 0.8, 0.3) if rules.gun != "pierce" else Color(0.9, 0.3, 1.0), b.v.angle() + PI / 2, glow)
		glow.draw_line(p - u, p + u * (1.0 if rules.gun != "pierce" else 2.5), Color("fff6c0"), 4.0, true)
	# Lucioles, et lune sur la pelouse.
	for i in 9:
		var p := Vector2(480 + sin(t * 0.23 + i * 2.1) * (180 + i * 25), 290 + cos(t * 0.31 + i * 1.3) * 210)
		_spr("glow", p, Vector2(26, 26), Color(0.9, 1.0, 0.4, 0.25 + 0.25 * sin(t * 2.0 + i * 1.7)), 0.0, glow)
	_spr("glow", Vector2(480, 250), Vector2(1500, 900), Color(0.25, 0.4, 0.6, 0.28), 0.0, glow)
	if hits > 0:
		_spr("glow", pos, Vector2(230, 230), Color(1.0, 0.85, 0.5, 0.13), 0.0, glow)
