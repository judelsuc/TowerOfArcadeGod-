extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const FLOOR_Y := 440.0
const GRAV := 1500.0
const WALK := 260.0
const JUMP := 600.0

var p := StickMan.new()
var e := StickMan.new()
var p_hp := 100.0
var e_hp := 100.0
var p_v := Vector2()
var e_v := Vector2()
var p_cd := 0.0
var e_cd := 0.0
var p_hurt := 0.0
var e_hurt := 0.0
var p_attack := ""
var e_attack := ""
var e_ai_timer := 0.0
var e_ai_move := 0
var time_left := 60.0
var shake := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5656
	palette = data.params.get("palette", {})
	time_left = data.params.get("vf_time", 60.0)
	p = StickMan.new()
	e = StickMan.new()
	p.pos = Vector2(240, FLOOR_Y)
	e.pos = Vector2(720, FLOOR_Y)
	p.facing = 1
	e.facing = -1
	p_hp = 100.0
	e_hp = 100.0
	p_v = Vector2()
	e_v = Vector2()
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	p_cd = max(0.0, p_cd - delta)
	e_cd = max(0.0, e_cd - delta)
	p_hurt = max(0.0, p_hurt - delta)
	e_hurt = max(0.0, e_hurt - delta)
	shake = max(0.0, shake - delta * 30)
	_player_input(delta)
	_ai(delta)
	_physics(p, p_v, delta)
	_physics(e, e_v, delta)
	_clash()
	p.update(delta)
	e.update(delta)
	if p_hp <= 0 or e_hp <= 0 or time_left <= 0:
		finished = true
		if e_hp <= 0 or (time_left <= 0 and p_hp > e_hp):
			if e_hp <= 0 and not e.ragdoll:
				e.start_ragdoll(PH - 6, Vector2(200, -300))
				e.update(0.5)
			GameManager.add_score(int(p_hp))
			level_won.emit()
		else:
			if p_hp <= 0 and not p.ragdoll:
				p.start_ragdoll(PH - 6, Vector2(-200, -300))
				p.update(0.5)
			level_lost.emit()
		return
	queue_redraw()

func _player_input(delta: float) -> void:
	if p.ragdoll:
		return
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	p_v.x = x * WALK
	p.facing = 1 if x >= 0 else -1
	if Input.is_action_just_pressed("ui_cancel") and p_v.y == 0:
		p_v.y = -JUMP
	if Input.is_action_just_pressed("ui_accept") and p_cd <= 0:
		p_cd = 0.45
		p_attack = "punch"
		_try_hit(p, e, 60.0, 8.0, Vector2(160, -120))
	elif Input.is_action_just_pressed("ui_select") and p_cd <= 0:
		p_cd = 0.7
		p_attack = "kick"
		_try_hit(p, e, 70.0, 14.0, Vector2(220, -60))
	if p_attack != "":
		p.set_pose(StickMan.PUNCH if p_attack == "punch" else StickMan.KICK)
	elif x != 0:
		p.set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.WALK_B)
	else:
		p.set_pose(StickMan.IDLE)
	if p_attack != "" and p_cd < (0.3 if p_attack == "punch" else 0.45):
		p_attack = ""

func _ai(delta: float) -> void:
	if e.ragdoll:
		return
	e_ai_timer -= delta
	if e_ai_timer <= 0:
		e_ai_timer = rng.randf_range(0.25, 0.7)
		var d := p.pos.x - e.pos.x
		if abs(d) > 70:
			e_ai_move = 1 if d > 0 else -1
		else:
			e_ai_move = 0
			if e_cd <= 0 and rng.randf() < 0.6:
				e_cd = rng.randf_range(0.4, 0.8)
				e_attack = "punch" if rng.randf() < 0.6 else "kick"
				_try_hit(e, p, 60.0, 7.0 + rng.randf() * 5.0, Vector2(-180, -100))
	e_v.x = e_ai_move * WALK * 0.85
	e.facing = 1 if e_ai_move >= 0 else -1
	if e_attack != "":
		e.set_pose(StickMan.PUNCH if e_attack == "punch" else StickMan.KICK)
	elif e_ai_move != 0:
		e.set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.WALK_B)
	else:
		e.set_pose(StickMan.IDLE)

func _physics(m: StickMan, v: Vector2, delta: float) -> void:
	if m.ragdoll:
		return
	v.y = min(v.y + GRAV * delta, 900.0)
	var np := m.pos + v * delta
	np.x = clamp(np.x, 40, PW - 40)
	if np.y >= FLOOR_Y:
		np.y = FLOOR_Y
		v.y = 0
	m.pos = np
	if m == p:
		p_v = v
	else:
		e_v = v

func _try_hit(att: StickMan, def: StickMan, range_x: float, dmg: float, impulse: Vector2) -> void:
	var reach := att.pos + Vector2(att.facing * range_x, -10)
	if def.ragdoll:
		return
	if abs(def.pos.x - att.pos.x) < range_x + 14 and abs(def.pos.y - att.pos.y) < 46:
		if def == p:
			p_hp -= dmg
			p_hurt = 0.25
		else:
			e_hp -= dmg
			e_hurt = 0.25
		shake = 8.0
		GameManager.add_score(5)
		if def == p:
			p_v += impulse
		else:
			e_v += impulse

func _clash() -> void:
	if p.ragdoll or e.ragdoll:
		return
	if abs(p.pos.x - e.pos.x) < 30:
		var push := (p.pos.x - e.pos.x) * 0.5
		p.pos.x = clamp(p.pos.x + push * 0.1, 40, PW - 40)
		e.pos.x = clamp(e.pos.x - push * 0.1, 40, PW - 40)

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "101024"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, FLOOR_Y + 40, PW, PH - FLOOR_Y - 40), Color("2a2a4a"))
	draw_line(Vector2(0, FLOOR_Y + 40), Vector2(PW, FLOOR_Y + 40), Color(palette.get("wall", "00ffff")), 3.0)
	var off := Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake)) if shake > 0 else Vector2.ZERO
	p.pos += off
	e.pos += off
	p.draw_on(self, Color(palette.get("player", "ffee00")), 4.0)
	e.draw_on(self, Color("ff5555"), 4.0)
	p.pos -= off
	e.pos -= off
	var font := UiTheme.font()
	draw_rect(Rect2(40, 24, 360, 22), Color("331111"))
	draw_rect(Rect2(40, 24, 360 * max(0.0, p_hp) / 100.0, 22), Color("ffcc00"))
	draw_rect(Rect2(PW - 400, 24, 360, 22), Color("331111"))
	draw_rect(Rect2(PW - 400 + 360 * (1.0 - max(0.0, e_hp) / 100.0), 24, 360 * max(0.0, e_hp) / 100.0, 22), Color("ff4444"))
	draw_string(font, Vector2(40, 70), "VOUS / YOU  Entrée=poing Shift=coup", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
	draw_string(font, Vector2(PW - 200, 70), "CPU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ff8888"))
	draw_string(font, Vector2(PW / 2 - 30, 40), "%d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffffff"))
