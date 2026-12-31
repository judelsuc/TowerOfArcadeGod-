extends StyleBase
## Rampage : un monstre géant grimpe aux immeubles, casse les fenêtres jusqu'à l'écroulement et mange les passants.

const Figure := preload("res://styles/fighting/fighter.gd")
const INFO := {
	"title": "Rampage",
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
		copter = {}
		copter_t = 12.0

func _break(b: Dictionary, k: int) -> void:
	var c: Dictionary = b.cells[k]
	c.ok = false
	fist = cell_rect(b, k).get_center()
	_debris(fist, 6)
	GameManager.add_score(2)
	if c.who == "man":
		hp = minf(100.0, hp + 10.0)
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
		elif b.state == "fall":
			b.sink += 260.0 * delta
			if rng.randf() < 0.5:
				_debris(Vector2(b.x + rng.randf() * b.cols * CELL.x, GROUND - 10), 2)
			if b.sink >= b.rows * CELL.y:
				b.state = "gone"
				destroyed += 1
				GameManager.add_score(40)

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
			GameManager.add_score(5)
	people = people.filter(func(p): return not p.get("eaten", false) and p.x > -20.0 and p.x < PW + 20.0)

func _shoot(from: Vector2, speed: float) -> void:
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

func _small(p: Vector2, col: Color) -> void:
	draw_circle(p - Vector2(0, 17), 5, col)
	draw_line(p - Vector2(0, 13), p - Vector2(0, 5), col, 4.0)
	var s := sin(clock * 12.0 + p.x) * 4.0
	draw_line(p - Vector2(0, 5), p + Vector2(s, 1), col, 3.0)
	draw_line(p - Vector2(0, 5), p + Vector2(-s, 1), col, 3.0)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg.lightened(0.18))
	draw_circle(Vector2(820, 130), 40, Color(1, 1, 0.85, 0.5))
	for i in 16:
		var h := 70.0 + float((i * 61) % 110)
		draw_rect(Rect2(i * 62, GROUND - h, 58, h), bg.lightened(0.1))
	for i in buildings.size():
		_draw_building(buildings[i], Color.from_hsv(fposmod(0.02 + i * 0.13, 1.0), 0.35, 0.5))
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color("4a4a55"))
	draw_line(Vector2(0, GROUND), Vector2(PW, GROUND), wall_col, 3.0)
	for i in 12:
		draw_rect(Rect2(i * 84 + 10, GROUND + 20, 44, 5), Color("aaaa88"))
	for p in people:
		_small(Vector2(p.x, GROUND + 6), Color("ffd9b0"))
	if not copter.is_empty():
		var q: Vector2 = copter.pos
		draw_line(q + Vector2(-copter.dir * 14, 0), q + Vector2(-copter.dir * 52, -8), Color("88aa66"), 7.0)
		draw_circle(q, 18, Color("88aa66"))
		draw_circle(q + Vector2(copter.dir * 8, -3), 8, Color("bbeeff"))
		draw_line(q + Vector2(-36 * absf(sin(clock * 40.0)), -24), q + Vector2(36 * absf(sin(clock * 40.0)), -24), Color.WHITE, 4.0)
	# monstre : silhouette épaisse, crocs et yeux
	var col := Color.RED if hurt_t > 0.0 else player_col
	draw_set_transform(feet * (1.0 - fig.size), 0.0, Vector2(fig.size, fig.size))
	fig.draw_on(self, Color.BLACK, 15.0)
	fig.draw_on(self, col, 10.0)
	draw_set_transform(Vector2.ZERO)
	if not fig.ragdoll:
		var head: Vector2 = feet + (fig.joints()[2] + Vector2(0, -10) - feet) * fig.size
		for s in [-1, 1]:
			draw_colored_polygon(PackedVector2Array([head + Vector2(s * 4, -10), head + Vector2(s * 14, -5), head + Vector2(s * 15, -22)]), col)
			draw_circle(head + Vector2(s * 5 + facing * 3, -2), 3.5, Color.BLACK)
		draw_rect(Rect2(head + Vector2(facing * 3 - 6, 4), Vector2(12, 4)), Color.WHITE)
	if punch_t > PUNCH_CD - 0.14 and fist != Vector2.ZERO:
		for i in 8:
			var d := Vector2.from_angle(i * TAU / 8.0)
			draw_line(fist + d * 8, fist + d * 24, Color("ffee66"), 4.0)
	for b in bits:
		draw_rect(Rect2(b.pos, Vector2(8, 8)), Color("b9a58e"))
	for s in bullets:
		draw_circle(s.pos, 7, Color("ff3322"))
		draw_circle(s.pos, 3.5, Color("ffee99"))
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 50), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(27, 13, 286, 24), Color.WHITE)
	draw_rect(Rect2(30, 16, 280, 18), Color("441111"))
	draw_rect(Rect2(30, 16, 280 * clampf(hp / 100.0, 0, 1), 18), player_col)
	draw_string(font, Vector2(340, 34), ("Immeubles %d/%d" if fr else "Buildings %d/%d") % [destroyed, buildings.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_string(font, Vector2(760, 38), "%d" % ceili(maxf(0.0, round_time)), HORIZONTAL_ALIGNMENT_RIGHT, 170, 24, Color.WHITE)

func _draw_building(b: Dictionary, col: Color) -> void:
	if b.state == "gone":
		for i in b.cols * 2:
			draw_circle(Vector2(b.x + 12 + i * 21, GROUND), 13, Color("7a6a5c"))
		return
	var shake := Vector2(sin(clock * 80.0) * 3.0, 0) if b.state != "up" else Vector2.ZERO
	var r := rect_of(b)
	draw_rect(Rect2(r.position + shake, r.size), col)
	draw_rect(Rect2(r.position + shake - Vector2(5, 8), Vector2(r.size.x + 10, 10)), col.lightened(0.25))
	for k in b.cells.size():
		var q := cell_rect(b, k)
		q.position += shake
		if q.end.y > GROUND + 4.0:
			continue
		var c: Dictionary = b.cells[k]
		if not c.ok:
			draw_colored_polygon(PackedVector2Array([q.position + Vector2(4, 9), q.position + Vector2(17, 3), q.position + Vector2(38, 8), q.position + Vector2(35, 22), q.position + Vector2(39, 35), q.position + Vector2(20, 38), q.position + Vector2(3, 33), q.position + Vector2(8, 21)]), Color("120c10"))
			continue
		draw_rect(q.grow_individual(-8, -7, -8, -6), Color("ffe08a") if (k * 7 + int(b.x)) % 3 else Color("33415c"))
		if c.who == "man":
			_small(q.position + Vector2(21, 34), Color("cc5588"))
		elif c.who == "gun":
			_small(q.position + Vector2(21, 34), Color("3a6b2a"))
			draw_circle(q.position + Vector2(21, 14), 6, Color("234d16"))
			draw_line(q.position + Vector2(14, 24), q.position + Vector2(31, 21), Color.BLACK, 4.0)
			if c.t < 0.5 and fmod(clock, 0.16) < 0.08:
				draw_circle(q.position + Vector2(33, 20), 5, Color("ff3322"))
