extends "res://styles/side_base.gd"
## Super Mario : courir, sauter sur les ennemis, frapper les blocs « ? », atteindre le drapeau.

const INFO := {
	"title": "Super Jumpman",
	"fr": "←→ : courir   Haut ou X : sauter   Espace : boule de feu (avec la fleur)",
	"en": "←→: run   Up or X: jump   Space: fireball (with the flower)",
	"goal_fr": "Atteins le drapeau. Écrase les ennemis et frappe les blocs « ? ».",
	"goal_en": "Reach the flag. Stomp the enemies and hit the ? blocks.",
}

const TS := 40.0
const ROWS := 14
const GROUND := 11       # ligne du sol moyen
const EMPTY := 0
const DIRT := 1
const BRICK := 2
const QUESTION := 3
const USED := 4
const PIPE := 5
const STONE := 6

var cols := 120
var grid: Array = []     # grid[x][y]
var content := {}        # case d'un bloc « ? » -> objet
var enemies: Array = []
var items: Array = []
var coins: Array = []
var fires: Array = []
var debris: Array = []
var power := 0           # 0 petit, 1 grand, 2 fleur
var star := 0.0
var fire_cd := 0.0
var flag_x := 0.0
var _loot := ["mushroom", "flower", "star", "coin", "flower", "coin"]

func setup(data: LevelData) -> void:
	init_side(data, 4242)
	cols = data.params.get("plat_width", 120)
	gravity = 2000.0
	time_left = 150.0
	hp_max = 0
	_generate()
	feet = Vector2(2.5 * TS, _top(2) * TS)
	flag_x = (cols - 5) * TS
	_set_power(0)
	pose_man()

func _set_power(n: int) -> void:
	power = n
	tall = 38.0 if n == 0 else 54.0
	man_scale = 0.45 if n == 0 else 0.62

# --- Niveau ---

func _generate() -> void:
	grid.clear()
	for x in cols:
		var c := []
		c.resize(ROWS)
		c.fill(EMPTY)
		grid.append(c)
	var h := GROUND
	var x := 0
	x = _ground(x, 9, h)
	x = _blocks(x, h)
	var last := -1
	while x < cols - 22:
		var k := rng.randi_range(0, 6)
		if k == last:
			k = (k + 1) % 7
		last = k
		match k:
			0:
				x = _blocks(x, h)
			1:
				x += rng.randi_range(2, 3)
			2:
				for i in 2:
					x += 3
					var up := rng.randi_range(0, 1)
					for j in 2:
						_put(x + j, h - up, STONE)
					x += 2
				x += 3
			3:
				var ph := rng.randi_range(1, 2)
				for i in 2:
					for y in ph:
						_put(x + 3 + i, h - 1 - y, PIPE)
				_foe(x + 6, h)
				x = _ground(x, 8, h)
			4:
				h = clampi(h + (1 if rng.randf() < 0.5 else -1), GROUND - 2, GROUND + 1)
				_foe(x + 4, h)
			5:
				var s := rng.randi_range(2, 4)
				for i in s:
					for y in i + 1:
						_put(x + 2 + i, h - 1 - y, STONE)
				x = _ground(x, s + 2, h)
				x += rng.randi_range(0, 2)
			6:
				_foe(x + 3, h)
				_foe(x + 5, h)
				for i in 4:
					coins.append(Vector2((x + 2.5 + i) * TS, (h - 2) * TS))
				x = _ground(x, 7, h)
		x = _ground(x, rng.randi_range(4, 6), h)
	# Escalier final, comme il se doit.
	for i in 4:
		for y in i + 1:
			_put(cols - 14 + i, h - 1 - y, STONE)
	_ground(x, cols - x, h)

func _put(x: int, y: int, t: int) -> void:
	if x >= 0 and x < cols and y >= 0 and y < ROWS:
		grid[x][y] = t

func _ground(x: int, n: int, h: int) -> int:
	for i in n:
		for y in range(h, ROWS):
			_put(x + i, y, DIRT)
	return x + n

func _foe(x: int, h: int) -> void:
	enemies.append({"pos": Vector2((x + 0.5) * TS, h * TS), "vel": Vector2(-60, 0), "dead": 0.0, "man": null})

func _blocks(x: int, h: int) -> int:
	var n := rng.randi_range(3, 5)
	var q := rng.randi_range(0, n - 1)
	for i in n:
		_put(x + 2 + i, h - 4, QUESTION if i == q else BRICK)
	content[Vector2i(x + 2 + q, h - 4)] = _loot[content.size() % _loot.size()]
	if content.size() > 1:
		_foe(x + 6, h)
	return _ground(x, n + 4, h)

func _cell(x: int, y: int) -> int:
	if x < 0 or x >= cols:
		return STONE
	return grid[x][y] if y >= 0 and y < ROWS else EMPTY

func _top(x: int) -> int:
	for y in ROWS:
		if grid[x][y] == DIRT:
			return y
	return ROWS

func solids(area: Rect2) -> Array:
	var out := []
	for x in range(floori(area.position.x / TS), floori(area.end.x / TS) + 1):
		for y in range(floori(area.position.y / TS), floori(area.end.y / TS) + 1):
			if _cell(x, y) != EMPTY:
				out.append(Rect2(x * TS, y * TS, TS, TS))
	return out

# --- Jeu ---

func tick(delta: float) -> void:
	star = maxf(0.0, star - delta)
	fire_cd = maxf(0.0, fire_cd - delta)
	run(230.0, delta)
	jump("jump", 840.0, delta)
	move(delta)
	pose_man()
	if roof != null:
		_bump(Vector2i(int(roof.position.x / TS), int(roof.position.y / TS)))
	if power == 2 and Input.is_action_just_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.25
		strike(man, "punch", 0.2)
		fires.append({"pos": feet + Vector2(face * 18, -30), "vel": Vector2(face * 420, 60), "dead": false})
	_update_enemies(delta)
	_update_items(delta)
	_update_fires(delta)
	follow_x(cols * TS, delta)
	if finished:
		return
	if feet.y > ROWS * TS + 60:
		die()
	elif feet.x >= flag_x:
		end(true, 300 + int(time_left))

func _bump(c: Vector2i) -> void:
	var t := _cell(c.x, c.y)
	var at := Vector2((c.x + 0.5) * TS, c.y * TS)
	if t == QUESTION:
		grid[c.x][c.y] = USED
		var kind: String = content.get(c, "coin")
		if kind == "coin":
			GameManager.add_score(50)
			debris.append({"pos": at, "vel": Vector2(0, -420), "t": 0.5, "coin": true})
		else:
			items.append({"pos": at, "vel": Vector2(90, -200), "kind": kind, "taken": false})
	elif t == BRICK:
		for e in enemies:
			if e.dead == 0.0 and absf(e.pos.x - at.x) < 30 and absf(e.pos.y - at.y) < 6:
				_kill(e, Vector2(60, -300))
		if power > 0:
			grid[c.x][c.y] = EMPTY
			GameManager.add_score(10)
			for i in 4:
				debris.append({"pos": at + Vector2(-10 + (i % 2) * 20, 10 + (i / 2) * 14), "vel": Vector2(-90 + (i % 2) * 180, -380 + (i / 2) * 120), "t": 0.8, "coin": false})

func _kill(e: Dictionary, v := Vector2.ZERO) -> void:
	e.dead = 0.001
	e.fall = v != Vector2.ZERO
	e.vel = v
	GameManager.add_score(50)

func _update_enemies(delta: float) -> void:
	for e in enemies:
		if e.dead > 0.0:
			e.dead += delta
			if e.fall:
				e.vel.y += gravity * delta
				e.pos += e.vel * delta
			continue
		if e.pos.x > cam.x + PW + 60 or e.pos.x < cam.x - 200:
			continue
		e.vel.y += gravity * delta
		var before: float = e.vel.x
		var s := slide(e.pos, e.vel, 15, 28, delta)
		e.pos = s.pos
		e.vel = s.vel
		if s.wall != 0:
			e.vel.x = -before
		elif s.ground and solids(Rect2(e.pos.x + signf(before) * 16, e.pos.y + 4, 1, 1)).is_empty():
			e.vel.x = -before
		if not box().intersects(Rect2(e.pos - Vector2(15, 28), Vector2(30, 28))):
			continue
		if star > 0.0:
			_kill(e, Vector2(face * 120, -400))
		elif vel.y > 0.0 and feet.y < e.pos.y - 8:
			_kill(e)
			vel.y = -620.0 if Input.is_action_pressed("jump") else -400.0
		elif invuln <= 0.0:
			if power > 0:
				_set_power(0)
				invuln = 2.0
			else:
				die()
				return

func _update_items(delta: float) -> void:
	for c in coins.duplicate():
		if box().grow(8).has_point(c):
			coins.erase(c)
			GameManager.add_score(10)
	for it in items:
		it.vel.y += 1200.0 * delta
		var before: float = it.vel.x
		var s := slide(it.pos, it.vel, 14, 28, delta)
		it.pos = s.pos
		it.vel = s.vel
		if s.wall != 0:
			it.vel.x = -before
		elif it.kind == "star" and s.ground:
			it.vel.y = -480.0
		if box().intersects(Rect2(it.pos - Vector2(14, 28), Vector2(28, 28))):
			it.taken = true
			GameManager.add_score(100)
			match it.kind:
				"mushroom":
					_set_power(maxi(power, 1))
				"flower":
					_set_power(2)
				"star":
					star = 8.0
	items = items.filter(func(i): return not i.taken and i.pos.y < PH + 100)

func _update_fires(delta: float) -> void:
	for f in fires:
		f.vel.y += 1500.0 * delta
		var s := slide(f.pos, f.vel, 6, 12, delta)
		f.pos = s.pos
		f.vel = s.vel
		if s.ground:
			f.vel.y = -330.0
		if s.wall != 0 or absf(f.pos.x - feet.x) > 700 or f.pos.y > PH + 50:
			f.dead = true
		for e in enemies:
			if e.dead == 0.0 and Rect2(e.pos - Vector2(20, 34), Vector2(40, 38)).has_point(f.pos):
				_kill(e, Vector2(signf(f.vel.x) * 100, -350))
				f.dead = true
				break
	fires = fires.filter(func(f): return not f.dead)

func after(delta: float) -> void:
	for d in debris:
		d.t -= delta
		d.vel.y += 1500.0 * delta
		d.pos += d.vel * delta
	debris = debris.filter(func(d): return d.t > 0.0)

# --- Dessin ---

func _draw() -> void:
	draw_back(Color("5a8fe6"))
	for i in 9:
		var x := fposmod(i * 260.0 - cam.x * 0.3, 2340.0) - 200.0
		draw_circle(Vector2(x, 520), 110 + (i * 37) % 60, Color("79aee9"))
		var cx := fposmod(i * 310.0 - cam.x * 0.15, 2790.0) - 100.0
		for j in 3:
			draw_circle(Vector2(cx + j * 24, 90 + (i * 53) % 110 - (j % 2) * 10), 20, Color(1, 1, 1, 0.75))
	for x in range(int(cam.x / TS), mini(cols, int((cam.x + PW) / TS) + 1)):
		for y in ROWS:
			_draw_tile(x, y)
	for c in coins:
		draw_circle(c - cam, 10, Color("a87000"))
		draw_circle(c - cam, 8, Color("ffd83a"))
	draw_flag(Vector2(flag_x, _top(cols - 5) * TS))
	for it in items:
		_draw_item(it.kind, it.pos + Vector2(0, -14) - cam)
	for e in enemies:
		_draw_foe(e)
	for f in fires:
		draw_circle(f.pos + Vector2(0, -6) - cam, 8, Color("ff7a1a"))
		draw_circle(f.pos + Vector2(0, -6) - cam, 4, Color("ffee88"))
	for d in debris:
		if d.coin:
			draw_circle(d.pos - cam, 9, Color("ffd83a"))
		else:
			draw_rect(Rect2(d.pos - cam - Vector2(6, 6), Vector2(12, 12)), Color("b0562a"))
	var col := [Color("ff4040"), Color("ff4040"), Color("fff0e0")][power] as Color
	if star > 0.0:
		col = Color.from_hsv(fposmod(star * 3.0, 1.0), 0.6, 1.0)
	draw_hero(col)
	draw_progress(feet.x / flag_x)
	draw_clock()

func _draw_tile(x: int, y: int) -> void:
	var t: int = grid[x][y]
	if t == EMPTY:
		return
	var r := Rect2(Vector2(x, y) * TS - cam, Vector2(TS, TS))
	match t:
		DIRT:
			draw_rect(r, Color("a8683a"))
			draw_rect(Rect2(r.position + Vector2(6, 14), Vector2(12, 6)), Color("8a5228"))
			draw_rect(Rect2(r.position + Vector2(24, 28), Vector2(10, 5)), Color("8a5228"))
			if _cell(x, y - 1) != DIRT:
				draw_rect(Rect2(r.position, Vector2(TS, 9)), Color("58c446"))
		PIPE:
			draw_rect(r, Color("2fa33a"))
			if _cell(x, y - 1) != PIPE:
				draw_rect(Rect2(r.position, Vector2(TS, 14)), Color("46d052"))
			if _cell(x - 1, y) != PIPE:
				draw_rect(Rect2(r.position + Vector2(6, 0), Vector2(6, TS)), Color("8cf094"))
		BRICK:
			draw_rect(r.grow(-1), Color("c0622e"))
			draw_line(r.position + Vector2(1, 20), r.position + Vector2(39, 20), Color("6b3012"), 2.0)
			draw_line(r.position + Vector2(20, 1), r.position + Vector2(20, 20), Color("6b3012"), 2.0)
			draw_line(r.position + Vector2(10, 20), r.position + Vector2(10, 39), Color("6b3012"), 2.0)
		QUESTION:
			draw_rect(r.grow(-1), Color("7a4a00"))
			draw_rect(r.grow(-4), Color("ffc83a"))
			text(r.position + Vector2(11, 31), "?", 20)
		USED:
			draw_rect(r.grow(-1), Color("6b5236"))
			draw_rect(r.grow(-5), Color("836a4c"))
		STONE:
			draw_rect(r.grow(-0.5), Color("7c5a40"))
			draw_rect(Rect2(r.position + Vector2(4, 4), Vector2(30, 28)), Color("a98463"))

func _draw_item(kind: String, p: Vector2) -> void:
	match kind:
		"mushroom":
			draw_rect(Rect2(p + Vector2(-7, 0), Vector2(14, 13)), Color("ffe2b8"))
			draw_circle(p + Vector2(0, -2), 14, Color("e02828"))
			draw_circle(p + Vector2(-6, -5), 4, Color.WHITE)
			draw_circle(p + Vector2(6, -5), 4, Color.WHITE)
		"flower":
			draw_rect(Rect2(p + Vector2(-2, 0), Vector2(4, 14)), Color("2fa33a"))
			draw_circle(p + Vector2(0, -4), 11, Color("ff7a1a"))
			draw_circle(p + Vector2(0, -4), 6, Color("fff0a0"))
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(p + Vector2.UP.rotated(i * PI / 5.0) * (15.0 if i % 2 == 0 else 7.0))
			draw_colored_polygon(pts, Color("ffe83a"))

func _draw_foe(e: Dictionary) -> void:
	var p: Vector2 = e.pos - cam
	if e.dead > 0.0 and not e.fall:
		if e.dead < 0.5:
			draw_rect(Rect2(p + Vector2(-16, -8), Vector2(32, 8)), Color("8a4620"))
		return
	if p.x < -40 or p.x > PW + 40:
		return
	var s := -1.0 if e.dead > 0.0 else 1.0
	var c := p + Vector2(0, -16)
	draw_circle(c + Vector2(0, -4 * s), 16, Color("8a4620"))
	draw_rect(Rect2(c + Vector2(-9, 4 if s > 0 else -14), Vector2(18, 10)), Color("f0c890"))
	var step := sin(e.pos.x * 0.25) * 4.0
	draw_circle(c + Vector2(-8 + step, 14 * s), 5, Color("30180c"))
	draw_circle(c + Vector2(8 + step, 14 * s), 5, Color("30180c"))
	for i in [-1, 1]:
		draw_circle(c + Vector2(i * 6, -5 * s), 4.5, Color.WHITE)
		draw_circle(c + Vector2(i * 5, -4 * s), 2, Color.BLACK)
