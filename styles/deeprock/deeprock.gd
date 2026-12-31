extends "res://styles/topdown.gd"
## Deep Rock : un nain creuse la roche, remplit son quota de cristaux, puis court à la capsule sous les morsures.

const INFO := {
	"title": "Mine de Rien",
	"title_en": "Mine Your Business",
	"fr": "Flèches : marcher et creuser   Espace (maintenir) : tirer   X : grenade",
	"en": "Arrows: walk and dig   Space (hold): shoot   X: grenade",
	"goal_fr": "Creuse assez de cristaux, puis cours à la capsule avant qu'elle ne reparte !",
	"goal_en": "Dig enough crystals, then run to the drop pod before it leaves!",
}

const DIR := "res://assets/sprites/deeprock/"
const SPEED := 175.0
const RADIUS := 15.0
const GEMS := [Vector2i(14, 12), Vector2i(15, 12), Vector2i(15, 13)]
const GLOWS := [Color(0.8, 0.4, 1.0), Color(1.0, 0.85, 0.3), Color(0.5, 1.0, 0.3)]
const KINDS := {
	"grunt": {"t": Vector2i(2, 10), "hp": 3, "speed": 98.0, "dmg": 8.0, "size": 48.0, "tint": Color(1, 1, 1)},
	"swarmer": {"t": Vector2i(2, 10), "hp": 1, "speed": 135.0, "dmg": 4.0, "size": 32.0, "tint": Color(1.3, 1.2, 0.6)},
	"praetor": {"t": Vector2i(2, 9), "hp": 10, "speed": 62.0, "dmg": 16.0, "size": 64.0, "tint": Color(0.6, 1.2, 0.8)},
}
const NADE := ["..KK..", ".KGGK.", "KGWGGK", "KGGGGK", ".KGGK.", "..KK.."]
const NADE_COLORS := {"K": "1c2a1c", "G": "4f8a3a", "W": "c8f0a8"}
const POD_ART := ["......RR......", ".....RRRR.....", "....RWRRRR....", "...KRRRRRRK...", "...KGGGGGGK...", "...KGBBBBGK...", "...KGBWBBGK...", "...KGBBBBGK...", "...KGGGGGGK...", "..KKDDDDDDKK..", ".KKGDYYYYDGKK.", ".KGGDYYYYDGGK.", ".KGGDYYYYDGGK.", ".KKKDDDDDDKKK.", ".K..KK..KK..K.", "KK..........KK"]

var time_left := 170.0
var target := 12
var got := 0
var pos := Vector2.ZERO
var face := Vector2.RIGHT
var left := false
var walking := false
var hp := 100.0
var hurt_t := 0.0
var fire_t := 0.0
var grenades := 3
var dig_t := 0.0
var dig_cell := Vector2i(-1, -1)
var gems := {}  # case -> indice
var bugs: Array = []
var shots: Array = []
var bombs: Array = []
var health: Array = []
var home := Vector2i.ZERO
var pod_t := -1.0  # temps avant l'arrivée puis le départ de la capsule
var pod_here := false
var wave_t := 9.0
var wave := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3131
	texture_filter = TEXTURE_FILTER_NEAREST
	target = clampi(data.params.get("dr_target", 12), 8, 18)
	time_left = data.params.get("dr_time", 150.0) + 20.0
	_generate()
	follow(pos)

func _generate() -> void:
	w = 36
	h = 24
	for y in h:
		var row: Array = []
		row.resize(w)
		row.fill(WALL)
		grid.append(row)
	home = Vector2i(rng.randi_range(8, 27), rng.randi_range(7, 16))
	_blob(home, 3.3)
	# Cavernes reliées à la précédente par une galerie sinueuse.
	var last := home
	for i in 7:
		var c := Vector2i(rng.randi_range(4, w - 5), rng.randi_range(4, h - 5))
		_blob(c, rng.randf_range(1.8, 3.0))
		var p := last
		while p != c:
			var d := c - p
			if (rng.randf() < 0.5 and d.x) or d.y == 0:
				p.x += signi(d.x)
			else:
				p.y += signi(d.y)
			_carve(p)
			if rng.randf() < 0.5:
				_carve(p + Vector2i(rng.randi_range(0, 1), rng.randi_range(0, 1)))
		last = c if rng.randf() < 0.6 else home
	pos = center(home)
	var tries := 0
	while gems.size() < target + 8 and tries < 4000:
		tries += 1
		var c := Vector2i(rng.randi_range(2, w - 3), rng.randi_range(2, h - 3))
		if cell(c) != WALL or gems.has(c) or Vector2(c - home).length() < 5.0:
			continue
		var k := rng.randi_range(0, 2)
		for q in [c, c + Vector2i.RIGHT, c + Vector2i.DOWN]:
			if cell(q) == WALL and _inner(q) and gems.size() < target + 8 and rng.randf() < 0.75:
				gems[q] = k
	for i in 4:
		var c := Vector2i(rng.randi_range(3, w - 4), rng.randi_range(3, h - 4))
		if cell(c) == FLOOR:
			health.append(c)

func _inner(c: Vector2i) -> bool:
	return c.x > 0 and c.y > 0 and c.x < w - 1 and c.y < h - 1

func _carve(c: Vector2i) -> void:
	if _inner(c):
		grid[c.y][c.x] = FLOOR

func _blob(c: Vector2i, r: float) -> void:
	for y in range(-4, 5):
		for x in range(-4, 5):
			if Vector2(x, y).length() < r + rng.randf_range(-0.5, 0.5):
				_carve(c + Vector2i(x, y))

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	fire_t -= delta
	hurt_t -= delta
	var v := input_dir()
	walking = v != Vector2.ZERO
	if walking:
		face = v
		if absf(v.x) > 0.1:
			left = v.x < 0
		var before := pos
		pos = slide(pos, v * SPEED * delta, RADIUS)
		if pos.distance_to(before) < SPEED * delta * 0.5:
			_dig(v, delta)
		else:
			dig_t = 0.0
	update_flow(pos, 16)
	if Input.is_action_pressed("ui_accept") and fire_t <= 0.0:
		fire_t = 0.15
		var dir := aim(pos, face, bugs.map(func(b): return b.pos), 440.0, 0.5).rotated(rng.randf_range(-0.05, 0.05))
		Sfx.play("gun")
		shots.append({"pos": pos + dir * 12.0, "vel": dir * 700.0})
	if Input.is_action_just_pressed("btn_b") and grenades > 0:
		grenades -= 1
		Sfx.play("throw")
		bombs.append({"pos": pos, "vel": aim(pos, face, bugs.map(func(b): return b.pos), 300.0, 0.7) * 330.0, "t": 0.75})
	for c in health.duplicate():
		if center(c).distance_to(pos) < 34.0 and hp < 100.0:
			health.erase(c)
			hp = minf(100.0, hp + 40.0)
			fx.popup(pos, "+40", Color("ff6b81"))
	_update_shots(delta)
	_update_bugs(delta)
	_update_pod(delta)
	follow(pos, delta)
	if not finished and (hp <= 0.0 or time_left <= 0.0):
		_lose()

func _dig(v: Vector2, delta: float) -> void:
	var d := Vector2i(signi(roundi(v.x * 1.4)), 0)
	if d.x == 0 or cell(cell_at(pos) + d) != WALL:
		d = Vector2i(0, signi(roundi(v.y * 1.4)))
	var c := cell_at(pos) + d
	if d == Vector2i.ZERO or cell(c) != WALL or not _inner(c):
		# Le corps déborde sur une case voisine : creuser celle qui bloque vraiment.
		for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var q := cell_at(pos + o * RADIUS + v * 6.0)
			if cell(q) == WALL and _inner(q):
				c = q
		if cell(c) != WALL or not _inner(c):
			return
	if c != dig_cell:
		dig_cell = c
		dig_t = 0.0
	var old := dig_t
	dig_t += delta
	if int(old * 8.0) != int(dig_t * 8.0):
		Sfx.play("chop", 1.3, -5.0)
		fx.burst(center(c) - v * 20.0, Color("a89070"), 4, 140.0, 4.0)
	if dig_t > (0.5 if gems.has(c) else 0.3):
		dig_t = 0.0
		_break(c)

func _break(c: Vector2i) -> void:
	_carve(c)
	flow_from = Vector2i(-1, -1)
	Sfx.play("drop", 0.8)
	fx.burst(center(c), Color("a89070"), 10, 180.0, 5.0)
	if not gems.has(c):
		return
	var k: int = gems[c]
	gems.erase(c)
	got += 1
	GameManager.add_score(10)
	fx.burst(center(c), GLOWS[k], 16)
	fx.popup(center(c), "%d/%d" % [mini(got, target), target], GLOWS[k])
	if got == target:
		pod_t = 12.0
		wave_t = 1.0
		fx.popup(pos - Vector2(0, 50), "Quota atteint ! La capsule arrive" if SaveSystem.lang == "fr" else "Quota reached! Pod incoming", Color("7dff8a"), 18)

func _update_shots(delta: float) -> void:
	for s in shots:
		s.pos += s.vel * delta
		if solid(cell_at(s.pos)):
			s.dead = true
			fx.burst(s.pos, Color("ffd88a"), 3, 100.0, 2.0)
			continue
		for b in bugs:
			if b.hp > 0 and b.pos.distance_to(s.pos) < KINDS[b.kind].size * 0.5:
				s.dead = true
				_hit(b, 1)
				break
	shots = shots.filter(func(s): return not s.has("dead"))
	for g in bombs.duplicate():
		g.t -= delta
		g.vel *= 1.0 - 1.6 * delta
		var p := slide(g.pos, g.vel * delta, 6.0)
		if p == g.pos:
			g.vel = Vector2.ZERO
		g.pos = p
		if g.t <= 0.0:
			bombs.erase(g)
			fx.boom(g.pos, 2.0)
			fx.shake(11.0)
			for b in bugs.duplicate():
				if b.pos.distance_to(g.pos) < 135.0:
					_hit(b, 8)
			var c := cell_at(g.pos)
			for y in range(-2, 3):
				for x in range(-2, 3):
					var q := c + Vector2i(x, y)
					if Vector2(x, y).length() < 2.3 and cell(q) == WALL and _inner(q):
						_break(q)

func _hit(b: Dictionary, n: int) -> void:
	b.hp -= n
	b.hit = 0.08
	fx.burst(b.pos, Color("8ee04a"), 4, 130.0, 3.0)
	if b.hp <= 0 and b in bugs:
		bugs.erase(b)
		GameManager.add_score(5)
		Sfx.play("slime")
		fx.burst(b.pos, Color("8ee04a"), 16)

func _update_bugs(delta: float) -> void:
	wave_t -= delta
	if wave_t <= 0.0 and flow.size() > 1:
		wave += 1
		wave_t = 11.0 if got < target else 5.0
		var around := flow.keys().filter(func(c): return flow[c] >= 8 and center(c).distance_to(pos) > 300.0)
		if around.is_empty():
			around = flow.keys().filter(func(c): return flow[c] >= 5)
		if around:
			var c := center(around[rng.randi_range(0, around.size() - 1)])
			var small := rng.randf() < 0.4
			for i in mini(18 - bugs.size(), 5 if small else 2 + mini(wave / 3, 2)):
				_spawn("swarmer" if small else "grunt", c + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12)))
			if wave % 4 == 0:
				_spawn("praetor", c)
	for b in bugs:
		b.hit -= delta
		b.cd -= delta
		var k: Dictionary = KINDS[b.kind]
		chase(b, pos, k.speed * delta, 13.0, 24.0, bugs)
		if b.pos.distance_to(pos) < 18.0 + k.size * 0.35 and b.cd <= 0.0:
			b.cd = 0.9
			hp -= k.dmg
			hurt_t = 0.2
			fx.shake(4.0)
			fx.burst(pos, Color("ff5a5a"), 7)
			shove(b, pos, 26.0, 13.0)

func _spawn(kind: String, p: Vector2) -> void:
	bugs.append({"pos": center(cell_at(p)) if _hits(p, 13.0) else p, "kind": kind, "hp": KINDS[kind].hp, "hit": 0.0, "cd": 0.4, "left": false})
	fx.puff(p, Color(0.5, 0.4, 0.3, 0.6))

func _update_pod(delta: float) -> void:
	if got < target:
		return
	pod_t -= delta
	if not pod_here:
		if pod_t <= 0.0:
			pod_here = true
			pod_t = 45.0
			for y in range(-1, 2):
				for x in range(-1, 2):
					_carve(home + Vector2i(x, y))
			fx.boom(center(home), 1.6)
			fx.shake(14.0)
	elif pos.distance_to(center(home)) < 46.0:
		finished = true
		GameManager.add_score(150 + int(hp / 2.0))
		fx.ring(center(home), Color("7dff8a"), 140.0)
		level_won.emit()
	elif pod_t <= 0.0:
		_lose()

func _lose() -> void:
	finished = true
	fx.burst(pos, Color("ff5a5a"), 28)
	fx.shake(9.0)
	level_lost.emit()

func _tiny(t: Vector2i, p: Vector2, size := 48.0, flip := false, tint := Color.WHITE) -> void:
	Kit.tile(self, DIR + "tiny.png", Rect2(t * 16, Vector2(16, 16)), p, Vector2(size, size), flip, tint)

func _cave(t: Vector2i, p: Vector2, tint := Color.WHITE) -> void:
	Kit.tile(self, DIR + "caves.png", Rect2(t * 17, Vector2(16, 16)), p, Vector2(48, 48), false, tint)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("120d1c"))
	var o := world_origin()
	draw_set_transform(o)
	var v := visible_cells()
	var rock := Color(0.72, 0.7, 1.3)
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			var p := center(c)
			var n := absi(x * 11 + y * 7 + x * y * 3)
			if cell(c) == FLOOR:
				_cave(Vector2i(16 + n % 4, 12), p, Color(0.62, 0.58, 0.85))
				if cell(c + Vector2i.UP) != FLOOR:
					draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 14)), Color(0, 0, 0, 0.35))
				if n % 13 == 0:
					_cave(Vector2i(n % 4, 3), p, Color(0.6, 1.1, 1.3))
				elif n % 17 == 0:
					_cave(Vector2i(6, 2), p)
			elif _inner(c):
				var face_on := cell(c + Vector2i.DOWN) == FLOOR
				if face_on:
					_cave(Vector2i(8 + n % 4, 8 if n % 4 == 0 else 7), p, rock)
				else:
					_cave(Vector2i(8 + n % 4, 7), p, Color(0.44, 0.4, 0.85))
				for d in DIRS4:
					if cell(c + d) == FLOOR and d != Vector2i.DOWN:
						var side := Vector2(absf(d.y), absf(d.x)) * 48.0
						draw_rect(Rect2(p + Vector2(d) * 21.0 - side / 2.0 - Vector2(absf(d.x), absf(d.y)) * 3.0, side + Vector2(absf(d.x), absf(d.y)) * 6.0), Color("c9b6e8"))
				if gems.has(c):
					_cave(GEMS[gems[c]], p, Color(1.3, 1.3, 1.3))
				if c == dig_cell and dig_t > 0.0:
					_cave(Vector2i(9 + int(dig_t * 6.0) % 3, 8), p, Color(0.8, 0.7, 0.9))
			else:
				draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 48)), Color("0c0814"))
	for c in health:
		Kit.glow(self, center(c), 34, Color(1, 0.4, 0.5, 0.5))
		_tiny(Vector2i(7, 9), center(c), 40.0)
	if got >= target:
		var hp0 := center(home)
		var drop := 0.0 if pod_here else -maxf(0.0, pod_t - 0.0) * 700.0
		Kit.glow(self, hp0, 90 + 15 * sin(anim_t * 6.0), Color(0.4, 1.0, 0.5, 0.7))
		if pod_here or pod_t < 1.0:
			draw_texture_rect(Kit.art("pod", POD_ART, {"R": "e2443c", "W": "ffffff", "K": "2a2433", "G": "aab6c8", "B": "4fb4e8", "D": "5a6478", "Y": "ffd84a"}), Rect2(hp0 + Vector2(-42, -62 + drop), Vector2(84, 96)), false)
	for b in bugs:
		var k: Dictionary = KINDS[b.kind]
		var wob := Vector2(sin(anim_t * 22.0 + b.pos.y) * 1.5, absf(sin(anim_t * 14.0 + b.pos.x)) * -3.0)
		Kit.glow(self, b.pos + Vector2(0, k.size * 0.35), k.size * 0.45, Color(0, 0, 0, 0.6))
		_tiny(k.t, b.pos + wob, k.size, b.left, Color(4, 4, 4) if b.hit > 0.0 else k.tint)
	for g in bombs:
		Kit.glow(self, g.pos, 26, Color(1.0, 0.4, 0.2, 0.9) if fmod(g.t, 0.16) < 0.08 else Color(1, 1, 1, 0.3))
		draw_texture_rect(Kit.art("nade", NADE, NADE_COLORS), Rect2(g.pos - Vector2(9, 9), Vector2(18, 18)), false)
	for s in shots:
		var d: Vector2 = s.vel.normalized()
		Kit.glow(self, s.pos, 16, Color(1.0, 0.8, 0.3, 0.7))
		draw_line(s.pos - d * 16.0, s.pos + d * 4.0, Color("fff0b0"), 3.0)
	if hp > 0.0:
		var hop := absf(sin(anim_t * 11.0)) * 4.0 if walking else 0.0
		var p := pos - Vector2(0, hop)
		Kit.glow(self, pos + Vector2(0, 19), 24, Color(0, 0, 0, 0.7))
		Kit.figure(self, DIR + "chars.png", [Vector2i(0, 9), Vector2i(27, 0)], p, 48.0, left, Color(3, 1.4, 1.4) if hurt_t > 0.0 else Color.WHITE)
		var a := face.angle()
		draw_set_transform(o + p + face * 14.0 + Vector2(0, 7), a, Vector2(1, -1 if left else 1))
		if dig_t > 0.0:
			draw_set_transform(o + p + face * 22.0 + Vector2(0, 5), a + 0.8 + sin(anim_t * 26.0) * 0.7)
			_cave(Vector2i(15, 15), Vector2.ZERO)
		else:
			draw_texture_rect(Kit.art("gun", ["..KKKKKK..", "KKGGGGGGKK", "KBBGGKKK..", "KBKKK....."], {"K": "1a1622", "G": "8a96a8", "B": "8a5a34"}), Rect2(-10, -6, 30, 12), false)
			if fire_t > 0.09:
				Kit.glow(self, Vector2(26, 0), 20, Color(1.0, 0.85, 0.4))
		draw_set_transform(o)
	var lights: Array = [[pos, 210.0, 0.85], [pos + face * 130.0, 230.0, 0.6]]
	for c in gems:
		if Rect2(cam, VIEW).grow(60).has_point(center(c)):
			lights.append([center(c), 85.0, 0.45])
			Kit.glow(self, center(c), 40, Color(GLOWS[gems[c]], 0.3))
	for s in shots:
		lights.append([s.pos, 90.0, 0.4])
	for g in bombs:
		lights.append([g.pos, 130.0, 0.5])
	if got >= target:
		lights.append([center(home), 260.0, 1.0])
	draw_darkness(lights, Color(0.03, 0.01, 0.08, 0.84))
	fx.draw(self)
	if got >= target:
		var d := center(home) - pos
		if d.length() > 200.0:
			var p := pos + d.normalized() * 90.0
			var side := d.normalized().orthogonal() * 12.0
			draw_colored_polygon(PackedVector2Array([p + d.normalized() * 22.0, p + side, p - side]), Color("7dff8a"))
	draw_set_transform(Vector2.ZERO)
	Kit.figure(self, DIR + "chars.png", [Vector2i(0, 9), Vector2i(27, 0)], Vector2(30, 28), 48.0)
	UiTheme.bar(self, Rect2(60, 18, 180, 16), hp / 100.0, Color("ff5a5a") if hp < 35.0 else Color("5fd35f"))
	_cave(GEMS[0], Vector2(280, 26))
	UiTheme.text(self, Vector2(306, 34), "%d/%d" % [mini(got, target), target], 16, Color("7dff8a") if got >= target else Color("e0a8ff"))
	for i in grenades:
		draw_texture_rect(Kit.art("nade", NADE, NADE_COLORS), Rect2(404 + i * 28, 15, 24, 24), false)
	UiTheme.text(self, Vector2(944, 34), "%d s" % ceili(time_left), 15, Color("ff6b6b") if time_left < 25 else Color.WHITE, 1)
	if got >= target:
		var fr := SaveSystem.lang == "fr"
		UiTheme.text(self, Vector2(480, 70), (("Départ dans %d s" if fr else "Leaving in %d s") if pod_here else ("Capsule dans %d s" if fr else "Pod in %d s")) % ceili(pod_t), 18, Color("7dff8a"), 0)
