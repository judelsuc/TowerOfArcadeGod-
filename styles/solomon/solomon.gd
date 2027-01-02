extends StyleBase
## Solomon's Key : la baguette crée ou efface un bloc orange devant soi ; clé, puis porte.
## Les plateformes sont espacées d'au moins deux cases : avec la magie, tout est atteignable.

const INFO := {
	"title": "La Clé du Placard",
	"title_en": "The Closet Key",
	"fr": "←→ : marcher  Haut : sauter  Espace : bloc devant  Bas + Espace : bloc plus bas",
	"en": "←→: walk  Up: jump  Space: block ahead  Down + Space: block below ahead",
	"goal_fr": "Prends la clé puis rejoins la porte, en créant et cassant des blocs orange.",
	"goal_en": "Grab the key, then reach the door by making and breaking orange blocks.",
}

const RULES := {
	"wand": [["plain", "", ""], ["fade", "tes blocs fondent vite", "your blocks melt fast"], ["mana", "magie limitée, elle se recharge", "limited magic, it recharges"]],
	"foes": [["mix", "", ""], ["hunters", "fantômes traqueurs : un coup de baguette les chasse", "hunting ghosts: zap them away"], ["portal", "un portail crache des gobelins", "a portal spits goblins"], ["heads", "gargouilles cracheuses : abrite-toi derrière un bloc", "spitting gargoyles: hide behind blocks"]],
	"room": [["plain", "", ""], ["dark", "nuit noire", "pitch dark"], ["lava", "lave au sol", "lava floor"]],
	"goal": [["key", "2 clés à la suite", "2 keys in a row"], ["keys", "4 clés à la suite", "4 keys in a row"], ["shy", "la porte change de place", "the door moves around"], ["hour", "les gemmes donnent du temps", "gems give you time"]],
}
const RULES_OUT := [{"foes": "portal", "room": "lava"}]   # le bas de la salle serait infranchissable
const MANA := 8
const MELT := 6.0
const SHY := 20.0         # secondes avant que la porte déménage

const COLS := 16
const ROWS := 11
const CELL := 48.0
const ORIGIN := Vector2(172, 6)
const HALF_W := 13.0
const BODY_H := 40.0
const GRAVITY := 1400.0
const JUMP := 450.0
const SPEED := 150.0

const Kit := preload("res://styles/kit.gd")
const HAT_Y := 19.0
const ART := "res://assets/sprites/solomon/"

enum {EMPTY, STONE, ORANGE}

var rng := RandomNumberGenerator.new()
var finished := false
var grid: Array = []
var feet := Vector2.ZERO  # milieu des pieds, coordonnées dans la grille en pixels
var vel := Vector2.ZERO
var on_ground := false
var face := 1
var key := Vector2i.ZERO
var door := Vector2i.ZERO
var has_key := false
var gems := {}
var enemies: Array = []  # {kind, pos (centre), dir, vy, fall}
var fx := Fx.new()
var time_left := 100.0
var time_max := 100.0
var anim_t := 0.0
var man := StickMan.new()
var lives := 3
var safe_t := 0.0  # intouchable après un coup
var home := Vector2i.ZERO
var rules: Dictionary = {}
var made := {}            # bloc créé -> temps avant de fondre
var mana := MANA
var mana_t := 0.0
var lava := {}            # colonnes brûlantes
var keys_left := 1
var shy_t := SHY
var portal := Vector2i.ZERO
var portal_t := 9.0
var heads: Array = []     # {c, dir, t}
var shots: Array = []     # {pos, dir}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	rules = data.params.rules
	time_max = data.params.get("solomon_time", 80.0) + 40.0
	if rules.goal == "hour":
		time_max = 42.0
	elif rules.goal == "keys":
		time_max += 40.0
		keys_left = 4
	else:
		time_max += 15.0
		keys_left = 2
	time_left = time_max
	_generate(data.params.get("solomon_blocks", 5) + (4 if rules.goal == "hour" else 0), data.params.get("solomon_spikes", 3))

func _generate(n_gems: int, n_enemies: int) -> void:
	for y in ROWS:
		var row: Array = []
		for x in COLS:
			row.append(STONE if x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1 else EMPTY)
		grid.append(row)
	for i in 60:
		var w := rng.randi_range(2, 5)
		var x0 := rng.randi_range(1, COLS - 1 - w)
		var y := rng.randi_range(3, ROWS - 3)
		if x0 == 2 or x0 + w == COLS - 2:
			continue
		var ok := true
		for yy in range(y - 1, y + 2):
			for x in range(maxi(1, x0 - 2), mini(COLS - 1, x0 + w + 2)):
				ok = ok and grid[yy][x] == EMPTY
		if ok:
			for x in range(x0, x0 + w):
				grid[y][x] = ORANGE if rng.randf() < 0.3 else STONE
	var left := rng.randf() < 0.5
	var start := Vector2i(1 if left else COLS - 2, ROWS - 2)
	home = start
	face = 1 if left else -1
	feet = Vector2((start.x + 0.5) * CELL, (start.y + 1) * CELL)
	key = _spot([start], 9.0, 5)
	door = _spot([start, key], 6.0, ROWS - 2)
	for i in n_gems:
		gems[_spot([start, key, door] + gems.keys(), 2.0, ROWS - 2)] = true
	var used := [start, key, door]
	if rules.room == "lava":
		for i in 7:
			var x := rng.randi_range(1, COLS - 2)
			# Jamais sous un plafond bas : il faut pouvoir passer par-dessus.
			if absi(x - start.x) > 1 and range(x - 1, x + 2).all(func(q): return cell(Vector2i(q, ROWS - 3)) != STONE or q in [0, COLS - 1]) and cell(Vector2i(x, ROWS - 3)) == EMPTY:
				lava[x] = true
	if rules.foes == "portal":
		portal = Vector2i(COLS - 1 - start.x + (3 if start.x > 8 else -3), ROWS - 2)
	elif rules.foes == "heads":
		for i in 4:
			var at_left := i % 2 == 0
			heads.append({"c": Vector2i(0 if at_left else COLS - 1, [2, 4, 6, 8][i]), "dir": 1 if at_left else -1, "t": 1.5 + i * 0.9})
	for i in {"hunters": 2, "portal": 1, "heads": 1}.get(rules.foes, mini(4, 1 + n_enemies / 2)):
		var kind := "ghost" if i % 2 == 1 else "goblin"
		if rules.foes == "hunters":
			kind = "hunter"
		var c := _spot(used, 5.0, ROWS - 2) if i < 2 else _spot([start], 6.0, ROWS - 2)
		if kind == "goblin":
			while cell(c + Vector2i.DOWN) == EMPTY:
				c.y += 1
		if (c - start).length() < 6.0:
			c = Vector2i(COLS - 1 - start.x, start.y)
		used.append(c)
		enemies.append({"kind": kind, "pos": (Vector2(c) + Vector2(0.5, 0.5)) * CELL, "dir": 1 if rng.randf() < 0.5 else -1, "vy": 0.0, "fall": 0.0})

## Case vide à au moins dist cases des autres, pas plus bas que la ligne max_y.
func _spot(others: Array, dist: float, max_y: int) -> Vector2i:
	for i in 400:
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, max_y))
		var d := dist - i / 60.0
		if cell(c) == EMPTY and others.all(func(o): return Vector2(o - c).length() >= d) and not c in others:
			return c
	return Vector2i(COLS / 2, 1)

func cell(c: Vector2i) -> int:
	return grid[c.y][c.x] if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS else STONE

func cell_of(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())

func here() -> Vector2i:
	return cell_of(feet - Vector2(0, BODY_H / 2))

func _blocked(f: Vector2) -> bool:
	for x in [f.x - HALF_W, f.x + HALF_W - 0.1]:
		for y in [f.y - BODY_H, f.y - BODY_H / 2, f.y - 0.1]:
			if cell(cell_of(Vector2(x, y))) != EMPTY:
				return true
	return false

func _physics_process(delta: float) -> void:
	anim_t += delta
	man.update(delta)
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end(false)
		return
	safe_t = maxf(0.0, safe_t - delta)
	_rules(delta)
	_move_player(delta)
	if Input.is_action_just_pressed("ui_accept"):
		_cast()
	var c := here()
	if c == key and not has_key:
		keys_left -= 1
		has_key = keys_left == 0
		Sfx.play("ok")
		fx.burst(_center(key), Color("ffd23f"), 24)
		fx.popup(_center(key), "+100")
		GameManager.add_score(100)
		if not has_key:
			key = _spot([c, door, home], 7.0, ROWS - 4)
	if lava.has(c.x) and c.y == ROWS - 2 and on_ground and safe_t <= 0.0:
		_caught()
	if gems.erase(c):
		if rules.goal == "hour":
			time_left = minf(time_max, time_left + 12.0)
			Sfx.play("power")
			fx.popup(_center(c) + Vector2(0, -22), "+12 s", Color("ffe066"))
		if rules.wand == "mana":
			mana = MANA
		fx.burst(_center(c), Color("7dffcf"), 12)
		fx.popup(_center(c), "+50")
		GameManager.add_score(50)
	if c == door and has_key:
		_end(true)
		return
	for e in enemies.duplicate():
		_move_enemy(e, delta)
		var gap: Vector2 = (e.pos - feet + Vector2(0, BODY_H / 2)).abs()
		if not finished and safe_t <= 0.0 and e in enemies and gap.x < 26 and gap.y < 34:
			_caught()

func _rules(delta: float) -> void:
	for c in made.keys():
		made[c] -= delta
		if made[c] <= 0.0 or cell(c) != ORANGE:
			made.erase(c)
			if cell(c) == ORANGE:
				_break(c)
	if mana < MANA:
		mana_t += delta
		if mana_t > 1.8:
			mana_t = 0.0
			mana += 1
	if rules.goal == "shy":
		shy_t -= delta
		if shy_t <= 0.0 and Vector2(door - here()).length() > 1.6:
			shy_t = SHY
			fx.burst(_center(door), Color("c58bff"), 18)
			door = _spot([here(), door], 5.0, ROWS - 3)
			grid[door.y][door.x] = EMPTY
			Sfx.play("vanish")
			fx.ring(_center(door), Color("c58bff"), 60.0)
	if rules.foes == "portal":
		portal_t -= delta
		if portal_t <= 0.0:
			portal_t = 9.0
			if enemies.filter(func(e): return e.kind == "goblin").size() < 4 and cell(portal) == EMPTY:
				enemies.append({"kind": "goblin", "pos": (Vector2(portal) + Vector2(0.5, 0.5)) * CELL, "dir": 1 if feet.x > portal.x * CELL else -1, "vy": 0.0, "fall": 0.0})
				fx.ring(_center(portal), Color("7dff8a"), 50.0)
				Sfx.play("slime")
	for h in heads:
		h.t -= delta
		if h.t <= 0.0:
			h.t = 3.8
			shots.append({"pos": (Vector2(h.c) + Vector2(0.5 + h.dir * 0.6, 0.5)) * CELL, "dir": h.dir})
			Sfx.play("swish", 0.8)
	for s in shots.duplicate():
		s.pos.x += s.dir * 165.0 * delta
		if cell(cell_of(s.pos)) != EMPTY:
			shots.erase(s)
			fx.burst(ORIGIN + s.pos, Color("ff9a4a"), 8)
		elif safe_t <= 0.0 and absf(s.pos.x - feet.x) < 20 and absf(s.pos.y - feet.y + BODY_H / 2) < 27:
			shots.erase(s)
			_caught()

func _move_player(delta: float) -> void:
	var dx := Input.get_axis("ui_left", "ui_right")
	if absf(dx) > 0.3:
		face = 1 if dx > 0 else -1
		man.facing = face
	else:
		dx = 0.0
	if Input.is_action_pressed("ui_down") and on_ground:
		dx = 0.0
	vel.x = signf(dx) * SPEED
	var nx := feet + Vector2(vel.x * delta, 0)
	if not _blocked(nx):
		feet = nx
	elif vel.x != 0.0:
		# Se coller à l'obstacle.
		var edge := cell_of(feet + Vector2(signf(vel.x) * (HALF_W + absf(vel.x) * delta), -4)).x
		var wall := (edge * CELL - HALF_W) if vel.x > 0 else ((edge + 1) * CELL + HALF_W)
		if absf(wall - feet.x) < 6.0 and not _blocked(Vector2(wall, feet.y)):
			feet.x = wall
	if on_ground and Input.is_action_just_pressed("jump"):
		Sfx.play("jump")
		vel.y = -JUMP
		on_ground = false
	vel.y = minf(vel.y + GRAVITY * delta, 700.0)
	var ny := feet + Vector2(0, vel.y * delta)
	on_ground = false
	if not _blocked(ny):
		feet = ny
	elif vel.y > 0.0:
		feet.y = floorf(ny.y / CELL) * CELL
		vel.y = 0.0
		on_ground = true
	else:
		# Coup de tête : casse un bloc orange.
		var top := Vector2i(int(feet.x / CELL), int((ny.y - BODY_H) / CELL))
		if cell(top) == ORANGE:
			_break(top)
		feet.y = (top.y + 1) * CELL + BODY_H
		vel.y = 0.0
	if not on_ground:
		man.play("jump" if vel.y < 0 else "fall")
	elif vel.x != 0.0:
		man.play("walk")
	else:
		man.play("idle")

func target_cell() -> Vector2i:
	return here() + Vector2i(face, 1 if Input.is_action_pressed("ui_down") else 0)

func _cast() -> void:
	man.play("punch", false)
	var c := target_cell()
	for e in enemies:
		if e.kind == "hunter" and absf(e.pos.y - feet.y + 20) < 50 and (e.pos.x - feet.x) * face > -12 and absf(e.pos.x - feet.x) < 92:
			fx.burst(ORIGIN + e.pos, Color("bfe0ff"), 20)
			e.pos = Vector2(1.5 if feet.x > COLS * CELL / 2 else COLS - 1.5, 1.5) * CELL
			e.fall = 1.5  # il reprend ses esprits
			Sfx.play("vanish")
			GameManager.add_score(20)
			return
	if cell(c) == ORANGE:
		_break(c)
	elif cell(c) == EMPTY and c != door and (c != key or has_key):
		if enemies.any(func(e): return cell_of(e.pos) == c):
			return
		if rules.wand == "mana":
			if mana <= 0:
				Sfx.play("error")
				return
			mana -= 1
		elif rules.wand == "fade":
			made[c] = MELT
		grid[c.y][c.x] = ORANGE
		if _blocked(feet):
			# Le bloc tient compte du corps du joueur : on le pousse sur le côté.
			feet.x = (here().x + 0.5) * CELL
		Sfx.play("magic")
		fx.burst(_center(c), Color("ffe9a8"), 12, 160.0, 3.0, 0.0)
		fx.ring(_center(c), Color("ffe9a8"), 34.0)

func _break(c: Vector2i) -> void:
	grid[c.y][c.x] = EMPTY
	Sfx.play("glass")
	fx.burst(_center(c), Color("d97a45"), 16, 230.0, 5.0)

func _move_enemy(e: Dictionary, delta: float) -> void:
	var c := cell_of(e.pos)
	if e.kind == "hunter":
		e.fall = maxf(0.0, e.fall - delta)
		if e.fall <= 0.0:
			e.pos += (feet - Vector2(0, BODY_H / 2) - e.pos).limit_length(1.0) * 44.0 * delta
			e.dir = 1 if feet.x > e.pos.x else -1
		return
	if e.kind == "goblin":
		var floor_y := (c.y + 1) * CELL - CELL / 2
		if cell(c + Vector2i.DOWN) == EMPTY or e.pos.y < floor_y:
			e.vy = minf(e.vy + GRAVITY * delta, 600.0)
			e.pos.y += e.vy * delta
			e.fall += e.vy * delta
			if cell(cell_of(e.pos) + Vector2i.DOWN) != EMPTY and e.pos.y >= (cell_of(e.pos).y + 0.5) * CELL:
				e.pos.y = (cell_of(e.pos).y + 0.5) * CELL
				e.vy = 0.0
				if e.fall > CELL * 1.5:
					enemies.erase(e)
					fx.boom(ORIGIN + e.pos, 0.7)
					fx.popup(ORIGIN + e.pos, "+150")
					GameManager.add_score(150)
				e.fall = 0.0
			return
	var ahead: Vector2 = e.pos + Vector2(e.dir * CELL * 0.45, 0)
	var next := cell_of(ahead)
	if cell(next) != EMPTY or (e.kind == "goblin" and cell(next + Vector2i.DOWN) == EMPTY):
		e.dir = -e.dir
	else:
		e.pos.x += e.dir * delta * (55.0 if e.kind == "goblin" else 80.0)

## Retour au départ ; la clé et les gemmes restent acquises.
func _caught() -> void:
	lives -= 1
	if lives <= 0:
		_end(false)
		return
	fx.shake(8.0)
	fx.burst(ORIGIN + feet - Vector2(0, 20), Color("ff5a5a"), 20)
	grid[home.y][home.x] = EMPTY
	feet = Vector2((home.x + 0.5) * CELL, (home.y + 1) * CELL)
	vel = Vector2.ZERO
	safe_t = 2.5

func _end(victory: bool) -> void:
	finished = true
	if victory:
		man.play("win")
		GameManager.add_score(200 + int(time_left))
		level_won.emit()
	else:
		man.play("ko")
		fx.shake(8.0)
		fx.burst(ORIGIN + feet - Vector2(0, 20), Color("ff5a5a"), 20)
		level_lost.emit()

func _hero() -> void:
	var h := BODY_H + 5.0
	draw_set_transform(ORIGIN + feet, 0.0, Vector2.ONE * h / 98.0)
	man.pos = Vector2(0, -46)
	man.draw_on(self, Color("8fbcff"), 8.0, Color("ffd23f"))
	# Chapeau pointu de magicien.
	var p: Vector2 = man.joints()[2] + Vector2(0, -HAT_Y)
	var hat := PackedVector2Array([p + Vector2(-20, 0), p + Vector2(20, 0), p + Vector2(4 * -face, -36)])
	draw_colored_polygon(hat, Color("3b4fc4"))
	draw_polyline(hat + PackedVector2Array([hat[0]]), Color("171a3a"), 4.0)
	draw_circle(p + Vector2(0, -11), 4, Color("ffe066"))
	draw_set_transform(Vector2.ZERO)

func _sprite(name: String, center: Vector2, size: float, flip := false, tint := Color.WHITE) -> void:
	var t := Sprites.tex(ART + name + ".png")
	draw_texture_rect(t, Rect2(center - Vector2(size, size) / 2.0, Vector2(-size if flip else size, size)), false, tint)

func _center(c: Vector2i) -> Vector2:
	return ORIGIN + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("0c0e1a"))
	draw_set_transform(fx.offset)
	for y in range(-1, 13):
		for x in range(-4, 18):
			var c := Vector2i(x, y)
			var inside := x > 0 and y > 0 and x < COLS - 1 and y < ROWS - 1
			_sprite("terrain_stone_block_center", _center(c), CELL + 1, false, Color(0.27, 0.3, 0.5) if inside else Color(0.13, 0.14, 0.24))
	for x in [3, 8, 12]:
		var p := _center(Vector2i(x, 1)) + Vector2(0, 6)
		var k := 1.0 + 0.06 * sin(anim_t * 9.0 + x)
		Kit.glow(self, p, 190.0 * k, Color(1.0, 0.62, 0.25, 0.4))
		_sprite("torch_on_a" if fposmod(anim_t * 5.0 + x, 2.0) < 1.0 else "torch_on_b", p, 40)
	# Ombre portée des blocs sur le mur du fond.
	for y in ROWS - 1:
		for x in COLS - 1:
			if grid[y][x] != EMPTY and (grid[y + 1][x] == EMPTY or grid[y][x + 1] == EMPTY):
				draw_rect(Rect2(ORIGIN + Vector2(x, y) * CELL + Vector2(7, 9), Vector2(CELL, CELL)), Color(0, 0, 0.05, 0.4))
	for y in ROWS:
		for x in COLS:
			var c := Vector2i(x, y)
			if grid[y][x] == STONE:
				var edge := x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1
				_sprite("bricks_grey", _center(c), CELL, (x * 7 + y * 3) % 2 == 0, Color(0.55, 0.58, 0.78) if edge else Color(0.85, 0.88, 1.0))
			elif grid[y][x] == ORANGE:
				_sprite("bricks_brown", _center(c), CELL)
	for x in lava:
		var p := _center(Vector2i(x, ROWS - 1))
		_sprite("bricks_grey", p, CELL, false, Color(2.0, 0.55, 0.2))
		draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 9)), Color("ff8a2a"))
		for i in 3:
			draw_circle(p + Vector2(-16 + i * 16, -23 - 5 * absf(sin(anim_t * 3.0 + x + i * 1.3))), 5, Color("ffc24a"))
	for c in made:
		if made[c] < 2.0 and fposmod(made[c], 0.3) < 0.15:
			draw_rect(Rect2(_center(c) - Vector2(23, 23), Vector2(46, 46)), Color(1, 1, 1, 0.5))
	if rules.foes == "portal":
		for i in 4:
			draw_arc(_center(portal), 8.0 + i * 5.0, anim_t * (3.0 - i) + i, anim_t * (3.0 - i) + i + 4.2, 16, Color("7dff8a", 0.9 - i * 0.15), 4.0)
	for h in heads:
		var p := _center(h.c)
		_sprite("bricks_grey", p, CELL, false, Color(1.3, 0.8, 0.6) if h.t > 0.8 else Color(2.2, 0.8, 0.5))
		draw_circle(p + Vector2(h.dir * 12, 6), 9, Color("20101a"))
		for s in [-1, 1]:
			draw_circle(p + Vector2(h.dir * 4 + s * 8, -10), 4, Color("ffd23f"))
	for s in shots:
		Kit.glow(self, ORIGIN + s.pos, 30, Color(1, 0.5, 0.2, 0.7))
		draw_circle(ORIGIN + s.pos, 9, Color("ff7a2a"))
		draw_circle(ORIGIN + s.pos, 5, Color("ffe9a8"))
	var dc := _center(door)
	if rules.goal == "shy" and shy_t < 3.0:
		dc += Vector2(sin(anim_t * 50.0) * 3.0, 0)
	if has_key:
		Kit.glow(self, dc, 80.0 + sin(anim_t * 5.0) * 6.0, Color(1.0, 0.9, 0.5, 0.8))
	_sprite("door_open_top" if has_key else "door_closed_top", dc, CELL)
	if not has_key:
		var kp := _center(key) + Vector2(0, sin(anim_t * 4.0) * 3.0)
		Kit.glow(self, kp, 50.0 + sin(anim_t * 4.0) * 5.0, Color(1.0, 0.9, 0.4, 0.7))
		_sprite("key_yellow", kp, 46)
	for c in gems:
		_sprite(["gem_green", "gem_blue", "gem_red"][(c.x + c.y) % 3], _center(c) + Vector2(0, sin(anim_t * 3.0 + c.x) * 2.0), 40)
	for e in enemies:
		var p: Vector2 = ORIGIN + e.pos
		var beat := fposmod(anim_t * 6.0, 2.0) < 1.0
		if e.kind == "goblin":
			var img := "slime_block_jump" if e.vy > 10.0 else ("slime_block_walk_a" if beat else "slime_block_walk_b")
			_sprite(img, p + Vector2(0, 1), CELL - 2, e.dir > 0)
		elif e.kind == "hunter":
			var fade := 0.45 if e.fall > 0.0 else 0.85
			Kit.glow(self, p, 50, Color(0.6, 0.8, 1, 0.5))
			draw_circle(p + Vector2(0, -6), 16, Color(0.85, 0.93, 1, fade))
			draw_rect(Rect2(p + Vector2(-16, -6), Vector2(32, 18)), Color(0.85, 0.93, 1, fade))
			for i in 3:
				draw_circle(p + Vector2(-11 + i * 11, 13 + 2 * sin(anim_t * 8.0 + i)), 6, Color(0.85, 0.93, 1, fade))
			for s in [-5, 5]:
				draw_circle(p + Vector2(s + e.dir * 3, -7), 4, Color("1a1c3a"))
		else:
			_sprite("fly_a" if fposmod(anim_t * 14.0, 2.0) < 1.0 else "fly_b", p + Vector2(0, sin(anim_t * 5.0) * 3.0), CELL, e.dir > 0)
	if not finished:
		var t := target_cell()
		if cell(t) != STONE:
			var q := Rect2(ORIGIN + Vector2(t) * CELL, Vector2(CELL, CELL)).grow(-3)
			draw_rect(q, Color(0.6, 0.85, 1.0, 0.12))
			draw_rect(q, Color(0.7, 0.9, 1.0, 0.5), false, 2.0)
	if safe_t <= 0.0 or fposmod(safe_t, 0.2) < 0.12:
		_hero()
	if rules.room == "dark":
		var c := ORIGIN + feet + Vector2(0, -20)
		var night := Color(0.02, 0.02, 0.08, 0.93)
		draw_arc(c, 1000, 0, TAU, 64, night, 1660.0)
		for i in 5:
			draw_arc(c, 164 - i * 12, 0, TAU, 48, Color(night, 0.78 - i * 0.16), 12.0)
		Kit.glow(self, dc if has_key else _center(key), 40, Color(1, 0.9, 0.4, 0.6))
		for e in enemies:
			for s in [-5, 5]:
				draw_circle(ORIGIN + e.pos + Vector2(s, -5), 2.5, Color("ff6a6a"))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(14, 34), "Temps" if fr else "Time", 12, Color("b8d4ff"))
	UiTheme.bar(self, Rect2(16, 46, 134, 14), time_left / time_max, Color("ff6655") if time_left < 20 else Color("4cc9f0"))
	Kit.hearts(self, Vector2(30, 150), lives)
	if rules.goal == "keys":
		for i in 4 - keys_left:
			_sprite("key_yellow", Vector2(28 + i * 32, 222), 34)
	if rules.wand == "mana":
		for i in MANA:
			draw_circle(Vector2(26 + i * 20, 190), 8, Color("171a3a"))
			draw_circle(Vector2(26 + i * 20, 190), 6, Color("7ad0ff") if i < mana else Color(1, 1, 1, 0.15))
	if has_key:
		_sprite("key_yellow", Vector2(38, 92), 52)
		UiTheme.text(self, Vector2(66, 98), "Porte !" if fr else "Door!", 12, Color("ffe066"))
