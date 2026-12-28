extends StyleBase

var player := StickMan.new()
var player_hp := 100.0
var player_max_hp := 100.0
var attack_cd := 0.0
var hurt_cd := 0.0
var walk_t := 0.0
var finished := false
var won := false

var held := ""
var held_hits := 0
var held_max := 0
var objects: Array = []
var projectiles: Array = []

var enemies: Array = []
var total_to_spawn := 10
var spawned := 0
var spawn_timer := 0.0
var spawn_interval := 1.2
var max_alive := 4
var round_time := 90.0
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var shake := 0.0

const PW := 960.0
const PH := 540.0
const FLOOR_TOP := 250.0
const FLOOR_BOT := 470.0
const ARENA_L := 60.0
const ARENA_R := 900.0

const WEAPONS := {
	"pipe": {"dmg": 26.0, "range": 85.0, "hits": 3, "throw_dmg": 30.0, "color": "cccccc"},
	"bat": {"dmg": 32.0, "range": 95.0, "hits": 4, "throw_dmg": 36.0, "color": "cc9955"},
	"bottle": {"dmg": 18.0, "range": 70.0, "hits": 2, "throw_dmg": 24.0, "color": "66cc66"},
}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 777
	palette = data.params.get("palette", {})
	player_max_hp = data.params.get("beatnup_hp", 100.0)
	player_hp = player_max_hp
	total_to_spawn = data.params.get("beatnup_enemies", 10)
	spawn_interval = data.params.get("beatnup_spawn", 1.2)
	round_time = data.params.get("beatnup_time", 90.0)
	player.pos = Vector2(300, 360)
	player.facing = 1
	spawn_timer = 0.5
	objects.clear()
	projectiles.clear()
	held = ""
	var n_obj := 2 + rng.randi_range(0, 2)
	var keys := WEAPONS.keys()
	for i in n_obj:
		objects.append({
			"pos": Vector2(rng.randf_range(ARENA_L + 40, ARENA_R - 40), rng.randf_range(FLOOR_TOP + 40, FLOOR_BOT - 10)),
			"type": keys[rng.randi_range(0, keys.size() - 1)],
			"taken": false,
		})

func _physics_process(delta: float) -> void:
	if finished:
		for e in enemies:
			e.man.update(delta)
		player.update(delta)
		shake = max(0.0, shake - delta * 30.0)
		queue_redraw()
		return
	round_time -= delta
	attack_cd = max(0.0, attack_cd - delta)
	hurt_cd = max(0.0, hurt_cd - delta)
	spawn_timer -= delta
	shake = max(0.0, shake - delta * 30.0)
	if spawn_timer <= 0.0 and spawned < total_to_spawn and _alive_count() < max_alive:
		spawn_timer = spawn_interval * rng.randf_range(0.7, 1.3)
		_spawn_enemy()
	_handle_player(delta)
	_handle_enemies(delta)
	_update_projectiles(delta)
	player.update(delta)
	for e in enemies:
		e.man.update(delta)
	enemies = enemies.filter(func(e): return not e.get("remove", false))
	objects = objects.filter(func(o): return not o.get("taken", false))
	projectiles = projectiles.filter(func(p): return not p.get("remove", false))
	if player_hp <= 0.0:
		_end(false)
		return
	if spawned >= total_to_spawn and _alive_count() == 0:
		_end(true)
		return
	if round_time <= 0.0:
		_end(_alive_count() == 0)
		return
	queue_redraw()

func _alive_count() -> int:
	var n := 0
	for e in enemies:
		if e.hp > 0.0:
			n += 1
	return n

func _spawn_enemy() -> void:
	spawned += 1
	var side := -1 if rng.randf() < 0.5 else 1
	var m := StickMan.new()
	m.pos = Vector2(ARENA_L - 30 if side < 0 else ARENA_R + 30, rng.randf_range(FLOOR_TOP + 30, FLOOR_BOT - 10))
	m.facing = 1 if side < 0 else -1
	enemies.append({
		"man": m,
		"hp": 30.0 + rng.randf() * 20.0,
		"max_hp": 50.0,
		"state": "walk",
		"cd": rng.randf_range(0.5, 1.5),
		"speed": rng.randf_range(70.0, 110.0),
		"dmg": rng.randf_range(6.0, 12.0),
	})

func _try_pickup() -> void:
	if held != "":
		return
	for o in objects:
		if o.taken:
			continue
		if o.pos.distance_to(player.pos) < 34.0:
			o.taken = true
			held = o.type
			held_hits = 0
			held_max = WEAPONS[held]["hits"]
			GameManager.add_score(5)
			return

func _handle_player(delta: float) -> void:
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv.length() > 0.0:
		mv = mv.normalized()
		player.pos += mv * 200.0 * delta
		player.facing = 1 if mv.x >= 0 else -1
		walk_t += delta * 10.0
		player.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
		_try_pickup()
	else:
		player.set_pose(StickMan.IDLE)
		_try_pickup()
	player.pos.x = clamp(player.pos.x, ARENA_L, ARENA_R)
	player.pos.y = clamp(player.pos.y, FLOOR_TOP, FLOOR_BOT)
	if Input.is_action_just_pressed("ui_accept") and attack_cd <= 0.0:
		attack_cd = 0.45
		if held != "":
			player.set_pose(StickMan.KICK)
			var w: Dictionary = WEAPONS[held]
			_attack(w.range, w.dmg, Vector2(player.facing * 160, 0))
			held_hits += 1
			if held_hits >= held_max:
				held = ""
				GameManager.add_score(10)
		else:
			player.set_pose(StickMan.PUNCH)
			_attack(70.0, 12.0, Vector2(player.facing * 120, 0))
	elif Input.is_action_just_pressed("ui_select") and attack_cd <= 0.0:
		attack_cd = 0.6
		if held != "":
			var w: Dictionary = WEAPONS[held]
			projectiles.append({"pos": player.pos + Vector2(player.facing * 20, -30), "vel": Vector2(player.facing * 460, -80), "dmg": w.throw_dmg, "type": held, "rot": 0.0})
			held = ""
			held_hits = 0
		else:
			player.set_pose(StickMan.KICK)
			_attack(90.0, 20.0, Vector2(player.facing * 180, 0))

func _attack(range_dist: float, damage: float, knockback: Vector2) -> void:
	var hit_any := false
	for e in enemies:
		if e.hp <= 0.0:
			continue
		var d := e.man.pos.distance_to(player.pos)
		if d < range_dist and abs(e.man.pos.y - player.pos.y) < 50.0:
			e.hp -= damage
			e.man.set_pose(StickMan.HIT)
			e.man.pos += knockback * 0.3
			e.state = "hit"
			e.cd = 0.6
			hit_any = true
			GameManager.add_score(10)
			if e.hp <= 0.0:
				e.man.start_ragdoll(e.man.pos.y + 20, Vector2(player.facing * 260, -340))
				GameManager.add_score(100)
				shake = 6.0
	if hit_any:
		shake = max(shake, 3.0)

func _update_projectiles(delta: float) -> void:
	for p in projectiles:
		p.vel.y += 500.0 * delta
		p.pos += p.vel * delta
		p.rot += 12.0 * delta
		if p.pos.y > FLOOR_BOT + 10 or p.pos.x < 0 or p.pos.x > PW:
			p.remove = true
			continue
		for e in enemies:
			if e.hp <= 0.0:
				continue
			if p.pos.distance_to(e.man.pos + Vector2(0, -20)) < 34.0:
				e.hp -= p.dmg
				e.man.set_pose(StickMan.HIT)
				e.man.pos += Vector2(sign(p.vel.x) * 100, 0)
				e.state = "hit"
				e.cd = 0.6
				GameManager.add_score(15)
				if e.hp <= 0.0:
					e.man.start_ragdoll(e.man.pos.y + 20, Vector2(p.vel.x * 0.8, -340))
					GameManager.add_score(100)
					shake = 6.0
				p.remove = true
				shake = max(shake, 4.0)
				break

func _handle_enemies(delta: float) -> void:
	for e in enemies:
		if e.hp <= 0.0:
			continue
		var m: StickMan = e.man
		e.cd -= delta
		var to_player := player.pos - m.pos
		var dist := to_player.length()
		match e.state:
			"walk":
				if dist > 55.0:
					m.pos += to_player.normalized() * e.speed * delta
					m.facing = 1 if to_player.x >= 0 else -1
					m.set_pose(StickMan.WALK_A if int(round_time * 8.0 + e.speed) % 2 == 0 else StickMan.WALK_B)
				elif e.cd <= 0.0:
					e.state = "attack"
					e.cd = rng.randf_range(0.5, 1.0)
					m.set_pose(StickMan.PUNCH if rng.randf() < 0.6 else StickMan.KICK)
				else:
					m.set_pose(StickMan.IDLE)
			"attack":
				if e.cd <= 0.0:
					if dist < 75.0 and abs(m.pos.y - player.pos.y) < 50.0 and hurt_cd <= 0.0:
						player_hp -= e.dmg
						hurt_cd = 0.5
						player.set_pose(StickMan.HIT)
						shake = 5.0
						if player_hp <= 0.0:
							player.start_ragdoll(player.pos.y + 20, Vector2(-200, -300))
					e.state = "walk"
					e.cd = rng.randf_range(0.4, 0.9)
		"hit":
			if e.cd <= 0.0:
				e.state = "walk"
		m.pos.x = clamp(m.pos.x, ARENA_L - 40, ARENA_R + 40)
		m.pos.y = clamp(m.pos.y, FLOOR_TOP, FLOOR_BOT)

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		player.set_pose(StickMan.WIN)
		GameManager.add_score(500)
		level_won.emit()
	else:
		level_lost.emit()

func _draw_weapon_shape(c: CanvasItem, pos: Vector2, rot: float, type: String, col: Color) -> void:
	match type:
		"pipe":
			c.draw_line(pos + Vector2(-18, 0).rotated(rot), pos + Vector2(18, 0).rotated(rot), col, 6.0)
		"bat":
			var a := pos + Vector2(-22, 0).rotated(rot)
			var b := pos + Vector2(14, 0).rotated(rot)
			var tip := pos + Vector2(22, 0).rotated(rot)
			c.draw_line(a, b, col, 7.0)
			c.draw_line(b, tip, Color(col.r * 0.7, col.g * 0.7, col.b * 0.7), 5.0)
		"bottle":
			var neck := pos + Vector2(0, -14).rotated(rot)
			var body := pos + Vector2(0, 2).rotated(rot)
			c.draw_circle(body, 9, col)
			c.draw_rect(Rect2(neck.x - 2.5, neck.y - 5, 5, 8), Color(col.r * 0.6, col.g * 0.6, col.b * 0.6))

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff3344")
	var off := Vector2.ZERO
	if shake > 0.0:
		off = Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, FLOOR_TOP - 30, PW, FLOOR_BOT - FLOOR_TOP + 60), Color(0.14, 0.1, 0.16))
	draw_rect(Rect2(0, FLOOR_TOP - 30, PW, 4), wall_col)
	draw_rect(Rect2(0, FLOOR_BOT + 26, PW, 4), wall_col)
	for x in range(120, PW, 120):
		draw_line(Vector2(x, FLOOR_TOP - 30), Vector2(x, FLOOR_BOT + 26), Color(1, 1, 1, 0.05), 2.0)
	for o in objects:
		if o.taken:
			continue
		var col := Color(WEAPONS[o.type]["color"])
		draw_circle(o.pos + Vector2(0, 4), 16, Color(0, 0, 0, 0.3))
		_draw_weapon_shape(self, o.pos, 0.6, o.type, col)
	for p in projectiles:
		_draw_weapon_shape(self, p.pos, p.rot, p.type, Color(WEAPONS[p.type]["color"]))
	var draw_list: Array = []
	draw_list.append({"y": player.pos.y, "kind": "player"})
	for e in enemies:
		draw_list.append({"y": e.man.pos.y, "kind": "enemy", "e": e})
	draw_list.sort_custom(func(a, b): return a.y < b.y)
	for item in draw_list:
		if item.kind == "player":
			draw_circle(player.pos + Vector2(0, 22), 18, Color(0, 0, 0, 0.35))
			player.draw_on(self, player_col)
			if held != "" and not player.ragdoll:
				var joints := player.joints()
				var hand: Vector2 = joints[6]
				_draw_weapon_shape(self, hand + Vector2(player.facing * 14, -4), player.facing * 0.5, held, Color(WEAPONS[held]["color"]))
		else:
			var e: Dictionary = item.e
			var m: StickMan = e.man
			draw_circle(m.pos + Vector2(0, 22), 18, Color(0, 0, 0, 0.35))
			m.draw_on(self, enemy_col)
			if e.hp > 0.0 and not m.ragdoll:
				var bw := 40.0
				draw_rect(Rect2(m.pos.x - bw / 2, m.pos.y - 58, bw, 6), Color(0, 0, 0, 0.6))
				draw_rect(Rect2(m.pos.x - bw / 2, m.pos.y - 58, bw * clamp(e.hp / e.max_hp, 0, 1), 6), enemy_col)
	draw_rect(Rect2(30, 40, 300, 16), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(30, 40, 300 * clamp(player_hp / player_max_hp, 0, 1), 16), player_col)
	var foes_left := _alive_count() + (total_to_spawn - spawned)
	draw_string(ThemeDB.fallback_font, Vector2(30, 75), "Ennemis / Foes: %d/%d" % [foes_left, total_to_spawn], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	if held != "":
		draw_string(ThemeDB.fallback_font, Vector2(30, 98), "Arme / Weapon: %s (%d/%d) — Shift: lancer" % [held, held_hits, held_max], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(WEAPONS[held]["color"]))
	draw_string(ThemeDB.fallback_font, Vector2(PW - 130, 40), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
