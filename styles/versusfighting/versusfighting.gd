extends StyleBase
## Versus fighting à la Street Fighter II : deux manches gagnantes, saut, garde, poing, pied et boule de feu.

const Fighter := preload("res://styles/fighting/fighter.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Rue de la Castagne",
	"title_en": "Knuckle Street",
	"fr": "←→ : bouger/garde  ↑ : saut  Espace : poing  Maj : pied  X : boule de feu",
	"en": "←→: move/guard  ↑: jump  Space: punch  Shift: kick  X: fireball",
	"goal_fr": "Gagne deux manches : mets le rival K.O. ou finis avec plus de vie.",
	"goal_en": "Win two rounds: knock your rival out or finish with more health.",
}
const FLOOR_Y := 450.0
const SPEED := 230.0
const AI_SPEED := 190.0
const BALL_SPEED := 380.0
const BALL_DMG := 8.0
const BALL_CD := 1.6

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var player := Fighter.new()
var enemy := Fighter.new()
var wins := [0, 0]
var round_no := 1
var round_len := 45.0
var time_left := 45.0
var pause_t := 0.0
var banner := ""
var balls: Array = []
var ball_cd := [0.0, 0.0]
var sparks: Array = []
var fx := Fx.new()
var queued := ""          # touche pressée pendant l'arrêt sur image
var freeze := 0.0
var clock := 0.0
var cheer := 0.0

var ai_t := 0.8
var ai_dir := 0.0
var ai_jump := false
var ai_saw := false
var ai_seen_ball = null
var ai_fire := 0.35

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5656
	palette = data.params.get("palette", {})
	round_len = data.params.get("vf_time", 60.0)
	ai_fire = rng.randf_range(0.4, 0.65)
	enemy.slow = 1.3
	player.gi = Color("3a6fe0")
	player.belt = Color("ffd23b")
	enemy.gi = Color("8a2f6a")
	enemy.belt = Color("f4e9d0")
	enemy.band = Color("f4e9d0")
	_start_round()

func _start_round() -> void:
	player.reset(Vector2(260, FLOOR_Y), 1)
	enemy.reset(Vector2(700, FLOOR_Y), -1)
	balls.clear()
	ball_cd = [0.0, 1.0]
	time_left = round_len
	ai_t = 0.5
	ai_dir = 0.0
	banner = "ROUND %d" % round_no
	pause_t = 0.8

func _tapped(action: String) -> bool:
	if Input.is_action_just_pressed(action) or queued == action:
		queued = ""
		return true
	return false

func _physics_process(delta: float) -> void:
	clock += delta
	cheer = maxf(0.0, cheer - delta)
	fx.update(delta)
	freeze -= delta
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
	if freeze > 0.0 and not finished:
		for a in ["btn_b", "btn_c", "ui_accept", "ui_up"]:
			if Input.is_action_just_pressed(a):
				queued = a
		return
	if finished:
		player.update(delta)
		enemy.update(delta)
		return
	if pause_t > 0.0:
		pause_t -= delta
		player.update(delta)
		enemy.update(delta)
		if pause_t <= 0.0:
			banner = ""
			if player.hp <= 0.0 or enemy.hp <= 0.0 or time_left <= 0.0:
				_start_round()
		return
	time_left -= delta
	for i in 2:
		ball_cd[i] = maxf(0.0, ball_cd[i] - delta)
	if _tapped("ui_accept"):
		if player.strike("punch"):
			Snd.play(self, "swish")
	elif _tapped("btn_c"):
		if player.strike("kick"):
			Snd.play(self, "swish", 0.8)
	elif _tapped("btn_b"):
		_cast(player)
	_ai(delta)
	var a: String = player.step(delta, Input.get_axis("ui_left", "ui_right"), SPEED, _tapped("ui_up"), enemy.feet.x)
	var b: String = enemy.step(delta, ai_dir, AI_SPEED, ai_jump, player.feet.x)
	ai_jump = false
	Fighter.separate(player, enemy)
	_impact(player, enemy, a)
	_impact(enemy, player, b)
	_update_balls(delta)
	if player.hp <= 0.0 or enemy.hp <= 0.0 or time_left <= 0.0:
		_end_round()

func _cast(who: Fighter) -> void:
	var i := 0 if who == player else 1
	if ball_cd[i] <= 0.0 and who.grounded() and who.strike("cast"):
		ball_cd[i] = BALL_CD

func _impact(from: Fighter, to: Fighter, m: String) -> void:
	if m == "cast":
		Snd.play(self, "jump", 0.7)
		balls.append({"pos": from.feet + Vector2(from.facing * 60, -105), "dir": from.facing, "from": from})
	elif m != "" and from.reaches(m, to):
		var mv: Dictionary = Fighter.MOVES[m]
		_land(from, to, mv.dmg, mv.stun, mv.push, from.facing, Vector2(to.feet.x - from.facing * 14.0, to.feet.y - (118.0 if m == "punch" else 88.0)))

func _land(from: Fighter, to: Fighter, dmg: float, stun: float, push: float, dir: int, at: Vector2) -> void:
	if to.guard and to.facing == -dir:
		to.vel.x = dir * push
		to.stun = 0.12
		sparks.append({"pos": at, "t": 0.25, "col": Color("88ccff"), "r": 20.0})
		Snd.play(self, "tick", 0.5)
		return
	to.hurt(dmg, stun, dir * push)
	sparks.append({"pos": at, "t": 0.25, "col": Color("ff7ad8"), "r": 30.0 + dmg * 2.0})
	fx.burst(at, Color("fff0a0"), 12, 280.0, 4.0)
	fx.shake(dmg)
	freeze = 0.05 + dmg * 0.005
	cheer = 0.6
	Snd.play(self, "hit", 1.3 - dmg * 0.06)
	if from == player:
		GameManager.add_score(int(dmg))

func _update_balls(delta: float) -> void:
	for b in balls:
		b.pos.x += b.dir * BALL_SPEED * delta
		var to: Fighter = enemy if b.from == player else player
		if absf(b.pos.x - to.feet.x) < 30.0 and to.feet.y > b.pos.y + 20.0:
			b.dead = true
			_land(b.from, to, BALL_DMG, 0.4, 240.0, b.dir, b.pos)
	for b in balls:
		for c in balls:
			if b.dir != c.dir and absf(b.pos.x - c.pos.x) < 24.0:
				b.dead = true
				c.dead = true
				sparks.append({"pos": b.pos, "t": 0.25, "col": Color.WHITE, "r": 40.0})
				Snd.play(self, "splash", 1.6)
	balls = balls.filter(func(b): return not b.get("dead", false) and b.pos.x > -30.0 and b.pos.x < 990.0)

func _ai(delta: float) -> void:
	ai_t -= delta
	var to := player.feet.x - enemy.feet.x
	var away := -signf(to)
	if player.move == "punch" or player.move == "kick":
		if not ai_saw:
			ai_saw = true
			if absf(to) < 140.0 and rng.randf() < 0.55:
				ai_dir = away
				ai_t = 0.3
	else:
		ai_saw = false
	for b in balls:
		if b.from == player and not is_same(b, ai_seen_ball) and absf(b.pos.x - enemy.feet.x) < 150.0:
			ai_seen_ball = b
			var r := rng.randf()
			if r < 0.45:
				ai_jump = enemy.is_free()
			elif r < 0.82:
				ai_dir = away
				ai_t = 0.4
	if ai_t > 0.0 or not enemy.is_free() or not enemy.grounded():
		return
	ai_t = rng.randf_range(0.2, 0.4)
	if absf(to) > 210.0:
		ai_dir = signf(to)
		if rng.randf() < ai_fire:
			ai_dir = 0.0
			_cast(enemy)
	elif absf(to) > 100.0:
		ai_dir = signf(to)
		ai_jump = rng.randf() < 0.08
	else:
		ai_dir = 0.0
		if rng.randf() < 0.8:
			enemy.strike("kick" if absf(to) > 80.0 or rng.randf() < 0.4 else "punch")
		elif rng.randf() < 0.5:
			ai_dir = away

func _end_round() -> void:
	var win := player.hp > enemy.hp
	var draw := player.hp == enemy.hp
	var loser := enemy if win else player
	var winner := player if win else enemy
	if loser.hp <= 0.0:
		Snd.play(self, "big")
		fx.shake(15.0)
		fx.ring(loser.chest(), Color.WHITE, 130.0)
		cheer = 3.0
		loser.start_ragdoll(FLOOR_Y, Vector2(winner.facing * 70, -240))
	if not draw:
		winner.set_pose(StickMan.WIN)
		wins[0 if win else 1] += 1
	banner = "K.O." if loser.hp <= 0.0 else ("TEMPS !" if SaveSystem.lang == "fr" else "TIME!")
	pause_t = 1.6
	round_no += 1
	balls.clear()
	# trois manches au plus : une égalité ne sert pas à jouer sans fin
	if wins[0] >= 2 or wins[1] >= 2 or round_no > 4:
		finished = true
		banner = ""
		if wins[0] > wins[1]:
			GameManager.add_score(300)
			level_won.emit()
		else:
			level_lost.emit()

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_harbour()
	var player_col := Color(palette.get("player", "ffee00"))
	enemy.paint(self, Color("ff8a5a"), -fx.offset)
	player.paint(self, player_col, -fx.offset)
	for b in balls:
		var c: Color = Color("4fc3ff") if b.from == player else Color("ff8a2b")
		Deco.glow(self, b.pos, 62, Color(c, 0.7))
		for i in 4:
			var q: Vector2 = b.pos - Vector2(b.dir * (16 + i * 15), sin(clock * 30.0 + i * 2.0) * 5.0)
			draw_circle(q, 15.0 - i * 3.4, Color(c, 0.75 - i * 0.16))
		draw_circle(b.pos, 19, c)
		draw_colored_polygon(Deco.star(b.pos, 18, clock * 14.0), c.lightened(0.6))
		draw_circle(b.pos, 8, Color.WHITE)
	for s in sparks:
		Deco.impact(self, s.pos, s.r, s.t / 0.25, s.col)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	Deco.life(self, Rect2(40, 28, 360, 24), player.hp / 100.0, player.late, Color("4fd8ff") if player.hp > 30.0 else Color("ff5a4a"), true)
	Deco.life(self, Rect2(560, 28, 360, 24), enemy.hp / 100.0, enemy.late, Color("ff8a2b") if enemy.hp > 30.0 else Color("ff5a4a"), false)
	UiTheme.text(self, Vector2(44, 80), "TOI" if SaveSystem.lang == "fr" else "YOU", 14, Color("9be8ff"))
	UiTheme.text(self, Vector2(916, 80), "RIVAL", 14, Color("ffc08a"), 1)
	UiTheme.text(self, Vector2(480, 56), "%d" % ceili(maxf(0.0, time_left)), 30, Color("ffe66b"), 0)
	for i in 2:
		_pip(Vector2(392 - i * 28, 74), wins[0] > i)
		_pip(Vector2(568 + i * 28, 74), wins[1] > i)
	if banner != "":
		draw_colored_polygon(PackedVector2Array([Vector2(0, 176), Vector2(960, 160), Vector2(960, 236), Vector2(0, 252)]), Color(0.05, 0.02, 0.12, 0.75))
		UiTheme.text(self, Vector2(480, 228), banner, 50, Color("ffe66b"), 0)
	elif player.is_free() and ball_cd[0] <= 0.0 and clock < 8.0 and wins == [0, 0]:
		UiTheme.text(self, Vector2(44, 104), "X : boule prête" if SaveSystem.lang == "fr" else "X: fireball ready", 11, Color.WHITE)

func _pip(p: Vector2, on: bool) -> void:
	draw_colored_polygon(Deco.star(p, 13), Deco.INK)
	draw_colored_polygon(Deco.star(p, 9.5), Color("ffd23b") if on else Color("5a5070"))

## Quai de nuit : gratte-ciel, enseignes au néon, reflets, foule et sol mouillé.
func _draw_harbour() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 330), Color("150c38"), Color("7a2a78"))
	for i in 40:
		var p := Vector2((i * 211) % 970, (i * 97) % 170)
		draw_circle(p, 1.0 + (i % 3) * 0.5, Color(1, 1, 1, 0.35 + 0.35 * absf(sin(clock + i))))
	Deco.glow(self, Vector2(250, 120), 120, Color(1, 0.85, 0.95, 0.35))
	draw_circle(Vector2(250, 120), 44, Color("ffe9d8"))
	draw_circle(Vector2(236, 108), 9, Color("f0cfc4"))
	draw_circle(Vector2(264, 134), 6, Color("f0cfc4"))
	# deux rangées d'immeubles
	for row in 2:
		for i in 13:
			var w := 74.0
			var h: float = (150.0 if row == 0 else 88.0) + (i * (73 + row * 31)) % 100
			var x := i * 78.0 - 30.0 + row * 34.0
			var c := Color("4a2468") if row == 0 else Color("241446")
			Deco.grad(self, Rect2(x, 340 - h, w, h), c, c.lightened(0.1))
			if i % 4 == row:
				draw_line(Vector2(x + w / 2, 340 - h), Vector2(x + w / 2, 310 - h), c, 4.0)
				draw_circle(Vector2(x + w / 2, 310 - h), 3.0, Color(1, 0.2, 0.3, 0.5 + 0.5 * sin(clock * 3.0 + i)))
			for ky in int(h / 17.0):
				for kx in 5:
					var n := (i * 31 + ky * 17 + kx * 7 + row * 5) % 10
					if n < 5:
						draw_rect(Rect2(x + 8 + kx * 13, 340 - h + 9 + ky * 17, 7, 9), Color([Color("ffd88a"), Color("7ae0ff"), Color("ff9ad8")][n % 3], 0.35 + 0.45 * row))
	# mer et reflets
	Deco.grad(self, Rect2(-20, 338, 1000, 60), Color("5a2470"), Color("1c1242"))
	for i in 30:
		var x := (i * 83.0) - 10.0 - 960.0 * int(i * 83.0 / 960.0)
		draw_line(Vector2(x + sin(clock * 2 + i) * 7, 344 + (i * 13) % 44), Vector2(x + 34 + sin(clock * 2 + i) * 7, 344 + (i * 13) % 44), Color([Color("ff7ad8"), Color("6ae0ff"), Color("ffd88a")][i % 3], 0.4), 2.5)
	# hangars avec enseignes
	_shop(Rect2(-20, 214, 214, 190), Color("3a2258"), Color("ff4fa8"), "RAMEN")
	_shop(Rect2(770, 200, 214, 204), Color("1f2a5a"), Color("3fe0ff"), "HOTEL")
	# foule derrière la barrière
	for i in 27:
		var x := 176.0 + i * 23.0
		var up := absf(sin(clock * (8.0 if cheer > 0.0 else 2.0) + i * 1.7)) * (11.0 if cheer > 0.0 else 2.5)
		var c := Color.from_hsv(fmod(0.72 + (i * 5 % 9) * 0.035, 1.0), 0.45, 0.42 + (i % 3) * 0.06)
		var p := Vector2(x, 374.0 - up + (i % 2) * 7)
		draw_circle(p + Vector2(0, 24), 14, c)
		draw_circle(p, 9.5, Color("c98a70").darkened(0.25 + (i % 4) * 0.12))
		draw_arc(p, 8.5, PI, TAU, 8, c.darkened(0.55), 5.0)
		if cheer > 0.0 and i % 2 == 0:
			draw_line(p + Vector2(10, 18), p + Vector2(15, -14), c, 5.0)
	for y in [394.0, 408.0]:
		draw_line(Vector2(176, y), Vector2(790, y), Color("c9b8e8"), 4.0)
	for i in 9:
		draw_line(Vector2(182 + i * 75.0, 388), Vector2(182 + i * 75.0, 424), Color("9a8ac0"), 6.0)
	# quai mouillé
	Deco.grad(self, Rect2(-20, 420, 1000, 140), Color("4a3a78"), Color("1d1638"))
	for i in 15:
		var x := (i - 7) * 86.0
		draw_line(Vector2(480 + x, 420), Vector2(480 + x * 1.8, 552), Color("251c48"), 2.5)
	for y in [446.0, 486.0]:
		draw_line(Vector2(-20, y), Vector2(980, y), Color("251c48"), 2.5)
	for q in [[90.0, "ff4fa8"], [880.0, "3fe0ff"], [480.0, "ffd88a"]]:
		draw_colored_polygon(Deco.oval(Vector2(q[0], 490), Vector2(150, 26)), Color(Color(q[1]), 0.13 + 0.04 * sin(clock * 5.0 + q[0])))
		draw_colored_polygon(Deco.oval(Vector2(q[0], 486), Vector2(80, 13)), Color(Color(q[1]), 0.2))
	draw_line(Vector2(-20, 421), Vector2(980, 421), Color("ffd23b"), 5.0)
	for i in 25:
		draw_colored_polygon(PackedVector2Array([Vector2(i * 40.0, 418), Vector2(i * 40.0 + 18, 418), Vector2(i * 40.0 + 10, 424), Vector2(i * 40.0 - 8, 424)]), Deco.INK)

func _shop(r: Rect2, col: Color, neon: Color, word: String) -> void:
	Deco.grad(self, r, col.lightened(0.08), col.darkened(0.2))
	for i in int(r.size.x / 18.0):
		draw_line(Vector2(r.position.x + i * 18.0, r.position.y), Vector2(r.position.x + i * 18.0, r.end.y), Color(0, 0, 0, 0.16), 3.0)
	draw_rect(Rect2(r.position - Vector2(6, 8), Vector2(r.size.x + 12, 13)), col.darkened(0.5))
	var c := r.get_center()
	var on := 1.0 if fmod(clock + c.x, 5.0) > 0.18 else 0.4
	Deco.glow(self, Vector2(c.x, r.position.y + 42), 120, Color(neon, 0.35 * on))
	Deco.box(self, Rect2(c.x - 72, r.position.y + 18, 144, 46), Color("120a26"), 8, Color(neon, on), 4)
	UiTheme.text(self, Vector2(c.x, r.position.y + 51), word, 22, Color(neon.lightened(0.45), on), 0)
	# porte éclairée et caisses
	Deco.grad(self, Rect2(c.x - 30, r.end.y - 92, 60, 92), Color("ffd88a"), Color("ff9a5a"))
	draw_rect(Rect2(c.x - 3, r.end.y - 92, 6, 92), col.darkened(0.4))
	for i in 5:
		draw_colored_polygon(PackedVector2Array([Vector2(c.x - 42 + i * 17, r.end.y - 106), Vector2(c.x - 25 + i * 17, r.end.y - 106), Vector2(c.x - 27 + i * 17, r.end.y - 80), Vector2(c.x - 40 + i * 17, r.end.y - 80)]), neon if i % 2 == 0 else Color("fff4e0"))
