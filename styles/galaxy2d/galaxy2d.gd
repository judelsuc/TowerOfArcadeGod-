extends StyleBase

const INFO := {
	"title": "Petites Planètes",
	"title_en": "Tiny Planets",
	"fr": "← → : courir autour des planètes   Haut ou X : sauter",
	"en": "← →: run around the planets   Up or X: jump",
	"goal_fr": "Saute de planète en planète jusqu'à la grande étoile, avant que le trou noir ne te rattrape.",
	"goal_en": "Hop from planet to planet up to the big star before the black hole catches you.",
}

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/galaxy2d/"
const LAST := 12  ## numéro de la dernière planète
const RUN := 200.0
const JUMP := 440.0
const GRAV := 900.0
const S := 0.62  ## taille du bonhomme
const FEET := 44.0 * S
const DECO := [["bush", "grass", "mushroom_red", "fence"], ["cactus", "rock", "grass"], ["grass_purple", "mushroom_brown", "rock"], ["rock", "grass"], ["rock", "cactus", "mushroom_brown"]]

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var man := StickMan.new()
var planets: Array = []  ## {"p","r","k","deco":[[angle,nom]],"spikes":[angles]}
var foes: Array = []  ## {"i","a","dir","fire","flat"}
var stars: Array = []  ## {"p","got"}
var goal := Vector2.ZERO
var pos := Vector2.ZERO  ## hanche
var vel := Vector2.ZERO
var cur := 0  ## planète qui attire
var ground := false
var up := Vector2.UP
var hp := 3
var invuln := 0.0
var held := 0.0  ## touche gauche/droite tenue, et sens choisi à l'appui
var way := 1.0
var buffer := 0.0
var hole := -560.0
var cam := 0.0
var picked := 0
var t := 0.0
var glow := Node2D.new()
var swirl := Node2D.new()
var front := Node2D.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	front.draw.connect(_draw_front)
	add_child(glow)
	swirl.material = add
	swirl.draw.connect(_draw_swirl)
	add_child(swirl)
	add_child(front)
	var p := Vector2(200, 320)
	var r := 105.0
	for i in LAST + 1:
		if i > 0:
			for attempt in 60:
				var r2 := rng.randf_range(58, 112) if i < LAST else 110.0
				var q := p + Vector2.from_angle(rng.randf_range(-1.0, 1.0)) * (r + r2 + rng.randf_range(80, 118))
				# Dans l'écran, et loin de l'avant-dernière planète.
				if q.y - r2 < 80 or q.y + r2 > PH - 66 or (i > 1 and q.distance_to(planets[i - 2].p) < r2 + planets[i - 2].r + 90):
					if attempt < 59:
						continue
					var reach := r + r2 + 95.0
					q = Vector2(p.x + sqrt(maxf(0.0, reach * reach - (300.0 - p.y) * (300.0 - p.y))), 300)
				p = q
				r = r2
				break
		planets.append({"p": p, "r": r, "k": (i + data.seed) % 5, "deco": [], "spikes": []})
	for i in LAST + 1:
		_furnish(i)
	goal = planets[LAST].p + Vector2(0, -planets[LAST].r - 62)
	pos = planets[0].p + Vector2(0, -planets[0].r - FEET)
	ground = true

func _furnish(i: int) -> void:
	var pl: Dictionary = planets[i]
	var busy: Array = []
	if i > 0:
		busy.append((planets[i - 1].p - pl.p).angle())
	else:
		busy.append(-PI / 2)
	if i < LAST:
		busy.append((planets[i + 1].p - pl.p).angle())
	else:
		busy.append(-PI / 2)
	# Piques et ennemis jamais là où l'on arrive ni là d'où l'on saute.
	if i > 1 and pl.r > 72:
		for k in 12:
			var a := rng.randf() * TAU
			if busy.all(func(b): return absf(angle_difference(a, b)) * pl.r > 95.0):
				pl.spikes.append(a)
				break
	if i > 0:
		for k in (2 if i > 5 and pl.r > 85 else 1):
			var a: float = busy[0] + PI + (k - 0.5) * 0.9
			foes.append({"i": i, "a": a, "dir": -1.0 if rng.randf() < 0.5 else 1.0, "fire": i > 5 and k == 0, "flat": 0.0})
	for k in 3:
		var a := rng.randf() * TAU
		stars.append({"p": pl.p + Vector2.from_angle(a) * (pl.r + 38.0), "got": false})
	var names: Array = DECO[pl.k]
	for k in int(pl.r / 14.0):
		var a := k * TAU / int(pl.r / 14.0) + rng.randf_range(-0.2, 0.2)
		if pl.spikes.all(func(b): return absf(angle_difference(a, b)) * pl.r > 50.0):
			pl.deco.append([a, names[rng.randi_range(0, names.size() - 1)], rng.randf_range(0.5, 0.8)])

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	man.update(delta)
	queue_redraw()
	glow.queue_redraw()
	front.queue_redraw()
	swirl.queue_redraw()
	if finished:
		return
	invuln -= delta
	buffer -= delta
	if Input.is_action_just_pressed("jump"):
		buffer = 0.12
	# Le sens (horaire ou non) est choisi à l'appui selon l'écran, puis gardé tant que la touche est tenue.
	var x := Input.get_axis("ui_left", "ui_right")
	if x != held:
		held = x
		way = -1.0 if up.y > 0.35 else 1.0
	var pl := _attract()
	up = (pos - pl.p).normalized()
	var side := Vector2(-up.y, up.x)
	var want := x * way * RUN
	if ground:
		vel = side * want
		if buffer > 0.0:
			buffer = 0.0
			ground = false
			vel += up * JUMP
			Sfx.play("jump")
			fx.puff(pos - up * FEET, Color(1, 1, 1, 0.5))
			man.play("jump")
	else:
		vel += side * (want - vel.dot(side)) * minf(1.0, delta * 4.0) - up * GRAV * delta
		if not Input.is_action_pressed("jump") and vel.dot(up) > 150.0:
			vel -= up * 900.0 * delta  # saut plus court si l'on relâche
	var was := pos
	pos += vel * delta
	var falling := vel.dot(up) < 0.0
	pl = _attract()
	up = (pos - pl.p).normalized()
	if pos.distance_to(pl.p) <= pl.r + FEET + (0.5 if ground else 0.0):
		if not ground:
			Sfx.play("step")
			fx.puff(pos - up * FEET, Color(1, 1, 1, 0.4))
		ground = true
	if ground:
		pos = pl.p + up * (pl.r + FEET)
		man.play("run" if x != 0.0 else "idle")
	elif falling:
		man.play("fall")
	if x != 0.0:
		man.facing = int(signf(x * way))
	_touch(pl, falling and not ground, was)
	hole += delta * (37.0 if pos.x - hole < 900.0 else 220.0)
	if not finished and pos.x < hole + 95.0:
		hp = 0
		_lose()
	cam = lerpf(cam, clampf(pos.x - 380.0, 0.0, planets[LAST].p.x + 260.0 - PW), minf(1.0, delta * 5.0))

func _attract() -> Dictionary:
	var best := INF
	var was := cur
	for i in planets.size():
		var d: float = pos.distance_to(planets[i].p) - planets[i].r
		if i == was:
			d -= 12.0  # évite d'hésiter entre deux planètes
		if d < best:
			best = d
			cur = i
	return planets[cur]

func foe_pos(e: Dictionary) -> Vector2:
	return planets[e.i].p + Vector2.from_angle(e.a) * (planets[e.i].r + 14.0)

func _touch(pl: Dictionary, falling: bool, _was: Vector2) -> void:
	for s in stars:
		if not s.got and pos.distance_to(s.p) < 34.0:
			s.got = true
			picked += 1
			GameManager.add_score(6)
			fx.burst(s.p - Vector2(cam, 0), Color("ffe04a"), 10, 160, 4, 0)
			fx.popup(s.p - Vector2(cam, 0), "+6")
			if picked % 8 == 0 and hp < 3:
				hp += 1
				fx.popup(pos - Vector2(cam, 40), "+1", Color("ff7a9a"), 18)
	for e in foes:
		if e.flat > 0.0:
			e.flat += get_physics_process_delta_time()
			continue
		e.a += e.dir * (52.0 if e.fire else 36.0) * get_physics_process_delta_time() / planets[e.i].r
		var walls: Array = planets[e.i].spikes.duplicate()
		walls.append((planets[e.i - 1].p - planets[e.i].p).angle())  # laisse libre le point d'arrivée
		for a in walls:
			if absf(angle_difference(e.a, a)) * planets[e.i].r < 48.0:
				e.dir = signf(angle_difference(a, e.a))
		if e.i != cur:
			continue
		var d := pos - foe_pos(e)
		var high := d.dot(up)
		if d.length() < 38.0:
			if falling and high > 14.0:
				e.flat = 0.01
				vel = vel - up * vel.dot(up) + up * 330.0
				GameManager.add_score(15)
				Sfx.play("hit")
				fx.burst(foe_pos(e) - Vector2(cam, 0), Color("ff7a4a") if e.fire else Color("c07af0"), 12, 180)
				fx.popup(foe_pos(e) - Vector2(cam, 20), "+15")
			elif d.length() < 32.0:
				_hurt()
	foes = foes.filter(func(e): return e.flat < 0.5)
	for a in pl.spikes:
		var tip: Vector2 = pl.p + Vector2.from_angle(a) * (pl.r + 8.0)
		if (pos - up * FEET * 0.7).distance_to(tip) < 24.0:
			_hurt()
	if not finished and pos.distance_to(goal) < 52.0:
		finished = true
		man.play("win")
		GameManager.add_score(150 + hp * 30)
		for c in ["ffe04a", "ff8ad0", "7ae0ff"]:
			Sfx.play("power")
			fx.burst(goal - Vector2(cam, 0), Color(c), 20, 340, 6, 60)
		fx.ring(goal - Vector2(cam, 0), Color.WHITE, 160)
		level_won.emit()

func _hurt() -> void:
	if invuln > 0.0 or finished:
		return
	invuln = 1.5
	hp -= 1
	ground = false
	vel = up * 320.0
	fx.shake(8.0)
	fx.burst(pos - Vector2(cam, 0), Color("ff5a5a"), 14, 200)
	if hp <= 0:
		_lose()

func _lose() -> void:
	finished = true
	man.play("ko")
	fx.shake(12.0)
	level_lost.emit()

func _spr(name: String, p: Vector2, size: Vector2, rot := 0.0, col := Color.WHITE, on: CanvasItem = self, anchor := 0.5) -> void:
	on.draw_set_transform(p, rot)
	on.draw_texture_rect(Sprites.tex(ART + name), Rect2(Vector2(-size.x / 2, -absf(size.y) * anchor), size), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var o := fx.offset - Vector2(cam, 0)
	draw_texture_rect(Sprites.tex(ART + "nebula.webp"), Rect2(-20.0 - cam * 0.08, -20, 1240, 698), false)
	for i in 70:
		var q := Vector2(fposmod(i * 173.7 - cam * (0.15 + (i % 3) * 0.1), PW), fposmod(i * 97.3, PH))
		draw_circle(q, 0.8 + (i % 3) * 0.5, Color(1, 1, 1, 0.45 + 0.35 * sin(t * 2.0 + i)))
	for pl in planets:
		var c: Vector2 = pl.p + o
		if c.x < -260 or c.x > PW + 260:
			continue
		# Halo : la zone où cette planète attire.
		for k in 5:
			draw_circle(c, pl.r + 14.0 + k * 9.0, Color(0.6, 0.8, 1.0, 0.035))
		for a in pl.spikes:
			for k in [-1, 1]:
				var b: float = a + k * 13.0 / pl.r
				_spr("spikes.png", c + Vector2.from_angle(b) * (pl.r - 3.0), Vector2(30, 30), b + PI / 2, Color.WHITE, self, 1.0)
		for d in pl.deco:
			_spr(d[1] + ".png", c + Vector2.from_angle(d[0]) * (pl.r - 3.0), Vector2(56, 56) * d[2], d[0] + PI / 2, Color.WHITE, self, 1.0)
		var w: float = pl.r / 0.44
		_spr("p%d.webp" % pl.k, c, Vector2(w, w))
		draw_arc(c, pl.r - 1.0, 0, TAU, 72, Color("2c2a3c"), 4.0, true)
	for e in foes:
		var n := "slime_fire" if e.fire else "slime_normal"
		var f := "_flat" if e.flat > 0.0 else ("_walk_a" if fmod(t * 4.0 + e.a, 2.0) < 1.0 else "_walk_b")
		var a: float = e.a + PI / 2
		_spr(n + f + ".png", planets[e.i].p + o + Vector2.from_angle(e.a) * (planets[e.i].r - 1.0), Vector2(-46 * e.dir, 46), a, Color.WHITE, self, 1.0)
	for s in stars:
		if not s.got:
			_spr("star.png", s.p + o, Vector2(40, 40) * (1.0 + 0.1 * sin(t * 4.0 + s.p.x)), sin(t * 2.0 + s.p.x) * 0.3)
	_spr("star.png", goal + o + Vector2(0, sin(t * 2.5) * 6.0), Vector2(150, 150) if not finished or hp <= 0 else Vector2(190, 190), sin(t * 1.5) * 0.15)
	if invuln <= 0.0 or fmod(t, 0.16) < 0.09 or finished:
		draw_set_transform(pos + o, up.angle() + PI / 2, Vector2(S, S))
		man.pos = Vector2.ZERO
		man.draw_on(self, Color("f4f6ff"), 7.0)
		draw_set_transform(Vector2.ZERO)
	var x := hole - cam
	if x > -400.0:
		var c := Vector2(x - 60.0, PH / 2)
		for k in 12:
			draw_circle(c, 420.0 - k * 20.0, Color(0.02, 0, 0.06, 0.16))
		draw_rect(Rect2(-10, -10, maxf(0.0, c.x - 60.0), PH + 20), Color(0.02, 0, 0.05, 0.9))
		draw_circle(c, 150, Color(0, 0, 0.01))

func _draw_glow() -> void:
	var o := fx.offset - Vector2(cam, 0)
	_spr("star_07.png", goal + o, Vector2(260, 260), t * 0.4, Color(1.0, 0.8, 0.3, 0.7), glow)
	for s in stars:
		if not s.got:
			_spr("circle_05.png", s.p + o, Vector2(70, 70), 0, Color(1.0, 0.8, 0.2, 0.35), glow)

## Trou noir : tourbillon lumineux qui avance ; le disque et l'ombre sont dessinés dessous, dans _draw.
func _draw_swirl() -> void:
	var x := hole - cam
	if x < -400.0:
		return
	var c := Vector2(x - 60.0, PH / 2)
	for k in 5:
		_spr("twirl_02.png", c, Vector2(860, 860) * (1.0 - k * 0.1), -t * (0.8 + k * 0.4) + k, Color(0.55 - k * 0.05, 0.25, 1.0, 0.55), swirl)
		_spr("twirl_01.png", c, Vector2(560, 560) * (1.0 - k * 0.07), -t * (1.4 + k * 0.3) - k, Color(1.0, 0.5, 0.25 + k * 0.1, 0.4), swirl)

func _draw_front() -> void:
	var x := hole - cam
	fx.draw(front)
	var fr := SaveSystem.lang == "fr"
	UiTheme.bar(front, Rect2(300, 20, 360, 10), pos.x / planets[LAST].p.x, Color("ffd84a"))
	var hx := 300.0 + 360.0 * clampf(hole / planets[LAST].p.x, 0.0, 1.0)
	front.draw_circle(Vector2(hx, 25), 10, Color("9a4aff"))
	front.draw_circle(Vector2(hx, 25), 7, Color("0a0414"))
	_spr("star.png", Vector2(668, 25), Vector2(46, 46), 0, Color.WHITE, front)
	for i in 3:
		UiTheme.text(front, Vector2(20 + i * 30, 36), "♥", 22, Color("ff4a6a") if i < hp else Color(1, 1, 1, 0.2))
	_spr("star.png", Vector2(PW - 104, 26), Vector2(52, 52), 0, Color.WHITE, front)
	UiTheme.text(front, Vector2(PW - 82, 34), "x %d" % picked, 16)
	if x > -200.0 and not finished and pos.x - hole < 330.0:
		UiTheme.text(front, Vector2(480, 70), "LE TROU NOIR APPROCHE !" if fr else "THE BLACK HOLE IS COMING!", 14, Color(1, 0.5, 0.9, 0.6 + 0.4 * sin(t * 8.0)), 0)
