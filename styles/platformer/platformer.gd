extends "res://styles/side_base.gd"
## Super Mario : courir, sauter sur les ennemis, frapper les blocs « ? », atteindre le drapeau.

const INFO := {
	"title": "Saute Qui Peut",
	"title_en": "Jump For It",
	"fr": "←→ : courir   Haut ou X : sauter   Espace : boule de feu (avec la fleur)",
	"en": "←→: run   Up or X: jump   Space: fireball (with the flower)",
	"goal_fr": "Atteins le drapeau : lève-le d'abord s'il est baissé. Frappe les blocs !",
	"goal_en": "Reach the flag: raise it first if it is down. Hit the blocks!",
}

const RULES := {
	"power": [["none", "", ""], ["double", "double saut", "double jump"], ["hover", "jupe-hélice : saut maintenu", "propeller: hold jump to hover"], ["flower", "fleur, mais un seul coup tue", "flower, but one hit kills"]],
	"world": [["grass", "", ""], ["ice", "sol gelé", "icy ground"], ["moon", "gravité lunaire", "moon gravity"], ["scroll", "l'écran avance seul", "auto-scrolling"], ["night", "nuit noire", "pitch dark"]],
	"foes": [["walkers", "", ""], ["hoppers", "ennemis sauteurs", "hopping foes"], ["spikes", "pointes : ne pas écraser", "spiky foes: do not stomp"], ["shells", "carapaces qui glissent", "sliding shells"]],
	"pits": [["plain", "", ""], ["fire", "boules de feu dans les trous", "fireballs from the pits"], ["lifts", "trous larges à nacelles", "wide pits with lifts"]],
	"goal": [["flag", "", ""], ["coins", "7 grosses pièces = drapeau", "7 big coins = flag"], ["hunt", "8 ennemis battus = drapeau", "8 beaten foes = flag"]],
}

const TS := 40.0
const ROWS := 14
const GROUND := 11       # ligne du sol moyen
const EMPTY := 0
const DIRT := 1
const BRICK := 2
const QUESTION := 3
const USED := 4
const PIPE := 5
const STONE := 6

var cols := 120
var grid: Array = []     # grid[x][y]
var content := {}        # case d'un bloc « ? » -> objet
var enemies: Array = []
var items: Array = []
var coins: Array = []
var fires: Array = []
var debris: Array = []
var power := 0           # 0 petit, 1 grand, 2 fleur
var star := 0.0
var fire_cd := 0.0
var flag_x := 0.0
var back := "backgroundColorGrass"
var rules: Dictionary = {}
var leap := 840.0
var air := 0             # second saut disponible
var hover := 0.0         # planage restant
var medals: Array = []   # grosses pièces
var need := 0            # pour lever le drapeau
var got := 0
var pace := 112.0        # défilement forcé
var lava: Array = []     # boules de feu {x, per, ph}
var lifts: Array = []    # {r, ph}
var clock := 0.0
var drop_t := 4.0        # renforts quand il faut chasser
var _loot := ["mushroom", "flower", "star", "coin", "flower", "coin"]

func setup(data: LevelData) -> void:
	init_side(data, 4242)
	cols = data.params.get("plat_width", 120)
	rules = data.params.rules
	gravity = 2000.0
	if rules.world == "moon":
		gravity = 1000.0
		leap = 620.0
	time_left = 150.0 if rules.goal == "flag" else 180.0
	hp_max = 0
	back = ["backgroundColorGrass", "backgroundColorForest", "backgroundColorFall", "backgroundCastles"][rng.randi_range(0, 3)]
	_generate()
	feet = Vector2(2.5 * TS, _top(2) * TS)
	flag_x = (cols - 5) * TS
	if rules.goal == "coins":
		need = 7
	elif rules.goal == "hunt":
		need = 8
	pace = 112.0 if need == 0 else 78.0
	_set_power(2 if rules.power == "flower" else 0)
	pose_man()

func _set_power(n: int) -> void:
	power = n
	tall = 38.0 if n == 0 else 54.0
	man_scale = 0.45 if n == 0 else 0.62

# --- Niveau ---

func _generate() -> void:
	grid.clear()
	for x in cols:
		var c := []
		c.resize(ROWS)
		c.fill(EMPTY)
		grid.append(c)
	var h := GROUND
	var x := 0
	x = _ground(x, 9, h)
	x = _blocks(x, h)
	var last := -1
	while x < cols - 22:
		var k := rng.randi_range(0, 6)
		if k == last:
			k = (k + 1) % 7
		last = k
		match k:
			0:
				x = _blocks(x, h)
			1:
				x = _pit(x, rng.randi_range(2, 3), h)
			2:
				for i in 2:
					x += 3
					var up := rng.randi_range(0, 1)
					for j in 2:
						_put(x + j, h - up, STONE)
					x += 2
				x += 3
			3:
				var ph := rng.randi_range(1, 2)
				for i in 2:
					for y in ph:
						_put(x + 3 + i, h - 1 - y, PIPE)
				_foe(x + 6, h)
				x = _ground(x, 8, h)
			4:
				h = clampi(h + (1 if rng.randf() < 0.5 else -1), GROUND - 2, GROUND + 1)
				_foe(x + 4, h)
			5:
				var s := rng.randi_range(2, 4)
				for i in s:
					for y in i + 1:
						_put(x + 2 + i, h - 1 - y, STONE)
				x = _ground(x, s + 2, h)
				x = _pit(x, 2, h) if rng.randf() < 0.7 or rules.pits != "plain" else x
			6:
				_foe(x + 3, h)
				_foe(x + 5, h)
				for i in 4:
					coins.append(Vector2((x + 2.5 + i) * TS, (h - 2) * TS))
				x = _ground(x, 7, h)
		var from := x
		x = _ground(x, rng.randi_range(4, 6), h)
		if rules.goal == "coins" and from > 14 and medals.size() < 13:
			medals.append(Vector2((from + 2.5) * TS, (h - (3.4 if medals.size() % 3 else 1.0)) * TS))
	# Escalier final, comme il se doit.
	for i in 4:
		for y in i + 1:
			_put(cols - 14 + i, h - 1 - y, STONE)
	_ground(x, cols - x, h)
	if rules.goal == "coins":
		for i in 14:  # il en reste toujours assez pour en manquer trois
			var c := 15 + i * (cols - 32) / 14
			if medals.size() < 10 and _top(c) < ROWS and not medals.any(func(m: Vector2) -> bool: return absf(m.x - c * TS) < 4 * TS):
				medals.append(Vector2((c + 0.5) * TS, (_top(c) - 3.4) * TS))

## Un trou : simple, avec une boule de feu qui en jaillit, ou large et traversé par une nacelle.
func _pit(x: int, n: int, h: int) -> int:
	if rules.pits == "fire":
		lava.append({"x": (x + n / 2.0) * TS, "per": rng.randf_range(2.6, 3.4), "ph": rng.randf()})
	elif rules.pits == "lifts" and x < cols - 32:
		lifts.append({"r": Rect2((x + 2) * TS, (h + 0.4) * TS, 3 * TS, 16), "ph": rng.randf() * TAU})
		return x + 7
	return x + n

func lift_rect(q: Dictionary, t: float) -> Rect2:
	return Rect2(q.r.position + Vector2(0, 46.0 * sin(t * 1.2 + q.ph)), q.r.size)

func lava_at(q: Dictionary, t: float) -> Vector2:
	var k := fposmod(t / q.per + q.ph, 1.0) * 1.7
	return Vector2(q.x, 620.0 - 1480.0 * k * (1.0 - k) if k < 1.0 else 900.0)

func _put(x: int, y: int, t: int) -> void:
	if x >= 0 and x < cols and y >= 0 and y < ROWS:
		grid[x][y] = t

func _ground(x: int, n: int, h: int) -> int:
	for i in n:
		for y in range(h, ROWS):
			_put(x + i, y, DIRT)
	return x + n

func _foe(x: int, h: int) -> void:
	enemies.append({"pos": Vector2((x + 0.5) * TS, h * TS), "vel": Vector2(-60, 0), "dead": 0.0, "kind": rng.randi_range(0, 2), "spiky": false, "shell": 0, "fall": false, "hop": rng.randf() * 1.4})
	var q: Dictionary = enemies[-1]
	if rules.foes == "spikes" and enemies.size() % 2 == 0:
		q.spiky = true
	elif rules.foes == "shells":
		q.kind = 2

func _blocks(x: int, h: int) -> int:
	var n := rng.randi_range(3, 5)
	var q := rng.randi_range(0, n - 1)
	for i in n:
		_put(x + 2 + i, h - 4, QUESTION if i == q else BRICK)
	content[Vector2i(x + 2 + q, h - 4)] = _loot[content.size() % _loot.size()]
	if content.size() > 1:
		_foe(x + 6, h)
	return _ground(x, n + 4, h)

func _cell(x: int, y: int) -> int:
	if x < 0 or x >= cols:
		return STONE
	return grid[x][y] if y >= 0 and y < ROWS else EMPTY

func _top(x: int) -> int:
	for y in ROWS:
		if grid[x][y] == DIRT:
			return y
	return ROWS

func solids(area: Rect2) -> Array:
	var out := []
	for x in range(floori(area.position.x / TS), floori(area.end.x / TS) + 1):
		for y in range(floori(area.position.y / TS), floori(area.end.y / TS) + 1):
			if _cell(x, y) != EMPTY:
				out.append(Rect2(x * TS, y * TS, TS, TS))
	return out

# --- Jeu ---

func tick(delta: float) -> void:
	star = maxf(0.0, star - delta)
	fire_cd = maxf(0.0, fire_cd - delta)
	clock += delta
	_ride(delta)
	_dash(delta)
	_leap(delta)
	move(delta)
	pose_man()
	if roof != null:
		_bump(Vector2i(int(roof.position.x / TS), int(roof.position.y / TS)))
	if power == 2 and Input.is_action_just_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.25
		strike(man, "punch", 0.2)
		Sfx.play("magic")
		fires.append({"pos": feet + Vector2(face * 18, -30), "vel": Vector2(face * 420, 60), "dead": false})
	_update_enemies(delta)
	_update_items(delta)
	_update_fires(delta)
	_gather()
	if rules.world == "scroll":
		cam.x = clampf(maxf(cam.x + pace * delta, feet.x - 620.0), 0.0, cols * TS - PW)
		if feet.x < cam.x + 12.0:
			feet.x = cam.x + 12.0
			if solids(box().grow(-4)).size() > 0:
				die()
	else:
		follow_x(cols * TS, delta)
	if finished:
		return
	if feet.y > ROWS * TS + 60:
		die()
	elif feet.x >= flag_x and got >= need:
		end(true, 300 + int(time_left))

## Nacelles : elles portent celui qui s'y tient.
func _ride(delta: float) -> void:
	plats.clear()
	for q in lifts:
		var was := lift_rect(q, clock - delta)
		var now := lift_rect(q, clock)
		if on_ground and absf(feet.y - was.position.y) < 1.5 and feet.x > was.position.x - hw and feet.x < was.end.x + hw:
			feet.y = now.position.y
		plats.append(now)

func _dash(delta: float) -> void:
	if rules.world != "ice" or not on_ground:
		run(230.0, delta)
		return
	var d := dir_x()
	vel.x = move_toward(vel.x, d * 245.0, (520.0 if d != 0.0 else 170.0) * delta)
	if d != 0.0:
		face = 1 if d > 0.0 else -1

func _leap(delta: float) -> void:
	if on_ground:
		air = 1
		hover = 0.7
	if jump("jump", leap, delta):
		return
	if rules.power == "double" and air > 0 and not on_ground and _coyote <= 0.0 and Input.is_action_just_pressed("jump"):
		air = 0
		_buffer = 0.0
		vel.y = -leap * 0.85
		Sfx.play("jump", 1.3)
		fx.puff(feet, Color(1, 1, 1, 0.6), 6)
	elif rules.power == "hover" and hover > 0.0 and vel.y > 0.0 and Input.is_action_pressed("jump"):
		hover -= delta
		vel.y = 30.0 - gravity * delta

func _gather() -> void:
	for m in medals.duplicate():
		if box().grow(14).has_point(m):
			medals.erase(m)
			_count(m)
			Sfx.play("gem")
			GameManager.add_score(50)
			fx.burst(m, Color("ffd83a"), 16, 200.0)
	for q in lava:
		if star <= 0.0 and invuln <= 0.0 and box().grow(-3).has_point(lava_at(q, clock)):
			_wound()

func _count(at: Vector2) -> void:
	got += 1
	if got == need:
		Sfx.play("ok")
		fx.popup(feet + Vector2(0, -80), loc("Le drapeau se lève !", "The flag is up!"), Color("7dff9a"), 16)
	elif got < need:
		fx.popup(at + Vector2(0, -24), "%d/%d" % [got, need])

func _wound() -> void:
	if power > 0 and rules.power != "flower":
		_set_power(0)
		invuln = 2.0
		Sfx.play("hurt")
	else:
		die()

func _bump(c: Vector2i) -> void:
	var t := _cell(c.x, c.y)
	var at := Vector2((c.x + 0.5) * TS, c.y * TS)
	if t == QUESTION:
		grid[c.x][c.y] = USED
		var kind: String = content.get(c, "coin")
		if kind == "coin":
			GameManager.add_score(50)
			debris.append({"pos": at, "vel": Vector2(0, -420), "t": 0.5, "coin": true})
		else:
			items.append({"pos": at, "vel": Vector2(90, -200), "kind": kind, "taken": false})
	elif t == BRICK:
		for e in enemies:
			if e.dead == 0.0 and absf(e.pos.x - at.x) < 30 and absf(e.pos.y - at.y) < 6:
				_kill(e, Vector2(60, -300))
		if power > 0:
			grid[c.x][c.y] = EMPTY
			fx.shake(3.0)
			GameManager.add_score(10)
			for i in 4:
				debris.append({"pos": at + Vector2(-10 + (i % 2) * 20, 10 + (i / 2) * 14), "vel": Vector2(-90 + (i % 2) * 180, -380 + (i / 2) * 120), "t": 0.8, "coin": false})

func _kill(e: Dictionary, v := Vector2.ZERO) -> void:
	e.dead = 0.001
	e.fall = v != Vector2.ZERO
	e.vel = v
	fx.popup(e.pos + Vector2(-16, -40), "+50")
	Sfx.play("hit", 1.3)
	fx.burst(e.pos + Vector2(0, -14), Color("c58bff"), 10)
	GameManager.add_score(50)
	if rules.goal == "hunt":
		_count(e.pos)

func _update_enemies(delta: float) -> void:
	if rules.goal == "hunt" and got < need:
		drop_t -= delta
		if drop_t <= 0.0:
			drop_t = 3.5
			if enemies.filter(func(q: Dictionary) -> bool: return q.dead == 0.0 and not q.spiky and q.shell == 0 and absf(q.pos.x - feet.x) < 500.0).size() < 2:
				var c := clampi(int(feet.x / TS) + [7, -6, 9][rng.randi() % 3], 3, cols - 4)
				if _top(c) < ROWS:
					_foe(c, 1)
					enemies[-1].spiky = false
	for e in enemies:
		if e.dead > 0.0:
			e.dead += delta
			if e.fall:
				e.vel.y += gravity * delta
				e.pos += e.vel * delta
			continue
		if e.pos.x > cam.x + PW + 60 or e.pos.x < cam.x - 200:
			continue
		e.vel.y += gravity * delta
		e.hop -= delta
		if rules.foes == "hoppers" and e.hop <= 0.0:
			e.hop = 1.5
			e.vel.y = -leap * 0.62
		var before: float = e.vel.x
		var s := slide(e.pos, e.vel, 15, 28, delta)
		e.pos = s.pos
		e.vel = s.vel
		if s.wall != 0:
			e.vel.x = -before
		elif s.ground and e.shell == 0 and solids(Rect2(e.pos.x + signf(before) * 16, e.pos.y + 4, 1, 1)).is_empty():
			e.vel.x = -before
		if e.shell > 0 and e.pos.y > PH + 80:
			e.dead = 9.0
		if e.shell == 2:
			for o in enemies:
				if o.dead == 0.0 and not is_same(o, e) and absf(o.pos.x - e.pos.x) < 28 and absf(o.pos.y - e.pos.y) < 30:
					_kill(o, Vector2(signf(e.vel.x) * 120, -400))
		if not box().intersects(Rect2(e.pos - Vector2(15, 28), Vector2(30, 28))):
			e.near = false
			continue
		if star > 0.0:
			_kill(e, Vector2(face * 120, -400))
		elif e.shell == 1:
			# carapace immobile : la toucher l'envoie balayer la route
			if not e.get("near", false):
				e.shell = 2
				e.vel.x = 400.0 * (1.0 if e.pos.x > feet.x else -1.0)
				e.pos.x = feet.x + signf(e.vel.x) * 30.0
				Sfx.play("kick")
				if vel.y > 0.0 and feet.y < e.pos.y - 8:
					vel.y = -400.0
		elif vel.y > 0.0 and feet.y < e.pos.y - 8 and not e.spiky:
			if rules.foes == "shells":
				if e.shell == 0:
					GameManager.add_score(50)
					if rules.goal == "hunt":
						_count(e.pos)
				e.shell = 1
				e.near = true
				e.vel.x = 0.0
				Sfx.play("hit", 1.3)
			else:
				_kill(e)
			vel.y = -620.0 if Input.is_action_pressed("jump") else -400.0
		elif invuln <= 0.0:
			_wound()
			if finished:
				return

func _update_items(delta: float) -> void:
	for c in coins.duplicate():
		if box().grow(8).has_point(c):
			coins.erase(c)
			Sfx.play("chop")
			fx.burst(c, Color("ffd83a"), 8, 140.0, 3.0)
			GameManager.add_score(10)
	for it in items:
		it.vel.y += 1200.0 * delta
		var before: float = it.vel.x
		var s := slide(it.pos, it.vel, 14, 28, delta)
		it.pos = s.pos
		it.vel = s.vel
		if s.wall != 0:
			it.vel.x = -before
		elif it.kind == "star" and s.ground:
			it.vel.y = -480.0
		if box().intersects(Rect2(it.pos - Vector2(14, 28), Vector2(28, 28))):
			it.taken = true
			Sfx.play("power")
			fx.ring(it.pos + Vector2(0, -18), Color("fff2a0"), 50.0)
			fx.popup(it.pos + Vector2(-22, -40), "+100")
			GameManager.add_score(100)
			match it.kind:
				"mushroom":
					_set_power(maxi(power, 1))
				"flower":
					_set_power(2)
				"star":
					star = 8.0
	items = items.filter(func(i): return not i.taken and i.pos.y < PH + 100)

func _update_fires(delta: float) -> void:
	for f in fires:
		f.vel.y += 1500.0 * delta
		var s := slide(f.pos, f.vel, 6, 12, delta)
		f.pos = s.pos
		f.vel = s.vel
		if s.ground:
			f.vel.y = -330.0
		if s.wall != 0 or absf(f.pos.x - feet.x) > 700 or f.pos.y > PH + 50:
			f.dead = true
		for e in enemies:
			if e.dead == 0.0 and Rect2(e.pos - Vector2(20, 34), Vector2(40, 38)).has_point(f.pos):
				_kill(e, Vector2(signf(f.vel.x) * 100, -350))
				f.dead = true
				break
	fires = fires.filter(func(f): return not f.dead)

func after(delta: float) -> void:
	for d in debris:
		d.t -= delta
		d.vel.y += 1500.0 * delta
		d.pos += d.vel * delta
	debris = debris.filter(func(d): return d.t > 0.0)

# --- Dessin ---

func paint() -> void:
	scenery(back, 0.2, -150.0, 860.0, Color(0.55, 0.55, 0.85) if rules.world == "moon" else Color.WHITE)
	if rules.world == "moon":
		draw_rect(Rect2(0, 0, PW, PH), Color(0.05, 0.05, 0.25, 0.6))
		spr("bg/moonFull", cam + Vector2(760, 110), Vector2(120, 120))
	for i in 7:
		var x := fposmod(i * 230.0 - cam.x * 0.15 - clock_fx * 6.0, 1610.0) - 200.0
		spr("bg/cloud%d" % (i % 4 + 1), cam + Vector2(x, 80 + (i * 53) % 110), Vector2(130, 74) * (0.7 + (i % 3) * 0.2))
	for i in range(int(cam.x / 170.0) - 1, int((cam.x + PW) / 170.0) + 2):
		var c := clampi(i * 4 + (i * 7) % 3, 0, cols - 1)
		var y := _top(c) * TS + 3
		if y < PH and _cell(c, int(y / TS) - 1) == EMPTY:
			stand(["tiles/bush", "tiles/grass", "tiles/mushroom_red", "tiles/fence", "tiles/grass", "tiles/sign_right"][posmod(i, 6)], Vector2((c + 0.5) * TS, y), 48)
	for x in range(int(cam.x / TS), mini(cols, int((cam.x + PW) / TS) + 1)):
		for y in ROWS:
			_draw_tile(x, y)
	for c in coins:
		_coin(c)
	for m in medals:
		draw_circle(m - cam, 30, Color(1, 0.9, 0.3, 0.25))
		spr("tiles/coin_gold", m, Vector2(66.0 * maxf(0.2, absf(cos(clock_fx * 3.0 + m.x))), 66))
	for q in plats:
		tiled("tiles/bridge_logs", Rect2(q.position, Vector2(q.size.x, 40)), Vector2(40, 40))
	for q in lava:
		var p := lava_at(q, clock)
		spr("tiles/fireball", p, Vector2(46, 46), false, Color(1, 0.8, 0.7), clock_fx * 9.0)
	var fy := _top(cols - 5) * TS
	for i in 4:
		spr("tiles/flag_off", Vector2(flag_x, fy - 20 - i * 40), Vector2(40, 41))
	spr("tiles/flag_green_" + ["a", "b"][frame(2, 4)], Vector2(flag_x, fy - (180 if got >= need else 50)), Vector2(40, 40), false, Color.WHITE if got >= need else Color(1, 0.4, 0.4))
	for it in items:
		spr({"mushroom": "tiles/mushroom_red", "flower": "tiles/fireball", "star": "tiles/star"}[it.kind], it.pos + Vector2(0, -18), Vector2(44, 44), false, Color.WHITE, sin(clock_fx * 6.0) * 0.12)
	for e in enemies:
		_draw_foe(e)
	for f in fires:
		spr("tiles/fireball", f.pos + Vector2(0, -8), Vector2(40, 40), false, Color.WHITE, clock_fx * 14.0)
	for d in debris:
		if d.coin:
			_coin(d.pos)
		else:
			spr("tiles/brick_brown", d.pos, Vector2(36, 36), false, Color.WHITE, d.t * 14.0)
	var col: Color = [Color("ff5a4a"), Color("ff5a4a"), Color("fff0e0")][power]
	if star > 0.0:
		col = Color.from_hsv(fposmod(star * 3.0, 1.0), 0.5, 1.0)
	if rules.power == "hover" and not on_ground and vel.y >= 0.0 and hover > 0.0 and Input.is_action_pressed("jump"):
		var c := feet - cam + Vector2(0, -18)
		draw_line(c + Vector2(-34 * cos(clock * 40.0), 0), c + Vector2(34 * cos(clock * 40.0), 0), Color("e23b4e"), 6.0)
	draw_hero(col)
	if rules.world == "night":
		var c := feet - cam + Vector2(60 * face, -30)
		var dark := Color(0.02, 0.02, 0.1, 0.94)
		draw_arc(c, 1000, 0, TAU, 64, dark, 1540.0)
		for i in 5:
			draw_arc(c, 224 - i * 12, 0, TAU, 48, Color(dark, 0.78 - i * 0.16), 12.0)
		for e in enemies:
			if e.dead == 0.0 and absf(e.pos.x - cam.x - 480) < 520:
				for s in [-5, 5]:
					draw_circle(e.pos - cam + Vector2(s, -26), 2.5, Color("ffe36b"))
	fx.draw(self, -cam)
	draw_progress(feet.x / flag_x)
	if need > 0:
		spr("tiles/coin_gold" if rules.goal == "coins" else "foes/slime_normal_walk_a", cam + Vector2(34, 26), Vector2(40, 40))
		text(Vector2(62, 36), "%d/%d" % [mini(got, need), need], 20, Color("7dff9a") if got >= need else Color("ffe66b"))
	draw_clock()

func _coin(p: Vector2) -> void:
	var w := absf(cos(clock_fx * 4.0 + p.x))
	spr("tiles/coin_gold" if w > 0.35 else "tiles/coin_gold_side", p, Vector2(46.0 * (w if w > 0.35 else 1.0), 46))

func _draw_tile(x: int, y: int) -> void:
	var t: int = grid[x][y]
	if t == EMPTY:
		return
	var n := ""
	match t:
		DIRT:
			var l := _cell(x - 1, y) == DIRT or x == 0
			var r := _cell(x + 1, y) == DIRT or x == cols - 1
			n = "terrain_%s_block" % theme() + ("" if _cell(x, y - 1) == DIRT else "_top")
			n += ("" if l else "_left") + ("" if r or not l else "_right")
			if n.ends_with("_block"):
				n += "_center"
		PIPE:
			n = "hill_top" if _cell(x, y - 1) != PIPE else "hill"
		BRICK:
			n = "bricks_brown"
		QUESTION:
			n = "block_exclamation_active"
		USED:
			n = "block_empty"
		STONE:
			n = "block_strong_empty"
	var bob := 0.0
	if t == QUESTION:
		bob = -3.0 * absf(sin(clock_fx * 3.0))
	draw_texture_rect(Sprites.tex(ART + "tiles/" + n + ".png"), Rect2(Vector2(x * TS, y * TS + bob) - cam, Vector2(TS + 0.6, TS + 0.6)), false)

func theme() -> String:
	return {"ice": "snow", "moon": "purple"}.get(rules.world, "grass")

func _draw_foe(e: Dictionary) -> void:
	var kind: String = ["slime_normal", "ladybug", "snail"][int(e.kind)]
	if e.dead > 0.0 and not e.fall:
		if e.dead < 0.5:
			spr(("foes/slime_normal_flat" if e.kind == 0 else "foes/" + kind + "_rest"), e.pos + Vector2(0, -22 if e.kind == 0 else -6), Vector2(46, 46 if e.kind == 0 else 14))
		return
	if e.shell > 0:
		spr("foes/snail_shell", e.pos + Vector2(0, -23), Vector2(46, 46), false, Color.WHITE, clock_fx * 16.0 if e.shell == 2 and e.dead == 0.0 else 0.0)
		return
	if e.spiky:
		kind = "slime_spike"
	spr("foes/%s_walk_%s" % [kind, ["a", "b"][frame(2, 5, e.pos.y)]], e.pos + Vector2(0, -23), Vector2(46, 46), e.vel.x > 0, Color.WHITE, PI if e.dead > 0.0 else 0.0)
