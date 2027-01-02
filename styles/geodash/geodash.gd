extends "res://styles/side_base.gd"
## Geometry Dash : un cube, un bouton, des pointes. Rien n'est tiré au hasard sans être franchissable.

const INFO := {
	"title": "Cube Stressé",
	"title_en": "Stressed Cube",
	"fr": "Espace : sauter, ou le pouvoir du jour (rester appuyé compte)",
	"en": "Space: jump, or today's power (holding counts)",
	"goal_fr": "Mène le cube au portail. Chaque drapeau franchi sert de point de reprise.",
	"goal_en": "Bring the cube to the portal. Each flag you pass is a checkpoint.",
}

const RULES := {
	"form": [["cube", "", ""], ["double", "double saut en l'air", "double jump in the air"], ["robot", "appui long = saut haut", "long press = high jump"],
		["ball", "balle : Espace retourne la gravité", "ball: Space flips gravity"], ["ship", "fusée : appuyer pour monter", "rocket: hold to climb"]],
	"extra": [["none", "", ""], ["saws", "scies qui montent et descendent", "saws going up and down"], ["rings", "anneaux : Espace en plein vol", "rings: Space in mid-air"],
		["flip", "portails de plafond", "ceiling portals"]],
	"pace": [["steady", "", ""], ["gears", "zones rapides et lentes", "fast and slow zones"]],
	"view": [["normal", "", ""], ["mirror", "on court vers la gauche", "running to the left"], ["turn", "l'écran se retourne aux drapeaux", "flags turn the screen over"], ["dark", "panne de lumière", "lights out"]],
	"goal": [["flags", "", ""], ["stars", "le portail se paie en étoiles", "the portal costs stars"], ["sprint", "court, mais sans drapeau", "short, but no flags"]],
}
const RULES_OUT := [{"form": "ball", "extra": "rings"}, {"form": "ship", "extra": "rings"}, {"form": "ball", "extra": "flip"}, {"form": "ship", "extra": "flip"}]

const SPEED := 330.0
const JUMP := 830.0
const PAD := 1060.0
const GRAV := 3300.0
const S := 40.0
const FLOOR := 430.0
const ROBOT := 540.0          # vitesse de montée du saut long, tenue au plus FUEL secondes
const FUEL := 0.26
const PATTERNS := {"cube": 8, "double": 10, "robot": 10, "ball": 6, "ship": 5}

var rules: Dictionary = {}
var spikes: Array = []     # Vector2 : pied de la pointe
var hangs: Array = []      # pointes du plafond, accrochées en ce point
var saws: Array = []       # {x, y: hauteur à la rencontre, far: autre bout du rail, r}
var rings: Array = []      # Vector2
var gates: Array = []      # portails de gravité {x, g}
var gears: Array = []      # [x, allure]
var ceil_y := FLOOR - 330.0
var pads: Array = []
var orbs: Array = []       # pièces
var flags: Array = []
var length := 7600.0
var need := 0              # étoiles demandées par le portail
var cube := {}
var save_at := 0
var dead_t := 0.0
var tries := 1
var rot := 0.0
var beat := 0.0
var hue := 0.0
var trail: Array = []
var skin := "block_yellow"
var over := 1.0            # sens de l'image, -1 : tête en bas
var hud := Node2D.new()    # textes et jauges, jamais retournés
var notes := Fx.new()

func setup(data: LevelData) -> void:
	init_side(data, 8989)
	rules = data.params.rules
	hp = 6
	hw = 17.0
	tall = 34.0
	hue = rng.randf()
	skin = ["block_yellow", "block_green", "block_blue", "block_red"][rng.randi() % 4]
	flags = [Vector2(120, FLOOR)]
	if rules.goal == "sprint":
		length = 4700.0
	hp_max = hp
	if rules.form == "ball":
		ceil_y = FLOOR - 200.0
	elif rules.form == "ship":
		ceil_y = FLOOR - 250.0
	_generate()
	hud.draw.connect(_paint_hud)
	add_child(hud)
	_respawn()
	_turn_view()

func _block(x: float, y: float, w: float, h: float) -> void:
	walls.append(Rect2(x, y, w, h))

func _generate() -> void:
	walls.append(Rect2(-600, FLOOR, length + 2400, 300))
	if rules.form in ["ball", "ship"]:
		walls.append(Rect2(-600, ceil_y - 400, length + 2400, 400))
	gears = [[-600.0, 1.0]]
	var x := 1150.0
	var n := 0
	var last := -1
	var up := false
	var from := 0.0
	while x < length - 500:
		n += 1
		if rules.pace == "gears" and n % 3 == 1:
			var k: float = [1.3, 0.78][(n / 3) % 2]
			gears.append([x, k])
			x += 260.0 * k
		if rules.extra == "flip" and n % 3 == 2:
			up = not up
			gates.append({"x": x, "g": -1.0 if up else 1.0})
			if up:
				from = x
			else:
				walls.append(Rect2(from - 60, ceil_y - 400, x - from + 60, 400))
			x += 330.0 * pace(x)
		var total: int = PATTERNS[rules.form]
		var k := rng.randi_range(0, mini(3 + n / 2, total - 1))
		if k == last:
			k = (k + 1) % 4
		last = k
		var z := pace(x)
		var marks := [walls.size(), spikes.size(), saws.size(), rings.size(), pads.size(), orbs.size()]
		if rules.extra == "saws" and n % 2 == 0:
			x = _saw(x)
		elif rules.extra == "rings" and n % 2 == 0:
			x = _ring(x, z)
		else:
			x = _pattern(k, x, z)
		if rules.goal == "stars" and orbs.size() == marks[5]:
			_orb(x + 130 * z, (ceil_y + FLOOR) / 2 if rules.form in ["ball", "ship"] else FLOOR - 90)
		if up:
			_mirror(marks)
		x += rng.randf_range(210, 270) * maxf(1.0, z)
		if n % 4 == 0 and rules.goal != "sprint":
			flags.append(Vector2(x - 60, ceil_y if up else FLOOR))
			x += 230.0
	if up:
		gates.append({"x": x, "g": 1.0})
		walls.append(Rect2(from - 60, ceil_y - 400, x - from + 60, 400))
		x += 300.0
	length = maxf(length, x + 200.0)
	walls[0].size.x = length + 2400
	need = ceili(orbs.size() * 0.6) if rules.goal == "stars" else 0

## Allure de la zone : les motifs s'étirent d'autant.
func pace(x: float) -> float:
	var k := 1.0
	for q in gears:
		if x >= q[0]:
			k = q[1]
	return k

## Retourne vers le plafond ce que le dernier motif vient de poser.
func _mirror(marks: Array) -> void:
	var sum := FLOOR + ceil_y
	for i in range(marks[0], walls.size()):
		walls[i].position.y = sum - walls[i].end.y
	while spikes.size() > marks[1]:
		var q: Vector2 = spikes.pop_back()
		hangs.append(Vector2(q.x, sum - q.y))
	for i in range(marks[2], saws.size()):
		saws[i].y = sum - saws[i].y
		saws[i].far = sum - saws[i].far
	for i in range(marks[3], rings.size()):
		rings[i].y = sum - rings[i].y
	for i in range(marks[4], pads.size()):
		pads[i].y = sum - pads[i].y
	for i in range(marks[5], orbs.size()):
		orbs[i].pos.y = sum - orbs[i].pos.y

## Sa hauteur dépend de la distance du cube : au même endroit, elle est toujours pareille, on peut donc apprendre.
func _saw(x: float) -> float:
	var lanes := [FLOOR - 14.0, FLOOR - 108.0]
	if rules.form == "ball":
		lanes = [FLOOR - 16.0, ceil_y + 16.0]
	elif rules.form == "ship":
		lanes = [FLOOR - 55.0, ceil_y + 55.0]
	var low := rng.randi() % 2
	saws.append({"x": x, "y": lanes[low], "far": lanes[1 - low], "r": 34.0 if rules.form == "ship" else 20.0})
	return x + 20.0

func saw_y(q: Dictionary, x: float) -> float:
	return lerpf(q.y, q.far, 0.5 - 0.5 * cos((q.x - x) * 0.018))

## Trop large pour un saut : il faut rebondir sur l'anneau.
func _ring(x: float, z: float) -> float:
	rings.append(Vector2(x + 125 * z, FLOOR - 92))
	_bed(x, 265 * z)
	return x + 265 * z

func _bed(x: float, w: float, top := false) -> void:
	for i in maxi(1, int(w / 34.0) + 1):
		(hangs if top else spikes).append(Vector2(x + i * 34, ceil_y if top else FLOOR))

## Chaque motif rend l'abscisse de sa fin. Tous se passent avec le mouvement du jour ; z : allure de la zone.
func _pattern(k: int, x: float, z: float) -> float:
	if rules.form == "ball":
		return _ball_pattern(k, x, z)
	if rules.form == "ship":
		return _ship_pattern(k, x, z)
	match k:
		0:
			spikes.append(Vector2(x, FLOOR))
			return x
		1:
			_bed(x, 34)
			return x + 34
		2:
			_block(x, FLOOR - S, S * 3, S)
			spikes.append(Vector2(x + S * 3 + 24, FLOOR))
			_orb(x + S * 1.5, FLOOR - S - 34)
			return x + S * 3 + 24
		3:
			spikes.append(Vector2(x, FLOOR))
			spikes.append(Vector2(x + 270 * z, FLOOR))
			_orb(x, FLOOR - 118)
			return x + 270 * z
		4:  # escalier au-dessus des pointes
			for i in 3:
				_block(x + i * 180 * z, FLOOR - S * (i + 1), 70, 20)
			_bed(x + 90, 400 * z)
			_orb(x + 395 * z, FLOOR - S * 3 - 34)
			return x + 530 * z
		5:  # tremplin par-dessus un mur
			pads.append(Vector2(x, FLOOR))
			_block(x + 130 * z, FLOOR - S * 3, S, S * 3)
			_bed(x + 130 * z + 60, 68)
			_orb(x + 150 * z, FLOOR - S * 3 - 60)
			return x + 260 * z
		6:  # pilier après pilier
			for i in 3:
				_block(x + i * 185 * z, FLOOR - S, S * 1.5, S)
			for i in 2:
				_bed(x + i * 185 * z + 78, 185 * z - 96)
			return x + 440 * z
		7:
			_bed(x, 64)
			return x + 64
		8:
			if rules.form == "double":  # mur trop haut pour un seul saut
				_block(x, FLOOR - S * 3.5, S, S * 3.5)
				_orb(x + 20, FLOOR - S * 3.5 - 40)
				return x + S
			# robot : plafond bas, petit saut obligatoire
			_block(x - 70 * z, FLOOR - 260, 230 * z, 160)
			spikes.append(Vector2(x, FLOOR))
			spikes.append(Vector2(x + 110 * z, FLOOR))
			return x + 170 * z
		_:
			if rules.form == "double":
				_bed(x, 230 * z)
				_orb(x + 110 * z, FLOOR - 150)
				return x + 230 * z
			_block(x, FLOOR - S * 3, S, S * 3)
			_orb(x + 20, FLOOR - S * 3 - 50)
			return x + S

## La balle roule au sol ou au plafond.
func _ball_pattern(k: int, x: float, z: float) -> float:
	match k:
		0, 1:
			_bed(x, 68, k == 1)
			return x + 68
		2:
			_bed(x, 170, true)
			_bed(x + 170 + 170 * z, 170)
			return x + 340 + 170 * z
		3:
			var top := rng.randf() < 0.5
			_block(x, ceil_y if top else FLOOR - 80, S * 2, 80)
			_orb(x + S, FLOOR - 30 if top else ceil_y + 30)
			return x + S * 2
		4:
			for i in 3:
				_bed(x + i * 260 * z, 34, i % 2 == 1)
			return x + 520 * z + 34
	_block(x, FLOOR - 80, S, 80)
	_block(x + 230 * z, ceil_y, S, 80)
	_bed(x + 60, 150 * z, true)
	return x + 230 * z + S

func _ship_pattern(k: int, x: float, z: float) -> float:
	match k:
		0, 1, 2:  # un, deux ou trois passages
			for i in k + 1:
				var y := rng.randf_range(ceil_y + 75, FLOOR - 75)
				_block(x + i * 290 * z, ceil_y, S, y - 62 - ceil_y)
				_block(x + i * 290 * z, y + 62, S, FLOOR - y - 62)
				if i == 0:
					_orb(x + S / 2, y)
			return x + k * 290 * z + S
		3:  # couloir étroit entre deux rangs de pointes
			_bed(x, 300 * z)
			_bed(x, 300 * z, true)
			_orb(x + 150 * z, (ceil_y + FLOOR) / 2)
			return x + 300 * z
	_block(x, FLOOR - 130, S * 2, 130)
	_bed(x + 300 * z, 100, true)
	_block(x + 290 * z, ceil_y, S * 3, 110)
	return x + 290 * z + S * 3

func _orb(x: float, y: float) -> void:
	orbs.append({"pos": Vector2(x, y), "on": true})

func _respawn() -> void:
	var g := -1.0 if flags[save_at].y < FLOOR - 100 else 1.0
	cube = {"pos": flags[save_at] + Vector2(0, 0.0 if g > 0.0 else tall), "vy": 0.0, "ground": true, "dead": false, "g": g, "air": 1, "fuel": 0.0, "was": true}
	dead_t = 0.0
	trail.clear()
	feet = cube.pos
	fx.ring(feet + Vector2(0, -17), Color.WHITE, 40.0)

## Une image de physique, sans effet de bord : le jeu et le robot de test s'en servent.
func step_cube(s: Dictionary, held: bool, delta: float) -> void:
	var tap: bool = held and not s.was
	s.was = held
	var pull := GRAV
	match rules.form:
		"ship":
			pull = 0.0
			s.vy = clampf(s.vy + (-1500.0 if held else 1500.0) * delta, -320.0, 320.0)
		"ball":
			if tap and s.ground:
				s.g = -s.g
				s.vy = 200.0 * s.g
		"robot":
			if held and s.ground:
				s.fuel = FUEL
			elif not held:
				s.fuel = 0.0
			if s.fuel > 0.0:
				s.fuel -= delta
				s.vy = -ROBOT * s.g
				pull = 0.0
		_:
			if held and s.ground:
				s.vy = -JUMP * s.g
			elif tap and s.air > 0 and rules.form == "double":
				s.air = 0
				s.vy = -JUMP * 0.95 * s.g
	if tap:
		for q in rings:
			if absf(q.x - s.pos.x) < 46.0 and absf(q.y - s.pos.y + 17.0) < 50.0:
				s.vy = -JUMP * s.g
				s.fuel = 0.0
				pull = 0.0
	for q in gates:
		if s.pos.x < q.x and s.pos.x + SPEED * pace(s.pos.x) * delta >= q.x:
			s.g = q.g
	s.vy = clampf(s.vy + pull * s.g * delta, -1100.0, 1100.0)
	var r := slide(s.pos, Vector2(SPEED * pace(s.pos.x), s.vy), hw, tall, delta)
	if r.wall != 0:
		s.dead = true
	s.pos = r.pos
	s.vy = r.vel.y
	s.ground = r.ground if s.g > 0.0 else r.roof != null
	if s.ground:
		s.air = 1
	for p in pads:
		if absf(p.x - s.pos.x) < 26 and absf(s.pos.y - 17.0 - p.y) < 31.0:
			s.vy = -PAD * s.g
			s.ground = false
	var me := box(s.pos, hw - 2, tall - 2)
	for q in spikes:
		if absf(q.x - s.pos.x) < 40 and me.intersects(Rect2(q.x - 7, q.y - 25, 14, 25)):
			s.dead = true
	for q in hangs:
		if absf(q.x - s.pos.x) < 40 and me.intersects(Rect2(q.x - 7, q.y, 14, 25)):
			s.dead = true
	for q in saws:
		if absf(q.x - s.pos.x) < 60 and Vector2(q.x, saw_y(q, s.pos.x)).distance_to(s.pos - Vector2(0, 17)) < q.r + 13.0:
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
	if was and not cube.ground and cube.vy * cube.g < -300.0:
		Sfx.play("jump", 1.2)
	feet = cube.pos
	if cube.ground:
		rot = lerpf(rot, snappedf(rot, PI / 2), 1.0 - exp(-24.0 * delta))
		if not was:
			fx.puff(feet, Color(1, 1, 1, 0.4), 4)
	else:
		rot += 6.4 * delta * (cube.g if rules.form != "ship" else 0.0)
	if rules.form == "ship":
		rot = lerp_angle(rot, cube.vy / 620.0, 1.0 - exp(-14.0 * delta))
	elif cube.ground and rules.form == "ball":
		rot += 11.0 * delta * cube.g
	trail.append(feet + Vector2(0, -17))
	if trail.size() > 16:
		trail.pop_front()
	for o in orbs:
		if o.on and o.pos.distance_to(feet + Vector2(0, -17)) < 34:
			o.on = false
			GameManager.add_score(20)
			_note(o.pos, "+20")
			Sfx.play("gem")
			fx.burst(o.pos, Color("ffe36b"), 12, 180.0)
	if need > 0 and feet.x > length and got() < need:
		_unpaid()
		return
	if save_at < flags.size() - 1 and feet.x > flags[save_at + 1].x:
		save_at += 1
		Sfx.play("ok")
		fx.burst(flags[save_at] + Vector2(0, -50 if cube.g > 0.0 else 50), Color("7dff9a"), 16)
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

func got() -> int:
	return orbs.filter(func(o: Dictionary) -> bool: return not o.on).size()

## Pas assez d'étoiles : retour au dernier drapeau avant la première étoile manquée, pour une vie.
func _unpaid() -> void:
	hp -= 1
	Sfx.play("error")
	_note(feet + Vector2(0, -90), loc("Il manque des étoiles !", "Not enough stars!"))
	if hp <= 0:
		end(false)
		return
	tries += 1
	for o in orbs:
		if o.on:
			save_at = 0
			for i in flags.size():
				if flags[i].x < o.pos.x:
					save_at = i
			break
	dead_t = 0.9

func _note(at: Vector2, words: String) -> void:
	notes.popup(transform * (at - cam), words, Color("ffe66b"), 16)

## Miroir ou tête en bas : tout le jeu se retourne, sauf les textes.
func _turn_view() -> void:
	scale = Vector2(-1.0 if rules.view == "mirror" else 1.0, signf(over) * maxf(absf(over), 0.03))
	position = Vector2(PW if scale.x < 0.0 else 0.0, PH / 2 * (1.0 - scale.y))
	hud.transform = transform.affine_inverse()
	hud.queue_redraw()

func after(delta: float) -> void:
	notes.update(delta)
	if rules.view == "turn":
		over = move_toward(over, 1.0 if save_at % 2 == 0 and feet.x < length * (0.5 if rules.goal == "sprint" else 2.0) else -1.0, 4.0 * delta)
	_turn_view()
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
			var high := w.size.y >= 399.0
			w = w.intersection(Rect2(floorf(cam.x / 60) * 60 - 60, -800, PW + 180, 2000)) if high else w
			tiled("tiles/block_empty", w, Vector2(60, 60) if high else Vector2(S, minf(S, w.size.y)), Color.from_hsv(hue, 0.6, 0.55) if high else tone)
			var v := view(w)
			draw_rect(v, Color(1, 1, 1, 0.9), false, 2.0)
	for q in spikes:
		if absf(q.x - cam.x - 480) < 540:
			spr("tiles/spikes", q + Vector2(0, -17), Vector2(38, 38), false, Color(1, 1, 1).lerp(tone, 0.25))
	for q in hangs:
		if absf(q.x - cam.x - 480) < 540:
			spr("tiles/spikes", q + Vector2(0, 17), Vector2(38, 38), false, Color(1, 1, 1).lerp(tone, 0.25), PI)
	for p in pads:
		var k := -1.0 if p.y < FLOOR - 100 else 1.0
		spr("tiles/spring" + ("_out" if absf(p.x - feet.x) < 50 and not cube.ground else ""), p + Vector2(0, -16 * k), Vector2(44, 40), false, Color.WHITE, 0.0 if k > 0.0 else PI)
	for i in flags.size():
		if i > 0:
			var k := -1.0 if flags[i].y < FLOOR - 100 else 1.0
			spr("tiles/flag_off", flags[i] + Vector2(0, -20 * k), Vector2(42, 42))
			spr("tiles/flag_%s_" % ("green" if i <= save_at else "red") + ["a", "b"][frame(2, 5)], flags[i] + Vector2(0, -58 * k), Vector2(46, 46))
	for o in orbs:
		if o.on:
			spr("tiles/star", o.pos, Vector2(36, 36) * (1.0 + 0.15 * pulse), false, Color.WHITE, clock_fx * 2)
	_paint_extras(tone)
	_paint_portal()
	for i in trail.size():
		var k := float(i) / trail.size()
		draw_rect(Rect2(trail[i] - cam - Vector2(6, 6) * k, Vector2(12, 12) * k), Color(tone.lightened(0.4), 0.4 * k))
	if dead_t <= 0.0 and hp > 0:
		_paint_cube(feet + Vector2(0, -17))
	if rules.view == "dark":
		_paint_dark()
	fx.draw(self, -cam)

func _paint_cube(c: Vector2) -> void:
	if rules.form == "ball":
		draw_set_transform(c - cam, rot)
		draw_circle(Vector2.ZERO, 21, Color("1c1630"))
		draw_circle(Vector2.ZERO, 18, Color("ffd23b"))
		draw_arc(Vector2.ZERO, 13, 0.4, PI - 0.4, 12, Color("ff8a2a"), 5.0)
		draw_arc(Vector2.ZERO, 13, PI + 0.4, TAU - 0.4, 12, Color("ff8a2a"), 5.0)
	elif rules.form == "ship":
		draw_set_transform(c - cam, rot)
		if cube.vy < 0.0 or frame(2, 12) == 0:
			draw_colored_polygon(PackedVector2Array([Vector2(-26, 2), Vector2(-26, 14), Vector2(-46 - 8 * sin(clock_fx * 50), 8)]), Color("ffb03a"))
		draw_colored_polygon(PackedVector2Array([Vector2(-28, 0), Vector2(34, 4), Vector2(18, 18), Vector2(-24, 18)]), Color("1c1630"))
		draw_colored_polygon(PackedVector2Array([Vector2(-25, 3), Vector2(28, 6), Vector2(16, 15), Vector2(-22, 15)]), Color("ff6a8a"))
		spr("tiles/" + skin, c + Vector2(-2, -6), Vector2(26, 26), false, Color.WHITE, rot)
		draw_set_transform(c - cam + Vector2(-2, -6), rot, Vector2(0.65, 0.65))
	else:
		spr("tiles/" + skin, c, Vector2(40, 40), false, Color.WHITE, rot)
		draw_set_transform(c - cam, rot)
		if rules.form == "robot":
			for s in [-1, 1]:
				draw_rect(Rect2(s * 12 - 5, 15, 10, 6 if cube.ground else 12), Color("1c1630"))
		if rules.form == "double" and cube.air > 0:
			for s in [-1, 1]:
				draw_colored_polygon(PackedVector2Array([Vector2(s * 17, -6), Vector2(s * 36, -18 + 5 * sin(clock_fx * 16)), Vector2(s * 19, 8)]), Color(1, 1, 1, 0.9))
	for s in [-1, 1]:
		draw_rect(Rect2(s * 7 - 4, -9, 8, 9), Color("1c1630"))
		draw_rect(Rect2(s * 7 - 1, -8, 3, 4), Color.WHITE)
	draw_rect(Rect2(-9, 5, 18, 5), Color("1c1630"))
	draw_set_transform(Vector2.ZERO)

func _paint_extras(tone: Color) -> void:
	for q in gears:
		var x: float = q[0] - cam.x
		if x > -60 and x < PW + 60 and q[0] > 0.0:
			for i in 3:
				var at := Vector2(x + i * 26, FLOOR - 90 - cam.y)
				var k := 1.0 if q[1] > 1.0 else -1.0
				draw_polyline(PackedVector2Array([at + Vector2(-10 * k, -46), at + Vector2(12 * k, 0), at + Vector2(-10 * k, 46)]), Color("ff7a3a") if k > 0.0 else Color("6ad0ff"), 9.0)
	for q in gates:
		var c := Vector2(q.x, (FLOOR + ceil_y) / 2) - cam
		if c.x > -80 and c.x < PW + 80:
			var col := Color("ffe14a") if q.g < 0.0 else Color("5ab8ff")
			draw_set_transform(c, 0.0, Vector2(0.28, 1.0))
			draw_arc(Vector2.ZERO, 150, 0, TAU, 40, Color(col, 0.35), 34.0)
			draw_arc(Vector2.ZERO, 150, 0, TAU, 40, col, 12.0)
			draw_set_transform(Vector2.ZERO)
			for i in 3:
				var y: float = c.y + q.g * (fposmod(clock_fx * 90.0 + i * 50.0, 150.0) - 75.0)
				draw_polyline(PackedVector2Array([Vector2(c.x - 13, y - 9 * q.g), Vector2(c.x, y + 7 * q.g), Vector2(c.x + 13, y - 9 * q.g)]), Color.WHITE, 5.0)
	for q in rings:
		var c: Vector2 = q - cam
		draw_circle(c, 15, Color(1, 0.9, 0.3, 0.55))
		draw_arc(c, 24 + 3 * sin(clock_fx * 8), 0, TAU, 28, Color("fff3a0"), 5.0)
		if q.distance_to(feet - Vector2(0, 17)) < 50.0:
			draw_arc(c, 36, 0, TAU, 28, Color.WHITE, 4.0)
	for q in saws:
		if absf(q.x - cam.x - 480) > 560:
			continue
		var c := Vector2(q.x, saw_y(q, feet.x)) - cam
		draw_line(Vector2(c.x, q.y - cam.y), Vector2(c.x, q.far - cam.y), Color(0, 0, 0, 0.4), 6.0)
		var pts := PackedVector2Array()
		for i in 20:
			pts.append(c + Vector2.from_angle(i * TAU / 20 + clock_fx * 9.0) * (q.r + (4.0 if i % 2 else -4.0)))
		draw_colored_polygon(pts, Color("e6ebf2"))
		draw_arc(c, q.r * 0.62, 0, TAU, 20, Color("8c95a6"), 4.0)
		draw_circle(c, q.r * 0.3, Color("c0392b"))

## Tout s'éteint, sauf un halo ; un éclair revient en rythme.
func _paint_dark() -> void:
	var c := feet + Vector2(70, -17) - cam
	var flash := clampf(1.6 - fmod(beat, 2.4) * 2.2, 0.0, 1.0)
	var dark := Color(0.02, 0.01, 0.08, 0.96 * (1.0 - flash))
	draw_arc(c, 1000, 0, TAU, 64, dark, 1560.0)
	for i in 5:
		draw_arc(c, 214 - i * 12, 0, TAU, 48, Color(dark, dark.a * (0.8 - i * 0.16)), 12.0)

func _paint_hud() -> void:
	for i in hp_max:
		hud.draw_texture_rect(Sprites.tex(ART + ("tiles/hud_heart.png" if i < hp else "tiles/hud_heart_empty.png")), Rect2(8 + i * 34, 4, 40, 40), false)
	UiTheme.bar(hud, Rect2(330, 18, 300, 10), feet.x / length, Color("ffcc33"))
	hud.draw_texture_rect(Sprites.tex(ART + "tiles/flag_green_a.png"), Rect2(631, 1, 34, 34), false)
	UiTheme.text(hud, Vector2(944, 22), loc("Essai %d", "Try %d") % tries, 14, Color.WHITE, 1)
	if need > 0:
		hud.draw_texture_rect(Sprites.tex(ART + "tiles/star.png"), Rect2(412, 32, 34, 34), false)
		UiTheme.text(hud, Vector2(452, 56), "%d/%d" % [got(), need], 18, Color("7dff9a") if got() >= need else Color("ffe66b"))
	notes.draw(hud)

func _paint_portal() -> void:
	var c := Vector2(length + 20, FLOOR - 80) - cam
	if c.x > PW + 100:
		return
	for i in 5:
		draw_set_transform(c, 0.0, Vector2(0.45, 1.0))
		draw_arc(Vector2.ZERO, 90 - i * 14 + 4 * sin(clock_fx * 6 + i), clock_fx * 3 + i, clock_fx * 3 + i + 4.6, 32, Color.from_hsv(fposmod(0.3 + i * 0.06, 1.0), 0.6, 1.0), 9.0)
	draw_set_transform(Vector2.ZERO)
