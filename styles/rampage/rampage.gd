extends StyleBase
## La variation choisit le monstre, l'armée en face, l'objectif et ce qui arrive aux immeubles.
## Un monstre géant grimpe aux immeubles, casse les fenêtres jusqu'à l'écroulement et mange les passants.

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
	"goal_fr": "Sème la pagaille en ville. Manger des gens te soigne, les soldats te blessent.",
	"goal_en": "Wreck the town. Eating people heals you, soldiers hurt you.",
}
const RULES := {
	"beast": [["ape", "", ""], ["lizard", "lézard : Espace crache du feu sur 3 fenêtres", "lizard: Space breathes fire on 3 windows"], ["bunny", "lapin : saute, tu écrases en retombant", "bunny: jump, you crush as you land"]],
	"army": [["guns", "", ""], ["tanks", "chars à cogner", "tanks to smash"], ["jets", "avions : attire leurs bombes", "jets: lure their bombs"], ["zap", "fenêtres électriques", "electric windows"]],
	"aim": [["raze", "démolis tout", "bring it all down"], ["feast", "croque 20 personnes", "munch 20 people"], ["order", "commence par le drapeau", "the flag goes first"]],
	"town": [["calm", "", ""], ["repair", "des maçons réparent", "builders repair"], ["domino", "un immeuble abîme son voisin", "falls hurt the next one"], ["hunger", "la faim te ronge", "hunger gnaws at you"]],
}
const FEAST := 20
const ZAP := 3.4              # cycle d'une fenêtre électrique
const ZAP_ON := 1.7
const TANK_V := 46.0
const WARN := 1.5             # cible au sol avant la bombe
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

var rules: Dictionary = {}
var fur := FUR
var eaten := 0
var order: Array = []         # indices des immeubles, du premier au dernier
var tanks: Array = []         # {x, dir, t, boom}
var tank_t := 3.0
var bombs: Array = []         # {x, t, y}
var bomb_t := 5.0
var stun := 0.0
var repair_t := 3.0
var flames := 0.0
var flame_to := Vector2.ZERO
var crushed := 0              # fenêtres écrasées pendant cette chute
var high := 0.0               # point le plus haut du saut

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
	rules = data.params.rules
	_apply_rules()
	# rues élargies pour occuper tout l'écran
	var spare := (PW - 30.0 - x) / buildings.size()
	for i in buildings.size():
		buildings[i].x += maxf(0.0, spare) * i
	fig.size = 1.25
	fig.reset(feet, 1)

func _apply_rules() -> void:
	match rules.beast:
		"lizard":
			fur = Color("3f9a4a")
		"bunny":
			fur = Color("e8dcd8")
	for b in buildings:
		for c in b.cells:
			if rules.army == "zap":
				c.zap = rng.randf() * ZAP if rng.randf() < 0.3 else -1.0
			if rules.army != "guns" and c.who == "gun" and rng.randf() < 0.6:
				c.who = ""
			if rules.aim == "feast" and c.who == "" and rng.randf() < 0.12:
				c.who = "man"
	for i in buildings.size():
		order.append(i)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	if rules.aim == "feast":
		round_time = minf(round_time, 80.0)
	if rules.town == "repair" or rules.aim == "order":
		round_time += 15.0

## Immeuble au drapeau (-1 s'il n'y a pas d'ordre).
func flagged() -> int:
	if rules.aim == "order":
		for i in order:
			if buildings[i].state == "up":
				return i
	return -1

func allowed(b: Dictionary) -> bool:
	var f := flagged()
	return f < 0 or buildings[f] == b

func zapping(c: Dictionary) -> bool:
	return c.get("zap", -1.0) >= 0.0 and fposmod(clock + c.zap, ZAP) < ZAP_ON

func _ate(at: Vector2, heal: float) -> void:
	eaten += 1
	hp = minf(100.0, hp + heal * (1.6 if rules.town == "hunger" else 1.0))
	roar = 0.5
	fx.popup(at, ("MIAM !" if SaveSystem.lang == "fr" else "YUM!") if rules.aim != "feast" else "%d/%d" % [mini(eaten, FEAST), FEAST], Color("8df59a"), 18)
	Snd.play(self, "good", 0.7)
	GameManager.add_score(5)

func _hurt(n: float) -> void:
	hp -= n
	hurt_t = 0.25
	fx.shake(4.0)
	Snd.play(self, "hurt", 1.0)

func _army(delta: float) -> void:
	stun = maxf(0.0, stun - delta)
	flames = maxf(0.0, flames - delta)
	if rules.town == "hunger":
		hp -= 1.5 * delta
	if rules.town == "repair":
		repair_t -= delta
		if repair_t <= 0.0:
			repair_t = rng.randf_range(2.2, 3.4)
			var b: Dictionary = buildings[rng.randi_range(0, buildings.size() - 1)]
			if b.state == "up" and (on < 0 or buildings[on] != b):
				for k in b.cells.size():
					if not b.cells[k].ok:
						b.cells[k].ok = true
						fx.puff(cell_rect(b, k).get_center(), Color(1, 1, 1, 0.8), 6)
						fx.popup(cell_rect(b, k).get_center(), "TOC TOC" if SaveSystem.lang == "fr" else "KNOCK", Color("ffd060"), 14)
						Snd.play(self, "click", 1.2)
						break
	if rules.army == "tanks":
		tank_t -= delta
		if tank_t <= 0.0 and tanks.size() < 2:
			tank_t = rng.randf_range(6.0, 9.0)
			var d := 1.0 if feet.x > PW / 2 else -1.0
			tanks.append({"x": -40.0 if d > 0 else PW + 40.0, "dir": d, "t": 2.5, "dead": false})
		for t in tanks:
			if absf(t.x - PW / 2) > 330.0 or absf(t.x - feet.x) > 260.0:
				t.dir = signf(feet.x - t.x) if absf(t.x - feet.x) > 30.0 else t.dir
				t.x += t.dir * TANK_V * delta
			t.t -= delta
			if t.t <= 0.0:
				t.t = 3.7
				t.dir = signf(feet.x - t.x) if feet.x != t.x else t.dir
				_shoot(Vector2(t.x + t.dir * 34.0, GROUND - 30.0), 210.0)
				bullets[-1].big = true
			# un monstre qui retombe dessus l'aplatit
			if vel.y > 300.0 and feet.y > GROUND - 46.0 and absf(t.x - feet.x) < 46.0:
				_wreck(t)
		tanks = tanks.filter(func(t: Dictionary) -> bool: return not t.dead)
	if rules.army == "jets":
		bomb_t -= delta
		if bomb_t <= 0.0:
			bomb_t = rng.randf_range(4.0, 6.0)
			bombs.append({"x": feet.x, "t": WARN, "y": -40.0})
			Snd.play(self, "swish", 0.6)
		for b in bombs:
			b.t -= delta
			if b.t <= 0.0:
				b.y += 620.0 * delta
				var at := Vector2(b.x, b.y)
				if _under(at) >= 0 or b.y >= GROUND - 6.0 or at.distance_to(feet - Vector2(0, 60)) < 46.0:
					b.dead = true
					_blast(at)
		bombs = bombs.filter(func(b: Dictionary) -> bool: return not b.has("dead"))

func _wreck(t: Dictionary) -> void:
	t.dead = true
	fx.boom(Vector2(t.x, GROUND - 20), 1.6)
	fx.shake(9.0)
	_debris(Vector2(t.x, GROUND - 24), 12)
	Snd.play(self, "big")
	GameManager.add_score(30)

## Une bombe ouvre tout autour d'elle, immeubles compris.
func _blast(at: Vector2) -> void:
	fx.boom(at, 2.0)
	fx.shake(12.0)
	Snd.play(self, "big", 0.8)
	if at.distance_to(feet - Vector2(0, 50)) < 74.0:
		_hurt(12.0)
	for b in buildings:
		if b.state == "up":
			for k in b.cells.size():
				if b.cells[k].ok and cell_rect(b, k).get_center().distance_to(at) < 66.0:
					_break(b, k, false)

## Le lapin retombe : tout ce qu'il traverse s'effondre, trois fenêtres au plus.
func _crush() -> void:
	if on >= 0 or vel.y <= 0.0 or feet.y >= GROUND:
		if vel.y <= 0.0 or feet.y >= GROUND:
			crushed = 0
		return
	if rules.beast != "bunny" or vel.y < 240.0 or crushed >= 3:
		return
	for b in buildings:
		if b.state == "up" and allowed(b):
			for k in b.cells.size():
				if crushed < 3 and b.cells[k].ok and cell_rect(b, k).grow(8.0).has_point(feet - Vector2(0, 8)):
					# une décharge arrête net la descente
					crushed = crushed + 1 if not zapping(b.cells[k]) else 3
					_hit_cell(b, k)

## Frappe une fenêtre : gare aux électriques.
func _hit_cell(b: Dictionary, k: int) -> void:
	var c: Dictionary = b.cells[k]
	if zapping(c):
		_hurt(5.0)
		stun = 0.45
		Sfx.play("zap")
		fx.burst(cell_rect(b, k).get_center(), Color("80e8ff"), 12, 220.0)
		if on >= 0:
			on = -1
			vel = Vector2(-facing * 60.0, -120.0)
		return
	_break(b, k)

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
	_crush()
	_army(delta)
	_buildings(delta)
	_people(delta)
	_shooters(delta)
	if hp <= 0.0 or round_time <= 0.0:
		_end(false)
	elif eaten >= FEAST if rules.aim == "feast" else destroyed >= buildings.size():
		_end(true)

func _under(p: Vector2) -> int:
	for i in buildings.size():
		if buildings[i].state != "gone" and rect_of(buildings[i]).grow_individual(14, 0, 14, 0).has_point(p):
			return i
	return -1

func _move(delta: float) -> void:
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if stun > 0.0:
		dir = Vector2.ZERO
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
				vel = Vector2(dir.x * WALK, -480.0 if rules.beast != "bunny" else -620.0)
				jump = false
	if on < 0:
		if feet.y < GROUND or vel.y < 0.0:
			vel.y += GRAV * delta
			vel.x = dir.x * WALK
		else:
			vel = Vector2(dir.x * WALK, (-560.0 if rules.beast != "bunny" else -800.0) if jump else 0.0)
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
	if Input.is_action_just_pressed("ui_accept") and punch_t <= 0.0 and stun <= 0.0:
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
	if rules.beast == "lizard":
		_breathe(chest, aim)
	else:
		if rules.beast == "bunny":
			punch_t = PUNCH_CD * 1.5
		_strike(aim, 62.0)
	for t in tanks:
		if absf(t.x - feet.x - facing * 30.0) < 62.0 and feet.y > GROUND - 60.0:
			_wreck(t)
	if not copter.is_empty() and copter.pos.distance_to(chest) < 110.0:
		_debris(copter.pos, 14)
		GameManager.add_score(30)
		fx.boom(copter.pos, 1.6)
		fx.shake(10.0)
		Snd.play(self, "big")
		copter = {}
		copter_t = 12.0

## Souffle : trois fenêtres en enfilade, mais il faut reprendre haleine.
func _breathe(chest: Vector2, aim: Vector2) -> void:
	punch_t = PUNCH_CD * 2.4
	flames = 0.4
	var dir := (aim - chest).normalized()
	flame_to = chest + dir * 165.0
	Sfx.play("swish", 0.5, 4.0)
	for i in 3:
		_strike(aim + dir * i * 42.0, 40.0 if i else 62.0)

func _strike(aim: Vector2, reach: float) -> void:
	var best := reach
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
	if hit_b != null and not allowed(hit_b):
		Sfx.play("metal")
		fx.popup(aim, "LE DRAPEAU D'ABORD" if SaveSystem.lang == "fr" else "FLAG FIRST", Color("ffb0a0"), 14)
	elif hit_b != null:
		_hit_cell(hit_b, hit_k)

func _break(b: Dictionary, k: int, eat := true) -> void:
	var c: Dictionary = b.cells[k]
	c.ok = false
	fist = cell_rect(b, k).get_center()
	_debris(fist, 6)
	fx.puff(fist, Color(0.9, 0.85, 0.75, 0.6), 5)
	fx.shake(4.0)
	Snd.play(self, "hit", 0.8)
	GameManager.add_score(2)
	if c.who == "man" and eat:
		_ate(fist, 10.0)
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
				if rules.town == "domino":
					_domino(b)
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

## L'écroulement éventre les voisins, des deux côtés.
func _domino(b: Dictionary) -> void:
	var i := buildings.find(b)
	for j in [i - 1, i + 1]:
		if j >= 0 and j < buildings.size() and buildings[j].state == "up":
			for k in buildings[j].cells.size():
				if buildings[j].cells[k].ok and rng.randf() < 0.35:
					_break(buildings[j], k, false)

func _people(delta: float) -> void:
	people_t -= delta
	if people_t <= 0.0 and people.size() < 5:
		people_t = rng.randf_range(1.5, 3.0)
		var d := 1.0 if rng.randf() < 0.5 else -1.0
		people.append({"x": -10.0 if d > 0 else PW + 10.0, "dir": d})
	for p in people:
		# un monstre immobile se voit de loin : les passants font demi-tour
		if vel == Vector2.ZERO and absf(p.x - feet.x) < 60.0 and p.x != feet.x:
			p.dir = signf(p.x - feet.x)
		p.x += p.dir * 75.0 * delta
		if vel != Vector2.ZERO and feet.y >= GROUND - 5.0 and absf(p.x - feet.x) < 26.0:
			p.eaten = true
			_ate(feet - Vector2(0, 120), 8.0)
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
			hp -= 4.0 if not s.has("big") else 6.0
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
	_draw_army()
	for p in people:
		_small(Vector2(p.x, GROUND + 6), Color.from_hsv(fposmod(p.dir * 0.3 + people.find(p) * 0.21, 1.0), 0.6, 0.9))
	if not copter.is_empty():
		_draw_copter()
	_draw_beast()
	if punch_t > PUNCH_CD - 0.14 and fist != Vector2.ZERO:
		Deco.impact(self, fist, 36.0, minf(1.0, (punch_t - PUNCH_CD + 0.14) / 0.14), Color("ffb03a"))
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
	if rules.aim == "feast":
		UiTheme.text(self, Vector2(480, 62), ("Repas %d/%d" if fr else "Meals %d/%d") % [mini(eaten, FEAST), FEAST], 18, Color("8df59a"), 0)

## Chars, cibles des avions et drapeau.
func _draw_army() -> void:
	for t in tanks:
		var q := Vector2(t.x, GROUND)
		Deco.box(self, Rect2(q + Vector2(-32, -18), Vector2(64, 18)), Color("4a5a3a"), 8)
		for i in 4:
			Deco.ball(self, q + Vector2(-22 + i * 15, -7), Vector2(6, 6), Color("2a3020"), Deco.INK, 2.0)
		Deco.box(self, Rect2(q + Vector2(-17, -36), Vector2(34, 19)), Color("6a8a4a"), 6)
		Deco.limb(self, [q + Vector2(t.dir * 14, -28), q + Vector2(t.dir * 42, -34)], Color("5a7a3a"), 7.0)
		if t.t < 0.6 and fmod(clock, 0.16) < 0.08:
			draw_colored_polygon(Deco.star(q + Vector2(t.dir * 48, -35), 12), Color("ff3322"))
	for b in bombs:
		if b.t > 0.0:
			var w := 46.0
			draw_rect(Rect2(b.x - w / 2, 0, w, GROUND), Color(1, 0.15, 0.1, 0.14 + 0.1 * sin(clock * 18.0)))
			for k in 2:
				draw_line(Vector2(b.x - 16, 74 + k * 20), Vector2(b.x, 88 + k * 20), Color("ff4030"), 6.0)
				draw_line(Vector2(b.x + 16, 74 + k * 20), Vector2(b.x, 88 + k * 20), Color("ff4030"), 6.0)
			var px: float = b.x + (b.t / WARN) * 560.0
			Deco.limb(self, [Vector2(px + 20, 60), Vector2(px + 34, 46)], Color("6a7488"), 8.0)
			Deco.limb(self, [Vector2(px - 30, 63), Vector2(px + 32, 61)], Color("8a94a8"), 13.0)
			Deco.ball(self, Vector2(px - 14, 57), Vector2(9, 5), Color("9be8ff"), Deco.INK, 2.0)
		else:
			Deco.ball(self, Vector2(b.x, b.y), Vector2(9, 15), Color("3a3f50"))
			draw_colored_polygon(PackedVector2Array([Vector2(b.x - 10, b.y - 22), Vector2(b.x + 10, b.y - 22), Vector2(b.x, b.y - 8)]), Color("ff5a3a"))
	var f := flagged()
	if f >= 0:
		var r := rect_of(buildings[f])
		var m := Vector2(r.position.x + r.size.x * 0.25, r.position.y - 10)
		draw_line(m, m + Vector2(0, -46), Deco.INK, 5.0)
		var w := sin(clock * 6.0) * 4.0
		Deco.shape(self, PackedVector2Array([m + Vector2(0, -46), m + Vector2(36, -38 + w), m + Vector2(0, -24)]), Color("ff3a4a"))
		draw_rect(r.grow(6.0), Color(1, 0.9, 0.3, 0.6 + 0.4 * sin(clock * 5.0)), false, 4.0)
	if flames > 0.0:
		var from := feet - Vector2(-facing * 14.0, 98)
		for i in 9:
			var k := (i + 1) / 9.0
			var j := Vector2(sin(clock * 50.0 + i * 2.0), cos(clock * 43.0 + i)) * 7.0 * k
			draw_circle(from.lerp(flame_to, k) + j, 7.0 + 17.0 * k, Color(1, 0.35 + 0.5 * (1.0 - k), 0.1, 0.75 * flames / 0.4))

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
	var fur := Color("ff7a5a") if hurt_t > 0.0 and fmod(hurt_t, 0.1) < 0.05 else self.fur
	var back := fur.darkened(0.25)
	if feet.y >= GROUND:
		draw_colored_polygon(Deco.oval(Vector2(feet.x, GROUND + 4), Vector2(44, 8)), Color(0, 0, 0, 0.35))
	var skin := Color("b9b2ae") if rules.beast == "ape" else Color("c8e08a") if rules.beast == "lizard" else Color("ffb8c8")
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
	if rules.beast != "ape":
		_draw_head(head, fur, skin)
		return
	var t := Sprites.tex(ART % "gorilla")
	var big := 62.0 + (8.0 * absf(sin(clock * 20.0)) if roar > 0.0 else 0.0)
	var h := big * t.get_height() / t.get_width()
	draw_texture_rect(t, Rect2(head - Vector2(big, h) / 2.0, Vector2(big, h)), false, Color(1, 0.6, 0.5) if hurt_t > 0.0 else Color.WHITE)

func _draw_head(h: Vector2, col: Color, skin: Color) -> void:
	var f := float(facing)
	var open := 7.0 if roar > 0.0 or flames > 0.0 else 2.0
	if rules.beast == "lizard":
		for i in 3:
			Deco.shape(self, PackedVector2Array([h + Vector2(-f * (4 + i * 9), -18 + i * 5), h + Vector2(-f * (14 + i * 9), -32 + i * 8), h + Vector2(-f * (16 + i * 9), -12 + i * 7)]), Color("ff8a3a"))
		Deco.limb(self, [h + Vector2(f * 8, 6 + open), h + Vector2(f * 34, 8 + open)], skin, 11.0)
		Deco.limb(self, [h, h + Vector2(f * 36, -1)], col, 22.0)
		for i in 3:
			draw_colored_polygon(PackedVector2Array([h + Vector2(f * (18 + i * 8), 7), h + Vector2(f * (25 + i * 8), 7), h + Vector2(f * (21 + i * 8), 14)]), Color.WHITE)
		Deco.ball(self, h + Vector2(f * 5, -11), Vector2(8, 8), Color("ffe84a"), Deco.INK, 2.0)
		draw_circle(h + Vector2(f * 8, -11), 3.5, Deco.INK)
	else:
		for k in [-9.0, 9.0]:
			var tip := h + Vector2(k * 1.5 - f * 5.0, -56 + sin(clock * 7.0 + k) * 3.0)
			Deco.limb(self, [h + Vector2(k, -14), tip], col, 13.0)
			draw_line(h + Vector2(k, -20), tip + Vector2(0, 4), skin, 5.0)
		Deco.ball(self, h, Vector2(26, 23), col)
		Deco.ball(self, h + Vector2(f * 13, 7), Vector2(12, 9), Color.WHITE, Deco.INK, 2.0)
		draw_rect(Rect2(h + Vector2(f * 14 - 5, 12), Vector2(10, 7 + open)), Color.WHITE)
		draw_circle(h + Vector2(f * 15, 1), 4.0, Color("ff6a8a"))
		Deco.ball(self, h + Vector2(f * 6, -7), Vector2(6, 7), Color("ff4a4a"), Deco.INK, 2.0)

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
		if c.get("zap", -1.0) >= 0.0:
			var live := zapping(c)
			draw_rect(w, Color(0.3, 0.9, 1, 0.75) if live else Color(0.1, 0.16, 0.3, 0.7))
			var z := w.get_center() + (Vector2(sin(clock * 60.0) * 2.0, 0) if live else Vector2.ZERO)
			draw_polyline(PackedVector2Array([z + Vector2(5, -13), z + Vector2(-5, 1), z + Vector2(5, 0), z + Vector2(-5, 13)]), Color("fff860") if live else Color("7a8a50"), 4.0)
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
