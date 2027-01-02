extends "res://styles/side_base.gd"
## Joust : des cavaliers sur des oiseaux ; au choc, la lance la plus haute l'emporte.

const INFO := {
	"title": "Autruches en Colère",
	"title_en": "Ostrich Rage",
	"fr": "←→ : voler, courir   Espace : battre des ailes (garder appuyé pour monter)",
	"en": "←→: fly, run   Space: flap (keep pressed to climb)",
	"goal_fr": "Percute les cavaliers d'en haut, puis occupe-toi de leurs œufs.",
	"goal_en": "Hit the riders from above, then deal with their eggs.",
}
const RULES := {
	"sky": [["lava", "", ""], ["moon", "gravité lunaire", "moon gravity"], ["rising", "la lave monte", "the lava rises"], ["storm", "bourrasques", "gusts of wind"]],
	"mount": [["bird", "", ""], ["bull", "lancé au galop au sol, tu gagnes tout", "galloping on the ground beats all"], ["dive", "BAS : pique", "DOWN: dive"], ["spring", "ta monture rebondit", "your mount bounces"]],
	"eggs": [["hatch", "", ""], ["nest", "porte les œufs au nid", "carry eggs to the nest"], ["bombs", "les œufs explosent, recule", "eggs blow up, back off"]],
	"foes": [["riders", "", ""], ["backs", "casqués : frappe dans le dos", "helmets: hit them from behind"], ["ptero", "un ptérodactyle percute tout le monde", "a pterodactyl rams everyone"], ["horde", "cinq à la fois", "five at a time"]],
}
# Rebondir tout seul au milieu des bombes gagnerait la partie sans jouer.
const RULES_OUT := [{"mount": "spring", "eggs": "bombs"}]

const LAVA := 508.0
const LAVA_TOP := 400.0    # la lave montante s'arrête là
const BOOM := 95.0
const FLAP := 215.0
const MOUNTS := ["duck", "owl", "parrot"]
const TINTS := [Color("7be08a"), Color("e0b070"), Color("ff8a7a")]

var foes: Array = []
var eggs: Array = []
var portals: Array = []    # apparitions en cours
var to_come := 6
var total := 6
var downed := 0
var spawn_t := 0.5
var flap_cd := 0.0
var wing := 0.0
var rules: Dictionary = {}
var lava := LAVA
var gust := 0.0
var carried: Array = []    # couleurs des œufs portés
var nest := Vector2.ZERO
var beast := {"t": 4.0, "on": false, "pos": Vector2.ZERO, "dir": 1, "y": 200.0, "hit": []}

func setup(data: LevelData) -> void:
	init_side(data, 1982)
	hp = 5
	hp_max = 5
	hw = 15.0
	tall = 62.0
	gravity = 820.0
	total = clampi(int(data.params.get("joust_target", 7)) - 1, 5, 8)
	rules = data.params.rules
	if rules.sky == "moon":
		gravity = 420.0
	if rules.foes == "horde":
		total += 3
	to_come = total
	time_left = data.params.get("joust_time", 120.0)
	walls.append(Rect2(200, 462, 560, 200))
	var a := rng.randf_range(-20, 20)
	plats = [
		Rect2(-40, 330 + a, 190, 18), Rect2(810, 330 - a, 190, 18), Rect2(330 + a, 345, 300, 18),
		Rect2(110 + a, 205, 210, 18), Rect2(640 - a, 205, 210, 18), Rect2(-40, 130, 130, 18), Rect2(870, 130, 130, 18),
	]
	feet = Vector2(480, 462)
	if rules.eggs == "nest":
		var p: Rect2 = plats[[0, 1, 3, 4][rng.randi_range(0, 3)]]
		nest = Vector2(clampf(p.get_center().x, 90.0, PW - 90.0), p.position.y)
	invuln = 1.5
	anim(man, "idle")

func _foe(p: Vector2, tier: int) -> Dictionary:
	return {"pos": p, "vel": Vector2.ZERO, "tier": tier, "cd": 0.0, "dir": 1 if p.x < 480 else -1, "wing": 0.0, "ground": false, "think": 0.0, "aim": -20.0, "dead": false}

func body(p: Vector2) -> Rect2:
	return box(p, 17.0, 62.0)

func wrap_x(p: Vector2) -> Vector2:
	return Vector2(fposmod(p.x + 20.0, PW + 40.0) - 20.0, p.y)

## Vol commun au joueur et aux ennemis.
func fly(p: Vector2, v: Vector2, dx: float, flap: bool, top: float, grounded: bool, delta: float) -> Dictionary:
	if flap:
		v.y = maxf(v.y - FLAP * (1.0 if rules.sky != "moon" else 0.62), -330.0 if rules.sky != "moon" else -230.0)
	v.x += gust * 210.0 * delta
	v.x = move_toward(v.x, dx * top, (900.0 if grounded else 620.0) * delta) if dx != 0.0 or grounded else v.x * (1.0 - 0.35 * delta)
	v.y = minf(v.y + gravity * delta, 380.0 if v.y <= 400.0 else 560.0)
	var r := slide(p, v, 15.0, 62.0, delta)
	if r.pos.y < 74.0:
		r.pos.y = 74.0
		r.vel.y = maxf(r.vel.y, 40.0)
	r.pos = wrap_x(r.pos)
	return r

func tick(delta: float) -> void:
	flap_cd = maxf(0.0, flap_cd - delta)
	wing = maxf(0.0, wing - delta * 5.0)
	var flap := false
	if Input.is_action_just_pressed("ui_accept") or Input.is_action_pressed("ui_accept") and flap_cd <= 0.0:
		flap = true
		flap_cd = 0.19
		wing = 1.0
		Sfx.play("flap")
		fx.puff(feet + Vector2(-face * 14, -20), Color(1, 1, 1, 0.35), 2)
	var dx := dir_x()
	if dx != 0.0:
		face = int(dx)
	if rules.sky == "rising":
		lava = maxf(LAVA_TOP, lava - 2.4 * delta)
	elif rules.sky == "storm":
		var u := fposmod(clock_fx, 7.0)
		gust = 0.0 if u < 1.8 or u > 3.5 and u < 5.3 else (1.0 if u < 3.5 else -1.0)
	if rules.mount == "dive" and Input.is_action_pressed("ui_down") and not on_ground:
		vel.y = 560.0
		vel.x *= 1.0 - 4.0 * delta
	var r := fly(feet, vel, dx, flap, (260.0 if rules.mount != "bull" or not on_ground else 360.0) - 22.0 * carried.size(), on_ground, delta)
	feet = r.pos
	vel = r.vel
	on_ground = r.ground
	if rules.mount == "spring" and on_ground:
		vel.y = -330.0
		Sfx.play("jump", 1.2, -8.0)
	if rules.foes == "ptero":
		_update_beast(delta)
	_spawn(delta)
	_update_foes(delta)
	_update_eggs(delta)
	if finished:
		return
	if rules.eggs == "nest" and carried and feet.distance_to(nest) < 46.0:
		_deliver()
	if feet.y > lava + 14:
		_burn()
	elif carried.is_empty() and foes.is_empty() and eggs.is_empty() and portals.is_empty() and to_come == 0:
		end(true, 250 + int(time_left))

## Le galop au sol, lance baissée, l'emporte sur tout.
func galloping() -> bool:
	return rules.mount == "bull" and on_ground and absf(vel.x) > 210.0 and dir_x() * vel.x > 0.0

func _deliver() -> void:
	for i in carried.size():
		GameManager.add_score(20)
		fx.burst(nest + Vector2(0, -16), carried[i], 10)
	fx.popup(nest + Vector2(-16, -50), "+%d" % (20 * carried.size()))
	Sfx.play("power")
	carried.clear()

## Il s'annonce, puis traverse à hauteur du joueur ; il désarçonne aussi les cavaliers.
func _update_beast(delta: float) -> void:
	beast.t -= delta
	if not beast.on:
		if beast.t <= 0.0:
			beast = {"t": 1.3, "on": true, "dir": 1 if rng.randf() < 0.5 else -1, "y": clampf(feet.y - 30.0, 120.0, lava - 80.0), "pos": Vector2(-999, 0), "hit": []}
			beast.pos = Vector2(-90 if beast.dir > 0 else PW + 90, beast.y)
			Sfx.play("error", 0.5)
		return
	if beast.t > 0.0:
		return
	beast.pos = Vector2(beast.pos.x + beast.dir * 430.0 * delta, beast.y + sin(clock_fx * 5.0) * 14.0)
	var r := Rect2(beast.pos - Vector2(38, 16), Vector2(76, 32))
	if r.intersects(body(feet)):
		if hurt(beast.pos.x):
			vel = Vector2(beast.dir * 260.0, 80.0)
	for e in foes:
		if not e.dead and r.intersects(body(e.pos)):
			_unseat(e)
	foes = foes.filter(func(e): return not e.dead)
	if absf(beast.pos.x - 480.0) > 620.0:
		beast.on = false
		beast.t = rng.randf_range(3.5, 5.5)

func _burn() -> void:
	hp -= 1
	Sfx.play("splash")
	fx.burst(Vector2(feet.x, lava), Color("ff8030"), 30, 320.0, 5.0)
	fx.shake(8.0)
	carried.clear()
	if hp <= 0:
		end(false)
		return
	feet = Vector2(480, 340)
	vel = Vector2.ZERO
	invuln = 2.0

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if spawn_t <= 0.0 and to_come > 0 and foes.size() + portals.size() < (3 if rules.foes != "horde" else 5):
		spawn_t = 2.6 if rules.foes != "horde" else 1.1
		to_come -= 1
		var spots := [Vector2(480, 345), Vector2(215, 205), Vector2(745, 205), Vector2(60, 330), Vector2(900, 330)]
		spots = spots.filter(func(q): return q.distance_to(feet) > 210)
		var i := total - to_come
		portals.append({"pos": spots[rng.randi() % spots.size()], "t": 1.3, "tier": 0 if i <= 3 or rules.foes == "horde" else (1 if i <= 6 else 2)})
	for q in portals:
		q.t -= delta
		if q.t <= 0.0:
			foes.append(_foe(q.pos, q.tier))
			fx.ring(q.pos + Vector2(0, -30), Color("c89aff"), 50.0)
	portals = portals.filter(func(q): return q.t > 0.0)

func _update_foes(delta: float) -> void:
	for e in foes:
		e.cd -= delta
		e.wing = maxf(0.0, e.wing - delta * 5.0)
		e.think -= delta
		if e.think <= 0.0:
			e.think = rng.randf_range(0.7, 1.6)
			e.aim = rng.randf_range(-60, 75 - e.tier * 25)
			var d: float = feet.x - e.pos.x
			if rng.randf() < 0.35 + 0.2 * e.tier:
				e.dir = int(signf(d)) if absf(d) < 480 else -int(signf(d))
			elif rng.randf() < 0.3:
				e.dir = -e.dir
		var want: float = clampf(feet.y + e.aim, 110.0, lava - 68.0)
		var over_lava: bool = (e.pos.x < 215 or e.pos.x > 745) and e.pos.y > lava - 108 or e.pos.y > lava - 30
		var flap: bool = e.cd <= 0.0 and (e.pos.y > want and e.vel.y > -90 or over_lava)
		if flap:
			e.cd = 0.24
			e.wing = 1.0
		var r := fly(e.pos, e.vel, e.dir, flap, 125.0 + 30.0 * e.tier, e.ground, delta)
		e.pos = r.pos
		e.vel = r.vel
		e.ground = r.ground
		if e.pos.y > lava + 14:
			e.pos.y = 90.0
		if not body(feet).intersects(body(e.pos)):
			continue
		var gap: float = e.pos.y - feet.y
		var behind: bool = signf(e.vel.x) == signf(e.pos.x - feet.x) and absf(e.vel.x) > 20.0
		if galloping() or (gap > 7.0 if rules.foes != "backs" else behind and gap > -24.0):
			# Notre lance l'emporte.
			vel.y = -240.0 if not on_ground else vel.y
			_unseat(e)
		elif gap < -7.0:
			if hurt(e.pos.x):
				vel = Vector2(signf(feet.x - e.pos.x) * 240.0, 60.0)
				e.vel.y = -200.0
		else:
			# Lances croisées : chacun repart de son côté.
			var s := signf(feet.x - e.pos.x) if feet.x != e.pos.x else 1.0
			vel.x = s * 260.0
			e.vel.x = -s * 200.0
			e.dir = -int(s)
			Sfx.play("metal")
			fx.burst((feet + e.pos) / 2.0 + Vector2(0, -44), Color("ffe36b"), 8)
	foes = foes.filter(func(e): return not e.dead)

func _unseat(e: Dictionary) -> void:
	e.dead = true
	downed += 1
	GameManager.add_score(20 + 10 * e.tier)
	fx.popup(e.pos + Vector2(-12, -70), "+%d" % (20 + 10 * e.tier))
	Sfx.play("hit")
	fx.burst(e.pos + Vector2(0, -30), TINTS[e.tier], 22, 260.0)
	fx.shake(5.0)
	eggs.append({"pos": e.pos + Vector2(0, -10), "vel": Vector2(e.vel.x * 0.6, -140), "t": 0.0, "tier": e.tier, "on": true, "last": e.get("last", false)})

## Un œuf piégé emporte tout ce qui est près de lui, cavaliers compris.
func _blow_egg(g: Dictionary) -> void:
	g.on = false
	var c: Vector2 = g.pos + Vector2(0, -14)
	fx.boom(c, 1.4)
	fx.ring(c, Color("ffb03a"), BOOM)
	if (feet + Vector2(0, -30)).distance_to(c) < BOOM:
		hurt(c.x)
	for e in foes:
		if not e.dead and (e.pos + Vector2(0, -30)).distance_to(c) < BOOM:
			e.dead = true
			downed += 1
			GameManager.add_score(40)
			fx.popup(e.pos + Vector2(-12, -70), "+40")
			fx.burst(e.pos + Vector2(0, -30), TINTS[e.tier], 22, 260.0)
	foes = foes.filter(func(e): return not e.dead)

func _update_eggs(delta: float) -> void:
	for g in eggs:
		g.t += delta
		g.vel.y = minf(g.vel.y + 700 * delta, 340)
		var r := slide(g.pos, g.vel, 10, 22, delta)
		g.pos = wrap_x(r.pos)
		if r.ground:
			g.vel.x = move_toward(r.vel.x, 0, 240 * delta)
			g.vel.y = 0.0
		if rules.eggs == "bombs":
			if g.t > 2.4:
				_blow_egg(g)
			elif g.pos.y > lava + 10:
				g.on = false
			continue
		if g.pos.y > lava + 10:
			g.on = false
			fx.burst(Vector2(g.pos.x, lava), Color("ff8030"), 14)
		elif g.t > 0.3 and body(feet).grow(6).intersects(Rect2(g.pos - Vector2(11, 24), Vector2(22, 24))):
			g.on = false
			if rules.eggs == "nest":
				carried.append(TINTS[g.tier])
				Sfx.play("pluck")
				continue
			GameManager.add_score(15)
			fx.popup(g.pos + Vector2(-12, -34), "+15")
			fx.burst(g.pos + Vector2(0, -12), Color("fff4d8"), 14)
		elif g.t > 13.0:
			g.on = false
			fx.burst(g.pos + Vector2(0, -12), Color("fff4d8"), 14)
			# Un œuf n'éclôt qu'une fois : le cavalier né d'un œuf ne revient plus.
			if not g.last:
				foes.append(_foe(g.pos, mini(2, g.tier + 1)))
				foes[-1].last = true
	eggs = eggs.filter(func(g): return g.on)

func paint() -> void:
	backdrop("backgroundCastles", 0.0, -190.0, 860.0, Color(0.62, 0.36, 0.55))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.16, 0.03, 0.16, 0.45))
	spr("bg/moonFull", Vector2(790, 90), Vector2(110, 110), false, Color("ffc9a0"))
	for i in 24:
		var t := fposmod(clock_fx * (0.12 + i % 5 * 0.03) + i * 0.137, 1.0)
		draw_circle(Vector2(fmod(i * 173.0, PW) + 14 * sin(clock_fx * 2 + i), lava - t * 420), 2.4 * (1.0 - t) + 0.6, Color(1.0, 0.6, 0.2, 0.9 - t))
	ground(walls[0], "purple", Color(0.9, 0.8, 0.95))
	draw_rect(Rect2(0, lava - 40, PW, 60), Color(1.0, 0.35, 0.1, 0.16 + 0.05 * sin(clock_fx * 3)))
	tiled("tiles/lava_top", Rect2(-40 + 12 * sin(clock_fx * 1.3), lava - 8, PW + 80, 44), Vector2(44, 44))
	for p: Rect2 in plats:
		shelf(p, "purple", Color(0.95, 0.85, 1.0))
	if rules.sky == "rising":
		draw_rect(Rect2(0, lava + 34, PW, PH - lava), Color("e8501e"))
	if rules.eggs == "nest":
		_paint_nest()
	for q in portals:
		var c: Vector2 = q.pos + Vector2(0, -30)
		for k in 3:
			draw_arc(c, 34 - k * 9, clock_fx * (6 + k * 2), clock_fx * (6 + k * 2) + 4.4, 24, Color(0.8, 0.6, 1.0, 0.9 - k * 0.2), 4.0)
	for g in eggs:
		var c: Vector2 = g.pos + Vector2(sin(g.t * 40) * 2.0 if g.t > 10.0 or rules.eggs == "bombs" else 0.0, -14)
		if rules.eggs == "bombs":
			draw_circle(c, BOOM, Color(1, 0.25, 0.1, 0.13))
			draw_arc(c, BOOM, 0, TAU, 40, Color(1, 0.4, 0.2, 0.7), 3.0)
			draw_circle(c, 17, Color("2a1a2a"))
			draw_circle(c, 14, Color("ff4a3a") if fposmod(g.t, 0.24) < 0.12 else Color("4a3a5a"))
			draw_circle(c + Vector2(6, -18), 4 + 2 * sin(g.t * 40), Color("ffe66b"))
			continue
		draw_set_transform(c, 0.0, Vector2(0.8, 1.0))
		draw_circle(Vector2.ZERO, 16, Color("3a2238"))
		draw_circle(Vector2.ZERO, 13.5, Color("fff1d6"))
		draw_circle(Vector2(4, 5), 3.5, TINTS[g.tier])
		draw_circle(Vector2(-5, 0), 2.6, TINTS[g.tier])
		draw_circle(Vector2(-4, -7), 3.2, Color.WHITE)
		draw_set_transform(Vector2.ZERO)
		if g.t > 10.0:
			draw_line(c + Vector2(-6, -6), c + Vector2(2, 0), Color("3a2238"), 2.0)
			draw_line(c + Vector2(2, 0), c + Vector2(-2, 6), Color("3a2238"), 2.0)
	for e in foes:
		_bird(e.pos, MOUNTS[e.tier], TINTS[e.tier], e.wing, int(signf(e.vel.x)) if e.vel.x != 0 else 1, e.ground, absf(e.vel.x))
		stand("perso/zombie_" + ("hurt" if e.wing > 0.5 else "idle"), e.pos + Vector2(0, -32), 40, e.vel.x < 0)
		_lance(e.pos, int(signf(e.vel.x)) if e.vel.x != 0 else 1, TINTS[e.tier])
		if rules.foes == "backs":
			var d := signf(e.vel.x) if e.vel.x != 0 else 1.0
			var h: Vector2 = e.pos + Vector2(d * 2, -62)
			draw_circle(h, 15, Color("241426"))
			draw_circle(h, 12.5, Color("b8c4d8"))
			draw_line(h + Vector2(d * 2, 1), h + Vector2(d * 12, 1), Color("241426"), 4.0)
			draw_circle(e.pos + Vector2(-d * 24, -40), 9 + 2 * sin(clock_fx * 8.0), Color(1, 0.85, 0.3, 0.5))
	if invuln <= 0.0 or finished or frame(2, 12) == 0:
		_bird(feet, "chicken", Color("ffffff"), wing, face, on_ground, absf(vel.x))
		if not finished or hp > 0:
			var k := man_scale
			man_scale = 0.42
			draw_man(man, feet + Vector2(-face * 2, -30), player_col())
			man_scale = k
		_lance(feet, face, Color("ffd84a"))
		for i in carried.size():
			draw_circle(feet + Vector2(-face * 14, -62 - i * 15), 9, Color("3a2238"))
			draw_circle(feet + Vector2(-face * 14, -62 - i * 15), 7, carried[i].lightened(0.5))
		if galloping():
			for k in 3:
				draw_line(feet + Vector2(-face * (30 + k * 6), -12 - k * 14), feet + Vector2(-face * (66 + k * 6), -12 - k * 14), Color(1, 0.9, 0.5, 0.7), 4.0)
			draw_circle(feet + Vector2(face * 36, -50), 12 + 3 * sin(clock_fx * 30.0), Color(1, 0.9, 0.4, 0.55))
	if beast.on:
		_paint_beast()
	if gust != 0.0:
		for i in 24:
			var p := Vector2(fposmod(i * 173.0 + gust * clock_fx * (560 + i % 5 * 90), PW + 160) - 80, 60 + (i * 71) % 430)
			draw_line(p, p - Vector2(gust * (46 + i % 4 * 12), 0), Color(1, 0.9, 0.9, 0.32), 2.5)
	fx.draw(self)
	draw_hearts()
	text(Vector2(480, 24), loc("Cavaliers : %d", "Riders: %d") % (to_come + portals.size() + foes.size() + eggs.size() + carried.size()), 14, Color.WHITE, 0)
	draw_clock()

func _lance(p: Vector2, dir: int, col: Color) -> void:
	var a := p + Vector2(-dir * 6, -46)
	var b := p + Vector2(dir * 36, -50)
	draw_line(a, b, Color("241426"), 7.0)
	draw_line(a, b, col, 3.5)
	draw_circle(b, 4.0, Color("f4f4ff"))

func _bird(p: Vector2, head: String, col: Color, flap: float, dir: int, grounded: bool, pace: float) -> void:
	var ink := Color("241426")
	var c := p + Vector2(0, -27)
	var run_a := sin(clock_fx * 18.0) * 9.0 if grounded and pace > 20 else (0.0 if grounded else -5.0)
	for s in [-1, 1]:
		var foot := p + Vector2(s * (5 + run_a * 0.6) - (0 if grounded else dir * 8), -1 if grounded else -6)
		draw_line(c + Vector2(s * 5, 12), foot, ink, 6.0)
		draw_line(c + Vector2(s * 5, 12), foot, Color("ffb52e"), 3.0)
		draw_line(foot, foot + Vector2(dir * 8, 0), Color("ffb52e"), 3.0)
	# Queue, corps, tête du pack animaux, aile qui bat.
	for k in 3:
		draw_line(c + Vector2(-dir * 14, 0), c + Vector2(-dir * 32, -12 + k * 8), ink, 9.0)
		draw_line(c + Vector2(-dir * 14, 0), c + Vector2(-dir * 31, -12 + k * 8), col.darkened(0.15 + 0.08 * k), 5.5)
	draw_circle(c, 19, ink)
	draw_circle(c, 16.5, col)
	spr("bete/" + head, c + Vector2(dir * 18, -12), Vector2(30, 30), dir < 0)
	var up := -26.0 * flap + (6.0 if grounded else 14.0 * (1.0 - flap))
	var sh := c + Vector2(-dir * 2, -3)
	var pts := PackedVector2Array([sh + Vector2(dir * 9, 0), sh + Vector2(-dir * 12, up), sh + Vector2(-dir * 27, up * 1.15 + 5), sh + Vector2(-dir * 10, 10)])
	draw_colored_polygon(pts, col.darkened(0.18))
	pts.append(pts[0])
	draw_polyline(pts, ink, 2.5)

func _paint_nest() -> void:
	var glow := 0.5 + 0.3 * sin(clock_fx * 5.0) if carried else 0.15
	draw_circle(nest + Vector2(0, -14), 44, Color(1, 0.85, 0.3, glow * 0.5))
	for k in 9:
		var a := nest + Vector2(-30 + k * 7.5, -4 - (k * 5) % 9)
		draw_line(a + Vector2(-9, 4), a + Vector2(9, -5), Color("3a2010"), 7.0)
		draw_line(a + Vector2(-9, 4), a + Vector2(9, -5), Color("c89050") if k % 2 else Color("a06a34"), 4.0)
	if carried:
		text(nest + Vector2(0, -56 + 5 * sin(clock_fx * 6.0)), "v", 22, Color("ffe36b"), 0)

func _paint_beast() -> void:
	var d: float = beast.dir
	if beast.t > 0.0:
		draw_rect(Rect2(0, beast.y - 24, PW, 48), Color(1, 0.2, 0.2, 0.14 + 0.1 * sin(clock_fx * 20.0)))
		text(Vector2(44 if d > 0 else PW - 44, beast.y + 10), "!", 30, Color("ff5a4a"), 0)
		return
	var p: Vector2 = beast.pos
	var ink := Color("241426")
	var up := sin(clock_fx * 14.0) * 34.0
	for s in [1.0, 0.0]:
		var c := ink if s == 1.0 else Color("8a6ac8")
		var g: float = 4.0 * s
		draw_colored_polygon(PackedVector2Array([p + Vector2(18 * d + g * d, -g), p + Vector2(-16 * d, -up - g), p + Vector2(-44 * d - g * d, -up * 0.8 + 6), p + Vector2(-16 * d, 8 + g)]), c)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-34 * d - g * d, -3 - g), p + Vector2(22 * d, -11 - g), p + Vector2(38 * d, -8 - g), p + Vector2(66 * d + g * d, 1), p + Vector2(36 * d, 7 + g), p + Vector2(-10 * d, 9 + g)]), c if s == 1.0 else Color("b090e8"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(28 * d, -8), p + Vector2(4 * d - g * d, -26 - g), p + Vector2(38 * d + g * d, -6)]), c if s == 1.0 else Color("ff8a5a"))
	draw_circle(p + Vector2(34 * d, -3), 3.5, Color("ffe66b"))
