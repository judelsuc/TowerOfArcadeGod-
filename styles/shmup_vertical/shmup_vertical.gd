extends StyleBase
## Avions vus de dessus au-dessus du Pacifique. La variation choisit le ciel, les escadrilles, l'arme, la mission et ce que fait le looping.

const INFO := {
	"title": "Pacifique Agité",
	"title_en": "Restless Pacific",
	"fr": "Flèches : voler   Espace (maintenu) : tirer   X : looping (invincible)",
	"en": "Arrows: fly   Space (hold): shoot   X: loop (invincible)",
	"goal_fr": "Remplis la mission. Une escadrille rouge entièrement détruite lâche un bonus POW.",
	"goal_en": "Complete the mission. A fully destroyed red squadron drops a POW power-up.",
}
const RULES := {
	"sky": [["clear", "", ""], ["storm", "orage : vent et foudre", "storm: wind and lightning"], ["flak", "canons sur les îles", "guns on the islands"], ["night", "nuit, un seul phare", "night, one headlight"]],
	"foes": [["mix", "", ""], ["rear", "il en vient de derrière", "they also come from behind"], ["heavy", "gros bombardiers", "heavy bombers"], ["swarm", "essaims qui te suivent", "swarms that chase you"]],
	"gun": [["twin", "", ""], ["fan", "éventail à courte portée", "short-range fan"], ["cross", "tir en croix", "cross-shaped fire"], ["rocket", "roquettes qui explosent", "exploding rockets"]],
	"goal": [["kills", "abats assez d'avions", "shoot down enough planes"], ["warship", "coule le cuirassé", "sink the battleship"], ["aces", "abats cinq as", "shoot down five aces"], ["fuel", "vole loin, prends l'essence", "fly far, grab fuel"]],
	"loop": [["three", "", ""], ["mirror", "le looping renvoie les tirs", "loops send shots back"], ["refill", "looping illimité à recharge", "endless loops that recharge"]],
}
const SWAY := 5.0         # secondes entre deux sautes de vent
const BOLT_W := 34.0
const TANK_FULL := 20.0   # secondes d'essence
const TRIP := 58.0        # durée du vol en mission essence
const ACES := 5
const REFILL := 4.5
## Tourelles du cuirassé, par rapport à son centre.
const TURRETS := [Vector2(-150, 6), Vector2(-62, 10), Vector2(62, 10), Vector2(150, 6)]

const PW := 960.0
const PH := 540.0
const LOOP_TIME := 1.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var ship := Vector2(480, 440)
var hits := 3
var loops := 3
var loop_t := 0.0
var invuln := 0.0
var fire_cd := 0.0
var guns := 2
var kills := 0
var kill_target := 40
var interval := 2.5
var spawn_t := 1.2
var wave := 0
var waves := {}
var bullets: Array = []
var foes: Array = []
var shots: Array = []
var pows: Array = []
var fx := Fx.new()
var booms: Array = []  ## {"p","t","k"}
const ART := "res://assets/sprites/shmupv/"
const K := 3.0  ## taille d'un pixel
var islands: Array = []
var scroll := 0.0
var rules: Dictionary = {}
var t := 0.0
var wind := 0.0
var bolt := {}            ## {"x","t"} ; t > 0 : annonce, t < 0 : elle frappe
var bolt_t := 3.0
var fuel := TANK_FULL
var cans: Array = []
var can_t := 3.0
var aces := 0
var ace_t := 3.0
var ship_boss := {}       ## cuirassé : {"p","hp":[…],"cd","n"}
var routine: Array = []   ## ordre de tir des tourelles, répété
var refill := 0.0
var flash := 0.0          ## une explosion éclaire la nuit

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 111
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	kill_target = int(data.params.get("sv_kills", 25) * 2.0)
	interval = data.params.get("spawn_interval", 1.0) + 1.3
	rules = data.params.rules
	if rules.foes == "swarm":
		kill_target = int(kill_target * 1.7)
	if rules.loop == "mirror":
		loops = 5
	elif rules.loop == "refill":
		loops = 1
	for i in 6:
		routine.append([["aim", "ring", "rain"][rng.randi_range(0, 2)], rng.randi_range(0, 3)])
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in 5:
		islands.append(_island(i))

## Île en tuiles : bord de plage, arbres, camp et drapeau.
func _island(i: int) -> Dictionary:
	var w := rng.randi_range(3, 7)
	var h := rng.randi_range(3, 5)
	var tiles: Array = []
	var dry := i % 3 == 2
	for y in h:
		for x in w:
			var col := 1 if x == 0 else (3 if x == w - 1 else 2)
			var row := 3 if y == 0 else (5 if y == h - 1 else 4)
			if col == 2 and row == 4:
				var r := rng.randf()
				if r < 0.55:
					col = 0
					row = rng.randi_range(4, 5)
				elif r < 0.7:
					col = 0
					row = rng.randi_range(6, 8)
			tiles.append([Vector2(x, y), Vector2(col + (6 if dry else 0), row)])
	return {"p": Vector2(rng.randf_range(-60, PW - 200), i * 170.0), "tiles": tiles, "gun": Vector2(w, h) * 24.0, "hp": 4, "cd": 1.5 + i * 0.4, "y": -999.0}

func _island_at(isl: Dictionary) -> Vector2:
	return Vector2(isl.p.x, roundf((fposmod(isl.p.y + scroll, PH + 330) - 260) / 3.0) * 3.0)

func lit(p: Vector2) -> bool:
	var to := p - ship
	return rules.sky != "night" or flash > 0.0 or to.length() < 95.0 or absf(angle_difference(to.angle(), -PI / 2)) < 0.42

func _physics_process(delta: float) -> void:
	_update_fx(delta)
	scroll += 60.0 * delta
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	loop_t = maxf(0.0, loop_t - delta)
	fire_cd -= delta
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	t += delta
	ship = (ship + Vector2(dir.x * 280.0 + wind, dir.y * 280.0) * delta).clamp(Vector2(30, 90), Vector2(PW - 30, PH - 35))
	if rules.loop == "refill" and loops == 0:
		refill += delta
		if refill >= REFILL:
			refill = 0.0
			loops = 1
			Sfx.play("ok")
	if Input.is_action_just_pressed("btn_b") and loops > 0 and loop_t <= 0.0:
		Sfx.play("teleport")
		loops -= 1
		loop_t = LOOP_TIME
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and loop_t <= 0.0:
		_fire()
	_update_sky(delta)
	_update_goal(delta)
	if finished:
		return
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = interval
		_spawn_wave()
	_update_foes(delta)
	_update_shots(delta)
	if rules.goal == "kills" and kills >= kill_target:
		_win()

func _win() -> void:
	if finished:
		return
	finished = true
	GameManager.add_score(200)
	level_won.emit()

func _fire() -> void:
	fire_cd = 0.17
	Sfx.play("laser")
	match rules.gun:
		"twin":
			for i in guns:
				_bullet(Vector2((i - (guns - 1) / 2.0) * 14.0, -22), Vector2(0, -680))
		"fan":
			for i in guns + 3:
				_bullet(Vector2(0, -20), Vector2.from_angle(-PI / 2 + (i - (guns + 2) / 2.0) * 0.17) * 680.0, 0.42)
		"cross":
			for d: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
				for i in (2 if d == Vector2.UP or guns > 2 else 1):
					_bullet(d * 20.0 + d.orthogonal() * (i - 0.5) * 14.0, d * 680.0)
		"rocket":
			fire_cd = 0.44
			Sfx.play("throw", 0.8)
			for i in guns / 2:
				_bullet(Vector2((i - (guns / 2 - 1) / 2.0) * 50.0, -22), Vector2(0, -470), 3.0, 82.0)

func _bullet(off: Vector2, v: Vector2, life := 3.0, blast := 0.0) -> void:
	bullets.append({"p": ship + off, "v": v, "t": life, "blast": blast})

## Orage et canons des îles.
func _update_sky(delta: float) -> void:
	flash -= delta
	if rules.sky == "storm":
		wind = lerpf(wind, 95.0 * (1.0 if int(t / SWAY + level_data.seed) % 2 else -1.0), 1.5 * delta)
		bolt_t -= delta
		if bolt_t <= 0.0:
			bolt_t = rng.randf_range(2.4, 3.6)
			bolt = {"x": clampf(ship.x + rng.randf_range(-130, 130), 40, PW - 40), "t": 1.0}
		if not bolt.is_empty():
			var before: float = bolt.t
			bolt.t -= delta
			if before > 0.0 and bolt.t <= 0.0:
				Sfx.play("bigboom", 1.3, -4.0)
				flash = 0.15
				if absf(ship.x - bolt.x) < BOLT_W + 8.0 and loop_t <= 0.0 and invuln <= 0.0:
					_hurt()
				for e in foes:  # la foudre ne choisit pas son camp
					if e.t > 0.0 and absf(e.p.x - bolt.x) < BOLT_W + 14.0:
						_damage(e, 4)
			if bolt.t < -0.25:
				bolt = {}
	elif rules.sky == "flak":
		for isl in islands:
			var at := _island_at(isl)
			if at.y < isl.y - 100.0:
				isl.hp = 4  # l'île repasse : nouveau canon
			isl.y = at.y
			var p: Vector2 = at + isl.gun
			isl.cd -= delta
			if isl.hp > 0 and isl.cd <= 0.0 and p.y > 20 and p.y < ship.y - 90 and p.x > 10 and p.x < PW - 10:
				isl.cd = 2.3
				Sfx.play("zap")
				for k in [-1, 1]:
					shots.append({"p": p, "v": (ship - p).normalized().rotated(k * 0.13) * 190.0})

func _update_goal(delta: float) -> void:
	match rules.goal:
		"fuel":
			fuel -= delta
			can_t -= delta
			if can_t <= 0.0:
				can_t = 5.0
				cans.append(Vector2(clampf(ship.x + (rng.randf_range(160, 380) * (1 if rng.randf() < 0.5 else -1)), 60, PW - 60), 30))
			for i in cans.size():
				cans[i].y += 105.0 * delta
				if cans[i].distance_to(ship) < 40.0:
					cans[i].y = 9999.0
					fuel = minf(TANK_FULL, fuel + 9.0)
					Sfx.play("power")
					fx.popup(ship, "+ESSENCE" if SaveSystem.lang == "fr" else "+FUEL", Color("7dffb0"), 16)
			cans = cans.filter(func(c): return c.y < PH + 30)
			if fuel <= 0.0:
				hits = 1
				_hurt()
			elif t >= TRIP:
				_win()
		"aces":
			ace_t -= delta
			if ace_t <= 0.0 and not foes.any(func(e): return e.kind == 6):
				foes.append({"wave": 0, "kind": 6, "red": true, "t": 0.0, "x": rng.randf_range(200, 760), "side": 1.0, "hp": 9, "p": Vector2(rng.randf_range(200, 760), -40), "a": PI / 2, "cd": 1.4, "v": Vector2.ZERO})
		"warship":
			if ship_boss.is_empty():
				if t > 14.0:
					ship_boss = {"p": Vector2(480, -90), "hp": [20, 20, 20, 20], "cd": 2.5, "n": 0, "hit": [-9.0, -9.0, -9.0, -9.0]}
				return
			ship_boss.p = Vector2(480 + sin(t * 0.5) * 210.0, minf(110.0, ship_boss.p.y + 60.0 * delta))
			ship_boss.cd -= delta
			if ship_boss.cd <= 0.0 and ship_boss.p.y > 60:
				_salvo()

## Chaque tourelle encore debout suit l'enchaînement tiré au sort ; détruites, elles laissent un répit.
func _salvo() -> void:
	var step: Array = routine[ship_boss.n % routine.size()]
	ship_boss.n += 1
	ship_boss.cd = 0.75
	var i: int = step[1]
	if ship_boss.hp[i] <= 0:
		return
	Sfx.play("zap", 0.7)
	var p: Vector2 = ship_boss.p + TURRETS[i]
	var a := (ship - p).angle()
	match step[0]:
		"aim":
			for k in 3:
				shots.append({"p": p, "v": Vector2.from_angle(a + (k - 1) * 0.16) * 235.0})
		"ring":
			for k in 9:
				shots.append({"p": p, "v": Vector2.from_angle(PI * (k + 0.5) / 9.0) * 170.0})
		"rain":
			for k in 4:
				shots.append({"p": p + Vector2((k - 1.5) * 46.0, 0), "v": Vector2(0, 200)})

func _hull_hit(p: Vector2, r: float, dmg: int) -> bool:
	if ship_boss.is_empty():
		return false
	for i in 4:
		if ship_boss.hp[i] > 0 and p.distance_to(ship_boss.p + TURRETS[i]) < 27.0 + r:
			ship_boss.hp[i] -= dmg
			ship_boss.hit[i] = scroll
			if ship_boss.hp[i] <= 0:
				_boom(ship_boss.p + TURRETS[i], 2.0)
				GameManager.add_score(30)
				if ship_boss.hp.max() <= 0:
					_win()
			return true
	return false

func _spawn_wave() -> void:
	wave += 1
	var red := wave % 3 == 0
	var kinds: Array = {"rear": [4, 4, 0, 2], "heavy": [3, 3, 3, 1], "swarm": [5, 5, 5, 0]}.get(rules.foes, [0, 1, 2, 3])
	var kind: int = 0 if red else kinds[rng.randi_range(0, 3)]
	if wave < 3 and kind == 3 and rules.foes == "mix":
		kind = 1
	var n: int = [5, 5, 5, 1, 4, 7][kind]
	if kind == 3 and rules.foes == "heavy" and wave > 3:
		n = 2
	waves[wave] = n
	var x := rng.randf_range(180, PW - 180)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	for i in n:
		var e := {"wave": wave, "kind": kind, "red": red, "t": -i * 0.28, "x": x, "side": side, "hp": 1, "p": Vector2(-99, -99), "a": 0.0, "cd": rng.randf_range(0.6, 3.5)}
		if kind == 1:
			e.t = -absf(i - 2) * 0.25
			e.x = x + (i - 2) * 48.0
		elif kind == 3:
			e.hp = 9
			e.cd = 0.8
			e.x = x if n == 1 else 280.0 + i * 400.0
		elif kind == 4:  # remonte du bas de l'écran ; une flèche prévient
			e.t = -1.1 - (i / 2) * 0.5
			e.x = 480.0 + (1 if i % 2 else -1) * (absf(x - 480.0) + 60.0)
			e.cd = 9.0
		elif kind == 5:
			e.t = -i * 0.16
			e.v = Vector2(0, 190)
			e.x = x
			e.cd = 99.0
		foes.append(e)

## Trajectoire d'un avion selon son âge.
func _path(e: Dictionary, t: float) -> Vector2:
	match e.kind:
		0: return Vector2(e.x + sin(t * 1.7) * 150.0 * e.side, -40 + t * 165.0)
		1: return Vector2(e.x, -40 + t * 210.0)
		2:  # arrive par un côté, traverse en arc puis repart vers le haut
			return Vector2(480 - e.side * (540 - t * 230.0), 60 + 230.0 * sin(clampf(t / 4.6, 0, 1) * PI))
		4:
			return Vector2(e.x + sin(t * 2.0) * 25.0, PH + 45 - t * 175.0)
	return Vector2(e.x + sin(t) * 60.0, -50 + t * 62.0)

func _update_foes(delta: float) -> void:
	for e in foes:
		e.t += delta
		if e.t < 0.0:
			continue
		var np := _path(e, e.t) if e.kind < 5 else _chase(e, delta)
		e.a = (_path(e, e.t + 0.05) - np).angle() if e.kind < 5 else e.v.angle() if e.kind == 5 else PI / 2
		e.p = np
		e.cd -= delta
		if e.cd <= 0.0 and np.y > 10 and np.y < ship.y - 120:
			var big: bool = e.kind in [3, 6]
			e.cd = 1.7 if big else 9.0
			var to := (ship - np).normalized()
			for i in (3 if big else 1):
				Sfx.play("zap")
				shots.append({"p": np, "v": to.rotated((i - 1) * 0.3 if big else 0.0) * 210.0})
		if np.distance_to(ship) < (46.0 if e.kind == 3 else (24.0 if e.kind == 5 else 30.0)) and loop_t <= 0.0 and invuln <= 0.0:
			_boom(np)
			_hurt()
			_damage(e, 4)
	foes = foes.filter(func(e): return e.hp > 0 and (e.t < 1.0 or Rect2(-70, -70, PW + 140, PH + 140).has_point(e.p)))

## Ceux qui ne suivent pas une route fixe : l'essaim poursuit, l'as reste en face et se décale.
func _chase(e: Dictionary, delta: float) -> Vector2:
	if e.kind == 5:
		if e.t < 0.05:
			e.p = Vector2(e.x, -20)
		if e.p.y < ship.y - 20.0:
			e.v = Vector2.from_angle(rotate_toward(e.v.angle(), (ship - e.p).angle(), 1.1 * delta)) * 190.0
		return e.p + e.v * delta
	var to := Vector2(480 + sin(e.t * 0.9 + e.x) * 330.0, 130.0 + sin(e.t * 1.7) * 50.0)
	return e.p.move_toward(to, 260.0 * delta)

func _damage(e: Dictionary, n: int) -> void:
	if e.hp <= 0:
		return
	e.hp -= n
	e.hit = scroll
	if e.hp <= 0:
		_kill(e)

func _update_shots(delta: float) -> void:
	for b in bullets:
		b.p += b.v * delta
		b.t -= delta
		var struck := _hull_hit(b.p, 0.0, 1 if b.blast == 0.0 else 3)
		if finished:
			return
		if rules.sky == "flak":
			for isl in islands:
				if isl.hp > 0 and b.p.distance_to(_island_at(isl) + isl.gun) < 26.0:
					isl.hp -= 1 if b.blast == 0.0 else 3
					struck = true
					if isl.hp <= 0:
						kills += 1
						GameManager.add_score(10)
						_boom(b.p, 1.6)
		for e in foes:
			if not struck and e.hp > 0 and b.p.distance_to(e.p) < (40.0 if e.kind == 3 else 24.0):
				struck = true
				if b.blast == 0.0:
					_damage(e, 1)
		if struck:
			b.t = 0.0
			if b.blast > 0.0:
				_boom(b.p, 1.5)
				fx.ring(b.p, Color("ffe04a"), b.blast)
				for e in foes:
					if e.p.distance_to(b.p) < b.blast:
						_damage(e, 3)
	bullets = bullets.filter(func(b): return b.t > 0.0 and Rect2(-20, -20, PW + 40, PH + 40).has_point(b.p))
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		if rules.loop == "mirror" and loop_t > 0.0 and s.p.distance_to(ship) < 75.0:
			bullets.append({"p": s.p, "v": Vector2(-s.v.x * 0.5, -520), "t": 3.0, "blast": 40.0})
			s.p.y = 9999.0
			Sfx.play("metal")
		if s.p.distance_to(ship) < 15.0 and loop_t <= 0.0 and invuln <= 0.0:
			s.p.y = 9999.0
			_hurt()
	shots = shots.filter(func(s): return Rect2(-20, -20, PW + 40, PH + 40).has_point(s.p))
	for p in pows:
		p.y += 70.0 * delta
	pows = pows.filter(_keep_pow)

func _keep_pow(p: Dictionary) -> bool:
	if ship.distance_to(Vector2(p.x, p.y)) > 38.0:
		return p.y < PH + 20
	if guns < 4:
		guns = 4
	elif rules.loop != "refill":
		loops += 1
	else:
		hits = mini(hits + 1, 4)
	GameManager.add_score(20)
	Sfx.play("power")
	fx.ring(ship, Color("ffe04a"), 70)
	fx.popup(ship, "POW !", Color("ffe04a"), 20)
	return false

func _kill(e: Dictionary) -> void:
	var big: bool = e.kind in [3, 6]
	kills += 3 if big else 1
	flash = 0.25
	GameManager.add_score(15 if big else 5)
	fx.popup(e.p, "+15" if big else "+5", Color("ffe66b"), 12)
	_boom(e.p, 2.0 if big else 1.0)
	if e.kind == 6:
		aces += 1
		ace_t = 2.5
		fx.popup(e.p + Vector2(0, -24), "AS %d/%d" % [aces, ACES] if SaveSystem.lang == "fr" else "ACE %d/%d" % [aces, ACES], Color("ff7a6a"), 18)
		if aces >= ACES:
			_win()
		return
	waves[e.wave] -= 1
	if waves[e.wave] == 0 and (e.red or e.kind == 3):
		pows.append({"x": clampf(e.p.x, 40, PW - 40), "y": e.p.y})

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.0
	guns = 2
	_boom(ship, 1.6)
	fx.shake(10.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2, k := 1.0) -> void:
	booms.append({"p": p, "t": 0.0, "k": k})
	Sfx.play("boom", 1.4 - 0.2 * k, -3.0)
	fx.burst(p, Color("ffb52e"), int(9 * k), 200, 5, 0)
	fx.shake(2.0 * k)

func _update_fx(delta: float) -> void:
	fx.update(delta)
	for b in booms:
		b.t += delta
	booms = booms.filter(func(b): return b.t < 0.45)

func _tile(c: Vector2, p: Vector2, k := K, col := Color.WHITE) -> void:
	draw_texture_rect_region(Sprites.tex(ART + "tiles.png"), Rect2(p, Vector2(16, 16) * k), Rect2(c * 16.0, Vector2(16, 16)), col)

## Avion vu de dessus, nez vers l'angle a.
func _plane(name: String, p: Vector2, a: float, k: float, col := Color.WHITE) -> void:
	draw_set_transform(p + fx.offset, a + PI / 2, Vector2(k, k))
	draw_texture(Sprites.tex(ART + name + ".png"), Vector2(-16, -16), col)
	draw_set_transform(Vector2.ZERO)

func _skin(e: Dictionary) -> String:
	return "bomber" if e.kind == 3 else ("red" if e.red else ("green" if e.kind in [1, 4] else "yellow"))

func _draw_warship() -> void:
	var c: Vector2 = ship_boss.p + fx.offset
	var hull := PackedVector2Array([Vector2(-240, 0), Vector2(-200, -36), Vector2(170, -36), Vector2(250, 0), Vector2(170, 36), Vector2(-200, 36)])
	for k in [[Vector2(12, 20), Color(0, 0.05, 0.15, 0.35), 1.02], [Vector2.ZERO, Color("2c3644"), 1.0], [Vector2.ZERO, Color("6c7a8a"), 0.93], [Vector2.ZERO, Color("a08a68"), 0.8]]:
		draw_colored_polygon(PackedVector2Array(Array(hull).map(func(p: Vector2) -> Vector2: return c + k[0] + p * k[2])), k[1])
	for i in 12:
		draw_rect(Rect2(c + Vector2(-186 + i * 30, -27), Vector2(3, 54)), Color("8a7454"))
	draw_rect(Rect2(c + Vector2(-27, -24), Vector2(54, 30)), Color("46525f"))
	draw_rect(Rect2(c + Vector2(-21, -21), Vector2(42, 15)), Color("93a3b3"))
	draw_rect(Rect2(c + Vector2(-9, -33), Vector2(18, 12)), Color("1c222b"))
	for i in 4:
		_turret(c + TURRETS[i], ship_boss.hp[i], scroll - ship_boss.hit[i] < 4.0)

func _turret(p: Vector2, hp: int, hot: bool) -> void:
	if hp <= 0:
		draw_circle(p, 15.0, Color("1a1410"))
		draw_circle(p + Vector2(2, 2), 8.0, Color("6a2a10") if fmod(scroll, 30.0) < 15.0 else Color("a04a18"))
		return
	var d := (ship - p).normalized()
	for k in [-5, 5]:
		draw_line(p + d.orthogonal() * k, p + d * 30.0 + d.orthogonal() * k, Color("1c222b"), 6.0)
	draw_circle(p, 18.0, Color("1c222b"))
	draw_circle(p, 15.0, Color.WHITE if hot else Color("c84a3a"))
	draw_circle(p - Vector2(3, 4), 7.0, Color("ff8a6a"))

func _draw() -> void:
	var o := fx.offset
	var sea := Sprites.tex(ART + "sea.png")
	for y in range(-1, 3):
		for x in 3:
			draw_texture_rect(sea, Rect2(Vector2(x * 480 - 240, y * 480 + roundf(fposmod(scroll * 0.7, 480.0) / 3.0) * 3.0) + o * 0.5, Vector2(480, 480)), false)
	# Vaguelettes qui scintillent.
	for i in 46:
		var w := Vector2(fposmod(i * 173.0, PW), fposmod(i * 97.0 + scroll * 0.7, PH))
		var k := sin(scroll * 0.05 + i * 1.7)
		if k > 0.0:
			draw_rect(Rect2((w / 3.0).round() * 3.0, Vector2(6 + int(k * 4) * 3, 3)), Color(0.75, 0.93, 1.0, 0.55))
	for isl in islands:
		var at := _island_at(isl) + o
		for q in isl.tiles:
			_tile(q[1], at + q[0] * 48.0 + Vector2(6, 9), K, Color(0.03, 0.15, 0.3, 0.35))
		for q in isl.tiles:
			_tile(q[1], at + q[0] * 48.0)
		if rules.sky == "flak":
			_turret(at + isl.gun, isl.hp, false)
	if not ship_boss.is_empty():
		_draw_warship()
	var shade := Color(0, 0.05, 0.15, 0.32)
	if rules.sky == "night":
		draw_rect(Rect2(0, 0, PW, PH), Color(0.01, 0.02, 0.1, 0.45 if flash > 0.0 else 0.8))
		if hits > 0:
			var beam := PackedVector2Array([ship + o])
			for i in 9:
				beam.append(ship + o + Vector2.from_angle(-PI / 2 + (i - 4) * 0.105) * 640.0)
			draw_colored_polygon(beam, Color(1.0, 0.95, 0.65, 0.17))
			draw_circle(ship + o, 90.0, Color(1.0, 0.95, 0.65, 0.12))
	for e in foes:
		if lit(e.p):
			_plane(_skin(e), e.p + Vector2(16, 26), e.a, 2.7 if e.kind == 3 else 1.8, shade)
	for e in foes:
		var k: float = {3: 3.0, 5: 1.5, 6: 2.5}.get(e.kind, 2.0)
		var col := Color(4, 4, 4) if scroll - e.get("hit", -99.0) < 4.0 else Color.WHITE
		_plane(_skin(e), e.p, e.a, k, col if lit(e.p) else Color(0.25, 0.3, 0.5, 0.35))
		if e.kind == 6:
			UiTheme.bar(self, Rect2(e.p + Vector2(-24, -48) + o, Vector2(48, 5)), e.hp / 9.0, Color("ff5a4a"))
		elif e.kind == 4 and e.t < 0.1 and fmod(scroll, 12.0) < 7.0:
			var q := Vector2(e.x, PH - 14)
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -24), q + Vector2(15, 0), q + Vector2(-15, 0)]), Color("ff4a4a"))
	for c in cans:
		_tile(Vector2(1, 2), c - Vector2(24, 24) + o, 3.0, Color(0.5, 1.4, 0.7))
		UiTheme.text(self, c + Vector2(0, 42), "FUEL", 12, Color("7dffb0"), 0)
	for p in pows:
		var k := 3.0 + (0.4 if fmod(scroll, 20.0) < 10.0 else 0.0)
		_tile(Vector2(1, 2), Vector2(p.x, p.y) - Vector2(8, 8) * k + o, k)
	for b in bullets:
		var flat: bool = absf(b.v.x) > absf(b.v.y)
		var size := Vector2(15, 6) if flat else Vector2(6, 15)
		if b.blast > 0.0:
			size = Vector2(12, 21)
			draw_rect(Rect2(b.p + Vector2(-4.5, 12), Vector2(9, 9 + fmod(scroll, 6.0) * 2)), Color("ff8a2e"))
		draw_rect(Rect2(b.p - size / 2, size).grow(2.5), Color(1.0, 0.55, 0.1, 0.45) if b.blast == 0.0 else Color("5a1020"))
		draw_rect(Rect2(b.p - size / 2, size), Color("fff0a0") if b.blast == 0.0 else Color("e8ecf4"))
	for s in shots:
		draw_rect(Rect2(s.p - Vector2(9, 6), Vector2(18, 12)), Color("5a1020"))
		draw_rect(Rect2(s.p - Vector2(6, 9), Vector2(12, 18)), Color("5a1020"))
		draw_rect(Rect2(s.p - Vector2(6, 6), Vector2(12, 12)), Color("ff4a4a"))
		draw_rect(Rect2(s.p - Vector2(3, 3), Vector2(3, 3)), Color("ffe0d0"))
	if hits > 0 and (invuln <= 0.0 or loop_t > 0.0 or fmod(invuln, 0.2) < 0.12):
		var s := 2.0 + sin(loop_t / LOOP_TIME * PI) * 1.5
		var flip := PI if loop_t > 0.25 and loop_t < 0.75 else 0.0
		_plane("player", ship + Vector2(10, 17) * s, -PI / 2 + flip, s * 0.9, shade)
		if fire_cd > 0.1 and loop_t <= 0.0:
			draw_rect(Rect2(ship + Vector2(-12, -39) + o, Vector2(24, 12)), Color(1.0, 0.85, 0.4, 0.85))
		_plane("player", ship, -PI / 2 + flip, s)
	for b in booms:
		var f := mini(4, int(b.t / 0.09))
		var k: float = 4.0 * b.k * (0.8 + b.t)
		_tile(Vector2(4 + f, 0), b.p - Vector2(8, 8) * k + o, k)
	if rules.sky == "storm":
		draw_rect(Rect2(0, 0, PW, PH), Color(0.05, 0.08, 0.2, 0.3) if bolt.is_empty() or bolt.t > 0.0 or bolt.t < -0.12 else Color(1, 1, 1, 0.35))
		for i in 70:
			var p := Vector2(fposmod(i * 137.0 + scroll * wind * 0.02, PW), fposmod(i * 89.0 + scroll * 11.0, PH))
			draw_line(p, p + Vector2(wind * 0.14, 24), Color(0.8, 0.9, 1.0, 0.4), 2.0)
		if not bolt.is_empty():
			if bolt.t > 0.0:
				draw_rect(Rect2(bolt.x - BOLT_W, 40, BOLT_W * 2, PH), Color(1.0, 0.95, 0.3, 0.12 + 0.14 * absf(sin(scroll * 0.5))))
			else:
				var p := Vector2(bolt.x, 0)
				for i in 10:
					var q := Vector2(bolt.x + (20.0 if i % 2 else -20.0), (i + 1) * 54.0)
					draw_line(p, q, Color(0.6, 0.8, 1.0, 0.6), 15.0)
					draw_line(p, q, Color.WHITE, 6.0)
					p = q
	fx.draw(self)
	draw_rect(Rect2(0, 0, PW, 40), Color(0.02, 0.1, 0.22, 0.6))
	for i in hits:
		_plane("player", Vector2(26 + i * 38, 20) - o, -PI / 2, 1.0)
	UiTheme.text(self, Vector2(160, 27), "LOOPING x%d" % loops if SaveSystem.lang == "fr" else "LOOP x%d" % loops, 14, Color("9fe4ff"))
	if rules.loop == "refill" and loops == 0:
		UiTheme.bar(self, Rect2(162, 31, 130, 5), refill / REFILL, Color("9fe4ff"))
	var fr := SaveSystem.lang == "fr"
	match rules.goal:
		"kills":
			UiTheme.bar(self, Rect2(400, 14, 240, 12), kills / float(kill_target), Color("ffc83a"))
			UiTheme.text(self, Vector2(PW - 18, 27), "%d / %d" % [mini(kills, kill_target), kill_target], 14, Color.WHITE, 1)
		"aces":
			UiTheme.bar(self, Rect2(400, 14, 240, 12), aces / float(ACES), Color("ff6a5a"))
			UiTheme.text(self, Vector2(PW - 18, 27), ("AS %d/%d" if fr else "ACES %d/%d") % [aces, ACES], 14, Color.WHITE, 1)
		"fuel":
			UiTheme.bar(self, Rect2(400, 9, 240, 12), fuel / TANK_FULL, Color("7dffb0") if fuel > 7.0 or fmod(t, 0.4) < 0.2 else Color("ff4a4a"))
			UiTheme.bar(self, Rect2(400, 29, 240, 5), t / TRIP, Color("ffc83a"))
			UiTheme.text(self, Vector2(PW - 18, 27), "%d s" % ceili(maxf(0, TRIP - t)), 14, Color.WHITE, 1)
		"warship":
			var left: float = 80.0 if ship_boss.is_empty() else Array(ship_boss.hp).reduce(func(a, b): return a + maxi(0, b), 0)
			UiTheme.bar(self, Rect2(400, 14, 240, 12), left / 80.0, Color("ff6a5a"))
			UiTheme.text(self, Vector2(PW - 18, 27), ("CUIRASSÉ" if fr else "BATTLESHIP") if not ship_boss.is_empty() else ("IL ARRIVE…" if fr else "COMING...") , 14, Color.WHITE, 1)
