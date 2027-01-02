extends StyleBase
## Kick Off : cinq contre cinq vu de haut. On dirige le joueur le plus proche du ballon, qui roule devant lui.

const Figure := preload("res://styles/fighting/fighter.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/kickoff/%s.png"
const INFO := {
	"title": "Petit Pont",
	"title_en": "Nutmeg",
	"fr": "Flèches : courir et viser  Espace : tirer ou tacler  Maj : passe",
	"en": "Arrows: run and aim  Space: shoot or tackle  Shift: pass",
	"goal_fr": "Marque dans le but de droite. Sans le ballon, tacle pour le reprendre !",
	"goal_en": "Score in the right goal. Without the ball, tackle to win it back!",
}
const RULES := {
	"edges": [["line", "touches et corners", "throw-ins and corners"], ["wall", "les bords renvoient le ballon", "the ball bounces off the sides"], ["loop", "sortie en haut, retour en bas", "the ball wraps top to bottom"]],
	"keeper": [["yes", "", ""], ["no", "sans gardien, petits buts", "no keepers, small goals"]],
	"ball": [["sticky", "", ""], ["loose", "ballon libre, pas collé au pied", "loose ball, not glued to your feet"], ["soap", "ballon savonnette", "slippery ball"]],
	"foes": [["even", "", ""], ["press", "ils pressent à deux", "they press in pairs"], ["bus", "défense en bloc", "they park the bus"]],
	"team": [["five", "", ""], ["three", "trois contre trois", "three a side"]],
}
const PW := 960.0
const PH := 540.0
const FIELD := Rect2(50, 70, 860, 440)
const MID_Y := 290.0
const BALL_R := 7.0
const RUN := 185.0
const DRIBBLE := 160.0
const AI_RUN := 148.0
const AI_DRIBBLE := 125.0
const SHOT := 560.0
const PASS := 400.0
const OFF := Vector2(-5000, -5000)  # joueur absent de cette variation
const BOX := 270.0            # gardien en possession : les adversaires reculent à cette distance de sa ligne
const SLIDE := 400.0          # tacle glissé : vitesse, durée, portée, temps pour se relever
const SLIDE_T := 0.34
const SLIDE_REACH := 32.0
const GET_UP := 0.4
const HOLD := 2.4             # et il relance au plus tard après ce temps
# places de base de l'équipe qui attaque à droite : gardien puis joueurs de champ
const POSTS := [Vector2(75, 290), Vector2(260, 190), Vector2(260, 390), Vector2(420, 230), Vector2(420, 350)]

var goal_h := 75.0           # demi-hauteur du but
var rules: Dictionary = {}
var last_team := 0           # dernier à avoir touché le ballon, pour les touches
var out_t := 0.0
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
var slide_t := 0.0           # tacle du joueur dirigé en cours
var up_t := 0.0              # puis il se relève
var hold_t := 0.0            # depuis quand un gardien tient le ballon
var fx := Fx.new()
var clock := 0.0
var cheer := 0.0
var spin := 0.0
var trail: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6868
	palette = data.params.get("palette", {})
	target = data.params.get("ko_target", 2)
	time_left = data.params.get("ko_time", 90.0)
	rules = data.params.rules
	if rules.keeper == "no":
		goal_h = 46.0
	for team in 2:
		for i in POSTS.size():
			var f := Figure.new()
			f.size = 0.62
			f.min_x = 0.0
			f.max_x = PW
			men.append({"team": team, "i": i, "fig": f, "face": Vector2.RIGHT if team == 0 else Vector2.LEFT, "cd": 0.0, "down": 0.0, "roll": Vector2.ZERO, "pos": Vector2.ZERO,
				"on": not (i == 0 and rules.keeper == "no") and not (i == 2 and rules.team == "three")})
	_kickoff(0)

func _post(team: int, i: int) -> Vector2:
	var p: Vector2 = POSTS[i]
	return p if team == 0 else Vector2(PW - p.x, p.y)

func _kickoff(team: int) -> void:
	for m in men:
		m.pos = _post(m.team, m.i) if m.on else OFF
		m.cd = 0.0
		m.down = 0.0
		m.fig.reset(m.pos, 1 if m.team == 0 else -1)
	ball = Vector2(PW / 2, MID_Y)
	ball_v = Vector2.ZERO
	owner_i = -1
	slide_t = 0.0
	up_t = 0.0
	var first: Dictionary = men[team * 5 + 3]
	first.pos = ball + Vector2(-26 if team == 0 else 26, 0)
	first.fig.reset(first.pos, first.fig.facing)
	sel = 3
	pause_t = 0.7

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	cheer = maxf(0.0, cheer - delta)
	fx.update(delta)
	spin += (ball_v.length() if owner_i < 0 else 130.0) * delta * 0.06
	trail.append(ball)
	if trail.size() > 9:
		trail.pop_front()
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
	if out_t > 0.0:
		out_t -= delta
	_select()
	_player(delta)
	for k in men.size():
		if k != sel and men[k].on:
			_ai(k, delta)
	for m in men:
		m.cd = maxf(0.0, m.cd - delta)
		m.down = maxf(0.0, m.down - delta)
	_ball(delta)

## Le joueur dirigé est celui qui a le ballon, sinon le plus proche ; il ne change pas pour quelques pixels.
func _select() -> void:
	if owner_i >= 0 and men[owner_i].team == 0:
		if owner_i != 0:
			sel = owner_i
		return
	if slide_t > 0.0 or up_t > 0.0:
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
	if owner_i == sel:
		slide_t = 0.0
		up_t = 0.0
	if slide_t > 0.0:
		slide_t -= delta
		_run(m, m.face, SLIDE * (0.45 + 0.55 * clampf(slide_t / SLIDE_T, 0.0, 1.0)), delta)
		fx.puff(m.pos - m.face * 14.0, Color(0.55, 0.85, 0.45, 0.35), 1)
		if slide_t <= 0.0:
			up_t = GET_UP
		return
	if up_t > 0.0:
		up_t -= delta
		_run(m, Vector2.ZERO, 0.0, delta)
		return
	_run(m, dir, DRIBBLE if owner_i == sel else RUN, delta)
	if owner_i != sel:
		if Input.is_action_just_pressed("ui_accept"):
			_slide(m, dir)
		return
	if Input.is_action_just_pressed("ui_accept"):
		_kick(sel, _aim(m, dir) * SHOT)
	elif Input.is_action_just_pressed("btn_c"):
		var to := _mate(m)
		if to >= 0:
			var lead: Vector2 = men[to].pos + Vector2(30, 0)
			_kick(sel, (lead - ball).normalized() * PASS)
			sel = to

## Tacle : on plonge dans la direction de la course, ou vers le ballon s'il est tout près ou à l'arrêt.
func _slide(m: Dictionary, dir: Vector2) -> void:
	var to: Vector2 = ball - m.pos
	if dir == Vector2.ZERO or (to.length() < 110.0 and dir.dot(to.normalized()) > 0.3):
		dir = to.normalized()
	m.face = dir if dir != Vector2.ZERO else m.face
	slide_t = SLIDE_T
	Snd.play(self, "swish", 1.2)

## Près du but, haut et bas choisissent le coin ; ailleurs on tire dans la direction de la course.
func _aim(m: Dictionary, dir: Vector2) -> Vector2:
	var face: Vector2 = dir if dir != Vector2.ZERO else m.face
	if m.pos.x > 480.0 and face.x > -0.1:
		var y := MID_Y + signf(face.y) * goal_h * 0.72 if absf(face.y) > 0.2 else clampf(m.pos.y, MID_Y - goal_h * 0.5, MID_Y + goal_h * 0.5)
		return (Vector2(FIELD.end.x + 10, y) - ball).normalized()
	return face.normalized()

## Deuxième adversaire le plus proche du ballon.
func _second(p: Vector2) -> int:
	var first := _nearest(1, p, true)
	var best := -1
	for k in range(6, 10):
		if k != first and men[k].on and (best < 0 or men[k].pos.distance_squared_to(p) < men[best].pos.distance_squared_to(p)):
			best = k
	return best

## Partenaire démarqué, de préférence vers l'avant et dans la direction regardée.
func _mate(m: Dictionary) -> int:
	var best := -1
	var top := -INF
	for k in men.size():
		var o: Dictionary = men[k]
		if o.team != 0 or o.i == 0 or not o.on or is_same(o, m):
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
	fx.puff(ball, Color(0.85, 1, 0.8, 0.5), 4)
	Snd.play(self, "hit", 1.5 if v.length() > PASS + 80.0 else 2.0)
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
		to = Vector2(_post(m.team, 0).x, clampf(ball.y, MID_Y - goal_h + 8, MID_Y + goal_h - 8))
		speed = 110.0
		if owner_i < 0 and ball_v.x * atk < -200.0:
			# plongeon vers l'endroit où le tir va passer
			var t: float = (to.x - ball.x) / ball_v.x
			to.y = clampf(ball.y + ball_v.y * t, MID_Y - goal_h + 8, MID_Y + goal_h - 8)
			speed = 140.0
		if owner_i < 0 and ball_v.length() < 120.0 and ball.distance_to(to) < 90.0:
			to = ball
	elif owner_i >= 0 and men[owner_i].i == 0:
		to = _restart_spot(m, men[owner_i].team)
	elif m.team == 1 and (k == _nearest(1, ball, true) or (rules.foes == "press" and k == _second(ball)) or (owner_i >= 0 and men[owner_i].team == 0 and rules.foes != "bus" and m.pos.distance_to(ball) < 130.0)):
		to = ball + ball_v * 0.2
	else:
		# le bloc glisse avec le ballon ; les attaquants se proposent devant
		var base := _post(m.team, m.i)
		if rules.foes == "bus" and m.team == 1:
			base.x = 690.0 if m.i < 3 else 600.0
			base.y = MID_Y + (base.y - MID_Y) * 0.7
		to = base + Vector2((ball.x - PW / 2) * 0.55 + atk * (60.0 if owner_i >= 0 and men[owner_i].team == m.team else 0.0), (ball.y - MID_Y) * 0.35)
	var d: Vector2 = to - m.pos
	if m.down > 0.0:
		var face: Vector2 = m.face
		_run(m, m.roll.normalized(), m.roll.length() * m.down, delta)
		m.face = face.rotated(7.0 * m.down * delta)
		return
	_run(m, d.normalized() if d.length() > 6.0 else Vector2.ZERO, minf(speed, d.length() / delta), delta)

## Un gardien tient le ballon : les siens s'écartent pour recevoir, les autres sortent de la surface.
func _restart_spot(m: Dictionary, holder: int) -> Vector2:
	var p := _post(m.team, m.i)
	if m.team == holder:
		return Vector2(p.x, MID_Y + (p.y - MID_Y) * 1.6)
	p.x += (ball.x - PW / 2) * 0.4
	p.x = maxf(p.x, FIELD.position.x + BOX) if holder == 0 else minf(p.x, FIELD.end.x - BOX)
	return p

## Distance de l'adversaire le plus proche de la trajectoire d'une relance vers p.
func _lane(team: int, p: Vector2) -> float:
	var best := INF
	for o in men:
		if o.team != team:
			best = minf(best, o.pos.distance_to(Geometry2D.get_closest_point_to_segment(o.pos, ball, p)))
	return best

func _ai_carrier(k: int, m: Dictionary, atk: float, goal_x: float, delta: float) -> void:
	if m.i == 0:
		# relance du gardien vers le partenaire le mieux démarqué, une fois la voie libre
		_run(m, Vector2.ZERO, 0.0, delta)
		m.face = Vector2(atk, 0)
		hold_t += delta
		ai_think -= delta
		if ai_think <= 0.0:
			var best := Vector2.ZERO
			var free := -1.0
			for i in range(1, 5):
				var p: Vector2 = men[m.team * 5 + i].pos
				if not men[m.team * 5 + i].on:
					continue
				var lane := _lane(m.team, p)
				if lane > free and p.distance_to(ball) > 70.0:
					free = lane
					best = p
			if free > 55.0 or (hold_t > HOLD and free >= 0.0):
				_kick(k, (best - ball).normalized() * PASS * 1.1)
		return
	ai_think -= delta
	if ai_think <= 0.0:
		ai_think = rng.randf_range(0.4, 0.8)
		ai_aim = rng.randf_range(-0.6, 0.6)
	var goal := Vector2(goal_x, MID_Y)
	var dir: Vector2 = ((goal - m.pos).normalized() + Vector2(0, ai_aim)).normalized()
	_run(m, dir, AI_DRIBBLE, delta)
	if m.pos.distance_to(goal) < 230.0 and ai_think < 0.1:
		_kick(k, (goal + Vector2(0, rng.randf_range(-1.35, 1.35) * goal_h) - ball).normalized() * SHOT * 0.8)

func _ball(delta: float) -> void:
	if owner_i >= 0:
		var o: Dictionary = men[owner_i]
		last_team = o.team
		var loose: bool = rules.ball == "loose" and o.i != 0
		# ballon libre : poussé loin devant, il file tout droit si on tourne trop sec
		if loose and ball.distance_to(o.pos) > 12.0 and o.face.dot((ball - o.pos).normalized()) < -0.2:
			ball_v = (ball - o.pos).normalized() * 190.0
			o.cd = 0.15
			owner_i = -1
			return
		var spot: Vector2 = o.pos + o.face * ((23.0 + 7.0 * sin(clock * 9.0)) if loose else 17.0)
		ball = ball.lerp(spot, 1.0 - exp(-(9.0 if loose else 22.0) * delta))
		ball_v = Vector2.ZERO
	else:
		ball += ball_v * delta
		ball_v *= exp(-(0.3 if rules.ball == "soap" else 0.75) * delta)
	for k in men.size():
		var m: Dictionary = men[k]
		if m.cd > 0.0 or k == owner_i:
			continue
		var sliding := k == sel and slide_t > 0.0
		var reach := 22.0 if m.i == 0 else (SLIDE_REACH if sliding else 17.0)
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
			if sliding:
				men[owner_i].cd = 1.1
				men[owner_i].down = 0.8
				# il roule sur le côté
				var side: Vector2 = m.face.orthogonal()
				men[owner_i].roll = side * (70.0 if side.dot(men[owner_i].pos - m.pos) >= 0.0 else -70.0)
				fx.shake(4.0)
			fx.puff(ball, Color(0.75, 0.6, 0.4, 0.6), 6)
			Snd.play(self, "swish", 0.7)
		if owner_i < 0 and rules.ball == "soap" and m.i != 0 and ball_v.length() > 260.0 and not sliding:
			# trop rapide pour être contrôlé : il rebondit sur le joueur
			ball_v = (ball - m.pos).normalized() * ball_v.length() * 0.5
			m.cd = 0.25
			last_team = m.team
			continue
		owner_i = k
		hold_t = 0.0
		m.cd = 0.0
		ai_think = rng.randf_range(0.5, 0.9)
		ai_aim = 0.0
	if owner_i < 0:
		_edges()
	else:
		ball.x = clampf(ball.x, FIELD.position.x + BALL_R, FIELD.end.x - BALL_R)
		ball.y = clampf(ball.y, FIELD.position.y + BALL_R, FIELD.end.y - BALL_R)

func _edges() -> void:
	var in_goal := absf(ball.y - MID_Y) < goal_h - BALL_R
	if in_goal and ball.x > FIELD.end.x + 8:
		_goal(0)
		return
	if in_goal and ball.x < FIELD.position.x - 8:
		_goal(1)
		return
	if rules.edges == "line" and (ball.y < FIELD.position.y - BALL_R or ball.y > FIELD.end.y + BALL_R or (not in_goal and (ball.x < FIELD.position.x - BALL_R or ball.x > FIELD.end.x + BALL_R))):
		_out()
		return
	if rules.edges == "line":
		return
	if not in_goal and (ball.x < FIELD.position.x + BALL_R or ball.x > FIELD.end.x - BALL_R):
		ball.x = clampf(ball.x, FIELD.position.x + BALL_R, FIELD.end.x - BALL_R)
		ball_v.x *= -0.6
	if rules.edges == "loop":
		if ball.y < FIELD.position.y or ball.y > FIELD.end.y:
			ball.y = FIELD.end.y - 2.0 if ball.y < FIELD.position.y else FIELD.position.y + 2.0
			trail.clear()
			Snd.play(self, "swish", 1.8)
		return
	if ball.y < FIELD.position.y + BALL_R or ball.y > FIELD.end.y - BALL_R:
		ball.y = clampf(ball.y, FIELD.position.y + BALL_R, FIELD.end.y - BALL_R)
		ball_v.y *= -0.6

## Touche, corner ou sortie de but : l'autre équipe remet en jeu là où le ballon est sorti.
func _out() -> void:
	var team := 1 - last_team
	var at := Vector2(clampf(ball.x, FIELD.position.x + 12, FIELD.end.x - 12), clampf(ball.y, FIELD.position.y + 12, FIELD.end.y - 12))
	var side_out := ball.y < FIELD.position.y or ball.y > FIELD.end.y
	var own_end := (ball.x < PW / 2) == (team == 0)
	var who := _nearest(team, at, true)
	if not side_out and own_end and men[team * 5].on:
		who = team * 5
		at = _post(team, 0)
	elif not side_out and not own_end:
		at.y = FIELD.position.y + 12 if ball.y < MID_Y else FIELD.end.y - 12
	men[who].pos = at
	men[who].face = (Vector2(PW / 2, MID_Y) - at).normalized()
	men[who].fig.reset(at, 1 if men[who].face.x > 0 else -1)
	# les adversaires laissent de la place
	for m in men:
		if m.on and m.team != team and m.pos.distance_to(at) < 95.0:
			m.pos = at + ((m.pos - at).normalized() if m.pos != at else men[who].face) * 95.0
			m.pos = m.pos.clamp(FIELD.position, FIELD.end)
			m.cd = 0.6
	ball = at
	ball_v = Vector2.ZERO
	owner_i = who
	hold_t = 0.0
	ai_think = 0.6
	ai_aim = 0.0
	slide_t = 0.0
	up_t = 0.0
	out_t = 1.0
	trail.clear()
	Snd.play(self, "good", 1.4)

func _goal(team: int) -> void:
	goals[team] += 1
	last_goal = team
	cheer = 2.5
	fx.shake(12.0)
	Snd.play(self, "coin" if team == 0 else "hurt")
	for i in 5:
		fx.burst(ball + Vector2(0, (i - 2) * 26), Color.from_hsv(i * 0.2, 0.7, 1.0), 12, 300.0, 5.0)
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
	draw_set_transform(fx.offset)
	_draw_pitch()
	for g in 2:
		_draw_goal(g)
	for i in trail.size():
		if ball_v.length() > 200.0 and owner_i < 0:
			draw_circle(trail[i], 2.0 + i * 0.55, Color(1, 1, 1, 0.05 * i))
	var me: Dictionary = men[sel]
	draw_colored_polygon(Deco.oval(me.pos, Vector2(27, 27)), Color(1, 0.9, 0.3, 0.28))
	draw_arc(me.pos, 27, clock * 3.0, clock * 3.0 + TAU * 0.82, 30, Color("ffe66b"), 4.0, true)
	if owner_i == sel and me.pos.x > 480.0:
		var d := _aim(me, Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")).normalized())
		for i in 5:
			draw_circle(ball + d * (26 + i * 17), 4.5 - i * 0.6, Color(1, 0.95, 0.5, 0.75 - i * 0.1))
	for m in men:
		draw_colored_polygon(Deco.oval(m.pos + Vector2(4, 6), Vector2(19, 17)), Color(0, 0.12, 0, 0.3))
	for lying in [true, false]:
		for m in men:
			if m.on and (m.down > 0.0) == lying:
				_draw_man(m)
	var b := Sprites.tex(ART % "ball")
	draw_circle(ball + Vector2(3, 5), BALL_R + 1, Color(0, 0.12, 0, 0.35))
	draw_circle(ball, BALL_R + 3.5, Deco.INK)
	draw_set_transform(ball + fx.offset, spin)
	draw_texture_rect(b, Rect2(-BALL_R - 2, -BALL_R - 2, BALL_R * 2 + 4, BALL_R * 2 + 4), false)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	_draw_hud()

## Joueur vu de dessus : jambes et bras qui balancent, puis le corps.
func _draw_man(m: Dictionary) -> void:
	var team: String = (["blue", "red"] if m.i > 0 else ["green", "white"])[m.team]
	var dark: bool = m.i == 4
	var running: bool = m.fig.current_anim == "walk"
	var kick: bool = m.fig.current_anim == "kick"
	var sw := sin(clock * 15.0 + m.i * 1.7) if running else 0.0
	var leg := team + ("_14" if dark else "_13")
	var arm := team + ("_12" if dark else "_11")
	# au sol : jambes tendues, devant pour qui tacle, en croix pour qui est taclé
	var slide: bool = is_same(m, men[sel]) and (slide_t > 0.0 or up_t > 0.15)
	if slide:
		_limb_at(leg, m, Vector2(17, 4))
		_limb_at(leg, m, Vector2(8, -7), -0.6)
	elif m.down > 0.0:
		_limb_at(leg, m, Vector2(-26, 8), 0.5)
		_limb_at(leg, m, Vector2(-26, -8), -0.5)
	else:
		_limb_at(leg, m, Vector2(-7 + sw * 9.0 + (12.0 if kick else 0.0), 7))
		_limb_at(leg, m, Vector2(-7 - sw * 9.0, -7))
	_limb_at(arm, m, Vector2(-4, 13), 0.9 - sw * 0.5)
	_limb_at(arm, m, Vector2(-4, -13), -0.9 - sw * 0.5)
	var t := Sprites.tex(ART % (team + "_" + str(4 if dark else [5, 1, 3, 2][m.i % 4])))
	draw_set_transform(m.pos + fx.offset, m.face.angle(), Vector2(1.15, 1.15))
	draw_texture(t, -t.get_size() / 2.0)
	draw_set_transform(fx.offset)

func _limb_at(n: String, m: Dictionary, at: Vector2, rot := 0.0) -> void:
	var a: float = m.face.angle()
	var t := Sprites.tex(ART % n)
	draw_set_transform(m.pos + at.rotated(a) + fx.offset, a + rot, Vector2(1.15, 1.15))
	draw_texture(t, Vector2(0, -t.get_height() / 2.0))

func _draw_pitch() -> void:
	draw_rect(Rect2(-20, -20, 1000, 580), Color("2a2f4a"))
	# tribunes vues de dessus
	for row in 5:
		var y: float = [58.0, 526.0, 538.0, 46.0, 34.0][row]
		for i in 65:
			var h := (i * 7 + row * 5) % 11
			var hop := absf(sin(clock * 11.0 + h)) * (4.0 if cheer > 0.0 else 0.6)
			var p := Vector2(i * 15.0 + row * 5, y - hop)
			draw_circle(p, 7.5, Color("3f8fe0") if (i / 9 + row) % 2 == 0 else Color("e0484a"))
			draw_circle(p, 4.0, [Color("e8b890"), Color("7a4a30"), Color("3a2a24"), Color("d8a05a")][h % 4])
	for y in [66.0, 510.0]:
		Deco.box(self, Rect2(30, y - 4, 900, 10), Color("f4f0ff"), 2, Deco.INK, 2)
		for i in 15:
			draw_rect(Rect2(34 + i * 60, y - 1, 52, 4), Color.from_hsv(fmod(i * 0.17, 1.0), 0.7, 0.95))
	var grass := FIELD.grow_individual(40, 0, 40, 0)
	draw_rect(grass, Color("2fc068"))
	for i in 12:
		if i % 2 == 0:
			draw_rect(Rect2(grass.position.x + i * 78.4, grass.position.y, 78.4, grass.size.y), Color("36d077"))
	for i in 60:
		var p := grass.position + Vector2(posmod(i * 173, 936), posmod(i * 97, 436))
		draw_line(p, p + Vector2(3, -4), Color(0, 0.35, 0.12, 0.3), 1.5)
	var line := Color(1, 1, 1, 0.9)
	draw_rect(FIELD, line, false, 3.0)
	draw_line(Vector2(PW / 2, FIELD.position.y), Vector2(PW / 2, FIELD.end.y), line, 3.0)
	draw_arc(Vector2(PW / 2, MID_Y), 70, 0, TAU, 50, line, 3.0, true)
	draw_circle(Vector2(PW / 2, MID_Y), 5, line)
	for s in [-1.0, 1.0]:
		var x := FIELD.position.x if s < 0 else FIELD.end.x
		draw_rect(Rect2(x if s < 0 else x - 120, MID_Y - 140, 120, 280), line, false, 3.0)
		draw_rect(Rect2(x if s < 0 else x - 48, MID_Y - 96, 48, 192), line, false, 3.0)
		draw_circle(Vector2(x - s * 84, MID_Y), 4, line)
		draw_arc(Vector2(x - s * 84, MID_Y), 62, (PI if s > 0 else 0.0) - 0.95, (PI if s > 0 else 0.0) + 0.95, 20, line, 3.0, true)
		for y in [FIELD.position.y, FIELD.end.y]:
			draw_arc(Vector2(x, y), 14, 0, TAU, 16, Color(1, 1, 1, 0.0), 1.0)
			draw_line(Vector2(x, y), Vector2(x + 4, y - 16), Color("e8eef6"), 3.0)
			draw_colored_polygon(PackedVector2Array([Vector2(x + 4, y - 17), Vector2(x + 18, y - 13 + sin(clock * 6.0) * 2.0), Vector2(x + 3, y - 8)]), Color("ffd23b"))

func _draw_goal(g: int) -> void:
	var r := Rect2(FIELD.position.x - 36, MID_Y - goal_h, 36, goal_h * 2) if g == 0 else Rect2(FIELD.end.x, MID_Y - goal_h, 36, goal_h * 2)
	draw_rect(r, Color(0, 0.1, 0.05, 0.35))
	for i in 13:
		draw_line(r.position + Vector2(0, i * r.size.y / 12.0), r.position + Vector2(r.size.x, i * r.size.y / 12.0), Color(1, 1, 1, 0.55), 1.5)
	for i in 4:
		draw_line(r.position + Vector2(i * 12, 0), r.position + Vector2(i * 12, r.size.y), Color(1, 1, 1, 0.55), 1.5)
	var x := r.end.x if g == 0 else r.position.x
	var out := r.position.x if g == 0 else r.end.x
	Deco.limb(self, [Vector2(out, r.position.y), Vector2(x, r.position.y)], Color.WHITE, 5.0)
	Deco.limb(self, [Vector2(out, r.end.y), Vector2(x, r.end.y)], Color.WHITE, 5.0)
	for y in [r.position.y, r.end.y]:
		Deco.ball(self, Vector2(x, y), Vector2(5, 5), Color("ff5a4a") if g == 1 else Color("4fa8ff"), Deco.INK, 2.0)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	Deco.box(self, Rect2(300, 6, 360, 44), Color("1b1838", 0.95), 12, Color.WHITE, 3)
	UiTheme.text(self, Vector2(322, 36), "TOI" if fr else "YOU", 16, Color("7ac0ff"))
	UiTheme.text(self, Vector2(638, 36), "EUX" if fr else "THEM", 16, Color("ff8a8a"), 1)
	UiTheme.text(self, Vector2(480, 40), "%d - %d" % [goals[0], goals[1]], 26, Color("ffe66b"), 0)
	UiTheme.text(self, Vector2(30, 34), "%d s" % ceili(maxf(0.0, time_left)), 18)
	UiTheme.text(self, Vector2(930, 32), ("%d buts pour gagner" if fr else "%d goals to win") % target, 12, Color.WHITE, 1)
	if banner != "":
		var k := 1.0 + 0.12 * absf(sin(clock * 9.0))
		UiTheme.text(self, Vector2(480, 225), banner, int(54 * k), Color("ffe66b") if last_goal == 0 else Color("ff8a7a"), 0)
	elif out_t > 0.0:
		UiTheme.text(self, Vector2(480, 96), "Remise en jeu" if fr else "Throw-in", 14, Color.WHITE, 0)
	elif owner_i == sel and men[sel].pos.x > 640.0:
		UiTheme.text(self, Vector2(480, 96), "Espace : tire !" if fr else "Space: shoot!", 14, Color("ffe66b"), 0)
