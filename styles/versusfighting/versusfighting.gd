extends StyleBase
## Versus fighting à la Street Fighter II : deux manches gagnantes, saut, garde, poing, pied et boule de feu.

const Fighter := preload("res://styles/fighting/fighter.gd")
const INFO := {
	"title": "Versus Fighting",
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

func _physics_process(delta: float) -> void:
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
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
	if Input.is_action_just_pressed("ui_accept"):
		player.strike("punch")
	elif Input.is_action_just_pressed("btn_c"):
		player.strike("kick")
	elif Input.is_action_just_pressed("btn_b"):
		_cast(player)
	_ai(delta)
	var a: String = player.step(delta, Input.get_axis("ui_left", "ui_right"), SPEED, Input.is_action_just_pressed("ui_up"), enemy.feet.x)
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
		balls.append({"pos": from.feet + Vector2(from.facing * 60, -105), "dir": from.facing, "from": from})
	elif m != "" and from.reaches(m, to):
		var mv: Dictionary = Fighter.MOVES[m]
		_land(from, to, mv.dmg, mv.stun, mv.push, from.facing, Vector2(to.feet.x - from.facing * 14.0, to.feet.y - (118.0 if m == "punch" else 88.0)))

func _land(from: Fighter, to: Fighter, dmg: float, stun: float, push: float, dir: int, at: Vector2) -> void:
	if to.guard and to.facing == -dir:
		to.vel.x = dir * push
		to.stun = 0.12
		sparks.append({"pos": at, "t": 0.25, "col": Color("88ccff"), "r": 16.0})
		return
	to.hurt(dmg, stun, dir * push)
	sparks.append({"pos": at, "t": 0.25, "col": Color("ffee66"), "r": 26.0})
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
				sparks.append({"pos": b.pos, "t": 0.25, "col": Color.WHITE, "r": 22.0})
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
	var bg := Color(palette.get("background", "101024"))
	var wall_col := Color(palette.get("wall", "00ffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var enemy_col := Color("ff5566")
	draw_rect(Rect2(0, 0, 960, 540), bg.lightened(0.12))
	# port au crépuscule : immeubles, puis quai
	for i in 12:
		var h := 90.0 + float((i * 73) % 130)
		draw_rect(Rect2(i * 80, FLOOR_Y - 14 - h, 74, h), bg.darkened(0.25))
		for k in int(h / 26.0):
			draw_rect(Rect2(i * 80 + 12 + (k % 3) * 18, FLOOR_Y - h + k * 24, 8, 10), Color(1, 0.85, 0.4, 0.35))
	draw_rect(Rect2(0, FLOOR_Y - 14, 960, 104), Color("3d3a55"))
	draw_line(Vector2(0, FLOOR_Y - 14), Vector2(960, FLOOR_Y - 14), wall_col, 3.0)
	for x in range(-60, 1020, 120):
		draw_line(Vector2(480 + (x - 480) * 0.8, FLOOR_Y - 14), Vector2(480 + (x - 480) * 1.3, 540), Color("2a2840"), 2.0)
	enemy.paint(self, enemy_col)
	player.paint(self, player_col)
	for b in balls:
		var c: Color = Color("55ccff") if b.from == player else Color("ff9933")
		draw_circle(b.pos, 20, Color(c, 0.4))
		draw_circle(b.pos, 13, c)
		draw_circle(b.pos, 6, Color.WHITE)
		draw_line(b.pos - Vector2(b.dir * 18, 0), b.pos - Vector2(b.dir * 46, 0), Color(c, 0.5), 8.0)
	for s in sparks:
		for i in 8:
			var d := Vector2.from_angle(i * TAU / 8.0)
			draw_line(s.pos + d * s.r * 0.3, s.pos + d * s.r * (1.3 - s.t * 2.0), s.col, 4.0)
	_bar(Rect2(40, 34, 370, 22), player.hp / 100.0, player_col, true)
	_bar(Rect2(550, 34, 370, 22), enemy.hp / 100.0, enemy_col, false)
	var font := UiTheme.font()
	draw_string(font, Vector2(40, 78), "TOI" if SaveSystem.lang == "fr" else "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, player_col)
	draw_string(font, Vector2(550, 78), "RIVAL", HORIZONTAL_ALIGNMENT_RIGHT, 370, 12, enemy_col)
	draw_string(font, Vector2(410, 58), "%d" % ceili(maxf(0.0, time_left)), HORIZONTAL_ALIGNMENT_CENTER, 140, 26, Color.WHITE)
	for i in 2:
		_pip(Vector2(400 - i * 26, 73), wins[0] > i, player_col)
		_pip(Vector2(560 + i * 26, 73), wins[1] > i, enemy_col)
	if banner != "":
		draw_string_outline(font, Vector2(0, 220), banner, HORIZONTAL_ALIGNMENT_CENTER, 960, 48, 12, Color.BLACK)
		draw_string(font, Vector2(0, 220), banner, HORIZONTAL_ALIGNMENT_CENTER, 960, 48, Color("ffdd44"))

func _pip(p: Vector2, on: bool, col: Color) -> void:
	draw_circle(p, 9, Color.WHITE)
	draw_circle(p, 7, col if on else Color("222233"))

func _bar(r: Rect2, v: float, col: Color, from_right: bool) -> void:
	draw_rect(r.grow(3), Color.WHITE)
	draw_rect(r, Color("441111"))
	var w := r.size.x * clampf(v, 0.0, 1.0)
	draw_rect(Rect2(r.end.x - w if from_right else r.position.x, r.position.y, w, r.size.y), col)
