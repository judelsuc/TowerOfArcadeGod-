extends StyleBase
## Rampage : un monstre géant grimpe aux immeubles, casse les fenêtres jusqu'à l'écroulement et mange les passants.

const Figure := preload("res://styles/fighting/fighter.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/rampage/%s.png"
const FUR := Color("54505a")
const INFO := {
	"title": "Démolition Party",
	"title_en": "Demolition Party",
	"fr": "Flèches : marcher et grimper  Espace : cogner  X : sauter",
	"en": "Arrows: walk and climb  Space: smash  X: jump",
	"goal_fr": "Démolis tous les immeubles. Manger des gens te soigne, les soldats te blessent.",
	"goal_en": "Bring down every building. Eating people heals you, soldiers hurt you.",
}
const PW := 960.0
const PH := 540.0
const GROUND := 500.0
const CELL := Vector2(42, 40)
const WALK := 230.0
const CLIMB := 170.0
const GRAV := 1500.0
const RUIN := 0.75           # part de murs cassés qui fait tomber l'immeuble
const PUNCH_CD := 0.32

var fig := Figure.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var feet := Vector2(40, GROUND)
var vel := Vector2.ZERO
var facing := 1
var on := -1                 # immeuble auquel le monstre est accroché
var hp := 100.0
var hurt_t := 0.0
var punch_t := 0.0
var fist := Vector2.ZERO

var buildings: Array = []    # {x, cols, rows, cells, state, t, sink}
var people: Array = []       # sur le trottoir : {x, dir}
var bullets: Array = []      # {pos, vel}
var copter := {}
var copter_t := 9.0
var bits: Array = []
var destroyed := 0
var round_time := 100.0
var people_t := 1.0
var shot_cd := 0.0           # jamais deux soldats à la fois
var clock := 0.0
var fx := Fx.new()
var roar := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	round_time = data.params.get("rm_time", 100.0)
	var n: int = 3 + int(data.params.get("rm_buildings", 8)) / 3
	var x := 90.0
	for i in n:
		var cols := rng.randi_range(2, 3)
		var rows := rng.randi_range(4, 8)
		if x + cols * CELL.x > PW - 20.0:
			break
		var cells: Array = []
		for r in rows:
			for c in cols:
				# contenu d'une fenêtre : rien, un habitant, un soldat
				var roll := rng.randf()
				cells.append({"ok": true, "who": "man" if roll < 0.14 else ("gun" if roll < 0.28 and r > 0 else ""), "t": rng.randf_range(2.5, 7.0)})
		buildings.append({"x": x, "cols": cols, "rows": rows, "cells": cells, "state": "up", "t": 0.0, "sink": 0.0})
		x += cols * CELL.x + rng.randf_range(24, 44)
	# rues élargies pour occuper tout l'écran
	var spare := (PW - 30.0 - x) / buildings.size()
	for i in buildings.size():
		buildings[i].x += maxf(0.0, spare) * i
	fig.size = 1.25
	fig.reset(feet, 1)

func rect_of(b: Dictionary) -> Rect2:
	var h: float = b.rows * CELL.y - b.sink
	return Rect2(b.x, GROUND - h, b.cols * CELL.x, h)

## Rangée 0 en bas.
func cell_rect(b: Dictionary, k: int) -> Rect2:
	return Rect2(b.x + (k % b.cols) * CELL.x, GROUND - (k / b.cols + 1) * CELL.y + b.sink, CELL.x, CELL.y)

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	roar = maxf(0.0, roar - delta)
	queue_redraw()
	for b in bits:
		b.vel.y += 700.0 * delta
		b.pos += b.vel * delta
		b.t -= delta
	bits = bits.filter(func(b): return b.t > 0.0)
	if finished:
		fig.update(delta)
		return
	round_time -= delta
	hurt_t = maxf(0.0, hurt_t - delta)
	punch_t = maxf(0.0, punch_t - delta)
	_move(delta)
	_buildings(delta)
	_people(delta)
	_shooters(delta)
	if hp <= 0.0 or round_time <= 0.0:
		_end(false)
	elif destroyed >= buildings.size():
		_end(true)

func _under(p: Vector2) -> int:
	for i in buildings.size():
		if buildings[i].state != "gone" and rect_of(buildings[i]).grow_individual(14, 0, 14, 0).has_point(p):
			return i
	return -1

func _move(delta: float) -> void:
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if dir.x != 0.0:
		facing = 1 if dir.x > 0 else -1
	var jump := Input.is_action_just_pressed("btn_b")
	var moving := dir.x != 0.0
	if on >= 0:
		var b: Dictionary = buildings[on]
		var r := rect_of(b)
		if b.state == "gone":
			on = -1
		else:
			feet += Vector2(dir.x * CLIMB, dir.y * CLIMB) * delta
			moving = dir != Vector2.ZERO
			feet.y = clampf(feet.y, r.position.y, GROUND)
			if feet.y >= GROUND - 1.0 or feet.x < r.position.x - 14.0 or feet.x > r.end.x + 14.0:
				on = -1
				vel = Vector2.ZERO
			elif jump:
				on = -1
				vel = Vector2(dir.x * WALK, -480.0)
				jump = false
	if on < 0:
		if feet.y < GROUND or vel.y < 0.0:
			vel.y += GRAV * delta
			vel.x = dir.x * WALK
		else:
			vel = Vector2(dir.x * WALK, -560.0 if jump else 0.0)
		feet += vel * delta
		if feet.y >= GROUND:
			feet.y = GROUND
			vel.y = 0.0
		if dir.y < 0.0:
			var i := _under(feet - Vector2(0, 4))
			if i >= 0:
				on = i
				vel = Vector2.ZERO
				feet.y -= 4.0
	feet.x = clampf(feet.x, 30, PW - 30)
	if Input.is_action_just_pressed("ui_accept") and punch_t <= 0.0:
		_punch(dir)
	if punch_t <= 0.0:
		if not moving and feet.y >= GROUND:
			fig.set_pose(StickMan.IDLE)
		elif not moving:
			fig.set_pose(StickMan.JUMP_UP)
		elif fig.current_anim != "walk":
			fig.current_anim = ""
			fig.play("walk", false)
	fig.facing = facing
	fig.feet = feet
	fig.ground = feet.y
	fig.pos = feet - Vector2(0, 44)
	fig.update(delta)

## Le poing vise la fenêtre intacte la plus proche dans la direction tenue.
func _punch(dir: Vector2) -> void:
	punch_t = PUNCH_CD
	fig.current_anim = ""
	fig.play("punch", false)
	fig.anim_time = 0.08
	var chest := feet - Vector2(0, 50)
	var aim := chest + (Vector2(dir.x if dir.y != 0.0 else float(facing), dir.y) * Vector2(36, 48))
	fist = aim
	var best := 62.0
	var hit_b = null
	var hit_k := -1
	for b in buildings:
		if b.state == "gone":
			continue
		for k in b.cells.size():
			if b.cells[k].ok:
				var q := cell_rect(b, k)
				var d := aim.distance_to(q.get_center())
				if d < best:
					best = d
					hit_b = b
					hit_k = k
	if hit_b != null:
		_break(hit_b, hit_k)
	if not copter.is_empty() and copter.pos.distance_to(chest) < 110.0:
		_debris(copter.pos, 14)
		GameManager.add_score(30)
		fx.boom(copter.pos, 1.6)
		fx.shake(10.0)
		Snd.play(self, "big")
		copter = {}
		copter_t = 12.0

func _break(b: Dictionary, k: int) -> void:
	var c: Dictionary = b.cells[k]
	c.ok = false
	fist = cell_rect(b, k).get_center()
	_debris(fist, 6)
	fx.puff(fist, Color(0.9, 0.85, 0.75, 0.6), 5)
	fx.shake(4.0)
	Snd.play(self, "hit", 0.8)
	GameManager.add_score(2)
	if c.who == "man":
		hp = minf(100.0, hp + 10.0)
		roar = 0.5
		fx.popup(fist, "MIAM !" if SaveSystem.lang == "fr" else "YUM!", Color("8df59a"), 18)
		Snd.play(self, "good", 0.7)
		GameManager.add_score(5)
	c.who = ""
	var broken: int = b.cells.filter(func(q): return not q.ok).size()
	if b.state == "up" and broken >= ceili(b.cells.size() * RUIN):
		b.state = "shake"
		b.t = 0.9

func _debris(p: Vector2, n: int) -> void:
	for i in n:
		bits.append({"pos": p, "vel": Vector2(rng.randf_range(-160, 160), rng.randf_range(-260, 20)), "t": rng.randf_range(0.4, 0.9)})

func _buildings(delta: float) -> void:
	for b in buildings:
		if b.state == "shake":
			b.t -= delta
			if b.t <= 0.0:
				b.state = "fall"
				fx.shake(16.0)
				Snd.play(self, "big", 0.7)
		elif b.state == "fall":
			b.sink += 260.0 * delta
			if rng.randf() < 0.5:
				fx.puff(Vector2(b.x + randf() * b.cols * CELL.x, GROUND - 6), Color(0.8, 0.74, 0.66, 0.7), 4)
				_debris(Vector2(b.x + rng.randf() * b.cols * CELL.x, GROUND - 10), 2)
			if b.sink >= b.rows * CELL.y:
				b.state = "gone"
				destroyed += 1
				GameManager.add_score(40)
				roar = 1.2
				fx.popup(Vector2(b.x + b.cols * CELL.x / 2, GROUND - 90), "%d/%d" % [destroyed, buildings.size()], Color("ffe66b"), 28)

func _people(delta: float) -> void:
	people_t -= delta
	if people_t <= 0.0 and people.size() < 5:
		people_t = rng.randf_range(1.5, 3.0)
		var d := 1.0 if rng.randf() < 0.5 else -1.0
		people.append({"x": -10.0 if d > 0 else PW + 10.0, "dir": d})
	for p in people:
		p.x += p.dir * 75.0 * delta
		if feet.y >= GROUND - 5.0 and absf(p.x - feet.x) < 26.0:
			p.eaten = true
			hp = minf(100.0, hp + 8.0)
			roar = 0.5
			fx.popup(feet - Vector2(0, 120), "MIAM !" if SaveSystem.lang == "fr" else "YUM!", Color("8df59a"), 18)
			Snd.play(self, "good", 0.7)
			GameManager.add_score(5)
	people = people.filter(func(p): return not p.get("eaten", false) and p.x > -20.0 and p.x < PW + 20.0)

func _shoot(from: Vector2, speed: float) -> void:
	Sfx.play("gun")
	bullets.append({"pos": from, "vel": (feet - Vector2(0, 60) - from).normalized() * speed})

func _shooters(delta: float) -> void:
	shot_cd -= delta
	for b in buildings:
		if b.state != "up":
			continue
		for k in b.cells.size():
			var c: Dictionary = b.cells[k]
			if c.ok and c.who == "gun":
				c.t -= delta
				if c.t <= 0.0 and shot_cd <= 0.0:
					shot_cd = 0.7
					c.t = rng.randf_range(3.5, 5.5)
					_shoot(cell_rect(b, k).get_center(), 230.0)
	if copter.is_empty():
		copter_t -= delta
		if copter_t <= 0.0:
			var d := 1.0 if rng.randf() < 0.5 else -1.0
			copter = {"pos": Vector2(-60.0 if d > 0 else PW + 60.0, rng.randf_range(110, 260)), "dir": d, "t": 1.0}
	else:
		copter.pos.x += copter.dir * 110.0 * delta
		copter.t -= delta
		if copter.t <= 0.0:
			copter.t = 1.3
			_shoot(copter.pos + Vector2(0, 12), 260.0)
		if copter.pos.x < -80.0 or copter.pos.x > PW + 80.0:
			copter = {}
			copter_t = rng.randf_range(7.0, 11.0)
	for s in bullets:
		s.pos += s.vel * delta
		if Rect2(feet - Vector2(22, 112), Vector2(44, 108)).has_point(s.pos):
			s.dead = true
			hp -= 5.0
			hurt_t = 0.25
			fx.burst(s.pos, Color("ffb03a"), 8, 180.0, 4.0)
			Snd.play(self, "hurt", 1.3)
	bullets = bullets.filter(func(s): return not s.get("dead", false) and Rect2(-20, -20, PW + 40, GROUND + 20).has_point(s.pos))

func _end(victory: bool) -> void:
	finished = true
	if victory:
		fig.set_pose(StickMan.WIN)
		GameManager.add_score(200)
		level_won.emit()
	else:
		fig.start_ragdoll(GROUND, Vector2(60, -250))
		level_lost.emit()

## Petit personnage à contour : passant ou soldat casqué.
func _small(p: Vector2, col: Color, gun := false, run := true) -> void:
	var s := sin(clock * 12.0 + p.x) * 4.0 if run else 2.0
	Deco.limb(self, [p - Vector2(0, 7), p + Vector2(s, 1)], Color("3a4468"), 3.0)
	Deco.limb(self, [p - Vector2(0, 7), p + Vector2(-s, 1)], Color("3a4468"), 3.0)
	Deco.limb(self, [p - Vector2(0, 14), p - Vector2(0, 7)], col, 7.0)
	Deco.ball(self, p - Vector2(0, 22), Vector2(5, 5), Color("ffcf9e"), Deco.INK, 2.0)
	if gun:
		draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -22), p + Vector2(-5, -28), p + Vector2(5, -28), p + Vector2(7, -22)]), Color("3f6a2e"))
	elif run:
		draw_line(p + Vector2(3, -15), p + Vector2(8, -24 + s * 0.5), Color("ffcf9e"), 3.0)
		draw_line(p + Vector2(-3, -15), p + Vector2(-8, -24 - s * 0.5), Color("ffcf9e"), 3.0)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_city()
	for i in buildings.size():
		_draw_building(buildings[i], [Color("e0705a"), Color("5aa0c8"), Color("e8b04a"), Color("8a78c8"), Color("6ab08a"), Color("d8829a")][i % 6])
	# trottoir et rue
	Deco.grad(self, Rect2(-20, GROUND, 1000, 14), Color("c8c4d8"), Color("a09cb8"))
	Deco.grad(self, Rect2(-20, GROUND + 14, 1000, 60), Color("565270"), Color("3f3c58"))
	draw_line(Vector2(-20, GROUND), Vector2(980, GROUND), Deco.INK, 3.0)
	for i in 12:
		draw_rect(Rect2(i * 84 + 10, GROUND + 26, 44, 5), Color("ffe08a"))
	for p in people:
		_small(Vector2(p.x, GROUND + 6), Color.from_hsv(fposmod(p.dir * 0.3 + people.find(p) * 0.21, 1.0), 0.6, 0.9))
	if not copter.is_empty():
		_draw_copter()
	_draw_beast()
	if punch_t > PUNCH_CD - 0.14 and fist != Vector2.ZERO:
		Deco.impact(self, fist, 36.0, (punch_t - PUNCH_CD + 0.14) / 0.14, Color("ffb03a"))
	for b in bits:
		draw_colored_polygon(Deco.oval(b.pos, Vector2(7, 5), b.t * 12.0, 4), Color("c8a888") if int(b.vel.x) % 2 == 0 else Color("8a6a58"))
	for s in bullets:
		Deco.glow(self, s.pos, 18, Color(1, 0.5, 0.2, 0.7))
		Deco.ball(self, s.pos, Vector2(6, 6), Color("ffd23b"), Color("c8301a"), 2.5)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	if hurt_t > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.1, 0.05, hurt_t * 0.6))
	var fr := SaveSystem.lang == "fr"
	Deco.life(self, Rect2(36, 16, 280, 22), hp / 100.0, hp / 100.0, Color("7ee06b") if hp > 30.0 else Color("ff5a4a"), true)
	UiTheme.text(self, Vector2(480, 36), ("Immeubles %d/%d" if fr else "Buildings %d/%d") % [destroyed, buildings.size()], 18, Color("ffe66b"), 0)
	UiTheme.text(self, Vector2(924, 40), "%d" % ceili(maxf(0.0, round_time)), 26, Color.WHITE, 1)

func _draw_city() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 540), Color("3f9fe8"), Color("ffe9c8"))
	Deco.glow(self, Vector2(830, 100), 130, Color(1, 0.95, 0.7, 0.6))
	draw_circle(Vector2(830, 100), 40, Color("fff6c8"))
	for i in 6:
		var t := Sprites.tex(ART % ["cloud1", "cloud5", "cloud8"][i % 3])
		draw_texture_rect(t, Rect2(Vector2(fposmod(i * 211.0 + clock * (6 + i % 3 * 3), 1200.0) - 190.0, 56 + (i * 67) % 150), t.get_size() * (0.7 + 0.15 * (i % 3))), false, Color(1, 1, 1, 0.92))
	for row in 2:
		var c := Color("a8c8e8") if row == 0 else Color("86a8d4")
		for i in 17:
			var h: float = (170.0 if row == 0 else 90.0) + (i * (61 + row * 40)) % 130
			var x := i * 62.0 - 20.0 + row * 26.0
			draw_rect(Rect2(x, GROUND - h, 55, h), c)
			if i % 3 == row:
				draw_colored_polygon(PackedVector2Array([Vector2(x, GROUND - h), Vector2(x + 27, GROUND - h - 26), Vector2(x + 55, GROUND - h)]), c)
			for q in int(h / 18.0):
				for z in 3:
					draw_rect(Rect2(x + 8 + z * 15, GROUND - h + 9 + q * 18, 8, 9), Color(1, 1, 1, 0.22))
	var tree := Sprites.tex(ART % "tree")
	for i in 9:
		draw_texture_rect(tree, Rect2(Vector2(i * 118.0 - 6, GROUND - tree.get_height() * 0.8), tree.get_size() * 0.8), false)

func _draw_copter() -> void:
	var q: Vector2 = copter.pos + Vector2(0, sin(clock * 5.0) * 3.0)
	var d: float = copter.dir
	var g := Color("6a8a4a")
	Deco.limb(self, [q + Vector2(-d * 14, -2), q + Vector2(-d * 58, -10)], g, 7.0)
	Deco.shape(self, PackedVector2Array([q + Vector2(-d * 54, -8), q + Vector2(-d * 66, -26), q + Vector2(-d * 60, -4)]), g)
	Deco.limb(self, [q + Vector2(-16, 24), q + Vector2(20, 24)], Color("4a5a3a"), 3.0)
	Deco.ball(self, q, Vector2(25, 18), g)
	Deco.ball(self, q + Vector2(d * 11, -3), Vector2(11, 10), Color("9be8ff"), Deco.INK, 2.0)
	draw_colored_polygon(Deco.star(q + Vector2(-d * 9, 2), 7), Color.WHITE)
	draw_line(q + Vector2(0, -18), q + Vector2(0, -27), Deco.INK, 4.0)
	var w := 46.0 * absf(sin(clock * 40.0)) + 8.0
	draw_line(q + Vector2(-w, -27), q + Vector2(w, -27), Color("d8e0e8"), 5.0)

## Gorille géant : membres velus sur le squelette animé, tête Kenney.
func _draw_beast() -> void:
	var k := fig.size
	var pts: Array = []
	for q in fig.joints():
		pts.append(q if fig.ragdoll else feet + (q - feet) * k)
	var fur := Color("ff7a5a") if hurt_t > 0.0 and fmod(hurt_t, 0.1) < 0.05 else FUR
	var back := fur.darkened(0.25)
	if feet.y >= GROUND:
		draw_colored_polygon(Deco.oval(Vector2(feet.x, GROUND + 4), Vector2(44, 8)), Color(0, 0, 0, 0.35))
	var skin := Color("b9b2ae")
	Deco.limb(self, [pts[1], pts[5], pts[6]], back, 19.0)
	Deco.ball(self, pts[6], Vector2(12, 11), skin.darkened(0.15))
	Deco.limb(self, [pts[0], pts[9], pts[10]], back, 21.0)
	Deco.limb(self, [pts[0], pts[7], pts[8]], fur, 21.0)
	for i in [8, 10]:
		Deco.ball(self, pts[i] + Vector2(facing * 5, -3), Vector2(15, 8), skin if i == 8 else skin.darkened(0.15))
	Deco.limb(self, [pts[0], pts[0].lerp(pts[1], 0.9)], fur, 40.0)
	var mid: Vector2 = pts[0].lerp(pts[1], 0.55)
	draw_colored_polygon(Deco.oval(mid + Vector2(facing * 5, 0), Vector2(14, 19)), skin)
	for s in 2:
		draw_line(mid + Vector2(facing * 5 - 8, -4 + s * 9), mid + Vector2(facing * 5 + 8, -4 + s * 9), skin.darkened(0.25), 2.5)
	Deco.limb(self, [pts[1], pts[3], pts[4]], fur, 19.0)
	Deco.ball(self, pts[4], Vector2(13, 12), skin)
	var head: Vector2 = pts[2] + Vector2(facing * 3, -8)
	var t := Sprites.tex(ART % "gorilla")
	var big := 62.0 + (8.0 * absf(sin(clock * 20.0)) if roar > 0.0 else 0.0)
	var h := big * t.get_height() / t.get_width()
	draw_texture_rect(t, Rect2(head - Vector2(big, h) / 2.0, Vector2(big, h)), false, Color(1, 0.6, 0.5) if hurt_t > 0.0 else Color.WHITE)

func _draw_building(b: Dictionary, col: Color) -> void:
	if b.state == "gone":
		for i in b.cols * 3:
			var p := Vector2(b.x + 8 + i * 14, GROUND - 2 - (i * 5) % 9)
			Deco.shape(self, Deco.oval(p, Vector2(13, 10 + (i * 3) % 7), i * 0.8, 6), col.darkened(0.15 + 0.1 * (i % 3)), Deco.INK, 2.0)
		return
	var shake := Vector2(sin(clock * 80.0) * 3.0, 0) if b.state != "up" else Vector2.ZERO
	var r := rect_of(b)
	r.position += shake
	draw_rect(r.grow(3.0), Deco.INK)
	Deco.grad_h(self, r, col.lightened(0.12), col.darkened(0.18))
	for i in int(r.size.y / 20.0):
		draw_line(r.position + Vector2(0, i * 20 + 18), r.position + Vector2(r.size.x, i * 20 + 18), Color(0, 0, 0, 0.09), 2.0)
	for k in b.cells.size():
		var q := cell_rect(b, k)
		q.position += shake
		if q.end.y > GROUND + 4.0:
			continue
		var c: Dictionary = b.cells[k]
		if not c.ok:
			var hole := PackedVector2Array()
			for v in [Vector2(3, 9), Vector2(17, 2), Vector2(39, 8), Vector2(35, 22), Vector2(40, 35), Vector2(20, 38), Vector2(2, 33), Vector2(8, 21)]:
				hole.append(q.position + v)
			Deco.shape(self, hole, Color("2a1c28"), col.darkened(0.5), 3.0)
			draw_line(q.position + Vector2(12, 12), q.position + Vector2(20, 26), Color("6a5a5c"), 3.0)
			draw_line(q.position + Vector2(30, 14), q.position + Vector2(26, 30), Color("6a5a5c"), 2.0)
			if (k + int(b.x)) % 4 == 0:
				var f := 8.0 + 4.0 * sin(clock * 13.0 + k)
				draw_colored_polygon(PackedVector2Array([q.position + Vector2(12, 36), q.position + Vector2(21, 30 - f * 1.4), q.position + Vector2(31, 36)]), Color("ff7a2a"))
				draw_colored_polygon(PackedVector2Array([q.position + Vector2(16, 36), q.position + Vector2(21, 32 - f * 0.6), q.position + Vector2(27, 36)]), Color("ffe36b"))
			continue
		var w := q.grow_individual(-7, -6, -7, -6)
		var who: bool = c.who != ""
		draw_rect(w.grow(3.0), Color("fff4e0"))
		draw_rect(w, Color("ffe08a") if who or (k * 7 + int(b.x)) % 3 == 0 else Color("6fb8d8"))
		if not who:
			draw_colored_polygon(PackedVector2Array([w.position + Vector2(4, w.size.y), w.position + Vector2(16, 0), w.position + Vector2(23, 0), w.position + Vector2(11, w.size.y)]), Color(1, 1, 1, 0.35))
			draw_line(w.position + Vector2(w.size.x / 2, 0), w.position + Vector2(w.size.x / 2, w.size.y), Color("fff4e0"), 2.0)
		if c.who == "man":
			_small(q.position + Vector2(21, 34), Color("ff6aa0"), false, false)
		elif c.who == "gun":
			_small(q.position + Vector2(21, 34), Color("5a8a3a"), true, false)
			draw_line(q.position + Vector2(14, 24), q.position + Vector2(33, 20), Deco.INK, 5.0)
			if c.t < 0.5 and fmod(clock, 0.16) < 0.08:
				draw_colored_polygon(Deco.star(q.position + Vector2(35, 19), 9), Color("ff3322"))
		draw_rect(Rect2(w.position + Vector2(-5, w.size.y + 1), Vector2(w.size.x + 10, 4)), col.lightened(0.35))
	# corniche, réservoir ou enseigne
	Deco.box(self, Rect2(r.position + Vector2(-7, -11), Vector2(r.size.x + 14, 14)), col.lightened(0.3), 3)
	if b.sink < 5.0:
		var top := r.position + Vector2(r.size.x / 2, -11)
		if int(b.x) % 2 == 0:
			for s in [-1.0, 1.0]:
				draw_line(top + Vector2(s * 11, 0), top + Vector2(s * 9, -14), Deco.INK, 4.0)
			Deco.box(self, Rect2(top + Vector2(-16, -40), Vector2(32, 27)), Color("b87848"), 4)
			Deco.shape(self, PackedVector2Array([top + Vector2(-19, -39), top + Vector2(0, -54), top + Vector2(19, -39)]), Color("8a5230"))
		else:
			draw_line(top, top + Vector2(0, -40), Deco.INK, 4.0)
			draw_circle(top + Vector2(0, -42), 5, Color(1, 0.2, 0.25, 0.6 + 0.4 * sin(clock * 5.0)))
