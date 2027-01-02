extends "res://styles/side_base.gd"
## Strider : ninja rapide, sabre à grand arc, glissade sous les barrières, escalade, boss final.

const INFO := {
	"title": "Ninja Pressé",
	"title_en": "Ninja in a Hurry",
	"fr": "←→ : courir et grimper aux murs   Haut ou X : sauter   Espace : sabre   Maj : glisser",
	"en": "←→: run and climb walls   Up or X: jump   Space: sword   Shift: slide",
	"goal_fr": "Traverse la ville, tranche les gardes et va au bout de la mission.",
	"goal_en": "Cross the city, slash the guards and finish the mission.",
}
const RULES := {
	"way": [["street", "", ""], ["lasers", "rideaux laser : attends le vert", "laser curtains: wait for green"], ["crumble", "les tuiles s'effondrent sous toi", "tiles collapse under you"], ["wind", "rafales de vent", "gusts of wind"]],
	"guards": [["gun", "", ""], ["shields", "boucliers : glisse dessous", "shields: slide into them"], ["rats", "rats-robots bondissants", "leaping robot rats"]],
	"blade": [["sword", "", ""], ["wave", "ton sabre lance une onde", "your sword shoots a wave"], ["mirror", "ton sabre renvoie les tirs", "your sword sends shots back"],
		["double", "double saut", "double jump"], ["dash", "MAJ en l'air : ruée", "SHIFT in the air: dash"]],
	"final": [["leaper", "", ""], ["gunner", "chef tireur : apprends ses salves", "gunner boss: learn his volleys"], ["chase", "fuis le mur de feu !", "outrun the wall of fire!"]],
}

const RUN := 320.0
const JUMP := 640.0
const CLIMB := 200.0
const DASH := 620.0
const BEAM := Vector3(1.5, 0.5, 1.3)   # rideau laser : allumé, prévient, éteint
const CRUMBLE := 0.45
const SHOT_Y := {"low": -14.0, "high": -46.0}

var gates: Array = []    # barrières : il faut glisser dessous
var guards: Array = []
var shots: Array = []
var orbs: Array = []
var boss := {}
var world_len := 6000.0
var slash_t := 0.0
var slash_cd := 0.0
var slide_t := 0.0
var slide_cd := 0.0
var rules: Dictionary = {}
var beams: Array = []    # {x, y, t0}
var tiles: Array = []    # {r, t} : tuiles fragiles, t < 0 tant qu'on n'a pas marché dessus
var waves: Array = []    # ondes de sabre : {pos, dir, t}
var air_jump := false
var air_dash := false
var dash_t := 0.0
var gust := 0.0          # vent actuel, de -1 à 1
var fire := -500.0       # bord du mur de feu

func setup(data: LevelData) -> void:
	init_side(data, 1616)
	time_left = data.params.get("st_time", 90.0) + 30.0
	hp = 5
	hp_max = 5
	rules = data.params.rules
	_generate(data.params.get("st_guards", 5) + 3)
	feet = Vector2(90, 440)
	pose_man()

func _guard(x: float, y: float) -> void:
	guards.append({"pos": Vector2(x, y), "cd": rng.randf_range(0.4, 1.2), "aim": 0.0, "dead": false, "face": -1, "t": 0.0, "open": 0.0, "vel": Vector2.ZERO, "home": x})

## Deuxième repas de la ville : ce que la variation ajoute sur un bout de sol fini en `end`.
func _trap(end: float, y: float, w: float) -> void:
	if rules.way == "lasers" and w > 200.0:
		beams.append({"x": end - w * 0.45, "y": y, "t0": rng.randf() * 3.0})

## Vide trop large pour un saut, pavé de tuiles fragiles.
func _tiles(x: float, y: float) -> float:
	var n := rng.randi_range(3, 4)
	for i in n:
		var r := Rect2(x + 46 + i * 128.0, y + rng.randf_range(-26, 26), 82, 16)
		plats.append(r)
		tiles.append({"r": r, "t": -1.0})
	return x + 46 + n * 128.0

func _generate(n_guards: int) -> void:
	var y := 440.0
	var x := add_ground(-200, y, 750)
	var last := -1
	var made := 0
	for i in (16 if rules.final == "chase" else 12):
		var k := rng.randi_range(0, 3)
		if k == last:
			k = (k + 1) % 4
		last = k
		match k:
			0: # vide à franchir
				if rules.way == "crumble":
					x = _tiles(x, y)
				else:
					x += rng.randf_range(100, 170)
				y = clampf(y + rng.randf_range(-70, 60), 350, 470)
				x = add_ground(x, y, rng.randf_range(260, 380))
				_trap(x, y, 280)
			1: # barrière
				x = add_ground(x, y, 420)
				gates.append(Rect2(x - 230, -300, 44, y - 34.0 + 300.0))
			2: # tour à escalader
				x = add_ground(x, y, 160)
				var h := rng.randf_range(170, 230)
				x = add_ground(x, y - h, 200)
				orbs.append(Vector2(x - 100, y - h - 30))
				x = add_ground(x, y, 220)
			3: # passerelle au-dessus de la rue
				x = add_ground(x, y, 480)
				_trap(x, y, 300)
				plats.append(Rect2(x - 400, y - 105, 280, 14))
				if made < n_guards:
					_guard(x - 180, y - 105)
					made += 1
		if made < n_guards:
			_guard(x - 90, y)
			made += 1
	x = add_ground(x, y, 900)
	world_len = x
	boss = {"pos": Vector2(x - 220, y), "vel": Vector2.ZERO, "hp": 8, "t": 1.2, "state": "wait", "face": -1, "flash": 0.0, "on": false, "plan": _phrase(), "step": 0, "left": 0}

## La suite de coups du chef : tirée une fois, puis répétée à l'identique. À apprendre.
func _phrase() -> Array:
	var out: Array = ["low", "high", "low", "high", "rush"] if rules.final == "gunner" else ["leap", "leap", "rush", "double"]
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var k: String = out[i]
		out[i] = out[j]
		out[j] = k
	return out

func beam_state(b: Dictionary, later := 0.0) -> String:
	var u := fposmod(clock_fx + b.t0 + later, BEAM.x + BEAM.y + BEAM.z)
	return "on" if u < BEAM.x else ("off" if u < BEAM.x + BEAM.z else "warn")

func beam_box(b: Dictionary) -> Rect2:
	return Rect2(b.x - 7, b.y - 260, 14, 260)

func solids(_area: Rect2) -> Array:
	return walls + gates

func slash_box() -> Rect2:
	return Rect2(feet.x - 10 if face > 0 else feet.x - 90, feet.y - 80, 100, 88)

func tick(delta: float) -> void:
	slash_cd = maxf(0.0, slash_cd - delta)
	slash_t = maxf(0.0, slash_t - delta)
	slide_cd = maxf(0.0, slide_cd - delta)
	slide_t = maxf(0.0, slide_t - delta)
	if slide_t <= 0.0 and tall < 50.0:
		for g: Rect2 in gates:
			if g.intersects(box(feet, hw, 52.0)):
				slide_t = 0.05
	dash_t = maxf(0.0, dash_t - delta)
	if on_ground:
		air_jump = true
		air_dash = true
	if Input.is_action_just_pressed("btn_c") and not on_ground and air_dash and rules.blade == "dash":
		air_dash = false
		dash_t = 0.26
		Sfx.play("swish", 1.4)
		fx.ring(feet + Vector2(0, -28), Color("8affff"), 40.0)
	if Input.is_action_just_pressed("btn_c") and on_ground and slide_cd <= 0.0:
		Sfx.play("swish")
		slide_t = 0.4
		slide_cd = 0.6
	tall = 26.0 if slide_t > 0.0 else 52.0
	if slide_t > 0.0:
		vel.x = face * 460.0
	else:
		var d := run(RUN, delta)
		if d != 0.0 and not on_ground and climbable(feet, int(signf(d))):
			vel.y = minf(vel.y, -CLIMB)
	if not on_ground and _coyote <= 0.0 and air_jump and rules.blade == "double" and Input.is_action_just_pressed("jump"):
		air_jump = false
		vel.y = -JUMP * 0.9
		Sfx.play("jump", 1.3)
		fx.ring(feet, Color("8affff"), 34.0)
	jump("jump", JUMP, delta)
	if dash_t > 0.0:
		vel = Vector2(face * DASH, -gravity * delta)
	if rules.way == "wind":
		_blow(delta)
	move(delta)
	feet.x = clampf(feet.x, 10.0, world_len - 10.0)
	if Input.is_action_just_pressed("ui_accept") and slash_cd <= 0.0:
		Sfx.play("slice")
		slash_cd = 0.3
		slash_t = 0.14
		if rules.blade == "wave":
			slash_cd = 0.45
			waves.append({"pos": feet + Vector2(face * 40, -34), "dir": face, "t": 0.0, "dead": false})
		strike(man, "punch", 0.22)
	pose_man()
	_update_guards(delta)
	_update_shots(delta)
	_update_waves(delta)
	_update_way(delta)
	if rules.final == "chase":
		_update_fire(delta)
	else:
		_update_boss(delta)
	for o in orbs.duplicate():
		if box().grow(12).has_point(o):
			orbs.erase(o)
			fx.ring(o, Color("ff8899"), 50.0)
			hp = mini(hp_max, hp + 1)
			GameManager.add_score(20)
	follow_x(world_len, delta, 120.0)
	if feet.y > PH + 60:
		die()

func wind_at(time: float) -> float:
	var u := fposmod(time, 6.0)
	return 0.0 if u < 1.4 or u > 3.0 and u < 4.4 else (1.0 if u < 3.0 else -1.0)

func _blow(delta: float) -> void:
	gust = wind_at(clock_fx)
	var push := gust * (95.0 if on_ground else 130.0) * delta
	if slide_t <= 0.0 and not (on_ground and dir_x() == 0.0 and tall < 50.0):
		feet = slide(feet, Vector2(push / delta, 0.0), hw, tall, delta, false).pos

func _update_way(delta: float) -> void:
	for b in beams:
		if beam_state(b) == "on" and box().intersects(beam_box(b)):
			hurt(b.x)
	for q in tiles:
		if q.t >= 0.0:
			q.t += delta
			if q.t > CRUMBLE and plats.has(q.r):
				plats.erase(q.r)
				Sfx.play("drop", 1.2)
				fx.puff(q.r.get_center(), Color(0.8, 0.75, 1.0, 0.6), 8)
			elif q.t > 3.5:
				q.t = -1.0
				plats.append(q.r)
		elif on_ground and absf(feet.y - q.r.position.y) < 3.0 and feet.x > q.r.position.x - hw and feet.x < q.r.end.x + hw:
			q.t = 0.0
			Sfx.play("tick", 0.7)

func _update_waves(delta: float) -> void:
	for w in waves:
		w.t += delta
		w.pos.x += w.dir * 640.0 * delta
		var r := Rect2(w.pos - Vector2(16, 34), Vector2(32, 68))
		for e in guards:
			if not e.dead and r.intersects(box(e.pos, 12, 54)):
				w.dead = true
				_slash_guard(e, w.dir)
		for s in shots:
			if r.has_point(s.pos):
				s.dead = true
		if boss.on and boss.hp > 0 and r.intersects(box(boss.pos, 30, 100)):
			w.dead = true
			_hit_boss(0.5)
		if w.t > 0.5 or walls.any(func(q: Rect2) -> bool: return q.has_point(w.pos)):
			w.dead = true
	waves = waves.filter(func(w: Dictionary) -> bool: return not w.dead)

## Le mur de feu accélère quand on le distance ; on gagne en atteignant la porte du bout.
func _update_fire(delta: float) -> void:
	fire += clampf(150.0 + (feet.x - fire - 420.0) * 0.3, 150.0, 300.0) * delta
	if int(clock_fx * 20.0) != int((clock_fx - delta) * 20.0):
		fx.burst(Vector2(fire + rng.randf_range(-20, 20), cam.y + rng.randf_range(60, 520)), Color("ffb03a"), 2, 160.0, 5.0)
	if feet.x < fire:
		hurt(fire - 100.0)
		vel.x = 420.0
		if feet.x < fire - 90.0:
			die()
	elif feet.x > world_len - 260.0:
		end(true, 200 + int(time_left) * 2)

func climbable(p: Vector2, d: int) -> bool:
	for w: Rect2 in walls:
		if w.has_point(p + Vector2(d * (hw + 3.0), -8)):
			return true
	return false

func _update_guards(delta: float) -> void:
	for e in guards:
		e.t += delta
		if e.dead:
			continue
		e.open -= delta
		var dx: float = feet.x - e.pos.x
		if absf(dx) < 560 and absf(feet.y - e.pos.y) < 130:
			match rules.guards:
				"gun": _gunman(e, dx, delta)
				"shields": _shieldman(e, dx, delta)
				"rats": _rat(e, dx, delta)
		elif rules.guards == "rats" and not e.get("ground", true):
			_rat(e, 0.0, delta)
		if slash_t > 0.0 and slash_box().intersects(box(e.pos, 12, 54)):
			_slash_guard(e, face)
		elif dash_t > 0.0 or slide_t > 0.05:
			if box().grow(8).intersects(box(e.pos, 9, 50)) and rules.guards == "shields" and e.open <= 0.0:
				e.open = 1.8
				Sfx.play("bump")
				fx.popup(e.pos + Vector2(0, -70), loc("RENVERSÉ !", "TRIPPED!"), Color("ffe36b"))
		elif e.open <= 0.0 and box().intersects(box(e.pos, 9, 50 if rules.guards != "rats" else 24)):
			hurt(e.pos.x)

## Un bouclier debout pare les coups de face.
func _slash_guard(e: Dictionary, from: int) -> void:
	if rules.guards == "shields" and e.open <= 0.0 and from != e.face:
		if slash_t > 0.0 and e.get("clang", -1.0) < clock_fx:
			e.clang = clock_fx + 0.3
			Sfx.play("metal")
			fx.burst(e.pos + Vector2(e.face * 20, -34), Color("aaddff"), 8)
			vel.x = -from * 260.0
		return
	e.dead = true
	e.t = 0.0
	Sfx.play("hit")
	fx.burst(e.pos + Vector2(0, -30), Color("ffb060"), 16)
	fx.popup(e.pos + Vector2(-16, -60), "+40")
	fx.shake(3.0)
	GameManager.add_score(40)

func _gunman(e: Dictionary, dx: float, delta: float) -> void:
	e.face = 1 if dx > 0 else -1
	if e.aim > 0.0:
		e.aim -= delta
		if e.aim <= 0.0:
			e.cd = rng.randf_range(1.3, 2.0)
			_fire(e.pos + Vector2(e.face * 26, -36), e.face)
	else:
		e.cd -= delta
		if e.cd <= 0.0:
			e.aim = 0.5

func _fire(p: Vector2, dir: int) -> void:
	Sfx.play("zap")
	shots.append({"pos": p, "vel": Vector2(dir * 300.0, 0), "dead": false, "mine": false})

## Il avance derrière son bouclier, et ne se retourne que lentement.
func _shieldman(e: Dictionary, dx: float, delta: float) -> void:
	if e.open > 0.0:
		return
	if signf(dx) != e.face:
		e.aim += delta
		if e.aim > 0.6:
			e.face = int(signf(dx))
			e.aim = 0.0
		return
	e.aim = 0.0
	var x: float = e.pos.x + e.face * 62.0 * delta
	if absf(x - e.home) < 75.0 and absf(dx) > 24.0:
		e.pos.x = x

func _rat(e: Dictionary, dx: float, delta: float) -> void:
	e.cd -= delta
	e.vel.y += gravity * delta
	var ground: bool = e.get("ground", false)
	if ground and dx != 0.0:
		e.face = 1 if dx > 0 else -1
		if e.aim > 0.0:
			e.aim -= delta
			e.vel.x = 0.0
			if e.aim <= 0.0:
				Sfx.play("jump", 1.5)
				e.cd = 1.5
				e.vel = Vector2(e.face * 270.0, -360.0)
		elif absf(dx) < 190.0 and e.cd <= 0.0:
			e.aim = 0.35
		else:
			e.vel.x = e.face * 125.0
			# il s'arrête au bord du vide
			if not _floor_at(e.pos + Vector2(e.face * 20, 6)) or absf(e.pos.x - e.home) > 170.0 and (e.pos.x - e.home) * e.face > 0.0:
				e.vel.x = 0.0
	var r := slide(e.pos, e.vel, 14, 24, delta)
	e.pos = r.pos
	e.vel = r.vel
	e.ground = r.ground
	if e.pos.y > PH + 80:
		e.dead = true

func _floor_at(p: Vector2) -> bool:
	return (walls + plats).any(func(r: Rect2) -> bool: return r.has_point(p))

func _update_shots(delta: float) -> void:
	for s in shots:
		s.pos += s.vel * delta
		if s.mine:
			for e in guards:
				if not e.dead and box(e.pos, 14, 54).has_point(s.pos):
					s.dead = true
					_slash_guard(e, int(signf(s.vel.x)))
			if boss.on and boss.hp > 0 and box(boss.pos, 30, 100).has_point(s.pos):
				s.dead = true
				_hit_boss(1.0)
		elif slash_t > 0.0 and slash_box().has_point(s.pos):
			if rules.blade == "mirror":
				s.mine = true
				s.vel = -s.vel * 1.8
				Sfx.play("metal", 1.3)
				fx.ring(s.pos, Color("aaffff"), 30.0)
				continue
			s.dead = true
			fx.burst(s.pos, Color("aaffff"), 8)
			GameManager.add_score(10)
		elif box().has_point(s.pos) and dash_t <= 0.0:
			s.dead = true
			hurt(s.pos.x)
		elif absf(s.pos.x - feet.x) > 800:
			s.dead = true
		for w: Rect2 in solids(Rect2()):
			if w.has_point(s.pos):
				s.dead = true
	shots = shots.filter(func(s): return not s.dead)

func _update_boss(delta: float) -> void:
	var b := boss
	b.flash = maxf(0.0, b.flash - delta)
	if not b.on:
		b.on = b.pos.x - feet.x < 560
		return
	b.t -= delta
	b.vel.y += gravity * delta
	var s := slide(b.pos, b.vel, 30, 100, delta)
	b.pos = s.pos
	b.vel = s.vel
	match b.state:
		"wait":
			b.vel.x = 0.0
			b.face = 1 if feet.x > b.pos.x else -1
			if b.t <= 0.0:
				b.move = b.plan[b.step]
				b.step = (b.step + 1) % b.plan.size()
				b.left = 3 if b.move in SHOT_Y else (2 if b.move == "double" else 1)
				b.state = "crouch"
				b.t = 0.5
				Sfx.play("tick", 0.7)
		"crouch":
			if b.t <= 0.0:
				b.left -= 1
				match b.move:
					"rush":
						b.state = "rush"
						b.t = 1.0
						b.vel.x = b.face * 430.0
					"low", "high":
						b.state = "volley"
						b.t = 0.42
						_fire(b.pos + Vector2(b.face * 50, SHOT_Y[b.move]), b.face)
					_:
						b.state = "leap"
						b.vel = Vector2(clampf((feet.x - b.pos.x) / 0.8, -420, 420), -600)
		"volley":
			if b.t <= 0.0:
				if b.left > 0:
					b.left -= 1
					b.t = 0.42
					_fire(b.pos + Vector2(b.face * 50, SHOT_Y[b.move]), b.face)
				else:
					b.state = "wait"
					b.t = 0.9
		"rush":
			b.vel.x = b.face * 430.0
			if b.t <= 0.0 or b.pos.x < world_len - 850 or b.pos.x > world_len - 40:
				b.state = "wait"
				b.t = 1.2
				b.vel.x = 0.0
		"leap":
			if s.ground:
				fx.shake(6.0)
				fx.puff(b.pos, Color(1, 1, 1, 0.5), 12)
				b.face = 1 if feet.x > b.pos.x else -1
				b.state = "crouch" if b.left > 0 else "wait"
				b.t = 0.3 if b.left > 0 else 1.0
				b.vel.x = 0.0
	b.pos.x = clampf(b.pos.x, world_len - 860, world_len - 30)
	if slash_t > 0.0 and b.flash <= 0.0 and slash_box().intersects(box(b.pos, 30, 100)):
		_hit_boss(1.0)
	elif box().intersects(box(b.pos, 22, 90)):
		hurt(b.pos.x)

func _hit_boss(n: float) -> void:
	var b := boss
	b.hp -= n
	b.flash = 0.25
	fx.burst(b.pos + Vector2(-face * 20, -60), Color("ffe36b"), 12)
	GameManager.add_score(20)
	if b.hp <= 0:
		fx.boom(b.pos + Vector2(0, -60), 2.0)
		fx.shake(12.0)
		end(true, 200 + int(time_left) * 2)

func paint() -> void:
	scenery("backgroundCastles", 0.15, -150.0, 860.0, Color(0.42, 0.36, 0.78), Color(0.05, 0.02, 0.15, 0.25))
	spr("bg/moonFull", cam + Vector2(790, 120), Vector2(130, 130))
	for i in 9:
		var x := fposmod(i * 260.0 - cam.x * 0.4, 2340.0) - 240.0
		stand("bg/" + ["tower", "castleSmall", "castleWall"][i % 3], cam + Vector2(x, 560), [330.0, 210.0, 170.0][i % 3], false, Color(0.3, 0.26, 0.55))
	for g: Rect2 in gates:
		tiled("tiles/block_spikes", g, Vector2(44, 44))
		spr("tiles/block_strong_danger_active", Vector2(g.get_center().x, g.end.y - 90), Vector2(44, 44))
	for w: Rect2 in walls:
		ground(w, "stone", Color(0.72, 0.68, 0.95))
	for p: Rect2 in plats:
		if not tiles.any(func(q: Dictionary) -> bool: return q.r == p):
			shelf(p, "purple")
	for q in tiles:
		var r: Rect2 = q.r
		if q.t < CRUMBLE:
			if q.t >= 0.0:
				r.position += Vector2(sin(clock_fx * 60.0) * 2.0, 2.0)
			tiled("tiles/bricks_brown", r, Vector2(27, 20), Color(1.0, 0.75, 0.75) if q.t >= 0.0 else Color.WHITE)
		elif q.t < CRUMBLE + 0.6:
			r.position.y += pow((q.t - CRUMBLE) * 30.0, 2.0)
			tiled("tiles/bricks_brown", r, Vector2(27, 20), Color(1, 1, 1, 0.6))
	for b in beams:
		_paint_beam(b)
	for o in orbs:
		spr("tiles/heart", o + Vector2(0, 4 * sin(clock_fx * 4.0)), Vector2(52, 52))
	for e in guards:
		if e.dead and e.t > 0.7:
			continue
		if rules.guards == "rats":
			_paint_rat(e)
			continue
		var down: bool = not e.dead and e.open > 0.0
		var n := "soldier_" + ("hurt" if e.dead or down else ("hold1" if e.aim > 0.0 or rules.guards == "shields" else "stand"))
		stand("perso/" + n, e.pos + (Vector2(0, -90.0 * e.t) if e.dead else Vector2.ZERO), 64, e.face < 0, Color(1, 1, 1, 1.0 - e.t / 0.7) if e.dead else Color.WHITE, e.t * 5.0 if e.dead else 0.0)
		if e.dead:
			continue
		if rules.guards == "shields":
			var c: Vector2 = e.pos - cam + (Vector2(e.face * 24, -32) if not down else Vector2(e.face * 34, -6))
			var half := Vector2(7, 30) if not down else Vector2(28, 6)
			draw_rect(Rect2(c - half - Vector2(3, 3), half * 2 + Vector2(6, 6)), Color("1c2440"))
			draw_rect(Rect2(c - half, half * 2), Color("5aa8ff"))
			draw_rect(Rect2(c - half, half * Vector2(0.8, 2)), Color("a8d8ff"))
			continue
		spr("tiles/raygunBig", e.pos + Vector2(e.face * 30, -28), Vector2(48, 48), e.face < 0)
		if e.aim > 0.0:
			text(e.pos - cam + Vector2(0, -68), "!", 18, Color("ffdd33"), 0)
	for s in shots:
		orb(s.pos, 6, Color("ff7744") if not s.mine else Color("7affff"))
	for w in waves:
		var c: Vector2 = w.pos - cam
		for k in 3:
			draw_arc(c - Vector2(w.dir * (k * 7 + 16), 0), 34, -1.1 if w.dir > 0 else PI - 1.1, 1.1 if w.dir > 0 else PI + 1.1, 14, Color(0.55, 1, 1, 0.9 - k * 0.28), 7.0 - k * 2)
	var bn := "idle"
	if boss.hp <= 0:
		bn = "hurt"
	elif boss.state == "leap":
		bn = "jump"
	elif boss.state == "crouch":
		bn = "duck"
	elif boss.state == "rush":
		bn = "walk%d" % [0, 2, 4, 6][frame(4, 14)]
	elif boss.state == "volley":
		bn = "attack1"
	if rules.final == "chase":
		stand("tiles/door_open", Vector2(world_len - 230, _ground_y(world_len - 230)), 60)
		stand("tiles/door_open_top", Vector2(world_len - 230, _ground_y(world_len - 230) - 60), 60)
	else:
		stand("perso/robot_" + bn, boss.pos, 128, boss.face < 0, Color(2, 2, 2) if boss.flash > 0.15 else Color.WHITE)
		if boss.on and boss.state == "crouch":
			var sign_y: float = {"low": -18.0, "high": -62.0}.get(boss.move, -120.0)
			var at: Vector2 = boss.pos - cam + Vector2(boss.face * 54, sign_y)
			draw_circle(at, 9 + 4 * sin(clock_fx * 30.0), Color(1, 0.3, 0.2, 0.55))
			text(boss.pos - cam + Vector2(0, -140), {"rush": ">>>", "low": loc("EN BAS", "LOW"), "high": loc("EN HAUT", "HIGH"), "double": "!!"}.get(boss.move, "!"), 20, Color("ffdd33"), 0)
	if boss.on and not finished:
		UiTheme.bar(self, Rect2(330, 46, 300, 10), boss.hp / 8.0, Color("ff4466"))
	draw_hero()
	if dash_t > 0.0:
		for k in 4:
			draw_man(man, feet - Vector2(face * (k + 1) * 20, 0), Color(0.5, 1, 1, 0.4 - k * 0.09))
	if slash_t > 0.0:
		var c := feet - cam + Vector2(0, -36)
		var a := slash_t / 0.14
		for i in 5:
			var r := 78.0 - i * 7.0
			draw_arc(c, r, (-1.3 + i * 0.12 if face > 0 else PI - 1.0 + i * 0.12), (1.0 - i * 0.12 if face > 0 else PI + 1.3 - i * 0.12), 22, Color(0.6 + i * 0.1, 1, 1, (0.25 + 0.15 * i) * (0.4 + a)), 7.0)
	if rules.final == "chase":
		_paint_fire()
	if gust != 0.0:
		for i in 26:
			var p := Vector2(fposmod(i * 173.0 + gust * clock_fx * (620 + i % 5 * 90), PW + 160) - 80, 60 + (i * 71) % 440)
			draw_line(p, p - Vector2(gust * (46 + i % 4 * 12), 0), Color(1, 1, 1, 0.3), 2.5)
	fx.draw(self, -cam)
	draw_hearts()
	draw_progress(feet.x / (world_len - 300.0))
	draw_clock()

func _ground_y(x: float) -> float:
	for w: Rect2 in walls:
		if x >= w.position.x and x <= w.end.x:
			return w.position.y
	return 440.0

func _paint_beam(b: Dictionary) -> void:
	var r := view(beam_box(b))
	if r.position.x < -40 or r.position.x > PW + 40:
		return
	var st := beam_state(b)
	var col := Color("ff3b4a") if st == "on" else (Color("ffb03a") if st == "warn" else Color("5dff9a"))
	for y in [r.position.y, r.end.y]:
		draw_rect(Rect2(r.position.x - 9, y - 8, 32, 14), Color("2a2444"))
		draw_circle(Vector2(r.get_center().x, y - 1), 5.0, col)
	if st == "on":
		draw_rect(r.grow_individual(8, 0, 8, 0), Color(col, 0.22 + 0.08 * sin(clock_fx * 24.0)))
		draw_rect(r.grow_individual(-3, 0, -3, 0), Color("ffd8dc"))
	elif st == "warn" and frame(2, 14) == 0:
		draw_rect(r.grow_individual(-5, 0, -5, 0), Color(col, 0.6))

func _paint_rat(e: Dictionary) -> void:
	var fade := Color(0.65, 0.78, 1.0, 1.0 - e.t / 0.7) if e.dead else Color(0.65, 0.78, 1.0)
	stand("foes/mouse_" + ("rest" if e.aim > 0.0 else "walk_" + ["a", "b"][frame(2, 10, e.home)]), e.pos - Vector2(0, 90.0 * e.t if e.dead else 0.0), 40 if e.aim <= 0.0 else 32, e.face > 0, fade, e.t * 6.0 if e.dead else 0.0)
	if not e.dead:
		draw_circle(e.pos - cam + Vector2(e.face * 13, -22), 3.5, Color("ff3b4a"))
		if e.aim > 0.0:
			text(e.pos - cam + Vector2(0, -46), "!", 18, Color("ffdd33"), 0)

func _paint_fire() -> void:
	var x := fire - cam.x
	if x < -60.0:
		if clock_fx < 4.0 or feet.x - fire < 700.0:
			text(Vector2(30, 290), loc("< LE FEU !", "< FIRE!"), 18, Color("ffb03a"))
		return
	for k in 3:
		var pts := PackedVector2Array([Vector2(-10, -10)])
		for i in 15:
			pts.append(Vector2(maxf(-4.0, x - k * 34 + (26.0 if i % 2 else -14.0) + 12.0 * sin(clock_fx * 9.0 + i * 1.7 + k)), i * 40 - 10))
		pts.append(Vector2(-10, PH + 10))
		if pts[1].x > 0.0:
			draw_colored_polygon(pts, [Color(1, 0.35, 0.1, 0.75), Color(1, 0.62, 0.15, 0.8), Color(1, 0.9, 0.45, 0.85)][k])
