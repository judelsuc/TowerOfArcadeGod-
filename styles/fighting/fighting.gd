extends StyleBase

var player := StickMan.new()
var enemy := StickMan.new()
var player_hp := 100.0
var enemy_hp := 100.0
var round_time := 60.0
var finished := false
var state := "fight"
var attack_cd := 0.0
var enemy_cd := 0.0
var enemy_timer := 0.0
var walk_t := 0.0
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var floor_y := 470.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 31337
	palette = data.params.get("palette", {})
	player_hp = data.params.get("hp", 100.0)
	enemy_hp = player_hp
	round_time = data.params.get("round_time", 60.0)
	player.pos = Vector2(240, floor_y)
	player.facing = 1
	enemy.pos = Vector2(720, floor_y)
	enemy.facing = -1

func _physics_process(delta: float) -> void:
	if finished:
		player.update(delta)
		enemy.update(delta)
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end_round()
		return
	attack_cd = max(0.0, attack_cd - delta)
	enemy_cd = max(0.0, enemy_cd - delta)
	_handle_player(delta)
	_handle_enemy(delta)
	player.update(delta)
	enemy.update(delta)
	queue_redraw()

func _handle_player(delta: float) -> void:
	var moving := false
	if Input.is_action_pressed("ui_left"):
		player.pos.x -= 160.0 * delta
		player.facing = -1
		moving = true
	elif Input.is_action_pressed("ui_right"):
		player.pos.x += 160.0 * delta
		player.facing = 1
		moving = true
	player.pos.x = clamp(player.pos.x, 60, 900)
	if Input.is_action_just_pressed("ui_accept") and attack_cd <= 0.0:
		attack_cd = 0.6
		player.set_pose(StickMan.PUNCH)
		_try_hit(enemy, true)
	elif Input.is_action_just_pressed("ui_up") and attack_cd <= 0.0:
		attack_cd = 0.8
		player.set_pose(StickMan.KICK)
		_try_hit(enemy, true, 80.0, 14.0)
	elif moving:
		walk_t += delta * 10.0
		player.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
	else:
		player.set_pose(StickMan.IDLE)

func _handle_enemy(delta: float) -> void:
	enemy_timer -= delta
	if enemy_timer <= 0.0:
		enemy_timer = rng.randf_range(0.4, 1.2)
		var dist: float = abs(enemy.pos.x - player.pos.x)
		if dist > 80:
			enemy.facing = 1 if player.pos.x < enemy.pos.x else -1
			enemy.pos.x += enemy.facing * 120.0 * delta * 0.5
			enemy.set_pose(StickMan.WALK_A if int(anim_time() * 10.0) % 2 == 0 else StickMan.WALK_B)
		elif enemy_cd <= 0.0:
			enemy_cd = rng.randf_range(0.5, 1.0)
			if rng.randf() < 0.7:
				enemy.set_pose(StickMan.PUNCH)
			else:
				enemy.set_pose(StickMan.KICK)
			_try_hit(player, false)
		else:
			enemy.set_pose(StickMan.IDLE)
	enemy.pos.x = clamp(enemy.pos.x, 60, 900)

func anim_time() -> float:
	return Time.get_ticks_msec() / 1000.0

func _try_hit(target_man: StickMan, by_player: bool, range_dist := 70.0, damage := 10.0) -> void:
	var dist: float = abs(player.pos.x - enemy.pos.x)
	if dist < range_dist:
		if by_player:
			enemy_hp -= damage
			enemy.set_pose(StickMan.HIT)
			GameManager.add_score(5)
		else:
			player_hp -= damage
			player.set_pose(StickMan.HIT)
	if enemy_hp <= 0.0 or player_hp <= 0.0:
		_end_round()

func _end_round() -> void:
	finished = true
	if enemy_hp <= 0.0 or player_hp > enemy_hp:
		player.set_pose(StickMan.WIN)
		enemy.start_ragdoll(floor_y, Vector2(-160, -300))
		GameManager.add_score(300)
		level_won.emit()
	else:
		player.start_ragdoll(floor_y, Vector2(160, -300))
		enemy.set_pose(StickMan.WIN)
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0508"))
	var wall_col := Color(palette.get("wall", "ff2255"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var enemy_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(enemy_arr[0]) if enemy_arr.size() > 0 else Color("ff3344")
	draw_rect(Rect2(0, 0, 960, 540), bg)
	draw_rect(Rect2(0, floor_y, 960, 540 - floor_y), Color(0.16, 0.1, 0.12))
	draw_line(Vector2(0, floor_y), Vector2(960, floor_y), wall_col, 4.0)
	draw_rect(Rect2(30, 40, 360, 18), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(30, 40, 360 * clamp(player_hp / 100.0, 0, 1), 18), player_col)
	draw_rect(Rect2(570, 40, 360, 18), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(930 - 360 * clamp(enemy_hp / 100.0, 0, 1), 40, 360 * clamp(enemy_hp / 100.0, 0, 1), 18), enemy_col)
	draw_string(ThemeDB.fallback_font, Vector2(450, 58), "%d" % int(ceil(round_time)), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
	player.draw_on(self, player_col)
	enemy.draw_on(self, enemy_col)
