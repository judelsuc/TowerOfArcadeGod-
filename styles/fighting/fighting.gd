extends StyleBase
## Duel à la Karateka / Yie Ar Kung-Fu : un seul round, distance, poing court, pied long, garde en reculant.

const Fighter := preload("res://styles/fighting/fighter.gd")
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
	ai_kick = rng.randf_range(0.25, 0.6)
	ai_aggro = rng.randf_range(0.75, 0.95)

func _physics_process(delta: float) -> void:
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
	if finished:
		player.update(delta)
		enemy.update(delta)
		return
	round_time -= delta
	if Input.is_action_just_pressed("ui_accept"):
		player.strike("punch")
	elif Input.is_action_just_pressed("btn_c"):
		player.strike("kick")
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
		sparks.append({"pos": at, "t": 0.25, "col": Color("88ccff"), "r": 16.0})
		return
	to.hurt(mv.dmg, mv.stun, from.facing * mv.push)
	sparks.append({"pos": at, "t": 0.25, "col": Color("ffee66"), "r": 26.0})
	if from == player:
		GameManager.add_score(int(mv.dmg))

func _end_round() -> void:
	finished = true
	var win := player.hp > enemy.hp
	var loser := enemy if win else player
	var winner := player if win else enemy
	winner.set_pose(StickMan.WIN)
	if loser.hp <= 0.0:
		loser.start_ragdoll(FLOOR_Y, Vector2(winner.facing * 70, -240))
	if win:
		GameManager.add_score(200 + int(player.hp))
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0508"))
	var wall_col := Color(palette.get("wall", "ff2255"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, 960, 540), bg.lightened(0.08))
	# dojo : soleil, piliers et tatami
	draw_circle(Vector2(480, 250), 120, bg.lightened(0.2))
	for x in [70, 330, 610, 870]:
		draw_rect(Rect2(x - 12, 110, 24, FLOOR_Y - 110), bg.darkened(0.3))
	draw_rect(Rect2(0, 100, 960, 14), bg.darkened(0.4))
	draw_rect(Rect2(0, FLOOR_Y - 14, 960, 104), Color("6b5a34"))
	draw_line(Vector2(0, FLOOR_Y - 14), Vector2(960, FLOOR_Y - 14), wall_col, 3.0)
	for x in range(-60, 1020, 160):
		draw_line(Vector2(x + 40, FLOOR_Y - 14), Vector2(x, 540), Color("4d4024"), 2.0)
	enemy.paint(self, Color("ff5566"))
	player.paint(self, player_col)
	for s in sparks:
		for i in 8:
			var d := Vector2.from_angle(i * TAU / 8.0)
			draw_line(s.pos + d * s.r * 0.3, s.pos + d * s.r * (1.3 - s.t * 2.0), s.col, 4.0)
	_bar(Rect2(40, 34, 370, 22), player.hp / 100.0, player_col, true)
	_bar(Rect2(550, 34, 370, 22), enemy.hp / 100.0, Color("ff5566"), false)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_string(font, Vector2(40, 76), "TOI" if fr else "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, player_col)
	draw_string(font, Vector2(550, 76), "RIVAL", HORIZONTAL_ALIGNMENT_RIGHT, 370, 12, Color("ff5566"))
	draw_string(font, Vector2(410, 58), "%d" % ceili(maxf(0.0, round_time)), HORIZONTAL_ALIGNMENT_CENTER, 140, 26, Color.WHITE)

func _bar(r: Rect2, v: float, col: Color, from_right: bool) -> void:
	draw_rect(r.grow(3), Color.WHITE)
	draw_rect(r, Color("441111"))
	var w := r.size.x * clampf(v, 0.0, 1.0)
	draw_rect(Rect2(r.end.x - w if from_right else r.position.x, r.position.y, w, r.size.y), col)
