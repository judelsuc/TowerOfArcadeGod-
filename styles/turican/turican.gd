extends "res://styles/side_base.gd"
## Turican : grand niveau, éclair qui cherche ses proies, et le guerrier qui roule en boule.

const INFO := {
	"title": "Boulons et Canons",
	"title_en": "Nuts and Guns",
	"fr": "←→   Haut ou X : sauter   Espace : tirer   Bas : boule   Maj : éclair",
	"en": "←→   Up or X: jump   Space: fire   Down: wheel   Shift: lightning",
	"goal_fr": "Traverse la base en roulant dans les tunnels, puis détruis le vaisseau gardien.",
	"goal_en": "Cross the base, roll through the tunnels, then destroy the guardian ship.",
}

const RUN := 235.0
const JUMP := 660.0
const BOLT := 300.0
const LAVA_Y := 512.0

var world_len := 4000.0
var tunnels: Array = []   # [x0, x1, y du sol]
var foes: Array = []
var bullets: Array = []
var ebullets: Array = []
var gems: Array = []
var pods: Array = []
var boss := {"on": false, "pos": Vector2.ZERO, "hp": 24, "t": 0.0, "cd": 2.0, "flash": 0.0}
var fire_cd := 0.0
var energy := 1.0
var wheel := false
var spin := 0.0
var spread := false
var target = null
var safe := Vector2.ZERO

func setup(data: LevelData) -> void:
	init_side(data, 1900)
	hp = 5
	hp_max = 5
	time_left = maxf(100.0, data.params.get("tu_time", 120.0)) + 20.0
	_generate(int(data.params.get("tu_wave", 12)))
	feet = Vector2(90, 420)
	safe = feet
	pose_man()

func _generate(wave: int) -> void:
	var y := 420.0
	var x := add_ground(-200, y, 620)
	var bag := [0, 1, 2, 3, 0, 1, 2]
	for i in bag.size():
		var j := rng.randi_range(i, bag.size() - 1)
		var k: int = bag[j]
		bag[j] = bag[i]
		match k:
			0:  # lave, avec un pont au milieu
				plats.append(Rect2(x + 130, y - 30, 130, 16))
				gems.append({"pos": Vector2(x + 195, y - 70), "on": true})
				x += 390
				x = add_ground(x, y, 230)
			1:  # tunnel bas : passer en boule
				x = add_ground(x, y, 520)
				var a := x - 400
				walls.append(Rect2(a, y - 230, 260, 194))
				tunnels.append([a, a + 260, y])
				for g in 4:
					gems.append({"pos": Vector2(a + 40 + g * 60, y - 16), "on": true})
			2:  # marche et tourelle
				x = add_ground(x, y, 140)
				var up := 80.0 if y > 340.0 else -80.0
				y -= up
				x = add_ground(x, y, 380)
				foes.append(_foe("turret", Vector2(x - 90, y)))
				pods.append({"pos": Vector2(x - 250, y - 120), "open": false, "on": true, "vy": 0.0})
			3:  # petits sauts
				for g in 2:
					x += 150
					x = add_ground(x, y - 30 * g, 120)
				x += 130
				x = add_ground(x, y, 260)
		foes.append(_foe("robot", Vector2(x - (170 if k == 2 else 60), y)))
	x = add_ground(x, y, 900)
	for i in clampi(wave / 3, 3, 6):
		foes.append(_foe("ufo", Vector2(900 + (x - 1800) * (i + rng.randf()) / 6.0, 200)))
	world_len = x - 900.0
	boss.pos = Vector2(world_len + 720, 260)

func _foe(kind: String, p: Vector2) -> Dictionary:
	return {"kind": kind, "pos": p, "home": p.x, "v": -60.0, "hp": {"robot": 3, "turret": 4, "ufo": 2}[kind], "cd": rng.randf_range(0.8, 1.8), "t": rng.randf() * 6.0, "face": -1, "flash": 0.0, "dead": false}

func body(e: Dictionary) -> Rect2:
	match e.kind:
		"robot": return Rect2(e.pos + Vector2(-16, -56), Vector2(32, 56))
		"turret": return Rect2(e.pos + Vector2(-22, -44), Vector2(44, 44))
	return Rect2(e.pos - Vector2(24, 18), Vector2(48, 36))

func _under_roof() -> bool:
	for w: Rect2 in walls:
		if w.intersects(box(feet, hw, 52.0).grow_individual(0, 0, 0, -2)):
			return true
	return false

func tick(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	var want := Input.is_action_pressed("ui_down") and (on_ground or wheel) and (energy > 0.05 or wheel)
	if want or (wheel and _under_roof()):
		if not wheel:
			wheel = true
			fx.ring(feet + Vector2(0, -14), Color("7fe8ff"), 26.0)
		tall = 28.0
		hw = 13.0
		energy = maxf(0.0, energy - 0.22 * delta)
		if energy <= 0.0 and not _under_roof():
			wheel = false
	elif wheel:
		wheel = false
	if not wheel:
		tall = 52.0
		hw = 10.0
		energy = minf(1.0, energy + 0.12 * delta)
	run(RUN * (1.25 if wheel else 1.0), delta)
	spin += vel.x * delta / 14.0
	if not wheel:
		jump("jump", JUMP, delta)
	move(delta)
	feet.x = clampf(feet.x, 14.0, world_len + 860.0)
	if on_ground:
		for w: Rect2 in walls:
			if feet.x > w.position.x + 30 and feet.x < w.end.x - 30 and absf(feet.y - w.position.y) < 2 and not _under_roof():
				safe = feet
	pose_man()
	_weapons(delta)
	_update_foes(delta)
	_update_boss(delta)
	_items(delta)
	if finished:
		return
	if feet.y - 10 > LAVA_Y:
		fx.burst(feet, Color("ff8030"), 24, 300.0)
		fx.shake(7.0)
		hp -= 1
		invuln = 1.5
		vel = Vector2.ZERO
		if hp <= 0:
			die()
		else:
			feet = safe + Vector2(0, -30)
	follow_x(world_len + 860.0, delta, 110.0)

func _weapons(delta: float) -> void:
	target = null
	if Input.is_action_pressed("btn_c") and energy > 0.02 and not wheel:
		energy = maxf(0.0, energy - 0.3 * delta)
		var eye := feet + Vector2(0, -34)
		var best := BOLT
		for e in foes:
			var d := eye.distance_to(body(e).get_center())
			if not e.dead and d < best:
				best = d
				target = e
		if boss.on and eye.distance_to(boss.pos) < best + 40.0:
			target = boss
		if target != null and frame(1000000, 8.0) != frame(1000000, 8.0, -delta * 8.0):
			_hit_foe(target, 1)
	elif Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and not wheel:
		fire_cd = 0.17
		strike(man, "punch", 0.15)
		for a in ([-0.2, 0.0, 0.2] if spread else [0.0]):
			bullets.append({"pos": feet + Vector2(face * 24, -34), "vel": Vector2(face * 680, 0).rotated(a), "dead": false})
			Sfx.play("gun", 1.2)
	for b in bullets:
		b.pos += b.vel * delta
		if absf(b.pos.x - feet.x) > 640:
			b.dead = true
		for p in pods:
			if p.on and not p.open and b.pos.distance_to(p.pos) < 26:
				p.open = true
				b.dead = true
				fx.burst(p.pos, Color("9ad8ff"), 16)
		for e in foes:
			if not e.dead and not b.dead and body(e).grow(4).has_point(b.pos):
				b.dead = true
				_hit_foe(e, 1)
		if boss.on and not b.dead and boss_box().has_point(b.pos):
			b.dead = true
			_hit_foe(boss, 1)
		for w: Rect2 in walls:
			if not b.dead and w.has_point(b.pos):
				b.dead = true
				fx.burst(b.pos, Color("ffe36b"), 4, 120.0, 2.0)
	bullets = bullets.filter(func(b): return not b.dead)

func boss_box() -> Rect2:
	return Rect2(boss.pos - Vector2(74, 56), Vector2(148, 112))

func _hit_foe(e: Dictionary, n: int) -> void:
	e.hp -= n
	e.flash = 0.1
	if e == boss:
		fx.burst(boss.pos + Vector2(-50, rng.randf_range(-30, 30)), Color("ffb060"), 5)
		if boss.hp <= 0 and not finished:
			boss.on = false
			for i in 5:
				fx.boom(boss.pos + Vector2(rng.randf_range(-70, 70), rng.randf_range(-50, 50)), 1.6)
			fx.shake(12.0)
			end(true, 350 + int(time_left))
		return
	if e.hp <= 0:
		e.dead = true
		GameManager.add_score(15)
		var c := body(e).get_center()
		fx.popup(c + Vector2(-12, -34), "+15")
		fx.boom(c, 0.9)
		fx.shake(3.0)

func _shoot_at(from: Vector2, speed: float, a := 0.0) -> void:
	Sfx.play("zap")
	ebullets.append({"pos": from, "vel": (feet + Vector2(0, -26) - from).normalized().rotated(a) * speed, "dead": false})

func _update_foes(delta: float) -> void:
	for e in foes:
		if e.dead:
			continue
		e.t += delta
		e.flash = maxf(0.0, e.flash - delta)
		var dx: float = feet.x - e.pos.x
		if absf(dx) > 620:
			continue
		e.cd -= delta
		match e.kind:
			"robot":
				e.pos.x += e.v * delta
				if absf(e.pos.x - e.home) > 45.0:
					e.v = 60.0 * signf(e.home - e.pos.x)
				e.face = int(signf(dx))
				if e.cd <= 0.0 and absf(dx) < 430:
					e.cd = rng.randf_range(1.8, 2.6)
					Sfx.play("zap")
					ebullets.append({"pos": e.pos + Vector2(e.face * 24, -32), "vel": Vector2(e.face * 250, 0), "dead": false})
			"turret":
				if e.cd <= 0.0 and absf(dx) < 480:
					e.cd = 2.1
					_shoot_at(e.pos + Vector2(0, -46), 220.0)
			"ufo":
				e.pos.x += clampf(dx, -1, 1) * 80.0 * delta
				e.pos.y = 215.0 + 45.0 * sin(e.t * 1.7)
				if e.cd <= 0.0 and absf(dx) < 260:
					e.cd = 2.4
					_shoot_at(e.pos + Vector2(0, 16), 200.0)
		if box().grow(-2).intersects(body(e)):
			if wheel:
				_hit_foe(e, 9)
			else:
				hurt(e.pos.x)
	foes = foes.filter(func(e): return not e.dead)
	for b in ebullets:
		b.pos += b.vel * delta
		if absf(b.pos.x - feet.x) > 700 or b.pos.y > 560 or b.pos.y < -60:
			b.dead = true
		for w: Rect2 in walls:
			if w.has_point(b.pos):
				b.dead = true
		if not b.dead and box().grow(3).has_point(b.pos):
			b.dead = true
			if not wheel:
				hurt(b.pos.x)
	ebullets = ebullets.filter(func(b): return not b.dead)

func _update_boss(delta: float) -> void:
	if not boss.on:
		if feet.x > world_len + 80 and boss.hp > 0:
			boss.on = true
			fx.shake(8.0)
		return
	boss.t += delta
	boss.flash = maxf(0.0, boss.flash - delta)
	var y: float = walls.back().position.y - 130.0
	boss.pos = Vector2(world_len + 700 + 60 * sin(boss.t * 0.7), y + 75.0 * sin(boss.t * 1.3))
	boss.cd -= delta
	if boss.cd <= 0.0:
		boss.cd = 1.9 if boss.hp > 12 else 1.5
		for a in ([-0.25, 0.25] if int(boss.t) % 2 else [0.0]):
			_shoot_at(boss.pos + Vector2(-60, 20), 240.0, a)
	if boss_box().grow(-10).intersects(box()):
		hurt(boss.pos.x)

func _items(delta: float) -> void:
	for g in gems:
		if g.on and box().grow(12).has_point(g.pos):
			g.on = false
			GameManager.add_score(5)
			energy = minf(1.0, energy + 0.1)
			Sfx.play("glass")
			fx.burst(g.pos, Color("7fe8ff"), 8, 140.0, 3.0)
	for p in pods:
		if p.on and p.open:
			p.vy = minf(p.vy + 900 * delta, 400)
			for w: Rect2 in walls:
				if w.has_point(p.pos + Vector2(0, 20)):
					p.vy = 0.0
			p.pos.y += p.vy * delta
			if box().grow(14).has_point(p.pos):
				p.on = false
				spread = true
				hp = mini(hp + 1, hp_max)
				energy = 1.0
				fx.popup(p.pos, loc("TIR TRIPLE", "SPREAD SHOT"))
				Sfx.play("power")
				fx.ring(p.pos, Color("7fe8ff"), 50.0)

func paint() -> void:
	sky(Color("120a2e"), Color("7a2a5c"))
	for i in 46:
		var sx := fposmod(i * 173.7 - cam.x * 0.03, PW)
		draw_circle(Vector2(sx, fmod(i * 97.3, 330.0)), 1.0 + (i % 3) * 0.5, Color(1, 1, 1, 0.35 + 0.3 * sin(clock_fx * 2.0 + i)))
	spr("bg/moonFull", cam + Vector2(760 - cam.x * 0.02, 110), Vector2(150, 150), false, Color("ffb890"))
	spr("bg/moonFull", cam + Vector2(240 - cam.x * 0.012, 80), Vector2(54, 54), false, Color("8fd0ff"))
	for l in 2:
		for i in 6:
			var w := 420.0 - l * 60.0
			var x := fposmod(i * w * 0.8 - cam.x * (0.1 + l * 0.12), w * 4.8) - w * 0.5
			spr("bg/mountain" + ["A", "C", "B"][i % 3], cam + Vector2(x, 390 + l * 70), Vector2(w, 400 - l * 60), i % 2 == 0, [Color("4a2458"), Color("2f1844")][l])
	for i in int(world_len / 520) + 3:
		# Pylônes et tuyaux de la base, juste derrière l'action.
		var x := i * 520.0 + 120.0
		tiled("scifi/spaceBuilding_006", Rect2(x, 330, 100, 200), Vector2(100, 100), Color(0.45, 0.4, 0.62))
		tiled("scifi/spaceBuilding_016", Rect2(x - 210, 352, 210, 16), Vector2(70, 16), Color(0.5, 0.45, 0.65))
	var lava := Rect2(cam.x - 20, LAVA_Y - 8, PW + 40, 40)
	tiled("tiles/lava_top", Rect2(lava.position + Vector2(sin(clock_fx * 1.5) * 10, 0), lava.size), Vector2(40, 40))
	for w: Rect2 in walls:
		if not seen(w):
			continue
		draw_rect(view(w), Color("1c1830"))
		tiled("scifi/spaceBuilding_002", Rect2(w.position, Vector2(w.size.x, minf(w.size.y, 240))), Vector2(44, 44), Color(0.55, 0.62, 0.8))
		tiled("scifi/spaceBuilding_002", Rect2(w.position, Vector2(w.size.x, minf(44, w.size.y))), Vector2(44, 44), Color(0.9, 0.98, 1.0))
		if w.size.y < 200.0:
			for i in int(w.size.x / 44):
				spr("tiles/laserPurpleDot", Vector2(w.position.x + 22 + i * 44, w.end.y - 5), Vector2(20, 20), false, Color("7fe8ff"))
	for p: Rect2 in plats:
		tiled("scifi/spaceBuilding_001", Rect2(p.position, Vector2(p.size.x, 28)), Vector2(43, 28))
	for t in tunnels:
		spr("tiles/sign_right", Vector2(t[0] - 40, t[2] - 20), Vector2(40, 40))
	for g in gems:
		if g.on:
			spr("tiles/gem_blue", g.pos + Vector2(0, 3 * sin(clock_fx * 4 + g.pos.x)), Vector2(34, 34))
	for p in pods:
		if p.on:
			if p.open:
				spr("tiles/star", p.pos, Vector2(42, 42), false, Color("9affff"), sin(clock_fx * 4) * 0.2)
			else:
				spr("tiles/block_exclamation", p.pos + Vector2(0, 5 * sin(clock_fx * 3)), Vector2(42, 42))
	for e in foes:
		var tint := Color(3, 3, 3) if e.flash > 0.0 else Color.WHITE
		match e.kind:
			"robot":
				stand("perso/robot_" + ("attack1" if e.cd > 1.7 or e.cd < 0.25 else "walk%d" % (frame(4, 8, e.t) * 2)), e.pos, 66, e.face < 0, tint)
			"turret":
				spr("scifi/spaceBuilding_002", e.pos + Vector2(0, -14), Vector2(48, 30), false, tint)
				var a: float = (feet + Vector2(0, -26) - e.pos - Vector2(0, -36)).angle() + PI / 2
				spr("scifi/spaceBuilding_011", e.pos + Vector2(0, -36), Vector2(40, 48), false, tint, a)
			"ufo":
				spr("scifi/ufoRed", e.pos, Vector2(54, 44), false, tint, sin(e.t * 3) * 0.15)
	if boss.on:
		var tint := Color(1.6, 1.4, 1.4) if boss.flash > 0.0 else Color(1.0, 0.75, 0.8)
		draw_circle(boss.pos - cam + Vector2(84, 0), 18 + 5 * sin(clock_fx * 30), Color(1, 0.5, 0.2, 0.6))
		spr("scifi/enemyBlack4", boss.pos, Vector2(150, 180), false, tint, PI / 2)
	for b in bullets:
		spr("tiles/laserRedHorizontal", b.pos, Vector2(40, 40), false, Color("9affff"), b.vel.angle())
	for b in ebullets:
		orb(b.pos, 6, Color("ff5a7a"))
	if target != null:
		_draw_bolt(feet + Vector2(face * 16, -34) - cam, (boss.pos if target == boss else body(target).get_center()) - cam)
	if wheel:
		var c := feet + Vector2(0, -15)
		draw_circle(c - cam, 21, Color(0.5, 0.95, 1.0, 0.25))
		if invuln <= 0.0 or frame(2, 12) == 0:
			spr("tiles/saw", c, Vector2(42, 42), false, player_col().lightened(0.3), spin)
			spr("scifi/ufoYellow", c, Vector2(24, 24), false, player_col(), spin)
	else:
		draw_hero()
	fx.draw(self, -cam)
	draw_hearts()
	if boss.on:
		UiTheme.bar(self, Rect2(300, 16, 360, 12), boss.hp / 24.0, Color("ff4a5a"))
	else:
		draw_progress(feet.x / world_len)
	UiTheme.bar(self, Rect2(16, 40, 120, 8), energy, Color("5fd8ff"))
	draw_clock()

func _draw_bolt(a: Vector2, b: Vector2) -> void:
	for k in 2:
		var pts := PackedVector2Array()
		for i in 11:
			var p := a.lerp(b, i / 10.0)
			if i > 0 and i < 10:
				p += Vector2(sin(clock_fx * 70 + i * 2.7 + k * 2), cos(clock_fx * 61 + i * 3.9 + k)) * 11.0
			pts.append(p)
		draw_polyline(pts, Color(0.4, 0.8, 1.0, 0.45), 9.0)
		draw_polyline(pts, Color.WHITE, 2.5)
	draw_circle(b, 12, Color(0.7, 0.95, 1.0, 0.6))
