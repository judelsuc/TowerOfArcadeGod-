extends StyleBase

const PW := 960.0
const PH := 540.0

var player := StickMan.new()
var enemy := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p_hp := 100.0
var e_hp := 100.0
var state := "fight"
var p_cd := 0.0
var e_state := "idle"
var e_timer := 0.0
var e_attack_tell := 0.0
var block := false
var flash := 0.0
var msg := ""
var msg_t := 0.0
var round_time := 90.0
var shake := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4141
	palette = data.params.get("palette", {})
	round_time = data.params.get("po_time", 90.0)
	p_hp = data.params.get("po_hp", 100.0)
	e_hp = p_hp
	player.pos = Vector2(300, 460)
	enemy.pos = Vector2(660, 460)
	enemy.facing = -1

func _physics_process(delta: float) -> void:
	if finished:
		player.update(delta)
		enemy.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p_cd = max(0.0, p_cd - delta)
	flash = max(0.0, flash - delta)
	msg_t = max(0.0, msg_t - delta)
	shake = max(0.0, shake - delta * 30.0)
	if round_time <= 0.0:
		_end(e_hp < p_hp)
		return
	block = Input.is_action_pressed("ui_down")
	_handle_enemy(delta)
	if Input.is_action_just_pressed("ui_accept") and p_cd <= 0.0:
		p_cd = 0.5
		player.set_pose(StickMan.PUNCH)
		_try_hit(true)
	elif Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		player.set_pose(StickMan.WALK_A)
		if e_state == "attack" and not block:
			p_hp -= 8.0
			flash = 0.2
			_set_msg("ESQUIVE RATÉE! / MISSED DODGE!")
		else:
			_set_msg("ESQUIVÉ! / DODGED!")
			GameManager.add_score(10)
	elif not block:
		player.set_pose(StickMan.IDLE)
	else:
		player.set_pose(StickMan.HIT)
	player.update(delta)
	enemy.update(delta)
	if e_hp <= 0.0:
		enemy.start_ragdoll(470.0, Vector2(-200, -320))
		_end(true)
		return
	if p_hp <= 0.0:
		player.start_ragdoll(470.0, Vector2(200, -320))
		_end(false)
		return
	queue_redraw()

func _set_msg(m: String) -> void:
	msg = m
	msg_t = 0.8

func _handle_enemy(delta: float) -> void:
	e_timer -= delta
	match e_state:
		"idle":
			enemy.set_pose(StickMan.IDLE)
			if e_timer <= 0.0:
				e_state = "tell"
				e_timer = rng.randf_range(0.4, 0.9)
				e_attack_tell = 0.35
		"tell":
			enemy.set_pose(StickMan.PUNCH)
			if e_timer <= 0.0:
				e_state = "attack"
				e_timer = 0.25
		"attack":
			if e_timer <= 0.0:
				if not block:
					p_hp -= 12.0
					player.set_pose(StickMan.HIT)
					flash = 0.25
					shake = 6.0
					_set_msg("TOUCHÉ! / HIT!")
				e_state = "idle"
				e_timer = rng.randf_range(0.5, 1.2)

func _try_hit(by_player: bool) -> void:
	var dist = abs(enemy.pos.x - player.pos.x)
	if dist < 90.0:
		if e_state == "attack":
			_set_msg("CONTRE! / COUNTER!")
			e_hp -= 25.0
			enemy.set_pose(StickMan.HIT)
			GameManager.add_score(100)
			e_state = "idle"
			e_timer = 1.0
		elif e_state == "tell":
			e_hp -= 12.0
			enemy.set_pose(StickMan.HIT)
			GameManager.add_score(50)
			e_state = "idle"
			e_timer = 0.8

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(p_hp))
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff3344")
	var off := Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake)) if shake > 0 else Vector2.ZERO
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, 440, PW, 100), Color(0.3, 0.12, 0.12))
	draw_line(Vector2(0, 440), Vector2(PW, 440), wall_col, 4.0)
	draw_rect(Rect2(30, 30, 320, 16), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(30, 30, 320 * clamp(p_hp / 100.0, 0, 1), 16), player_col)
	draw_rect(Rect2(610, 30, 320, 16), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(930 - 320 * clamp(e_hp / 100.0, 0, 1), 30, 320 * clamp(e_hp / 100.0, 0, 1), 16), enemy_col)
	if flash > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.3, 0.3, flash))
	if msg_t > 0.0:
		draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 90, 120), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("66ffcc"))
	player.draw_on(self, player_col)
	enemy.draw_on(self, enemy_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 130, PH - 14), "Entrée: poing · ←/→: esquive · ↓: garde" if SaveSystem.lang == "fr" else "Enter: punch · ←/→: dodge · ↓: block", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
