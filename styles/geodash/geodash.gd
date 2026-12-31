extends "res://styles/side_base.gd"
## Geometry Dash : un cube, un bouton, des pointes. Rien n'est tiré au hasard sans être franchissable.

const INFO := {
	"title": "Cube Stressé",
	"title_en": "Stressed Cube",
	"fr": "Espace : sauter (garder appuyé pour enchaîner les sauts)",
	"en": "Space: jump (keep pressed to chain jumps)",
	"goal_fr": "Mène le cube au portail. Chaque drapeau franchi sert de point de reprise.",
	"goal_en": "Bring the cube to the portal. Each flag you pass is a checkpoint.",
}

const SPEED := 330.0
const JUMP := 830.0
const PAD := 1060.0
const GRAV := 3300.0
const S := 40.0
const FLOOR := 430.0

var spikes: Array = []     # Vector2 : pied de la pointe
var pads: Array = []
var orbs: Array = []       # pièces
var flags: Array = []
var length := 7600.0
var cube := {}
var save_at := 0
var dead_t := 0.0
var tries := 1
var rot := 0.0
var beat := 0.0
var hue := 0.0
var trail: Array = []
var skin := "block_yellow"

func setup(data: LevelData) -> void:
	init_side(data, 8989)
	hp = 6
	hp_max = 6
	hw = 17.0
	tall = 34.0
	hue = rng.randf()
	skin = ["block_yellow", "block_green", "block_blue", "block_red"][rng.randi() % 4]
	flags = [Vector2(120, FLOOR)]
	_generate()
	_respawn()

func _block(x: float, y: float, w: float, h: float) -> void:
	walls.append(Rect2(x, y, w, h))

func _generate() -> void:
	walls.append(Rect2(-600, FLOOR, length + 2400, 300))
	var x := 1150.0
	var n := 0
	var last := -1
	while x < length - 500:
		n += 1
		var k := rng.randi_range(0, mini(3 + n / 2, 7))
		if k == last:
			k = (k + 1) % 4
		last = k
		x = _pattern(k, x) + rng.randf_range(210, 270)
		if n % 4 == 0:
			flags.append(Vector2(x - 60, FLOOR))
			x += 230.0

## Chaque motif rend l'abscisse de sa fin. Tous se passent avec le saut du cube.
func _pattern(k: int, x: float) -> float:
	match k:
		0:
			spikes.append(Vector2(x, FLOOR))
			return x
		1:
			for i in 2:
				spikes.append(Vector2(x + i * 34, FLOOR))
			return x + 34
		2:
			_block(x, FLOOR - S, S * 3, S)
			spikes.append(Vector2(x + S * 3 + 24, FLOOR))
			_orb(x + S * 1.5, FLOOR - S - 34)
			return x + S * 3 + 24
		3:
			spikes.append(Vector2(x, FLOOR))
			spikes.append(Vector2(x + 270, FLOOR))
			_orb(x, FLOOR - 118)
			return x + 270
		4:  # escalier au-dessus des pointes
			for i in 3:
				_block(x + i * 180, FLOOR - S * (i + 1), 70, 20)
			for i in 12:
				spikes.append(Vector2(x + 90 + i * 34, FLOOR))
			_orb(x + 395, FLOOR - S * 3 - 34)
			return x + 90 + 11 * 34 + 60
		5:  # tremplin par-dessus un mur
			pads.append(Vector2(x, FLOOR))
			_block(x + 130, FLOOR - S * 3, S, S * 3)
			for i in 3:
				spikes.append(Vector2(x + 190 + i * 34, FLOOR))
			_orb(x + 150, FLOOR - S * 3 - 60)
			return x + 260
		6:  # pilier après pilier
			for i in 3:
				_block(x + i * 185, FLOOR - S, S * 1.5, S)
			for i in 9:
				if not _on_block(x + 82 + i * 34):
					spikes.append(Vector2(x + 82 + i * 34, FLOOR))
			return x + 440
		_:
			for i in 3:
				spikes.append(Vector2(x + i * 32, FLOOR))
			return x + 64

func _on_block(px: float) -> bool:
	return walls.any(func(w: Rect2) -> bool: return w.position.y < FLOOR and px > w.position.x - 14 and px < w.end.x + 14)

func _orb(x: float, y: float) -> void:
	orbs.append({"pos": Vector2(x, y), "on": true})

func _respawn() -> void:
	cube = {"pos": flags[save_at], "vy": 0.0, "ground": true, "dead": false}
	dead_t = 0.0
	trail.clear()
	feet = cube.pos
	fx.ring(feet + Vector2(0, -17), Color.WHITE, 40.0)

## Une image de physique, sans effet de bord : le jeu et le robot de test s'en servent.
func step_cube(s: Dictionary, held: bool, delta: float) -> void:
	if held and s.ground:
		s.vy = -JUMP
	s.vy = minf(s.vy + GRAV * delta, 1100.0)
	var r := slide(s.pos, Vector2(SPEED, s.vy), hw, tall, delta)
	if r.wall != 0:
		s.dead = true
	s.pos = r.pos
	s.vy = r.vel.y
	s.ground = r.ground
	for p in pads:
		if absf(p.x - s.pos.x) < 26 and s.pos.y > p.y - 14:
			s.vy = -PAD
			s.ground = false
	var me := box(s.pos, hw - 2, tall - 2)
	for q in spikes:
		if absf(q.x - s.pos.x) < 40 and me.intersects(Rect2(q.x - 7, q.y - 25, 14, 25)):
			s.dead = true

func tick(delta: float) -> void:
	beat += delta
	hue = fposmod(hue + delta * 0.012, 1.0)
	if dead_t > 0.0:
		dead_t -= delta
		if dead_t <= 0.0:
			_respawn()
		return
	var was: bool = cube.ground
	step_cube(cube, Input.is_action_pressed("ui_accept"), delta)
	if was and not cube.ground and cube.vy < -300.0:
		Sfx.play("jump", 1.2)
	feet = cube.pos
	if cube.ground:
		rot = lerpf(rot, snappedf(rot, PI / 2), 1.0 - exp(-24.0 * delta))
		if not was:
			fx.puff(feet, Color(1, 1, 1, 0.4), 4)
	else:
		rot += 6.4 * delta
	trail.append(feet + Vector2(0, -17))
	if trail.size() > 16:
		trail.pop_front()
	for o in orbs:
		if o.on and o.pos.distance_to(feet + Vector2(0, -17)) < 34:
			o.on = false
			GameManager.add_score(20)
			fx.popup(o.pos, "+20")
			Sfx.play("gem")
			fx.burst(o.pos, Color("ffe36b"), 12, 180.0)
	if save_at < flags.size() - 1 and feet.x > flags[save_at + 1].x:
		save_at += 1
		Sfx.play("ok")
		fx.burst(flags[save_at] + Vector2(0, -50), Color("7dff9a"), 16)
	if cube.dead:
		hp -= 1
		fx.boom(feet + Vector2(0, -17), 1.2)
		fx.shake(8.0)
		if hp <= 0:
			end(false)
			return
		tries += 1
		dead_t = 0.7
	elif feet.x > length:
		end(true, 400 + hp * 20)

func after(delta: float) -> void:
	cam.x = lerpf(cam.x, feet.x - 260.0, 1.0 if dead_t <= 0.0 and absf(cam.x - feet.x + 260) < 60 else 1.0 - exp(-7.0 * delta))
	cam.y = lerpf(cam.y, minf(0.0, feet.y - 210.0), 1.0 - exp(-5.0 * delta))

func paint() -> void:
	var pulse := pow(1.0 - fmod(beat * 2.2, 1.0), 2.0)
	var a := Color.from_hsv(hue, 0.72, 0.42)
	sky(a, Color.from_hsv(fposmod(hue + 0.08, 1.0), 0.6, 0.85))
	for i in 16:
		var sz := 90.0 + (i * 47) % 110
		var x := fposmod(i * 131.0 - cam.x * (0.08 + i % 3 * 0.05), 1240) - 140
		spr("tiles/block_empty", cam + Vector2(x, 40 + (i * 89) % 340), Vector2(sz, sz) * (1.0 + 0.04 * pulse), false, Color(a.lightened(0.35), 0.16 + 0.1 * pulse))
	var tone := Color.from_hsv(fposmod(hue + 0.02, 1.0), 0.5, 0.95)
	tiled("tiles/block_empty", Rect2(floorf(cam.x / 60) * 60, FLOOR, PW + 60, 180), Vector2(60, 60), Color.from_hsv(hue, 0.6, 0.55))
	draw_line(Vector2(0, FLOOR - cam.y), Vector2(PW, FLOOR - cam.y), Color(1, 1, 1, 0.95), 3.0)
	for w: Rect2 in walls:
		if w.position.y < FLOOR and seen(w):
			tiled("tiles/block_empty", w, Vector2(S, minf(S, w.size.y)), tone)
			var v := view(w)
			draw_rect(v, Color(1, 1, 1, 0.9), false, 2.0)
	for q in spikes:
		if absf(q.x - cam.x - 480) < 540:
			spr("tiles/spikes", q + Vector2(0, -17), Vector2(38, 38), false, Color(1, 1, 1).lerp(tone, 0.25))
	for p in pads:
		spr("tiles/spring" + ("_out" if absf(p.x - feet.x) < 50 and feet.y < FLOOR - 20 else ""), p + Vector2(0, -16), Vector2(44, 40))
	for i in flags.size():
		if i > 0:
			spr("tiles/flag_off", flags[i] + Vector2(0, -20), Vector2(42, 42))
			spr("tiles/flag_%s_" % ("green" if i <= save_at else "red") + ["a", "b"][frame(2, 5)], flags[i] + Vector2(0, -58), Vector2(46, 46))
	for o in orbs:
		if o.on:
			spr("tiles/star", o.pos, Vector2(36, 36) * (1.0 + 0.15 * pulse), false, Color.WHITE, clock_fx * 2)
	_paint_portal()
	for i in trail.size():
		var k := float(i) / trail.size()
		draw_rect(Rect2(trail[i] - cam - Vector2(6, 6) * k, Vector2(12, 12) * k), Color(tone.lightened(0.4), 0.4 * k))
	if dead_t <= 0.0 and hp > 0:
		var c := feet + Vector2(0, -17)
		spr("tiles/" + skin, c, Vector2(40, 40), false, Color.WHITE, rot)
		draw_set_transform(c - cam, rot, Vector2.ONE)
		for s in [-1, 1]:
			draw_rect(Rect2(s * 7 - 4, -9, 8, 9), Color("1c1630"))
			draw_rect(Rect2(s * 7 - 1, -8, 3, 4), Color.WHITE)
		draw_rect(Rect2(-9, 5, 18, 5), Color("1c1630"))
		draw_set_transform(Vector2.ZERO)
	fx.draw(self, -cam)
	draw_hearts()
	draw_progress(feet.x / length)
	text(Vector2(944, 22), loc("Essai %d", "Try %d") % tries, 14, Color.WHITE, 1)

func _paint_portal() -> void:
	var c := Vector2(length + 20, FLOOR - 80) - cam
	if c.x > PW + 100:
		return
	for i in 5:
		draw_set_transform(c, 0.0, Vector2(0.45, 1.0))
		draw_arc(Vector2.ZERO, 90 - i * 14 + 4 * sin(clock_fx * 6 + i), clock_fx * 3 + i, clock_fx * 3 + i + 4.6, 32, Color.from_hsv(fposmod(0.3 + i * 0.06, 1.0), 0.6, 1.0), 9.0)
	draw_set_transform(Vector2.ZERO)
