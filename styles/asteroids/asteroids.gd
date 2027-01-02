extends StyleBase
## Rochers à briser dans l'espace. La variation choisit l'espace, le canon, les rochers, la mission et l'équipement.

const INFO := {
	"title": "Cailloux Cosmiques",
	"title_en": "Cosmic Pebbles",
	"fr": "← → : tourner   Haut (flèches) : pousser   Espace : tirer   Maj : équipement",
	"en": "← →: turn   Up (arrows): thrust   Space: shoot   Shift: gadget",
	"goal_fr": "Les gros rochers se brisent en deux, puis encore en deux. Remplis la mission.",
	"goal_en": "Big rocks break in two, then in two again. Complete the mission.",
}
const RULES := {
	"space": [["wrap", "", ""], ["walls", "bords qui rebondissent", "bouncy edges"], ["star", "étoile qui attire tout", "a star pulls everything"], ["dark", "nuit noire et phare", "pitch dark, one headlight"]],
	"gun": [["laser", "", ""], ["triple", "triple tir court", "short triple shot"], ["recoil", "gros canon qui te fait reculer", "big gun kicks you back"], ["boomerang", "tir boomerang", "boomerang shots"]],
	"rocks": [["mix", "", ""], ["eggs", "œufs à bestioles", "eggs full of critters"], ["boom", "les rouges explosent", "red ones explode"], ["grow", "les petits regrossissent", "small ones grow back"]],
	"goal": [["clear", "3 vagues à nettoyer", "clear 3 waves"], ["ore", "ramasse 20 cristaux", "collect 20 crystals"], ["base", "protège la station", "protect the station"], ["mother", "casse la mère des cailloux", "break the mother rock"]],
	"tool": [["hyper", "", ""], ["shield", "Maj : bouclier", "Shift: shield"], ["flip", "Maj : demi-tour éclair", "Shift: instant U-turn"]],
}
const RULES_OUT := [{"space": "star", "goal": "base"}]
const MID := Vector2(480, 270)
const ORE := 20

const WAVES := 3
const PW := 960.0
const PH := 540.0
const RADII := [0.0, 15.0, 28.0, 50.0, 88.0]  ## rayon par taille 1, 2, 3 ; 4 : la mère
const SPEEDS := [0.0, 105.0, 75.0, 48.0, 26.0]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var fx := Fx.new()
var pos := Vector2(PW / 2, PH / 2)
var vel := Vector2.ZERO
var ang := -PI / 2
var thrust := false
var hits := 3
var invuln := 2.0
var fire_cd := 0.0
var hyper_cd := 0.0
var rocks: Array = []  ## {"p","v","size","pts","rot","spin","hue"}
var bullets: Array = []
var debris: Array = []
var ufo := {}
var ufo_t := 9.0
var wave := 0
var wave_t := 0.0
var big := 3
var trail: Array = []
var stars: Array = []
var t := 0.0
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var ores: Array = []      ## cristaux : {"p","v","t"}
var got := 0
var critters: Array = []  ## bestioles sorties des œufs : {"p","v","t"}
var station := 10
var mother_hp := 40
var mother_t := 3.0
var shield := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8282
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3) + 1
	# Mélange additif : les traits superposés brillent comme sur un écran vectoriel.
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = glow
	big = 3 if data.params.get("ast_target", 12) < 15 else 4
	rules = data.params.rules
	dice.seed = data.seed + 51
	if rules.space == "star" or rules.goal == "base":
		pos = Vector2(480, 430)
	if rules.goal == "mother":
		big = 2
	elif rules.goal == "base":
		big += 1
	_next_wave()
	if rules.goal == "mother":
		_rock(Vector2(480, 60), 4)
	for i in 110:
		stars.append(Vector3(rng.randf() * PW, rng.randf() * PH, rng.randf_range(0.5, 1.8)))

func _next_wave() -> void:
	wave += 1
	wave_t = 1.8
	var turn := rng.randf() * TAU
	for i in big + wave - 1:
		# Toujours loin du vaisseau ; sur un cercle plus petit que l'écran, donc aussi loin par l'autre bord.
		var p: Vector2 = pos + Vector2.from_angle(turn + i * TAU / (big + wave - 1)) * Vector2(360, 230)
		if rules.goal == "base" or rules.space == "walls":
			# Depuis les bords, loin du vaisseau.
			p = Vector2(dice.randf_range(60, 900), 50.0 if pos.y > 270 else 490.0) if i % 2 == 0 else Vector2(50.0 if pos.x > 480 else 910.0, dice.randf_range(60, 480))
		_rock(p, 3)

func _rock(p: Vector2, size: int) -> void:
	var pts := PackedVector2Array()
	for i in 11:
		pts.append(Vector2.from_angle(i * TAU / 11) * RADII[size] * rng.randf_range(0.78, 1.14))
	var v: Vector2 = Vector2.from_angle(rng.randf() * TAU) * SPEEDS[size] * rng.randf_range(0.7, 1.3)
	if rules.goal == "base" and dice.randf() < 0.45:
		v = (MID - p).normalized() * v.length()
	var kind := ""
	if rules.rocks == "eggs" and size == 2 and dice.randf() < 0.55:
		kind = "egg"
	elif rules.rocks == "boom" and size < 4 and dice.randf() < 0.35:
		kind = "boom"
	rocks.append({"p": _wrap(p), "v": v, "kind": kind, "age": 0.0,
		"size": size, "pts": pts, "rot": 0.0, "spin": rng.randf_range(-1.2, 1.2), "hue": [0.0, 0.92, 0.8, 0.72, 0.6][size]})

func _wrap(p: Vector2) -> Vector2:
	if rules.space == "walls":
		return p.clamp(Vector2(2, 2), Vector2(PW - 2, PH - 2))
	return Vector2(fposmod(p.x, PW), fposmod(p.y, PH))

## Bords élastiques : renvoie la vitesse après rebond.
func _bounce(p: Vector2, v: Vector2, r: float) -> Vector2:
	if rules.space == "walls":
		if p.x < r and v.x < 0.0 or p.x > PW - r and v.x > 0.0:
			v.x = -v.x
		if p.y < r and v.y < 0.0 or p.y > PH - r and v.y > 0.0:
			v.y = -v.y
	return v

## Attraction de l'étoile.
func pull(p: Vector2) -> Vector2:
	if rules.space != "star":
		return Vector2.ZERO
	var d := MID - p
	return d.normalized() * minf(85.0, 1.1e6 / maxf(1.0, d.length_squared()))

## Écart le plus court sur l'écran qui boucle (ou tout droit s'il y a des murs).
func gap(a: Vector2, b: Vector2) -> Vector2:
	if rules.space == "walls":
		return b - a
	return Vector2(wrapf(b.x - a.x, -PW / 2, PW / 2), wrapf(b.y - a.y, -PH / 2, PH / 2))

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	for d in debris:
		d.p += d.v * delta
		d.a += d.w * delta
		d.t -= delta
	debris = debris.filter(func(d): return d.t > 0.0)
	for r in rocks:
		r.v = _bounce(r.p, r.v, RADII[r.size])
		if r.size < 4:
			r.v = (r.v + pull(r.p) * 0.35 * delta).limit_length(SPEEDS[r.size] * 1.5)
			if rules.space == "star" and r.p.distance_to(MID) < 60.0:
				r.v = (r.p - MID).normalized() * SPEEDS[r.size]
		r.p = _wrap(r.p + r.v * delta)
		r.rot += r.spin * delta
		r.age += delta
		if rules.rocks == "grow" and r.size == 1 and r.age > 9.0 and not finished:
			_grow(r)
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	hyper_cd -= delta
	shield -= delta
	ang += Input.get_axis("ui_left", "ui_right") * 3.9 * delta
	thrust = Input.is_action_pressed("ui_up")
	if thrust:
		vel += Vector2.from_angle(ang) * 340.0 * delta
		trail.append({"p": pos - Vector2.from_angle(ang) * 14.0, "t": 0.5})
	vel += pull(pos) * delta
	vel = _bounce(pos, (vel * pow(0.62, delta)).limit_length(360.0), 14.0)
	pos = _wrap(pos + vel * delta)
	for q in trail:
		q.t -= delta
	trail = trail.filter(func(q): return q.t > 0.0)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		_shoot()
	if Input.is_action_just_pressed("btn_c") and hyper_cd <= 0.0:
		match rules.tool:
			"shield":
				hyper_cd = 5.0
				shield = 1.6
				Sfx.play("power")
			"flip":
				hyper_cd = 0.5
				ang += PI
				vel = -vel * 0.5
				Sfx.play("swish")
				fx.ring(pos, Color("ffe066"), 40.0)
			_:
				_hyperspace()
	_things(delta)
	_ufo(delta)
	_bullets(delta)
	_collide()
	wave_t -= delta
	if finished:
		return
	var last := WAVES if rules.goal != "mother" else 1
	if got >= ORE or rocks.is_empty() and critters.is_empty() and wave >= last and rules.goal != "ore":
		finished = true
		GameManager.add_score(200 + hits * 30)
		level_won.emit()
	elif rocks.is_empty():
		_next_wave()

func _shoot() -> void:
	var u := Vector2.from_angle(ang)
	var v := u * 560.0 + vel * 0.5
	match rules.gun:
		"triple":
			if bullets.filter(func(b): return not b.foe).size() > 8:
				return
			fire_cd = 0.3
			for a in [-0.26, 0.0, 0.26]:
				_bullet(v.rotated(a), 0.46)
		"recoil":
			fire_cd = 0.6
			vel -= u * 130.0
			_bullet(v, 0.95)
			bullets[-1].r = 13.0
			fx.shake(4.0)
		"boomerang":
			if bullets.filter(func(b): return not b.foe).size() > 1:
				return
			fire_cd = 0.25
			_bullet(v, 2.6)
			bullets[-1].r = 9.0
		_:
			if bullets.size() >= 5:
				return
			fire_cd = 0.2
			_bullet(v, 0.95)
	Sfx.play("laser", 0.6 if rules.gun == "recoil" else 1.0)

func _bullet(v: Vector2, life: float) -> void:
	bullets.append({"p": pos + Vector2.from_angle(ang) * 20.0, "v": v, "t": life, "foe": false, "r": 4.0, "age": 0.0})

## Un petit caillou oublié redevient moyen.
func _grow(r: Dictionary) -> void:
	r.size = 2
	r.hue = 0.3
	r.v *= 0.7
	for i in r.pts.size():
		r.pts[i] *= RADII[2] / RADII[1]
	Sfx.play("bump", 0.7)
	fx.ring(r.p, Color("7dff6a"), 60.0)

## Cristaux, bestioles, station, mère des cailloux et étoile.
func _things(delta: float) -> void:
	for q in ores:
		q.t -= delta
		q.v *= pow(0.4, delta)
		q.v = _bounce(q.p, q.v, 8.0)
		q.p = _wrap(q.p + q.v * delta)
		var d := gap(q.p, pos)
		if d.length() < 90.0:
			q.p = _wrap(q.p + d.normalized() * 190.0 * delta)
		if d.length() < 24.0:
			q.t = 0.0
			got += 1
			Sfx.play("coin")
			GameManager.add_score(10)
			fx.popup(pos, "%d/%d" % [got, ORE], Color("7dffea"), 16)
	ores = ores.filter(func(q): return q.t > 0.0)
	for c in critters:
		c.t += delta
		c.v = (c.v + gap(c.p, pos).normalized() * 190.0 * delta).limit_length(112.0)
		c.p = _wrap(c.p + c.v * delta)
		if gap(c.p, pos).length() < 22.0 and (invuln <= 0.0 or shield > 0.0):
			c.t = -1.0
			fx.burst(c.p, Color("b6ff4a"), 12, 200, 4)
			if shield <= 0.0:
				_hurt()
				break
	critters = critters.filter(func(c): return c.t >= 0.0)
	if rules.space == "star" and pos.distance_to(MID) < 34.0 and invuln <= 0.0:
		pos = Vector2(480, 470)
		vel = Vector2.ZERO
		_hurt()
	if rules.goal == "base":
		for r in rocks.duplicate():
			if r.p.distance_to(MID) < RADII[r.size] + 30.0:
				station -= 1
				_break(r)
				rocks = rocks.filter(func(q): return q.age > 0.0 or q.p != r.p)  # rien ne naît sur la station
				fx.shake(7.0)
				fx.popup(MID, "AÏE !" if SaveSystem.lang == "fr" else "OUCH!", Color("ff7766"), 18)
				if station <= 0 and not finished:
					finished = true
					fx.boom(MID, 2.5)
					level_lost.emit()
	for r in rocks:
		if r.size == 4:
			mother_t -= delta
			if mother_t <= 0.0 and rocks.size() < 9:
				mother_t = 3.4
				var u := gap(r.p, pos).normalized()
				_rock(r.p + u * 95.0, 1 if dice.randf() < 0.5 else 2)
				rocks[-1].v = u.rotated(dice.randf_range(-0.5, 0.5)) * 110.0
				Sfx.play("bump", 0.6)
			break

func _hyperspace() -> void:
	hyper_cd = 2.0
	Sfx.play("teleport")
	fx.ring(pos, Color("66ffff"), 70.0)
	# Réapparaît à l'endroit le plus dégagé parmi quelques-uns.
	var best := -1.0
	var from := pos
	for i in 6:
		var p := Vector2(rng.randf_range(80, PW - 80), rng.randf_range(80, PH - 80))
		var room := INF
		for r in rocks:
			room = minf(room, gap(p, r.p).length() - RADII[r.size])
		if room > best and p.distance_to(from) > 100.0:
			best = room
			pos = p
	vel = Vector2.ZERO
	invuln = maxf(invuln, 0.6)
	fx.ring(pos, Color("66ffff"), 70.0)

func _ufo(delta: float) -> void:
	if ufo.is_empty():
		ufo_t -= delta
		if ufo_t <= 0.0:
			ufo_t = 16.0
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			ufo = {"p": Vector2(480 - side * 500, rng.randf_range(80, 460)), "vx": side * 105.0, "t": 0.0, "cd": 1.2}
		return
	ufo.t += delta
	ufo.p += Vector2(ufo.vx, sin(ufo.t * 1.7) * 80.0) * delta
	ufo.cd -= delta
	if ufo.cd <= 0.0:
		ufo.cd = 1.7
		var a := gap(ufo.p, pos).angle() + rng.randf_range(-0.3, 0.3)
		Sfx.play("zap")
		bullets.append({"p": ufo.p, "v": Vector2.from_angle(a) * 230.0, "t": 2.2, "foe": true, "r": 4.0, "age": 0.0})
	if absf(ufo.p.x - 480) > 520:
		ufo = {}

func _bullets(delta: float) -> void:
	for b in bullets:
		b.age += delta
		b.v = _bounce(b.p, b.v + pull(b.p) * 2.5 * delta, 4.0)
		if not b.foe and rules.gun == "boomerang" and b.age > 0.5:
			b.v = b.v.move_toward(gap(b.p, pos).normalized() * 620.0, 2600.0 * delta)
			if gap(b.p, pos).length() < 24.0:
				b.t = 0.0
		b.p = _wrap(b.p + b.v * delta)
		b.t -= delta
		if b.foe:
			if invuln <= 0.0 and gap(b.p, pos).length() < 15.0:
				b.t = 0.0
				_hurt()
			continue
		if not ufo.is_empty() and gap(b.p, ufo.p).length() < 26.0:
			b.t = 0.0
			fx.boom(ufo.p, 1.2)
			fx.popup(ufo.p, "+20")
			GameManager.add_score(20)
			ufo = {}
			continue
		for c in critters:
			if c.t >= 0.0 and gap(b.p, c.p).length() < 17.0 + b.r:
				c.t = -1.0
				GameManager.add_score(6)
				fx.burst(c.p, Color("b6ff4a"), 12, 200, 4)
				Sfx.play("bump", 1.4)
		for r in rocks.duplicate():
			if r.age > 0.05 and rocks.has(r) and gap(b.p, r.p).length() < RADII[r.size] + b.r:
				if r.size == 4:
					b.t = 0.0
					mother_hp -= 2 if rules.gun == "recoil" else 1
					fx.burst(b.p, Color("9fb8ff"), 5, 140, 3)
					Sfx.play("hit", 0.8)
					if mother_hp <= 0:
						_break(r)
						fx.boom(r.p, 2.5)
					break
				_break(r)
				if rules.gun != "boomerang" and rules.gun != "recoil":  # ces deux-là traversent
					b.t = 0.0
					break
	bullets = bullets.filter(func(b): return b.t > 0.0)

func _break(r: Dictionary) -> void:
	if not rocks.has(r):
		return
	rocks.erase(r)
	var pts: int = [0, 4, 3, 2, 60][r.size]
	GameManager.add_score(pts)
	fx.popup(r.p, "+%d" % pts)
	Sfx.play("boom", 1.6 - 0.25 * r.size)
	fx.shake(2.0 * r.size)
	fx.ring(r.p, Color.from_hsv(r.hue, 0.6, 1.0), RADII[r.size] * 1.6)
	for i in 5 + r.size * 3:
		_shard(r.p, Color.from_hsv(r.hue, 0.6, 1.0), 8.0 + r.size * 4.0)
	if rules.goal == "ore" and r.size == 1:
		ores.append({"p": r.p, "v": r.v * 0.4, "t": 10.0})
	if r.kind == "egg":
		critters.append({"p": r.p, "v": r.v, "t": 0.0})
		return
	if r.kind == "boom":
		# L'explosion casse les voisins, et toi si tu es trop près.
		fx.boom(r.p, 1.6)
		fx.ring(r.p, Color("ff5a3a"), 115.0)
		for q in rocks.duplicate():
			if q.size < 4 and q.age > 0.05 and gap(r.p, q.p).length() < 95.0 + RADII[q.size]:
				_break(q)
		if gap(r.p, pos).length() < 85.0 and invuln <= 0.0 and shield <= 0.0:
			_hurt()
		if r.size < 3:
			return
	if r.size > 1:
		for i in 2 if r.size < 4 else 3:
			_rock(r.p, r.size - 1)

func _shard(p: Vector2, c: Color, size: float) -> void:
	debris.append({"p": p, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40, 190), "a": rng.randf() * TAU, "w": rng.randf_range(-6, 6), "t": rng.randf_range(0.4, 1.0), "l": size * rng.randf_range(0.5, 1.0), "c": c})

func _collide() -> void:
	if invuln > 0.0 and shield <= 0.0:
		return
	for r in rocks:
		if gap(pos, r.p).length() < RADII[r.size] + (9.0 if shield <= 0.0 else 26.0):
			if shield > 0.0:  # le bouclier casse ce qu'il touche
				vel = gap(r.p, pos).normalized() * 190.0
				if r.size < 4:
					_break(r)
				return
			if r.size < 4:
				_break(r)
			else:
				vel = gap(r.p, pos).normalized() * 260.0
			_hurt()
			return
	if not ufo.is_empty() and gap(pos, ufo.p).length() < 30.0:
		_hurt()

func _hurt() -> void:
	if finished or shield > 0.0:
		return
	hits -= 1
	invuln = 2.6
	fx.shake(12.0)
	for i in 14:
		_shard(pos, Color("ffe066"), 18.0)
	fx.ring(pos, Color("ffe066"), 90.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

## Trait lumineux : un halo large et doux, un cœur clair.
func _neon(pts: PackedVector2Array, c: Color, w := 2.0) -> void:
	draw_polyline(pts, Color(c, 0.10), w * 7.0)
	draw_polyline(pts, Color(c, 0.22), w * 3.5)
	draw_polyline(pts, Color(c.lightened(0.35), 0.95), w, true)

func _closed(shape: PackedVector2Array, xf: Transform2D) -> PackedVector2Array:
	var out := xf * shape
	out.append(out[0])
	return out

## Dessine aussi l'image de l'autre côté de l'écran quand l'objet est à cheval sur un bord.
func _copies(p: Vector2, r: float) -> Array:
	var out := [p]
	if rules.space == "walls":
		return out
	if p.x < r: out.append(p + Vector2(PW, 0))
	if p.x > PW - r: out.append(p - Vector2(PW, 0))
	for q in out.duplicate():
		if p.y < r: out.append(q + Vector2(0, PH))
		if p.y > PH - r: out.append(q - Vector2(0, PH))
	return out

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("05040f"))
	for b in [[Vector2(230, 170), Color(0.25, 0.05, 0.4)], [Vector2(740, 370), Color(0.0, 0.18, 0.35)], [Vector2(560, 120), Color(0.3, 0.02, 0.18)]]:
		for k in 24:
			draw_circle(b[0], 260.0 - k * 10.5, Color(b[1], 0.026))
	for s in stars:
		draw_circle(Vector2(s.x, s.y), s.z, Color(0.7, 0.8, 1.0, 0.25 + 0.4 * absf(sin(t * s.z + s.x))))
	var grid := Color(0.2, 0.35, 0.9, 0.05)
	for x in 17:
		draw_line(Vector2(x * 60, 0), Vector2(x * 60, PH), grid)
	for y in 10:
		draw_line(Vector2(0, y * 60), Vector2(PW, y * 60), grid)
	var o := fx.offset
	_draw_space(o)
	for r in rocks:
		var c := Color.from_hsv(r.hue, 0.65, 1.0)
		if r.kind == "egg":
			c = Color("b6ff4a")
		elif r.kind == "boom":
			c = Color("ff3a2a").lightened(0.35 * absf(sin(t * 6.0)))
		if rules.rocks == "grow" and r.size == 1 and r.age > 6.0 and fmod(t, 0.24) < 0.12:
			c = Color("7dff6a")
		var see: float = light(r.p, RADII[r.size])
		if see < 0.05:
			continue
		c = Color(c.r * see, c.g * see, c.b * see)
		for p in _copies(r.p, 60.0):
			var shape := _closed(r.pts, Transform2D(r.rot, p + o))
			draw_colored_polygon(shape.slice(0, -1), Color(c, 0.13))
			_neon(shape, c)
			# Arêtes intérieures, pour le relief.
			var inner := PackedVector2Array([shape[1], p + o + (shape[3] - p - o) * 0.35, shape[6]])
			draw_polyline(inner, Color(c, 0.35), 1.5, true)
			if r.kind == "egg":
				draw_circle(p + o, 9.0 + 2.0 * sin(t * 9.0), Color(c, 0.5))
			elif r.size == 4:
				for s in [-1, 1]:
					draw_arc(p + o + Vector2(s * 26, -12), 14, 0, TAU, 24, Color(1, 1, 1, 0.9), 2.5, true)
					draw_circle(p + o + Vector2(s * 26, -12) + gap(r.p, pos).normalized() * 6.0, 6, Color(0.9, 0.1, 0.1))
				draw_arc(p + o, 70, -PI / 2, -PI / 2 + TAU * mother_hp / 40.0, 40, Color(1, 0.7, 0.3, 0.8), 4.0, true)
	for q in ores:
		if q.t > 3.0 or fmod(q.t, 0.3) < 0.18:
			_neon(_closed(PackedVector2Array([Vector2(0, -11), Vector2(8, 0), Vector2(0, 11), Vector2(-8, 0)]), Transform2D(sin(t * 3.0 + q.p.x) * 0.4, q.p + o)), Color("7dffea"), 2.4)
	for q in critters:
		var see: float = maxf(0.25, light(q.p, 14.0))
		var xf := Transform2D(q.v.angle(), q.p + o)
		var w := sin(t * 24.0) * 5.0
		_neon(_closed(PackedVector2Array([Vector2(13, 0), Vector2(0, 8), Vector2(-11, 0), Vector2(0, -8)]), xf), Color(0.7 * see, see, 0.3 * see))
		_neon(xf * PackedVector2Array([Vector2(-4, 14 + w), Vector2(0, 0), Vector2(-4, -14 - w)]), Color(0.7 * see, see, 0.3 * see), 1.5)
	if not ufo.is_empty():
		var xf := Transform2D(sin(ufo.t * 2) * 0.1, ufo.p + o)
		_neon(_closed(PackedVector2Array([Vector2(-28, 2), Vector2(-12, -8), Vector2(12, -8), Vector2(28, 2), Vector2(12, 11), Vector2(-12, 11)]), xf), Color("66ff88"))
		_neon(xf * PackedVector2Array([Vector2(-12, -8), Vector2(-7, -18), Vector2(7, -18), Vector2(12, -8)]), Color("66ff88"))
		_neon(xf * PackedVector2Array([Vector2(-28, 2), Vector2(28, 2)]), Color("66ff88"), 1.5)
	for b in bullets:
		var c := Color("ff6655") if b.foe else Color("88f6ff")
		if rules.gun == "boomerang" and not b.foe:
			_neon(Transform2D(b.age * 22.0, b.p + o) * PackedVector2Array([Vector2(-3, -12), Vector2(7, 0), Vector2(-3, 12)]), c, 3.0)
			continue
		draw_circle(b.p + o, 6.0 + b.r * 1.1, Color(c, 0.18 if b.r < 10.0 else 0.5))
		_neon(PackedVector2Array([b.p + o, b.p + o - b.v.normalized() * 13.0]), c, 3.0)
	for q in trail:
		draw_circle(q.p + o, 9.0 * q.t + 1, Color(1.0, 0.5, 0.2, q.t * 0.6))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.24) < 0.15):
		var xf := Transform2D(ang, pos + o)
		var hull := _closed(PackedVector2Array([Vector2(20, 0), Vector2(-14, 12), Vector2(-8, 0), Vector2(-14, -12)]), xf)
		draw_colored_polygon(hull.slice(0, -1), Color(0.3, 0.9, 1.0, 0.2))
		_neon(hull, Color("5fe8ff"), 2.4)
		if shield > 0.0:
			draw_arc(pos + o, 27.0 + sin(t * 30.0), 0, TAU, 36, Color(0.5, 1, 1, minf(1.0, shield * 2.0)), 4.0, true)
		if thrust and not finished:
			_neon(xf * PackedVector2Array([Vector2(-11, 6), Vector2(-24 - 8 * sin(t * 60.0), 0), Vector2(-11, -6)]), Color("ff9a3c"), 2.4)
	for d in debris:
		var v = Vector2.from_angle(d.a) * d.l * 0.5
		draw_line(d.p - v + o, d.p + v + o, Color(d.c, minf(1.0, d.t * 2.0)), 2.0, true)
	fx.draw(self, o)
	for i in hits:
		_neon(_closed(PackedVector2Array([Vector2(12, 0), Vector2(-9, 8), Vector2(-5, 0), Vector2(-9, -8)]), Transform2D(-PI / 2, Vector2(28 + i * 30, 26))), Color("5fe8ff"), 1.6)
	draw_string(UiTheme.font(), Vector2(0, 32), ("ROCHERS %d" if SaveSystem.lang == "fr" else "ROCKS %d") % rocks.size(), HORIZONTAL_ALIGNMENT_RIGHT, PW - 20, 14, Color("d9a6ff"))
	var fr := SaveSystem.lang == "fr"
	var label := ("VAGUE %d/%d" if fr else "WAVE %d/%d") % [wave, WAVES]
	match rules.goal:
		"ore": label = ("CRISTAUX %d/%d" if fr else "CRYSTALS %d/%d") % [got, ORE]
		"mother": label = "LA MÈRE DES CAILLOUX" if fr else "THE MOTHER ROCK"
	draw_string(UiTheme.font(), Vector2(0, 32), label, HORIZONTAL_ALIGNMENT_CENTER, PW, 14, Color("5fe8ff"))
	if wave_t > 0.0:
		draw_string(UiTheme.font(), Vector2(0, 170), label, HORIZONTAL_ALIGNMENT_CENTER, PW, 24, Color(0.4, 0.95, 1.0, minf(1.0, wave_t)))
	if hyper_cd > 0.0:
		var full: float = {"shield": 5.0, "flip": 0.5}.get(rules.tool, 2.0)
		draw_arc(pos + o, 28, -PI / 2, -PI / 2 + TAU * (1.0 - hyper_cd / full), 24, Color(0.4, 1, 1, 0.3), 2.0)

## Dans le noir, seuls le phare et les environs du vaisseau éclairent. 1 : bien visible, 0 : invisible.
func light(p: Vector2, r: float) -> float:
	if rules.space != "dark":
		return 1.0
	var d := gap(pos, p)
	var near: float = clampf((210.0 + r - d.length()) / 70.0, 0.0, 1.0)
	var side: float = absf(angle_difference(ang, d.angle())) - r / maxf(40.0, d.length())
	return maxf(near, clampf((0.42 - side) * 6.0, 0.0, 1.0) * clampf((620.0 - d.length()) / 150.0, 0.0, 1.0))

func _draw_space(o: Vector2) -> void:
	match rules.space:
		"walls":
			var box := PackedVector2Array([Vector2(3, 3), Vector2(PW - 3, 3), Vector2(PW - 3, PH - 3), Vector2(3, PH - 3), Vector2(3, 3)])
			_neon(box, Color("ff8a3a"), 3.0)
		"star":
			for i in 3:
				draw_arc(MID + o, 46.0 + fposmod(i * 50.0 - t * 40.0, 150.0), 0, TAU, 48, Color(1, 0.7, 0.2, 0.13), 2.0, true)
			for k in 8:
				draw_circle(MID + o, 44.0 - k * 4.0 + sin(t * 4.0) * 2.0, Color(1.0, 0.55 + k * 0.05, 0.15, 0.22))
		"dark":
			var cone := PackedVector2Array([pos])
			for i in 9:
				cone.append(pos + Vector2.from_angle(ang - 0.42 + i * 0.105) * 560.0)
			draw_colored_polygon(cone, Color(1, 0.95, 0.6, 0.09))
			draw_circle(pos, 200, Color(1, 0.95, 0.6, 0.05))
	if rules.goal == "base" and station > 0:
		for a in 4:
			_neon(PackedVector2Array([MID + o, MID + o + Vector2.from_angle(t * 0.4 + a * PI / 2) * 30.0]), Color("9fd0ff"))
		_neon(_closed(PackedVector2Array(range(8).map(func(i): return Vector2.from_angle(i * PI / 4) * 30.0)), Transform2D(t * 0.4, MID + o)), Color("9fd0ff"), 2.5)
		for i in 10:
			draw_circle(MID + o + Vector2(-45 + i * 10, 46), 3.6, Color(0.4, 1, 0.5, 0.9) if i < station else Color(1, 0.3, 0.3, 0.4))
