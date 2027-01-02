extends StyleBase
## Dig Dug : creuser, gonfler les monstres jusqu'à ce qu'ils éclatent, faire tomber les rochers.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.

const INFO := {
	"title": "Gonfle-Taupe",
	"title_en": "Mole Inflator",
	"stick4": true,
	"fr": "Flèches : creuser   Espace : ton arme (maintenir pour gonfler)",
	"en": "Arrows: dig   Space: your weapon (hold to pump)",
	"touch": {KEY_SPACE: ["arme", "weapon"]},
	"goal_fr": "Élimine les monstres. Un rocher tombe quand tu creuses dessous.",
	"goal_en": "Get rid of the monsters. A rock falls once you dig under it.",
}
const RULES := {
	"goal": [["kill", "", ""], ["gems", "ramasse les gemmes, monstres ou pas", "grab the gems, monsters or not"], ["chest", "remonte les 3 coffres, un par un", "bring up 3 chests, one by one"]],
	"tool": [["pump", "", ""], ["bomb", "Espace : pétard, puis file", "Space: firecracker, then run"], ["short", "pompe courte mais rapide", "short but quick pump"]],
	"foes": [["mix", "", ""], ["dragons", "que des cracheurs de feu", "fire-breathers only"], ["ghosts", "ils traversent la terre", "they cross the soil"], ["queen", "la reine pond : vise-la", "the queen lays eggs: get her"]],
	"soil": [["soft", "", ""], ["hard", "blocs incassables", "unbreakable blocks"], ["regrow", "la terre se referme", "the soil closes up"]],
}
const FUSE := 1.3
const BOMB_WAIT := 2.4
const BLAST := 1.7           # rayon du pétard, en cases
const REGROW := 11.0
const LAY := 11.0            # la reine pond toutes les … secondes
const FOES_MAX := 7

const COLS := 22
const ROWS := 13
const CELL := 41.0
const OX := 29.0
const OY := 3.0
const DIRS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const WALK := 5.0
const DIG := 3.4
const ENEMY := 2.4
const GHOST := 1.5
const PUMP_REACH := 3
const PUMP_TIME := 0.3
const FIRE_WARN := 0.9
const FIRE_TIME := 0.5
const SOIL := [Color("ffd9a0"), Color("f2b07c"), Color("cf8a6a"), Color("a56a63")]
const Kit := preload("res://styles/kit.gd")
const ART := "res://assets/sprites/digdug/"

var rng := RandomNumberGenerator.new()
var finished := false
var won := false
var open := {}
var rocks: Array = []  # {cell, y, state, t}
var enemies: Array = []
var player := {}
var face := Vector2i.RIGHT
var last_key := ""
var hose: Dictionary = {}  # monstre accroché par la pompe
var hose_t := 0.0  # temps d'affichage de la pompe
var pump_t := 0.0
var total := 0
var fx := Fx.new()
var anim_t := 0.0
var man := StickMan.new()
var lives := 3
var safe_t := 0.0  # intouchable après une prise
var rules: Dictionary = {}
var reach := PUMP_REACH
var hard := {}
var age := {}                # case creusée -> temps écoulé
var gems := {}
var gems_max := 0
var chests: Array = []
var chests_up := 0
var carry := false
var bombs: Array = []        # {cell, t}
var bomb_wait := 0.0
var lay_t := LAY

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8888
	rules = data.params.rules
	if rules.tool == "short":
		reach = 1
	_generate(data.params.get("dig_enemies", 5) - int(rules.foes == "queen"))

func _generate(n: int) -> void:
	for x in COLS:
		open[Vector2i(x, 0)] = true
	var mid := Vector2i(COLS / 2, ROWS / 2)
	for y in range(1, mid.y + 1):
		open[Vector2i(mid.x, y)] = true
	for dx in [-1, 1]:
		open[mid + Vector2i(dx, 0)] = true
	player = {"cell": mid, "from": mid, "t": 1.0}
	# Une poche fermée par monstre, une par secteur de la carte.
	var zones := []
	for zx in [1, 6, 13, 17]:
		for zy in [2, 8]:
			zones.append(Vector2i(zx, zy))
	for i in n:
		var z: Vector2i = zones.pop_at(rng.randi_range(0, zones.size() - 1))
		var across := rng.randf() < 0.6
		var start := z + (Vector2i(0, rng.randi_range(0, 3)) if across else Vector2i(rng.randi_range(0, 2), 0))
		for k in 4:
			open[start + (Vector2i(k, 0) if across else Vector2i(0, k))] = true
		var c := start + (Vector2i(1, 0) if across else Vector2i(0, 1))
		enemies.append({"cell": c, "home": c, "from": c, "t": 1.0, "dir": Vector2i.RIGHT if across else Vector2i.DOWN, "kind": "fygar" if i % 3 == 1 or rules.foes == "dragons" else "pooka", "queen": rules.foes == "queen" and i == 0, "air": 0.0, "ghost": false, "ghost_t": _ghost_wait() + i * 1.5, "fire": -rng.randf_range(2.0, 4.0), "face": 1})
	total = n
	while rocks.size() < 5:
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(2, ROWS - 4))
		if open.has(c) or open.has(c + Vector2i.DOWN) or open.has(c + Vector2i.UP) or rocks.any(func(r): return absi(r.cell.x - c.x) < 2):
			continue
		rocks.append({"cell": c, "y": float(c.y), "state": "still", "t": 0.0})
	if rules.soil == "hard":
		for i in 9:
			var c := Vector2i(rng.randi_range(1, COLS - 4), rng.randi_range(2, ROWS - 1))
			var d := Vector2i(1, 0) if rng.randf() < 0.6 else Vector2i(0, 1)
			for k in 3:
				var q := c + d * k
				if inside(q) and not open.has(q) and not rock_at(q) and not rock_at(q + Vector2i.UP) and not DIRS.any(func(w): return hard.has(q + w) and not q + w == q - d):
					hard[q] = true
	var spots: Array = []
	for x in COLS:
		for y in range(2, ROWS):
			var c := Vector2i(x, y)
			if not open.has(c) and not hard.has(c) and not rock_at(c) and not rock_at(c + Vector2i.UP) and Vector2(c - mid).length() > 4.0:
				spots.append(c)
	if rules.goal == "gems":
		while gems.size() < 9 and spots:
			var c: Vector2i = spots.pop_at(rng.randi_range(0, spots.size() - 1))
			if not gems.keys().any(func(o): return Vector2(o - c).length() < 3.5) and _reachable(mid, c):
				gems[c] = true
		gems_max = gems.size()
	elif rules.goal == "chest":
		spots = spots.filter(func(c): return c.y >= ROWS - 4)
		while chests.size() < 3 and spots:
			var c: Vector2i = spots.pop_at(rng.randi_range(0, spots.size() - 1))
			if not chests.any(func(o): return absi(o.x - c.x) < 5) and _reachable(mid, c):
				chests.append(c)

func _ghost_wait() -> float:
	return rng.randf_range(2.0, 5.0) if rules.foes == "ghosts" else rng.randf_range(6.0, 14.0)

## Peut-on creuser jusque-là sans passer par un rocher ?
func _reachable(from: Vector2i, to: Vector2i) -> bool:
	var seen := {from: true}
	var todo: Array[Vector2i] = [from]
	while todo:
		var c: Vector2i = todo.pop_back()
		if c == to:
			return true
		for d: Vector2i in DIRS:
			var n := c + d
			if inside(n) and not seen.has(n) and not hard.has(n) and not rock_at(n):
				seen[n] = true
				todo.append(n)
	return false

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS

func rock_at(c: Vector2i) -> bool:
	return rocks.any(func(r): return r.cell == c and r.state != "fall")

func _center(c: Vector2i) -> Vector2:
	return Vector2(OX, OY) + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.from).lerp(_center(a.cell), a.t)

func cell_at(a: Dictionary) -> Vector2i:
	return a.cell if a.t >= 0.5 else a.from

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	man.update(delta)
	queue_redraw()
	if finished:
		return
	safe_t = maxf(0.0, safe_t - delta)
	_update_player(delta)
	for e in enemies:
		_update_enemy(e, delta)
	_update_rocks(delta)
	_update_bombs(delta)
	_update_soil(delta)
	_queen(delta)
	if finished:
		return
	for e in enemies:
		if e.air <= 0.0 and pos_of(e).distance_to(pos_of(player)) < CELL * 0.6:
			_caught()
			return
		if e.fire > 0.0 and cell_at(player) in fire_cells(e):
			_caught()
			return
	if _goal_done():
		_end(true)

func _goal_done() -> bool:
	var c := cell_at(player)
	match rules.goal:
		"gems":
			if gems.has(c):
				gems.erase(c)
				GameManager.add_score(60)
				Sfx.play("gem")
				fx.burst(_center(c), Color("7de8ff"), 14)
				fx.popup(_center(c), "%d/%d" % [gems_max - gems.size(), gems_max])
			return gems.is_empty()
		"chest":
			if c in chests and not carry:
				carry = true
				chests.erase(c)
				GameManager.add_score(100)
				Sfx.play("coin")
				fx.ring(_center(c), Color("ffd84a"), 90.0)
				fx.popup(_center(c), "REMONTE !" if SaveSystem.lang == "fr" else "CLIMB OUT!", Color("ffd84a"), 20)
				# L'alerte est donnée : deux monstres arrivent à travers la terre.
				for i in mini(2, enemies.size()):
					enemies[i].ghost_t = minf(enemies[i].ghost_t, rng.randf_range(0.5, 3.0))
			elif carry and c.y == 0:
				carry = false
				chests_up += 1
				Sfx.play("ok")
				fx.burst(_center(c), Color("ffd84a"), 16)
				fx.popup(_center(c) + Vector2(0, 30), "%d/3" % chests_up, Color("ffd84a"), 20)
			return chests_up >= 3
	return enemies.is_empty()

func _update_bombs(delta: float) -> void:
	bomb_wait -= delta
	for b in bombs.duplicate():
		b.t += delta
		if b.t < FUSE:
			continue
		bombs.erase(b)
		fx.boom(_center(b.cell), 1.1)
		fx.shake(7.0)
		for x in range(-1, 2):
			for y in range(-1, 2):
				var c: Vector2i = b.cell + Vector2i(x, y)
				if inside(c) and c.y > 0 and not hard.has(c) and not rock_at(c):
					open[c] = true
		for e in enemies.duplicate():
			if pos_of(e).distance_to(_center(b.cell)) < BLAST * CELL:
				_kill(e, 120)
		if pos_of(player).distance_to(_center(b.cell)) < BLAST * CELL:
			_caught()
			return

## La terre se referme derrière toi, sauf là où quelqu'un se tient.
func _update_soil(delta: float) -> void:
	if rules.soil != "regrow":
		return
	for c: Vector2i in open.keys():
		if c.y == 0:
			continue
		age[c] = age.get(c, 0.0) + delta
		if age[c] < REGROW:
			continue
		var busy: bool = c in [player.cell, player.from] or enemies.any(func(e): return c == e.cell or c == e.from) or rocks.any(func(k): return k.cell.x == c.x and k.state != "still") or bombs.any(func(b): return b.cell == c)
		if busy:
			continue
		open.erase(c)
		age.erase(c)
		fx.puff(_center(c), Color(SOIL[mini(3, (c.y - 1) / 3)], 0.7), 3)

func _queen(delta: float) -> void:
	var mum: Array = enemies.filter(func(e): return e.queen)
	if mum.is_empty() or enemies.size() >= FOES_MAX:
		return
	lay_t -= delta
	if lay_t > 0.0 or mum[0].air > 0.0 or mum[0].ghost:
		return
	lay_t = LAY
	total += 1
	var c: Vector2i = mum[0].cell
	enemies.append({"cell": c, "home": mum[0].home, "from": c, "t": 1.0, "dir": Vector2i.RIGHT, "kind": "pooka", "queen": false, "air": 0.0, "ghost": false, "ghost_t": _ghost_wait(), "fire": -3.0, "face": 1})
	Sfx.play("slime", 1.3)
	fx.ring(pos_of(mum[0]), Color("ff9ad0"), 60.0)

func _update_player(delta: float) -> void:
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			last_key = k
	if last_key == "" or not Input.is_action_pressed(last_key):
		last_key = ""
		for k in KEYS:
			if Input.is_action_pressed(k):
				last_key = k
	hose_t -= delta
	pump_t -= delta
	if player.t < 1.0:
		var way: Vector2i = player.cell - player.from
		if last_key != "" and KEYS[last_key] == -way:
			var c: Vector2i = player.cell
			player.cell = player.from
			player.from = c
			player.t = 1.0 - player.t
			face = -way
		player.t = minf(1.0, player.t + delta * (WALK if open.has(player.cell) else DIG))
		if player.t >= 0.5 and not open.has(player.cell):
			open[player.cell] = true
			age[player.cell] = 0.0
			GameManager.add_score(1)
			Sfx.play("chop", 1.4, -6.0)
			fx.burst(pos_of(player), SOIL[mini(3, (player.cell.y - 1) / 3)], 5, 90.0, 3.5)
		man.play("walk")
	elif not Input.is_action_pressed("ui_accept"):
		man.play("idle")
	if rules.tool == "bomb":
		if Input.is_action_just_pressed("ui_accept") and bomb_wait <= 0.0 and open.has(cell_at(player)):
			bomb_wait = BOMB_WAIT
			bombs.append({"cell": cell_at(player), "t": 0.0})
			Sfx.play("drop")
	elif Input.is_action_pressed("ui_accept"):
		_pump()
		if hose_t > 0.0 and player.t >= 1.0:
			return
	elif last_key != "":
		hose = {}
	if player.t >= 1.0:
		player.from = player.cell
		if last_key != "":
			face = KEYS[last_key]
			if face.x != 0:
				man.facing = face.x
			var to: Vector2i = player.cell + face
			if inside(to) and not rock_at(to) and not hard.has(to):
				player.cell = to
				player.t = 0.0

func _pump() -> void:
	if pump_t > 0.0:
		return
	pump_t = PUMP_TIME * (0.5 if rules.tool == "short" else 1.0)
	hose_t = PUMP_TIME
	man.play("punch", false)
	Sfx.play("pluck", 0.7)
	if hose.is_empty() or not hose in enemies or hose.air <= 0.0:
		hose = {}
		var c := cell_at(player)
		for i in reach + 1:
			if not open.has(c):
				break
			for e in enemies:
				if hose.is_empty() and not e.ghost and (e.cell == c or e.from == c):
					hose = e
			if not hose.is_empty():
				break
			c += face
	if hose.is_empty():
		return
	Sfx.play("power", 1.0)
	hose.air = floorf(hose.air + 0.999) + 1.0
	if hose.air >= 4.0:
		_kill(hose, 100 + 25 * int(hose.cell.y / 3))
		hose = {}

func _kill(e: Dictionary, pts: int) -> void:
	enemies.erase(e)
	GameManager.add_score(pts)
	fx.boom(pos_of(e), 0.8)
	fx.popup(pos_of(e), str(pts))

func _update_enemy(e: Dictionary, delta: float) -> void:
	if e.air > 0.0:
		e.air = maxf(0.0, e.air - delta * 0.8)
		e.fire = minf(e.fire, -1.0)
		return
	if e.kind == "fygar" and not e.ghost:
		var before: float = e.fire
		if e.fire < 0.0 and e.fire + delta >= 0.0:
			# Ne crache que si le joueur est à peu près sur la même ligne.
			if absi(cell_at(player).y - e.cell.y) <= 1 and absi(cell_at(player).x - e.cell.x) <= 6:
				e.fire = -0.0001
				e["warn"] = e.get("warn", 0.0) + delta
				e.face = 1 if cell_at(player).x >= e.cell.x else -1
				if e.warn >= FIRE_WARN:
					e.warn = 0.0
					e.fire = FIRE_TIME
				return
			e["warn"] = 0.0
			e.fire = -1.0
		elif before > 0.0:
			e.fire -= delta
			if e.fire <= 0.0:
				e.fire = -4.0
			return
		else:
			e.fire += delta
	if e.ghost and hard.has(e.cell):
		e.left = maxi(e.left, 1)
	e.ghost_t -= delta
	if e.t < 1.0:
		e.t = minf(1.0, e.t + delta * (GHOST if e.ghost else ENEMY))
		if e.t < 1.0:
			return
	e.from = e.cell
	var target := cell_at(player)
	if e.ghost and open.has(e.cell) and e.get("left", 0) <= 0:
		e.ghost = false
		e.ghost_t = _ghost_wait() + 1.0
	elif not e.ghost and e.ghost_t <= 0.0:
		e.ghost = true
		e["left"] = 4 if rules.foes == "ghosts" else 2  # traverse au moins deux cases avant de redevenir solide
	if e.ghost:
		e.left -= 1
		var gap: Vector2i = target - e.cell
		var d := Vector2i(signi(gap.x), 0) if absi(gap.x) >= absi(gap.y) else Vector2i(0, signi(gap.y))
		e.dir = d
	else:
		var options: Array = DIRS.filter(func(d): return open.has(e.cell + d) and not rock_at(e.cell + d) and not _swollen_at(e.cell + d))
		if options.is_empty():
			return
		var chase := _hunt(e.cell, target)
		if chase in options and rng.randf() < 0.85:
			e.dir = chase
		elif not e.dir in options or rng.randf() < 0.3:
			if options.size() > 1:
				options.erase(-e.dir)
			e.dir = options[rng.randi_range(0, options.size() - 1)]
	if e.dir.x != 0:
		e.face = e.dir.x
	if e.dir != Vector2i.ZERO:
		e.cell += e.dir
		e.t = 0.0

## Un monstre gonflé bouche le tunnel.
func _swollen_at(c: Vector2i) -> bool:
	return enemies.any(func(e): return e.air > 0.0 and (e.cell == c or e.from == c))

## Premier pas vers le joueur par les tunnels (12 cases au plus), ZERO s'il est inaccessible.
func _hunt(from: Vector2i, to: Vector2i) -> Vector2i:
	var dist := {to: 0}
	var todo: Array[Vector2i] = [to]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		if dist[c] >= 12:
			break
		for d: Vector2i in DIRS:
			var n := c - d
			if n == from:
				return d
			if not dist.has(n) and open.has(n) and not rock_at(n):
				dist[n] = dist[c] + 1
				todo.append(n)
	return Vector2i.ZERO

func fire_cells(e: Dictionary) -> Array:
	var out := []
	for i in range(1, 4):
		var c: Vector2i = e.cell + Vector2i(e.face * i, 0)
		if not open.has(c):
			break
		out.append(c)
	return out

func _update_rocks(delta: float) -> void:
	for r in rocks.duplicate():
		match r.state:
			"still":
				if open.has(r.cell + Vector2i.DOWN) and cell_at(player) != r.cell + Vector2i.DOWN:
					r.state = "shake"
					r.t = 0.0
			"shake":
				r.t += delta
				if r.t >= 0.8:
					r.state = "fall"
					open[r.cell] = true
			"fall":
				r.y += delta * 9.0
				var p := Vector2(OX + (r.cell.x + 0.5) * CELL, OY + (r.y + 0.5) * CELL)
				for e in enemies.duplicate():
					if pos_of(e).distance_to(p) < CELL * 0.8 and not e.ghost:
						r["hits"] = r.get("hits", 0) + 1
						_kill(e, 250 * r.hits)
				if pos_of(player).distance_to(p) < CELL * 0.7 and safe_t <= 0.0:
					_caught()
					return
				var below := Vector2i(r.cell.x, int(r.y) + 1)
				if not open.has(below) or rock_at(below):
					r.state = "broken"
					Sfx.play("hit", 0.8)
					fx.burst(p, Color("aab4bd"), 18, 200.0, 6.0)
					fx.puff(p + Vector2(0, 14))
					fx.shake(5.0)
					r.t = 0.0
			"broken":
				r.t += delta
				if r.t > 0.6:
					rocks.erase(r)

## On repart du milieu ; les monstres restants rentrent chez eux.
func _caught() -> void:
	if safe_t > 0.0:
		return
	lives -= 1
	if lives <= 0:
		_end(false)
		return
	fx.shake(8.0)
	fx.burst(pos_of(player), Color("ff5a5a"), 20)
	var mid := Vector2i(COLS / 2, ROWS / 2)
	player.cell = mid
	player.from = mid
	player.t = 1.0
	safe_t = 2.5
	hose = {}
	hose_t = 0.0
	for e in enemies:
		e.cell = e.home
		e.from = e.home
		e.t = 1.0
		e.ghost = false
		e.ghost_t = _ghost_wait()
		e.fire = -rng.randf_range(2.0, 4.0)

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		man.play("win")
		GameManager.add_score(200)
		level_won.emit()
	else:
		man.play("ko")
		fx.shake(8.0)
		fx.burst(pos_of(player), Color("ff5a5a"), 20)
		level_lost.emit()

func _img(name: String, center: Vector2, size: float, flip := false, tint := Color.WHITE) -> void:
	Kit.sprite(self, ART + name + ".png", center, Vector2(size, size), flip, tint)

## Galerie : cases arrondies reliées entre elles, agrandies de grow.
func _cave(c: Vector2i, grow: float, color: Color) -> void:
	var p := _center(c)
	var r := CELL * 0.46 + grow
	draw_circle(p, r, color)
	for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		if open.has(c + d) and c.y + d.y > 0:
			var side := Vector2(d.y, d.x) * r
			draw_rect(Rect2(p - side, side * 2.0 + Vector2(d) * CELL), color)

func _draw() -> void:
	draw_set_transform(fx.offset)
	draw_texture_rect(Sprites.tex(ART + "background_clouds.png"), Rect2(-10, -150, 980, 220), false)
	for x in range(-1, 25):
		for y in range(1, ROWS + 1):
			_img("terrain_dirt_block_center", Vector2(OX + (x + 0.5) * CELL, OY + (y + 0.5) * CELL), CELL + 1, (x + y) % 2 == 0, SOIL[mini(3, (y - 1) / 3)])
	# Cailloux décoratifs dans la terre.
	for i in 26:
		var c := Vector2i((i * 7 + 3) % COLS, 1 + (i * 5) % (ROWS - 1))
		if not open.has(c) and not rock_at(c):
			_img("rock", _center(c) + Vector2(i % 5 * 4 - 8, i % 3 * 5 - 4), 13 + i % 4 * 3, i % 2 == 0, Color(0.72, 0.6, 0.55))
	for c: Vector2i in hard:
		var q := Rect2(_center(c) - Vector2(CELL, CELL) / 2.0, Vector2(CELL, CELL))
		draw_rect(q.grow(1), Color("20242e"))
		draw_rect(q.grow(-2), Color("6f7a8c"))
		draw_line(q.position + Vector2(4, 4), q.position + Vector2(CELL - 4, 4), Color("aab6c8"), 3.0)
		for k in [Vector2(9, 10), Vector2(CELL - 9, 10), Vector2(9, CELL - 9), Vector2(CELL - 9, CELL - 9)]:
			draw_circle(q.position + k, 2.6, Color("3a4252"))
	for c in open:
		if c.y > 0:
			_cave(c, 4.0, Color(0.16, 0.07, 0.04, 0.9))
	for c in open:
		if c.y > 0:
			_cave(c, 0.0, Color("1d1016"))
			if c.y == 1:
				draw_rect(Rect2(_center(c) - Vector2(CELL * 0.46, CELL * 0.52), Vector2(CELL * 0.92, CELL * 0.52)), Color("1d1016"))
	if player.t < 1.0 and not open.has(player.cell):
		draw_circle(pos_of(player), CELL * 0.46, Color("1d1016"))
	# Herbe : coupée là où un puits débouche.
	var turf := Sprites.tex(ART + "terrain_grass_block_top.png")
	for x in range(-1, 25):
		if not open.has(Vector2i(x, 1)):
			draw_texture_rect_region(turf, Rect2(OX + x * CELL, OY + CELL - 3, CELL + 1, CELL * 0.42), Rect2(0, 0, 64, 27))
	for d in [[1, "bush"], [5, "grass"], [8, "mushroom_red"], [15, "grass"], [18, "bush"], [21, "mushroom_red"]]:
		if not open.has(Vector2i(d[0], 1)):
			_img(d[1], _center(Vector2i(d[0], 0)) + Vector2(0, 4), 38)
	for c: Vector2i in open if rules.soil == "regrow" else {}:
		var k: float = (age.get(c, 0.0) - REGROW + 3.0) / 3.0
		if c.y > 0 and k > 0.0:
			draw_circle(_center(c), CELL * 0.46 * minf(k, 1.0), Color(SOIL[mini(3, (c.y - 1) / 3)], 0.75))
	for c: Vector2i in gems:
		_gem(_center(c) + Vector2(0, sin(anim_t * 3.0 + c.x) * 2.0), 12.0)
	for c: Vector2i in chests:
		Kit.glow(self, _center(c), 46.0 + 5.0 * sin(anim_t * 4.0), Color(1, 0.85, 0.3, 0.2 if carry else 0.6))
		_chest(_center(c), 1.0)
	Kit.glow(self, pos_of(player), 130.0, Color(1.0, 0.85, 0.55, 0.28))
	for r in rocks:
		var p := Vector2(OX + (r.cell.x + 0.5) * CELL, OY + (r.y + 0.5) * CELL)
		if r.state == "shake":
			p.x += sin(r.t * 50.0) * 3.0
		if r.state != "broken":
			_img("rock", p, CELL * 1.12, r.cell.x % 2 == 0)
	for b in bombs:
		var q := _center(b.cell)
		draw_arc(q, BLAST * CELL, 0, TAU, 36, Color(1, 0.35, 0.2, 0.35 + 0.35 * b.t / FUSE), 3.0)
		draw_circle(q, 11.0, Color("20242e"))
		draw_circle(q, 9.0, Color("e04038") if fmod(b.t, 0.2) < 0.1 else Color("ff9a6a"))
		draw_line(q + Vector2(0, -9), q + Vector2(6, -17), Color("ffe66b"), 3.0)
		Kit.glow(self, q + Vector2(6, -17), 14.0, Color(1, 0.9, 0.3, 0.9))
	for e in enemies:
		_draw_enemy(e)
	var pp := pos_of(player)
	if hose_t > 0.0 and not finished:
		var tip := pp + Vector2(face) * CELL * (reach - (0.3 if reach > 1 else 0.0))
		if hose:
			tip = pos_of(hose)
		draw_line(pp, tip, Color("20242e"), 7.0)
		draw_line(pp, tip, Color("7fd8ff"), 3.0)
		draw_circle(tip, 6, Color("20242e"))
		draw_circle(tip, 4, Color.WHITE)
	if safe_t <= 0.0 or fposmod(safe_t, 0.2) < 0.12:
		Kit.hero(self, man, pp + Vector2(0, CELL * 0.48), CELL * 1.0, Color.WHITE, Color("2e7bff"), 8.0, fx.offset)
	if carry:
		_chest(pp - Vector2(0, CELL * 0.72), 0.7)
		for i in 3:
			var q := Vector2(pp.x, pp.y - 52 - i * 13 - fmod(anim_t * 30.0, 13.0))
			draw_polyline(PackedVector2Array([q + Vector2(-8, 6), q, q + Vector2(8, 6)]), Color(1, 0.9, 0.4, 0.8 - i * 0.2), 3.0, true)
	if rules.tool == "bomb" and bomb_wait > 0.0:
		UiTheme.bar(self, Rect2(pp + Vector2(-15, 24), Vector2(30, 6)), 1.0 - bomb_wait / BOMB_WAIT, Color("ff9a6a"))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	_img("slime_fire_rest", Vector2(24, 20), 34)
	UiTheme.text(self, Vector2(46, 28), "%d/%d" % [enemies.size(), total], 14)
	if rules.goal == "gems":
		_gem(Vector2(130, 20), 11.0)
		UiTheme.text(self, Vector2(148, 28), "%d/%d" % [gems_max - gems.size(), gems_max], 14)
	elif rules.goal == "chest":
		_chest(Vector2(134, 20), 0.75)
		UiTheme.text(self, Vector2(156, 28), "%d/3" % chests_up, 14)
	Kit.hearts(self, Vector2(888, 20), lives)

func _draw_enemy(e: Dictionary) -> void:
	var p := pos_of(e)
	var name := "slime_fire" if e.kind == "pooka" else "slime_spike"
	if e.ghost:
		_img(name + "_rest", p, CELL, e.face > 0, Color(0.7, 0.8, 1.0, 0.45))
		return
	var warn: bool = e.get("warn", 0.0) > 0.0
	var size: float = CELL * (1.0 + 0.28 * e.air) * (1.18 if e.queen else 1.0)
	if e.air > 0.0:
		size += sin(anim_t * 20.0) * 1.5
	var img := name + ("_rest" if e.air > 0.0 else ("_walk_a" if fposmod(anim_t * 6.0, 2.0) < 1.0 else "_walk_b"))
	var tint := Color(1.6, 0.9, 0.5) if warn and fposmod(anim_t, 0.2) < 0.1 else Color.WHITE
	_img(img, p - Vector2(0, 2), size, e.face > 0, tint)
	if e.queen:
		var k := p - Vector2(0, size * 0.5)
		draw_colored_polygon(PackedVector2Array([k + Vector2(-13, 6), k + Vector2(-15, -9), k + Vector2(-6, -2), k + Vector2(0, -12), k + Vector2(6, -2), k + Vector2(15, -9), k + Vector2(13, 6)]), Color("20242e"))
		draw_colored_polygon(PackedVector2Array([k + Vector2(-10, 4), k + Vector2(-12, -5), k + Vector2(-5, 0), k + Vector2(0, -8), k + Vector2(5, 0), k + Vector2(12, -5), k + Vector2(10, 4)]), Color("ffd84a"))
	if e.fire > 0.0:
		for c in fire_cells(e):
			var q := _center(c)
			Kit.glow(self, q, CELL, Color(1.0, 0.5, 0.1, 0.7))
			Sprites.draw_rotated(self, ART + "fireball.png", q, anim_t * 20.0 + c.x, CELL * 0.95 / 64.0)
		draw_set_transform(fx.offset)

func _gem(p: Vector2, r: float) -> void:
	Kit.glow(self, p, r * 2.4, Color(0.4, 0.9, 1.0, 0.55))
	for q in [[r + 3.0, Color("10303e")], [r, Color("4ad0f0")]]:
		var k: float = q[0]
		draw_colored_polygon(PackedVector2Array([p + Vector2(-k, -k * 0.3), p + Vector2(-k * 0.5, -k * 0.85), p + Vector2(k * 0.5, -k * 0.85), p + Vector2(k, -k * 0.3), p + Vector2(0, k)]), q[1])
	draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.4, -r * 0.3), p + Vector2(0, -r * 0.75), p + Vector2(r * 0.4, -r * 0.3), p + Vector2(0, r * 0.7)]), Color("c8f6ff"))

func _chest(p: Vector2, k: float) -> void:
	draw_rect(Rect2(p - Vector2(17, 13) * k, Vector2(34, 26) * k), Color("2a1608"))
	draw_rect(Rect2(p - Vector2(14, 10) * k, Vector2(28, 20) * k), Color("a8642c"))
	draw_rect(Rect2(p - Vector2(14, 10) * k, Vector2(28, 7) * k), Color("c98a44"))
	draw_rect(Rect2(p - Vector2(14, 3) * k, Vector2(28, 3) * k), Color("ffd84a"))
	draw_rect(Rect2(p - Vector2(4, 5) * k, Vector2(8, 9) * k), Color("ffd84a"))
