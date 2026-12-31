extends "res://styles/side_base.gd"
## Rick Dangerous : rocher qui roule, pièges à déclencher, indigènes, pistolet et dynamite, échelles.

const INFO := {
	"title": "Riri le Téméraire",
	"title_en": "Reckless Roger",
	"fr": "Flèches : courir, échelles   X ou Haut : sauter   Espace : tirer   Maj : dynamite",
	"en": "Arrows: run, ladders   X or Up: jump   Space: shoot   Shift: dynamite",
	"goal_fr": "Descends jusqu'au trésor. Fuis le rocher, déjoue les pièges.",
	"goal_en": "Climb down to the treasure. Flee the boulder, outwit the traps.",
}

const RUN := 200.0
const JUMP := 440.0
const CLIMB := 150.0
const W := 1600.0
const STOREY := 150.0
const STOREYS := 4
const TOP := 150.0
const BLAST := 85.0

var ladders: Array = []  # {x, y0, y1}
var beds: Array = []     # pics fixes (Rect2)
var pops: Array = []     # pics cachés {rect, t}
var idols: Array = []    # lance-fléchettes {pos, dir, line, y, t, cd}
var darts: Array = []
var natives: Array = []
var rubble: Array = []   # murs de gravats (Rect2)
var gold: Array = []
var bullets: Array = []
var bombs: Array = []
var ball := {}
var ammo := 6
var dynamite := 3
var regen := 0.0
var shot_cd := 0.0
var climbing := false
var chest := Vector2.ZERO
var clock := 0.0

func setup(data: LevelData) -> void:
	init_side(data, 1818)
	gravity = 1400.0
	time_left = data.params.get("rd_time", 90.0) + 40.0
	hp = 5
	hp_max = 5
	man_scale = 0.52
	tall = 44.0
	hw = 9.0
	_generate()
	feet = Vector2(230, TOP)
	pose_man()

func floor_y(s: int) -> float:
	return TOP + s * STOREY

func _generate() -> void:
	walls.append(Rect2(-60, -200, 60, 1100))
	walls.append(Rect2(W, -200, 60, 1100))
	for s in STOREYS:
		var y := floor_y(s)
		walls.append(Rect2(0, y, W, 24.0 if s < STOREYS - 1 else 200.0))
		var right := s % 2 == 0
		if s < STOREYS - 1:
			ladders.append({"x": W - 60 if right else 60.0, "y0": y, "y1": y + STOREY})
		var used := -1
		for i in 5:
			var u := 400.0 + i * 235.0
			var x := u if right else W - u
			var d := 1.0 if right else -1.0
			if s == 0:
				# Le rocher suit : seulement des obstacles à sauter.
				if i > 0:
					beds.append(Rect2(x - 22, y - 16, 44, 16))
				continue
			var k := rng.randi_range(0, 4)
			if k == used:
				k = (k + 1) % 5
			used = k
			match k:
				0:
					natives.append({"pos": Vector2(x, y), "home": x, "v": 60.0 * (1 if rng.randf() < 0.5 else -1), "dead": false, "t": 0.0})
				1:
					pops.append({"rect": Rect2(x - 24, y - 28, 48, 28), "t": 0.0})
				2:
					idols.append({"pos": Vector2(x + d * 105, y - 26), "dir": -d, "line": x - d * 90, "y": y, "t": 0.0, "cd": 0.0})
				3:
					rubble.append(Rect2(x - 18, y - STOREY + 24, 36, STOREY - 24))
				4:
					beds.append(Rect2(x - 26, y - 16, 52, 16))
					gold.append(Vector2(x, y - 62))
	chest = Vector2(W - 60 if STOREYS % 2 == 1 else 60.0, floor_y(STOREYS - 1))
	ball = {"pos": Vector2(40, TOP - 34), "v": 125.0, "on": true, "wait": 0.8}

func solids(_area: Rect2) -> Array:
	return walls + rubble

func ladder_here(slack := 14.0) -> Dictionary:
	for l in ladders:
		if absf(feet.x - l.x) < slack and feet.y >= l.y0 - 3 and feet.y <= l.y1 + 3:
			return l
	return {}

func tick(delta: float) -> void:
	clock += delta
	shot_cd = maxf(0.0, shot_cd - delta)
	if dynamite < 3:
		regen += delta
		if regen > 8.0:
			regen = 0.0
			dynamite += 1
	var l := ladder_here()
	var v := Input.get_axis("ui_up", "ui_down")
	if climbing and l.is_empty():
		climbing = false
	if not l.is_empty() and (climbing or on_ground) and v != 0.0:
		if (v < 0.0 and feet.y > l.y0 + 1) or (v > 0.0 and feet.y < l.y1 - 1):
			climbing = true
	if climbing:
		feet.x = move_toward(feet.x, l.x, 120.0 * delta)
		feet.y = clampf(feet.y + v * CLIMB * delta, l.y0, l.y1)
		vel = Vector2.ZERO
		if feet.y <= l.y0 or feet.y >= l.y1:
			climbing = false
			on_ground = true
			_coyote = 0.05
		anim(man, "walk" if v != 0.0 else "idle")
	else:
		run(RUN, delta)
		if l.is_empty() or feet.y <= l.get("y0", 0.0) + 1:
			jump("btn_b", JUMP, delta, "ui_up")
		else:
			jump("btn_b", JUMP, delta)
		move(delta)
		pose_man()
	if Input.is_action_just_pressed("ui_accept") and shot_cd <= 0.0 and ammo > 0 and not climbing:
		ammo -= 1
		shot_cd = 0.35
		strike(man, "punch", 0.2)
		Sfx.play("gun")
		bullets.append({"pos": feet + Vector2(face * 20, -26), "dir": face, "dead": false})
	if Input.is_action_just_pressed("btn_c") and dynamite > 0 and on_ground and not climbing:
		dynamite -= 1
		Sfx.play("tick")
		bombs.append({"pos": feet + Vector2(face * 12, 0), "t": 1.4})
	_traps(delta)
	_foes(delta)
	_weapons(delta)
	follow_x(W, delta, 90.0)
	var gy := clampf(feet.y - 300.0, 0.0, floor_y(STOREYS - 1) + 60.0 - PH)
	cam.y = lerpf(cam.y, gy, 1.0 - exp(-5.0 * delta))
	if not finished and feet.distance_to(chest) < 34:
		end(true, 250 + int(time_left) * 2)

func _traps(delta: float) -> void:
	var me := box().grow(-2)
	for b: Rect2 in beds:
		if me.intersects(b.grow(-5)):
			hurt(b.get_center().x)
	for p in pops:
		if p.t <= 0.0:
			if absf(p.rect.get_center().x - feet.x) < 62 and absf(feet.y - p.rect.end.y) < 70:
				p.t = 2.2
		else:
			p.t -= delta
		if pop_out(p) and me.intersects(p.rect.grow(-4)):
			hurt(p.rect.get_center().x)
	for i in idols:
		i.cd = maxf(0.0, i.cd - delta)
		if i.t > 0.0:
			i.t -= delta
			if i.t <= 0.0:
				Sfx.play("swish")
				darts.append({"pos": i.pos + Vector2(i.dir * 20, 0), "v": i.dir * 260.0, "dead": false})
		elif i.cd <= 0.0 and absf(feet.y - i.y) < 80 and (feet.x - i.line) * i.dir < 0 and absf(feet.x - i.pos.x) < 215 and (feet.x - i.pos.x) * i.dir > 0:
			i.t = 0.45
			i.cd = 2.6
	for a in darts:
		a.pos.x += a.v * delta
		if me.has_point(a.pos):
			a.dead = true
			hurt(a.pos.x)
		for r: Rect2 in walls + rubble:
			if r.has_point(a.pos):
				a.dead = true
	darts = darts.filter(func(a): return not a.dead)
	for g in gold.duplicate():
		if me.grow(8).has_point(g):
			gold.erase(g)
			fx.popup(g + Vector2(-16, 0), "+40")
			GameManager.add_score(40)
	if ball.on:
		ball.wait -= delta
		if ball.wait <= 0.0:
			ball.v = minf(ball.v + 25.0 * delta, 185.0)
			ball.pos.x += ball.v * delta
			if me.intersects(Rect2(ball.pos - Vector2(24, 26), Vector2(48, 60))):
				hurt(ball.pos.x)
			if ball.pos.x > W - 36:
				ball.on = false
				fx.boom(ball.pos, 1.5)
				fx.shake(10.0)

## Pics cachés : sortis 0,45 s après le déclenchement, pendant 0,9 s. `ahead` en secondes.
func pop_out(p: Dictionary, ahead := 0.0) -> bool:
	var t: float = p.t - ahead
	return t > 0.0 and t < 1.75 and t > 0.85

func _foes(delta: float) -> void:
	for n in natives:
		if n.dead:
			n.t += delta
			continue
		var s := slide(n.pos, Vector2(n.v, 10), 10, 40, delta)
		if s.wall != 0 or absf(s.pos.x - n.home) > 80:
			n.v = absf(n.v) * (1.0 if n.home > s.pos.x else -1.0)
		n.pos.x = s.pos.x
		if box().grow(-3).intersects(box(n.pos, 9, 40)):
			hurt(n.pos.x)

func _kill(n: Dictionary) -> void:
	n.dead = true
	n.t = 0.0
	Sfx.play("hit")
	fx.burst(n.pos + Vector2(0, -25), Color("7be07b"), 14)
	fx.popup(n.pos + Vector2(-16, -55), "+40")
	GameManager.add_score(40)

func _weapons(delta: float) -> void:
	for b in bullets:
		b.pos.x += b.dir * 620.0 * delta
		for n in natives:
			if not n.dead and box(n.pos, 14, 48).has_point(b.pos):
				b.dead = true
				_kill(n)
		for r: Rect2 in walls + rubble:
			if r.has_point(b.pos):
				b.dead = true
	bullets = bullets.filter(func(b): return not b.dead)
	for b in bombs:
		b.t -= delta
		if b.t <= 0.0:
			fx.boom(b.pos + Vector2(0, -20), 1.9)
			fx.shake(9.0)
			for r: Rect2 in rubble.duplicate():
				if r.grow(40).has_point(b.pos):
					rubble.erase(r)
					fx.burst(r.get_center(), Color("b8b0a8"), 26, 300.0, 7.0)
					GameManager.add_score(20)
			for n in natives:
				if not n.dead and n.pos.distance_to(b.pos) < BLAST:
					_kill(n)
			if feet.distance_to(b.pos) < BLAST:
				hurt(b.pos.x)
	bombs = bombs.filter(func(b): return b.t > 0.0)

func paint() -> void:
	tiled("tiles/terrain_dirt_block_center", Rect2(cam - Vector2(fposmod(cam.x * 0.6, 64), fposmod(cam.y * 0.6, 64)), Vector2(PW + 128, PH + 128)), Vector2(64, 64), Color(0.3, 0.24, 0.26))
	for i in 8:
		var p := Vector2(fposmod(i * 247.0 - cam.x * 0.75, 1976.0) - 200.0, TOP - 60.0 + (i % 4) * STOREY - cam.y)
		draw_circle(p, 74, Color(1, 0.6, 0.2, 0.05))
		draw_circle(p, 46, Color(1, 0.7, 0.3, 0.07))
		spr("tiles/torch_on_" + ["a", "b"][frame(2, 7, i * 0.3)], cam + p, Vector2(40, 40), false, Color(0.9, 0.85, 0.85))
	for w: Rect2 in walls:
		ground(w, "dirt", Color(0.92, 0.8, 0.72), 34.0)
	for l in ladders:
		var n := int((l.y1 - l.y0) / 30.0)
		for i in n:
			spr("tiles/ladder_middle", Vector2(l.x, l.y0 + 13 + i * 30.0), Vector2(38, 31))
		spr("tiles/ladder_top", Vector2(l.x, l.y0 - 14), Vector2(38, 31))
	for r: Rect2 in rubble:
		tiled("tiles/bricks_grey", r, Vector2(36, 36), Color(0.95, 0.88, 0.8))
	for b: Rect2 in beds:
		draw_spikes(b)
	for p in pops:
		var base := view(Rect2(p.rect.position.x, p.rect.end.y, p.rect.size.x, 6))
		draw_rect(base, Color("4a2c20"))
		for i in 4:
			draw_circle(base.position + Vector2(6 + i * 12, 3), 3.5, Color("1c0f0c"))
		if pop_out(p):
			draw_spikes(p.rect, Color(1, 0.8, 0.75))
		elif p.t > 1.75:
			draw_spikes(Rect2(p.rect.position + Vector2(0, 20), Vector2(p.rect.size.x, 8)), Color(1, 0.8, 0.75))
	for i in idols:
		stand("tiles/hill_top_smile", Vector2(i.pos.x, i.y + 2), 58, i.dir < 0, Color(1.6, 0.9, 0.5) if i.t <= 0.0 else Color(2.2, 0.6, 0.4))
		draw_circle(Vector2(i.pos.x + i.dir * 20, i.pos.y) - cam, 6, Color("20141a"))
	for a in darts:
		var d := signf(a.v)
		var c: Vector2 = a.pos - cam
		draw_line(c, c - Vector2(d * 26, 0), Color("3a2418"), 7.0)
		draw_line(c, c - Vector2(d * 26, 0), Color("e0a060"), 3.5)
		draw_colored_polygon(PackedVector2Array([c + Vector2(d * 9, 0), c + Vector2(-d * 2, -6), c + Vector2(-d * 2, 6)]), Color("dfe8f0"))
		draw_colored_polygon(PackedVector2Array([c - Vector2(d * 20, 0), c - Vector2(d * 30, 6), c - Vector2(d * 30, -6)]), Color("ff5050"))
	for g in gold:
		spr("tiles/coin_gold", g, Vector2(44.0 * absf(cos(clock * 4.0)) + 4.0, 44))
	draw_circle(chest - cam + Vector2(0, -24), 46 + 5 * sin(clock * 4.0), Color(1, 0.85, 0.3, 0.22))
	spr("tiles/block_strong_coin_active", chest + Vector2(0, -20), Vector2(46, 46))
	for i in 3:
		spr("tiles/gem_" + ["red", "blue", "green"][i], chest + Vector2(-20 + i * 20, -48 + 3 * sin(clock * 5.0 + i)), Vector2(40, 40))
	for n in natives:
		if not n.dead:
			stand("perso/zombie_walk%d" % (frame(2, 5, n.home) + 1), n.pos, 52, n.v < 0)
		elif n.t < 0.8:
			stand("perso/zombie_hurt", n.pos - Vector2(0, 60.0 * n.t), 52, n.v < 0, Color(1, 1, 1, 1.0 - n.t / 0.8), n.t * 6.0)
	for b in bullets:
		orb(b.pos, 4, Color("ffe36b"))
	for b in bombs:
		spr("tiles/bomb_active" if int(b.t * 8.0) % 2 == 0 else "tiles/bomb", b.pos + Vector2(0, -18), Vector2(46, 46))
	if ball.on:
		spr("tiles/boulder", ball.pos, Vector2(72, 72), false, Color(1.0, 0.86, 0.72), ball.pos.x / 34.0)
	draw_hero(Color("ffd9a0"))
	if not man.ragdoll:
		var h := feet - cam + Vector2(face * 1.0, -47)
		draw_rect(Rect2(h + Vector2(-15, -3), Vector2(30, 6)), Color("3a2010"))
		draw_rect(Rect2(h + Vector2(-9, -12), Vector2(18, 12)), Color("3a2010"))
		draw_rect(Rect2(h + Vector2(-13, -2), Vector2(26, 3)), Color("a86a34"))
		draw_rect(Rect2(h + Vector2(-7, -10), Vector2(14, 9)), Color("a86a34"))
		draw_rect(Rect2(h + Vector2(-7, -4), Vector2(14, 3)), Color("e23b4e"))
	fx.draw(self, -cam)
	draw_hearts()
	for i in 6:
		draw_circle(Vector2(196 + i * 15, 24), 6, Color(0.05, 0.05, 0.12, 0.85))
		draw_circle(Vector2(196 + i * 15, 24), 4, Color("ffe36b") if i < ammo else Color(1, 1, 1, 0.15))
	for i in 3:
		spr("tiles/bomb", cam + Vector2(302 + i * 28, 24), Vector2(36, 36), false, Color.WHITE if i < dynamite else Color(1, 1, 1, 0.25))
	draw_clock()
