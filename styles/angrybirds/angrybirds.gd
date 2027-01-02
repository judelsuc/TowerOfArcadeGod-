extends StyleBase
## Lance-pierre en vraie physique (RigidBody2D). On tend l'élastique au doigt, les tours s'écroulent sur les cochons.
## La variation choisit le pouvoir des oiseaux, l'air, les matériaux et la cible.

const INFO := {
	"title": "Piafs en Colère Noire",
	"title_en": "Grumpy Feathers",
	"fr": "Glisser : tendre l'élastique vers l'arrière, relâcher pour tirer",
	"en": "Drag: pull the slingshot back, release to shoot",
	"goal_fr": "Élimine les cochons avant de manquer d'oiseaux. Trois forteresses à raser !",
	"goal_en": "Get rid of the pigs before you run out of birds. Three forts to flatten!",
}
const RULES := {
	"bird": [["plain", "", ""], ["dash", "touche en vol : piqué éclair", "tap in flight: lightning dash"], ["split", "touche en vol : il se divise en 3", "tap in flight: splits in 3"], ["bomb", "touche en vol : il explose", "tap in flight: it explodes"]],
	"air": [["calm", "", ""], ["moon", "gravité lunaire", "moon gravity"], ["wind", "vent changeant", "shifting wind"]],
	"build": [["mixed", "", ""], ["glass", "palais de verre", "glass palaces"], ["stone", "forteresses de pierre", "stone forts"], ["tnt", "caisses explosives", "explosive crates"]],
	"aim": [["all", "", ""], ["king", "seul le roi compte : 2 coups", "only the king counts: 2 hits"], ["chick", "épargne le poussin", "spare the chick"]],
}
const WIND := 190.0
const BLAST_R := 100.0
const FORTS := 3
const KING_HITS := 2
const KING_REST := 0.8        # répit du roi après un coup
const PW := 960.0
const PH := 540.0
const GROUND := 480.0
const SLING := Vector2(165, 365)
const MAX_PULL := 110.0
const POWER := 8.0           # vitesse par pixel d'étirement
const GRAVITY_SCALE := 0.7
const G := 980.0 * GRAVITY_SCALE
const MATERIALS := {
	"wood": {"density": 1.0, "hp": 340.0},
	"glass": {"density": 0.7, "hp": 140.0},
	"stone": {"density": 2.0, "hp": 750.0},
	"tnt": {"density": 0.9, "hp": 150.0},
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var blocks: Array = []       # {body, size, mat, hp, v}
var pigs: Array = []         # {body, r, hp, v}
var bird: RigidBody2D = null
var bird_v := Vector2.ZERO      # vitesse juste avant un choc
var bird_t := 0.0
var shots := 5
var dragging := false
var press := Vector2.ZERO
var pull := Vector2.ZERO
var trail: Array = []
var bits: Array = []
var fx := Fx.new()
var clock := 0.0
var round_time := 90.0
var end_t := 0.0

var rules: Dictionary = {}
var grav := G
var wind := 0.0
var used := false             # pouvoir déjà utilisé par l'oiseau en vol
var kids: Array = []          # petits de la division : {body, v, t}
var blasts: Array = []        # explosions à traiter après les dégâts : {at, r}
var fort := 1
var born := -9.0              # date de pose : les murs se tassent sans s'abîmer
var clear_t := 0.0             # pause avant la forteresse suivante
var king := {}
var chick := {}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1212
	palette = data.params.get("palette", {})
	shots = data.params.get("ab_shots", 5)
	round_time = data.params.get("ab_time", 90.0) * 1.35
	rules = data.params.rules
	if rules.air == "moon":
		grav = G * 0.45
	elif rules.air == "wind":
		wind = WIND * (1.0 if rng.randf() < 0.5 else -1.0)
	var ground := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = WorldBoundaryShape2D.new()
	ground.add_child(shape)
	ground.position = Vector2(0, GROUND)
	ground.physics_material_override = _material()
	add_child(ground)
	_build_level()

func _material() -> PhysicsMaterial:
	var m := PhysicsMaterial.new()
	m.friction = 0.85
	m.bounce = 0.08
	return m

func _body(pos: Vector2, shape: Shape2D, mass: float) -> RigidBody2D:
	var b := RigidBody2D.new()
	var c := CollisionShape2D.new()
	c.shape = shape
	b.add_child(c)
	b.mass = mass
	b.gravity_scale = grav / 980.0
	b.physics_material_override = _material()
	b.position = pos
	add_child(b)
	return b

func _block(x: float, bottom: float, w: float, h: float, mat: String) -> void:
	var s := RectangleShape2D.new()
	s.size = Vector2(w, h)
	var b := _body(Vector2(x, bottom - h / 2), s, w * h / 1000.0 * MATERIALS[mat].density)
	b.sleeping = true
	blocks.append({"body": b, "size": Vector2(w, h), "mat": mat, "hp": MATERIALS[mat].hp, "v": Vector2.ZERO})

func _pig(x: float, bottom: float, r := 17.0) -> void:
	var s := CircleShape2D.new()
	s.radius = r
	var b := _body(Vector2(x, bottom - r), s, 1.4)
	b.angular_damp = 4.0
	b.sleeping = true
	pigs.append({"body": b, "r": r, "hp": 100.0, "v": Vector2.ZERO})

## Deux ou trois constructions posées au sol ; chaque étage est un portique stable.
func _build_level() -> void:
	var mats: Array = {"glass": ["glass", "glass", "glass", "wood"], "stone": ["wood", "stone", "stone", "stone"]}.get(rules.build, ["wood", "wood", "glass", "stone"])
	var n := 2 if rng.randf() < 0.4 else 3
	var spots := [600.0, 800.0] if n == 2 else [520.0, 680.0, 850.0]
	for i in n:
		var x: float = spots[i] + rng.randf_range(-18, 18)
		var floors := rng.randi_range(1, 3) if n == 2 else rng.randi_range(1, 2)
		var y := GROUND
		var w := 112.0
		for f in floors:
			var mat: String = mats[rng.randi_range(0, 3)] if f == 0 else mats[rng.randi_range(0, 2)]
			var h := rng.randf_range(54, 72)
			_block(x - w / 2 + 11, y, 20, h, mat)
			_block(x + w / 2 - 11, y, 20, h, mat if rules.build != "tnt" or f > 0 else "tnt")
			if f == 0 or rng.randf() < 0.4:
				_pig(x, y)
			_block(x, y - h, w + 10, 20, "wood")
			y -= h + 20
			w -= 14.0
		if rng.randf() < 0.35:
			_pig(x, y, 14.0)
	var left := shots
	shots = maxi(shots, pigs.size() + 2) + (1 if rules.bird == "plain" else 0) if fort == 1 else shots + pigs.size() + 1
	match rules.aim:
		"king":
			king = pigs[-1]
			king.hearts = KING_HITS
			king.rest = 0.0
			shots = 6 if fort == 1 else left + 4
		"chick":
			_pig(spots[0] - 105.0, GROUND, 13.0)
			chick = pigs.pop_back()
			chick.hp = 400.0
			shots += 1 if fort == 1 else 0
	if rules.build == "stone":
		shots += 1

## Forteresse rasée : on déblaie et la suivante sort de terre.
func _next_fort() -> void:
	born = clock
	for l in _all() + [kids]:
		for o in l:
			fx.puff(o.body.position, Color(0.9, 0.85, 0.75, 0.7), 4)
			o.body.queue_free()
	blocks.clear()
	pigs.clear()
	kids.clear()
	blasts.clear()
	king = {}
	chick = {}
	fort += 1
	clear_t = 0.0
	end_t = 0.0
	trail.clear()
	_build_level()
	fx.popup(Vector2(PW / 2, 150), "FORTERESSE %d/%d" % [fort, FORTS] if SaveSystem.lang == "fr" else "FORT %d/%d" % [fort, FORTS], Color("ffe066"), 30)
	Sfx.play("ok")

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if bird != null:
				_power()
			elif shots > 0 and clear_t <= 0.0:
				dragging = true
				press = event.position
				pull = Vector2.ZERO
		elif dragging:
			dragging = false
			if pull.length() > 25.0:
				_launch()
			pull = Vector2.ZERO
	elif event is InputEventMouseMotion and dragging:
		pull = (press - event.position).limit_length(MAX_PULL)

func _launch() -> void:
	var s := CircleShape2D.new()
	s.radius = 13.0
	bird = _body(SLING - pull, s, 5.0)
	bird.continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	bird.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	bird.angular_damp = 1.5
	bird.linear_velocity = pull * POWER
	bird.contact_monitor = true
	bird.max_contacts_reported = 4
	bird.body_entered.connect(_on_bird_hit.bind(bird))
	bird_v = bird.linear_velocity
	used = rules.bird == "plain"
	bird_t = 0.0
	Sfx.play("swish", 0.7, 6.0)
	shots -= 1
	trail.clear()

## Pouvoir en plein vol, une fois par oiseau.
func _power() -> void:
	if used or bird_t < 0.08:
		return
	used = true
	match rules.bird:
		"dash":
			bird.linear_velocity = bird.linear_velocity.normalized() * 1350.0
			Sfx.play("swish", 1.4, 4.0)
			fx.ring(bird.position, Color("ffe066"), 44.0)
		"split":
			Sfx.play("pluck", 1.3)
			fx.ring(bird.position, Color("80d0ff"), 44.0)
			for a in [-0.2, 0.2]:
				var s := CircleShape2D.new()
				s.radius = 11.0
				var v: Vector2 = bird.linear_velocity.rotated(a)
				var b := _body(bird.position + Vector2(0, signf(a) * 26.0), s, 4.0)
				b.linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
				b.linear_velocity = v
				b.contact_monitor = true
				b.max_contacts_reported = 4
				b.body_entered.connect(_on_bird_hit.bind(b))
				kids.append({"body": b, "v": v, "t": 0.0})
		"bomb":
			blasts.append({"at": bird.position, "r": BLAST_R * 1.15})
			_land()

## L'oiseau a fini son vol ; le vent tourne pour le suivant.
func _land() -> void:
	bird.queue_free()
	bird = null
	if rules.air == "wind":
		wind = WIND * rng.randf_range(0.4, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		Sfx.play("swish", 0.5)

func _all() -> Array:
	return [blocks, pigs, [] if chick.is_empty() else [chick]]

## Une explosion abîme, pousse et fait sauter les autres caisses.
func _explode(at: Vector2, r: float) -> void:
	fx.boom(at, r / 50.0)
	fx.shake(11.0)
	Sfx.play("boom")
	for l in _all():
		for o in l:
			var d: Vector2 = o.body.position - at
			if d.length() < r:
				var k := 1.0 - d.length() / r
				_wound(o, 160.0 + 520.0 * k)
				o.body.sleeping = false
				o.body.apply_central_impulse((d.normalized() + Vector2(0, -0.35)) * 420.0 * k * o.body.mass)

## Le roi perd une couronne à la fois ; les autres perdent leurs points de vie.
func _wound(o: Dictionary, n: float) -> void:
	if not o.has("hearts"):
		o.hp -= n
	elif o.rest <= 0.0 and n > 60.0:
		o.rest = KING_REST
		o.hearts -= 1
		fx.popup(o.body.position - Vector2(0, 40), "%d/2" % (KING_HITS - o.hearts), Color("ffe066"), 24)
		fx.ring(o.body.position, Color("ffe066"), 46.0)
		Sfx.play("hurt", 1.3)
		if o.hearts <= 0:
			o.hp = 0.0

func _family(delta: float) -> void:
	if rules.air == "wind":
		if bird != null:
			bird.apply_central_force(Vector2(wind * bird.mass, 0))
		for k in kids:
			k.body.apply_central_force(Vector2(wind * k.body.mass, 0))
	for k in kids:
		k.v = k.body.linear_velocity
		k.t += delta
		if k.t > 4.0 or (k.t > 0.8 and k.v.length() < 25.0) or absf(k.body.position.x - PW / 2) > PW / 2 + 60.0:
			fx.puff(k.body.position, Color(1, 1, 1, 0.8), 6)
			k.body.queue_free()
			k.gone = true
	kids = kids.filter(func(k: Dictionary) -> bool: return not k.has("gone"))
	if not king.is_empty():
		king.rest = maxf(0.0, king.rest - delta)
	if not chick.is_empty():
		_damage([chick], delta)
	var now := blasts
	blasts = []
	for b in now:
		_explode(b.at, b.r)

func _physics_process(delta: float) -> void:
	queue_redraw()
	for b in bits:
		b.vel.y += 700.0 * delta
		b.pos += b.vel * delta
		b.rot += b.spin * delta
		b.t -= delta
	bits = bits.filter(func(b): return b.t > 0.0)
	clock += delta
	fx.update(delta)
	if finished:
		return
	round_time -= delta
	_damage(blocks, delta)
	_damage(pigs, delta)
	_family(delta)
	if bird != null:
		bird_v = bird.linear_velocity
		bird_t += delta
		if fmod(bird_t, 0.05) < delta and trail.size() < 80:
			trail.append(bird.position)
		# l'oiseau disparaît quand il s'arrête, sort ou traîne trop
		if (bird_t > 1.0 and bird.linear_velocity.length() < 25.0) or bird_t > 4.5 or bird.position.x > PW + 60.0 or bird.position.x < -60.0:
			fx.puff(bird.position, Color(1, 1, 1, 0.8), 10)
			_land()
	if not chick.is_empty() and chick.hp <= 0.0:
		chick = {}
		_end(false)
	elif pigs.is_empty() or (not king.is_empty() and king.hp <= 0.0):
		if fort >= FORTS:
			_end(true)
			return
		clear_t += delta
		dragging = false
		pull = Vector2.ZERO
		if clear_t > 1.0 and bird == null and not dragging:
			_next_fort()
	elif round_time <= 0.0:
		_end(false)
	elif shots <= 0 and bird == null:
		end_t += delta
		if end_t > 2.5:
			_end(false)

## L'oiseau abîme directement ce qu'il touche ; s'il casse un bloc, il garde une partie de son élan.
func _on_bird_hit(node: Node, who: RigidBody2D) -> void:
	var v := bird_v if who == bird else Vector2.ZERO
	for k in kids:
		if k.body == who:
			v = k.v
	var speed := v.length()
	if speed < 90.0:
		return
	for l in _all():
		for o in l:
			if o.body == node:
				_wound(o, speed * 0.7)
				fx.burst(who.position, Color("fff2c0"), 8, 160.0)
				if o.hp <= 0.0:
					who.set_deferred("linear_velocity", v * 0.6)
					if who == bird:
						bird_v = v * 0.6

## Un changement brusque de vitesse est un choc : il abîme les blocs et les cochons.
func _damage(list: Array, delta: float) -> void:
	for o in list:
		var b: RigidBody2D = o.body
		var shock: float = (b.linear_velocity - o.v - Vector2(0, grav) * delta).length()
		o.v = b.linear_velocity
		if shock > (55.0 if o.has("r") else 100.0):
			if clock - born > 0.5:
				_wound(o, shock)
			if shock > 260.0:
				fx.shake(3.0)
				fx.puff(b.position, Color(0.9, 0.85, 0.75, 0.5), 3)
		if b.position.x > PW + 40.0 or b.position.x < -40.0:
			o.hp = 0.0
		if o.hp <= 0.0:
			if o.has("r"):
				GameManager.add_score(50)
				fx.popup(b.position - Vector2(20, 24), "+50", Color("aaff66"), 18)
				fx.puff(b.position, Color(1, 1, 1, 0.8), 12)
				Sfx.play("chop")
				fx.burst(b.position, Color("f0a0ec"), 12)
				fx.shake(5.0)
			else:
				GameManager.add_score(5)
				if o.mat == "tnt":
					blasts.append({"at": b.position, "r": BLAST_R})
				_debris(b.position, o.mat if o.mat != "tnt" else "wood", 6)
				fx.puff(b.position, Color(0.9, 0.85, 0.75, 0.6), 5)
				# ce qui reposait dessus doit se réveiller
				for l in [blocks, pigs]:
					for q in l:
						q.body.sleeping = false
			b.queue_free()
	for i in range(list.size() - 1, -1, -1):
		if list[i].hp <= 0.0:
			list.remove_at(i)

func _debris(p: Vector2, mat: String, n: int) -> void:
	for i in n:
		bits.append({"pos": p, "vel": Vector2(rng.randf_range(-200, 200), rng.randf_range(-260, 0)), "t": rng.randf_range(0.5, 1.0), "mat": mat, "rot": rng.randf() * TAU, "spin": rng.randf_range(-9, 9)})

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(150 + shots * 40)
		level_won.emit()
	else:
		level_lost.emit()

func _tex(name: String) -> Texture2D:
	return Sprites.tex("res://assets/sprites/angrybirds/%s.png" % name)

func _draw() -> void:
	draw_set_transform(fx.offset)
	draw_texture_rect_region(_tex("background"), Rect2(-10, -10, PW + 20, PH + 20), Rect2(0, 210, 1024, 580))
	for i in range(-1, 14):
		draw_texture_rect(_tex("ground"), Rect2(i * 70, GROUND - 6, 70, 70), false)
	for q in [[60, "bush"], [330, "rock"], [380, "bush"], [930, "bush"]]:
		draw_texture_rect(_tex(q[1]), Rect2(q[0] - 24, GROUND - 48, 50, 50), false)
	for i in trail.size():
		draw_circle(trail[i], 3.5 if i % 3 else 5.0, Color(1, 1, 1, 0.8))
	for o in blocks:
		draw_set_transform(o.body.position + fx.offset, o.body.rotation + (PI / 2 if o.size.y > o.size.x else 0.0))
		var size := Vector2(maxf(o.size.x, o.size.y), minf(o.size.x, o.size.y))
		if o.mat == "tnt":
			draw_rect(Rect2(-size / 2, size), Color("1a1626"))
			draw_rect(Rect2(-size / 2, size).grow(-2.0), Color("e03a2a"))
			draw_rect(Rect2(Vector2(-size.x * 0.28, -size.y / 2 + 2), Vector2(size.x * 0.56, size.y - 4)), Color("ffe8a0"))
			draw_string(UiTheme.font(), Vector2(-size.x / 2, 5), "TNT", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color("1a1626"))
			continue
		draw_texture_rect(_tex(o.mat + ("_broken" if o.hp < MATERIALS[o.mat].hp * 0.65 else "")), Rect2(-size / 2, size), false)
	for o in pigs:
		var hurt: bool = o.hp < 70.0
		draw_set_transform(o.body.position + fx.offset, o.body.rotation)
		var r: float = o.r * 1.12
		draw_texture_rect(_tex("pig"), Rect2(-r * 1.1, -r, r * 2.2, r * 2), false, (Color.WHITE if not hurt else Color("d9a0a0")) if king.is_empty() or o == king else Color(0.75, 0.75, 0.8, 0.8))
		if o.has("hearts"):
			var c := PackedVector2Array([Vector2(-14, -r + 4), Vector2(-16, -r - 14), Vector2(-7, -r - 5), Vector2(0, -r - 18), Vector2(7, -r - 5), Vector2(16, -r - 14), Vector2(14, -r + 4)])
			draw_colored_polygon(c, Color("ffd52e") if o.rest <= 0.0 else Color("fff6c0"))
			draw_polyline(c, Color("6a4a00"), 2.0, true)
	if not chick.is_empty():
		_draw_chick(chick.body.position, chick.body.rotation)
	draw_set_transform(fx.offset)
	_draw_sling()
	for i in maxi(0, shots - (1 if bird == null else 0)):
		var hop := maxf(0.0, sin(clock * 4.0 + i * 1.7)) * 5.0
		_draw_bird(Vector2(108 - i * 27, GROUND - 13 - hop), 0.8, 0.0)
	if bird != null:
		_draw_bird(bird.position, 1.0, bird.rotation)
		if not used:
			draw_arc(bird.position, 22.0 + sin(clock * 12.0) * 2.0, 0, TAU, 24, Color(1, 0.95, 0.5, 0.9), 3.0, true)
	for k in kids:
		_draw_bird(k.body.position, 0.8, k.body.rotation)
	for b in bits:
		draw_set_transform(b.pos + fx.offset, b.rot, Vector2(0.28, 0.28))
		draw_texture(_tex("debris_" + b.mat), Vector2(-30, -28))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	_draw_wind()
	var fr := SaveSystem.lang == "fr"
	draw_texture_rect(_tex("pig"), Rect2(18, 12, 36, 32), false)
	UiTheme.text(self, Vector2(60, 38), "x%d" % pigs.size() if king.is_empty() else "%d/2" % (KING_HITS - king.hearts), 18)
	draw_texture_rect(_tex("bird"), Rect2(130, 11, 34, 34), false)
	UiTheme.text(self, Vector2(170, 38), "x%d" % shots, 18)
	UiTheme.text(self, Vector2(250, 38), "%d/%d" % [fort, FORTS], 18, Color("ffe066"))
	UiTheme.text(self, Vector2(PW - 20, 38), "%d s" % ceili(maxf(0.0, round_time)), 18, Color.WHITE, 1)
	if clock < 4.0 and trail.is_empty() and not dragging and shots > 0 and bird == null:
		UiTheme.text(self, Vector2(200, 300), "< tire et relâche" if fr else "< pull and release", 14, Color("fff2a0"))

func _draw_sling() -> void:
	var dark := Color("4a2c14")
	var wood := Color("8a5a2b")
	var at := SLING - pull
	var fork := Vector2(SLING.x + 6, SLING.y + 36)
	var band := Color("3a1a12")
	for w in [[dark, 5.0], [wood, 0.0]]:
		draw_line(Vector2(fork.x, GROUND + 4), fork, w[0], 14.0 + w[1])
		draw_line(fork, SLING + Vector2(24, -8), w[0], 10.0 + w[1])
	if bird == null and shots > 0:
		draw_line(SLING + Vector2(23, -4), at + Vector2(-8, 3), band, 7.0)
		_draw_bird(at, 1.0, 0.0)
		draw_line(SLING + Vector2(-12, -4), at + Vector2(-10, 3), band, 7.0)
		draw_circle(at + Vector2(-12, 3), 7.0, band)
	for w in [[dark, 5.0], [wood.lightened(0.15), 0.0]]:
		draw_line(fork, SLING + Vector2(-13, -8), w[0], 10.0 + w[1])
	draw_line(fork + Vector2(-3, 6), Vector2(fork.x - 3, GROUND - 4), wood.lightened(0.3), 3.0)
	for i in 3:
		draw_line(SLING + Vector2(-17, -5 + i * 4), SLING + Vector2(-8, -3 + i * 4), band, 3.0)
	if dragging and pull.length() > 25.0:
		# début de la trajectoire, pour viser
		for i in range(1, 13):
			var t := i * 0.055
			draw_circle(at + pull * POWER * t + Vector2(wind, grav) * 0.5 * t * t, 6.0 - i * 0.3, Color(1, 1, 1, 0.95))

func _draw_bird(p: Vector2, s: float, rot: float) -> void:
	draw_set_transform(p + fx.offset, rot, Vector2(s, s))
	draw_texture_rect(_tex("bird"), Rect2(-16, -16, 32, 32), false, {"dash": Color(1.3, 1.25, 0.5), "split": Color(0.6, 0.9, 1.5), "bomb": Color(0.45, 0.42, 0.5)}.get(rules.bird, Color.WHITE))
	draw_set_transform(fx.offset)

func _draw_chick(p: Vector2, rot: float) -> void:
	draw_circle(p, 25.0, Color(1, 1, 0.5, 0.25 + 0.1 * sin(clock * 5.0)))
	draw_set_transform(p + fx.offset, rot)
	draw_circle(Vector2.ZERO, 15.0, Color("6a4a00"))
	draw_circle(Vector2.ZERO, 13.0, Color("ffe83a"))
	draw_colored_polygon(PackedVector2Array([Vector2(10, -2), Vector2(20, 2), Vector2(10, 5)]), Color("ff8a1e"))
	draw_circle(Vector2(5, -5), 3.0, Color("1a1626"))
	draw_circle(Vector2(-6, 3), 5.0, Color("ffc81e"))
	draw_set_transform(fx.offset)

func _draw_wind() -> void:
	if wind == 0.0:
		return
	var d := signf(wind)
	var k := absf(wind) / WIND
	for i in 10:
		var q := Vector2(fposmod(i * 131.0 + clock * d * (120.0 + 240.0 * k), PW + 120.0) - 60.0, 90.0 + (i * 59) % 230)
		draw_line(q, q - Vector2(d * (30.0 + 50.0 * k), 0), Color(1, 1, 1, 0.5), 3.0, true)
	var c := Vector2(PW / 2, 34)
	var w := 24.0 + 46.0 * k
	draw_line(c - Vector2(d * w, 0), c + Vector2(d * (w - 8.0), 0), Color("1a1626"), 13.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(d * (w + 14), 0), c + Vector2(d * (w - 12), -17), c + Vector2(d * (w - 12), 17)]), Color("1a1626"))
	draw_line(c - Vector2(d * (w - 3), 0), c + Vector2(d * (w - 8.0), 0), Color("9fe8ff"), 7.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(d * (w + 9), 0), c + Vector2(d * (w - 9), -12), c + Vector2(d * (w - 9), 12)]), Color("9fe8ff"))
