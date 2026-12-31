extends StyleBase

const INFO := {
	"title": "Mille-Pattes Pressé",
	"title_en": "Hurried Millipede",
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
	for i in 34:
		shrooms[Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(2, ROWS - 3))] = 4
	_spawn_wave()

func _spawn_wave() -> void:
	wave += 1
	speed = 6.5 + wave * 1.2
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
	fx.update(delta)
	queue_redraw()
	glow.queue_redraw()
	man.update(delta)
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	_move_player(delta)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and bullets.size() < 3:
		fire_cd = 0.15
		Sfx.play("laser", 1.2)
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
		fx.popup(spider.p, "+20")
		spider = {}
		GameManager.add_score(20)
		return true
	if not flea.is_empty() and flea.p.distance_to(b) < 18:
		_boom(flea.p, Color("66ccff"))
		fx.popup(flea.p, "+15")
		flea = {}
		GameManager.add_score(15)
		return true
	var c := cell_of(b)
	if shrooms.has(c):
		shrooms[c] -= 1
		Sfx.play("tap")
		fx.burst(center(c), Color("ff8a7a"), 4, 90, 3)
		if shrooms[c] <= 0:
			shrooms.erase(c)
			GameManager.add_score(1)
		return true
	return false

func _split(cp: Dictionary, i: int) -> void:
	var c: Vector2i = cp.cells[i]
	_boom(seg_pos(cp, i), Color("66ff66"))
	GameManager.add_score(10 if i == 0 else 5)
	fx.popup(seg_pos(cp, i), "+10" if i == 0 else "+5", Color("ffe66b"), 11)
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
			spider_t = rng.randf_range(6.0, 10.0)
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
	var hit: bool = (not spider.is_empty() and spider.p.distance_to(pos) < 23) or (not flea.is_empty() and flea.p.distance_to(pos) < 20)
	for cp in cents:
		for i in cp.cells.size():
			hit = hit or seg_pos(cp, i).distance_to(pos) < 17
	if not hit:
		return
	hits -= 1
	invuln = 2.5
	spider = {}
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
		_spr("mushroom_red" if k > 0.5 else "mushroom_brown", p + Vector2(0, 11 - s * 0.5), Vector2(s, s))
	for cp in cents:
		for i in range(cp.cells.size() - 1, -1, -1):
			var p := seg_pos(cp, i)
			if p.y < OY - 14:
				continue
			var w := sin(t * 18.0 + i * 1.3) * 4.0
			for k in [-1, 1]:
				_leg(p + Vector2(k * 6, 4), p + Vector2(k * 10, 9), p + Vector2(k * 11 + w * k, 14), Color("ffb347"), 2.0)
			p.y += sin(t * 14.0 - i * 0.9) * 1.5
			_ball(p, 11.0, Color("ff5a4a") if i == 0 else (Color("5fd84e") if i % 2 else Color("a6e84a")))
			if i == 0:
				for k in [-1, 1]:
					_leg(p + Vector2(k * 4, -9), p + Vector2(k * 7, -15), p + Vector2(k * 10 + w * 0.4, -17), Color("ffb347"), 1.5)
					draw_circle(p + Vector2(k * 4.5 + cp.dir * 2, 0), 4.6, INK)
					draw_circle(p + Vector2(k * 4.5 + cp.dir * 2, 0), 3.6, Color.WHITE)
					draw_circle(p + Vector2(k * 4.5 + cp.dir * 3.4, 0.6), 1.8, INK)
	if not spider.is_empty():
		var q: Vector2 = spider.p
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
	if not flea.is_empty():
		_spr("fly_a" if fmod(t, 0.12) < 0.06 else "fly_b", flea.p, Vector2(48, 48), Color.WHITE, 0.5)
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
		_spr("glow", b + Vector2(4, 0), Vector2(26, 60), Color(1.0, 0.8, 0.3), 0.0, glow)
		glow.draw_line(b + Vector2(4, -8), b + Vector2(4, 8), Color("fff6c0"), 4.0, true)
	# Lucioles, et lune sur la pelouse.
	for i in 9:
		var p := Vector2(480 + sin(t * 0.23 + i * 2.1) * (180 + i * 25), 290 + cos(t * 0.31 + i * 1.3) * 210)
		_spr("glow", p, Vector2(26, 26), Color(0.9, 1.0, 0.4, 0.25 + 0.25 * sin(t * 2.0 + i * 1.7)), 0.0, glow)
	_spr("glow", Vector2(480, 250), Vector2(1500, 900), Color(0.25, 0.4, 0.6, 0.28), 0.0, glow)
	if hits > 0:
		_spr("glow", pos, Vector2(230, 230), Color(1.0, 0.85, 0.5, 0.13), 0.0, glow)
