extends "res://styles/side_base.gd"
## Contra : tir continu dans huit directions, soldats, tourelles, arme S, forteresse finale.

const INFO := {
	"title": "Jungle et Gros Bras",
	"title_en": "Jungle Biceps",
	"fr": "Flèches : courir, viser, se coucher   X : sauter   Espace : tirer (maintenir)",
	"en": "Arrows: run, aim, lie down   X: jump   Space: shoot (hold)",
	"goal_fr": "Traverse la jungle et détruis le cœur de la forteresse.",
	"goal_en": "Cross the jungle and destroy the core of the fortress.",
}

const RUN := 220.0
const JUMP := 660.0
const SHOT := 640.0
const CORE_HP := 16

var enemies: Array = []  # {kind: runner|sniper|turret, pos, vel, hp, cd, t, flash, dead}
var bullets: Array = []
var ebullets: Array = []
var pods: Array = []
var spread := false
var aim := Vector2.RIGHT
var fire_cd := 0.0
var spawn_t := 2.0
var world_len := 5000.0
var safe := Vector2.ZERO
var core := {}
var prone := false

func setup(data: LevelData) -> void:
	init_side(data, 4141)
	time_left = data.params.get("ct_time", 90.0) + 50.0
	hp = 5
	hp_max = 5
	_generate()
	feet = Vector2(110, 430)
	safe = feet
	pose_man()

func _generate() -> void:
	var y := 430.0
	var x := add_ground(-100, y, 700)
	for i in 9:
		if rng.randf() < 0.55:
			x += rng.randf_range(90, 150)
			y = clampf(y + [-50.0, 0.0, 50.0][rng.randi_range(0, 2)], 370, 450)
		var w := rng.randf_range(360, 520)
		var x0 := x
		x = add_ground(x, y, w)
		match rng.randi_range(0, 3):
			0:
				plats.append(Rect2(x0 + 70, y - 110, w - 150, 16))
				_enemy("sniper", Vector2(x0 + w - 130, y - 110), 2)
			1:
				_enemy("turret", Vector2(x0 + w * 0.6, y), 4)
			2:
				_enemy("sniper", Vector2(x0 + w * 0.7, y), 2)
			3:
				plats.append(Rect2(x0 + 60, y - 100, 150, 16))
				plats.append(Rect2(x0 + 230, y - 190, 150, 16))
				_enemy("turret", Vector2(x0 + 310, y - 190), 4)
		if i in [1, 4, 7]:
			pods.append({"pos": Vector2(x0 + 100, y - 170), "t": rng.randf() * 6.0, "open": false, "vy": 0.0})
	x = add_ground(x, y, 900)
	world_len = x
	core = {"pos": Vector2(x - 210, y - 80), "hp": CORE_HP, "y": y, "cd": 1.5, "n": 0, "on": false, "flash": 0.0}
	walls.append(Rect2(x - 190, -200, 300, y + 200))

func _enemy(kind: String, pos: Vector2, life: int) -> void:
	enemies.append({"kind": kind, "pos": pos, "vel": Vector2.ZERO, "hp": life, "cd": rng.randf_range(0.6, 1.6), "t": 0.0, "flash": 0.0, "dead": false})

func body(e: Dictionary) -> Rect2:
	return box(e.pos, 20, 46) if e.kind == "turret" else box(e.pos, 13, 56)

func muzzle() -> Vector2:
	return feet + Vector2(face * 6, -12 if prone else -36) + aim * 24.0

func tick(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	var dx := dir_x()
	var dy := Input.get_axis("ui_up", "ui_down")
	prone = on_ground and dy > 0.0 and dx == 0.0
	tall = 24.0 if prone else 52.0
	if prone:
		vel.x = 0.0
	else:
		run(RUN, delta)
	if dx != 0.0:
		aim = Vector2(dx, dy).normalized()
	elif dy < 0.0:
		aim = Vector2.UP
	elif dy > 0.0 and not on_ground:
		aim = Vector2.DOWN
	else:
		aim = Vector2(face, 0)
	jump("btn_b", JUMP, delta)
	move(delta)
	feet.x = maxf(feet.x, 14.0)
	if on_ground and touching == 0:
		for w: Rect2 in walls:
			if feet.x > w.position.x + 30 and feet.x < w.end.x - 30 and absf(feet.y - w.position.y) < 2:
				safe = feet
	pose_man()
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.17
		for a in ([-0.24, 0.0, 0.24] if spread else [0.0]):
			Sfx.play("gun")
			bullets.append({"pos": muzzle(), "vel": aim.rotated(a) * SHOT, "dead": false})
	_spawn(delta)
	_update_enemies(delta)
	_update_core(delta)
	_update_bullets(delta)
	_update_pods(delta)
	follow_x(world_len - 60.0, delta, 110.0)
	if finished:
		return
	if feet.y > PH + 40:
		hp -= 1
		invuln = 2.0
		vel = Vector2.ZERO
		fx.shake(6.0)
		if hp <= 0:
			feet.y = PH - 10
			die()
		else:
			feet = safe + Vector2(0, -60)

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if spawn_t > 0.0:
		return
	spawn_t = rng.randf_range(1.6, 2.8)
	var x := cam.x + PW + 30.0
	if core.on or x > core.pos.x:
		x = core.pos.x + 10.0
		if not core.on:
			return
	for w: Rect2 in walls:
		if x > w.position.x + 10 and x < w.end.x - 10 and w.position.y > 0.0:
			_enemy("runner", Vector2(x, w.position.y), 1)

func _update_enemies(delta: float) -> void:
	for e in enemies:
		e.t += delta
		e.flash = maxf(0.0, e.flash - delta)
		if e.pos.x > cam.x + PW + 60:
			continue
		if e.pos.x < cam.x - 120 or e.pos.y > PH + 80:
			e.dead = true
			continue
		if e.kind == "runner":
			e.vel.x = -135.0
			e.vel.y += gravity * delta
			var s := slide(e.pos, e.vel, 10, 50, delta)
			if s.ground and solids(Rect2()).all(func(w: Rect2) -> bool: return not w.has_point(s.pos + Vector2(-26, 6))):
				s.vel.y = -480.0
			e.pos = s.pos
			e.vel = s.vel
		else:
			e.cd -= delta
			if e.cd <= 0.0 and absf(e.pos.x - feet.x) < 620:
				e.cd = 1.9 if e.kind == "sniper" else 1.5
				_shoot(e.pos + Vector2(0, -34))
		if body(e).grow(-4).intersects(box()):
			hurt(e.pos.x)

func _shoot(from: Vector2) -> void:
	var d := (feet + Vector2(0, -26) - from).normalized()
	Sfx.play("gun", 0.75)
	ebullets.append({"pos": from + d * 26.0, "vel": d * 230.0, "dead": false})
	fx.burst(from + d * 26.0, Color("ffb060"), 5, 90.0, 3.0, 0.0)

func _update_core(delta: float) -> void:
	core.flash = maxf(0.0, core.flash - delta)
	if not core.on:
		core.on = core.pos.x - feet.x < 620
		return
	core.cd -= delta
	if core.cd <= 0.0:
		core.cd = 1.1
		core.n += 1
		_shoot(cannon(core.n % 2))

func cannon(i: int) -> Vector2:
	return Vector2(core.pos.x - 6, core.y - (190.0 if i == 0 else 135.0))

func _update_bullets(delta: float) -> void:
	for b in bullets:
		b.pos += b.vel * delta
		if not Rect2(cam.x - 20, -40, PW + 40, PH + 80).has_point(b.pos):
			b.dead = true
			continue
		for e in enemies:
			if not e.dead and body(e).grow(4).has_point(b.pos):
				b.dead = true
				e.hp -= 1
				e.flash = 0.1
				if e.hp <= 0:
					e.dead = true
					var points := 15 if e.kind == "runner" else 30
					GameManager.add_score(points)
					fx.popup(e.pos + Vector2(-16, -66), "+%d" % points)
					fx.boom(e.pos + Vector2(0, -26), 0.8 if e.kind != "turret" else 1.4)
				break
		for p in pods:
			if not p.open and p.pos.distance_to(b.pos) < 26:
				p.open = true
				b.dead = true
				fx.boom(p.pos, 0.6)
		if b.pos.distance_to(core.pos) < 30 or b.pos.x > core.pos.x + 16 and b.pos.y < core.y:
			b.dead = true
			if b.pos.distance_to(core.pos) < 40:
				core.hp -= 1
				core.flash = 0.1
				fx.burst(b.pos, Color("ff6688"), 6)
				if core.hp <= 0 and not finished:
					fx.boom(core.pos, 3.0)
					fx.boom(core.pos + Vector2(40, -90), 2.0)
					fx.shake(16.0)
					end(true, 300 + int(time_left))
		elif b.pos.y > 0 and walls.any(func(w: Rect2) -> bool: return w.has_point(b.pos)):
			b.dead = true
			fx.burst(b.pos, Color("ffe36b"), 4, 90.0, 2.5)
	for b in ebullets:
		b.pos += b.vel * delta
		if box().grow(-2).has_point(b.pos):
			b.dead = true
			hurt(b.pos.x)
		if absf(b.pos.x - feet.x) > 800 or b.pos.y > PH + 40 or walls.any(func(w: Rect2) -> bool: return w.position.y > 0 and w.has_point(b.pos)):
			b.dead = true
	bullets = bullets.filter(func(b): return not b.dead)
	ebullets = ebullets.filter(func(b): return not b.dead)
	enemies = enemies.filter(func(e): return not e.dead)

func _update_pods(delta: float) -> void:
	for p in pods:
		p.t += delta
		if p.open:
			p.vy = minf(p.vy + 700.0 * delta, 400.0)
			var y := landing_y(p.pos, p.pos + Vector2(0, p.vy * delta + 18), 12, walls + plats)
			if y == INF:
				p.pos.y += p.vy * delta
			if box().grow(14).has_point(p.pos):
				p.t = -1.0
				spread = true
				hp = mini(hp_max, hp + 1)
				GameManager.add_score(30)
				Sfx.play("power")
				fx.ring(p.pos, Color("ff88aa"), 60.0)
				fx.popup(p.pos + Vector2(-40, -20), "SPREAD!")
		elif p.pos.x < cam.x + PW:
			p.pos.y += sin(p.t * 3.0) * 40.0 * delta
	pods = pods.filter(func(p): return p.t >= 0.0 and p.pos.y < PH + 60)

func _gun(at: Vector2, d: Vector2, big := false) -> void:
	spr("tiles/raygunBig", at + d * 8.0, Vector2(54, 54) if big else Vector2(46, 46), d.x < 0, Color.WHITE, atan2(d.y, absf(d.x)) * (-1.0 if d.x < 0 else 1.0))

func paint() -> void:
	scenery("backgroundColorForest", 0.2, -190.0, 900.0, Color.WHITE, Color(0.75, 1, 0.9, 0.2))
	for i in 10:
		var x := fposmod(i * 190.0 - cam.x * 0.5, 1900.0) - 200.0
		stand("bg/" + ["treePalm", "tree", "treePalm", "treePine"][i % 4], cam + Vector2(x, 520), 210.0 + (i * 37) % 90, i % 2 == 0, Color(0.55, 0.85, 0.75))
	for i in 25:
		var x := i * 40.0 - fposmod(cam.x, 40.0)
		draw_texture_rect(Sprites.tex(ART + "tiles/water_top.png"), Rect2(x, 488 + 3 * sin(clock_fx * 2.0), 41, 41), false)
		draw_texture_rect(Sprites.tex(ART + "tiles/water.png"), Rect2(x, 528, 41, 41), false)
	for w: Rect2 in walls:
		if w.position.y > 0.0:
			ground(w, "grass")
			for i in int(w.size.x / 130.0):
				stand(["tiles/bush", "tiles/grass", "tiles/rock", "tiles/mushroom_brown"][(i + int(w.size.x)) % 4], Vector2(w.position.x + 60 + i * 130, w.position.y + 3), 46)
	for p: Rect2 in plats:
		tiled("tiles/bridge_logs", Rect2(p.position, Vector2(p.size.x, 36)), Vector2(36, 36))
	_draw_core()
	for p in pods:
		if p.open:
			spr("tiles/gem_red", p.pos, Vector2(60, 60))
			text(p.pos - cam + Vector2(0, 5), "S", 12, Color.WHITE, 0)
		else:
			spr("foes/bee_" + ["a", "b"][frame(2, 12)], p.pos, Vector2(56, 56), true)
			spr("tiles/gem_red", p.pos + Vector2(0, 26), Vector2(34, 34))
	for e in enemies:
		var tint := Color(2, 2, 2) if e.flash > 0.0 else Color.WHITE
		var d: Vector2 = (feet - e.pos).normalized()
		if e.kind == "runner":
			stand("perso/soldier_walk%d" % (frame(2, 8, e.pos.y) + 1), e.pos, 64, true, tint)
		elif e.kind == "sniper":
			stand("perso/soldier_" + ("hold1" if e.cd < 0.4 else "stand"), e.pos, 64, d.x < 0, tint)
			_gun(e.pos + Vector2(signf(d.x) * 16, -28), d)
		else:
			_gun(e.pos + Vector2(0, -34) + d * 14.0, d, true)
			spr("tiles/block_strong_danger" + ("_active" if e.cd < 0.4 else ""), e.pos + Vector2(0, -22), Vector2(44, 44), false, tint)
	for b in bullets:
		orb(b.pos, 4, Color("ffe36b"))
	for b in ebullets:
		orb(b.pos, 6, Color("ff4466"))
	var c := player_col()
	if prone and not man.ragdoll:
		if invuln <= 0.0 or int(invuln * 12.0) % 2 == 0:
			draw_set_transform(feet - cam + Vector2(-face * 24, -8), face * PI / 2.0, Vector2(man_scale, man_scale))
			man.pos = Vector2.ZERO
			man.draw_on(self, c, 5.0)
			draw_set_transform(Vector2.ZERO)
	else:
		draw_hero(c)
	if not man.ragdoll:
		_gun(feet + Vector2(face * 6, -12 if prone else -36) + aim * 8.0, aim)
	fx.draw(self, -cam)
	draw_hearts()
	if spread:
		spr("tiles/gem_red", cam + Vector2(200, 24), Vector2(44, 44))
		text(Vector2(200, 29), "S", 10, Color.WHITE, 0)
	if core.on:
		UiTheme.bar(self, Rect2(330, 18, 300, 12), core.hp / float(CORE_HP), Color("ff4466"))
	else:
		draw_progress(feet.x / (core.pos.x - 300.0))
	draw_clock()

func _draw_core() -> void:
	var r := Rect2(core.pos.x + 20, core.y - 260, 230, 260)
	if not seen(r):
		return
	tiled("tiles/bricks_grey", r, Vector2(46, 43), Color(0.75, 0.8, 0.9))
	for i in 5:
		spr("tiles/block_spikes", Vector2(r.position.x + 23 + i * 46, r.position.y - 14), Vector2(46, 46))
	for i in 2:
		var c := cannon(i)
		var d := (feet + Vector2(0, -26) - c).normalized()
		_gun(c + d * 12.0, d, true)
		spr("tiles/block_strong_danger_active", c + Vector2(26, 0), Vector2(48, 48))
	if core.hp > 0:
		spr("tiles/block_strong_empty", core.pos + Vector2(20, 0), Vector2(84, 84))
		var k := 1.0 + 0.06 * sin(clock_fx * 8.0)
		orb(core.pos + Vector2(20, 0), 22 * k, Color.WHITE if core.flash > 0.0 else Color("ff3355"))
	else:
		draw_circle(core.pos + Vector2(20, 0) - cam, 40, Color("1a1420"))
