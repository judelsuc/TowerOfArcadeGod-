extends StyleBase
## Motos de lumière sur une grille ; chaque moto laisse un mur derrière elle.
## La variation choisit la piste, les traînées, le bouton, les rivales et l'épreuve.

const INFO := {
	"title": "Motos Fluo",
	"title_en": "Neon Bikes",
	"fr": "Flèches : tourner   Espace : gadget",
	"en": "Arrows: turn   Space: gadget",
	"goal_fr": "Ne touche aucun mur de lumière. Remplis la mission.",
	"goal_en": "Don't touch any light wall. Complete the mission.",
	"stick4": true,
}
const RULES := {
	"track": [["plain", "", ""], ["wrap", "les bords se rejoignent", "opposite edges join up"], ["blocks", "blocs sur la piste", "blocks on the track"], ["shrink", "la piste rétrécit", "the track shrinks"]],
	"trail": [["full", "", ""], ["short", "traînées qui s'effacent", "fading trails"], ["gaps", "traînées à trous", "trails with gaps"]],
	"tool": [["turbo", "Espace : turbo", "Space: turbo"], ["jump", "Espace : saute un mur", "Space: hop over a wall"], ["shot", "Espace : perce un mur", "Space: blast a wall"]],
	"foes": [["trio", "", ""], ["fast", "deux rivales très rapides", "two very fast rivals"], ["six", "six rivales un peu bêtes", "six rather silly rivals"]],
	"goal": [["crash", "fais-les toutes tomber", "make them all crash"], ["disks", "ramasse 10 disques", "grab 10 discs"], ["time", "tiens 40 secondes", "last 40 seconds"]],
}
const DISKS := 10
const STAY := 40.0
const BLOCK := 9          ## indice des blocs dans la grille
const SHORT := 50         ## longueur des traînées qui s'effacent
const HOP := 4

const Kit := preload("res://styles/kit.gd")
const CELL := 12.0
const COLS := 76
const ROWS := 38
const ORIGIN := Vector2(24, 60)
const DIRS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const COLORS := [Color("4fe0ff"), Color("ff8a2a"), Color("ff3f7a"), Color("b6ff3c"), Color("c98aff"), Color("ffe04a"), Color("ff9ad8")]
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
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var inset := 0             ## cases perdues sur chaque bord
var inset_t := 9.0
var disks: Array = []      ## cases des disques
var got := 0
var stay := STAY
var shots: Array = []      ## {"c","d","t"}
var holes: Dictionary = {} ## cases percées dans un mur
var back: Array = []       ## rivales qui reviennent : {"id","t"}
var all: Array = [1, 2, 3]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1982
	time_left = data.params.get("tn_time", 60.0) + 30.0
	rules = data.params.rules
	dice.seed = data.seed + 111
	all = {"fast": [1, 2], "six": [1, 2, 3, 4, 5, 6]}.get(rules.foes, [1, 2, 3])
	_round(all)

func _round(rivals: Array) -> void:
	grid = {}
	holes = {}
	shots = []
	back = []
	bikes = []
	inset = 0
	inset_t = 9.0
	ready_t = 1.3
	turbo = 1.0
	turns.clear()
	var y := rng.randi_range(14, 23)
	_bike(0, Vector2i(8, y), Vector2i.RIGHT)
	var spots := [[Vector2i(COLS - 8, 6), Vector2i.DOWN], [Vector2i(COLS - 8, ROWS - 7), Vector2i.UP], [Vector2i(COLS - 16, 19), Vector2i.UP if y < 19 else Vector2i.DOWN]]
	spots.append_array([[Vector2i(COLS - 26, 8), Vector2i.LEFT], [Vector2i(COLS - 26, ROWS - 9), Vector2i.LEFT], [Vector2i(COLS - 34, 19), Vector2i.UP if y >= 19 else Vector2i.DOWN]])
	for i in rivals.size():
		_bike(rivals[i], spots[i][0], spots[i][1])
	if rules.track == "blocks":
		for i in 11:
			var r := Rect2i(dice.randi_range(20, COLS - 24), dice.randi_range(3, ROWS - 7), dice.randi_range(2, 5), dice.randi_range(2, 4))
			if bikes.any(func(b): return r.grow(6).has_point(b.cell)):
				continue
			for x in range(r.position.x, r.end.x):
				for yy in range(r.position.y, r.end.y):
					grid[Vector2i(x, yy)] = BLOCK
	while rules.goal == "disks" and disks.size() < 4:
		_disk()

func _disk() -> void:
	for i in 60:
		var c := Vector2i(dice.randi_range(inset + 3, COLS - 4 - inset), dice.randi_range(inset + 3, ROWS - 4 - inset))
		if room(c, 60) >= 60 and disks.all(func(q): return Vector2(q - c).length() > 9.0) and Vector2(c - bikes[0].cell).length() > 10.0:
			disks.append(c)
			return
	disks.append(Vector2i(COLS / 2, ROWS / 2))

func _bike(id: int, c: Vector2i, d: Vector2i) -> void:
	bikes.append({"id": id, "cell": c, "from": c - d, "dir": d, "t": 1.0, "trail": [c - d, c], "cells": [c - d, c], "hop": 0, "n": 0, "alive": true, "fade": 1.0, "jam": 0.0, "nerve": rng.randf_range(0.3, 0.8)})
	grid[c] = id
	grid[c - d] = id

## Case ramenée dans la piste quand elle boucle.
func norm(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, COLS), posmod(c.y, ROWS)) if rules.track == "wrap" else c

func inside(c: Vector2i) -> bool:
	return c.x >= inset and c.y >= inset and c.x < COLS - inset and c.y < ROWS - inset

func open_cell(c: Vector2i) -> bool:
	c = norm(c)
	return inside(c) and not grid.has(c)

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
	var boost: bool = rules.tool == "turbo" and Input.is_action_pressed("ui_accept") and turbo > 0.02
	turbo = maxf(0.0, turbo - delta * 0.5) if boost else minf(1.0, turbo + delta * (0.14 if rules.tool == "turbo" else 0.3))
	var me: Dictionary = bikes[0]
	if Input.is_action_just_pressed("ui_accept") and turbo >= 1.0 and rules.tool != "turbo":
		turbo = 0.0
		if rules.tool == "jump":
			me.hop = HOP
			Sfx.play("jump")
			fx.ring(_pos(me), COLORS[0], 40.0)
		else:
			Sfx.play("laser")
			shots.append({"c": me.cell, "d": me.dir, "t": 0.0, "left": 24})
	_track(delta)
	for b in bikes:
		if not b.alive:
			continue
		b.t += delta * speed * (1.6 if b.id == 0 and boost else (1.3 if b.id > 0 and rules.foes == "fast" else 1.0))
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
		if rules.goal != "crash":
			left = all
		if left:
			_round(left)
			if lives == 1:
				fx.popup(Vector2(480, 200), "Dernière moto !" if SaveSystem.lang == "fr" else "Last bike!", Color("ffe66b"), 26)
			return
	var done: bool = bikes.all(func(b): return b.id == 0 or not b.alive) or time_left <= 0.0
	if rules.goal == "disks":
		done = got >= DISKS
	elif rules.goal == "time":
		stay -= delta
		done = stay <= 0.0
	if done:
		finished = true
		GameManager.add_score(150 + int(maxf(0.0, time_left)))
		fx.ring(_pos(me), COLORS[0], 200.0)
		level_won.emit()

## Piste qui rétrécit, tirs, disques et retour des rivales.
func _track(delta: float) -> void:
	if rules.track == "shrink" and inset < 11:
		inset_t -= delta
		if inset_t <= 0.0:
			inset_t = 3.5
			inset += 1
			Sfx.play("down", 1.3, -6.0)
			disks = disks.filter(inside)
	for s in shots:
		s.t += delta * 60.0
		while s.t >= 1.0 and s.left > 0:
			s.t -= 1.0
			s.left -= 1
			s.c = norm(s.c + s.d)
			if not inside(s.c):
				s.left = 0
			elif grid.has(s.c) and grid[s.c] != 0 or grid.has(s.c) and Vector2(s.c - bikes[0].cell).length() > 2.0:
				# Ouvre une brèche de trois cases de large.
				for a in range(-1, 2):
					for b in range(0, 3):
						var c: Vector2i = norm(s.c + Vector2i(-s.d.y, s.d.x) * a + s.d * b)
						if grid.has(c) and not bikes.any(func(q): return q.alive and (q.cell == c or q.from == c)):
							grid.erase(c)
							holes[c] = true
				fx.burst(at(Vector2(s.c)), Color.WHITE, 18, 260, 4, 0)
				Sfx.play("glass")
				s.left = 0
	shots = shots.filter(func(s): return s.left > 0)
	if rules.goal == "crash":
		return
	for b in bikes:
		if b.id > 0 and not b.alive and b.fade <= 0.0 and not back.any(func(q): return q.id == b.id):
			back.append({"id": b.id, "t": 3.0})
	for q in back:
		q.t -= delta
		if q.t <= 0.0:
			for i in 20:
				var c := Vector2i(dice.randi_range(inset + 4, COLS - 5 - inset), dice.randi_range(inset + 4, ROWS - 5 - inset))
				if Vector2(c - bikes[0].cell).length() > 22.0 and room(c, 90) >= 90 and open_cell(c - Vector2i.RIGHT):
					bikes = bikes.filter(func(b): return b.id != q.id)
					_bike(q.id, c, Vector2i.RIGHT)
					fx.ring(at(Vector2(c)), COLORS[q.id], 70.0)
					break
	back = back.filter(func(q): return q.t > 0.0)
	while rules.goal == "disks" and disks.size() < 4:
		_disk()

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
	var raw: Vector2i = b.cell + b.dir
	var to := norm(raw)
	var fly: bool = b.hop > 1 and inside(to)  # en l'air : rien n'arrête la moto
	if b.hop > 0:
		b.hop -= 1
	if not open_cell(to) and not fly:
		b.t = 1.0
		b.jam += delta
		if b.jam >= (GRACE if b.id == 0 else 0.0):
			_crash(b)
		return false
	b.jam = 0.0
	if b.dir != b.cell - b.from:
		b.trail.append(b.cell)
	b.n += 1
	var bare: bool = fly or rules.trail == "gaps" and b.n % 16 > 12
	if bare and b.trail[-1] != null:
		b.trail.append_array([b.cell, null])
	elif not bare and b.trail[-1] == null:
		b.trail.append(raw)
	b.from = b.cell
	if raw != to:
		# Sortie d'un côté, entrée de l'autre : la traînée est coupée en deux.
		if not bare:
			b.trail.append_array([raw, null, to - b.dir])
		b.from = to - b.dir
	b.cell = to
	if not bare or not grid.has(to):
		grid[to] = b.id if not bare else -2 - b.id
		b.cells.append(to)
	holes.erase(to)
	# Une case sans mur redevient libre dès que la moto l'a quittée.
	for k in range(maxi(0, b.cells.size() - 3), b.cells.size() - 1):
		if grid.get(b.cells[k], 0) == -2 - b.id:
			grid.erase(b.cells[k])
	while rules.trail == "short" and b.cells.size() > SHORT:
		var old: Vector2i = b.cells.pop_front()
		if grid.get(old, 99) == b.id:
			grid.erase(old)
	if b.id == 0:
		for q in disks:
			if Vector2(q - to).length() < 2.6:
				got += 1
				Sfx.play("gem")
				GameManager.add_score(12)
				fx.popup(at(Vector2(q)), "%d/%d" % [got, DISKS], Color("ffe66b"), 20)
		disks = disks.filter(func(q): return Vector2(q - to).length() >= 2.6)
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
			var n := norm(todo[i] + d)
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
	var bold := rng.randf() < (0.035 if rules.foes != "six" else 0.07)
	if rules.foes == "six" and front > 1 and rng.randf() < 0.9 and not bold:
		return  # distraites : elles regardent rarement devant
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
	_draw_track(arena)
	for b in bikes:
		if b.fade > 0.0:
			_draw_trail(b)
	for c in holes:
		draw_rect(Rect2(at(Vector2(c)) - Vector2(7, 17), Vector2(14, 24)), Color("08142a"))
	for s in shots:
		Kit.glow(self, at(Vector2(s.c)), 36, Color(1, 1, 1, 0.8))
		draw_circle(at(Vector2(s.c)), 5, Color.WHITE)
	for b in bikes:
		if b.alive:
			_draw_bike(b)
	fx.draw(self, fx.offset)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		_icon(Vector2(34 + i * 44, 26), Color(COLORS[0], 1.0 if i < lives else 0.2))
	UiTheme.bar(self, Rect2(170, 18, 180, 14), turbo, COLORS[0])
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(362, 32), {"jump": "Saut" if fr else "Hop", "shot": "Tir" if fr else "Blast"}.get(rules.tool, "Turbo"), 13, COLORS[0] if turbo >= 1.0 or rules.tool == "turbo" else Color(1, 1, 1, 0.4))
	match rules.goal:
		"disks":
			UiTheme.text(self, Vector2(936, 33), ("DISQUES %d/%d" if fr else "DISCS %d/%d") % [got, DISKS], 16, Color("ffe66b"), 1)
		"time":
			UiTheme.text(self, Vector2(936, 33), ("ENCORE %d s" if fr else "%d s LEFT") % ceili(maxf(0.0, stay)), 16, Color("ffe66b"), 1)
		_:
			for b in bikes:
				if b.id > 0:
					_icon(Vector2(560 + b.id * 44, 26), Color(COLORS[b.id], 1.0 if b.alive else 0.18))
			UiTheme.text(self, Vector2(936, 33), "%d s" % ceili(maxf(0.0, time_left)), 16, Color("a8d4ff"), 1)
	if ready_t > 0.0:
		UiTheme.text(self, Vector2(480, 270), str(ceili(ready_t / 0.45)), 60, Color("ffffff"), 0)

func _draw_track(arena: Rect2) -> void:
	if inset > 0:
		var hot := Color(1.0, 0.25, 0.3, 0.3 + (0.25 if inset_t < 1.0 and fmod(clock, 0.24) < 0.12 else 0.0))
		var w := inset * CELL
		var r := arena.grow(-w)
		draw_rect(Rect2(arena.position, Vector2(arena.size.x, w)), hot)
		draw_rect(Rect2(Vector2(arena.position.x, r.end.y), Vector2(arena.size.x, w)), hot)
		draw_rect(Rect2(arena.position + Vector2(0, w), Vector2(w, r.size.y)), hot)
		draw_rect(Rect2(Vector2(r.end.x, r.position.y), Vector2(w, r.size.y)), hot)
		draw_rect(r, Color("ff5a6a"), false, 3.0)
	if rules.track == "wrap":
		for i in 10:
			var q := arena.position.y + 24 + i * 45.0
			for s in [-1, 1]:
				var x: float = arena.get_center().x + s * (arena.size.x / 2 - 9)
				draw_polyline(PackedVector2Array([Vector2(x - s * 5, q - 7), Vector2(x + s * 4, q), Vector2(x - s * 5, q + 7)]), Color(0.5, 1, 0.9, 0.7), 2.5)
	elif rules.track == "blocks":
		for c in grid:
			if grid[c] == BLOCK:
				var p := at(Vector2(c)) - Vector2(6, 6)
				draw_rect(Rect2(p, Vector2(12, 12)), Color("2a4a8a"))
				draw_rect(Rect2(p + Vector2(0, -8), Vector2(12, 12)), Color("6f9ae0"))
	for c in disks:
		var p := at(Vector2(c))
		Kit.glow(self, p, 44, Color(1, 0.85, 0.3, 0.6))
		draw_circle(p, 12.0 + sin(clock * 6.0) * 1.5, Color("ffe66b"))
		draw_circle(p, 6.0, Color("8a5a10"))

func _icon(p: Vector2, c: Color) -> void:
	Kit.glow(self, p, 22, Color(c, c.a * 0.5))
	draw_texture_rect(_bike_tex(), Rect2(p - Vector2(20, 10), Vector2(40, 20)), false, c)

func _bike_tex() -> Texture2D:
	return Kit.art("bike", ["....WWWWWWWW....", "..WWWWKKKKWWWW..", ".WLLWWKKKKKWWLW.", "WLKKLWWWWWWWLKLW", "WLKKLWWWWWWWLKLW", ".WLLWWKKKKKWWLW.", "..WWWWKKKKWWWW..", "....WWWWWWWW...."], {"W": "ffffff", "K": "10182c", "L": "9fb4d8"})

## Mur translucide dressé sur la piste, avec une arête vive.
func _draw_trail(b: Dictionary) -> void:
	var c: Color = COLORS[b.id]
	var pts: Array = b.trail.map(func(q): return at(Vector2(q)) if q != null else null)
	if rules.trail == "short":
		# Reconstruite depuis les cases encore en place.
		pts = []
		for i in b.cells.size():
			if i > 0 and Vector2(b.cells[i] - b.cells[i - 1]).length() > 1.5:
				pts.append(null)
			pts.append(at(Vector2(b.cells[i])))
		pts.pop_back()
	pts.append(_pos(b) if b.trail[-1] != null else null)
	var up: Vector2 = WALL_UP * b.fade
	for i in pts.size() - 1:
		if pts[i] == null or pts[i + 1] == null:
			continue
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
		if pts[i] == null or pts[i + 1] == null:
			continue
		draw_line(pts[i] + up, pts[i + 1] + up, Color(c, b.fade), 4.0, true)
		draw_line(pts[i] + up, pts[i + 1] + up, Color(1, 1, 1, 0.8 * b.fade), 1.5, true)

func _draw_bike(b: Dictionary) -> void:
	var p := _pos(b)
	var c: Color = COLORS[b.id]
	Kit.glow(self, p, 58, Color(c, 0.55))
	Kit.glow(self, p + Vector2(b.dir) * 46.0, 40, Color(c, 0.3))
	draw_set_transform(fx.offset + p + WALL_UP * (0.4 if b.hop == 0 else 2.6), Vector2(b.dir).angle())
	draw_texture_rect(_bike_tex(), Rect2(-22, -10, 44, 20), false, c.lerp(Color.WHITE, 0.25))
	draw_line(Vector2(-14, 0), Vector2(16, 0), Color.WHITE, 2.0)
	draw_set_transform(fx.offset)
