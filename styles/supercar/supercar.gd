extends StyleBase

var man := StickMan.new()
var intro := true
var intro_phase := "walk"
var intro_t := 0.0
var walk_t := 0.0
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var player := {}
var enemies: Array = []
var bullets: Array = []
var mines: Array = []
var oils: Array = []
var pickups: Array = []
var obstacles: Array = []
var particles: Array = []
var round_time := 100.0
var spawn_timer := 2.0
var shake := 0.0
var world_w := 2400.0
var world_h := 1600.0

const PW := 960.0
const PH := 540.0
const ACCEL := 420.0
const MAX_SPD := 300.0
const TURN := 2.6
const BULLET_SPD := 620.0
const PICKUP_TYPES := ["gun", "mine", "oil", "nitro"]
const PERSONAS := ["agressif", "pépère", "as", "fuyard", "patrouille"]
const PERSONA_PARAMS := {
	"agressif": {"throttle": 1.0, "fire_range": 420.0, "fire_cd": 0.45, "fire_angle": 0.4, "skill": 2.0, "spd_mult": 1.1},
	"pépère": {"throttle": 0.4, "fire_range": 220.0, "fire_cd": 1.6, "fire_angle": 0.2, "skill": 1.2, "spd_mult": 0.6},
	"as": {"throttle": 0.95, "fire_range": 400.0, "fire_cd": 0.5, "fire_angle": 0.22, "skill": 3.0, "spd_mult": 1.0},
	"fuyard": {"throttle": 1.0, "fire_range": 260.0, "fire_cd": 1.0, "fire_angle": 0.3, "skill": 1.6, "spd_mult": 0.9},
	"patrouille": {"throttle": 0.75, "fire_range": 360.0, "fire_cd": 0.6, "fire_angle": 0.3, "skill": 2.2, "spd_mult": 0.9},
}
const PERSONA_TAG := {"agressif": "A", "pépère": "P", "as": "★", "fuyard": "F", "patrouille": "S"}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2024
	palette = data.params.get("palette", {})
	round_time = data.params.get("car_time", 100.0)
	world_w = 2000.0 + rng.randf() * 800.0
	world_h = 1400.0 + rng.randf() * 600.0
	var n_enemies: int = data.params.get("car_enemies", 3)
	player = _new_car(Vector2(200, world_h / 2), 0.0, true)
	player.hp = data.params.get("car_hp", 100.0)
	player.max_hp = player.hp
	man.pos = player.pos + Vector2(-130, 40)
	man.facing = 1
	intro = true
	intro_phase = "walk"
	intro_t = 0.0
	var persona_pool := PERSONAS.duplicate()
	for i in n_enemies:
		var e := _new_car(Vector2(rng.randf_range(world_w * 0.5, world_w - 120), rng.randf_range(120, world_h - 120)), rng.randf() * TAU, false)
		e.hp = 60.0
		e.max_hp = 60.0
		e.persona = persona_pool[rng.randi_range(0, persona_pool.size() - 1)]
		e.spd_mult = PERSONA_PARAMS[e.persona].spd_mult
		e.wpt = _random_point()
		e.patrol = []
		for k in 4:
			e.patrol.append(Vector2(rng.randf_range(100, world_w - 100), rng.randf_range(100, world_h - 100)))
		e.patrol_idx = 0
		e.ram_cd = 0.0
		enemies.append(e)
	obstacles.clear()
	var n_obs := 10 + rng.randi_range(0, 8)
	for i in n_obs:
		obstacles.append(Rect2(rng.randf_range(150, world_w - 260), rng.randf_range(120, world_h - 200), rng.randf_range(50, 130), rng.randf_range(40, 90)))
	pickups.clear()
	bullets.clear()
	mines.clear()
	oils.clear()
	particles.clear()
	spawn_timer = 1.5

func _new_car(pos: Vector2, ang: float, is_player: bool) -> Dictionary:
	return {
		"pos": pos, "ang": ang, "spd": 0.0,
		"hp": 100.0, "max_hp": 100.0,
		"weapon": "", "ammo": 0,
		"boost": 50.0 if is_player else 0.0,
		"nitro_t": 0.0, "spin": 0.0, "fire_cd": 0.0,
		"is_player": is_player, "wpt": Vector2.ZERO, "alive": true,
		"persona": "", "spd_mult": 1.0, "patrol": [], "patrol_idx": 0, "ram_cd": 0.0,
		"col": Color("ffee00") if is_player else Color("ff4455"),
	}

func _random_point() -> Vector2:
	return Vector2(rng.randf_range(80, world_w - 80), rng.randf_range(80, world_h - 80))

func _cam() -> Vector2:
	return Vector2(clamp(player.pos.x - PW / 2, 0, world_w - PW), clamp(player.pos.y - PH / 2, 0, world_h - PH))

func _physics_process(delta: float) -> void:
	if finished:
		_update_particles(delta)
		shake = max(0.0, shake - delta * 30.0)
		queue_redraw()
		return
	if intro:
		_update_intro(delta)
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	shake = max(0.0, shake - delta * 30.0)
	spawn_timer -= delta
	if spawn_timer <= 0.0 and pickups.size() < 6:
		spawn_timer = rng.randf_range(1.8, 3.0)
		pickups.append({"pos": _random_point(), "type": PICKUP_TYPES[rng.randi_range(0, PICKUP_TYPES.size() - 1)]})
	_handle_player(delta)
	for e in enemies:
		if e.alive:
			_handle_ai(e, delta)
	_update_bullets(delta)
	_update_mines(delta)
	_update_oils(delta)
	_update_pickups()
	_update_particles(delta)
	enemies = enemies.filter(func(e): return e.alive)
	if player.hp <= 0.0 or round_time <= 0.0:
		_end(false)
		return
	if enemies.is_empty():
		_end(true)
		return
	queue_redraw()

func _steer_car(c: Dictionary, delta: float, throttle: float, steer: float) -> void:
	var nitro = c.nitro_t > 0.0
	if c.spin > 0.0:
		c.spin -= delta
		c.ang += 9.0 * delta
		c.spd -= c.spd * 1.5 * delta
	else:
		var maxs = MAX_SPD * (1.6 if nitro else 1.0) * c.get("spd_mult", 1.0)
		var acc := ACCEL * (1.8 if nitro else 1.0)
		c.spd += throttle * acc * delta
		c.spd -= c.spd * 0.8 * delta
		c.spd = clamp(c.spd, -120.0, maxs)
		c.ang += steer * TURN * delta * clamp(abs(c.spd) / 120.0, 0.0, 1.0) * (1 if c.spd >= 0 else -1)
	if nitro:
		c.nitro_t -= delta
		if c.is_player:
			c.boost = max(0.0, c.boost - 30.0 * delta)
	var np = c.pos + Vector2(cos(c.ang), sin(c.ang)) * c.spd * delta
	np = _collide_walls(c, np)
	c.pos = np

func _collide_walls(c: Dictionary, np: Vector2) -> Vector2:
	var r := Rect2(np - Vector2(14, 10), Vector2(28, 20))
	if np.x < 20 or np.x > world_w - 20 or np.y < 20 or np.y > world_h - 20:
		c.spd *= -0.4
		return c.pos
	for o in obstacles:
		if r.intersects(o):
			c.spd *= -0.4
			return c.pos
	for e in enemies:
		if e.alive and e != c:
			if Rect2(e.pos - Vector2(14, 10), Vector2(28, 20)).intersects(r):
				c.spd *= 0.6
				return c.pos
	if not c.is_player and player.alive:
		if Rect2(player.pos - Vector2(14, 10), Vector2(28, 20)).intersects(r):
			c.spd *= 0.6
			return c.pos
	if c.is_player and player.alive:
		return np
	return np

func _update_intro(delta: float) -> void:
	intro_t += delta
	var door = player.pos + Vector2(-14, 0)
	match intro_phase:
		"walk":
			var to = door - man.pos
			if to.length() > 8.0:
				man.pos += to.normalized() * 130.0 * delta
				walk_t += delta * 10.0
				man.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
			else:
				intro_phase = "enter"
				intro_t = 0.0
		"enter":
			var k = clamp(intro_t / 0.5, 0, 1)
			man.pos = lerp(door, player.pos, k)
			man.set_pose(StickMan.IDLE)
			if k >= 1.0:
				intro = false
				intro_phase = "go"

func _handle_player(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	if Input.is_action_pressed("ui_up"):
		throttle = 1.0
	elif Input.is_action_pressed("ui_down"):
		throttle = -0.7
	if Input.is_action_pressed("ui_left"):
		steer = -1.0
	elif Input.is_action_pressed("ui_right"):
		steer = 1.0
	player.fire_cd = max(0.0, player.fire_cd - delta)
	_steer_car(player, delta, throttle, steer)
	if Input.is_action_just_pressed("ui_select") and player.boost > 20.0 and player.nitro_t <= 0.0:
		player.nitro_t = 2.0
		player.boost = max(0.0, player.boost - 20.0)
	if Input.is_action_just_pressed("ui_accept") and player.fire_cd <= 0.0 and player.ammo > 0:
		player.fire_cd = 0.35 if player.weapon == "gun" else 0.8
		player.ammo -= 1
		match player.weapon:
			"gun":
				bullets.append({"pos": player.pos + Vector2(cos(player.ang), sin(player.ang)) * 24, "vel": Vector2(cos(player.ang), sin(player.ang)) * BULLET_SPD, "owner": "player", "life": 1.4})
			"mine":
				mines.append({"pos": player.pos - Vector2(cos(player.ang), sin(player.ang)) * 26, "arm": 0.8, "owner": "player"})
			"oil":
				oils.append({"pos": player.pos - Vector2(cos(player.ang), sin(player.ang)) * 26, "owner": "player"})
		if player.ammo <= 0:
			player.weapon = ""

func _handle_ai(c: Dictionary, delta: float) -> void:
	c.fire_cd = max(0.0, c.fire_cd - delta)
	c.ram_cd = max(0.0, c.ram_cd - delta)
	var pp: Dictionary = PERSONA_PARAMS[c.persona]
	var target = c.wpt
	match c.persona:
		"agressif":
			if player.alive:
				target = player.pos
		"as":
			if player.alive and rng.randf() < 0.7:
				target = player.pos
			else:
				if c.pos.distance_to(c.wpt) < 100.0:
					c.wpt = _random_point()
		"fuyard":
			if player.alive and c.pos.distance_to(player.pos) < 340.0:
				target = c.pos + (c.pos - player.pos).normalized() * 500.0
			else:
				if c.pos.distance_to(c.wpt) < 100.0:
					c.wpt = _random_point()
		"patrouille":
			if c.pos.distance_to(c.patrol[c.patrol_idx]) < 100.0:
				c.patrol_idx = (c.patrol_idx + 1) % c.patrol.size()
			target = c.patrol[c.patrol_idx]
		_:
			if c.pos.distance_to(c.wpt) < 100.0:
				c.wpt = _random_point()
	var to = target - c.pos
	var diff := wrapf(to.angle() - c.ang, -PI, PI)
	_steer_car(c, delta, pp.throttle, clamp(diff * pp.skill, -1.0, 1.0))
	if c.weapon == "gun" and c.ammo > 0 and c.fire_cd <= 0.0 and player.alive:
		var to_p = player.pos - c.pos
		if to_p.length() < pp.fire_range and abs(wrapf(to_p.angle() - c.ang, -PI, PI)) < pp.fire_angle:
			c.fire_cd = pp.fire_cd
			c.ammo -= 1
			bullets.append({"pos": c.pos + Vector2(cos(c.ang), sin(c.ang)) * 24, "vel": Vector2(cos(c.ang), sin(c.ang)) * BULLET_SPD, "owner": "enemy", "life": 1.4})
			if c.ammo <= 0:
				c.weapon = ""
	if c.persona == "agressif" and player.alive and c.ram_cd <= 0.0 and c.pos.distance_to(player.pos) < 28.0 and abs(c.spd) > 140.0:
		c.ram_cd = 0.8
		_damage(player, 8.0, (player.pos - c.pos).normalized() * 200)

func _update_bullets(delta: float) -> void:
	for b in bullets:
		b.pos += b.vel * delta
		b.life -= delta
		if b.pos.x < 0 or b.pos.x > world_w or b.pos.y < 0 or b.pos.y > world_h:
			b.life = 0.0
		if b.life <= 0.0:
			continue
		var targets: Array = enemies if b.owner == "player" else [player]
		for c in targets:
			if c.alive and b.pos.distance_to(c.pos) < 20.0:
				_damage(c, 12.0, b.vel * 0.3)
				b.life = 0.0
				if b.owner == "player":
					GameManager.add_score(10)
				break
	bullets = bullets.filter(func(b): return b.life > 0.0)

func _update_mines(delta: float) -> void:
	for m in mines:
		m.arm -= delta
		if m.arm > 0.0:
			continue
		var targets: Array = enemies + [player]
		for c in targets:
			if c.alive and m.pos.distance_to(c.pos) < 42.0:
				_explode(m.pos, 95.0, 45.0, m.owner)
				m.arm = 999.0
				break
	mines = mines.filter(func(m): return m.arm < 900.0)

func _explode(at: Vector2, radius: float, dmg: float, owner: String) -> void:
	shake = 10.0
	if owner == "player":
		GameManager.add_score(30)
	for i in 16:
		particles.append({"pos": at, "vel": Vector2(cos(i * TAU / 16), sin(i * TAU / 16)) * rng.randf_range(80, 320), "life": rng.randf_range(0.3, 0.7)})
	var targets: Array = enemies + [player]
	for c in targets:
		if not c.alive:
			continue
		var d := at.distance_to(c.pos)
		if d < radius:
			_damage(c, dmg * (1.0 - d / radius * 0.6), (c.pos - at).normalized() * 260)

func _update_oils(delta: float) -> void:
	var all := enemies + [player]
	for o in oils:
		for c in all:
			if c.alive and c.spin <= 0.0 and o.pos.distance_to(c.pos) < 26.0 and abs(c.spd) > 80.0:
				c.spin = 1.3
				oils = oils.filter(func(x): return x != o)
				break

func _update_pickups() -> void:
	var all := enemies + [player]
	for p in pickups:
		for c in all:
			if c.alive and p.pos.distance_to(c.pos) < 22.0:
				_apply_pickup(c, p.type)
				p.taken = true
				break
	pickups = pickups.filter(func(p): return not p.get("taken", false))

func _apply_pickup(c: Dictionary, t: String) -> void:
	match t:
		"gun":
			c.weapon = "gun"
			c.ammo = 5
		"mine":
			c.weapon = "mine"
			c.ammo = 2
		"oil":
			c.weapon = "oil"
			c.ammo = 2
		"nitro":
			c.boost = min(100.0, c.boost + 50.0)
	if c.is_player:
		GameManager.add_score(5)

func _damage(c: Dictionary, dmg: float, knock: Vector2) -> void:
	c.hp -= dmg
	c.pos += knock * 0.4
	shake = max(shake, 4.0)
	if not c.is_player:
		GameManager.add_score(5)
	if c.hp <= 0.0 and c.alive:
		c.alive = false
		_explode(c.pos, 80.0, 0.0, "none")
		if not c.is_player:
			GameManager.add_score(200)

func _update_particles(delta: float) -> void:
	for p in particles:
		p.vel *= (1.0 - 2.0 * delta)
		p.pos += p.vel * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 5)
		level_won.emit()
	else:
		level_lost.emit()

func _draw_car(c: Dictionary, off: Vector2) -> void:
	var p: Vector2 = c.pos + off
	var col: Color = c.col
	draw_circle(p + Vector2(0, 2), 13, Color(0, 0, 0, 0.35))
	var corners := [Vector2(16, -9), Vector2(16, 9), Vector2(-16, 9), Vector2(-16, -9)]
	var pts := PackedVector2Array()
	for cr in corners:
		pts.append(p + cr.rotated(c.ang))
	draw_colored_polygon(pts, col)
	var line_pts := PackedVector2Array()
	for cr in corners:
		line_pts.append(p + cr.rotated(c.ang))
	line_pts.append(line_pts[0])
	draw_polyline(line_pts, Color(0, 0, 0, 0.6), 2.0)
	draw_line(p, p + Vector2(cos(c.ang), sin(c.ang)) * 16, Color(0.2, 0.2, 0.3), 6.0)
	draw_circle(p, 5, Color(1, 0.9, 0.6))
	if c.spin > 0.0:
		draw_arc(p, 18, 0, TAU, 20, Color("66ccff"), 2.0)
	if not c.is_player and c.get("persona", "") != "":
		draw_string(ThemeDB.fallback_font, p + Vector2(-8, -22), PERSONA_TAG.get(c.persona, "?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var off := -_cam()
	if shake > 0.0:
		off += Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.12, 0.13, 0.15))
	for x in range(0, int(world_w), 48):
		var sx := x + off.x
		if sx < -2 or sx > PW + 2:
			continue
		draw_line(Vector2(sx, 0), Vector2(sx, PH), Color(1, 1, 1, 0.04), 1.0)
	for y in range(0, int(world_h), 48):
		var sy := y + off.y
		if sy < -2 or sy > PH + 2:
			continue
		draw_line(Vector2(0, sy), Vector2(PW, sy), Color(1, 1, 1, 0.04), 1.0)
	draw_rect(Rect2(off.x, off.y, world_w, 18), wall_col)
	draw_rect(Rect2(off.x, world_h + off.y - 18, world_w, 18), wall_col)
	draw_rect(Rect2(off.x, off.y, 18, world_h), wall_col)
	draw_rect(Rect2(world_w + off.x - 18, off.y, 18, world_h), wall_col)
	for o in obstacles:
		var r := Rect2(o.position + off, o.size)
		if r.end.x < 0 or r.position.x > PW or r.end.y < 0 or r.position.y > PH:
			continue
		draw_rect(r, Color(0.3, 0.3, 0.36))
		draw_rect(r, wall_col, false, 2.0)
	for p in pickups:
		var pc = p.pos + off
		if pc.x < -20 or pc.x > PW + 20 or pc.y < -20 or pc.y > PH + 20:
			continue
		draw_circle(pc, 12, Color(0, 0, 0, 0.4))
		match p.type:
			"gun":
				draw_rect(Rect2(pc.x - 8, pc.y - 3, 16, 6), Color(0.7, 0.7, 0.75))
				draw_rect(Rect2(pc.x + 2, pc.y - 1, 8, 3), Color(0.4, 0.4, 0.45))
			"mine":
				draw_circle(pc, 9, Color(0.15, 0.15, 0.18))
				draw_arc(pc, 9, 0, TAU, 16, Color("ff5555"), 2.0)
			"oil":
				draw_circle(pc, 9, Color(0.05, 0.05, 0.08))
				draw_arc(pc, 5, 0, TAU, 12, Color("8888cc"), 2.0)
			"nitro":
				draw_colored_polygon(PackedVector2Array([pc + Vector2(0, -10), pc + Vector2(8, 8), pc + Vector2(-8, 8)]), Color("44ddff"))
	for o in oils:
		var oc = o.pos + off
		draw_circle(oc, 16, Color(0.05, 0.05, 0.1, 0.8))
		draw_arc(oc, 16, 0, TAU, 20, Color("6666aa"), 2.0)
	for m in mines:
		var mc = m.pos + off
		draw_circle(mc, 8, Color(0.12, 0.12, 0.14))
		if m.arm <= 0.0 and int(-m.arm * 10) % 2 == 0:
			draw_circle(mc, 4, Color("ff3333"))
	for b in bullets:
		draw_circle(b.pos + off, 4, Color("ffee66"))
	for p in particles:
		draw_circle(p.pos + off, 3, Color("ffaa44", clamp(p.life * 2, 0, 1)))
	for e in enemies:
		if e.alive:
			_draw_car(e, off)
	if player.alive:
		_draw_car(player, off)
	if intro:
		var mp := man.pos + off
		draw_circle(mp + Vector2(0, 22), 14, Color(0, 0, 0, 0.35))
		man.draw_on(self, player_col)
		var msg := "À la voiture ! / To the car!" if intro_phase == "walk" else "C'est parti ! / Let's go!"
		draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 120, 120), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("66ffcc"))
	draw_rect(Rect2(24, 24, 220, 14), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(24, 24, 220 * clamp(player.hp / player.max_hp, 0, 1), 14), player_col)
	draw_rect(Rect2(24, 44, 220, 10), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(24, 44, 220 * player.boost / 100.0, 10), Color("44ddff"))
	var wtext := "—"
	if player.weapon == "gun":
		wtext = "MITRAILLETTE x%d / GUN x%d" % player.ammo
	elif player.weapon == "mine":
		wtext = "MINES x%d" % player.ammo
	elif player.weapon == "oil":
		wtext = "HUILE x%d / OIL x%d" % player.ammo
	draw_string(ThemeDB.fallback_font, Vector2(24, 76), wtext, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(24, 98), "Ennemis / Foes: %d" % enemies.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 120, 34), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, pellet_col)
	var hint := "↑/↓ avancer · ←/→ tourner · Entrée: arme · Shift: nitro" if SaveSystem.lang == "fr" else "↑/↓ drive · ←/→ steer · Enter: weapon · Shift: nitro"
	draw_string(ThemeDB.fallback_font, Vector2(24, PH - 26), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	var mm_w := 180.0
	var mm_h := mm_w * world_h / world_w
	var mm_x := PW - mm_w - 20.0
	var mm_y := 50.0
	draw_rect(Rect2(mm_x, mm_y, mm_w, mm_h), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(mm_x, mm_y, mm_w, mm_h), wall_col, false, 1.5)
	for p in pickups:
		draw_circle(Vector2(mm_x + p.pos.x / world_w * mm_w, mm_y + p.pos.y / world_h * mm_h), 2, Color("66ffcc"))
	for e in enemies:
		if e.alive:
			draw_circle(Vector2(mm_x + e.pos.x / world_w * mm_w, mm_y + e.pos.y / world_h * mm_h), 3, Color("ff5555"))
	draw_circle(Vector2(mm_x + player.pos.x / world_w * mm_w, mm_y + player.pos.y / world_h * mm_h), 3.5, player_col)
