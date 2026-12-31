extends StyleBase
## Kick Off : cinq contre cinq vu de haut. On dirige le joueur le plus proche du ballon, qui roule devant lui.

const Figure := preload("res://styles/fighting/fighter.gd")
const INFO := {
	"title": "Kick Off",
	"fr": "Flèches : courir et viser  Espace : tirer  Maj : passe",
	"en": "Arrows: run and aim  Space: shoot  Shift: pass",
	"goal_fr": "Marque dans le but de droite. Vise un coin avec haut ou bas en tirant !",
	"goal_en": "Score in the right goal. Aim for a corner with up or down when you shoot!",
}
const PW := 960.0
const PH := 540.0
const FIELD := Rect2(50, 70, 860, 440)
const MID_Y := 290.0
const GOAL_H := 75.0          # demi-hauteur du but
const BALL_R := 7.0
const RUN := 185.0
const DRIBBLE := 160.0
const AI_RUN := 148.0
const AI_DRIBBLE := 125.0
const SHOT := 560.0
const PASS := 400.0
# places de base de l'équipe qui attaque à droite : gardien puis joueurs de champ
const POSTS := [Vector2(75, 290), Vector2(260, 190), Vector2(260, 390), Vector2(420, 230), Vector2(420, 350)]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var men: Array = []          # {pos, team, i, fig, face, cd}
var ball := Vector2.ZERO
var ball_v := Vector2.ZERO
var owner_i := -1
var sel := 3
var goals := [0, 0]
var target := 2
var time_left := 90.0
var pause_t := 0.0
var banner := ""
var last_goal := 0
var ai_think := 0.0
var ai_aim := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6868
	palette = data.params.get("palette", {})
	target = data.params.get("ko_target", 2)
	time_left = data.params.get("ko_time", 90.0)
	for team in 2:
		for i in POSTS.size():
			var f := Figure.new()
			f.size = 0.62
			f.min_x = 0.0
			f.max_x = PW
			men.append({"team": team, "i": i, "fig": f, "face": Vector2.RIGHT if team == 0 else Vector2.LEFT, "cd": 0.0, "pos": Vector2.ZERO})
	_kickoff(0)

func _post(team: int, i: int) -> Vector2:
	var p: Vector2 = POSTS[i]
	return p if team == 0 else Vector2(PW - p.x, p.y)

func _kickoff(team: int) -> void:
	for m in men:
		m.pos = _post(m.team, m.i)
		m.cd = 0.0
		m.fig.reset(m.pos, 1 if m.team == 0 else -1)
	ball = Vector2(PW / 2, MID_Y)
	ball_v = Vector2.ZERO
	owner_i = -1
	var first: Dictionary = men[team * 5 + 3]
	first.pos = ball + Vector2(-26 if team == 0 else 26, 0)
	first.fig.reset(first.pos, first.fig.facing)
	sel = 3
	pause_t = 0.7

func _physics_process(delta: float) -> void:
	queue_redraw()
	if finished:
		return
	if pause_t > 0.0:
		pause_t -= delta
		if pause_t <= 0.0 and banner != "":
			banner = ""
			_kickoff(1 - last_goal)
		return
	time_left -= delta
	if time_left <= 0.0:
		_end(goals[0] > goals[1])
		return
	_select()
	_player(delta)
	for k in men.size():
		if k != sel:
			_ai(k, delta)
	for m in men:
		m.cd = maxf(0.0, m.cd - delta)
	_ball(delta)

## Le joueur dirigé est celui qui a le ballon, sinon le plus proche ; il ne change pas pour quelques pixels.
func _select() -> void:
	if owner_i >= 0 and men[owner_i].team == 0:
		if owner_i != 0:
			sel = owner_i
		return
	var near := _nearest(0, ball + ball_v * 0.25, true)
	if men[near].pos.distance_to(ball) + 25.0 < men[sel].pos.distance_to(ball):
		sel = near

func _nearest(team: int, p: Vector2, field_only: bool) -> int:
	var best := -1
	for k in men.size():
		if men[k].team == team and not (field_only and men[k].i == 0):
			if best < 0 or men[k].pos.distance_squared_to(p) < men[best].pos.distance_squared_to(p):
				best = k
	return best

func _run(m: Dictionary, dir: Vector2, speed: float, delta: float) -> void:
	var f: Figure = m.fig
	if dir != Vector2.ZERO:
		m.pos += dir * speed * delta
		m.face = dir
		if absf(dir.x) > 0.2:
			f.facing = 1 if dir.x > 0 else -1
		if f.current_anim != "walk" and f.current_anim != "kick":
			f.current_anim = ""
			f.play("walk", false)
	elif f.current_anim == "walk":
		f.set_pose(StickMan.IDLE)
	if f.current_anim == "kick" and f.anim_time > 0.4:
		f.set_pose(StickMan.IDLE)
	m.pos.x = clampf(m.pos.x, FIELD.position.x + 4, FIELD.end.x - 4)
	m.pos.y = clampf(m.pos.y, FIELD.position.y + 4, FIELD.end.y - 4)
	f.feet = m.pos
	f.ground = m.pos.y
	f.pos = m.pos - Vector2(0, 44)
	f.update(delta)

func _player(delta: float) -> void:
	var m: Dictionary = men[sel]
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")).normalized()
	_run(m, dir, DRIBBLE if owner_i == sel else RUN, delta)
	if owner_i != sel:
		return
	if Input.is_action_just_pressed("ui_accept"):
		_kick(sel, _aim(m, dir) * SHOT)
	elif Input.is_action_just_pressed("btn_c"):
		var to := _mate(m)
		if to >= 0:
			var lead: Vector2 = men[to].pos + Vector2(30, 0)
			_kick(sel, (lead - ball).normalized() * PASS)
			sel = to

## Près du but, haut et bas choisissent le coin ; ailleurs on tire dans la direction de la course.
func _aim(m: Dictionary, dir: Vector2) -> Vector2:
	var face: Vector2 = dir if dir != Vector2.ZERO else m.face
	if m.pos.x > 480.0 and face.x > -0.1:
		var y := MID_Y + signf(face.y) * GOAL_H * 0.72 if absf(face.y) > 0.2 else clampf(m.pos.y, MID_Y - GOAL_H * 0.5, MID_Y + GOAL_H * 0.5)
		return (Vector2(FIELD.end.x + 10, y) - ball).normalized()
	return face.normalized()

## Partenaire démarqué, de préférence vers l'avant et dans la direction regardée.
func _mate(m: Dictionary) -> int:
	var best := -1
	var top := -INF
	for k in men.size():
		var o: Dictionary = men[k]
		if o.team != 0 or o.i == 0 or is_same(o, m):
			continue
		var d: Vector2 = o.pos - m.pos
		var foe: float = men[_nearest(1, o.pos, false)].pos.distance_to(o.pos)
		var s := d.normalized().dot(m.face) * 120.0 + d.x * 0.3 + minf(foe, 120.0)
		if s > top:
			top = s
			best = k
	return best

func _kick(k: int, v: Vector2) -> void:
	owner_i = -1
	ball_v = v
	men[k].cd = 0.35
	men[k].fig.current_anim = ""
	men[k].fig.play("kick", false)

func _ai(k: int, delta: float) -> void:
	var m: Dictionary = men[k]
	var atk := 1.0 if m.team == 0 else -1.0
	var goal_x := FIELD.end.x if m.team == 0 else FIELD.position.x
	if owner_i == k:
		_ai_carrier(k, m, atk, goal_x, delta)
		return
	var to: Vector2
	var speed := AI_RUN
	if m.i == 0:
		# le gardien suit le ballon sur sa ligne et sort si le ballon traîne
		to = Vector2(_post(m.team, 0).x, clampf(ball.y, MID_Y - GOAL_H + 8, MID_Y + GOAL_H - 8))
		speed = 110.0
		if owner_i < 0 and ball_v.x * atk < -200.0:
			# plongeon vers l'endroit où le tir va passer
			var t: float = (to.x - ball.x) / ball_v.x
			to.y = clampf(ball.y + ball_v.y * t, MID_Y - GOAL_H + 8, MID_Y + GOAL_H - 8)
			speed = 140.0
		if owner_i < 0 and ball_v.length() < 120.0 and ball.distance_to(to) < 90.0:
			to = ball
	elif m.team == 1 and (k == _nearest(1, ball, true) or (owner_i >= 0 and men[owner_i].team == 0 and m.pos.distance_to(ball) < 130.0)):
		to = ball + ball_v * 0.2
	else:
		# le bloc glisse avec le ballon ; les attaquants se proposent devant
		var base := _post(m.team, m.i)
		to = base + Vector2((ball.x - PW / 2) * 0.55 + atk * (60.0 if owner_i >= 0 and men[owner_i].team == m.team else 0.0), (ball.y - MID_Y) * 0.35)
	var d: Vector2 = to - m.pos
	_run(m, d.normalized() if d.length() > 6.0 else Vector2.ZERO, minf(speed, d.length() / delta), delta)

func _ai_carrier(k: int, m: Dictionary, atk: float, goal_x: float, delta: float) -> void:
	if m.i == 0:
		# relance du gardien vers un partenaire
		_run(m, Vector2.ZERO, 0.0, delta)
		ai_think -= delta
		if ai_think <= 0.0:
			var to: Vector2 = men[m.team * 5 + rng.randi_range(1, 4)].pos
			_kick(k, (to - ball).normalized() * PASS * 1.1)
		return
	ai_think -= delta
	if ai_think <= 0.0:
		ai_think = rng.randf_range(0.4, 0.8)
		ai_aim = rng.randf_range(-0.6, 0.6)
	var goal := Vector2(goal_x, MID_Y)
	var dir: Vector2 = ((goal - m.pos).normalized() + Vector2(0, ai_aim)).normalized()
	_run(m, dir, AI_DRIBBLE, delta)
	if m.pos.distance_to(goal) < 230.0 and ai_think < 0.1:
		_kick(k, (goal + Vector2(0, rng.randf_range(-1.35, 1.35) * GOAL_H) - ball).normalized() * SHOT * 0.8)

func _ball(delta: float) -> void:
	if owner_i >= 0:
		var o: Dictionary = men[owner_i]
		var spot: Vector2 = o.pos + o.face * 17.0
		ball = ball.lerp(spot, 1.0 - exp(-22.0 * delta))
		ball_v = Vector2.ZERO
	else:
		ball += ball_v * delta
		ball_v *= exp(-0.75 * delta)
	for k in men.size():
		var m: Dictionary = men[k]
		if m.cd > 0.0 or k == owner_i:
			continue
		var reach := 22.0 if m.i == 0 else 17.0
		var feet: Vector2 = m.pos
		if feet.distance_to(ball) > reach:
			continue
		if owner_i >= 0:
			if men[owner_i].team == m.team or men[owner_i].i == 0:
				continue
			# tacle : l'IA rate presque une fois sur deux
			if m.team == 1 and m.i != 0 and rng.randf() < 0.45:
				m.cd = 0.5
				continue
			men[owner_i].cd = 0.7
		owner_i = k
		m.cd = 0.0
		ai_think = rng.randf_range(0.5, 0.9)
		ai_aim = 0.0
	if owner_i < 0:
		_edges()
	else:
		ball.x = clampf(ball.x, FIELD.position.x + BALL_R, FIELD.end.x - BALL_R)
		ball.y = clampf(ball.y, FIELD.position.y + BALL_R, FIELD.end.y - BALL_R)

func _edges() -> void:
	var in_goal := absf(ball.y - MID_Y) < GOAL_H - BALL_R
	if in_goal and ball.x > FIELD.end.x + 8:
		_goal(0)
		return
	if in_goal and ball.x < FIELD.position.x - 8:
		_goal(1)
		return
	if not in_goal and (ball.x < FIELD.position.x + BALL_R or ball.x > FIELD.end.x - BALL_R):
		ball.x = clampf(ball.x, FIELD.position.x + BALL_R, FIELD.end.x - BALL_R)
		ball_v.x *= -0.6
	if ball.y < FIELD.position.y + BALL_R or ball.y > FIELD.end.y - BALL_R:
		ball.y = clampf(ball.y, FIELD.position.y + BALL_R, FIELD.end.y - BALL_R)
		ball_v.y *= -0.6

func _goal(team: int) -> void:
	goals[team] += 1
	last_goal = team
	var fr := SaveSystem.lang == "fr"
	if team == 0:
		GameManager.add_score(80)
		banner = "BUUUT !" if fr else "GOOOAL!"
	else:
		banner = "BUT ADVERSE" if fr else "THEY SCORE"
	pause_t = 1.4
	if goals[team] >= target:
		banner = ""
		_end(team == 0)

func _end(win: bool) -> void:
	finished = true
	if win:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var line := Color(1, 1, 1, 0.75)
	draw_rect(Rect2(0, 0, PW, PH), Color("1c4a1c"))
	for i in 10:
		draw_rect(Rect2(FIELD.position.x + i * 86, FIELD.position.y, 86, FIELD.size.y), Color("2f7d32") if i % 2 == 0 else Color("358a38"))
	draw_rect(FIELD, line, false, 3.0)
	draw_line(Vector2(PW / 2, FIELD.position.y), Vector2(PW / 2, FIELD.end.y), line, 3.0)
	draw_circle(Vector2(PW / 2, MID_Y), 60, line, false, 3.0)
	draw_rect(Rect2(FIELD.position.x, MID_Y - 130, 110, 260), line, false, 3.0)
	draw_rect(Rect2(FIELD.end.x - 110, MID_Y - 130, 110, 260), line, false, 3.0)
	var mine := Color(palette.get("player", "ffee00"))
	var foe := Color("ff4455")
	_draw_goal(Rect2(FIELD.position.x - 34, MID_Y - GOAL_H, 34, GOAL_H * 2), mine)
	_draw_goal(Rect2(FIELD.end.x, MID_Y - GOAL_H, 34, GOAL_H * 2), foe)
	var me: Dictionary = men[sel]
	draw_circle(me.pos, 20, Color(1, 1, 1, 0.35))
	draw_circle(me.pos, 20, Color.WHITE, false, 3.0)
	var order := range(men.size())
	order.sort_custom(func(a, b): return men[a].pos.y < men[b].pos.y)
	var ball_done := false
	for k in order:
		if not ball_done and men[k].pos.y > ball.y:
			_draw_ball()
			ball_done = true
		var m: Dictionary = men[k]
		var col := mine if m.team == 0 else foe
		m.fig.paint(self, col.darkened(0.35) if m.i == 0 else col)
	if not ball_done:
		_draw_ball()
	draw_colored_polygon(PackedVector2Array([me.pos + Vector2(-9, -80), me.pos + Vector2(9, -80), me.pos + Vector2(0, -68)]), Color.WHITE)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 52), Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(40, 40), ("TOI %d" if fr else "YOU %d") % goals[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, mine)
	draw_string(font, Vector2(640, 40), ("EUX %d" if fr else "THEM %d") % goals[1], HORIZONTAL_ALIGNMENT_RIGHT, 280, 24, foe)
	draw_string(font, Vector2(280, 24), "%d s" % ceili(maxf(0.0, time_left)), HORIZONTAL_ALIGNMENT_CENTER, 400, 14, Color.WHITE)
	draw_string(font, Vector2(280, 44), ("premier à %d buts" if fr else "first to %d goals") % target, HORIZONTAL_ALIGNMENT_CENTER, 400, 12, Color.WHITE)
	if banner != "":
		draw_string_outline(font, Vector2(0, 200), banner, HORIZONTAL_ALIGNMENT_CENTER, PW, 48, 14, Color.BLACK)
		draw_string(font, Vector2(0, 200), banner, HORIZONTAL_ALIGNMENT_CENTER, PW, 48, mine if last_goal == 0 else foe)

func _draw_goal(r: Rect2, col: Color) -> void:
	draw_rect(r, Color(1, 1, 1, 0.15))
	for y in range(0, int(r.size.y), 15):
		draw_line(r.position + Vector2(0, y), r.position + Vector2(r.size.x, y), Color(1, 1, 1, 0.3), 1.0)
	draw_rect(r, col, false, 5.0)

func _draw_ball() -> void:
	draw_circle(ball + Vector2(2, 3), BALL_R, Color(0, 0, 0, 0.4))
	draw_circle(ball - Vector2(0, 3), BALL_R + 1, Color.BLACK)
	draw_circle(ball - Vector2(0, 3), BALL_R, Color.WHITE)
	draw_circle(ball - Vector2(0, 3), 2.5, Color.BLACK)
