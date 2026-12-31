extends StyleBase
## Beat'em all à la Double Dragon / Final Fight : trois vagues, l'écran avance, armes, caisses, poulet et chef.

const Fighter := preload("res://styles/fighting/fighter.gd")
const INFO := {
	"title": "Beat'em All",
	"fr": "Flèches : bouger  Espace : poing/arme  Maj : pied/lancer  X : sauter",
	"en": "Arrows: move  Space: punch/weapon  Shift: kick/throw  X: jump",
	"goal_fr": "Nettoie les trois rues et bats le chef. Casse les caisses : arme ou poulet !",
	"goal_en": "Clear the three streets and beat the boss. Break crates for a weapon or food!",
}
const PW := 960.0
const PH := 540.0
const TOP := 320.0
const BOT := 520.0
const STREET := 760.0        # avance de l'écran entre deux vagues
const WAVES := 3
const SPEED := Vector2(230, 150)
const SIZE := 1.25
const DEPTH := 24.0          # écart de profondeur toléré pour toucher
const REACH := {"punch": 70.0, "kick": 86.0}
const DMG := {"punch": 10.0, "kick": 14.0}
const WEAPONS := {
	"pipe": {"dmg": 20.0, "hits": 5, "color": "cccccc"},
	"bat": {"dmg": 24.0, "hits": 4, "color": "cc9955"},
	"bottle": {"dmg": 16.0, "hits": 3, "color": "66cc66"},
}

var player := Fighter.new()
var player_hp := 100.0
var player_max_hp := 100.0
var invuln := 0.0
var combo := 0
var combo_t := 0.0
var held := ""
var held_hits := 0

var foes: Array = []         # {m, hp, max, cd, speed, dmg, boss, dead, side}
var crates: Array = []       # {pos, hp, loot}
var items: Array = []        # {pos, type}
var thrown: Array = []       # {pos, dir, type, ground}
var bits: Array = []
var sparks: Array = []

var wave := 0
var to_spawn := 0
var total := 10
var beaten := 0
var spawn_t := 0.0
var cam := 0.0
var cam_goal := 0.0
var round_time := 120.0
var finished := false
var clock := 0.0
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 777
	palette = data.params.get("palette", {})
	player_max_hp = data.params.get("beatnup_hp", 100.0)
	player_hp = player_max_hp
	total = mini(12, data.params.get("beatnup_enemies", 10))
	round_time = data.params.get("beatnup_time", 120.0)
	player.reset(Vector2(200, 430), 1)
	player.size = SIZE
	var keys := WEAPONS.keys()
	for i in WAVES:
		for k in 2:
			var loot: String = "food" if k == 1 else keys[rng.randi_range(0, keys.size() - 1)]
			crates.append({"pos": Vector2(i * STREET + rng.randf_range(300, 420) + k * 330.0, rng.randf_range(TOP + 30, BOT - 20)), "hp": 20.0, "loot": loot})
	to_spawn = _wave_size(0)
	spawn_t = 0.3

func _wave_size(w: int) -> int:
	return total / WAVES + (1 if w >= WAVES - total % WAVES else 0)

func _physics_process(delta: float) -> void:
	clock += delta
	queue_redraw()
	for list in [bits, sparks]:
		for b in list:
			b.t -= delta
			if b.has("vel"):
				b.vel.y += 900.0 * delta
				b.pos += b.vel * delta
	bits = bits.filter(func(b): return b.t > 0.0)
	sparks = sparks.filter(func(b): return b.t > 0.0)
	if finished:
		player.update(delta)
		return
	round_time -= delta
	invuln = maxf(0.0, invuln - delta)
	combo_t -= delta
	if combo_t <= 0.0:
		combo = 0
	_waves(delta)
	_handle_player(delta)
	_handle_foes(delta)
	_handle_thrown(delta)
	if player_hp <= 0.0 or round_time <= 0.0:
		_end(false)

func _alive() -> int:
	return foes.filter(func(e): return e.hp > 0.0).size()

func _waves(delta: float) -> void:
	if to_spawn > 0:
		spawn_t -= delta
		if spawn_t <= 0.0 and _alive() < 3:
			spawn_t = rng.randf_range(0.5, 1.2)
			_spawn()
	elif _alive() == 0 and cam_goal == cam:
		if wave == WAVES - 1:
			_end(true)
			return
		cam_goal = cam + STREET
	if cam_goal > cam:
		# l'écran suit le joueur jusqu'à la rue suivante, qui déclenche la vague
		cam = clampf(player.feet.x - 420.0, cam, cam_goal)
		if cam >= cam_goal - 1.0:
			cam = cam_goal
			wave += 1
			to_spawn = _wave_size(wave)
			spawn_t = 0.4

func _spawn() -> void:
	to_spawn -= 1
	var boss := wave == WAVES - 1 and to_spawn == 0
	var m := Fighter.new()
	var left := rng.randf() < 0.4
	m.reset(Vector2(cam + (-40.0 if left else PW + 40.0), rng.randf_range(TOP + 20, BOT)), 1 if left else -1)
	m.size = SIZE * (1.35 if boss else 1.0)
	m.slow = 1.5
	var hp := 80.0 if boss else rng.randf_range(26.0, 40.0)
	foes.append({"m": m, "hp": hp, "max": hp, "cd": rng.randf_range(0.3, 0.8), "speed": rng.randf_range(100, 145), "dmg": 14.0 if boss else rng.randf_range(6.0, 9.0), "boss": boss, "dead": 0.0, "side": 1.0 if rng.randf() < 0.5 else -1.0})

func _blocked(m: Fighter, p: Vector2) -> bool:
	if m != player:
		return false
	for c in crates:
		if absf(p.x - c.pos.x) < 44.0 and absf(p.y - c.pos.y) < 16.0:
			return true
	return false

## Déplacement en profondeur ; seul le joueur est arrêté par les caisses, pour que la bagarre ne se bloque jamais.
func _walk(m: Fighter, dir: Vector2, speed: Vector2, delta: float, jump: bool, face_x: float) -> String:
	if m.is_free() and dir.y != 0.0:
		var g := clampf(m.ground + dir.y * speed.y * delta, TOP, BOT)
		if not _blocked(m, Vector2(m.feet.x, g)) or _blocked(m, Vector2(m.feet.x, m.ground)):
			m.feet.y += g - m.ground
			m.ground = g
	var old_x := m.feet.x
	var was_in := _blocked(m, Vector2(old_x, m.ground))
	var hit: String = m.step(delta, dir.x, speed.x, jump, face_x)
	if m.is_free() and dir.x == 0.0 and dir.y != 0.0 and m.current_anim != "walk":
		m.current_anim = ""
		m.play("walk", false)
	if not was_in and _blocked(m, Vector2(m.feet.x, m.ground)) and m.grounded():
		m.feet.x = old_x
		m.pos.x = old_x
	return hit

func _handle_player(delta: float) -> void:
	player.min_x = cam + 40.0
	player.max_x = cam + PW - 40.0
	if Input.is_action_just_pressed("ui_accept"):
		player.strike("punch")
	elif Input.is_action_just_pressed("btn_c"):
		if held != "" and player.is_free():
			player.strike("punch")
			player.move_t = 0.15
			thrown.append({"pos": player.feet - Vector2(-player.facing * 30, 60), "dir": player.facing, "type": held, "ground": player.ground})
			held = ""
		else:
			player.strike("kick")
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	var face: float = player.feet.x + (dir.x if dir.x != 0.0 else float(player.facing))
	var m := _walk(player, dir, SPEED, delta, Input.is_action_just_pressed("btn_b"), face)
	if m != "":
		_player_hits(m)
	for it in items:
		if absf(it.pos.x - player.feet.x) < 34.0 and absf(it.pos.y - player.ground) < 22.0:
			if it.type == "food":
				it.taken = true
				player_hp = minf(player_max_hp, player_hp + 35.0)
				GameManager.add_score(10)
			elif held == "":
				it.taken = true
				held = it.type
				held_hits = WEAPONS[held].hits
	items = items.filter(func(it): return not it.get("taken", false))

func _in_reach(m: Fighter, x: float, ground: float, reach: float) -> bool:
	var dx := (x - m.feet.x) * m.facing
	return dx > -15.0 and dx < reach and absf(ground - m.ground) < DEPTH

func _player_hits(m: String) -> void:
	var armed := held != "" and m == "punch"
	var reach: float = 100.0 if armed else REACH[m]
	var dmg: float = WEAPONS[held].dmg if armed else DMG[m]
	var touched := false
	for e in foes:
		if e.hp > 0.0 and not e.m.down and _in_reach(player, e.m.feet.x, e.m.ground, reach):
			touched = true
			_hurt_foe(e, dmg, armed or m == "kick" or combo >= 2 or not player.grounded(), player.facing)
	for c in crates:
		if _in_reach(player, c.pos.x, c.pos.y, reach + 30.0):
			touched = true
			_hit_crate(c, dmg)
	crates = crates.filter(func(c): return c.hp > 0.0)
	if touched:
		combo = (combo + 1) % 3
		combo_t = 0.9
		if armed:
			held_hits -= 1
			if held_hits <= 0:
				held = ""

func _hit_crate(c: Dictionary, dmg: float) -> void:
	c.hp -= dmg
	sparks.append({"pos": c.pos - Vector2(0, 30), "t": 0.2, "col": Color.WHITE})
	if c.hp <= 0.0:
		GameManager.add_score(5)
		items.append({"pos": c.pos, "type": c.loot})
		for i in 8:
			bits.append({"pos": c.pos - Vector2(0, 25), "vel": Vector2(rng.randf_range(-160, 160), rng.randf_range(-300, -80)), "t": rng.randf_range(0.4, 0.7)})

func _hurt_foe(e: Dictionary, dmg: float, fall: bool, dir: int) -> void:
	e.hp -= dmg
	sparks.append({"pos": e.m.feet - Vector2(dir * 10, 75), "t": 0.2, "col": Color("ffee66")})
	if e.hp <= 0.0:
		e.m.hurt(0.0, 1.0, 0.0)
		e.m.knock_down(5.0, dir * 260.0)
		e.dead = 1.1
		beaten += 1
		GameManager.add_score(100 if e.boss else 20)
	elif fall:
		e.m.hurt(0.0, 1.0, 0.0)
		e.m.knock_down(0.9, dir * 240.0)
		e.cd = 0.4
	else:
		e.m.hurt(0.0, 0.4, dir * 90.0)
		e.cd = maxf(e.cd, 0.25)

## Deux ennemis au plus viennent au contact ; les autres tournent à distance.
func _handle_foes(delta: float) -> void:
	var near := foes.filter(func(e): return e.hp > 0.0)
	near.sort_custom(func(a, b): return a.m.feet.distance_squared_to(player.feet) < b.m.feet.distance_squared_to(player.feet))
	for e in foes:
		var m: Fighter = e.m
		m.min_x = cam - 40.0
		m.max_x = cam + PW + 40.0
		if e.hp <= 0.0:
			e.dead -= delta
			m.step(delta, 0.0, 0.0, false, player.feet.x)
			continue
		e.cd -= delta
		var bold := near.find(e) < 2
		var side := signf(m.feet.x - player.feet.x)
		if side == 0.0:
			side = e.side
		var goal := Vector2(player.feet.x + side * (58.0 if bold else 230.0), player.ground + (0.0 if bold else e.side * 60.0))
		var to := goal - Vector2(m.feet.x, m.ground)
		var dir := Vector2(signf(to.x) if absf(to.x) > 8.0 else 0.0, signf(to.y) if absf(to.y) > 5.0 else 0.0)
		if bold and m.is_free() and e.cd <= 0.0 and _in_reach(m, player.feet.x, player.ground, 68.0):
			m.strike("kick" if rng.randf() < 0.35 else "punch")
			e.cd = rng.randf_range(0.5, 1.0)
		var hit := _walk(m, dir, Vector2(e.speed, e.speed * 0.7), delta, false, player.feet.x)
		if hit != "" and invuln <= 0.0 and player.feet.y > player.ground - 40.0 and _in_reach(m, player.feet.x, player.ground, REACH[hit] * m.size / SIZE):
			player_hp -= e.dmg
			invuln = 0.6
			combo = 0
			player.hurt(0.0, 0.25, m.facing * 120.0)
			sparks.append({"pos": player.feet - Vector2(0, 75), "t": 0.2, "col": Color("ff5555")})
	foes = foes.filter(func(e): return e.hp > 0.0 or e.dead > 0.0)

func _handle_thrown(delta: float) -> void:
	for t in thrown:
		t.pos.x += t.dir * 560.0 * delta
		for e in foes:
			if e.hp > 0.0 and not t.get("dead", false) and absf(e.m.feet.x - t.pos.x) < 26.0 and absf(e.m.ground - t.ground) < DEPTH + 6.0:
				t.dead = true
				_hurt_foe(e, WEAPONS[t.type].dmg + 6.0, true, t.dir)
		for c in crates:
			if not t.get("dead", false) and absf(c.pos.x - t.pos.x) < 34.0 and absf(c.pos.y - t.ground) < DEPTH:
				t.dead = true
				_hit_crate(c, 40.0)
	crates = crates.filter(func(c): return c.hp > 0.0)
	thrown = thrown.filter(func(t): return not t.get("dead", false) and absf(t.pos.x - cam - PW / 2) < PW / 2 + 40.0)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		player.set_pose(StickMan.WIN)
		GameManager.add_score(200)
		level_won.emit()
	else:
		player.start_ragdoll(player.ground, Vector2(-120, -240))
		level_lost.emit()

func _draw_weapon(p: Vector2, rot: float, type: String) -> void:
	var col := Color(WEAPONS[type].color)
	var d := Vector2.from_angle(rot)
	match type:
		"pipe":
			draw_line(p, p + d * 46, col, 7.0)
		"bat":
			draw_line(p, p + d * 20, col.darkened(0.3), 6.0)
			draw_line(p + d * 20, p + d * 50, col, 11.0)
		"bottle":
			draw_line(p, p + d * 12, col.darkened(0.2), 6.0)
			draw_line(p + d * 12, p + d * 32, col, 14.0)

func _draw_crate(c: Dictionary) -> void:
	var r := Rect2(c.pos.x - 30, c.pos.y - 52, 60, 56)
	draw_rect(r, Color("a06a34"))
	draw_rect(r, Color("5a3818"), false, 4.0)
	draw_line(r.position, r.end, Color("5a3818"), 4.0)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), Color("5a3818"), 4.0)

func _draw_item(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	draw_circle(p, 22, Color(1, 1, 0.5, 0.25 + 0.15 * sin(clock * 6.0)))
	if it.type == "food":
		draw_circle(p + Vector2(-4, -10), 13, Color("cc7733"))
		draw_line(p + Vector2(6, -14), p + Vector2(20, -22), Color("ffeecc"), 6.0)
	else:
		_draw_weapon(p + Vector2(-20, -8), 0.0, it.type)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg.lightened(0.1))
	draw_set_transform(Vector2(-cam, 0))
	# façades, trottoir et rue
	var span := STREET * (WAVES - 1) + PW
	for i in int(span / 150.0) + 1:
		var c := bg.lightened(0.18 + 0.05 * (i % 3))
		draw_rect(Rect2(i * 150, 90 + (i * 37) % 50, 146, 200), c)
		draw_rect(Rect2(i * 150 + 20, 200, 40, 90), bg.darkened(0.3))
		draw_rect(Rect2(i * 150 + 80, 160, 46, 50), Color(1.0, 0.85, 0.4, 0.5) if i % 2 == 0 else bg.darkened(0.2))
	draw_rect(Rect2(0, 290, span, 250), Color("4a4a58"))
	draw_rect(Rect2(0, 286, span, 6), wall_col)
	for i in int(span / 90.0) + 1:
		draw_line(Vector2(i * 90 + 30, 292), Vector2(i * 90, 540), Color("40404c"), 2.0)
	var order: Array = [{"y": player.ground, "k": 0}]
	for e in foes:
		order.append({"y": e.m.ground, "k": 1, "o": e})
	for c in crates:
		order.append({"y": c.pos.y, "k": 2, "o": c})
	for it in items:
		order.append({"y": it.pos.y - 5.0, "k": 3, "o": it})
	order.sort_custom(func(a, b): return a.y < b.y)
	for o in order:
		match o.k:
			0:
				if invuln <= 0.0 or fmod(clock, 0.16) < 0.1 or finished:
					player.paint(self, player_col, Vector2(cam, 0))
				if held != "" and not player.ragdoll:
					var rot := (-0.2 if player.move == "punch" else -1.2)
					_draw_weapon(player.hand(), rot if player.facing > 0 else PI - rot, held)
			1:
				if o.o.dead > 0.0 and fmod(clock, 0.12) < 0.05:
					continue
				o.o.m.paint(self, Color("cc55ff") if o.o.boss else Color("ff5566"), Vector2(cam, 0))
				if o.o.hp > 0.0:
					var top: Vector2 = o.o.m.feet - Vector2(26, 108 * o.o.m.size)
					draw_rect(Rect2(top, Vector2(52, 7)), Color.BLACK)
					draw_rect(Rect2(top + Vector2(1, 1), Vector2(50 * o.o.hp / o.o.max, 5)), Color("ff5566"))
			2:
				_draw_crate(o.o)
			3:
				_draw_item(o.o)
	for t in thrown:
		_draw_weapon(t.pos, clock * 18.0, t.type)
	for b in bits:
		draw_rect(Rect2(b.pos, Vector2(8, 8)), Color("a06a34"))
	for s in sparks:
		for i in 8:
			var d := Vector2.from_angle(i * TAU / 8.0)
			draw_line(s.pos + d * 6, s.pos + d * (32 - s.t * 90.0), s.col, 4.0)
	draw_set_transform(Vector2.ZERO)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(37, 21, 306, 24), Color.WHITE)
	draw_rect(Rect2(40, 24, 300, 18), Color("441111"))
	draw_rect(Rect2(40, 24, 300 * clampf(player_hp / player_max_hp, 0, 1), 18), player_col)
	draw_string(font, Vector2(40, 66), ("Ennemis : %d" if fr else "Foes: %d") % (total - beaten), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_string(font, Vector2(400, 44), ("RUE %d/%d" if fr else "STREET %d/%d") % [wave + 1, WAVES], HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color.WHITE)
	draw_string(font, Vector2(760, 46), "%d" % ceili(maxf(0.0, round_time)), HORIZONTAL_ALIGNMENT_RIGHT, 160, 24, Color.WHITE)
	if held != "":
		_draw_weapon(Vector2(250, 60), 0.0, held)
		draw_string(font, Vector2(310, 68), "x%d" % held_hits, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	if cam_goal > cam and fmod(clock, 0.6) < 0.4:
		draw_string_outline(font, Vector2(740, 200), "GO >>", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 10, Color.BLACK)
		draw_string(font, Vector2(740, 200), "GO >>", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("ffdd44"))
