extends "res://styles/side_base.gd"
## Joust : des cavaliers sur des oiseaux ; au choc, la lance la plus haute l'emporte.

const INFO := {
	"title": "Autruches en Colère",
	"title_en": "Ostrich Rage",
	"fr": "←→ : voler, courir   Espace : battre des ailes (garder appuyé pour monter)",
	"en": "←→: fly, run   Space: flap (keep pressed to climb)",
	"goal_fr": "Percute les cavaliers d'en haut, puis ramasse leurs œufs avant l'éclosion.",
	"goal_en": "Hit the riders from above, then grab their eggs before they hatch.",
}

const LAVA := 508.0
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

func setup(data: LevelData) -> void:
	init_side(data, 1982)
	hp = 5
	hp_max = 5
	hw = 15.0
	tall = 62.0
	gravity = 820.0
	total = clampi(int(data.params.get("joust_target", 7)) - 1, 5, 8)
	to_come = total
	time_left = data.params.get("joust_time", 120.0)
	walls.append(Rect2(200, 462, 560, 200))
	var a := rng.randf_range(-20, 20)
	plats = [
		Rect2(-40, 330 + a, 190, 18), Rect2(810, 330 - a, 190, 18), Rect2(330 + a, 345, 300, 18),
		Rect2(110 + a, 205, 210, 18), Rect2(640 - a, 205, 210, 18), Rect2(-40, 130, 130, 18), Rect2(870, 130, 130, 18),
	]
	feet = Vector2(480, 462)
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
		v.y = maxf(v.y - FLAP, -330.0)
	v.x = move_toward(v.x, dx * top, (900.0 if grounded else 620.0) * delta) if dx != 0.0 or grounded else v.x * (1.0 - 0.35 * delta)
	v.y = minf(v.y + gravity * delta, 380.0)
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
	var r := fly(feet, vel, dx, flap, 260.0, on_ground, delta)
	feet = r.pos
	vel = r.vel
	on_ground = r.ground
	_spawn(delta)
	_update_foes(delta)
	_update_eggs(delta)
	if finished:
		return
	if feet.y > LAVA + 14:
		_burn()
	elif foes.is_empty() and eggs.is_empty() and portals.is_empty() and to_come == 0:
		end(true, 250 + int(time_left))

func _burn() -> void:
	hp -= 1
	Sfx.play("splash")
	fx.burst(Vector2(feet.x, LAVA), Color("ff8030"), 30, 320.0, 5.0)
	fx.shake(8.0)
	if hp <= 0:
		end(false)
		return
	feet = Vector2(480, 340)
	vel = Vector2.ZERO
	invuln = 2.0

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if spawn_t <= 0.0 and to_come > 0 and foes.size() + portals.size() < 3:
		spawn_t = 2.6
		to_come -= 1
		var spots := [Vector2(480, 345), Vector2(215, 205), Vector2(745, 205), Vector2(60, 330), Vector2(900, 330)]
		spots = spots.filter(func(q): return q.distance_to(feet) > 210)
		var i := total - to_come
		portals.append({"pos": spots[rng.randi() % spots.size()], "t": 1.3, "tier": 0 if i <= 3 else (1 if i <= 6 else 2)})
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
		var want: float = clampf(feet.y + e.aim, 110.0, 440.0)
		var over_lava: bool = (e.pos.x < 215 or e.pos.x > 745) and e.pos.y > 400
		var flap: bool = e.cd <= 0.0 and (e.pos.y > want and e.vel.y > -90 or over_lava)
		if flap:
			e.cd = 0.24
			e.wing = 1.0
		var r := fly(e.pos, e.vel, e.dir, flap, 125.0 + 30.0 * e.tier, e.ground, delta)
		e.pos = r.pos
		e.vel = r.vel
		e.ground = r.ground
		if e.pos.y > LAVA + 14:
			e.pos.y = 90.0
		if not body(feet).intersects(body(e.pos)):
			continue
		var gap: float = e.pos.y - feet.y
		if gap > 7.0:
			# Notre lance est plus haute.
			e.dead = true
			downed += 1
			vel.y = -240.0
			GameManager.add_score(20 + 10 * e.tier)
			fx.popup(e.pos + Vector2(-12, -70), "+%d" % (20 + 10 * e.tier))
			Sfx.play("hit")
			fx.burst(e.pos + Vector2(0, -30), TINTS[e.tier], 22, 260.0)
			fx.shake(5.0)
			eggs.append({"pos": e.pos + Vector2(0, -10), "vel": Vector2(e.vel.x * 0.6, -140), "t": 0.0, "tier": e.tier, "on": true, "last": e.get("last", false)})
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

func _update_eggs(delta: float) -> void:
	for g in eggs:
		g.t += delta
		g.vel.y = minf(g.vel.y + 700 * delta, 340)
		var r := slide(g.pos, g.vel, 10, 22, delta)
		g.pos = wrap_x(r.pos)
		if r.ground:
			g.vel.x = move_toward(r.vel.x, 0, 240 * delta)
			g.vel.y = 0.0
		if g.pos.y > LAVA + 10:
			g.on = false
			fx.burst(Vector2(g.pos.x, LAVA), Color("ff8030"), 14)
		elif g.t > 0.3 and body(feet).grow(6).intersects(Rect2(g.pos - Vector2(11, 24), Vector2(22, 24))):
			g.on = false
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
		draw_circle(Vector2(fmod(i * 173.0, PW) + 14 * sin(clock_fx * 2 + i), LAVA - t * 420), 2.4 * (1.0 - t) + 0.6, Color(1.0, 0.6, 0.2, 0.9 - t))
	draw_rect(Rect2(0, LAVA - 40, PW, 60), Color(1.0, 0.35, 0.1, 0.16 + 0.05 * sin(clock_fx * 3)))
	tiled("tiles/lava_top", Rect2(-40 + 12 * sin(clock_fx * 1.3), LAVA - 8, PW + 80, 44), Vector2(44, 44))
	ground(walls[0], "purple", Color(0.9, 0.8, 0.95))
	for p: Rect2 in plats:
		shelf(p, "purple", Color(0.95, 0.85, 1.0))
	for q in portals:
		var c: Vector2 = q.pos + Vector2(0, -30)
		for k in 3:
			draw_arc(c, 34 - k * 9, clock_fx * (6 + k * 2), clock_fx * (6 + k * 2) + 4.4, 24, Color(0.8, 0.6, 1.0, 0.9 - k * 0.2), 4.0)
	for g in eggs:
		var c: Vector2 = g.pos + Vector2(sin(g.t * 40) * 2.0 if g.t > 10.0 else 0.0, -14)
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
	if invuln <= 0.0 or finished or frame(2, 12) == 0:
		_bird(feet, "chicken", Color("ffffff"), wing, face, on_ground, absf(vel.x))
		if not finished or hp > 0:
			var k := man_scale
			man_scale = 0.42
			draw_man(man, feet + Vector2(-face * 2, -30), player_col())
			man_scale = k
		_lance(feet, face, Color("ffd84a"))
	fx.draw(self)
	draw_hearts()
	text(Vector2(480, 24), loc("Cavaliers : %d", "Riders: %d") % (to_come + portals.size() + foes.size() + eggs.size()), 14, Color.WHITE, 0)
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
