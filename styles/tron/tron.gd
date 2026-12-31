extends StyleBase
## Tron : motos de lumière sur une grille ; chaque moto laisse un mur derrière elle.

const INFO := {
	"title": "Motos Fluo",
	"title_en": "Neon Bikes",
	"fr": "Flèches : tourner   Espace (maintenir) : turbo",
	"en": "Arrows: turn   Space (hold): turbo",
	"goal_fr": "Ne touche aucun mur de lumière et fais tomber les trois motos rivales.",
	"goal_en": "Don't touch any light wall, and make all three rival bikes crash.",
	"stick4": true,
}

const Kit := preload("res://styles/kit.gd")
const CELL := 12.0
const COLS := 76
const ROWS := 38
const ORIGIN := Vector2(24, 60)
const DIRS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const COLORS := [Color("4fe0ff"), Color("ff8a2a"), Color("ff3f7a"), Color("b6ff3c")]
const WALL_UP := Vector2(0, -11)
const GRACE := 0.2  # arrêt devant un mur avant l'accident

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var clock := 0.0
var time_left := 60.0
var ready_t := 1.3
var grid := {}  # case -> indice de moto
var bikes: Array = []  # {id, cell, from, dir, t, trail, alive, fade, jam}
var turbo := 1.0
var lives := 3
var turns: Array[Vector2i] = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1982
	time_left = data.params.get("tn_time", 60.0) + 30.0
	_round([1, 2, 3])

func _round(rivals: Array) -> void:
	grid = {}
	bikes = []
	ready_t = 1.3
	turbo = 1.0
	turns.clear()
	var y := rng.randi_range(14, 23)
	_bike(0, Vector2i(8, y), Vector2i.RIGHT)
	var spots := [[Vector2i(COLS - 8, 6), Vector2i.DOWN], [Vector2i(COLS - 8, ROWS - 7), Vector2i.UP], [Vector2i(COLS - 16, 19), Vector2i.UP if y < 19 else Vector2i.DOWN]]
	for i in rivals.size():
		_bike(rivals[i], spots[i][0], spots[i][1])

func _bike(id: int, c: Vector2i, d: Vector2i) -> void:
	bikes.append({"id": id, "cell": c, "from": c - d, "dir": d, "t": 1.0, "trail": [c - d, c], "alive": true, "fade": 1.0, "jam": 0.0, "nerve": rng.randf_range(0.3, 0.8)})
	grid[c] = id
	grid[c - d] = id

func open_cell(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS and not grid.has(c)

func at(c: Vector2) -> Vector2:
	return ORIGIN + (c + Vector2(0.5, 0.5)) * CELL

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	queue_redraw()
	for b in bikes:
		if not b.alive:
			b.fade = maxf(0.0, b.fade - delta * 1.6)
	if finished:
		return
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			Sfx.play("tick")
			turns.append(KEYS[k])
			if turns.size() > 2:
				turns.pop_front()
	if ready_t > 0.0:
		ready_t -= delta
		return
	time_left -= delta
	var speed := minf(24.0, 15.5 + clock * 0.1)
	var boost := Input.is_action_pressed("ui_accept") and turbo > 0.02
	turbo = maxf(0.0, turbo - delta * 0.5) if boost else minf(1.0, turbo + delta * 0.14)
	var me: Dictionary = bikes[0]
	for b in bikes:
		if not b.alive:
			continue
		b.t += delta * speed * (1.6 if b.id == 0 and boost else 1.0)
		while b.t >= 1.0 and b.alive:
			if not _advance(b, delta):
				break
			b.t -= 1.0
		if boost and b.id == 0 and Engine.get_physics_frames() % 3 == 0:
			fx.puff(_pos(b), Color(COLORS[0], 0.35), 1)
	if not me.alive:
		lives -= 1
		if lives <= 0:
			finished = true
			level_lost.emit()
			return
		var left: Array = []
		for b in bikes:
			if b.id > 0 and b.alive:
				left.append(b.id)
		if left:
			_round(left)
			if lives == 1:
				fx.popup(Vector2(480, 200), "Dernière moto !" if SaveSystem.lang == "fr" else "Last bike!", Color("ffe66b"), 26)
			return
	if bikes.all(func(b): return b.id == 0 or not b.alive) or time_left <= 0.0:
		finished = true
		GameManager.add_score(150 + int(maxf(0.0, time_left)))
		fx.ring(_pos(me), COLORS[0], 200.0)
		level_won.emit()

## Avance d'une case. Faux si la moto est arrêtée devant un mur.
func _advance(b: Dictionary, delta: float) -> bool:
	if b.id == 0:
		while turns:
			var d: Vector2i = turns.pop_front()
			# Un virage qui mènerait droit dans un mur collé est ignoré.
			if d != b.dir and d != -b.dir and open_cell(b.cell + d):
				b.dir = d
				break
		# Une flèche tenue depuis un moment aide aussi à tourner devant un mur.
		if not open_cell(b.cell + b.dir):
			for k in KEYS:
				if Input.is_action_pressed(k) and KEYS[k] != -b.dir and open_cell(b.cell + KEYS[k]):
					b.dir = KEYS[k]
	else:
		_think(b)
	var to: Vector2i = b.cell + b.dir
	if not open_cell(to):
		b.t = 1.0
		b.jam += delta
		if b.jam >= (GRACE if b.id == 0 else 0.0):
			_crash(b)
		return false
	b.jam = 0.0
	if b.dir != b.cell - b.from:
		b.trail.append(b.cell)
	b.from = b.cell
	b.cell = to
	grid[to] = b.id
	return true

func _crash(b: Dictionary) -> void:
	b.alive = false
	var p := _pos(b)
	Sfx.play("boom")
	fx.burst(p, COLORS[b.id], 40, 320.0, 4.0, 0.0)
	fx.burst(p, Color.WHITE, 14, 200.0, 3.0, 0.0)
	fx.ring(p, COLORS[b.id], 90.0)
	fx.shake(9.0)
	if b.id > 0:
		GameManager.add_score(50)
		fx.popup(p, "+50", COLORS[b.id], 20)
		# Le mur de la moto détruite s'éteint et libère la place.
		for c in grid.keys():
			if grid[c] == b.id:
				grid.erase(c)

## Place libre autour d'une case, jusqu'à limit cases.
func room(c: Vector2i, limit: int) -> int:
	if not open_cell(c):
		return 0
	var seen := {c: true}
	var todo: Array[Vector2i] = [c]
	var i := 0
	while i < todo.size() and todo.size() < limit:
		for d: Vector2i in DIRS:
			var n := todo[i] + d
			if not seen.has(n) and open_cell(n):
				seen[n] = true
				todo.append(n)
		i += 1
	return todo.size()

func _ahead(c: Vector2i, d: Vector2i, most: int) -> int:
	var n := 0
	while n < most and open_cell(c + d * (n + 1)):
		n += 1
	return n

func _think(b: Dictionary) -> void:
	var front := _ahead(b.cell, b.dir, 12)
	var side := Vector2i(-b.dir.y, b.dir.x)
	# De temps en temps, tourner pour couper la route du joueur ; un pilote moins sûr freine tard.
	var me: Dictionary = bikes[0]
	var aim: Vector2i = me.cell + me.dir * 9 - b.cell
	var bold := rng.randf() < 0.035
	if front > int(4 * b.nerve) and not bold:
		return
	var best: Vector2i = b.dir
	var top := -1.0
	for d: Vector2i in [b.dir, side, -side]:
		var v: float = room(b.cell + d, 45) + mini(_ahead(b.cell, d, 14), 14) * 2.0
		if v > 40.0:
			v += signf(Vector2(d).dot(Vector2(aim))) * 14.0 * b.nerve + rng.randf() * 22.0
		if v > top:
			top = v
			best = d
	b.dir = best

func _pos(b: Dictionary) -> Vector2:
	return at(Vector2(b.from).lerp(Vector2(b.cell), clampf(b.t, 0.0, 1.0)))

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("050914"))
	for i in 7:
		Kit.glow(self, Vector2(80 + i * 135, 20 + 14 * sin(clock * 0.5 + i)), 170, Color(0.1, 0.35, 0.8, 0.13))
	draw_set_transform(fx.offset)
	var arena := Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL)
	draw_rect(arena, Color("08142a"))
	var pulse := fmod(clock * 0.25, 1.0) * arena.size.x
	for i in range(0, COLS + 1, 4):
		var px := ORIGIN.x + i * CELL
		var lit := maxf(0.0, 1.0 - absf(px - ORIGIN.x - pulse) / 140.0)
		draw_line(Vector2(px, arena.position.y), Vector2(px, arena.end.y), Color(0.16, 0.42, 0.75, 0.28 + 0.4 * lit), 1.5 if i % 16 else 2.5)
	for i in range(0, ROWS + 1, 4):
		var py := ORIGIN.y + minf(i * CELL, arena.size.y)
		draw_line(Vector2(arena.position.x, py), Vector2(arena.end.x, py), Color(0.16, 0.42, 0.75, 0.3), 1.5)
	# Enceinte lumineuse, un peu en relief.
	for k in 4:
		draw_rect(arena.grow(3.0 + k * 3.0), Color(0.35, 0.65, 1.0, 0.35 - k * 0.08), false, 3.0)
	draw_rect(arena.grow(1.0), Color("a8d4ff"), false, 2.0)
	for b in bikes:
		if b.fade > 0.0:
			_draw_trail(b)
	for b in bikes:
		if b.alive:
			_draw_bike(b)
	fx.draw(self, fx.offset)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		_icon(Vector2(34 + i * 44, 26), Color(COLORS[0], 1.0 if i < lives else 0.2))
	UiTheme.bar(self, Rect2(170, 18, 180, 14), turbo, COLORS[0])
	UiTheme.text(self, Vector2(362, 32), "Turbo", 13, COLORS[0])
	for b in bikes:
		if b.id > 0:
			_icon(Vector2(560 + b.id * 50, 26), Color(COLORS[b.id], 1.0 if b.alive else 0.18))
	UiTheme.text(self, Vector2(936, 33), "%d s" % ceili(maxf(0.0, time_left)), 16, Color("a8d4ff"), 1)
	if ready_t > 0.0:
		UiTheme.text(self, Vector2(480, 270), str(ceili(ready_t / 0.45)), 60, Color("ffffff"), 0)

func _icon(p: Vector2, c: Color) -> void:
	Kit.glow(self, p, 22, Color(c, c.a * 0.5))
	draw_texture_rect(_bike_tex(), Rect2(p - Vector2(20, 10), Vector2(40, 20)), false, c)

func _bike_tex() -> Texture2D:
	return Kit.art("bike", ["....WWWWWWWW....", "..WWWWKKKKWWWW..", ".WLLWWKKKKKWWLW.", "WLKKLWWWWWWWLKLW", "WLKKLWWWWWWWLKLW", ".WLLWWKKKKKWWLW.", "..WWWWKKKKWWWW..", "....WWWWWWWW...."], {"W": "ffffff", "K": "10182c", "L": "9fb4d8"})

## Mur translucide dressé sur la piste, avec une arête vive.
func _draw_trail(b: Dictionary) -> void:
	var c: Color = COLORS[b.id]
	var pts: Array = b.trail.map(func(q): return at(Vector2(q)))
	pts.append(_pos(b))
	var up: Vector2 = WALL_UP * b.fade
	for i in pts.size() - 1:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[i + 1]
		if p.distance_to(q) < 0.5:
			continue
		draw_line(p, q, Color(c, 0.16 * b.fade), 16.0)
		if absf(p.y - q.y) < 0.5:
			draw_polygon([p, q, q + up, p + up], [Color(c, 0.65 * b.fade), Color(c, 0.65 * b.fade), Color(c, 0.2 * b.fade), Color(c, 0.2 * b.fade)])
		else:
			draw_line(p, q, Color(c, 0.5 * b.fade), 5.0)
			draw_line(p + up * 0.5, q + up * 0.5, Color(c, 0.35 * b.fade), 5.0)
	for i in pts.size() - 1:
		draw_line(pts[i] + up, pts[i + 1] + up, Color(c, b.fade), 4.0, true)
		draw_line(pts[i] + up, pts[i + 1] + up, Color(1, 1, 1, 0.8 * b.fade), 1.5, true)

func _draw_bike(b: Dictionary) -> void:
	var p := _pos(b)
	var c: Color = COLORS[b.id]
	Kit.glow(self, p, 58, Color(c, 0.55))
	Kit.glow(self, p + Vector2(b.dir) * 46.0, 40, Color(c, 0.3))
	draw_set_transform(fx.offset + p + WALL_UP * 0.4, Vector2(b.dir).angle())
	draw_texture_rect(_bike_tex(), Rect2(-22, -10, 44, 20), false, c.lerp(Color.WHITE, 0.25))
	draw_line(Vector2(-14, 0), Vector2(16, 0), Color.WHITE, 2.0)
	draw_set_transform(fx.offset)
