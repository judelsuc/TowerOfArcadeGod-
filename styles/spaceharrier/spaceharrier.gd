extends StyleBase
## Vol vers l'horizon. La variation choisit le terrain, les bêtes, le canon, la mission et l'étoile bonus.

const INFO := {
	"title": "Dragon et Courants d'Air",
	"title_en": "Dragons and Drafts",
	"fr": "Flèches : voler dans les 4 directions   Espace (maintenu) : tirer",
	"en": "Arrows: fly in 4 directions   Space (hold): shoot",
	"goal_fr": "Fonce, évite les obstacles et les boules de feu, et remplis la mission.",
	"goal_en": "Rush forward, dodge obstacles and fireballs, and complete the mission.",
}
const RULES := {
	"field": [["woods", "", ""], ["bars", "haies dessous, poutres dessus", "fly over hedges, under beams"], ["cave", "grotte à stalactites", "cave with stalactites"],
		["wind", "rafales de côté", "side gusts"], ["lava", "le sol est de la lave", "the floor is lava"]],
	"foes": [["mix", "", ""], ["rush", "bancs de poissons kamikazes", "kamikaze fish schools"], ["stay", "abeilles têtues : elles restent", "stubborn bees: they stay"], ["split", "chaque bête en lâche deux", "each beast frees two more"]],
	"gun": [["single", "", ""], ["homing", "tirs guidés", "homing shots"], ["ball", "boulet lent qui traverse tout", "slow ball that goes through all"], ["heat", "canon rapide qui surchauffe", "fast gun that overheats"]],
	"goal": [["dragon", "", ""], ["twins", "deux dragons à la fois", "two dragons at once"], ["rings", "traverse 12 anneaux", "fly through 12 rings"], ["chase", "trois fois le dragon", "three dragon visits"]],
	"star": [["none", "", ""], ["yes", "étoile : percute tout", "star: ram everything"]],
}
const RINGS := 12
const RING_R := 78.0
const ROOF := 400.0       ## plafond de la grotte
const LOW := 125.0        ## haut d'une haie
const HIGH := 165.0       ## dessous d'une poutre ; le héros mesure 90
const STAL := 150.0       ## pointe d'une stalactite

const PW := 960.0
const PH := 540.0
const HORIZON := 230.0
const CAM_H := 270.0  ## hauteur de la caméra au-dessus du sol
const FAR := 14.0  ## profondeur d'apparition ; le héros est à z = 0
const RUN := 5.0  ## vitesse d'avance, en unités de profondeur par seconde

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var hero := Vector2(0, 90)  ## x, hauteur des pieds au-dessus du sol
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var dist := 0.0
var target_dist := 5000.0
var props: Array = []
var foes: Array = []
var shots: Array = []
var bolts: Array = []
var fx := Fx.new()
var blasts: Array = []  ## {"p","t","s"}
var glow := Node2D.new()
var over := Node2D.new()
const ART := "res://assets/sprites/spaceharrier/"
const INK := Color("2c2a3c")
var prop_t := 2.0
var foe_t := 2.5
var waves := 0
var bosses: Array = []
var boss_max := 40
var met := 0              ## apparitions du dragon
var t := 0.0
var rules: Dictionary = {}
var rings: Array = []     ## {"x","y","z"}
var ring_t := 2.0
var got := 0
var gust := 0.0           ## poussée en cours
var gust_t := 3.0         ## > 1,7 : calme ; de 1,7 à 1 : annonce ; ensuite : rafale
var gust_way := 1.0
var stars: Array = []
var star_t := 0.0         ## reste d'invincibilité
var next_star := 5.0
var heat := 0.0
var jammed := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	hits = data.params.get("player_hits", 3)
	target_dist = data.params.get("har_dist", 5000.0)
	rules = data.params.rules
	boss_max = {"twins": 24, "chase": 18}.get(rules.goal, 40)

func scale_at(z: float) -> float:
	return 1.0 / (1.0 + maxf(z, -0.9) * 0.5)

## Monde (x, hauteur, profondeur) -> écran.
func project(x: float, y: float, z: float) -> Vector2:
	var s := scale_at(z)
	return Vector2(480 + (x - hero.x * 0.45) * s, HORIZON + (CAM_H - y) * s)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	for b in blasts:
		b.t += delta
	blasts = blasts.filter(func(b): return b.t < 0.4)
	man.update(delta)
	queue_redraw()
	glow.queue_redraw()
	over.queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	hero.x = clampf(hero.x + v.x * 430.0 * delta, -400, 400)
	hero.y = clampf(hero.y - v.y * 340.0 * delta, 0, 300)
	man.play("walk" if hero.y < 2.0 else "fall")
	_fire(delta)
	_field(delta)
	if finished:
		return
	if bosses.is_empty():
		dist += 115.0 * delta
		foe_t -= delta
		var due := target_dist * (met + 1) / 3.0 if rules.goal == "chase" else target_dist
		if foe_t <= 0.0 and (dist < due - 200 or rules.goal == "rings") and foes.size() < 6:
			foe_t = 3.0
			_spawn_wave()
		if rules.goal == "rings":
			_rings(delta)
			if finished:
				return
		elif dist >= due and foes.is_empty():
			met += 1
			for k in (2 if rules.goal == "twins" else 1):
				bosses.append({"x": 0.0, "y": 180.0, "z": FAR, "hp": boss_max, "cd": 2.0 + k * 0.75, "flash": 0.0, "t": k * PI / 0.9})
	else:
		for b in bosses:
			_boss(b, delta)
	prop_t -= delta
	if prop_t <= 0.0:
		prop_t = rng.randf_range(0.45, 0.9) * (1.0 if bosses.is_empty() else 2.5)
		if rules.field == "bars" and rng.randf() < 0.6:
			prop_t = 1.5
			props.append({"kind": "low" if rng.randf() < 0.5 else "high", "skin": "", "x": 0.0, "z": FAR})
			_world(delta)
			return
		if rules.field == "cave" and rng.randf() < 0.55:
			props.append({"kind": "stal", "skin": "", "x": hero.x if rng.randf() < 0.45 else rng.randf_range(-520, 520), "z": FAR})
			_world(delta)
			return
		var kind := "tree" if rng.randf() < 0.55 else "rock"
		var skin: String = ["treePalm", "treeLong", "treePine", "mushroom_red"][rng.randi_range(0, 3)] if kind == "tree" else ("rock" if rng.randf() < 0.65 else "bush")
		# Un obstacle sur trois arrive droit sur le joueur.
		var x := hero.x if rng.randf() < 0.33 else rng.randf_range(-560, 560)
		if rules.field == "lava":
			skin = "geyser" if kind == "tree" else "rock"
		props.append({"kind": kind, "skin": skin, "x": x, "z": FAR})
	_world(delta)

func _fire(delta: float) -> void:
	if rules.gun == "heat":
		heat = maxf(0.0, heat - (0.5 if jammed else 0.32) * delta)
		if heat <= 0.0:
			jammed = false
	if not Input.is_action_pressed("ui_accept") or fire_cd > 0.0 or jammed:
		return
	Sfx.play("laser", 0.6 if rules.gun == "ball" else 1.0)
	fire_cd = {"homing": 0.27, "ball": 0.6, "heat": 0.09}.get(rules.gun, 0.16)
	bolts.append({"x": hero.x, "y": hero.y + 60, "z": 0.3, "seen": []})
	if rules.gun == "heat":
		heat += 0.065
		if heat >= 1.0:
			jammed = true
			Sfx.play("error")

## Vent, lave et étoiles.
func _field(delta: float) -> void:
	if rules.field == "wind":
		gust_t -= delta
		if gust_t <= 0.0:
			gust_t = rng.randf_range(2.9, 4.2)
			gust_way = 1.0 if rng.randf() < 0.5 else -1.0
		gust = move_toward(gust, 330.0 * gust_way if gust_t < 1.0 else 0.0, 900.0 * delta)
		hero.x = clampf(hero.x + gust * delta, -400, 400)
	elif rules.field == "lava":
		hero.y = maxf(0.0, hero.y - 70.0 * delta)  # la chaleur coupe les ailes
		if hero.y < 14.0:
			if invuln <= 0.0 and star_t <= 0.0:
				_hurt()
			hero.y = 60.0
	star_t = maxf(0.0, star_t - delta)
	if rules.star == "yes":
		next_star -= delta
		if next_star <= 0.0:
			next_star = 10.0
			stars.append({"x": rng.randf_range(-300, 300), "y": rng.randf_range(60, 250), "z": FAR})
		for s in stars:
			s.z -= RUN * delta
			if s.z <= 0.15 and Vector2(s.x - hero.x, s.y - hero.y - 45).length() < 75.0:
				s.z = -9.0
				star_t = 5.0
				Sfx.play("power")
				fx.popup(project(hero.x, hero.y + 120, 0), "FONCE !" if SaveSystem.lang == "fr" else "RAM THEM!", Color("ffe04a"), 20)
		stars = stars.filter(func(s): return s.z > -0.7)

func _rings(delta: float) -> void:
	ring_t -= delta
	if ring_t <= 0.0:
		ring_t = 2.9
		var y := rng.randf_range(70, 290)
		rings.append({"x": clampf(hero.x + rng.randf_range(-330, 330), -350, 350), "y": y, "z": FAR})
	for r in rings:
		r.z -= RUN * delta
		if r.z <= 0.0 and r.z > -1.0:
			var through := Vector2(r.x - hero.x, r.y - hero.y - 45).length() < RING_R
			r.z = -9.0
			Sfx.play("ok" if through else "error")
			if through:
				got += 1
				GameManager.add_score(8)
			fx.popup(project(hero.x, hero.y + 120, 0), "%d/%d" % [got, RINGS] if through else ("RATÉ" if SaveSystem.lang == "fr" else "MISSED"), Color("7affd0") if through else Color("ff8a7a"), 18)
			if got >= RINGS:
				_win()
				return
	rings = rings.filter(func(r): return r.z > -0.5)

func _win() -> void:
	shots.clear()
	finished = true
	GameManager.add_score(200)
	level_won.emit()

## Un obstacle touche-t-il un héros placé là ?
func prop_hits(p: Dictionary, at: Vector2) -> bool:
	match p.kind:
		"tree": return absf(p.x - at.x) < 40.0 and at.y < 340.0
		"low": return at.y < LOW - 15.0
		"high": return at.y + 85.0 > HIGH
		"stal": return absf(p.x - at.x) < 44.0 and at.y + 85.0 > STAL
	return absf(p.x - at.x) < 48.0 and at.y < 55.0

func _spawn_wave() -> void:
	waves += 1
	var rush := waves % 2 == 0
	if rules.foes == "rush":
		rush = true
	elif rules.foes == "stay":
		rush = waves % 4 == 0
	var n := 3 if waves < 4 and rules.foes != "rush" else 4
	var cx := rng.randf_range(-160, 160)
	for i in n:
		foes.append({"cx": cx, "i": i * TAU / n, "x": 0.0, "y": 0.0, "z": FAR + (i * 1.6 if rush else 0.0), "t": 0.0, "rush": rush, "cd": 1.6 + i * 0.7, "hp": 1})

func _world(delta: float) -> void:
	for p in props:
		p.z -= RUN * delta
		if p.z <= 0.0 and p.z > -0.3 and invuln <= 0.0 and prop_hits(p, hero):
			_hurt()
	props = props.filter(func(p): return p.z > -0.8)
	for e in foes:
		e.t += delta
		var a: float = e.i + e.t * 1.6
		if e.rush:
			# Fonce sur le héros en serpentant.
			e.z -= 4.6 * delta
			var near := clampf(1.0 - e.z / FAR, 0, 1)
			e.x = lerpf(e.cx + cos(a) * 260.0, e.get("tx", hero.x), near * near)
			e.y = lerpf(170 + sin(a) * 100.0, e.get("ty", hero.y + 40), near * near)
			if e.z < 4.0 and not e.has("tx"):
				e.tx = hero.x
				e.ty = hero.y + 40
		else:
			# Tourne en cercle au loin, tire, puis s'envole.
			var stay: bool = rules.foes == "stay"
			e.z = maxf(4.0, e.z - 5.0 * delta) if e.t < 6.0 or stay else e.z + 4.0 * delta
			e.x = e.cx + cos(a) * 230.0
			e.y = 180.0 + sin(a) * 100.0 + (maxf(0.0, e.t - 6.0) * 200.0 if not stay else 0.0)
			e.cd -= delta
			if e.cd <= 0.0 and (e.t < 6.0 or stay):
				e.cd = 2.6 if not stay else 3.4
				_shoot(e.x, e.y, e.z, Vector2.ZERO)
		if e.z < 0.15 and e.z > -0.3 and Vector2(e.x - hero.x, e.y - hero.y - 45).length() < 52 and invuln <= 0.0:
			e.hp = 0
			if star_t > 0.0:
				GameManager.add_score(6)
				_boom(project(e.x, e.y, 0), 1.2)
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0 and e.z > -0.7 and e.z < FAR + 8.0)
	for s in shots:
		s.p += s.v * delta
		if s.p.z <= 0.1 and s.p.z > -0.3 and Vector2(s.p.x - hero.x, s.p.y - hero.y - 45).length() < 42 and invuln <= 0.0:
			s.p.z = -9.0
			_hurt()
	shots = shots.filter(func(s): return s.p.z > -0.7)
	for b in bolts:
		var big: bool = rules.gun == "ball"
		b.z += (13.0 if big else 20.0) * delta
		if rules.gun == "homing":
			_steer(b, delta)
		for e in foes:
			if e.hp > 0 and absf(e.z - b.z) < 0.7 and Vector2(e.x - b.x, e.y - b.y).length() < (105 if big else 62) and not e in b.seen:
				b.seen.append(e)
				_kill(e)
				if not big:
					b.z = 99.0
					break
		for boss in bosses:
			if absf(boss.z - b.z) < 0.7 and Vector2(boss.x - b.x, boss.y - b.y).length() < (125 if big else 90):
				b.z = 99.0
				boss.hp -= 4 if big else 1
				boss.flash = 0.08
				if boss.hp <= 0:
					for i in 8:
						_boom(project(boss.x + rng.randf_range(-120, 120), boss.y + rng.randf_range(-60, 60), boss.z), 1.2)
					bosses.erase(boss)
					shots.clear()
					if bosses.is_empty() and (rules.goal != "chase" or met == 3):
						_win()
						return
				break
	bolts = bolts.filter(func(b): return b.z < FAR + 1.0)
	foes = foes.filter(func(e): return e.hp > 0)

func _kill(e: Dictionary) -> void:
	e.hp = 0
	GameManager.add_score(6)
	fx.popup(project(e.x, e.y, e.z), "+6")
	_boom(project(e.x, e.y, e.z), scale_at(e.z) * 1.6)
	if rules.foes == "split" and not e.has("child") and e.z > 2.0:
		for k in [-1, 1]:
			foes.append({"cx": e.x + k * 90.0, "i": e.i + k, "x": e.x, "y": e.y, "z": e.z + 2.0, "t": 0.0, "rush": true, "cd": 9.0, "hp": 1, "child": true})

func _steer(b: Dictionary, delta: float) -> void:
	var best := {}
	for e in foes + bosses:
		if e.z > b.z and (best.is_empty() or e.z < best.z):
			best = e
	if not best.is_empty():
		var q := Vector2(b.x, b.y).move_toward(Vector2(best.x, best.y), 620.0 * delta)
		b.x = q.x
		b.y = q.y

func _shoot(x: float, y: float, z: float, off: Vector2) -> void:
	var time := z / 5.5
	var to := Vector3(hero.x + off.x, hero.y + 45 + off.y, 0) - Vector3(x, y, z)
	Sfx.play("zap")
	shots.append({"p": Vector3(x, y, z), "v": to / time})

func _boss(boss: Dictionary, delta: float) -> void:
	boss.t += delta
	boss.flash -= delta
	boss.z = maxf(4.0, boss.z - 4.0 * delta)
	boss.x = sin(boss.t * 0.9) * 300.0
	boss.y = 170.0 + sin(boss.t * 1.7) * 90.0
	boss.cd -= delta
	if boss.cd <= 0.0 and boss.z <= 4.5:
		boss.cd = 1.5 if rules.goal != "twins" else 2.2
		_shoot(boss.x, boss.y, boss.z, Vector2.ZERO)
		if int(boss.t) % 2 == 0:
			_shoot(boss.x, boss.y, boss.z, Vector2(170, 0))
			_shoot(boss.x, boss.y, boss.z, Vector2(-170, 0))

func _hurt() -> void:
	if finished or star_t > 0.0:
		return
	hits -= 1
	invuln = 2.0
	fx.shake(12.0)
	_boom(project(hero.x, hero.y + 50, 0), 1.0)
	if hits <= 0:
		finished = true
		man.play("ko")
		level_lost.emit()

func _boom(p: Vector2, s: float) -> void:
	fx.boom(p, clampf(s, 0.4, 1.5))
	blasts.append({"p": p, "t": 0.0, "s": s})

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, foot := false, rot := 0.0, on: CanvasItem = self) -> void:
	on.draw_set_transform(p + fx.offset, rot, Vector2(signf(size.x), 1))
	var a := size.abs()
	on.draw_texture_rect(Sprites.tex(ART + name), Rect2(Vector2(-a.x / 2, -a.y if foot else -a.y / 2), a), false, col)
	on.draw_set_transform(Vector2.ZERO)

## Une dalle en damier à une hauteur donnée : sol ou plafond.
func _checker(y: float, col: Color) -> void:
	var off := fposmod(t * RUN, 2.0)
	for k in range(-1, 16):
		var z0 := maxf(-0.6, k * 1.0 - off + 1.0)
		var z1 := maxf(-0.6, k * 1.0 - off + 2.0)
		if z1 <= z0:
			continue
		for c in range(-8, 9):
			if (c + k) % 2 == 0:
				draw_colored_polygon(PackedVector2Array([project(c * 160, y, z0), project(c * 160 + 160, y, z0), project(c * 160 + 160, y, z1), project(c * 160, y, z1)]), col)

func _cave() -> void:
	draw_rect(Rect2(-20, -20, PW + 40, HORIZON + 30), Color("3a2c50"))
	_checker(ROOF, Color("2c2040"))
	draw_polygon(PackedVector2Array([Vector2(-20, HORIZON - 70), Vector2(PW + 20, HORIZON - 70), Vector2(PW + 20, HORIZON + 2), Vector2(-20, HORIZON + 2)]), PackedColorArray([Color("ffb8b000"), Color("ffb8b000"), Color("ffb8b0"), Color("ffb8b0")]))

func _sky() -> void:
	if rules.field == "cave":
		_cave()
		return
	var c := [Color("2a2a78"), Color("b05ab8"), Color("ffc0a0")]
	draw_polygon(PackedVector2Array([Vector2(-20, -20), Vector2(PW + 20, -20), Vector2(PW + 20, 130), Vector2(-20, 130)]), PackedColorArray([c[0], c[0], c[1], c[1]]))
	draw_polygon(PackedVector2Array([Vector2(-20, 130), Vector2(PW + 20, 130), Vector2(PW + 20, HORIZON + 10), Vector2(-20, HORIZON + 10)]), PackedColorArray([c[1], c[1], c[2], c[2]]))
	for i in 40:
		draw_circle(Vector2(fposmod(i * 211.3 - hero.x * 0.03, PW), fmod(i * 47.9, 120.0)), 0.8 + (i % 3) * 0.5, Color(1, 1, 1, 0.4 + 0.4 * sin(t * 2.0 + i)))
	_spr("planet1.webp", Vector2(700 - hero.x * 0.05, 118), Vector2(270, 270), Color(1, 0.94, 0.97))
	_spr("planet2.webp", Vector2(170 - hero.x * 0.06, 62), Vector2(74, 74))
	var x := fposmod(-hero.x * 0.09 + t * 4.0, 640.0) - 640.0
	while x < PW:
		draw_texture_rect(Sprites.tex(ART + "cloudLayerB1.png"), Rect2(x, HORIZON - 92, 641, 250), false, Color(1.0, 0.78, 0.86, 0.75))
		x += 640.0
	x = fposmod(-hero.x * 0.14, 560.0) - 560.0
	while x < PW:
		draw_texture_rect(Sprites.tex(ART + "mountains.png"), Rect2(x, HORIZON - 62, 561, 210), false, Color(0.62, 0.42, 0.85))
		x += 560.0

func _floor() -> void:
	var a := Color("2fae9a")
	var b := Color("238a90")
	var haze := Color("ffb8b0")
	if rules.field == "lava":
		a = Color("ff7a1e").lerp(Color("ffb02e"), 0.5 + 0.5 * sin(t * 3.0))
		b = Color("d8321e")
	elif rules.field == "cave":
		a = Color("6a5480")
		b = Color("54406a")
	draw_rect(Rect2(-20, HORIZON, PW + 40, PH - HORIZON + 20), a)
	_checker(0.0, b)
	# Brume à l'horizon, sol plus sombre devant.
	draw_polygon(PackedVector2Array([Vector2(-20, HORIZON - 1), Vector2(PW + 20, HORIZON - 1), Vector2(PW + 20, HORIZON + 90), Vector2(-20, HORIZON + 90)]), PackedColorArray([haze, haze, Color(haze, 0), Color(haze, 0)]))
	draw_polygon(PackedVector2Array([Vector2(-20, 420), Vector2(PW + 20, 420), Vector2(PW + 20, PH + 20), Vector2(-20, PH + 20)]), PackedColorArray([Color(0.05, 0.1, 0.3, 0), Color(0.05, 0.1, 0.3, 0), Color(0.05, 0.1, 0.3, 0.4), Color(0.05, 0.1, 0.3, 0.4)]))

func _fade(z: float) -> Color:
	return Color(1, 1, 1, clampf((FAR + 0.3 - z) / 2.5, 0, 1) * clampf((z + 0.8) * 4.0, 0.0, 1.0))

## Barre en travers de toute la piste, entre deux hauteurs.
func _bar(z: float, y0: float, y1: float, face: Color, trim: Color) -> void:
	var s := scale_at(z)
	var k := _fade(z).a
	for i in range(-5, 5):
		var a := project(i * 130, y1, z) + fx.offset
		var b := project(i * 130 + 130, y0, z) + fx.offset
		draw_rect(Rect2(a, b - a).grow(4.0 * s), Color(INK, k))
		draw_rect(Rect2(a, b - a), Color(face.darkened(0.12 * (absi(i) % 2)), k))
		draw_rect(Rect2(a, Vector2(b.x - a.x, (b.y - a.y) * 0.2)), Color(trim, k))

func _draw_prop(p: Dictionary) -> void:
	var s := scale_at(p.z)
	match p.kind:
		"low":
			_bar(p.z, 0, LOW * 0.75, Color("3a8a4a"), Color("7ad06a"))
			for i in range(-4, 5):
				_spr("bush.png", project(i * 145, LOW * 0.45, p.z), Vector2(150, LOW * 1.1) * s, _fade(p.z))
			return
		"high":
			for k in [-1, 1]:
				var foot := project(k * 560, 0, p.z) + fx.offset
				draw_rect(Rect2(foot - Vector2(28 * s, 420 * s), Vector2(56, 420) * s), Color(Color("8a5a3a"), _fade(p.z).a))
			_bar(p.z, HIGH, HIGH + 210, Color("b0703e"), Color("e0a060"))
			return
		"stal":
			var tip := project(p.x, STAL, p.z) + fx.offset
			var top := project(p.x, ROOF, p.z) + fx.offset
			var a := _fade(p.z).a
			_shadow(p.x, p.z, 44)
			for q in [[62.0, 8.0, INK], [56.0, 0.0, Color("8a70a8")]]:
				draw_colored_polygon(PackedVector2Array([top - Vector2(q[0] * s, 0), top + Vector2(q[0] * s, 0), tip + Vector2(0, q[1] * s)]), Color(q[2], a))
			draw_colored_polygon(PackedVector2Array([top - Vector2(46 * s, 0), top - Vector2(12 * s, 0), tip]), Color(Color("b898d0"), a))
			return
	if p.skin == "geyser":
		_shadow(p.x, p.z, 60)
		var foot := project(p.x, 0, p.z) + fx.offset
		for i in 9:
			var y := 340.0 * i / 8.0
			var w := (52.0 - i * 2.5 + 7.0 * sin(t * 14.0 + i * 1.3)) * s
			draw_circle(foot - Vector2(sin(t * 9.0 + i) * 6.0 * s, y * s), w, Color([Color("d8321e"), Color("ff7a1e")][i % 2], _fade(p.z).a))
		for i in 8:
			draw_circle(foot - Vector2(sin(t * 9.0 + i) * 6.0 * s, (i * 42 + fmod(t * 300.0, 42.0)) * s), 24.0 * s, Color(Color("ffe08a"), _fade(p.z).a))
		return
	var tex := Sprites.tex(ART + p.skin + ".png")
	var size := tex.get_size()
	# Même zone de choc pour tous : tronc haut de 340, ou rocher bas.
	var h: float = 400.0 if p.kind == "tree" else 120.0
	if p.skin == "mushroom_red":
		h = 900.0  # le champignon n'occupe que le bas de son image
	_shadow(p.x, p.z, 60)
	_spr(p.skin + ".png", project(p.x, 0, p.z), Vector2(size.x / size.y * h, h) * s, _fade(p.z), true)

func _shadow(x: float, z: float, r: float) -> void:
	draw_set_transform(project(x, 0, z) + fx.offset, 0.0, Vector2(1, 0.3) * scale_at(z))
	draw_circle(Vector2.ZERO, r, Color(0, 0.05, 0.15, 0.3))
	draw_set_transform(Vector2.ZERO)

func _items() -> Array:
	var items: Array = []
	for p in props:
		items.append([p.z, "prop", p])
	for e in foes:
		items.append([e.z, "foe", e])
	for s in shots:
		items.append([s.p.z, "shot", s])
	for b in bosses:
		items.append([b.z, "boss", b])
	for r in rings:
		items.append([r.z, "ring", r])
	for s in stars:
		items.append([s.z, "star", s])
	items.append([0.0, "hero", null])
	items.sort_custom(func(a, b): return a[0] > b[0])
	return items

func _draw() -> void:
	_sky()
	_floor()
	# Tout ce qui a une profondeur est dessiné du plus loin au plus proche.
	for it in _items():
		var o = it[2]
		match it[1]:
			"prop":
				_draw_prop(o)
			"ring":
				_shadow(o.x, o.z, 50)
				var p := project(o.x, o.y, o.z) + fx.offset
				var r := (RING_R + 14.0) * scale_at(o.z)
				draw_arc(p, r, 0, TAU, 40, INK, r * 0.28, true)
				draw_arc(p, r, 0, TAU, 40, Color("ffd04a"), r * 0.18, true)
				draw_arc(p, r, t * 4.0, t * 4.0 + 1.2, 12, Color("fff6c0"), r * 0.1, true)
			"star":
				_shadow(o.x, o.z, 30)
				var p := project(o.x, o.y, o.z) + fx.offset
				for q in [[62.0, INK], [50.0, Color("ffe04a")], [26.0, Color("fff6c0")]]:
					var pts := PackedVector2Array()
					for i in 10:
						pts.append(p + Vector2.from_angle(-PI / 2 + i * PI / 5 + sin(t * 4.0) * 0.3) * q[0] * (1.0 if i % 2 == 0 else 0.48) * scale_at(o.z))
					draw_colored_polygon(pts, q[1])
			"foe":
				_shadow(o.x, o.z, 40)
				var s := scale_at(o.z) * (150.0 if not o.has("child") else 105.0)
				var flap := fmod(t + o.i, 0.16) < 0.08
				if o.rush:
					_spr("fish_purple_up.png" if flap else "fish_purple_down.png", project(o.x, o.y, o.z), Vector2(s, s) * 0.95, _fade(o.z), false, sin(t * 6.0 + o.i) * 0.3)
				else:
					_spr("bee_a.png" if flap else "bee_b.png", project(o.x, o.y, o.z), Vector2(s if o.x > hero.x else -s, s), _fade(o.z))
			"boss":
				_draw_boss(o)
			"shot":
				_shadow(o.p.x, o.p.z, 20)
			"hero":
				_shadow(hero.x, 0, 34)
				if invuln <= 0.0 or fmod(invuln, 0.2) < 0.12 or hits <= 0:
					var feet := project(hero.x, hero.y, 0) + fx.offset
					man.pos = feet - Vector2(0, 44)
					man.draw_on(self, Color("f4f6ff"), 7.0)
					var g := man.pos + Vector2(12, -24)
					draw_line(g + Vector2(-2, 4), g + Vector2(7, -34), INK, 16.0)
					draw_line(g + Vector2(-1, 1), g + Vector2(6, -31), Color("e05a4a"), 10.0)
					draw_line(g + Vector2(1, -2), g + Vector2(5, -26), Color("ffb090"), 3.0)

func _draw_glow() -> void:
	if star_t > 0.0 and hits > 0 and (star_t > 1.2 or fmod(star_t, 0.2) < 0.12):
		var p := project(hero.x, hero.y + 50, 0)
		_spr("star_07.png", p, Vector2(260, 260), Color.from_hsv(fmod(t, 1.0), 0.6, 1.0), false, t * 6.0, glow)
		_spr("glow.png", p, Vector2(200, 200), Color(1.0, 0.85, 0.3), false, 0.0, glow)
	for s in shots:
		var k: float = scale_at(s.p.z) * 100.0
		var p := project(s.p.x, s.p.y, s.p.z)
		_spr("light_01.png", p, Vector2(k, k) * 1.2, Color(1.0, 0.3, 0.1), false, t * 8.0, glow)
		_spr("fire_01.png", p, Vector2(k, k) * 0.9, Color(1.0, 0.8, 0.3), false, -t * 6.0, glow)
	for b in bolts:
		var k: float = scale_at(b.z) * (95.0 if rules.gun != "ball" else 250.0)
		var p := project(b.x, b.y, b.z)
		_spr("glow.png", p, Vector2(k, k), Color(0.2, 0.8, 1.0), false, 0.0, glow)
		_spr("star_07.png", p, Vector2(k, k) * 0.8, Color(0.9, 1.0, 1.0), false, t * 10.0, glow)
	if fire_cd > 0.09 and hits > 0:
		_spr("star_07.png", project(hero.x, hero.y, 0) + Vector2(20, -106), Vector2(80, 80), Color(0.6, 0.9, 1.0), false, t * 20.0, glow)
	for b in blasts:
		var q: float = b.t / 0.4
		var w: float = 190.0 * b.s * (0.5 + q)
		_spr("fire_01.png", b.p, Vector2(w, w), Color(1.0, 0.7 - q * 0.4, 0.3, 1.0 - q), false, b.s * 7.0, glow)

func _draw_over() -> void:
	if rules.field == "wind" and gust_t < 1.7:
		var soft := 0.25 if gust_t > 1.0 else 0.6
		for i in 34:
			var q := Vector2(fposmod(i * 197.0 + t * gust_way * (500.0 if gust_t > 1.0 else 1500.0), PW + 200) - 100, fposmod(i * 83.0, PH))
			over.draw_line(q, q - Vector2(gust_way * 90, 0), Color(1, 1, 1, soft), 3.0)
		if gust_t > 1.0:
			UiTheme.text(over, Vector2(480, 130), ">>>" if gust_way > 0 else "<<<", 34, Color(1, 1, 1, 0.9), 0)
	if rules.gun == "heat" and hits > 0:
		var p := project(hero.x, hero.y, 0) + Vector2(-34, 12)
		UiTheme.bar(over, Rect2(p, Vector2(68, 7)), heat, Color("ff4a3a") if jammed or heat > 0.7 else Color("ffd04a"))
	fx.draw(over)
	for i in hits:
		_spr("heart.png", Vector2(28 + i * 36, 24), Vector2(58, 58), Color.WHITE, false, 0.0, over)
	if rules.goal == "rings":
		UiTheme.bar(over, Rect2(300, 16, 360, 12), got / float(RINGS), Color("ffd04a"))
		UiTheme.text(over, Vector2(480, 54), ("ANNEAUX %d/%d" if SaveSystem.lang == "fr" else "RINGS %d/%d") % [got, RINGS], 14, Color("ffe9a0"), 0)
	elif bosses.is_empty():
		UiTheme.bar(over, Rect2(300, 16, 360, 12), dist / target_dist if not finished else 1.0, Color("7affd0"))
	else:
		for i in bosses.size():
			UiTheme.bar(over, Rect2(300 + i * 190, 16, 360 if rules.goal != "twins" else 170, 14), bosses[i].hp / float(boss_max), Color("ff5a5a"))
		UiTheme.text(over, Vector2(480, 54), "DRAGON" if rules.goal != "chase" else "DRAGON %d/3" % met, 14, Color("ffd0a0"), 0)

func _draw_boss(o: Dictionary) -> void:
	for i in range(8, -1, -1):
		# Le corps suit la tête avec du retard.
		var bt: float = o.t - i * 0.17
		var z: float = o.z + i * 0.38
		var bx := sin(bt * 0.9) * 300.0 if i > 0 else float(o.x)
		var by := 170.0 + sin(bt * 1.7) * 90.0 if i > 0 else float(o.y)
		var p := project(bx, by, z) + fx.offset
		var s := scale_at(z)
		var r: float = (92.0 - i * 7.5) * s
		var c := Color.WHITE if o.flash > 0.0 else (Color("ef5a6a") if i % 2 == 0 else Color("f58a5a"))
		_shadow(bx, z, 80.0 - i * 6)
		# Crête.
		draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.4, -r * 0.8), p + Vector2(0, -r * 1.55), p + Vector2(r * 0.4, -r * 0.8)]), INK)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.27, -r * 0.8), p + Vector2(0, -r * 1.38), p + Vector2(r * 0.27, -r * 0.8)]), Color("ffd45a"))
		draw_circle(p, r + 5.0 * s + 1.0, INK)
		draw_circle(p, r, c.darkened(0.2))
		draw_circle(p - Vector2(0, r * 0.1), r * 0.88, c)
		draw_circle(p + Vector2(0, r * 0.34), r * 0.6, Color("ffe6b0") if o.flash <= 0.0 else Color.WHITE)
		draw_circle(p + Vector2(-r * 0.35, -r * 0.5), r * 0.17, Color(1, 1, 1, 0.5))
		if i == 1:
			# Ailes qui battent.
			var f := sin(t * 7.0) * 0.5
			for k in [-1, 1]:
				var tip := p + Vector2(k * r * 2.9, -r * (1.2 + f))
				var wing := PackedVector2Array([p + Vector2(k * r * 0.7, -r * 0.4), tip, p + Vector2(k * r * 2.2, -r * 0.1 * (1 + f)), p + Vector2(k * r * 1.7, r * 0.35), p + Vector2(k * r * 0.8, r * 0.25)])
				draw_colored_polygon(wing, Color("a03a8a"))
				wing.append(wing[0])
				draw_polyline(wing, INK, 5.0 * s + 1.5, true)
				draw_line(wing[0], wing[2], INK, 3.0 * s + 1.0, true)
		if i == 0:
			for k in [-1, 1]:
				var horn := PackedVector2Array([p + Vector2(k * 40, -66) * s, p + Vector2(k * 104, -158) * s, p + Vector2(k * 78, -44) * s])
				draw_colored_polygon(horn, Color("fff0c0"))
				horn.append(horn[0])
				draw_polyline(horn, INK, 6.0 * s, true)
				var eye := p + Vector2(k * 36, -24) * s
				draw_circle(eye, 25 * s, INK)
				draw_circle(eye, 20 * s, Color("fff6a0"))
				draw_circle(eye + Vector2(-k * 5, 4) * s, 10 * s, INK)
				draw_line(eye + Vector2(-k * 28, -8) * s, eye + Vector2(k * 24, -28) * s, INK, 9 * s, true)
			var open: float = 26.0 + 22.0 * clampf(1.0 - o.cd * 2.0, 0, 1)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-50, 24) * s, p + Vector2(50, 24) * s, p + Vector2(28, 30 + open) * s, p + Vector2(-28, 30 + open) * s]), Color("5a1020"))
			for k in 5:
				var x := -40.0 + k * 20.0
				draw_colored_polygon(PackedVector2Array([p + Vector2(x - 9, 24) * s, p + Vector2(x + 9, 24) * s, p + Vector2(x, 42) * s]), Color.WHITE)
			for k in [-1, 1]:
				draw_circle(p + Vector2(k * 13, 8) * s, 5 * s, INK)
