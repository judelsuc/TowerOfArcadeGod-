extends "res://styles/side_base.gd"
## Bomb Jack : bonds immenses, vol plané, et une mèche allumée à suivre de bombe en bombe.

const INFO := {
	"title": "Cape et Pétards",
	"title_en": "Cape and Firecrackers",
	"fr": "←→ : bouger   Haut ou X : sauter très haut, garder appuyé pour planer",
	"en": "←→: move   Up or X: jump very high, keep pressed to glide",
	"goal_fr": "Ramasse toutes les bombes. L'étoile change les monstres en or.",
	"goal_en": "Collect every bomb. The star turns monsters into gold.",
}
const RULES := {
	"fuse": [["free", "", ""], ["strict", "seule la bombe allumée se prend", "only the lit bomb can be taken"], ["timed", "la bombe allumée saute en 9 s", "the lit bomb blows up in 9 s"]],
	"cape": [["glide", "", ""], ["wings", "rappuie en l'air : bats des ailes", "press again in the air: flap"], ["stomp", "pas de cape : écrase-les en tombant", "no cape: squash them by falling"],
		["spring", "chaussures à ressort", "spring shoes"]],
	"foes": [["birds", "", ""], ["ghosts", "fantômes : regarde-les, ils se figent", "ghosts: look at them, they freeze"], ["bats", "nuées de mouches", "swarms of flies"], ["cannons", "canons au bord", "cannons on the sides"]],
	"place": [["calm", "", ""], ["moving", "plateformes mobiles", "moving platforms"], ["wrap", "les bords se rejoignent", "the sides connect"], ["lava", "le sol brûle !", "the floor burns!"]],
}
# Au-dessus de la lave, il faut pouvoir se rattraper en l'air.
const RULES_OUT := [{"place": "lava", "cape": "stomp"}, {"place": "lava", "cape": "spring"}]

const RUN := 260.0
const JUMP := 1000.0
const GLIDE := 95.0
const FLAP := 430.0
const HOP := 600.0       # rebond des chaussures à ressort sans appuyer
const FUSE := 9.0
const LANES := [150.0, 240.0, 335.0, 430.0]
const PLACES := [
	["backgroundDesert", "sand", Color("bfe6f5")],
	["backgroundCastles", "stone", Color("cfe8f7")],
	["backgroundForest", "grass", Color("d5f0e0")],
	["backgroundColorFall", "dirt", Color("f5e2c8")],
]

var place: Array = PLACES[0]
var bombs: Array = []
var lit := -1
var lit_count := 0
var foes: Array = []
var star := {"on": false, "pos": Vector2.ZERO, "vel": Vector2.ZERO}
var gold := 0.0
var spawn_t := 2.0
var taken := 0
var wave := 1            # deux salves de bombes
var gliding := false
var flap_t := 0.0
var rules: Dictionary = {}
var fuse := FUSE
var slots: Array = []    # plateformes mobiles : {x, amp, pace, shift}
var swarm := {"t": 3.0, "y": 0.0, "dir": 1, "warn": 0.0}
var cannons: Array = []  # {pos, dir, t}

func setup(data: LevelData) -> void:
	init_side(data, 505)
	place = PLACES[rng.randi() % PLACES.size()]
	gravity = 1300.0
	max_fall = 700.0
	time_left = maxf(70.0, data.params.get("bj_time", 90.0))
	walls.append(Rect2(-60, 500, PW + 120, 200))
	for y in [395.0, 290.0, 185.0]:
		var n := rng.randi_range(1, 2)
		for i in n:
			var w := rng.randf_range(150, 250)
			var part := (PW - 80.0) / n
			plats.append(Rect2(40 + part * i + rng.randf_range(0, part - w), y, w, 16))
	rules = data.params.rules
	_setup_rules()
	var total := clampi(int(data.params.get("bj_bombs", 10)) + 12, 20, 28)
	if rules.place == "lava":  # chaque saut compte : moins de bombes, plus de temps
		total -= 7
		time_left += 25.0
	_place_bombs(total)
	hp = 5
	hp_max = 5
	feet = Vector2(480, 500)
	if rules.place == "lava":
		var p: Rect2 = plats.back()
		feet = Vector2(p.get_center().x, p.position.y)
		invuln = 1.0
	if rules.foes == "ghosts":
		for x in [60.0, 900.0]:
			foes.append({"kind": "ghost", "pos": Vector2(x, 90), "vel": Vector2.ZERO, "t": 0.0, "wait": 1.5, "ground": false})
	else:
		foes.append(_bird(Vector2(60, 90)))
	if rules.fuse != "free":
		lit = rng.randi_range(0, bombs.size() - 1)
	pose_man()

func _setup_rules() -> void:
	if rules.place == "moving":
		for p: Rect2 in plats:
			slots.append({"x": p.position.x, "amp": rng.randf_range(70, 130), "pace": rng.randf_range(0.7, 1.2), "shift": rng.randf() * TAU})
	elif rules.place == "lava":
		for i in 3:  # des îlots juste au-dessus de la lave
			plats.append(Rect2(90 + i * 310.0 + rng.randf_range(-40, 40), 448, 150, 16))
	if rules.foes == "cannons":
		for i in 3:
			cannons.append({"pos": Vector2(22 if i % 2 == 0 else PW - 22, LANES[(i + rng.randi_range(0, 1)) % LANES.size()]), "dir": 1 if i % 2 == 0 else -1, "t": 2.0 + i * 0.9})

func _place_bombs(total: int) -> void:
	# Des rangées et des colonnes, comme sur les écrans d'origine.
	var guard := 0
	while bombs.size() < total and guard < 400:
		guard += 1
		var n := rng.randi_range(3, 5)
		var step := Vector2(48, 0) if rng.randf() < 0.65 else Vector2(0, 46)
		var at := Vector2(rng.randf_range(40, PW - 40), rng.randf_range(80, 465 if rules.place != "lava" else 395))
		var ok := true
		for i in n:
			var p := at + step * i
			if p.x > PW - 40 or p.y > (465 if rules.place != "lava" else 400) or p.distance_to(Vector2(480, 470)) < 70:
				ok = false
			for q: Rect2 in plats:
				if q.grow(20).has_point(p):
					ok = false
			for b in bombs:
				if b.pos.distance_to(p) < 44:
					ok = false
		if ok:
			for i in n:
				bombs.append({"pos": at + step * i, "on": true})

func _bird(p: Vector2) -> Dictionary:
	return {"kind": "bird", "pos": p, "vel": Vector2.ZERO, "t": rng.randf() * 6.0, "wait": 1.2, "ground": false}

func _mummy() -> Dictionary:
	var x := rng.randf_range(80, PW - 80)
	if absf(x - feet.x) < 140:
		x = fposmod(x + 480, PW - 160) + 80
	return {"kind": "mummy", "pos": Vector2(x, 40), "vel": Vector2(70 if rng.randf() < 0.5 else -70, 0), "t": 0.0, "wait": 1.0, "ground": false}

func body(e: Dictionary) -> Rect2:
	if e.kind in ["bat", "ball"]:
		return Rect2(e.pos - Vector2(11, 11), Vector2(22, 22))
	return Rect2(e.pos + Vector2(-13, -46), Vector2(26, 46)) if e.kind == "mummy" else Rect2(e.pos - Vector2(15, 12), Vector2(30, 24))

func tick(delta: float) -> void:
	_move_plats(delta)
	run(RUN, delta)
	jump("jump", JUMP, delta)
	gliding = false
	match rules.cape:
		"glide":
			gliding = Input.is_action_pressed("jump") and vel.y > GLIDE - 40.0 and not on_ground
			if gliding:
				vel.y = minf(vel.y, GLIDE - gravity * delta)
		"wings":
			if Input.is_action_just_pressed("jump") and not on_ground and _coyote <= 0.0:
				vel.y = -FLAP
				flap_t = 0.2
				Sfx.play("flap")
	flap_t -= delta
	move(delta)
	if rules.cape == "spring" and on_ground:
		vel.y = -JUMP if Input.is_action_pressed("jump") else -HOP
		on_ground = false
		_coyote = 0.0
		Sfx.play("jump", 1.2, -8.0)
	if rules.place == "lava" and feet.y > 498.0:
		hurt(feet.x - face)
		vel.y = -JUMP * 0.85
		fx.burst(feet, Color("ff8030"), 16, 260.0)
	if rules.place == "wrap":
		feet.x = fposmod(feet.x, PW)
	else:
		feet.x = clampf(feet.x, 14.0, PW - 14.0)
	if feet.y - tall < 30.0:
		feet.y = 30.0 + tall
		vel.y = maxf(vel.y, 0.0)
	pose_man()
	_collect()
	if finished:
		return
	gold = maxf(0.0, gold - delta)
	spawn_t -= delta
	if spawn_t <= 0.0 and rules.foes in ["birds", "ghosts"]:
		spawn_t = 8.0 if rules.foes == "birds" else 14.0
		if foes.size() < 4:
			foes.append(_mummy())
	if rules.foes == "bats":
		_swarm(delta)
	for c in cannons:
		c.t -= delta
		if c.t <= 0.0:
			c.t = 2.7
			Sfx.play("gun", 0.7, -4.0)
			fx.puff(c.pos + Vector2(c.dir * 30, 0), Color(1, 1, 1, 0.7), 6)
			foes.append({"kind": "ball", "pos": c.pos + Vector2(c.dir * 26, 0), "vel": Vector2(c.dir * 230.0, 0), "t": 0.0, "wait": 0.0, "ground": false})
	_update_foes(delta)
	if finished:
		return
	if rules.fuse == "timed":
		_burn_fuse(delta)
	if star.on:
		star.pos += star.vel * delta
		if star.pos.x < 30 or star.pos.x > PW - 30:
			star.vel.x = -star.vel.x
		if star.pos.y < 70 or star.pos.y > 470:
			star.vel.y = -star.vel.y
		star.pos = star.pos.clamp(Vector2(30, 70), Vector2(PW - 30, 470))
		if box().grow(16).has_point(star.pos):
			star.on = false
			gold = 6.0
			GameManager.add_score(30)
			fx.popup(star.pos, "+30")
			Sfx.play("power")
			fx.burst(star.pos, Color("ffe36b"), 24, 260.0)
			fx.shake(4.0)

## Les plateformes glissent et emportent celui qui est dessus.
func _move_plats(delta: float) -> void:
	for i in slots.size():
		var s: Dictionary = slots[i]
		var p: Rect2 = plats[i]
		s.shift += s.pace * delta
		var x := clampf(s.x + sin(s.shift) * s.amp, 20.0, PW - 20.0 - p.size.x)
		if on_ground and absf(feet.y - p.position.y) < 2.0 and feet.x > p.position.x - hw and feet.x < p.end.x + hw:
			feet.x += x - p.position.x
		plats[i] = Rect2(Vector2(x, p.position.y), p.size)

## Une nuée s'annonce par une ligne, puis traverse tout l'écran.
func _swarm(delta: float) -> void:
	swarm.t -= delta
	if swarm.warn > 0.0:
		swarm.warn -= delta
		if swarm.warn <= 0.0:
			for i in 5:
				foes.append({"kind": "bat", "pos": Vector2(-30.0 - i * 44 if swarm.dir > 0 else PW + 30.0 + i * 44, swarm.y), "y": swarm.y, "vel": Vector2(swarm.dir * 250.0, 0), "t": i * 0.35, "wait": 0.0, "ground": false})
	elif swarm.t <= 0.0:
		swarm = {"t": 5.0, "y": LANES[rng.randi_range(0, 3)], "dir": 1 if rng.randf() < 0.5 else -1, "warn": 1.2}
		Sfx.play("tick", 0.6)

func _burn_fuse(delta: float) -> void:
	fuse -= delta
	if fuse > 0.0 or lit < 0:
		return
	var b: Dictionary = bombs[lit]
	b.on = false
	taken += 1
	fx.boom(b.pos, 1.5)
	fx.shake(10.0)
	invuln = 0.0
	hurt(b.pos.x)
	_light_next(lit)
	_check_wave()

func _collect() -> void:
	var me := box().grow(14)
	for i in bombs.size():
		var b: Dictionary = bombs[i]
		if not b.on or not me.has_point(b.pos) or rules.fuse == "strict" and i != lit:
			continue
		b.on = false
		taken += 1
		var good := i == lit
		if good:
			lit_count += 1
		GameManager.add_score(20 if good else 10)
		fx.popup(b.pos + Vector2(-12, -20), "+20" if good else "+10", Color("ffb040") if good else Color.WHITE)
		fx.burst(b.pos, Color("ffb040") if good else Color("ffffff"), 12, 180.0)
		if good or lit < 0:
			_light_next(i)
		if taken % 7 == 0 and gold <= 0.0:
			star = {"on": true, "pos": Vector2(rng.randf_range(100, PW - 100), 90), "vel": Vector2(110 if rng.randf() < 0.5 else -110, 85)}
	_check_wave()

## Une fois la première salve ramassée, une seconde apparaît ailleurs.
func _check_wave() -> void:
	if finished or taken < bombs.size():
		return
	if wave == 2:
		end(true, 150 + lit_count * 5 + int(time_left))
		return
	wave = 2
	taken = 0
	var n := bombs.size()
	bombs.clear()
	_place_bombs(n)
	lit = rng.randi_range(0, bombs.size() - 1) if rules.fuse != "free" else -1
	fuse = FUSE
	Sfx.play("power")
	for b in bombs:
		fx.ring(b.pos, Color("ffe36b"), 26.0)

func _light_next(from: int) -> void:
	lit = -1
	fuse = FUSE
	for k in range(1, bombs.size()):
		var j := (from + k) % bombs.size()
		if bombs[j].on:
			lit = j
			return

func _update_foes(delta: float) -> void:
	for i in range(foes.size() - 1, -1, -1):
		var e: Dictionary = foes[i]
		e.t += delta
		if gold > 0.0:
			if box().grow(6).intersects(body(e)):
				GameManager.add_score(20)
				fx.popup(e.pos, "+20", Color("ffe36b"))
				fx.burst(e.pos, Color("ffe36b"), 14)
				foes.remove_at(i)
				spawn_t = maxf(spawn_t, 4.0)
			continue
		if e.wait > 0.0:
			e.wait -= delta
			continue
		if e.kind in ["bat", "ball"]:
			e.pos.x += e.vel.x * delta
			if e.kind == "bat":
				e.pos.y = e.y + sin(e.t * 4.0) * 16.0
			if absf(e.pos.x - PW / 2) > PW / 2 + 260.0:
				foes.remove_at(i)
				continue
		elif e.kind == "ghost":
			# Il n'ose avancer que dans ton dos.
			var d: Vector2 = feet + Vector2(0, -26) - e.pos
			var shy: bool = signf(-d.x) == face and absf(d.x) > 8.0
			e.vel = Vector2.ZERO if shy else e.vel.move_toward(d.normalized() * 105.0, 320.0 * delta)
			e.pos += e.vel * delta
		elif e.kind == "bird":
			# L'oiseau vise Jack, un axe après l'autre.
			var d: Vector2 = feet + Vector2(0, -26) - e.pos
			var want := Vector2(signf(d.x), 0) if fmod(e.t, 3.0) < 1.7 else Vector2(0, signf(d.y))
			e.vel = e.vel.move_toward(want * 74.0, 260.0 * delta)
			e.pos += e.vel * delta
		else:
			e.vel.y = minf(e.vel.y + gravity * delta, 420.0)
			var r := slide(e.pos, e.vel, 12, 44, delta)
			e.pos = r.pos
			e.vel.y = r.vel.y
			e.ground = r.ground
			if e.pos.x < 20 or e.pos.x > PW - 20:
				e.vel.x = -signf(e.pos.x - 480) * 70.0
			if e.ground and e.pos.y >= 499.0 and e.t > 5.0:
				# Arrivée au sol, la momie devient oiseau.
				fx.puff(e.pos, Color("d8b8ff"), 14)
				var b := _bird(e.pos + Vector2(0, -26))
				b.wait = 0.8
				foes[i] = b
				continue
		if box().grow(-3).intersects(body(e)):
			if rules.cape == "stomp" and vel.y > 60.0 and feet.y < body(e).end.y + 6.0:
				vel.y = -JUMP * 0.62
				GameManager.add_score(20)
				Sfx.play("bump")
				fx.popup(e.pos, "+20", Color("ffe36b"))
				fx.burst(e.pos, Color("e8d0ff"), 16, 240.0)
				foes.remove_at(i)
				spawn_t = maxf(spawn_t, 4.0)
				if e.kind == "bird" and rules.foes != "birds":
					foes.append(_bird(Vector2(60, 90)))
					foes.back().wait = 5.0
				continue
			hurt(e.pos.x)

func paint() -> void:
	var tex: String = place[0]
	backdrop(tex, 0.0, -230.0, 860.0)
	draw_rect(Rect2(0, 0, PW, PH), Color(place[2], 0.12))
	for i in 3:
		spr("bg/cloud%d" % (i + 1), Vector2(fposmod(i * 370.0 + clock_fx * (6 + i * 3), PW + 240) - 120, 70 + i * 34), Vector2(150, 76), false, Color(1, 1, 1, 0.8))
	if rules.place == "lava":
		tiled("tiles/lava_top", Rect2(-40 + 12 * sin(clock_fx * 1.3), 492, PW + 80, 60), Vector2(44, 60))
		draw_rect(Rect2(0, 440, PW, 60), Color(1.0, 0.35, 0.1, 0.14 + 0.05 * sin(clock_fx * 3)))
	else:
		ground(walls[0], place[1])
	if rules.place == "wrap":
		for x in [0.0, PW]:
			for k in 4:
				draw_rect(Rect2(x - 9 - k * 7, 44, 18 + k * 14, PH - 44), Color(0.5, 0.35, 1.0, 0.2))
			for k in 6:
				var y := 60.0 + fposmod(k * 90.0 + clock_fx * 60.0, PH - 70.0)
				draw_line(Vector2(x - 8, y), Vector2(x + 8, y + 12), Color(1, 1, 1, 0.7), 3.0)
	_paint_threats()
	for p: Rect2 in plats:
		shelf(p, place[1])
	for i in bombs.size():
		var b: Dictionary = bombs[i]
		if not b.on:
			continue
		var hot := i == lit
		if hot:
			var k := 1.0 + 0.12 * sin(clock_fx * 10.0)
			draw_circle(b.pos, 27.0 * k, Color(1.0, 0.75, 0.2, 0.35))
			draw_circle(b.pos, 20.0 * k, Color(1.0, 0.9, 0.4, 0.45))
			if rules.fuse == "timed":
				draw_arc(b.pos, 31.0, -PI / 2, -PI / 2 + TAU * fuse / FUSE, 32, Color("ff4a3a") if fuse < 3.0 else Color.WHITE, 5.0)
		var asleep: bool = rules.fuse == "strict" and not hot
		spr("tiles/bomb" + ("_active" if hot and frame(2, 8) == 0 else ""), b.pos + Vector2(0, 2.0 * sin(clock_fx * 2.0 + i)), Vector2(46, 46) if not asleep else Vector2(36, 36), false, Color.WHITE if not asleep else Color(0.75, 0.8, 1.0, 0.45))
		if hot:
			spr("tiles/fireball", b.pos + Vector2(13, -19), Vector2(20, 20), false, Color.WHITE, clock_fx * 6.0)
	if star.on:
		spr("tiles/star", star.pos, Vector2(48, 48) * (1.0 + 0.1 * sin(clock_fx * 8.0)), false, Color.WHITE, sin(clock_fx * 3.0) * 0.3)
	for e in foes:
		if gold > 0.0:
			if gold > 1.5 or frame(2, 8) == 0:
				spr("tiles/coin_gold" + ("_side" if frame(2, 5, e.t) else ""), e.pos + (Vector2(0, -22) if e.kind == "mummy" else Vector2.ZERO), Vector2(46, 46))
			continue
		var a := 0.55 if e.wait > 0.0 else 1.0
		if e.kind == "bat":
			spr("foes/fly_" + ["a", "b"][frame(2, 14, e.t)], e.pos, Vector2(40, 40), e.vel.x > 0)
		elif e.kind == "ball":
			orb(e.pos, 11, Color("4a4658"))
		elif e.kind == "ghost":
			_paint_ghost(e, a)
		elif e.kind == "bird":
			spr("foes/bee_" + ["a", "b"][frame(2, 10, e.t)], e.pos, Vector2(46, 46), e.vel.x > 0, Color(1, 1, 1, a))
		else:
			stand("perso/zombie_" + ("walk%d" % (frame(2, 5, e.t) + 1) if e.ground else "fall"), e.pos, 58, e.vel.x < 0, Color(1, 1, 1, a))
	if gliding:
		var c := feet + Vector2(0, -44)
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(-34, -14 + 3 * sin(clock_fx * 20)), c + Vector2(-22, 10), c + Vector2(22, 10), c + Vector2(34, -14 - 3 * sin(clock_fx * 20))]), Color("d8304a"))
	if rules.cape == "wings":
		var c := feet + Vector2(0, -40)
		var up := -26.0 if flap_t > 0.0 else 12.0
		for s in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 4, 0), c + Vector2(s * 24, up), c + Vector2(s * 38, up + 12), c + Vector2(s * 20, 12)]), Color("f4f8ff"))
			draw_polyline(PackedVector2Array([c + Vector2(s * 4, 0), c + Vector2(s * 24, up), c + Vector2(s * 38, up + 12), c + Vector2(s * 20, 12), c + Vector2(s * 4, 0)]), Color("3a4468"), 2.0)
	elif rules.cape == "spring":
		for k in 3:
			draw_arc(feet + Vector2(0, 2 - k * 4), 8, 0.2, PI - 0.2, 8, Color("e8e8f4"), 3.0)
	elif rules.cape == "stomp" and vel.y > 200.0:
		for s in [-9.0, 0.0, 9.0]:
			draw_line(feet + Vector2(s, -62), feet + Vector2(s, -84), Color(1, 1, 1, 0.6), 3.0)
	if rules.place == "wrap" and (feet.x < 30.0 or feet.x > PW - 30.0):
		draw_man(man, feet + Vector2(PW if feet.x < 480.0 else -PW, 0), player_col())
	draw_hero()
	fx.draw(self)
	draw_hearts()
	text(Vector2(480, 24), "%d / %d" % [taken, bombs.size()], 16, Color.WHITE, 0)
	text(Vector2(480, 44), loc("Salve %d/2", "Wave %d/2") % wave, 11, Color("ffe36b"), 0)
	draw_clock()

func _paint_threats() -> void:
	if swarm.warn > 0.0:
		draw_rect(Rect2(0, swarm.y - 26, PW, 52), Color(1, 0.2, 0.2, 0.16 + 0.1 * sin(clock_fx * 20.0)))
		text(Vector2(40 if swarm.dir > 0 else PW - 40, swarm.y + 8), "!", 26, Color("ff4a4a"), 0)
	for c in cannons:
		var d: float = c.dir
		if c.t < 0.7:
			draw_line(c.pos, c.pos + Vector2(d * PW, 0), Color(1, 0.3, 0.2, 0.3 + 0.15 * sin(clock_fx * 24.0)), 4.0)
		draw_rect(Rect2(c.pos.x - 24, c.pos.y + 10, 48, 12), Color("6a4028"))
		draw_line(c.pos - Vector2(d * 14, 0), c.pos + Vector2(d * 26, 0), Color("20202e"), 30.0)
		draw_line(c.pos - Vector2(d * 12, 0), c.pos + Vector2(d * 24, 0), Color("565670"), 23.0)
		draw_line(c.pos + Vector2(d * 20, 0), c.pos + Vector2(d * 27, 0), Color("8a8aa8"), 30.0)
		draw_circle(c.pos - Vector2(d * 14, 0), 13, Color("565670"))

func _paint_ghost(e: Dictionary, a: float) -> void:
	var p: Vector2 = e.pos + Vector2(0, 3 * sin(clock_fx * 3.0 + e.t))
	var shy: bool = e.vel == Vector2.ZERO
	var pts := PackedVector2Array()
	for i in 13:
		pts.append(p + Vector2.from_angle(PI + i * PI / 12.0) * 21.0)
	for i in 7:
		pts.append(p + Vector2(21.0 - i * 7.0, 20.0 + (6.0 if i % 2 else 0.0)))
	draw_colored_polygon(pts, Color(0.96, 0.96, 1.0, a * (0.6 if shy else 0.95)))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.35, 0.3, 0.6, a), 2.5)
	var s := signf(feet.x - e.pos.x)
	if shy:
		for k in [-8.0, 8.0]:
			draw_circle(p + Vector2(k, -3), 7.5, Color(0.96, 0.96, 1.0, a))
			draw_arc(p + Vector2(k, -3), 7.5, 0, TAU, 14, Color(0.35, 0.3, 0.6, a), 2.0)
	else:
		for k in [-6.0, 6.0]:
			draw_circle(p + Vector2(k + s * 3, -5), 3.5, Color("2a2244"))
		draw_arc(p + Vector2(s * 3, 5), 6, 0.1, PI - 0.1, 10, Color("d8304a"), 4.0)
