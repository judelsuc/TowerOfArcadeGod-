extends "res://styles/side_base.gd"
## Meat Boy : petites salles mortelles, saut mural, scies, et retour immédiat au départ.

const INFO := {
	"title": "Steak Tartare",
	"fr": "←→ : courir, glisser contre un mur   Haut ou X : sauter, aussi de mur en mur",
	"en": "←→: run, slide on walls   Up or X: jump, also from wall to wall",
	"goal_fr": "Rejoins la sortie des quatre salles. Mourir ne coûte que du temps.",
	"goal_en": "Reach the exit of all four rooms. Dying only costs time.",
}

const RUN := 275.0
const JUMP := 610.0
const WALL_JUMP := 570.0
const SLIDE := 120.0

var rooms: Array = []      # {walls, saws, spikes, goal, start, route}
var room := 0
var t := 0.0               # temps dans la salle : les scies repartent du même point
var body := {}
var deaths := 0
var was_held := false
var dead_t := 0.0
var next_t := 0.0
var stains: Array = []

func setup(data: LevelData) -> void:
	init_side(data, 5454)
	time_left = 140.0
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
		var r := {"walls": [Rect2(-60, -200, 80, 900), Rect2(PW - 20, -200, 80, 900), Rect2(-60, -200, PW + 120, 200)], "saws": [], "spikes": [], "route": []}
		k.call(r)
		rooms.append(r)
	_enter(0)

func _saw(r: Dictionary, a: Vector2, b: Vector2, size: float, per: float) -> void:
	r.saws.append({"a": a, "b": b, "r": size, "per": per, "ph": rng.randf()})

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
		r.route.append(Vector2(x + w / 2, y))
		x += w
	r.walls.append(Rect2(780, 400, 220, 220))
	r.goal = Vector2(890, 400)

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
		r.route.append(Vector2(x + 28, 470 - h))
		if i == 1:
			_saw(r, Vector2(x + 28, 180), Vector2(x + 28, 470 - h - 70), 22, 2.6)
		x += 56
	r.goal = Vector2(895, 470)

## Lacet : à droite, contre le mur, puis retour vers la gauche et sortie en haut.
func _climb(r: Dictionary) -> void:
	r.start = Vector2(80, 480)
	r.walls.append(Rect2(-20, 480, 480, 100))
	r.spikes.append(Rect2(460, 516, 200, 24))
	r.walls.append(Rect2(620, 480, 380, 100))
	r.walls.append(Rect2(300, 320, 460, 34))
	r.walls.append(Rect2(-20, 200, 200, 34))
	r.walls.append(Rect2(330, 130, 700, 34))
	_saw(r, Vector2(400, 320), Vector2(680, 320), 23, rng.randf_range(2.8, 3.6))
	_saw(r, Vector2(rng.randf_range(210, 235), 260), Vector2(225, 400), 20, rng.randf_range(2.4, 3.2))
	_saw(r, Vector2(520, 130), Vector2(740, 130), 22, rng.randf_range(2.2, 3.0))
	r.route = [Vector2(680, 480), Vector2(860, 440), Vector2(740, 315), Vector2(330, 315), Vector2(150, 200), Vector2(350, 125)]
	r.goal = Vector2(895, 130)

func _enter(i: int) -> void:
	room = i
	walls = rooms[i].walls
	stains.clear()
	_respawn()

func _respawn() -> void:
	t = 0.0
	dead_t = 0.0
	face = 1
	body = {"pos": rooms[room].start, "vel": Vector2.ZERO, "ground": true, "wall": 0, "wt": 0.0, "coy": 0.1, "buf": 0.0}
	feet = body.pos
	fx.ring(feet + Vector2(0, -20), Color("ff8a8a"), 30.0)

func saw_pos(s: Dictionary, at: float) -> Vector2:
	return s.a.lerp(s.b, 0.5 - 0.5 * cos(TAU * (at / s.per + s.ph)))

func deadly(p: Vector2, at: float, margin := 0.0) -> bool:
	var me := box(p, hw - 1, tall - 2).grow(margin)
	for s in rooms[room].saws:
		var c := saw_pos(s, at)
		if c.distance_to(c.clamp(me.position, me.end)) < s.r - 3:
			return true
	for r: Rect2 in rooms[room].spikes:
		if me.intersects(r.grow(-3)):
			return true
	return p.y > 600

## Une image de physique, sans effet de bord : le jeu et le robot de test s'en servent.
func step_body(s: Dictionary, dx: float, press: bool, held: bool, delta: float) -> void:
	s.coy = 0.09 if s.ground else s.coy - delta
	s.wt -= delta
	s.buf = 0.1 if press else s.buf - delta
	s.vel.x = move_toward(s.vel.x, dx * RUN, (3000.0 if s.ground else 1900.0) * delta)
	if s.buf > 0.0 and s.coy > 0.0:
		s.vel.y = -JUMP
		s.coy = 0.0
		s.buf = 0.0
	elif s.buf > 0.0 and s.wt > 0.0:
		s.vel = Vector2(-s.wall * 330.0, -WALL_JUMP)
		s.wt = 0.0
		s.buf = 0.0
	if not held and s.vel.y < -JUMP * 0.45:
		s.vel.y = -JUMP * 0.45
	s.vel.y = minf(s.vel.y + 1550.0 * delta, 750.0)
	if s.wt > 0.05 and dx == s.wall and s.vel.y > SLIDE:
		s.vel.y = SLIDE
	var r := slide(s.pos, s.vel, hw, tall, delta)
	s.pos = r.pos
	s.vel = r.vel
	s.ground = r.ground
	if r.wall != 0 and not r.ground:
		s.wall = r.wall
		s.wt = 0.12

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
	t += delta
	var was: Dictionary = body.duplicate()
	var held := Input.is_action_pressed("jump")
	step_body(body, dir_x(), held and not was_held, held, delta)
	was_held = held
	feet = body.pos
	vel = body.vel
	on_ground = body.ground
	touching = body.wall if body.wt > 0.0 else 0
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
	if deadly(feet, t):
		deaths += 1
		dead_t = 0.55
		Sfx.play("slime")
		fx.burst(feet + Vector2(0, -20), Color("d81e2e"), 34, 340.0, 5.0)
		fx.shake(7.0)
		for i in 14:
			stains.append([feet + Vector2(rng.randf_range(-34, 34), rng.randf_range(-34, 6)), rng.randf_range(3, 7)])
	elif box().grow(6).has_point(rooms[room].goal + Vector2(0, -20)):
		next_t = 0.6
		GameManager.add_score(100)
		anim(man, "win")
		fx.popup(feet + Vector2(-14, -56), "+100")
		Sfx.play("ok")
		fx.burst(rooms[room].goal + Vector2(0, -30), Color("ff8ab0"), 18, 180.0)

func paint() -> void:
	var r: Dictionary = rooms[room]
	var tint: Color = [Color(1.0, 0.72, 0.55), Color(0.75, 0.6, 0.85), Color(0.95, 0.55, 0.5), Color(0.6, 0.72, 0.9)][room]
	backdrop("backgroundColorFall" if room % 2 == 0 else "backgroundForest", 0.0, -260.0, 860.0, tint)
	draw_rect(Rect2(0, 0, PW, PH), Color(0.18, 0.05, 0.12, 0.42))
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
		_paint_saw(saw_pos(s, t), s.r)
	for w: Rect2 in walls:
		ground(w, "dirt", Color(0.62, 0.45, 0.5), 38.0)
	for s in stains:
		draw_circle(s[0], s[1], Color("a81020", 0.85))
	var g: Vector2 = r.goal
	draw_circle(g + Vector2(0, -26), 38 + 3 * sin(clock_fx * 4), Color(1, 0.7, 0.8, 0.25))
	stand("perso/female_" + ("cheer1" if next_t > 0 or frame(2, 2) else "stand"), g, 54, true)
	spr("tiles/heart", g + Vector2(0, -66 + 3 * sin(clock_fx * 4)), Vector2(26, 26))
	if dead_t <= 0.0:
		draw_hero()
	fx.draw(self)
	for i in 4:
		spr("tiles/hud_heart" if i < room or finished and hp > 0 and next_t <= 0 else "tiles/hud_heart_empty", Vector2(34 + i * 34, 26), Vector2(32, 32))
	text(Vector2(480, 26), loc("Salle %d/4   Morts : %d", "Room %d/4   Deaths: %d") % [room + 1, deaths], 14, Color.WHITE, 0)
	draw_clock()

func _paint_saw(c: Vector2, radius: float) -> void:
	draw_circle(c, radius + 1, Color(0.08, 0.03, 0.05, 0.35))
	spr("tiles/saw", c, Vector2(radius, radius) * 2.25, false, Color(0.92, 0.9, 0.95), clock_fx * 14.0)
	if deaths > 0:
		draw_circle(c + Vector2.from_angle(clock_fx * 14) * radius * 0.6, 4, Color("c0182a"))
