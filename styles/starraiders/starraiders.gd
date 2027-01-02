extends StyleBase
## Cockpit de chasseur spatial. La variation choisit l'espace, le canon, les pilotes, la mission et le bouclier.

const INFO := {
	"title": "Embouteillage Galactique",
	"title_en": "Galactic Traffic Jam",
	"fr": "Clic maintenu : viser et tirer   Flèches : virer de bord   Espace : tirer aussi",
	"en": "Hold Click: aim and fire   Arrows: steer the ship   Space: also fires",
	"goal_fr": "Vire de bord ou tire sur les boules de plasma. Remplis la mission.",
	"goal_en": "Steer away from plasma balls or shoot them. Complete the mission.",
}
const RULES := {
	"space": [["clear", "", ""], ["fog", "brouillard : lis le radar", "thick fog: read the radar"], ["rocks", "rochers qui foncent", "rocks rushing at you"], ["drift", "moteur cassé : tu dérives", "broken engine: you drift"]],
	"gun": [["laser", "", ""], ["lock", "missile si tu vises bien", "hold on target: missile"], ["spread", "gerbe large et courte", "wide short-range spray"], ["rail", "gros canon lent", "big slow cannon"]],
	"foes": [["mix", "", ""], ["kami", "pilotes kamikazes", "kamikaze pilots"], ["cloak", "ils se camouflent", "they turn invisible"], ["split", "ils se coupent en deux", "cut in half, they fly on"]],
	"goal": [["boss", "3 secteurs et le vaisseau mère", "3 sectors, then the mothership"], ["rings", "traverse 10 anneaux", "fly through 10 rings"], ["aces", "bats les 4 as", "beat the 4 aces"]],
	"shield": [["plain", "", ""], ["regen", "petit bouclier rechargeable", "small shield that recharges"], ["mirror", "plasma renvoyé si touché", "shot plasma flies back"]],
}
const RINGS := 10
const ACES := 4

const PW := 960.0
const PH := 540.0
const C := Vector2(480, 235)  ## centre de la vue
const F := 520.0  ## focale en pixels
const V := 30.0  ## vitesse du vaisseau
const HP_MAX := 6
const ART := "res://assets/sprites/starraiders/"
const SHIPS := ["ship1", "ship2", "ship4", "ship5", "ship7", "ship8"]

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var sector := 0
var left := 0  ## chasseurs à abattre avant le saut suivant
var per := 4
var warp := 1.6
var foes: Array = []  ## {"p","wp","v","hp","max","ship","t","fire","hit","boss"}
var balls: Array = []  ## {"p","v"}
var rocks: Array = []
var stars: Array = []
var bolts: Array = []  ## {"a","t","side"}
var blasts: Array = []  ## {"p","t","s"}
var aim := C
var look := Vector2.ZERO  ## cap (lacet, tangage), pour le fond
var turn := Vector2.ZERO
var pressing := false
var fire_cd := 0.0
var heat := 0.0
var jam := false
var hp := HP_MAX
var hurt := 0.0
var spawn_t := 0.0
var kills := 0
var t := 0.0
var over := Node2D.new()
var glow := Node2D.new()
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var hp_max := HP_MAX
var ring := Vector3.ZERO
var rings := 0
var aces := 0
var target = null         ## verrouillage du missile
var lock := 0.0
var missiles: Array = []  ## {"p","e"} : position à l'écran et cible
var calm := 0.0
var rock_t := 3.0
var alone := false        ## équipage d'un seul secteur, sans saut

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6969
	per = clampi(int(ceil(data.params.get("sr_target", 12) / 3.0)) + 1, 4, 7)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	rules = data.params.rules
	dice.seed = data.seed + 91
	if rules.shield == "regen":
		hp_max = 3
	hp = hp_max
	alone = rules.goal != "boss"
	if rules.goal == "rings":
		_ring()
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	for i in 110:
		stars.append(Vector3(rng.randf_range(-60, 60), rng.randf_range(-40, 40), rng.randf_range(2, 100)))
	for i in 5:
		rocks.append({"p": Vector3(rng.randf_range(-60, 60), rng.randf_range(-30, 30), rng.randf_range(60, 160)), "k": 1 + i % 2, "r": rng.randf() * TAU})
	_next_sector()

func _next_sector() -> void:
	sector += 1
	left = per
	warp = 1.6
	spawn_t = 0.0
	balls.clear()
	foes.clear()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		aim = event.position.clamp(Vector2.ZERO, Vector2(PW, PH))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pressing = event.pressed

func proj(p: Vector3) -> Vector2:
	return C + Vector2(p.x, p.y) * F / maxf(p.z, 0.1)

func _spin(p: Vector3, a: Vector2) -> Vector3:
	return p.rotated(Vector3.UP, a.x).rotated(Vector3.RIGHT, -a.y)

func _physics_process(delta: float) -> void:
	t += delta
	hurt -= delta
	fx.update(delta)
	for b in bolts:
		b.t -= delta
	bolts = bolts.filter(func(b): return b.t > 0.0)
	for b in blasts:
		b.t += delta
	blasts = blasts.filter(func(b): return b.t < 0.45)
	queue_redraw()
	glow.queue_redraw()
	over.queue_redraw()
	if finished:
		return
	turn = turn.lerp(Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")), minf(1.0, delta * 7.0))
	if rules.space == "drift":
		turn.x = lerpf(turn.x, turn.x - 0.45 - 0.2 * sin(t * 0.7), minf(1.0, delta * 7.0))
	calm += delta
	if rules.shield == "regen" and calm > 4.0 and hp < hp_max:
		calm = 2.2
		hp += 1
		Sfx.play("power", 1.3)
	var a := turn * delta * Vector2(0.95, 0.7)
	look += a
	# Virer à droite fait glisser le monde vers la gauche.
	var rot := Vector2(-a.x, -a.y)
	var speed := V * (6.0 if warp > 0.0 else 1.0)
	for i in stars.size():
		var s := _spin(stars[i], rot)
		s.z -= speed * delta
		if s.z < 1.0 or s.z > 110.0:
			s = Vector3(rng.randf_range(-60, 60), rng.randf_range(-40, 40), 100)
		stars[i] = s
	for r in rocks:
		r.p = _spin(r.p, rot)
		r.p.z -= speed * 0.6 * delta
		r.r += delta * 0.5
		if r.p.z < 3.0:
			r.p = Vector3(rng.randf_range(-70, 70), rng.randf_range(-35, 35), 160)
	if warp > 0.0:
		warp -= delta
		return
	_foes(delta, rot)
	_balls(delta, rot)
	if not finished:
		_field(delta, rot)
	if not finished:
		_guns(delta)

func _ring() -> void:
	ring = Vector3(dice.randf_range(-62, 62), dice.randf_range(-34, 30), 120)

func _hit(n: int) -> void:
	hp -= n
	calm = 0.0
	hurt = 0.5
	fx.shake(14.0)
	Sfx.play("hurt")
	if hp <= 0 and not finished:
		finished = true
		blasts.append({"p": C, "t": 0.0, "s": 5.0})
		level_lost.emit()

## Anneaux à traverser, rochers qui foncent, missiles.
func _field(delta: float, rot: Vector2) -> void:
	if rules.goal == "rings":
		ring = _spin(ring, rot)
		ring.z -= V * 1.1 * delta
		if ring.z < 4.0:
			var ok := Vector2(ring.x, ring.y).length() < 10.5
			if ok:
				rings += 1
				GameManager.add_score(15)
				Sfx.play("gem")
				fx.popup(C, "%d/%d" % [rings, RINGS], Color("ffe04a"), 28)
			else:
				Sfx.play("error")
				fx.popup(C, "RATÉ" if SaveSystem.lang == "fr" else "MISSED", Color("ff8a6a"), 20)
			_ring()
			if rings >= RINGS:
				finished = true
				GameManager.add_score(200 + hp * 20)
				level_won.emit()
				return
	if rules.space == "rocks":
		rock_t -= delta
		if rock_t <= 0.0:
			rock_t = dice.randf_range(2.2, 3.6)
			var from := Vector3(dice.randf_range(-45, 45), dice.randf_range(-26, 22), 130)
			balls.append({"p": from, "v": -from / 3.6 + Vector3(0, 0, V), "rock": true, "hp": 2})
	for m in missiles:
		if not foes.has(m.e):
			m.t = 1.0
			continue
		m.t += delta * 2.2
		if m.t >= 1.0:
			_damage(m.e, 4, proj(m.e.p))
			if finished:
				return
	missiles = missiles.filter(func(m): return m.t < 1.0)

func _foes(delta: float, rot: Vector2) -> void:
	spawn_t -= delta
	var boss_on := sector == 4
	if rules.goal == "aces":
		# Quatre as, deux à la fois, chacun avec son vaisseau.
		if spawn_t <= 0.0 and aces < ACES and foes.size() < 2:
			spawn_t = 2.0
			foes.append({"p": Vector3([-45, 45][aces % 2], -12, 100), "wp": _way(), "v": Vector3.ZERO, "hp": 20, "max": 20, "ship": SHIPS[(aces * 2 + 1) % 6],
				"t": 0.0, "fire": 1.5, "hit": 0.0, "boss": false, "ace": true})
			aces += 1
	elif rules.goal == "rings":
		left = 99
		if foes.size() >= 2:
			spawn_t = maxf(spawn_t, 1.5)
	if spawn_t <= 0.0 and rules.goal != "aces":
		if boss_on and foes.is_empty() and kills < 1000:
			kills += 1000  # le vaisseau mère ne vient qu'une fois
			foes.append({"p": Vector3(0, -30, 130), "wp": Vector3(0, -4, 62), "v": Vector3.ZERO, "hp": 42, "max": 42, "ship": "boss", "t": 0.0, "fire": 1.5, "hit": 0.0, "boss": true})
		elif foes.size() < (3 if boss_on else mini(left, 2 + int(sector > 1) + int(sector > 2))):
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			foes.append({"p": Vector3(side * rng.randf_range(20, 60), rng.randf_range(-25, 15), 100), "wp": _way(), "v": Vector3.ZERO, "hp": 3, "max": 3,
				"ship": SHIPS[(rng.randi_range(0, 1) + sector * 2 - 2) % 6], "t": rng.randf() * 5.0, "fire": rng.randf_range(1.0, 1.9), "hit": 0.0, "boss": false})
		spawn_t = 0.7 if not boss_on else 2.5
	for e in foes.duplicate():
		e.t += delta
		e.hit -= delta
		if rules.foes == "kami" and not e.boss and e.t > 8.0:
			# Il clignote puis fonce droit sur le cockpit.
			e.wp = Vector3(0, 0, 2)
			if e.p.length() < 17.0 and e.has("ace"):
				# Un as érafle le cockpit et repart pour un tour : il ne se sacrifie pas.
				_blast(proj(e.p), 1.6)
				e.t = 0.0
				e.p = Vector3(e.p.x, e.p.y, 20.0)
				e.wp = _way()
				_hit(1)
				if finished:
					return
			elif e.p.length() < 17.0:
				foes.erase(e)
				_blast(proj(e.p), 2.5)
				_hit(1)
				_count()
				if finished:
					return
				continue
		e.p = _spin(e.p, rot)
		if e.boss:
			e.wp = Vector3(sin(e.t * 0.5) * 16.0, -5.0 + sin(e.t * 0.8) * 5.0, 62)
		elif e.p.distance_to(e.wp) < 7.0 and (rules.foes != "kami" or e.t < 8.0):
			e.wp = _way()
		var pull := 31.0 if e.has("ace") else 34.0 if e.p.z > 70.0 or absf(e.p.x) > e.p.z else (16.0 + sector * 2.0)
		e.v = e.v.lerp((e.wp - e.p).limit_length(1.0) * pull, minf(1.0, delta * 2.2))
		e.p += e.v * delta
		e.p.z = maxf(e.p.z, 12.0)
		e.fire -= delta
		if e.fire <= 0.0 and Rect2(20, 20, PW - 40, 400).has_point(proj(e.p)) and e.p.z < 85.0:
			e.fire = (rng.randf_range(1.9, 3.0) - sector * 0.12) * (2.0 if rules.goal == "rings" else 1.0)
			if e.has("half"):
				continue
			for k in ([-1, 1] if e.boss else [0]):
				var from: Vector3 = e.p + Vector3(k * 9.0, 2.0, -1.0)
				# Touche si l'on garde son cap ; en virant, la vitesse du vaisseau fait passer à côté.
				Sfx.play("zap", 0.7)
				balls.append({"p": from, "v": -from / 2.1 + Vector3(0, 0, V), "who": e})
			blasts.append({"p": proj(e.p), "t": 0.2, "s": 0.35})

func _way() -> Vector3:
	var z := rng.randf_range(30, 58)
	return Vector3(rng.randf_range(-0.72, 0.72) * z, rng.randf_range(-0.34, 0.2) * z, z)

func _balls(delta: float, rot: Vector2) -> void:
	for b in balls:
		b.p = _spin(b.p, rot)
		b.v = _spin(b.v, rot)
		b.p += (b.v - Vector3(0, 0, V)) * delta
		if b.has("back"):
			# Renvoyée : elle file vers son tireur.
			if b.p.z > 95.0 or not foes.has(b.back):
				b.p.z = -99.0
			elif b.p.distance_to(b.back.p) < 9.0:
				b.p.z = -99.0
				_damage(b.back, 4, proj(b.back.p))
				if finished:
					return
			else:
				b.v = (b.back.p - b.p).normalized() * 95.0 + Vector3(0, 0, V)
			continue
		if b.p.length() < (3.2 if not b.has("rock") else 6.0):
			b.p.z = -99.0
			_hit(1)
			if finished:
				return
	balls = balls.filter(func(b): return b.p.z > 0.5)

func _guns(delta: float) -> void:
	fire_cd -= delta
	heat = maxf(0.0, heat - delta * 0.34)
	if jam and heat < 0.35:
		jam = false
	if rules.gun == "lock":
		_lock(delta)
	if jam or fire_cd > 0.0 or not (pressing or Input.is_action_pressed("ui_accept")):
		return
	fire_cd = 0.15
	heat += 0.085
	if rules.gun == "rail":
		fire_cd = 0.75
		heat += 0.16
	elif rules.gun == "spread":
		fire_cd = 0.3
		heat += 0.05
	elif rules.gun == "lock":
		fire_cd = 0.3
	if heat >= 1.0:
		jam = true
	Sfx.play("laser" if rules.gun != "rail" else "big_laser")
	bolts.append({"a": aim, "t": 0.12 if rules.gun != "rail" else 0.25})
	if rules.gun == "spread":
		for i in 4:
			bolts.append({"a": aim + Vector2.from_angle(i * PI / 2 + t) * 48.0, "t": 0.12})
	var wide := 50.0 if rules.gun == "spread" else 0.0
	for b in balls:
		if not b.has("back") and proj(b.p).distance_to(aim) < 16.0 + wide * 0.6 + (2.2 if not b.has("rock") else 5.0) * F / b.p.z * 0.6:
			_blast(proj(b.p), 0.6)
			GameManager.add_score(1)
			if b.has("rock") and b.hp > 1 and rules.gun != "rail":
				b.hp -= 1
				return
			if rules.shield == "mirror" and b.has("who") and foes.has(b.who):
				b.back = b.who
				Sfx.play("kick", 1.3)
				return
			b.p.z = -1.0
			balls = balls.filter(func(x): return x.p.z > 0.5)
			return
	var best = null
	for e in foes:
		if hit_rect(e).grow(wide).has_point(aim) and (best == null or e.p.z < best.p.z) and (wide == 0.0 or e.p.z < 66.0):
			best = e
	if best != null:
		_damage(best, {"rail": 5, "spread": 2}.get(rules.gun, 1), aim)

## Missile : il part quand le viseur est resté assez longtemps sur la même cible.
func _lock(delta: float) -> void:
	var over_it = null
	for e in foes:
		if hit_rect(e).grow(22).has_point(aim) and (over_it == null or e == target):
			over_it = e
	# Il faut garder la détente pressée : rien ne part tout seul.
	if not (pressing or Input.is_action_pressed("ui_accept")):
		over_it = null
	if over_it == null or over_it != target:
		lock = maxf(0.0, lock - delta * 1.5) if over_it == null else 0.0
		if over_it != null or lock <= 0.0:
			target = over_it
		return
	lock += delta
	if lock >= 0.75:
		lock = 0.0
		Sfx.play("throw")
		missiles.append({"e": target, "t": 0.0})

func _damage(best: Dictionary, n: int, at: Vector2) -> void:
	if finished or not foes.has(best):
		return
	best.hp -= n
	best.hit = 0.12
	Sfx.play("metal")
	fx.burst(at, Color("8fe8ff"), 6, 160.0, 3.0, 0.0)
	if best.hp > 0:
		if best.has("ace") and n > 0 and dice.randf() < 0.5:
			best.wp = _way()  # un as esquive dès qu'il est touché
		return
	foes.erase(best)
	if rules.foes == "split" and not best.boss and not best.has("half"):
		for s in [-1, 1]:
			var h: Dictionary = best.duplicate()
			h.hp = 2 if not best.has("ace") else 6
			h.max = h.hp
			h.half = s
			h.p = best.p + Vector3(s * 4.0, 0, 0)
			h.v = Vector3(s * 22.0, dice.randf_range(-10, 10), 0)
			h.wp = _way()
			foes.append(h)
		_blast(proj(best.p), 0.9)
		return
	var p := proj(best.p)
	_blast(p, 3.4 if best.boss else clampf(60.0 / best.p.z, 0.9, 1.8))
	fx.shake(12.0 if best.boss else 4.0)
	if best.boss:
		finished = true
		for i in 5:
			_blast(p + Vector2(rng.randf_range(-120, 120), rng.randf_range(-50, 50)), 1.4)
		GameManager.add_score(200 + hp * 20)
		level_won.emit()
		return
	kills += 1
	GameManager.add_score(10)
	fx.popup(p, "+10")
	_count()

## Un chasseur de moins : secteur suivant, ou victoire contre les as.
func _count() -> void:
	if rules.goal == "aces" and aces >= ACES and foes.is_empty() and not finished:
		finished = true
		GameManager.add_score(200 + maxi(0, hp) * 20)
		level_won.emit()
	if alone or sector >= 4 or finished:
		return
	if rules.foes == "split" and foes.any(func(e): return e.has("half") and not e.get("paid", false)):
		# Les deux moitiés comptent pour un seul pilote.
		for e in foes:
			if e.has("half") and not e.get("paid", false):
				e.paid = true
				break
		return
	left -= 1
	if left <= 0:
		hp = mini(hp_max, hp + 1)
		_next_sector()

func _blast(p: Vector2, s: float) -> void:
	blasts.append({"p": p, "t": 0.0, "s": s})
	fx.boom(p, clampf(s, 0.5, 1.6))

## Zone touchable, un peu plus large que le dessin pour viser au doigt.
func hit_rect(e: Dictionary) -> Rect2:
	var w: float = (34.0 if e.boss else (6.0 if e.has("half") else 10.0)) * F / e.p.z
	var h := w * (0.5 if e.boss else 0.8)
	return Rect2(proj(e.p) - Vector2(w, h) / 2, Vector2(w, h)).grow(12)

func _spr(name: String, p: Vector2, size: Vector2, rot := 0.0, col := Color.WHITE, on: CanvasItem = self) -> void:
	on.draw_set_transform(p, rot)
	on.draw_texture_rect(Sprites.tex(ART + name), Rect2(-size / 2, size), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	# Nébuleuse en miroir : pas de raccord visible, quel que soit le cap.
	var o := Vector2(fposmod(-look.x * F * 0.7, PW * 2), fposmod(-look.y * F * 0.7, PH * 2)) + fx.offset * 0.5
	var neb := Sprites.tex(ART + "nebula%d.webp" % (1 + (sector - 1) % 3))
	for ix in range(-2, 2):
		for iy in range(-2, 2):
			var r := Rect2(o + Vector2(ix * PW, iy * PH), Vector2(PW, PH))
			if not r.grow(2).intersects(Rect2(0, 0, PW, PH)):
				continue
			var sc := Vector2(-1 if posmod(ix, 2) else 1, -1 if posmod(iy, 2) else 1)
			draw_set_transform(r.get_center(), 0, sc)
			draw_texture_rect(neb, Rect2(-r.size / 2, r.size), false)
	draw_set_transform(Vector2.ZERO)
	var pl := C + Vector2(-230.0 + sector * 90.0, -70) - look * F * 0.8 + fx.offset * 0.5
	var size := 150.0 + sector * 30.0 + t * 0.6
	if warp <= 0.0:
		_spr("planet%d.webp" % (1 + (sector - 1) % 3), pl, Vector2(size, size))
	for s in stars:
		var p := proj(s)
		var bright := clampf(1.2 - s.z / 100.0, 0.1, 1.0)
		if warp > 0.0:
			draw_line(p, proj(s + Vector3(0, 0, 14)), Color(0.75, 0.88, 1.0, bright), 2.0)
		else:
			draw_line(p, proj(s + Vector3(0, 0, 0.8)), Color(1, 1, 1, bright), 1.0 + 1.5 * bright)
	if warp > 0.0:
		return
	rocks.sort_custom(func(a, b): return a.p.z > b.p.z)
	for r in rocks:
		var w: float = 9.0 * F / r.p.z
		_spr("rock%d.png" % r.k, proj(r.p), Vector2(w, w * 0.84), r.r, Color.WHITE.darkened(clampf(r.p.z / 200.0, 0, 0.7)))
	foes.sort_custom(func(a, b): return a.p.z > b.p.z)
	for e in foes:
		var p := proj(e.p) + fx.offset
		var fog := Color.WHITE.darkened(clampf((e.p.z - 45.0) / 90.0, 0, 0.6))
		fog.a = see(e)
		var k: float = F / e.p.z
		if e.boss:
			_mothership(p, k, fog, e.hit > 0.0)
		else:
			var tex := Sprites.tex(ART + e.ship + ".png")
			var sz := Vector2(10.0, 10.0 * tex.get_height() / tex.get_width()) * k
			if rules.foes == "kami" and e.t > 6.8 and fmod(e.t, 0.3) < 0.15:
				fog = Color(3, 0.6, 0.4, maxf(fog.a, 0.6))
			if e.has("ace"):
				draw_arc(p, sz.x * 0.72, 0, TAU, 32, Color(1, 0.8, 0.2, 0.5 * fog.a), 2.0, true)
				UiTheme.bar(self, Rect2(p + Vector2(-26, -sz.y * 0.5 - 20), Vector2(52, 6)), e.hp / float(e.max), Color("ffcc33"))
			if e.has("half"):
				# Une moitié de vaisseau, qui fume.
				var half := tex.get_size() * Vector2(0.5, 1.0)
				draw_set_transform(p, t * 2.0 * e.half)
				draw_texture_rect_region(tex, Rect2(-sz * Vector2(0.25, 0.5), sz * Vector2(0.5, 1.0)), Rect2(Vector2(half.x if e.half > 0 else 0.0, 0), half), Color(3, 3, 3) if e.hit > 0.0 else fog)
				draw_set_transform(Vector2.ZERO)
				draw_circle(p, 7 + 3 * sin(t * 20.0), Color(1, 0.5, 0.2, 0.6))
				continue
			_spr(e.ship + ".png", p, sz, clampf(e.v.x * 0.03, -0.5, 0.5), Color(3, 3, 3) if e.hit > 0.0 else fog)
	for b in balls:
		if b.has("rock"):
			var w: float = 13.0 * F / b.p.z
			_spr("rock1.png", proj(b.p), Vector2(w, w * 0.84), t * 1.5, Color(1.2, 0.9, 0.8) if b.hp > 1 else Color(1.8, 0.8, 0.6))
	if rules.goal == "rings":
		var c := proj(ring)
		var r: float = 11.0 * F / maxf(ring.z, 4.0)
		for k in [[10.0, 0.25], [4.0, 1.0]]:
			draw_arc(c, r, 0, TAU, 48, Color(1.0, 0.85, 0.3, k[1]), k[0], true)
		for i in 8:
			draw_circle(c + Vector2.from_angle(i * PI / 4 + t) * r, clampf(r * 0.08, 2.0, 14.0), Color("fff2b0"))
		if not Rect2(60, 30, 840, 380).has_point(c):
			# Flèche vers l'anneau sorti de la vue.
			var d := (c - C).normalized()
			var q := C + d * Vector2(360, 165)
			draw_colored_polygon(PackedVector2Array([q + d * 26, q + d.orthogonal() * 14, q - d.orthogonal() * 14]), Color("ffe04a"))

## Visibilité d'un ennemi : brouillard et camouflage.
func see(e: Dictionary) -> float:
	var k := 1.0
	if rules.space == "fog" and not e.boss:
		k = clampf((62.0 - e.p.z) / 20.0, 0.06, 1.0)
	if rules.foes == "cloak" and not e.boss and e.hit <= 0.0:
		k *= clampf(0.5 + 2.5 * sin(e.t * 1.5), 0.05, 1.0)
	return k

func _mothership(p: Vector2, k: float, fog: Color, hit: bool) -> void:
	var c := Color(3, 3, 3) if hit else fog
	for s in [-1, 1]:
		_spr("ship7.png", p + Vector2(s * 10.5, 1.5) * k, Vector2(11, 9.5) * k, s * 0.12, c)
	_spr("dome.png", p + Vector2(0, -3.6) * k, Vector2(20, 9.4) * k, 0.0, c)
	_spr("hull.png", p + Vector2(0, 1.4) * k, Vector2(30, 7.6) * k, 0.0, c)

func _draw_glow() -> void:
	if warp > 0.0:
		_spr("light_01.png", C, Vector2(700, 700) * (1.3 - warp * 0.4), t, Color(0.3, 0.5, 1.0, 0.5), glow)
		return
	for e in foes:
		# Réacteurs.
		var k: float = F / e.p.z
		for s in ([-1, 1] if see(e) > 0.5 and not e.has("half") else []):
			_spr("circle_05.png", proj(e.p) + Vector2(s * (10.0 if e.boss else 2.4), -2.5) * k, Vector2(6, 6) * k, 0, Color(1.0, 0.45, 0.2, 0.55 + 0.25 * sin(t * 30.0 + s)), glow)
		if e.fire < 0.4 and not e.has("half"):
			_spr("star_07.png", proj(e.p) + Vector2(0, 1.5) * k, Vector2(9, 9) * k * (1.0 - e.fire), t * 5.0, Color(1.0, 0.5, 0.25), glow)
	for m in missiles:
		if foes.has(m.e):
			var p := Vector2(480, 430).lerp(proj(m.e.p), m.t) + Vector2(0, -60.0 * sin(m.t * PI))
			_spr("star_07.png", p, Vector2(90, 90) * (1.15 - m.t), t * 20.0, Color(0.6, 1.0, 0.7), glow)
	for b in balls:
		if b.has("rock"):
			continue
		var w: float = 5.5 * F / b.p.z
		if b.has("back"):
			_spr("light_01.png", proj(b.p), Vector2(w, w) * 1.6, t * 7.0, Color(0.2, 0.9, 1.0), glow)
			continue
		_spr("light_01.png", proj(b.p), Vector2(w, w) * 1.4, t * 7.0, Color(1.0, 0.35, 0.1), glow)
		_spr("star_07.png", proj(b.p), Vector2(w, w) * 1.7, -t * 4.0, Color(1.0, 0.7, 0.3), glow)
	for b in bolts:
		var q: float = 1.0 - b.t / 0.12
		for s in [-1, 1]:
			var from := Vector2(480 + s * 330, 470)
			var p := from.lerp(b.a, q * 0.55)
			var e := from.lerp(b.a, minf(1.0, q * 0.55 + 0.45))
			var n := (e - p).normalized().orthogonal()
			for w in [[9.0, Color(0.1, 0.5, 1.0, 0.6)], [3.5, Color(0.8, 1.0, 1.0)]]:
				glow.draw_colored_polygon(PackedVector2Array([p - n * w[0], p + n * w[0], e + n, e - n]), w[1])
			_spr("star_07.png", from, Vector2(110, 110) * (1.0 - q), 0, Color(0.4, 0.8, 1.0), glow)
	for b in blasts:
		var q: float = b.t / 0.45
		var w: float = 170.0 * b.s * (0.5 + q)
		_spr("fire_01.png", b.p, Vector2(w, w), b.s * 9.0, Color(1.0, 0.65 - q * 0.3, 0.3 - q * 0.2, 1.0 - q), glow)
		_spr("muzzle_01.png", b.p, Vector2(w, w) * 1.3, b.s * 5.0, Color(1.0, 0.8, 0.4, maxf(0, 1.0 - q * 2.2)), glow)

func _plate(pts: Array, a: Color, b: Color) -> void:
	var cols := PackedColorArray()
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	for p in pts:
		cols.append(a.lerp(b, (p.y - lo) / maxf(1.0, hi - lo)))
	over.draw_polygon(PackedVector2Array(pts), cols)
	pts.append(pts[0])
	over.draw_polyline(PackedVector2Array(pts), Color(0.65, 0.8, 1.0, 0.35), 1.5, true)

func _draw_over() -> void:
	if rules.space == "fog":
		over.draw_rect(Rect2(0, 0, PW, PH), Color(0.55, 0.6, 0.75, 0.16))
	fx.draw(over)
	var fr := SaveSystem.lang == "fr"
	over.draw_set_transform(fx.offset * 0.6)
	# Verrière puis tableau de bord.
	for m in [1, -1]:
		over.draw_set_transform(Vector2(480, 0) + fx.offset * 0.6, 0, Vector2(m, 1))
		_plate([Vector2(-500, -20), Vector2(-430, -20), Vector2(-392, 440), Vector2(-500, 480)], Color("39455e"), Color("171d2c"))
		_plate([Vector2(-452, -20), Vector2(-436, -20), Vector2(-400, 440), Vector2(-420, 446)], Color("6b7c9c"), Color("2b3550"))
		_plate([Vector2(-500, -20), Vector2(0, -20), Vector2(0, 12), Vector2(-380, 20), Vector2(-500, 60)], Color("2a3348"), Color("3f4c68"))
		_plate([Vector2(-500, 470), Vector2(-392, 432), Vector2(-190, 446), Vector2(-130, 408), Vector2(0, 402), Vector2(0, 560), Vector2(-500, 560)], Color("4a5876"), Color("141927"))
		_plate([Vector2(-346, 482), Vector2(-318, 482), Vector2(-324, 452), Vector2(-340, 452)], Color("9fb4d8"), Color("39455e"))
		for i in 6:
			over.draw_circle(Vector2(-425 + i * 6.5, 40 + i * 78), 3.0, Color("8fa2c4"))
	over.draw_set_transform(fx.offset * 0.6)
	# Radar.
	var rc := Vector2(480, 470)
	over.draw_circle(rc, 58, Color("0b1020"))
	over.draw_circle(rc, 53, Color("06281f"))
	for i in 3:
		over.draw_arc(rc, 17.0 * (i + 1), 0, TAU, 40, Color(0.2, 0.9, 0.6, 0.35), 1.0, true)
	over.draw_colored_polygon(PackedVector2Array([rc, rc + Vector2(-38, -37), rc + Vector2(38, -37)]), Color(0.3, 1.0, 0.7, 0.13))
	var sw := Vector2.from_angle(t * 2.5) * 52.0
	over.draw_line(rc, rc + sw, Color(0.4, 1.0, 0.7, 0.6), 2.0, true)
	for e in foes:
		over.draw_circle(rc + (Vector2(e.p.x, -e.p.z) * 0.6).limit_length(50), 6.0 if e.boss else 4.0, Color("ff5a4a"))
	if rules.goal == "rings":
		over.draw_arc(rc + (Vector2(ring.x, -ring.z) * 0.6).limit_length(50), 5, 0, TAU, 16, Color("ffe04a"), 2.0, true)
	for b in balls:
		over.draw_circle(rc + (Vector2(b.p.x, -b.p.z) * 0.6).limit_length(50), 2.0, Color("ffd040"))
	over.draw_arc(rc, 56, 0, TAU, 48, Color("8fa2c4"), 4.0, true)
	UiTheme.text(over, Vector2(230, 484), "BOUCLIER" if fr else "SHIELD", 10, Color("9fd8ff"), 0)
	UiTheme.bar(over, Rect2(150, 494, 160, 14), hp / float(hp_max), Color("46d8ff") if hp > hp_max / 3 else Color("ff4a4a"))
	UiTheme.text(over, Vector2(730, 484), ("SURCHAUFFE !" if fr else "OVERHEAT!") if jam else ("CANONS" if fr else "GUNS"), 10, Color("ff6a4a") if jam else Color("ffd890"), 0)
	UiTheme.bar(over, Rect2(650, 494, 160, 14), minf(1.0, heat), Color("ff5030") if jam or heat > 0.7 else Color("ffb030"))
	over.draw_set_transform(Vector2.ZERO)
	var title := ("SECTEUR %d/3" if fr else "SECTOR %d/3") % sector
	if sector == 4:
		title = "VAISSEAU MÈRE" if fr else "MOTHERSHIP"
		for e in foes:
			if e.boss:
				UiTheme.bar(over, Rect2(330, 42, 300, 12), e.hp / float(e.max), Color("ff5a4a"))
	elif rules.goal == "rings":
		title = ("ANNEAUX %d/%d" if fr else "RINGS %d/%d") % [rings, RINGS]
	elif rules.goal == "aces":
		title = ("AS RESTANTS : %d" if fr else "ACES LEFT: %d") % (ACES - aces + foes.size())
	UiTheme.text(over, Vector2(480, 32), title if sector == 4 or alone else "%s  -  %d" % [title, left], 14, Color("bfe4ff"), 0)
	if warp > 0.0:
		UiTheme.text(over, Vector2(480, 180), title, 28, Color(1, 1, 1, minf(1.0, warp * 2.0)), 0)
	else:
		var col := Color("7dfcff")
		for e in foes:
			if hit_rect(e).has_point(aim):
				col = Color("ff7a5a")
		over.draw_arc(aim, 20, 0, TAU, 32, col, 2.0, true)
		if rules.gun == "spread":
			over.draw_arc(aim, 62, 0, TAU, 40, Color(col, 0.6), 2.0, true)
		elif rules.gun == "lock" and lock > 0.0:
			over.draw_arc(aim, 34, -PI / 2, -PI / 2 + TAU * lock / 0.75, 40, Color("7dff9a"), 6.0, true)
		elif rules.gun == "rail":
			over.draw_arc(aim, 30, -PI / 2, -PI / 2 + TAU * clampf(1.0 - fire_cd / 0.75, 0.0, 1.0), 40, Color("ffd24a"), 5.0, true)
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			over.draw_line(aim + d * 13, aim + d * 28, col, 2.0, true)
		over.draw_circle(aim, 2.5, col)
	if hurt > 0.0:
		over.draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.15, 0.05, hurt * 0.7))
