extends "res://styles/side_base.gd"
## Bomb Jack : bonds immenses, vol plané, et une mèche allumée à suivre de bombe en bombe.

const INFO := {
	"title": "Cape et Pétards",
	"title_en": "Cape and Firecrackers",
	"fr": "←→ : bouger   Haut ou X : sauter (très haut), garder appuyé pour planer",
	"en": "←→: move   Up or X: jump (very high), keep pressed to glide",
	"goal_fr": "Ramasse toutes les bombes ; la bombe allumée vaut double. L'étoile change les monstres en or.",
	"goal_en": "Collect every bomb; the lit one is worth double. The star turns monsters into gold.",
}

const RUN := 260.0
const JUMP := 1000.0
const GLIDE := 95.0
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
var gliding := false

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
	_place_bombs(clampi(int(data.params.get("bj_bombs", 10)) + 12, 20, 28))
	hp = 4
	hp_max = 4
	feet = Vector2(480, 500)
	foes.append(_bird(Vector2(60, 90)))
	pose_man()

func _place_bombs(total: int) -> void:
	# Des rangées et des colonnes, comme sur les écrans d'origine.
	var guard := 0
	while bombs.size() < total and guard < 400:
		guard += 1
		var n := rng.randi_range(3, 5)
		var step := Vector2(48, 0) if rng.randf() < 0.65 else Vector2(0, 46)
		var at := Vector2(rng.randf_range(40, PW - 40), rng.randf_range(80, 465))
		var ok := true
		for i in n:
			var p := at + step * i
			if p.x > PW - 40 or p.y > 465 or p.distance_to(Vector2(480, 470)) < 70:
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
	return Rect2(e.pos + Vector2(-13, -46), Vector2(26, 46)) if e.kind == "mummy" else Rect2(e.pos - Vector2(15, 12), Vector2(30, 24))

func tick(delta: float) -> void:
	run(RUN, delta)
	jump("jump", JUMP, delta)
	gliding = Input.is_action_pressed("jump") and vel.y > GLIDE - 40.0 and not on_ground
	if gliding:
		vel.y = minf(vel.y, GLIDE - gravity * delta)
	move(delta)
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
	if spawn_t <= 0.0:
		spawn_t = 8.0
		if foes.size() < 4:
			foes.append(_mummy())
	_update_foes(delta)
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

func _collect() -> void:
	var me := box().grow(14)
	for i in bombs.size():
		var b: Dictionary = bombs[i]
		if not b.on or not me.has_point(b.pos):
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
	if taken == bombs.size():
		end(true, 150 + lit_count * 5 + int(time_left))

func _light_next(from: int) -> void:
	lit = -1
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
		if e.kind == "bird":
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
			hurt(e.pos.x)

func paint() -> void:
	var tex: String = place[0]
	backdrop(tex, 0.0, -230.0, 860.0)
	draw_rect(Rect2(0, 0, PW, PH), Color(place[2], 0.12))
	for i in 3:
		spr("bg/cloud%d" % (i + 1), Vector2(fposmod(i * 370.0 + clock_fx * (6 + i * 3), PW + 240) - 120, 70 + i * 34), Vector2(150, 76), false, Color(1, 1, 1, 0.8))
	ground(walls[0], place[1])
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
		spr("tiles/bomb" + ("_active" if hot and frame(2, 8) == 0 else ""), b.pos + Vector2(0, 2.0 * sin(clock_fx * 2.0 + i)), Vector2(46, 46))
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
		if e.kind == "bird":
			spr("foes/bee_" + ["a", "b"][frame(2, 10, e.t)], e.pos, Vector2(46, 46), e.vel.x > 0, Color(1, 1, 1, a))
		else:
			stand("perso/zombie_" + ("walk%d" % (frame(2, 5, e.t) + 1) if e.ground else "fall"), e.pos, 58, e.vel.x < 0, Color(1, 1, 1, a))
	if gliding:
		var c := feet + Vector2(0, -44)
		draw_colored_polygon(PackedVector2Array([c, c + Vector2(-34, -14 + 3 * sin(clock_fx * 20)), c + Vector2(-22, 10), c + Vector2(22, 10), c + Vector2(34, -14 - 3 * sin(clock_fx * 20))]), Color("d8304a"))
	draw_hero()
	fx.draw(self)
	draw_hearts()
	text(Vector2(480, 24), "%d / %d" % [taken, bombs.size()], 16, Color.WHITE, 0)
	draw_clock()
