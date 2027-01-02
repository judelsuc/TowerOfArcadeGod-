extends "res://styles/side_base.gd"
## Meat Boy : petites salles mortelles, saut mural, scies, et retour immédiat au départ.

const INFO := {
	"title": "Steak Tartare",
	"fr": "←→ : courir, glisser contre un mur   Haut ou X : sauter, aussi de mur en mur",
	"en": "←→: run, slide on walls   Up or X: jump, also from wall to wall",
	"goal_fr": "Finis les quatre salles avant la fin du temps. Mourir ne coûte que du temps.",
	"goal_en": "Clear all four rooms before time runs out. Dying only costs time.",
}

const RULES := {
	"power": [["none", "", ""], ["double", "double saut", "double jump"], ["glide", "cape : rester appuyé pour planer", "cape: hold to glide"], ["dash", "saut en l'air = ruée", "jump in mid-air = dash"]],
	"world": [["normal", "", ""], ["ice", "sol gelé", "icy floor"], ["moon", "gravité lunaire", "moon gravity"], ["wind", "rafales de vent", "gusts of wind"]],
	"danger": [["saws", "", ""], ["guns", "canons au mur", "wall cannons"], ["crumble", "billots qui s'effritent", "crumbling blocks"], ["clone", "ton ombre te suit : ne reviens pas dessus", "your shadow follows: do not cross it"]],
	"goal": [["exit", "", ""], ["key", "la porte veut une clé", "the door needs a key"], ["back", "sauve-la et ramène-la au départ", "save her and bring her back"], ["tide", "la marée monte", "the tide rises"]],
}

const RUN := 275.0
const JUMP := 610.0
const WALL_JUMP := 570.0
const SLIDE := 120.0
const DASH := 640.0
const DASH_T := 0.17
const SOFT := 0.55            # un billot fragile tient ce temps, puis manque pendant SOFT_GONE
const SOFT_GONE := 2.2
const LATE := 15              # retard de l'ombre, en dixièmes de seconde
const BULLET := 250.0

var rules: Dictionary = {}
var grav := 1550.0
var leap := JUMP

var rooms: Array = []      # {walls, saws, spikes, goal, start, route}
var room := 0
var body := {}
var deaths := 0
var was_held := false
var dead_t := 0.0
var next_t := 0.0
var stains: Array = []

func setup(data: LevelData) -> void:
	init_side(data, 5454)
	rules = data.params.rules
	if rules.world == "moon":
		grav = 760.0
		leap = 480.0
	time_left = 190.0 if rules.goal in ["key", "back"] else 140.0
	man_scale = 0.5
	tall = 42.0
	hw = 9.0
	var kinds := [_pits, _shaft, _mill, _climb]
	for i in 4:
		var j := rng.randi_range(i, 3)
		var k = kinds[j]
		kinds[j] = kinds[i]
		kinds[i] = k
	kinds.erase(_pits)
	kinds.push_front(_pits)
	for k in kinds:
		var r := {"walls": [Rect2(-60, -200, 80, 900), Rect2(PW - 20, -200, 80, 900), Rect2(-60, -200, PW + 120, 200)], "saws": [], "spikes": [], "route": [], "soft": [], "guns": []}
		k.call(r)
		if rules.danger == "guns":
			_guns(r)
		rooms.append(r)
	_enter(0)

func _saw(r: Dictionary, a: Vector2, b: Vector2, size: float, per: float) -> void:
	r.saws.append({"a": a, "b": b, "r": size, "per": per, "ph": rng.randf()})

## Deux canons sur les bords, à hauteur d'homme au-dessus du chemin. Leurs boulets s'arrêtent au premier mur.
func _guns(r: Dictionary) -> void:
	for k in 2:
		var at: Vector2 = r.route[rng.randi_range(0, r.route.size() - 1)]
		var dir := -1.0 if k == 0 else 1.0
		var p := Vector2(PW - 20 if k == 0 else 20.0, at.y - rng.randf_range(20, 34))
		var reach := PW - 40
		for w: Rect2 in r.walls:
			if p.y > w.position.y - 8 and p.y < w.end.y + 8 and w.size.x < 800 and w.position.x > 0 and w.end.x < PW:
				reach = minf(reach, (w.position.x - p.x if dir > 0 else p.x - w.end.x))
		if reach > 120.0 and (r.start - p).length() > 150.0:
			r.guns.append({"p": p, "dir": dir, "reach": reach, "per": rng.randf_range(1.7, 2.3), "ph": rng.randf()})

## Des piliers au-dessus des pointes, des scies qui montent et descendent entre eux.
func _pits(r: Dictionary) -> void:
	r.start = Vector2(80, 420)
	r.walls.append(Rect2(-20, 420, 210, 200))
	r.spikes.append(Rect2(190, 516, 590, 24))
	var x := 190.0
	var y := 420.0
	for i in 3:
		var gap := rng.randf_range(105, 135)
		var w := (590.0 - 4 * 120.0) / 3.0 + rng.randf_range(20, 40)
		var ny := clampf(y + rng.randf_range(-70, 60), 310, 450)
		if i != 1:
			_saw(r, Vector2(x + gap / 2, 210), Vector2(x + gap / 2, 470), 24, rng.randf_range(2.6, 3.4))
		x += gap
		y = ny
		r.walls.append(Rect2(x, y, w, 300))
		r.soft.append(r.walls.size() - 1)
		r.route.append(Vector2(x + w / 2, y))
		x += w
	r.walls.append(Rect2(780, 400, 220, 220))
	r.goal = Vector2(890, 400)
	r.key = [Vector2(r.route[1].x, r.route[1].y - 105), 2]

## Puits à gravir de mur en mur.
func _shaft(r: Dictionary) -> void:
	var a := rng.randf_range(300, 380)
	var w := rng.randf_range(125, 145)
	r.start = Vector2(80, 480)
	r.walls.append(Rect2(-20, 480, 1000, 100))
	r.walls.append(Rect2(a - 44, 60, 44, 330))
	r.walls.append(Rect2(a + w, 150, 900 - a, 400))
	_saw(r, Vector2(a, 300), Vector2(a, 300), 22, 3.0)
	_saw(r, Vector2(a + w, rng.randf_range(215, 235)), Vector2(a + w, 225), 20, 3.0)
	_saw(r, Vector2(a + w + 130, 150), Vector2(PW - 170, 150), 24, rng.randf_range(2.8, 3.6))
	r.route = [Vector2(a + w / 2, 480), Vector2(a + w / 2, 330), Vector2(a + w / 2, 200), Vector2(a + w + 40, 145)]
	r.goal = Vector2(895, 150)
	r.key = [Vector2(44, 365), 0]

## Scierie : des lames qui patrouillent entre des billots.
func _mill(r: Dictionary) -> void:
	r.start = Vector2(80, 470)
	r.walls.append(Rect2(-20, 470, 1000, 150))
	var x := 190.0
	for i in 3:
		var w := rng.randf_range(150, 175)
		_saw(r, Vector2(x + 30, 470), Vector2(x + w - 30, 470), rng.randf_range(22, 28), rng.randf_range(1.8, 2.8))
		x += w
		var h := rng.randf_range(50, 95)
		r.walls.append(Rect2(x, 470 - h, 56, h + 100))
		r.soft.append(r.walls.size() - 1)
		r.route.append(Vector2(x + 28, 470 - h))
		if i == 1:
			_saw(r, Vector2(x + 28, 180), Vector2(x + 28, 470 - h - 70), 22, 2.6)
		x += 56
	r.goal = Vector2(895, 470)
	r.key = [Vector2(r.route[2].x, r.route[2].y - 110), 3]

## Lacet : à droite, contre le mur, puis retour vers la gauche et sortie en haut.
func _climb(r: Dictionary) -> void:
	r.start = Vector2(80, 480)
	r.walls.append(Rect2(-20, 480, 480, 100))
	r.spikes.append(Rect2(460, 516, 200, 24))
	r.walls.append(Rect2(620, 480, 380, 100))
	r.walls.append(Rect2(300, 320, 460, 34))
	r.walls.append(Rect2(-20, 200, 200, 34))
	r.soft.append(r.walls.size() - 2)
	r.walls.append(Rect2(330, 130, 700, 34))
	_saw(r, Vector2(400, 320), Vector2(680, 320), 23, rng.randf_range(2.8, 3.6))
	_saw(r, Vector2(rng.randf_range(210, 235), 260), Vector2(225, 400), 20, rng.randf_range(2.4, 3.2))
	_saw(r, Vector2(520, 130), Vector2(740, 130), 22, rng.randf_range(2.2, 3.0))
	r.route = [Vector2(680, 480), Vector2(860, 440), Vector2(740, 315), Vector2(330, 315), Vector2(150, 200), Vector2(350, 125)]
	r.goal = Vector2(895, 130)
	r.key = [Vector2(915, 345), 2]

func _enter(i: int) -> void:
	room = i
	walls = rooms[i].walls
	stains.clear()
	_respawn()

func _respawn() -> void:
	dead_t = 0.0
	face = 1
	body = {"pos": rooms[room].start, "vel": Vector2.ZERO, "ground": true, "wall": 0, "wt": 0.0, "coy": 0.1, "buf": 0.0, "t": 0.0, "air": 1, "dash": 0.0, "look": 1.0, "done": not rules.goal in ["key", "back"], "soft": {}, "hist": []}
	feet = body.pos
	fx.ring(feet + Vector2(0, -20), Color("ff8a8a"), 30.0)

func saw_pos(s: Dictionary, at: float) -> Vector2:
	return s.a.lerp(s.b, 0.5 - 0.5 * cos(TAU * (at / s.per + s.ph)))

func bullet_x(q: Dictionary, at: float) -> float:
	return q.p.x + q.dir * BULLET * fposmod(at + q.ph * q.per, q.per)

func tide_y(at: float) -> float:
	return rooms[room].start.y + 95.0 - 15.0 * at if rules.goal == "tide" else 2000.0

## L'ombre refait le trajet avec LATE dixièmes de seconde de retard.
func shade(s: Dictionary) -> Vector2:
	if s.hist.size() <= LATE:
		return Vector2(-900, 0)
	return s.hist[0].lerp(s.hist[1], fposmod(s.t * 10.0, 1.0))

func deadly(s: Dictionary, margin := 0.0) -> bool:
	var me := box(s.pos, hw - 1, tall - 2).grow(margin)
	for q in rooms[room].saws:
		var c := saw_pos(q, s.t)
		if c.distance_to(c.clamp(me.position, me.end)) < q.r - 3:
			return true
	for r: Rect2 in rooms[room].spikes:
		if me.intersects(r.grow(-3)):
			return true
	for q in rooms[room].guns:
		var c := Vector2(bullet_x(q, s.t), q.p.y)
		if absf(c.x - q.p.x) < q.reach and c.distance_to(c.clamp(me.position, me.end)) < 8.0:
			return true
	if rules.danger == "clone" and shade(s).distance_to(s.pos) < 21.0 + margin:
		return true
	return s.pos.y > minf(600.0, tide_y(s.t))

func wind(at: float) -> float:
	return 120.0 * clampf(2.0 * sin(at * 1.5), -1.0, 1.0) if rules.world == "wind" else 0.0

## Murs présents : les billots fragiles disparaissent un moment après qu'on a posé le pied dessus.
func _standing(s: Dictionary) -> Array:
	var all: Array = rooms[room].walls
	for i in s.soft:
		if s.t - s.soft[i] > SOFT:
			all = all.duplicate()
			all[i] = Rect2(-5000, 0, 1, 1)
	return all

func _step_soft(s: Dictionary) -> void:
	for i in rooms[room].soft:
		var w: Rect2 = rooms[room].walls[i]
		if s.soft.has(i) and s.t - s.soft[i] > SOFT + SOFT_GONE and not w.grow(2).intersects(box(s.pos)):
			s.soft = s.soft.duplicate()
			s.soft.erase(i)
		elif not s.soft.has(i) and s.ground and absf(s.pos.y - w.position.y) < 1.0 and s.pos.x > w.position.x - hw and s.pos.x < w.end.x + hw:
			s.soft = s.soft.duplicate()
			s.soft[i] = s.t

## Une image de physique, sans effet de bord : le jeu et le robot de test s'en servent.
func step_body(s: Dictionary, dx: float, press: bool, held: bool, delta: float) -> void:
	if rules.danger == "clone" and int((s.t + delta) * 10.0) != int(s.t * 10.0):
		s.hist = s.hist + [s.pos]
		if s.hist.size() > LATE + 1:
			s.hist.pop_front()
	s.t += delta
	if rules.danger == "crumble":
		_step_soft(s)
		walls = _standing(s)
	s.coy = 0.09 if s.ground else s.coy - delta
	s.wt -= delta
	s.buf = 0.1 if press else s.buf - delta
	if s.ground or s.wt > 0.0:
		s.air = 1
	if dx != 0.0:
		s.look = dx
	var grip := 3000.0 if s.ground else 1900.0
	if rules.world == "ice" and s.ground:
		grip = 620.0 if dx != 0.0 else 200.0
	s.vel.x = move_toward(s.vel.x, dx * RUN, grip * delta)
	if s.buf > 0.0 and s.coy > 0.0:
		s.vel.y = -leap
		s.coy = 0.0
		s.buf = 0.0
	elif s.buf > 0.0 and s.wt > 0.0:
		s.vel = Vector2(-s.wall * 330.0, -leap * WALL_JUMP / JUMP)
		s.wt = 0.0
		s.buf = 0.0
	elif press and s.air > 0 and rules.power in ["double", "dash"]:
		s.air = 0
		s.buf = 0.0
		if rules.power == "double":
			s.vel.y = -leap * 0.9
		else:
			s.dash = DASH_T
	if not held and s.vel.y < -leap * 0.45:
		s.vel.y = -leap * 0.45
	s.vel.y = minf(s.vel.y + grav * delta, 750.0)
	if s.wt > 0.05 and dx == s.wall and s.vel.y > SLIDE:
		s.vel.y = SLIDE
	if rules.power == "glide" and held and s.vel.y > 95.0:
		s.vel.y = 95.0
	if s.dash > 0.0:
		s.dash -= delta
		s.vel = Vector2(s.look * DASH, 0)
	var push := wind(s.t)
	var r := slide(s.pos, s.vel + Vector2(push, 0), hw, tall, delta)
	s.pos = r.pos
	s.vel = Vector2(r.vel.x - (push if r.wall == 0 else 0.0), r.vel.y)
	s.ground = r.ground
	if r.wall != 0 and not r.ground:
		s.wall = r.wall
		s.wt = 0.12
	if not s.done and box(s.pos).grow(8).has_point(key_at()):
		s.done = true

## Ce qu'il faut toucher avant la porte : la clé, ou celle qu'on sauve.
func key_at() -> Vector2:
	match rules.goal:
		"key": return rooms[room].key[0]
		"back": return rooms[room].goal + Vector2(0, -20)
	return body.pos

func exit_at() -> Vector2:
	return rooms[room].start if rules.goal == "back" else rooms[room].goal

func tick(delta: float) -> void:
	if next_t > 0.0:
		next_t -= delta
		if next_t <= 0.0:
			if room == 3:
				end(true, 100 + int(time_left / 2.0))
			else:
				_enter(room + 1)
		return
	if dead_t > 0.0:
		dead_t -= delta
		if dead_t <= 0.0:
			_respawn()
		return
	var was: Dictionary = body.duplicate()
	var held := Input.is_action_pressed("jump")
	step_body(body, dir_x(), held and not was_held, held, delta)
	was_held = held
	feet = body.pos
	vel = body.vel
	on_ground = body.ground
	touching = body.wall if body.wt > 0.0 else 0
	if body.dash > 0.0:
		fx.puff(feet + Vector2(0, -20), Color(1, 0.9, 0.9, 0.5), 1)
		if was.dash <= 0.0:
			Sfx.play("swish", 1.2)
	if body.done and not was.done and rules.goal in ["key", "back"]:
		Sfx.play("gem")
		fx.burst(key_at(), Color("ffe36b"), 16, 200.0)
		fx.popup(key_at() + Vector2(0, -20), loc("Au départ !", "Back to the start!") if rules.goal == "back" else loc("La porte s'ouvre !", "The door opens!"))
	if vel.y < -200 and was.vel.y > -200:
		Sfx.play("jump", 0.9)
		fx.puff(feet, Color("ff6a6a", 0.6), 5)
	if absf(vel.x) > 20:
		face = int(signf(vel.x))
	pose_man()
	if touching != 0 and not on_ground and vel.y > 0:
		anim(man, "climb")
		face = touching
	if (on_ground and absf(vel.x) > 30 or touching != 0) and frame(100000, 20) % 2 == 0 and stains.size() < 260:
		stains.append([feet + (Vector2(0, 2) if on_ground else Vector2(touching * hw, -rng.randf_range(8, 34))), rng.randf_range(2.0, 5.0)])
	if deadly(body):
		deaths += 1
		dead_t = 0.55
		Sfx.play("slime")
		fx.burst(feet + Vector2(0, -20), Color("d81e2e"), 34, 340.0, 5.0)
		fx.shake(7.0)
		for i in 14:
			stains.append([feet + Vector2(rng.randf_range(-34, 34), rng.randf_range(-34, 6)), rng.randf_range(3, 7)])
	elif body.done and box().grow(6).has_point(exit_at() + Vector2(0, -20)):
		next_t = 0.6
		GameManager.add_score(100)
		anim(man, "win")
		fx.popup(feet + Vector2(-14, -56), "+100")
		Sfx.play("ok")
		fx.burst(exit_at() + Vector2(0, -30), Color("ff8ab0"), 18, 180.0)

func paint() -> void:
	var r: Dictionary = rooms[room]
	var tint: Color = [Color(1.0, 0.72, 0.55), Color(0.75, 0.6, 0.85), Color(0.95, 0.55, 0.5), Color(0.6, 0.72, 0.9)][room]
	backdrop("backgroundColorFall" if room % 2 == 0 else "backgroundForest", 0.0, -260.0, 860.0, tint)
	draw_rect(Rect2(0, 0, PW, PH), Color(0.18, 0.05, 0.12, 0.42) if rules.world != "moon" else Color(0.03, 0.03, 0.2, 0.72))
	if rules.world == "moon":
		for i in 50:
			draw_circle(Vector2((i * 197) % 960, (i * 113) % 420), 1.0 + i % 3 * 0.6, Color(1, 1, 1, 0.8))
		spr("bg/moonFull", Vector2(700, 110), Vector2(130, 130))
	for i in 7:
		stand("bg/treeDead", Vector2(60 + i * 145, 540), 250 + (i * 57) % 120, i % 2 == 0, Color(0.16, 0.08, 0.14, 0.65))
	for q: Rect2 in r.spikes:
		var n := int(q.size.x / 30.0)
		for i in n:
			spr("tiles/spikes", Vector2(q.position.x + (i + 0.5) * q.size.x / n, q.get_center().y - 4), Vector2(q.size.x / n + 1, 34))
	for s in r.saws:
		if s.a.distance_to(s.b) > 20:
			draw_line(s.a, s.b, Color(0.1, 0.05, 0.08, 0.55), 5.0)
	for s in r.saws:
		_paint_saw(saw_pos(s, body.t), s.r)
	for i in walls.size():
		var w: Rect2 = walls[i]
		if w.size.x < 2.0:
			continue
		var shade_col := Color(0.62, 0.45, 0.5)
		if i in r.soft and rules.danger == "crumble":
			shade_col = Color(0.95, 0.8, 0.55)
			if body.soft.has(i):
				w.position.x += 2.5 * sin(body.t * 60.0)
		ground(w, "snow" if rules.world == "ice" else ("stone" if rules.world == "moon" else "dirt"), shade_col if rules.world != "ice" else shade_col.lightened(0.45), 38.0)
		if i in r.soft and rules.danger == "crumble":
			for k in 3:
				var c := Vector2(w.position.x + w.size.x * (0.2 + 0.3 * k), w.position.y + 6)
				draw_polyline(PackedVector2Array([c, c + Vector2(6, 12), c + Vector2(-3, 22), c + Vector2(4, 34)]), Color("3a1c1c"), 3.0)
	for s in stains:
		draw_circle(s[0], s[1], Color("a81020", 0.85))
	_paint_dangers(r)
	_paint_goal(r)
	if dead_t <= 0.0:
		draw_hero()
	if rules.danger == "clone" and body.hist.size() > LATE and dead_t <= 0.0:
		var c := shade(body)
		draw_circle(c + Vector2(0, -20), 26, Color(0.5, 0.1, 0.8, 0.25))
		man.facing = 1 if body.hist[1].x >= body.hist[0].x else -1
		draw_man(man, c, Color("2a0f3c"), man_scale, Color("b04cff"))
		man.facing = face
	if rules.world == "wind":
		var push := wind(body.t)
		for i in 26:
			var p := Vector2(fposmod(i * 139.0 + body.t * 40.0 + 380.0 * (1.0 - cos(body.t * 1.5)) * (0.7 + i % 3 * 0.2), 1000.0) - 20.0, 30 + (i * 83) % 490)
			draw_line(p, p + Vector2(push * 0.35, 0), Color(1, 1, 1, 0.45), 2.0)
	if rules.goal == "tide":
		var y := tide_y(body.t)
		tiled("tiles/lava_top", Rect2(0, y, PW, 40), Vector2(40, 40))
		draw_rect(Rect2(0, y + 38, PW, PH - y), Color("e8541e"))
	fx.draw(self)
	for i in 4:
		spr("tiles/hud_heart" if i < room or finished and time_left > 0.0 else "tiles/hud_heart_empty", Vector2(34 + i * 34, 26), Vector2(32, 32))
	text(Vector2(480, 26), loc("Salle %d/4   Morts : %d", "Room %d/4   Deaths: %d") % [room + 1, deaths], 14, Color.WHITE, 0)
	draw_clock()

func _paint_goal(r: Dictionary) -> void:
	var girl: Vector2 = r.goal
	var back: bool = rules.goal == "back"
	if back:
		stand("tiles/sign_exit", r.start + Vector2(-34, 0), 46, false, Color.WHITE if body.done else Color(0.5, 0.5, 0.5))
		if body.done:
			girl = feet + Vector2(-20.0 * face, -4)
	var g := exit_at()
	draw_circle(g + Vector2(0, -26), 38 + 3 * sin(clock_fx * 4), Color(1, 0.7, 0.8, 0.25 if body.done else 0.08))
	if not (back and body.done and dead_t > 0.0):
		stand("perso/female_" + ("cheer1" if next_t > 0 or frame(2, 2) else "stand"), girl, 54, not back or not body.done or face < 0)
		spr("tiles/heart", girl + Vector2(0, -66 + 3 * sin(clock_fx * 4)), Vector2(26, 26))
	if rules.goal == "key":
		if not body.done:
			for i in 4:
				draw_line(g + Vector2(-27 + i * 18, -74), g + Vector2(-27 + i * 18, 0), Color("2a1a22"), 7.0)
				draw_line(g + Vector2(-27 + i * 18, -74), g + Vector2(-27 + i * 18, 0), Color("c9b28a"), 3.0)
			var k: Vector2 = r.key[0] + Vector2(0, 3 * sin(clock_fx * 4))
			draw_circle(k, 24, Color(1, 0.9, 0.3, 0.25))
			for q in [[9.0, Color("5a3a00")], [5.0, Color("ffd23b")]]:
				draw_arc(k + Vector2(-9, 0), 8, 0, TAU, 20, q[1], q[0])
				draw_line(k, k + Vector2(19, 0), q[1], q[0])
				draw_line(k + Vector2(15, 0), k + Vector2(15, 9), q[1], q[0])

func _paint_dangers(r: Dictionary) -> void:
	for q in r.guns:
		var x := bullet_x(q, body.t)
		if absf(x - q.p.x) < q.reach:
			orb(Vector2(x, q.p.y), 8, Color("ff7a3a"))
		draw_rect(Rect2(q.p.x + (-4 if q.dir > 0 else -22), q.p.y - 11, 26, 22), Color("1c1420"))
		draw_rect(Rect2(q.p.x + (0 if q.dir > 0 else -18), q.p.y - 7, 18, 14), Color("7a8496"))

func _paint_saw(c: Vector2, radius: float) -> void:
	draw_circle(c, radius + 1, Color(0.08, 0.03, 0.05, 0.35))
	spr("tiles/saw", c, Vector2(radius, radius) * 2.25, false, Color(0.92, 0.9, 0.95), clock_fx * 14.0)
	if deaths > 0:
		draw_circle(c + Vector2.from_angle(clock_fx * 14) * radius * 0.6, 4, Color("c0182a"))
