extends StyleBase

const INFO := {
	"title": "Centipede",
	"fr": "Flèches : bouger   Espace (maintenu) : tirer",
	"en": "Arrows: move   Space (hold): shoot",
	"goal_fr": "Détruis tous les segments. Chaque segment touché devient un champignon.",
	"goal_en": "Destroy every segment. Each segment hit turns into a mushroom.",
}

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
var spider := {}
var flea := {}
var fx: Array = []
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
	hits = data.params.get("player_hits", 3)
	waves = 3 if data.params.get("cp_time", 90.0) < 100.0 else 4
	for i in 34:
		shrooms[Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(2, ROWS - 3))] = 4
	_spawn_wave()

func _spawn_wave() -> void:
	wave += 1
	speed = 7.0 + wave * 1.5
	var n := 9 + wave
	var cells: Array = []
	for i in n:
		cells.append(Vector2i(COLS / 2, -i))
	cents.append(_cent(cells, 1 if wave % 2 else -1))
	for i in wave - 1:
		cents.append(_cent([Vector2i(4 + i * 10, -2)], 1))

func _cent(cells: Array, dir: int) -> Dictionary:
	return {"cells": cells, "prev": cells.duplicate(), "dir": dir, "v": 1, "acc": 0.0}

func center(c: Vector2) -> Vector2:
	return Vector2(OX + (c.x + 0.5) * CELL, OY + (c.y + 0.5) * CELL)

func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - OX) / CELL), floori((p.y - OY) / CELL))

## Position affichée d'un segment, entre deux cases.
func seg_pos(cp: Dictionary, i: int) -> Vector2:
	return center(Vector2(cp.prev[i]).lerp(Vector2(cp.cells[i]), cp.acc))

func _physics_process(delta: float) -> void:
	t += delta
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)
	queue_redraw()
	man.update(delta)
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	_move_player(delta)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and bullets.size() < 2:
		fire_cd = 0.2
		bullets.append(pos + Vector2(0, -20))
	_step_bullets(delta)
	for cp in cents:
		cp.acc += delta * speed
		while cp.acc >= 1.0:
			cp.acc -= 1.0
			_move_cent(cp)
	_step_spider(delta)
	_step_flea(delta)
	_check_hit()
	if cents.is_empty() and not finished:
		if wave >= waves:
			finished = true
			man.play("win")
			GameManager.add_score(200)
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
	for i in bullets.size():
		# Deux demi-pas : une balle ne saute jamais par-dessus une case.
		for half in 2:
			bullets[i].y -= 860.0 * delta / 2.0
			if bullets[i].y > OY and _bullet_hits(bullets[i]):
				bullets[i].y = -99.0
				break
	bullets = bullets.filter(func(b): return b.y > OY)

func _bullet_hits(b: Vector2) -> bool:
	for cp in cents:
		for i in cp.cells.size():
			if absf(seg_pos(cp, i).x - b.x) < 14 and absf(seg_pos(cp, i).y - b.y) < 13:
				_split(cp, i)
				return true
	if not spider.is_empty() and spider.p.distance_to(b) < 22:
		_boom(spider.p, Color("ff66cc"))
		spider = {}
		GameManager.add_score(20)
		return true
	if not flea.is_empty() and flea.p.distance_to(b) < 18:
		_boom(flea.p, Color("66ccff"))
		flea = {}
		GameManager.add_score(15)
		return true
	var c := cell_of(b)
	if shrooms.has(c):
		shrooms[c] -= 1
		if shrooms[c] <= 0:
			shrooms.erase(c)
			GameManager.add_score(1)
		return true
	return false

func _split(cp: Dictionary, i: int) -> void:
	var c: Vector2i = cp.cells[i]
	_boom(seg_pos(cp, i), Color("66ff66"))
	GameManager.add_score(10 if i == 0 else 5)
	if c.y >= 0 and c.y < ROWS and c != cell_of(pos):
		shrooms[c] = 4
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
	if head.y < 0:
		nxt = head + Vector2i(0, 1)
	elif nxt.x < 0 or nxt.x >= COLS or shrooms.has(nxt):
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

func _step_spider(delta: float) -> void:
	if spider.is_empty():
		spider_t -= delta
		if spider_t <= 0.0:
			spider_t = rng.randf_range(5.0, 9.0)
			var side := 1 if rng.randf() < 0.5 else -1
			spider = {"p": Vector2(PW / 2 - side * (COLS * CELL / 2 - 5), OY + 16 * CELL), "vx": side * 90.0, "vy": 150.0, "cd": 0.5}
		return
	spider.cd -= delta
	if spider.cd <= 0.0:
		spider.cd = rng.randf_range(0.3, 0.8)
		spider.vy = 150.0 if rng.randf() < 0.5 else -150.0
	spider.p += Vector2(spider.vx, spider.vy) * delta
	if spider.p.y < OY + 13 * CELL or spider.p.y > OY + ROWS * CELL - 14:
		spider.vy = 150.0 if spider.p.y < OY + 14 * CELL else -150.0
	shrooms.erase(cell_of(spider.p))
	if absf(spider.p.x - PW / 2) > COLS * CELL / 2:
		spider = {}

func _step_flea(delta: float) -> void:
	if flea.is_empty():
		flea_t -= delta
		if flea_t <= 0.0:
			flea_t = 7.0
			if shrooms.keys().filter(func(c): return c.y >= ZONE - 2).size() < 6:
				flea = {"p": center(Vector2(rng.randi_range(1, COLS - 2), 0))}
		return
	var before := cell_of(flea.p)
	flea.p.y += 230.0 * delta
	var c := cell_of(flea.p)
	if c != before and c.y < ROWS - 2 and rng.randf() < 0.35 and not shrooms.has(before):
		shrooms[before] = 4
	if c.y >= ROWS:
		flea = {}

func _check_hit() -> void:
	if invuln > 0.0:
		return
	var hit: bool = (not spider.is_empty() and spider.p.distance_to(pos) < 26) or (not flea.is_empty() and flea.p.distance_to(pos) < 20)
	for cp in cents:
		for i in cp.cells.size():
			hit = hit or seg_pos(cp, i).distance_to(pos) < 19
	if not hit:
		return
	hits -= 1
	invuln = 2.5
	spider = {}
	_boom(pos, Color("ffee66"))
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2, c: Color) -> void:
	for i in 10:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 10) * rng.randf_range(30, 150), "t": 0.4, "c": c})

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("040a04"))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color("0a160a"))
	draw_rect(Rect2(OX, OY + ZONE * CELL, COLS * CELL, (ROWS - ZONE) * CELL), Color("0f2414"))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color(palette.get("wall", "00ffff")), false, 2.0)
	for c in shrooms:
		var k: float = shrooms[c] / 4.0
		var p := center(c)
		var tex := Sprites.tex(DIR + "mushroom.png")
		var size := tex.get_size()
		# Le champignon rétrécit par le bas à chaque tir reçu.
		draw_texture_rect_region(tex, Rect2(p - Vector2(11, 10), Vector2(22, 20 * k)), Rect2(0, 0, size.x, size.y * k))
	for cp in cents:
		for i in range(cp.cells.size() - 1, -1, -1):
			var p := seg_pos(cp, i)
			if p.y < OY:
				continue
			var w := sin(t * 18.0 + i) * 4.0
			draw_line(p + Vector2(-7, 0), p + Vector2(-7 + w, 13), Color("ffaa33"), 2.0)
			draw_line(p + Vector2(7, 0), p + Vector2(7 - w, 13), Color("ffaa33"), 2.0)
			draw_circle(p, 11, Color("ff5533") if i == 0 else Color("55dd44"))
			draw_circle(p, 6, Color("ff9966") if i == 0 else Color("99ff77"))
			if i == 0:
				for s in [-1, 1]:
					draw_circle(p + Vector2(cp.dir * 5, s * 5), 3, Color.WHITE)
					draw_circle(p + Vector2(cp.dir * 6, s * 5), 1.5, Color.BLACK)
	if not spider.is_empty():
		for i in 4:
			for s in [-1, 1]:
				var knee: Vector2 = spider.p + Vector2(s * 15, -14 + i * 7 + sin(t * 20 + i) * 3)
				draw_line(spider.p, knee, Color("ff66cc"), 2.0)
				draw_line(knee, knee + Vector2(s * 6, 9), Color("ff66cc"), 2.0)
		draw_circle(spider.p, 9, Color("cc2288"))
		draw_circle(spider.p + Vector2(-3, -2), 2, Color.WHITE)
		draw_circle(spider.p + Vector2(3, -2), 2, Color.WHITE)
	if not flea.is_empty():
		draw_circle(flea.p, 9, Color("66ccff"))
		draw_circle(flea.p + Vector2(0, 4), 3, Color.WHITE)
	for b in bullets:
		draw_rect(Rect2(b.x - 2, b.y - 7, 4, 14), Color("ffff88"))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		draw_set_transform(pos, 0.0, Vector2(0.42, 0.42))
		man.draw_on(self, Color(palette.get("player", "ffee00")), 8.0)
		draw_set_transform(Vector2.ZERO)
		draw_line(pos + Vector2(0, -8), pos + Vector2(0, -26), Color.WHITE, 5.0)
	for f in fx:
		draw_circle(f.p, 6.0 * f.t + 1.0, Color(f.c, f.t * 2.5))
	var font := UiTheme.font()
	var left := 0
	for cp in cents:
		left += cp.cells.size()
	var fr := SaveSystem.lang == "fr"
	draw_string(font, Vector2(OX, 30), ("VIES %d" if fr else "LIVES %d") % hits, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, Vector2(0, 30), ("VAGUE %d/%d" if fr else "WAVE %d/%d") % [wave, waves], HORIZONTAL_ALIGNMENT_CENTER, PW, 14, Color("66ff66"))
	draw_string(font, Vector2(0, 30), ("SEGMENTS %d") % left, HORIZONTAL_ALIGNMENT_RIGHT, PW - OX, 14, Color.WHITE)
