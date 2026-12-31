extends StyleBase
## Duel à la Karateka / Yie Ar Kung-Fu : un seul round, distance, poing court, pied long, garde en reculant.

const Fighter := preload("res://styles/fighting/fighter.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Kung-Fu Duel",
	"fr": "←→ : bouger (reculer = garde)  Espace : poing  Maj : pied",
	"en": "←→: move (back = guard)  Space: punch  Shift: kick",
	"goal_fr": "Mets ton adversaire K.O., ou garde plus de vie que lui à la fin du temps.",
	"goal_en": "Knock your opponent out, or have more health when time runs out.",
}
const FLOOR_Y := 450.0
const SPEED := 210.0
const AI_SPEED := 150.0

var player := Fighter.new()
var enemy := Fighter.new()
var round_time := 60.0
var finished := false
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var sparks: Array = []
var fx := Fx.new()
var queued := ""          # touche pressée pendant l'arrêt sur image
var freeze := 0.0        # arrêt sur image des gros coups
var clock := 0.0
var petals: Array = []

var ai_t := 0.8
var ai_dir := 0.0
var ai_next := ""
var ai_kick := 0.4
var ai_aggro := 0.6
var ai_saw_move := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 31337
	palette = data.params.get("palette", {})
	round_time = data.params.get("round_time", 60.0)
	player.reset(Vector2(280, FLOOR_Y), 1)
	enemy.reset(Vector2(680, FLOOR_Y), -1)
	enemy.slow = 1.35
	player.gi = Color("f7f3ea")
	enemy.gi = Color("2f2a4a")
	enemy.belt = Color("e23b4e")
	enemy.band = Color("1b1426")
	for i in 26:
		petals.append(Vector3(randf() * 960.0, randf() * 460.0, randf() * TAU))
	ai_kick = rng.randf_range(0.25, 0.6)
	ai_aggro = rng.randf_range(0.75, 0.95)

func _tapped(action: String) -> bool:
	if Input.is_action_just_pressed(action) or queued == action:
		queued = ""
		return true
	return false

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	freeze -= delta
	for i in petals.size():
		var q: Vector3 = petals[i]
		petals[i] = Vector3(fposmod(q.x - (26.0 + 14.0 * sin(clock + q.z)) * delta, 980.0), fposmod(q.y + 30.0 * delta, 470.0), q.z)
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
	if freeze > 0.0 and not finished:
		for a in ["btn_c", "ui_accept"]:
			if Input.is_action_just_pressed(a):
				queued = a
		return
	if finished:
		player.update(delta)
		enemy.update(delta)
		return
	round_time -= delta
	if _tapped("ui_accept"):
		if player.strike("punch"):
			Snd.play(self, "swish")
	elif _tapped("btn_c"):
		if player.strike("kick"):
			Snd.play(self, "swish", 0.8)
	_ai(delta)
	var a: String = player.step(delta, Input.get_axis("ui_left", "ui_right"), SPEED, false, enemy.feet.x)
	var b: String = enemy.step(delta, ai_dir, AI_SPEED, false, player.feet.x)
	Fighter.separate(player, enemy)
	if a != "":
		_impact(player, enemy, a)
	if b != "":
		_impact(enemy, player, b)
	if player.hp <= 0.0 or enemy.hp <= 0.0 or round_time <= 0.0:
		_end_round()

## L'adversaire réfléchit 2 à 4 fois par seconde : s'approcher, frapper, reculer.
func _ai(delta: float) -> void:
	ai_t -= delta
	if player.move != "" and not ai_saw_move:
		ai_saw_move = true
		if enemy.is_free() and rng.randf() < 0.45:
			ai_dir = signf(enemy.feet.x - player.feet.x)
			ai_t = 0.3
	elif player.move == "":
		ai_saw_move = false
	if ai_t > 0.0 or not enemy.is_free():
		return
	ai_t = rng.randf_range(0.2, 0.4)
	var to := player.feet.x - enemy.feet.x
	if absf(to) > 100.0:
		ai_dir = signf(to)
		if absf(to) < 170.0 and rng.randf() < 0.25:
			ai_dir = 0.0
		return
	ai_dir = 0.0
	if rng.randf() < ai_aggro:
		enemy.strike("kick" if rng.randf() < ai_kick or absf(to) > 80.0 else "punch")
	elif rng.randf() < 0.5:
		ai_dir = -signf(to)

func _impact(from: Fighter, to: Fighter, m: String) -> void:
	if not from.reaches(m, to):
		return
	var mv: Dictionary = Fighter.MOVES[m]
	var at := Vector2(to.feet.x - from.facing * 14.0, to.feet.y - (118.0 if m == "punch" else 88.0))
	if to.guard and to.facing == -from.facing:
		to.vel.x = from.facing * mv.push
		to.stun = 0.12
		if to == enemy:
			ai_t = 0.12
		sparks.append({"pos": at, "t": 0.25, "col": Color("88ccff"), "r": 20.0})
		Snd.play(self, "tick", 0.5)
		return
	to.hurt(mv.dmg, mv.stun, from.facing * mv.push)
	sparks.append({"pos": at, "t": 0.25, "col": Color("ffb03a"), "r": 34.0 if m == "punch" else 46.0})
	fx.burst(at, Color("ffe36b"), 10, 260.0, 4.0)
	fx.shake(4.0 if m == "punch" else 7.0)
	freeze = 0.05 if m == "punch" else 0.09
	Snd.play(self, "hit", 1.1 if m == "punch" else 0.8)
	if from == player:
		GameManager.add_score(int(mv.dmg))

func _end_round() -> void:
	finished = true
	var win := player.hp > enemy.hp
	var loser := enemy if win else player
	var winner := player if win else enemy
	winner.set_pose(StickMan.WIN)
	if loser.hp <= 0.0:
		Snd.play(self, "big")
		fx.shake(14.0)
		fx.puff(loser.feet, Color(1, 0.95, 0.85, 0.7), 14)
		loser.start_ragdoll(FLOOR_Y, Vector2(winner.facing * 70, -240))
	if win:
		GameManager.add_score(200 + int(player.hp))
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_place()
	enemy.paint(self, Color("ff5566"), -fx.offset)
	player.paint(self, Color(palette.get("player", "ffee00")), -fx.offset)
	for s in sparks:
		Deco.impact(self, s.pos, s.r, s.t / 0.25, s.col)
	for q in petals:
		var a: float = q.z + clock * 2.0
		draw_colored_polygon(Deco.oval(Vector2(q.x, q.y), Vector2(5, 2.6), a, 8), Color("ffc2d8"))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	Deco.life(self, Rect2(40, 30, 360, 22), player.hp / 100.0, player.late, Color("7ee06b") if player.hp > 30.0 else Color("ff8a2b"), true)
	Deco.life(self, Rect2(560, 30, 360, 22), enemy.hp / 100.0, enemy.late, Color("ff5566"), false)
	UiTheme.text(self, Vector2(44, 78), "TOI" if fr else "YOU", 14, Color("ffe66b"))
	UiTheme.text(self, Vector2(916, 78), "RIVAL", 14, Color("ff8a8a"), 1)
	Deco.ball(self, Vector2(480, 44), Vector2(36, 32), Color("7a2436"))
	UiTheme.text(self, Vector2(481, 55), "%d" % ceili(maxf(0.0, round_time)), 24, Color.WHITE, 0)

## Cour de dojo au soleil couchant : mont enneigé, pagode, portique, cerisier, plancher.
func _draw_place() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 200), Color("5b3a86"), Color("e8607a"))
	Deco.grad(self, Rect2(-20, 179, 1000, 200), Color("e8607a"), Color("ffd58a"))
	Deco.glow(self, Vector2(610, 232), 210, Color(1, 0.8, 0.45, 0.5))
	draw_circle(Vector2(610, 232), 78, Color("fff0b8"))
	for i in 6:
		var x := fposmod(i * 190.0 + clock * (5.0 + i % 3), 1160.0) - 100.0
		var y := 92.0 + (i * 47) % 110
		for k in 3:
			draw_colored_polygon(Deco.oval(Vector2(x + k * 34, y + (k % 2) * 7), Vector2(58, 7)), Color(1, 0.82, 0.76, 0.5))
	# mont enneigé
	draw_colored_polygon(PackedVector2Array([Vector2(60, 350), Vector2(200, 238), Vector2(268, 168), Vector2(312, 160), Vector2(352, 172), Vector2(430, 246), Vector2(590, 350)]), Color("6a4a8e"))
	draw_colored_polygon(PackedVector2Array([Vector2(312, 160), Vector2(352, 172), Vector2(430, 246), Vector2(590, 350), Vector2(400, 350)]), Color("5a3d80"))
	draw_colored_polygon(PackedVector2Array([Vector2(222, 216), Vector2(268, 168), Vector2(312, 160), Vector2(352, 172), Vector2(396, 214), Vector2(370, 206), Vector2(352, 228), Vector2(326, 204), Vector2(302, 232), Vector2(276, 206), Vector2(250, 226)]), Color("fff1ee"))
	for w in [[Color("7a4a86"), 330.0, 0.011, 20.0], [Color("56356e"), 366.0, 0.017, 16.0]]:
		var pts := PackedVector2Array()
		for i in 34:
			pts.append(Vector2(i * 30.0 - 15.0, w[1] - sin(i * 30.0 * w[2] + w[1]) * w[3] - sin(i * 1.9) * 5.0))
		pts.append(Vector2(980, 460))
		pts.append(Vector2(-20, 460))
		draw_colored_polygon(pts, w[0])
	_pagoda(Vector2(150, 404), 1.0)
	_torii(Vector2(740, 420))
	_cherry()
	# muret puis plancher
	draw_rect(Rect2(-20, 392, 1000, 34), Color("e9d9bd"))
	draw_rect(Rect2(-20, 384, 1000, 11), Color("3b2946"))
	for i in 34:
		draw_circle(Vector2(i * 30.0 - 10, 395), 7, Color("4c3658"))
	Deco.grad(self, Rect2(-20, 418, 1000, 140), Color("c98a52"), Color("7d4a30"))
	for i in 17:
		var x := (i - 8) * 74.0
		draw_line(Vector2(480 + x, 418), Vector2(480 + x * 1.7, 552), Color("5e3424"), 2.5)
	draw_line(Vector2(-20, 419), Vector2(980, 419), Color("4a2820"), 5.0)
	draw_line(Vector2(-20, 424), Vector2(980, 424), Color(1, 0.85, 0.6, 0.5), 2.0)
	for x in [60.0, 480.0, 900.0]:
		draw_line(Vector2(x, -20), Vector2(x, 92), Deco.INK, 2.0)
		Deco.lantern(self, Vector2(x + sin(clock * 1.2 + x) * 3.0, 122), 0.95, Color("ff5a3a"))

func _pagoda(b: Vector2, k: float) -> void:
	for i in 4:
		var w := (92.0 - i * 15.0) * k
		var y := b.y - i * 58.0 * k
		draw_rect(Rect2(b.x - w * 0.62, y - 44 * k, w * 1.24, 46 * k), Color("8a3242"))
		for j in 4:
			draw_rect(Rect2(b.x - w * 0.5 + j * w * 0.28, y - 34 * k, w * 0.15, 24 * k), Color("ffd88a"))
		var pts := PackedVector2Array([Vector2(b.x - w * 1.12, y - 40 * k), Vector2(b.x - w * 0.8, y - 50 * k), Vector2(b.x - w * 0.5, y - 66 * k), Vector2(b.x + w * 0.5, y - 66 * k), Vector2(b.x + w * 0.8, y - 50 * k), Vector2(b.x + w * 1.12, y - 40 * k)])
		draw_colored_polygon(pts, Color("3a2648"))
		draw_line(pts[0], pts[5], Color("22142e"), 4.0)
	draw_line(Vector2(b.x, b.y - 240 * k), Vector2(b.x, b.y - 280 * k), Color("22142e"), 5.0)
	for i in 3:
		draw_circle(Vector2(b.x, b.y - (250 + i * 10) * k), 5.0 - i, Color("d8a03a"))

func _torii(b: Vector2) -> void:
	var red := Color("c8303c")
	for s in [-1.0, 1.0]:
		Deco.shape(self, PackedVector2Array([Vector2(b.x + s * 62 - 8, b.y - 142), Vector2(b.x + s * 62 + 8, b.y - 142), Vector2(b.x + s * 70 + 9, b.y), Vector2(b.x + s * 70 - 9, b.y)]), red, Color("4a1020"), 2.5)
		draw_rect(Rect2(b.x + s * 70 - 12, b.y - 14, 24, 14), Color("2a1428"))
	Deco.shape(self, PackedVector2Array([Vector2(b.x - 88, b.y - 112), Vector2(b.x + 88, b.y - 112), Vector2(b.x + 88, b.y - 100), Vector2(b.x - 88, b.y - 100)]), red, Color("4a1020"), 2.5)
	Deco.shape(self, PackedVector2Array([Vector2(b.x - 112, b.y - 168), Vector2(b.x, b.y - 156), Vector2(b.x + 112, b.y - 168), Vector2(b.x + 100, b.y - 142), Vector2(b.x - 100, b.y - 142)]), red, Color("4a1020"), 2.5)
	draw_polyline(PackedVector2Array([Vector2(b.x - 114, b.y - 171), Vector2(b.x, b.y - 159), Vector2(b.x + 114, b.y - 171)]), Color("2a1428"), 8.0)

func _cherry() -> void:
	var bark := Color("4a2a3a")
	draw_polyline(PackedVector2Array([Vector2(980, 330), Vector2(930, 230), Vector2(880, 150), Vector2(800, 104), Vector2(730, 96)]), bark, 16.0)
	draw_polyline(PackedVector2Array([Vector2(905, 190), Vector2(850, 196), Vector2(806, 180)]), bark, 8.0)
	draw_polyline(PackedVector2Array([Vector2(870, 140), Vector2(880, 90), Vector2(850, 50)]), bark, 9.0)
	for i in 34:
		var q: Vector2 = [Vector2(735, 96), Vector2(790, 100), Vector2(850, 128), Vector2(810, 178), Vector2(852, 56), Vector2(900, 88), Vector2(930, 190)][i % 7]
		var p := q + Vector2.from_angle(i * 2.4) * (8.0 + (i * 11) % 30) + Vector2(sin(clock + i) * 1.5, 0)
		draw_circle(p, 15 + i % 6, [Color("e87aa4"), Color("f79abc"), Color("ffc2d8")][(i / 7 + i) % 3])
