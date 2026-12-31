extends StyleBase
## Beat'em all à la Double Dragon / Final Fight : trois vagues, l'écran avance, armes, caisses, poulet et chef.

const Fighter := preload("res://styles/fighting/fighter.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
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
var fx := Fx.new()
var queued := ""          # touche pressée pendant l'arrêt sur image
var freeze := 0.0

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
	player.gi = Color("2f7ae0")
	player.belt = Color("ffd23b")
	var keys := WEAPONS.keys()
	for i in WAVES:
		for k in 2:
			var loot: String = "food" if k == 1 else keys[rng.randi_range(0, keys.size() - 1)]
			crates.append({"pos": Vector2(i * STREET + rng.randf_range(300, 420) + k * 330.0, rng.randf_range(TOP + 30, BOT - 20)), "hp": 20.0, "loot": loot})
	to_spawn = _wave_size(0)
	spawn_t = 0.3

func _wave_size(w: int) -> int:
	return total / WAVES + (1 if w >= WAVES - total % WAVES else 0)

func _tapped(action: String) -> bool:
	if Input.is_action_just_pressed(action) or queued == action:
		queued = ""
		return true
	return false

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	queue_redraw()
	freeze -= delta
	if freeze > 0.0 and not finished:
		for a in ["btn_b", "btn_c", "ui_accept"]:
			if Input.is_action_just_pressed(a):
				queued = a
		return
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
	var look := 3 if boss else (to_spawn + wave) % 3
	m.gi = Color(["7a2f8a", "3a3f4a", "b8462f", "2a2030"][look])
	m.belt = Color(["f4e9d0", "ff5566", "2a2030", "ffd23b"][look])
	m.band = Color(0, 0, 0, 0) if look != 1 else Color("ffd23b")
	var hp := 80.0 if boss else rng.randf_range(26.0, 40.0)
	foes.append({"m": m, "hp": hp, "max": hp, "cd": rng.randf_range(0.3, 0.8), "speed": rng.randf_range(100, 145), "dmg": 14.0 if boss else rng.randf_range(6.0, 9.0), "boss": boss, "look": look, "dead": 0.0, "side": 1.0 if rng.randf() < 0.5 else -1.0})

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
	if _tapped("ui_accept"):
		if player.strike("punch"):
			Snd.play(self, "swish")
	elif _tapped("btn_c"):
		if held != "" and player.is_free():
			player.strike("punch")
			player.move_t = 0.15
			thrown.append({"pos": player.feet - Vector2(-player.facing * 30, 60), "dir": player.facing, "type": held, "ground": player.ground})
			held = ""
		else:
			if player.strike("kick"):
				Snd.play(self, "swish", 0.8)
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	var face: float = player.feet.x + (dir.x if dir.x != 0.0 else float(player.facing))
	var m := _walk(player, dir, SPEED, delta, _tapped("btn_b"), face)
	if m != "":
		_player_hits(m)
	for it in items:
		if absf(it.pos.x - player.feet.x) < 34.0 and absf(it.pos.y - player.ground) < 22.0:
			if it.type == "food":
				it.taken = true
				player_hp = minf(player_max_hp, player_hp + 35.0)
				GameManager.add_score(10)
				Snd.play(self, "coin")
				fx.popup(it.pos - Vector2(0, 60), "+35", Color("8df59a"), 20)
			elif held == "":
				it.taken = true
				held = it.type
				held_hits = WEAPONS[held].hits
				Snd.play(self, "good")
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
	sparks.append({"pos": c.pos - Vector2(0, 30), "t": 0.2, "col": Color("ffd98a")})
	Snd.play(self, "hit", 0.7)
	if c.hp <= 0.0:
		GameManager.add_score(5)
		items.append({"pos": c.pos, "type": c.loot})
		for i in 8:
			bits.append({"pos": c.pos - Vector2(0, 25), "vel": Vector2(rng.randf_range(-160, 160), rng.randf_range(-300, -80)), "t": rng.randf_range(0.4, 0.7)})

func _hurt_foe(e: Dictionary, dmg: float, fall: bool, dir: int) -> void:
	e.hp -= dmg
	sparks.append({"pos": e.m.feet - Vector2(dir * 10, 75), "t": 0.2, "col": Color("ffb03a")})
	fx.burst(sparks.back().pos, Color("fff0a0"), 8, 260.0, 4.0)
	fx.shake(8.0 if fall or e.hp <= 0.0 else 3.0)
	freeze = 0.09 if fall or e.hp <= 0.0 else 0.04
	Snd.play(self, "big" if e.hp <= 0.0 else "hit", 1.2 if e.hp <= 0.0 else 1.0)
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
			fx.shake(6.0)
			Snd.play(self, "hurt")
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
			Deco.limb(self, [p, p + d * 46], col, 6.0)
			draw_line(p + d * 4 + d.orthogonal() * 1.5, p + d * 44 + d.orthogonal() * 1.5, Color.WHITE, 2.0)
			Deco.limb(self, [p + d * 38, p + d * 46], col.darkened(0.3), 10.0)
		"bat":
			var n := d.orthogonal()
			Deco.shape(self, PackedVector2Array([p - n * 3, p + n * 3, p + d * 24 + n * 4, p + d * 50 + n * 7, p + d * 56, p + d * 50 - n * 7, p + d * 24 - n * 4]), col, Deco.INK, 2.5)
			draw_line(p, p + d * 14, Color("d8402f"), 6.0)
		"bottle":
			Deco.limb(self, [p, p + d * 14], col.darkened(0.1), 6.0)
			Deco.limb(self, [p + d * 16, p + d * 32], col, 13.0)
			draw_line(p + d * 18 + d.orthogonal() * 3, p + d * 32 + d.orthogonal() * 3, Color(1, 1, 1, 0.6), 3.0)

func _draw_crate(c: Dictionary) -> void:
	var p: Vector2 = c.pos
	draw_colored_polygon(Deco.oval(p + Vector2(4, 4), Vector2(42, 9)), Color(0, 0, 0, 0.35))
	Deco.shape(self, PackedVector2Array([p + Vector2(-30, -52), p + Vector2(-20, -66), p + Vector2(40, -66), p + Vector2(30, -52)]), Color("d8a05a"))
	Deco.shape(self, PackedVector2Array([p + Vector2(30, -52), p + Vector2(40, -66), p + Vector2(40, -10), p + Vector2(30, 4)]), Color("8a5228"))
	Deco.box(self, Rect2(p.x - 30, p.y - 52, 60, 56), Color("b87838"), 2)
	for i in 3:
		draw_line(p + Vector2(-26, -36 + i * 14), p + Vector2(26, -36 + i * 14), Color("8a5228"), 2.0)
	draw_line(p + Vector2(-25, -47), p + Vector2(25, -1), Color("7a4520"), 8.0)
	draw_line(p + Vector2(-25, -47), p + Vector2(25, -1), Color("d8a05a"), 4.0)
	Deco.box(self, Rect2(p.x - 30, p.y - 52, 60, 56), Color(0, 0, 0, 0), 2, Color("d8a05a"), 5)

func _draw_item(it: Dictionary) -> void:
	var p: Vector2 = it.pos + Vector2(0, -8 + sin(clock * 4.0) * 3.0)
	Deco.glow(self, p, 46, Color(1, 0.9, 0.4, 0.6))
	if it.type == "food":
		Deco.limb(self, [p + Vector2(8, -6), p + Vector2(26, -18)], Color("fff4e0"), 6.0)
		Deco.ball(self, p + Vector2(28, -21), Vector2(5, 5), Color("fff4e0"))
		Deco.ball(self, p + Vector2(-5, 0), Vector2(21, 15), Color("d8782a"), Deco.INK, 3.0, -0.3)
	else:
		_draw_weapon(p + Vector2(-22, 0), -0.25, it.type)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_sky()
	var view := Vector2(-cam, 0) + fx.offset
	draw_set_transform(view)
	_draw_street()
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
					player.paint(self, Color(palette.get("player", "ffee00")), -view)
				if held != "" and not player.ragdoll:
					var rot := (-0.2 if player.move == "punch" else -1.2)
					_draw_weapon(player.hand(), rot if player.facing > 0 else PI - rot, held)
			1:
				if o.o.dead > 0.0 and fmod(clock, 0.12) < 0.05:
					continue
				o.o.m.paint(self, Color(["f0a070", "c98a5a", "ffb98a", "d8906a"][o.o.look]), -view)
				_draw_look(o.o)
				if o.o.hp > 0.0:
					var top: Vector2 = o.o.m.feet - Vector2(26, 116 * o.o.m.size)
					UiTheme.bar(self, Rect2(top, Vector2(52, 8)), o.o.hp / o.o.max, Color("ff5566"))
			2:
				_draw_crate(o.o)
			3:
				_draw_item(o.o)
	for t in thrown:
		_draw_weapon(t.pos, clock * 18.0, t.type)
	for b in bits:
		draw_colored_polygon(Deco.oval(b.pos, Vector2(9, 4), b.t * 14.0, 4), Color("b87838"))
	for s in sparks:
		Deco.impact(self, s.pos, 34.0, s.t / 0.2, s.col)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, Vector2(-cam, 0))
	_draw_hud()

## Ce qui distingue chaque voyou : crête, bandeau, casquette ; le chef a des lunettes et des clous.
func _draw_look(e: Dictionary) -> void:
	var m: Fighter = e.m
	if m.down:
		return
	var h := m.head()
	var k := m.size
	var d := float(m.facing)
	match int(e.look):
		0:
			Deco.shape(self, PackedVector2Array([h + Vector2(-9 * d, -5) * k, h + Vector2(-13 * d, -17) * k, h + Vector2(-5 * d, -15) * k, h + Vector2(-1 * d, -23) * k, h + Vector2(4 * d, -15) * k, h + Vector2(10 * d, -19) * k, h + Vector2(8 * d, -7) * k]), Color("4fe06a"), Deco.INK, 2.0)
		2:
			Deco.shape(self, PackedVector2Array([h + Vector2(-12 * d, -3) * k, h + Vector2(-9 * d, -13) * k, h + Vector2(5 * d, -14) * k, h + Vector2(11 * d, -4) * k, h + Vector2(20 * d, -2) * k, h + Vector2(19 * d, 1) * k, h + Vector2(8 * d, -1) * k]), Color("3a6fe0"), Deco.INK, 2.0)
		3:
			Deco.shape(self, PackedVector2Array([h + Vector2(-1 * d, -3) * k, h + Vector2(13 * d, -3) * k, h + Vector2(12 * d, 3) * k, h + Vector2(7 * d, 4) * k, h + Vector2(5 * d, 0) * k, h + Vector2(0, 3) * k]), Color("1b1426"), Color("1b1426"), 2.0)
			draw_line(h + Vector2(-11 * d, -2) * k, h + Vector2(12 * d, -2) * k, Color("1b1426"), 3.0)
			Deco.shape(self, PackedVector2Array([h + Vector2(-12 * d, 0) * k, h + Vector2(-10 * d, -12) * k, h + Vector2(4 * d, -14) * k, h + Vector2(11 * d, -5) * k]), Color("e8e0d0"), Deco.INK, 2.0)
			var sh := m.feet + (m.joints()[1] - m.feet) * k
			for s in 3:
				var q := sh + Vector2((s - 1) * 8.0, -2) * k
				Deco.shape(self, PackedVector2Array([q + Vector2(-4, 2) * k, q + Vector2(0, -8) * k, q + Vector2(4, 2) * k]), Color("c3ccd8"), Deco.INK, 1.5)

func _draw_sky() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 320), Color("241a52"), Color("e0607a"))
	draw_circle(Vector2(720 - cam * 0.03, 92), 40, Color("ffe3c0"))
	Deco.glow(self, Vector2(720 - cam * 0.03, 92), 100, Color(1, 0.85, 0.7, 0.35))
	for row in 2:
		var c := Color("6a3a7a") if row == 0 else Color("46285f")
		var far := cam * (0.12 + row * 0.12)
		var w := 92.0
		for i in 13:
			var n := i + int(far / w)
			var x := n * w - far - 60.0
			var h := 130.0 + (n * (57 + row * 23)) % 110 - row * 34
			draw_rect(Rect2(x, 300 - h, w - 6, h), c)
			for q in int(h / 20.0):
				for z in 4:
					if (n * 13 + q * 7 + z * 3 + row) % 5 < 2:
						draw_rect(Rect2(x + 10 + z * 19, 308 - h + q * 20, 9, 10), Color(1, 0.8, 0.45, 0.4))

## Façades de briques, vitrines, néons, réverbères : seules les parties visibles sont dessinées.
func _draw_street() -> void:
	var names := ["PIZZA", "BAR", "ARCADE", "GYM", "DINER", "MUSIC", "HOTEL"]
	var neon := [Color("ff4f8a"), Color("4fe0ff"), Color("ffd23b"), Color("7ef06b"), Color("ff8a3b"), Color("c97aff"), Color("ff5a5a")]
	var w := 236.0
	for i in range(int((cam - 40.0) / w) - 1, int((cam + PW + 40.0) / w) + 1):
		var x := i * w
		var n := posmod(i, 7)
		var brick: Color = [Color("a34a44"), Color("6d5a8a"), Color("b8794a"), Color("4f7a86"), Color("8a4a6a")][posmod(i * 3, 5)]
		var top := 34.0 + posmod(i * 47, 46)
		Deco.grad(self, Rect2(x, top, w, 270 - top), brick.lightened(0.08), brick.darkened(0.2))
		for q in int((186 - top) / 13.0):
			var y := top + 12 + q * 13
			draw_line(Vector2(x, y), Vector2(x + w, y), Color(0, 0, 0, 0.13), 2.0)
			for z in 8:
				var bx := x + z * 30.0 + (15 if q % 2 else 0)
				if bx < x + w:
					draw_line(Vector2(bx, y), Vector2(bx, y + 13), Color(0, 0, 0, 0.1), 2.0)
		draw_rect(Rect2(x - 4, top - 10, w + 8, 14), brick.darkened(0.45))
		draw_rect(Rect2(x - 4, top - 10, w + 8, 4), brick.lightened(0.2))
		for z in 3:
			var lit := (i * 5 + z * 3) % 4 != 0
			var r := Rect2(x + 24 + z * 70, top + 22, 44, 58)
			Deco.box(self, r, Color("ffd98a") if lit else Color("3a4468"), 3, brick.darkened(0.6), 4)
			draw_line(r.position + Vector2(22, 0), r.position + Vector2(22, 58), brick.darkened(0.6), 3.0)
			draw_line(r.position + Vector2(0, 28), r.position + Vector2(44, 28), brick.darkened(0.6), 3.0)
			if lit and (i + z) % 3 == 0:
				draw_circle(r.position + Vector2(24, 34), 8, Color(0.3, 0.15, 0.2, 0.7))
				draw_rect(Rect2(r.position + Vector2(13, 42), Vector2(22, 13)), Color(0.3, 0.15, 0.2, 0.7))
			draw_rect(Rect2(r.position + Vector2(-5, 58), Vector2(54, 6)), brick.lightened(0.25))
		# boutique
		Deco.box(self, Rect2(x + 8, 186, w - 16, 88), Color("241a38"), 3)
		Deco.grad(self, Rect2(x + 18, 206, 130, 64), Color(neon[n]).lightened(0.55), Color(neon[n]).darkened(0.2))
		draw_colored_polygon(PackedVector2Array([Vector2(x + 34, 270), Vector2(x + 64, 206), Vector2(x + 84, 206), Vector2(x + 54, 270)]), Color(1, 1, 1, 0.25))
		for z in 4:
			Deco.ball(self, Vector2(x + 36 + z * 30, 260), Vector2(9, 9), Color.from_hsv(fmod(z * 0.23 + n * 0.1, 1.0), 0.5, 0.75), Deco.INK, 2.0)
		Deco.box(self, Rect2(x + 164, 198, 50, 76), Color("5a3a2a"), 3)
		draw_rect(Rect2(x + 172, 206, 34, 30), Color("ffd98a"))
		draw_circle(Vector2(x + 206, 246), 3, Color("ffd23b"))
		for z in 11:
			var sx := x + 10 + z * 19.6
			draw_colored_polygon(PackedVector2Array([Vector2(sx, 184), Vector2(sx + 19.6, 184), Vector2(sx + 19.6, 202), Vector2(sx + 9.8, 209), Vector2(sx, 202)]), Color(neon[n]) if z % 2 == 0 else Color("fff4e0"))
		var on := 1.0 if fmod(clock + i * 1.7, 4.0) > 0.15 else 0.45
		Deco.glow(self, Vector2(x + w / 2, 162), 84, Color(neon[n], 0.35 * on))
		Deco.box(self, Rect2(x + w / 2 - 64, 142, 128, 36), Color("140e24"), 7, Color(neon[n], on), 3)
		UiTheme.text(self, Vector2(x + w / 2, 169), names[n], 17, Color(Color(neon[n]).lightened(0.5), on), 0)
	# trottoir, caniveau, chaussée
	Deco.grad(self, Rect2(cam - 20, 272, PW + 40, 40), Color("8a86a0"), Color("6f6a88"))
	draw_rect(Rect2(cam - 20, 308, PW + 40, 9), Color("c0bcd0"))
	draw_rect(Rect2(cam - 20, 317, PW + 40, 6), Color("2a263a"))
	Deco.grad(self, Rect2(cam - 20, 322, PW + 40, 240), Color("4a4660"), Color("332f48"))
	for i in range(int(cam / 80.0) - 1, int((cam + PW) / 80.0) + 2):
		draw_line(Vector2(i * 80, 273), Vector2(i * 80 - 14, 309), Color(0, 0, 0, 0.22), 2.0)
	for i in range(int(cam / 160.0) - 1, int((cam + PW) / 160.0) + 2):
		draw_colored_polygon(PackedVector2Array([Vector2(i * 160 + 10, 424), Vector2(i * 160 + 92, 424), Vector2(i * 160 + 82, 434), Vector2(i * 160, 434)]), Color("e8c860", 0.65))
		var q := Vector2(i * 160 + posmod(i * 67, 90), 350 + posmod(i * 83, 170))
		draw_colored_polygon(Deco.oval(q, Vector2(38, 7)), Color(1, 0.5, 0.65, 0.12))
		draw_polyline(PackedVector2Array([q + Vector2(50, 9), q + Vector2(62, 4), q + Vector2(70, 12), q + Vector2(88, 8)]), Color(0, 0, 0, 0.25), 2.0)
	for i in range(int(cam / 380.0) - 1, int((cam + PW) / 380.0) + 2):
		var x := i * 380.0 + 118.0
		# réverbère et son cône
		draw_polygon(PackedVector2Array([Vector2(x + 26, 92), Vector2(x + 54, 92), Vector2(x + 150, 400), Vector2(x - 70, 400)]), PackedColorArray([Color(1, 0.9, 0.6, 0.35), Color(1, 0.9, 0.6, 0.35), Color(1, 0.9, 0.6, 0.0), Color(1, 0.9, 0.6, 0.0)]))
		Deco.limb(self, [Vector2(x, 300), Vector2(x, 84), Vector2(x + 38, 80)], Color("4a5a6a"), 7.0)
		Deco.box(self, Rect2(x - 10, 286, 20, 18), Color("4a5a6a"), 3)
		Deco.box(self, Rect2(x + 22, 78, 36, 14), Color("fff0b0"), 6)
		# poubelle ou bouche d'incendie
		if posmod(i, 2) == 0:
			Deco.box(self, Rect2(x + 150, 256, 36, 48), Color("5f7a80"), 4)
			for z in 3:
				draw_line(Vector2(x + 159 + z * 9, 262), Vector2(x + 159 + z * 9, 298), Color("425a60"), 3.0)
			Deco.box(self, Rect2(x + 145, 248, 46, 10), Color("7f9aa0"), 4)
		else:
			Deco.box(self, Rect2(x + 158, 270, 20, 34), Color("e8402f"), 5)
			Deco.ball(self, Vector2(x + 168, 268), Vector2(10, 8), Color("e8402f"))
			Deco.ball(self, Vector2(x + 154, 284), Vector2(5, 5), Color("ffd23b"), Deco.INK, 2)
			Deco.ball(self, Vector2(x + 182, 284), Vector2(5, 5), Color("ffd23b"), Deco.INK, 2)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	Deco.life(self, Rect2(40, 24, 300, 22), player_hp / player_max_hp, player_hp / player_max_hp, Color("7ee06b") if player_hp > 30.0 else Color("ff5a4a"), true)
	UiTheme.text(self, Vector2(44, 72), ("Voyous : %d" if fr else "Thugs: %d") % (total - beaten), 15, Color.WHITE)
	UiTheme.text(self, Vector2(480, 40), ("RUE %d/%d" if fr else "STREET %d/%d") % [wave + 1, WAVES], 16, Color.WHITE, 0)
	UiTheme.text(self, Vector2(924, 46), "%d" % ceili(maxf(0.0, round_time)), 26, Color("ffe66b"), 1)
	if held != "":
		_draw_weapon(Vector2(240, 68), 0.0, held)
		UiTheme.text(self, Vector2(312, 74), "x%d" % held_hits, 14)
	if combo >= 2:
		UiTheme.text(self, Vector2(44, 104), "COMBO !", 20, Color("ffd23b"))
	if cam_goal > cam and fmod(clock, 0.6) < 0.4:
		UiTheme.text(self, Vector2(820, 230), "GO", 40, Color("ffe66b"), 0)
		for i in 2:
			Deco.shape(self, PackedVector2Array([Vector2(866 + i * 30, 194), Vector2(892 + i * 30, 214), Vector2(866 + i * 30, 234)]), Color("ffe66b"))
