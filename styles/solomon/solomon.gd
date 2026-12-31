extends StyleBase
## Solomon's Key : la baguette crée ou efface un bloc orange devant soi ; clé, puis porte.
## Les plateformes sont espacées d'au moins deux cases : avec la magie, tout est atteignable.

const INFO := {
	"title": "Solomon's Key",
	"fr": "←→ : marcher  Haut : sauter  Espace : bloc devant  Bas + Espace : bloc plus bas",
	"en": "←→: walk  Up: jump  Space: block ahead  Down + Space: block below ahead",
	"goal_fr": "Prends la clé puis rejoins la porte, en créant et cassant des blocs orange.",
	"goal_en": "Grab the key, then reach the door by making and breaking orange blocks.",
}

const COLS := 16
const ROWS := 11
const CELL := 48.0
const ORIGIN := Vector2(172, 6)
const HALF_W := 13.0
const BODY_H := 40.0
const GRAVITY := 1400.0
const JUMP := 450.0
const SPEED := 150.0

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
var sparks: Array = []
var time_left := 100.0
var time_max := 100.0
var anim_t := 0.0
var man := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	time_max = data.params.get("solomon_time", 80.0) + 40.0
	time_left = time_max
	_generate(data.params.get("solomon_blocks", 5), data.params.get("solomon_spikes", 3))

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
	face = 1 if left else -1
	feet = Vector2((start.x + 0.5) * CELL, (start.y + 1) * CELL)
	key = _spot([start], 9.0, 5)
	door = _spot([start, key], 6.0, ROWS - 2)
	for i in n_gems:
		gems[_spot([start, key, door] + gems.keys(), 2.0, ROWS - 2)] = true
	var used := [start, key, door]
	for i in mini(4, 1 + n_enemies / 2):
		var kind := "ghost" if i % 2 == 1 else "goblin"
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
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end(false)
		return
	_move_player(delta)
	if Input.is_action_just_pressed("ui_accept"):
		_cast()
	var c := here()
	if c == key and not has_key:
		has_key = true
		GameManager.add_score(100)
	if gems.erase(c):
		GameManager.add_score(50)
	if c == door and has_key:
		_end(true)
		return
	for e in enemies.duplicate():
		_move_enemy(e, delta)
		var gap: Vector2 = (e.pos - feet + Vector2(0, BODY_H / 2)).abs()
		if not finished and e in enemies and gap.x < 26 and gap.y < 34:
			_end(false)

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
	if cell(c) == ORANGE:
		_break(c)
	elif cell(c) == EMPTY and c != door and (c != key or has_key):
		if enemies.any(func(e): return cell_of(e.pos) == c):
			return
		grid[c.y][c.x] = ORANGE
		if _blocked(feet):
			# Le bloc tient compte du corps du joueur : on le pousse sur le côté.
			feet.x = (here().x + 0.5) * CELL
		sparks.append({"c": c, "t": 0.3})

func _break(c: Vector2i) -> void:
	grid[c.y][c.x] = EMPTY
	sparks.append({"c": c, "t": 0.3})

func _move_enemy(e: Dictionary, delta: float) -> void:
	var c := cell_of(e.pos)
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
					GameManager.add_score(150)
				e.fall = 0.0
			return
	var ahead: Vector2 = e.pos + Vector2(e.dir * CELL * 0.45, 0)
	var next := cell_of(ahead)
	if cell(next) != EMPTY or (e.kind == "goblin" and cell(next + Vector2i.DOWN) == EMPTY):
		e.dir = -e.dir
	else:
		e.pos.x += e.dir * delta * (55.0 if e.kind == "goblin" else 80.0)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		man.play("win")
		GameManager.add_score(200 + int(time_left))
		level_won.emit()
	else:
		man.play("ko")
		level_lost.emit()

func _draw_man(p: Vector2, h: float, color: Color) -> void:
	draw_set_transform(p, 0.0, Vector2.ONE * h / 94.0)
	man.pos = Vector2(0, -44)
	man.draw_on(self, color, 12.0)
	var top := Vector2(0, -88)
	draw_colored_polygon([top + Vector2(-16, 0), top + Vector2(16, 0), top + Vector2(-4 * face, -30)], Color("5b8cff"))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("11131f"))
	draw_rect(Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL), Color("1b2140"))
	for y in ROWS:
		for x in COLS:
			var r := Rect2(ORIGIN + Vector2(x, y) * CELL, Vector2(CELL, CELL))
			match grid[y][x]:
				STONE:
					draw_rect(r, Color("4a5478"))
					draw_rect(r.grow(-3), Color("6f7ba6"))
					draw_line(r.position + Vector2(3, CELL / 2), r.position + Vector2(CELL - 3, CELL / 2), Color("4a5478"), 2.0)
				ORANGE:
					draw_rect(r, Color("8f4a14"))
					draw_rect(r.grow(-3), Color("e8872b"))
					draw_rect(r.grow(-13), Color("f5b061"))
	var dp := ORIGIN + Vector2(door) * CELL
	draw_rect(Rect2(dp + Vector2(7, 3), Vector2(34, 45)), Color("caa04a"))
	draw_rect(Rect2(dp + Vector2(11, 8), Vector2(26, 40)), Color("fff2b0") if has_key else Color("4b2d12"))
	if not has_key:
		draw_circle(dp + Vector2(24, 26), 4, Color("caa04a"))
		var kp := ORIGIN + (Vector2(key) + Vector2(0.5, 0.5)) * CELL + Vector2(0, sin(anim_t * 4.0) * 3.0)
		draw_arc(kp + Vector2(-8, 0), 7, 0, TAU, 16, Color("ffe066"), 4.0)
		draw_line(kp, kp + Vector2(16, 0), Color("ffe066"), 4.0)
		draw_line(kp + Vector2(14, 0), kp + Vector2(14, 8), Color("ffe066"), 4.0)
		draw_line(kp + Vector2(8, 0), kp + Vector2(8, 6), Color("ffe066"), 4.0)
	for c in gems:
		var p := ORIGIN + (Vector2(c) + Vector2(0.5, 0.5)) * CELL
		draw_colored_polygon([p + Vector2(0, -11), p + Vector2(10, 0), p + Vector2(0, 11), p + Vector2(-10, 0)], Color("44e0c0"))
	for e in enemies:
		var p: Vector2 = ORIGIN + e.pos
		if e.kind == "goblin":
			draw_circle(p + Vector2(0, -8), 12, Color("56c23d"))
			draw_rect(Rect2(p + Vector2(-9, 2), Vector2(18, 14)), Color("8a4b2a"))
			var step := sin(anim_t * 12.0) * 4.0
			draw_line(p + Vector2(-5, 16), p + Vector2(-5 + step, 24), Color("56c23d"), 5.0)
			draw_line(p + Vector2(5, 16), p + Vector2(5 - step, 24), Color("56c23d"), 5.0)
			draw_circle(p + Vector2(e.dir * 5, -10), 3, Color("201010"))
		else:
			var sway := sin(anim_t * 5.0) * 3.0
			draw_circle(p + Vector2(0, sway - 4), 15, Color("d9c8ff"))
			draw_colored_polygon([p + Vector2(-15, sway - 4), p + Vector2(15, sway - 4), p + Vector2(-e.dir * 16, sway + 19)], Color("d9c8ff"))
			for sx in [-3, 5]:
				draw_circle(p + Vector2(e.dir * sx, sway - 6), 3, Color("3a1a6a"))
	if not finished:
		var t := target_cell()
		if cell(t) != STONE:
			draw_rect(Rect2(ORIGIN + Vector2(t) * CELL, Vector2(CELL, CELL)).grow(-2), Color(1, 1, 1, 0.22), false, 2.0)
	_draw_man(ORIGIN + feet, BODY_H, Color.WHITE)
	for s in sparks:
		var p := ORIGIN + (Vector2(s.c) + Vector2(0.5, 0.5)) * CELL
		for i in 8:
			draw_circle(p + Vector2.from_angle(i * TAU / 8) * (0.3 - s.t) * 110.0, 4, Color("ffe9a8"))
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_string(font, Vector2(12, 30), "Temps" if fr else "Time", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("b8c4e0"))
	draw_rect(Rect2(12, 40, 140, 12), Color("2a3050"))
	draw_rect(Rect2(12, 40, 140 * time_left / time_max, 12), Color("ff6655") if time_left < 20 else Color("66ddff"))
	draw_string(font, Vector2(12, 84), ("Clé" if fr else "Key") if not has_key else ("Porte !" if fr else "Door!"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffe066"))
