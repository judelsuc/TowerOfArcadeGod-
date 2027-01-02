extends "res://styles/side_base.gd"
## Contra : tir continu dans huit directions, soldats, tourelles, arme S, forteresse finale.

const INFO := {
	"title": "Jungle et Gros Bras",
	"title_en": "Jungle Biceps",
	"fr": "Flèches : courir, viser, se coucher   X : sauter   Espace : tirer (maintenir)",
	"en": "Arrows: run, aim, lie down   X: jump   Space: shoot (hold)",
	"goal_fr": "Traverse la jungle et détruis ce qui t'attend au bout.",
	"goal_en": "Cross the jungle and destroy whatever waits at the end.",
}
const RULES := {
	"road": [["jungle", "", ""], ["bridges", "les ponts s'écroulent sous tes pieds", "bridges crumble under your feet"], ["mines", "chemin miné", "mined path"],
		["rocks", "des rochers dévalent", "rolling boulders"], ["napalm", "le feu te poursuit", "fire chases you"]],
	"troops": [["mix", "", ""], ["shields", "boucliers : tire quand ils visent", "shields: shoot when they aim"], ["lobbers", "lanceurs de grenades", "grenade throwers"], ["paras", "des paras tombent du ciel", "paratroopers from the sky"]],
	"gun": [["rifle", "", ""], ["laser", "laser qui transperce", "piercing laser"], ["flame", "lance-flammes : approche-toi", "flamethrower: get close"], ["homing", "balles à tête chercheuse", "homing bullets"]],
	"boss": [["core", "", ""], ["tank", "au bout : un char (saute ou couche-toi)", "at the end: a tank (jump or lie down)"], ["heli", "au bout : un hélico", "at the end: a helicopter"]],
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
var rules: Dictionary = {}
var spans: Array = []     # travées de pont : {r, t} ; t < 0 = intacte
var mines: Array = []
var rocks: Array = []
var rock_t := 3.0
var fire_x := -520.0
var grenades: Array = []  # {pos, vel, goal, dead}

func setup(data: LevelData) -> void:
	init_side(data, 4141)
	time_left = data.params.get("ct_time", 90.0) + 50.0
	rules = data.params.rules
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
		var frail: bool = rules.road == "bridges" and i % 2 == 0
		if frail:
			for k in 5:
				var r := Rect2(x + k * w / 5.0, y, w / 5.0, 16)
				plats.append(r)
				spans.append({"r": r, "t": -1.0})
			x += w
			y = clampf(y, 370, 430)
		else:
			x = add_ground(x, y, w)
			if rules.road == "mines":
				for k in 2:
					mines.append(Vector2(x0 + w * (0.3 + 0.42 * k) + rng.randf_range(-20, 20), y))
		match rng.randi_range(0, 3):
			0:
				plats.append(Rect2(x0 + 70, y - 110, w - 150, 16))
				_enemy("sniper", Vector2(x0 + w - 130, y - 110), 2)
			1:
				if not frail:
					_enemy("turret", Vector2(x0 + w * 0.6, y), 4)
			2:
				if not frail:
					_enemy("sniper", Vector2(x0 + w * 0.7, y), 2)
			3:
				plats.append(Rect2(x0 + 60, y - 100, 150, 16))
				plats.append(Rect2(x0 + 230, y - 190, 150, 16))
				_enemy("turret", Vector2(x0 + 310, y - 190), 4)
		if i in [1, 4, 7]:
			pods.append({"pos": Vector2(x0 + 100, y - 170), "t": rng.randf() * 6.0, "open": false, "vy": 0.0})
	x = add_ground(x, y, 900)
	world_len = x
	core = {"pos": Vector2(x - 210, y - 80), "hp": CORE_HP, "y": y, "cd": 1.5, "n": 0, "on": false, "flash": 0.0, "t": 0.0, "home": x - 210.0, "r": 40.0}
	match rules.boss:
		"core":
			walls.append(Rect2(x - 190, -200, 300, y + 200))
		"tank":
			core.pos.y = y - 40.0
			core.hp = 26
			core.r = 62.0
		"heli":
			core.pos.y = 130.0
			core.hp = 20
			core.r = 56.0
	core.max = core.hp

func _enemy(kind: String, pos: Vector2, life: int) -> void:
	if kind != "turret":
		if rules.troops == "shields":
			kind = "shield"
			life = 2
		elif rules.troops == "lobbers" and kind == "sniper":
			kind = "lobber"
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
		_fire()
	_spawn(delta)
	_update_enemies(delta)
	_update_road(delta)
	if finished:
		return
	_update_core(delta)
	_update_bullets(delta)
	_update_pods(delta)
	if rules.boss != "core":
		feet.x = minf(feet.x, world_len - 70.0)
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

func _fire() -> void:
	var b := {"pos": muzzle(), "vel": aim * SHOT, "dead": false, "dmg": 1.0, "life": 9.0, "pierce": false, "seen": []}
	match rules.gun:
		"laser":
			fire_cd = 0.42
			Sfx.play("laser", 0.9)
			b.merge({"vel": aim * 1100.0, "dmg": 2.5, "pierce": true}, true)
			bullets.append(b)
		"flame":
			fire_cd = 0.07
			if int(clock_fx * 15.0) % 3 == 0:
				Sfx.play("splash", 0.6, -6.0)
			b.merge({"vel": aim.rotated(rng.randf_range(-0.16, 0.16)) * 520.0, "dmg": 0.6, "pierce": true, "life": 0.4}, true)
			bullets.append(b)
		"homing":
			fire_cd = 0.26
			Sfx.play("gun", 1.3)
			b.vel *= 0.75
			b.life = 2.2
			bullets.append(b)
		_:
			fire_cd = 0.17
			for a in ([-0.24, 0.0, 0.24] if spread else [0.0]):
				Sfx.play("gun")
				var c := b.duplicate(true)
				c.vel = b.vel.rotated(a)
				bullets.append(c)

## Les pièges du parcours : travées qui tombent, mines, rochers, mur de feu, grenades.
func _update_road(delta: float) -> void:
	for s in spans:
		if s.t < 0.0:
			if on_ground and absf(feet.y - s.r.position.y) < 2.0 and feet.x > s.r.position.x - hw and feet.x < s.r.end.x + hw:
				s.t = 0.0
				Sfx.play("tick", 0.5)
			continue
		var before: float = s.t
		s.t += delta
		if before < 0.75 and s.t >= 0.75:
			plats.erase(s.r)
			fx.puff(s.r.get_center(), Color("c8a070"), 8)
			Sfx.play("hit", 0.5)
		elif s.t > 5.0 and not box().grow(30).intersects(s.r):
			s.t = -1.0
			plats.append(s.r)
	for m in mines:
		var armed := box().intersects(Rect2(m.x - 15, m.y - 10, 30, 10))
		if armed or bullets.any(func(b: Dictionary) -> bool: return b.pos.distance_to(m) < 17.0):
			fx.boom(m, 1.1)
			mines.erase(m)
			if feet.distance_to(m) < 60.0:
				hurt(m.x)
			break
	if rules.road == "rocks" and not core.on:
		rock_t -= delta
		if rock_t <= 0.0:
			rock_t = rng.randf_range(2.6, 4.2)
			var x := cam.x + PW + 60.0
			for w: Rect2 in walls:
				if x > w.position.x + 30 and x < w.end.x - 30 and w.position.y > 0.0:
					rocks.append({"pos": Vector2(x, w.position.y), "vel": Vector2(-200, 0), "hp": 4.0, "dead": false})
	for r in rocks:
		r.vel = Vector2(-200.0, r.vel.y + gravity * delta)
		var s := slide(r.pos, r.vel, 20, 30, delta)
		r.pos = s.pos
		r.vel = s.vel
		if s.wall != 0:
			r.pos.y -= 190.0 * delta * 2.0
			r.vel.y = -120.0
		if box().intersects(Rect2(r.pos.x - 20, r.pos.y - 42, 40, 42)):
			hurt(r.pos.x)
		if r.pos.x < cam.x - 100 or r.pos.y > PH + 80:
			r.dead = true
	rocks = rocks.filter(func(r: Dictionary) -> bool: return not r.dead)
	if rules.road == "napalm" and not core.on:
		fire_x = maxf(fire_x + 118.0 * delta, feet.x - 620.0)
		if feet.x < fire_x + 14.0 and hurt(fire_x - 40.0):
			vel.x = 380.0
	for g in grenades:
		g.vel.y += 700.0 * delta
		g.pos += g.vel * delta
		if g.vel.y > 0.0 and g.pos.y > g.goal.y - 8.0:
			g.dead = true
			fx.boom(g.pos, 1.0)
			if (feet + Vector2(0, -20)).distance_to(g.pos) < 58.0:
				hurt(g.pos.x)
	grenades = grenades.filter(func(g: Dictionary) -> bool: return not g.dead)

func _lob(from: Vector2, goal: Vector2) -> void:
	var t := 1.15
	grenades.append({"pos": from, "vel": Vector2((goal.x - from.x) / t, (goal.y - from.y) / t - 350.0 * t), "goal": goal, "dead": false})
	Sfx.play("jump", 1.4)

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
	if rules.troops == "paras":
		spawn_t *= 0.75
		_enemy("para", Vector2(clampf(feet.x + rng.randf_range(-60, 380), cam.x + 40, cam.x + PW - 40), -20), 1)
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
		elif e.kind == "para":
			if e.get("down", false):
				e.kind = "runner"
				continue
			e.vel = Vector2(40.0 * sin(e.t * 2.5), 105.0)
			var s := slide(e.pos, e.vel, 10, 50, delta)
			e.down = s.ground
			e.pos = s.pos
		elif e.kind == "shield":
			var near := absf(e.pos.x - feet.x)
			var side := signf(feet.x - e.pos.x)
			if e.get("aim", 0.0) > 0.0:
				e.aim -= delta
				if e.aim < 0.3 and not e.shot:
					e.shot = true
					_shoot(e.pos + Vector2(0, -34))
			else:
				e.side = side
				e.cd -= delta
				var s := slide(e.pos, Vector2(70.0 * side if near > 170.0 and near < 700.0 else 0.0, 300.0), 10, 50, delta)
				if s.ground:
					e.pos = s.pos
				if e.cd <= 0.0 and near < 560.0:
					e.cd = rng.randf_range(1.3, 2.0)
					e.aim = 1.0
					e.shot = false
		else:
			e.cd -= delta
			if e.cd <= 0.0 and absf(e.pos.x - feet.x) < 620:
				e.cd = {"sniper": 1.9, "lobber": 2.3}.get(e.kind, 1.5)
				if e.kind == "lobber":
					_lob(e.pos + Vector2(0, -50), feet)
				else:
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
		if core.on and rules.boss != "core":
			fx.shake(9.0)
			Sfx.play("boom", 0.6)
		return
	core.t += delta
	if rules.boss == "tank":
		_tank(delta)
		return
	if rules.boss == "heli":
		_heli(delta)
		return
	core.cd -= delta
	if core.cd <= 0.0:
		core.cd = 1.1
		core.n += 1
		_shoot(cannon(core.n % 2))

## Le char avance et recule ; il annonce chaque obus : canon haut (se coucher) ou bas (sauter).
func _tank(delta: float) -> void:
	core.pos.x = core.home - 110.0 + 130.0 * sin(core.t * 0.7)
	if box().intersects(Rect2(core.pos.x - 62, core.y - 66, 124, 66)):
		hurt(core.pos.x)
	core.cd -= delta
	if core.cd <= 0.0:
		core.cd = 1.5
		var high := tank_high()
		core.n += 1
		Sfx.play("gun", 0.5)
		ebullets.append({"pos": Vector2(core.pos.x - 84, core.y - (40.0 if high else 14.0)), "vel": Vector2(-330, 0), "dead": false})
		fx.burst(ebullets.back().pos, Color("ffb060"), 8, 140.0, 4.0, 0.0)

func tank_high() -> bool:
	return [false, true, true, false, false, true][core.n % 6]

## L'hélico balaie le ciel : bombes en passant, puis une salve quand il s'arrête.
func _heli(delta: float) -> void:
	var k := fmod(core.t, 9.0)
	var goal: float = core.home - 560.0 + 480.0 * (0.5 + 0.5 * cos(core.t * 0.9))
	core.pos = core.pos.lerp(Vector2(goal, 130.0 + 22.0 * sin(core.t * 2.2)), 1.0 - exp(-3.0 * delta))
	core.cd -= delta
	if core.cd <= 0.0:
		core.cd = 0.95
		if k < 5.5:
			grenades.append({"pos": core.pos + Vector2(0, 40), "vel": Vector2.ZERO, "goal": Vector2(core.pos.x, core.y), "dead": false})
			Sfx.play("swish", 0.7)
		else:
			_shoot(core.pos + Vector2(-40, 20))

func cannon(i: int) -> Vector2:
	return Vector2(core.pos.x - 6, core.y - (190.0 if i == 0 else 135.0))

func _update_bullets(delta: float) -> void:
	for b in bullets:
		if rules.gun == "homing":
			var prey := _prey(b.pos)
			if prey != Vector2.INF:
				var turn := clampf(b.vel.angle_to(prey - b.pos), -7.0 * delta, 7.0 * delta)
				b.vel = b.vel.rotated(turn)
		b.pos += b.vel * delta
		b.life -= delta
		if b.life <= 0.0 or not Rect2(cam.x - 20, -40, PW + 40, PH + 80).has_point(b.pos):
			b.dead = true
			continue
		for e in enemies:
			if not e.dead and not e in b.seen and body(e).grow(4 if rules.gun != "flame" else 14).has_point(b.pos):
				b.dead = not b.pierce
				b.seen.append(e)
				if e.kind == "shield" and e.get("aim", 0.0) <= 0.0 and b.vel.x * e.get("side", -1.0) < 0.0 and absf(b.vel.x) > absf(b.vel.y) * 0.8 and rules.gun != "flame":
					fx.burst(b.pos, Color("9ad8ff"), 4, 130.0, 2.5)
					Sfx.play("tick", 1.5, -6.0)
					break
				e.hp -= b.dmg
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
		for r in rocks:
			if not r in b.seen and b.pos.distance_to(r.pos - Vector2(0, 21)) < 26.0:
				b.seen.append(r)
				b.dead = not b.pierce
				r.hp -= b.dmg
				if r.hp <= 0.0:
					r.dead = true
					fx.burst(r.pos - Vector2(0, 20), Color("a89880"), 18, 260.0, 6.0)
					Sfx.play("hit", 0.5)
		var inside: bool = b.pos.distance_to(core.pos) < core.r and not core in b.seen and core.on
		if inside or rules.boss == "core" and (b.pos.distance_to(core.pos) < 30 or b.pos.x > core.pos.x + 16 and b.pos.y < core.y):
			b.dead = not b.pierce or rules.boss == "core"
			if inside:
				b.seen.append(core)
				core.hp -= b.dmg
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

## Proie des balles chercheuses : l'ennemi le plus proche devant le canon.
func _prey(from: Vector2) -> Vector2:
	var best := Vector2.INF
	for e in enemies:
		var c: Vector2 = e.pos + Vector2(0, -28)
		if not e.dead and c.distance_to(from) < minf(420.0, best.distance_to(from)):
			best = c
	if core.on and core.pos.distance_to(from) < best.distance_to(from):
		best = core.pos
	return best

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
				spread = rules.gun == "rifle"
				hp = mini(hp_max, hp + (1 if spread else 2))
				GameManager.add_score(30)
				Sfx.play("power")
				fx.ring(p.pos, Color("ff88aa"), 60.0)
				fx.popup(p.pos + Vector2(-40, -20), "SPREAD!" if spread else loc("+2 VIES", "+2 LIVES"))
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
	for s in spans:
		if s.t >= 0.0 and s.t < 2.0:
			var drop := Vector2(sin(clock_fx * 60.0) * 2.0, 0) if s.t < 0.75 else Vector2(0, 600.0 * (s.t - 0.75) * (s.t - 0.75))
			tiled("tiles/bridge_logs", Rect2(s.r.position + drop, Vector2(s.r.size.x, 36)), Vector2(36, 36), Color("ff9a7a"))
	for m: Vector2 in mines:
		draw_rect(Rect2(m - cam + Vector2(-14, -7), Vector2(28, 8)), Color("2a2438"))
		draw_rect(Rect2(m - cam + Vector2(-12, -6), Vector2(24, 5)), Color("7a8898"))
		draw_circle(m - cam + Vector2(0, -9), 5, Color("ff3a3a") if fmod(clock_fx, 0.5) < 0.25 else Color("6a1a1a"))
	for r in rocks:
		spr("tiles/rock", r.pos - Vector2(0, 21), Vector2(56, 56), false, Color(0.8, 0.75, 0.7), -clock_fx * 7.0)
	match rules.boss:
		"core": _draw_core()
		"tank": _draw_tank()
		"heli": _draw_heli()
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
		elif e.kind == "para":
			var top: Vector2 = e.pos - cam - Vector2(0, 104)
			for s in [-34.0, 0.0, 34.0]:
				draw_line(top + Vector2(s, 0), e.pos - cam - Vector2(0, 44), Color.WHITE, 2.0)
			draw_colored_polygon(PackedVector2Array([top + Vector2(-42, 4), top + Vector2(-30, -20), top + Vector2(0, -30), top + Vector2(30, -20), top + Vector2(42, 4)]), Color("ff8a3a"))
			draw_colored_polygon(PackedVector2Array([top + Vector2(-14, 4), top + Vector2(-10, -26), top + Vector2(10, -26), top + Vector2(14, 4)]), Color("fff4e0"))
			stand("perso/soldier_stand", e.pos, 64, d.x < 0, tint)
		elif e.kind == "shield":
			var open: bool = e.get("aim", 0.0) > 0.0
			var side: float = e.get("side", -1.0)
			stand("perso/soldier_" + ("hold1" if open else "walk%d" % (frame(2, 6, e.pos.y) + 1)), e.pos, 64, side < 0, tint)
			if open:
				_gun(e.pos + Vector2(side * 16, -28), d)
				text(e.pos - cam - Vector2(0, 74), "!", 22, Color("ff5a5a"), 0)
			else:
				var c: Vector2 = e.pos - cam + Vector2(side * 20, -30)
				draw_rect(Rect2(c - Vector2(7, 29), Vector2(14, 58)), Color("1c2438"))
				draw_rect(Rect2(c - Vector2(5, 27), Vector2(10, 54)), Color("6a9ad8"))
				draw_rect(Rect2(c - Vector2(5, 20), Vector2(10, 8)), Color("cfeaff"))
		elif e.kind == "lobber":
			stand("perso/soldier_" + ("hold1" if e.cd < 0.5 else "stand"), e.pos, 64, d.x < 0, tint)
			orb(e.pos + Vector2(signf(d.x) * 12, -58 if e.cd < 0.5 else -34), 6, Color("6ac04a"))
		elif e.kind == "sniper":
			stand("perso/soldier_" + ("hold1" if e.cd < 0.4 else "stand"), e.pos, 64, d.x < 0, tint)
			_gun(e.pos + Vector2(signf(d.x) * 16, -28), d)
		else:
			_gun(e.pos + Vector2(0, -34) + d * 14.0, d, true)
			spr("tiles/block_strong_danger" + ("_active" if e.cd < 0.4 else ""), e.pos + Vector2(0, -22), Vector2(44, 44), false, tint)
	for b in bullets:
		match rules.gun:
			"laser":
				var back: Vector2 = b.pos - b.vel.normalized() * 54.0
				draw_line(back - cam, b.pos - cam, Color(0.3, 1.0, 1.0, 0.5), 11.0)
				draw_line(back - cam, b.pos - cam, Color.WHITE, 4.0)
			"flame":
				var k: float = 1.0 - b.life / 0.4
				draw_circle(b.pos - cam, 6.0 + 16.0 * k, Color(Color("ffe66b").lerp(Color("ff4a1a"), k), 0.85 - 0.6 * k))
			"homing":
				draw_line(b.pos - cam - b.vel.normalized() * 20.0, b.pos - cam, Color(1, 1, 1, 0.6), 4.0)
				orb(b.pos, 5, Color("ff8ad8"))
			_:
				orb(b.pos, 4, Color("ffe36b"))
	for g in grenades:
		orb(g.pos, 8, Color("6ac04a"))
		draw_arc(g.goal - cam, 26.0, 0, TAU, 24, Color(1, 0.3, 0.2, 0.8), 3.0)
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
	if rules.road == "napalm" and fire_x > cam.x - 60.0:
		for i in 12:
			for k in 2:
				var y := i * 48.0
				var tip := 40.0 + 34.0 * sin(clock_fx * 9.0 + i * 2.3 + k)
				draw_colored_polygon(PackedVector2Array([Vector2(fire_x - cam.x - 30 - k * 26, y - 34), Vector2(fire_x - cam.x + tip - k * 30, y), Vector2(fire_x - cam.x - 30 - k * 26, y + 34)]), Color("ff5a1a") if k == 0 else Color("ffd23b"))
		draw_rect(Rect2(-10, 0, fire_x - cam.x - 20, PH), Color("ff8a2a"))
	fx.draw(self, -cam)
	draw_hearts()
	if spread:
		spr("tiles/gem_red", cam + Vector2(200, 24), Vector2(44, 44))
		text(Vector2(200, 29), "S", 10, Color.WHITE, 0)
	if core.on:
		UiTheme.bar(self, Rect2(330, 18, 300, 12), core.hp / float(core.max), Color("ff4466"))
	else:
		draw_progress(feet.x / (core.pos.x - 300.0))
	draw_clock()

func _draw_tank() -> void:
	var p := Vector2(core.pos.x, core.y) - cam
	if p.x > PW + 150 or core.hp <= 0:
		return
	var body_col := Color.WHITE if core.flash > 0.0 else Color("5a8a4a")
	var high := tank_high()
	var muzzle_at := p + Vector2(-88, -40.0 if high else -14.0)
	draw_line(p + Vector2(-20, -56), muzzle_at, Color("1c2418"), 20.0)
	draw_line(p + Vector2(-20, -56), muzzle_at, body_col.darkened(0.25), 13.0)
	if core.cd < 0.6 and fmod(clock_fx, 0.16) < 0.1:
		draw_circle(muzzle_at, 12, Color("ff5a3a"))
		text(muzzle_at - Vector2(0, 26), "↓" if high else "↑", 26, Color("ffe66b"), 0)
	draw_circle(p + Vector2(2, -60), 30, Color("1c2418"))
	draw_circle(p + Vector2(2, -60), 27, body_col)
	draw_rect(Rect2(p + Vector2(-66, -52), Vector2(132, 34)), Color("1c2418"))
	draw_rect(Rect2(p + Vector2(-63, -49), Vector2(126, 28)), body_col.darkened(0.1))
	draw_rect(Rect2(p + Vector2(-70, -26), Vector2(140, 27)), Color("1c2418"))
	for i in 5:
		draw_circle(p + Vector2(-54 + i * 27, -12), 11, Color("8a8a98"))
		draw_circle(p + Vector2(-54 + i * 27, -12), 4, Color("2a2a38"))
	draw_circle(p + Vector2(2, -60), 11, Color("ff3355"))

func _draw_heli() -> void:
	if not core.on or core.hp <= 0:
		return
	var p: Vector2 = core.pos - cam
	var col := Color.WHITE if core.flash > 0.0 else Color("c8503a")
	var ink := Color("2a1420")
	draw_line(p + Vector2(30, -6), p + Vector2(104, -18), ink, 15.0)
	draw_line(p + Vector2(30, -6), p + Vector2(104, -18), col.darkened(0.2), 9.0)
	draw_line(p + Vector2(104, -18) + Vector2(0, -18).rotated(clock_fx * 30.0), p + Vector2(104, -18) + Vector2(0, 18).rotated(clock_fx * 30.0), Color(1, 1, 1, 0.8), 4.0)
	draw_circle(p, 41, ink)
	draw_circle(p, 37, col)
	draw_circle(p + Vector2(-14, -4), 21, Color("bfe8ff"))
	draw_line(p + Vector2(-34, 46), p + Vector2(34, 46), ink, 6.0)
	draw_line(p + Vector2(-16, 34), p + Vector2(-20, 46), ink, 5.0)
	draw_line(p + Vector2(16, 34), p + Vector2(20, 46), ink, 5.0)
	draw_line(p + Vector2(0, -38), p + Vector2(0, -52), ink, 6.0)
	var w := 90.0 * absf(cos(clock_fx * 26.0)) + 20.0
	draw_line(p + Vector2(-w, -52), p + Vector2(w, -52), Color(1, 1, 1, 0.8), 5.0)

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
