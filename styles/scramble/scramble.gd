extends StyleBase
## Traversée d'une caverne sans tomber en panne. La variation choisit la grotte, l'arme, les gardiens, la mission et le carburant.

const INFO := {
	"title": "Panne Sèche",
	"title_en": "Running on Fumes",
	"fr": "Flèches : voler   Espace : tirer   X : lâcher une bombe",
	"en": "Arrows: fly   Space: shoot   X: drop a bomb",
	"goal_fr": "Traverse la caverne. Fais sauter les réservoirs FUEL pour te ravitailler.",
	"goal_en": "Cross the cave. Blow up FUEL tanks to refuel.",
}
const RULES := {
	"cave": [["plain", "", ""], ["spikes", "stalactites qui tombent", "falling stalactites"], ["doors", "portes qui montent et descendent", "doors sliding up and down"], ["wind", "courants d'air", "strong air drafts"]],
	"gun": [["laser", "", ""], ["bouncy", "laser qui ricoche", "bouncing laser"], ["cluster", "bombes à éclats", "cluster bombs"], ["vee", "tir en V", "V-shaped fire"]],
	"foes": [["mix", "", ""], ["rockets", "forêt de fusées", "a forest of rockets"], ["bats", "nuées de chauves-souris", "swarms of bats"], ["hang", "canons au plafond", "guns on the ceiling"]],
	"goal": [["base", "détruis la base", "destroy the base"], ["mail", "ramasse les colis", "pick up the parcels"], ["worm", "fuis le ver géant, puis détruis la base", "flee the giant worm, then hit the base"]],
	"fuel": [["plain", "", ""], ["leak", "réservoir percé", "leaky tank"], ["fix", "FUEL répare aussi", "FUEL also repairs"], ["boom", "FUEL explose très fort", "FUEL blows up big"]],
}

const PW := 960.0
const PH := 540.0
const SCROLL := 170.0
const STEP := 48.0  ## distance entre deux points du relief
const ART := "res://assets/sprites/scramble/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var fx := Fx.new()
var floor_h: Array = []
var ceil_h: Array = []
var length := 7000.0
var cam := 0.0
var pos := Vector2(200, 250)  ## position à l'écran
var hits := 3
var fuel := 100.0
var invuln := 0.0
var fire_cd := 0.0
var things: Array = []  ## {"k": "rocket"|"tank"|"turret"|"ufo"|"meteor"|"core", "p", "v", "hp", "go", "t"}
var lasers: Array = []
var bombs: Array = []
var shots: Array = []
var air_t := 0.0
var core := {}
var t := 0.0
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var doors: Array = []     ## {"x","ph"}
var drafts: Array = []    ## {"x","w","up"}
var parcels: Array = []   ## {"p"}
var need := 0
var got := 0
var maw := -10.0          ## gueule du ver, à l'écran
var side := 1.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9797
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	length = data.params.get("scr_dist", 7000.0)
	rules = data.params.rules
	dice.seed = data.seed + 71
	_dig()
	_furnish()

## Ajoute ce que demandent les règles, sans toucher au relief.
func _furnish() -> void:
	var x := 1150.0
	while x < length - 250.0:
		match rules.cave:
			"spikes":
				things.append({"k": "spike", "p": Vector2(x, ceil_y(x)), "v": Vector2.ZERO, "hp": 1, "go": false, "t": 0.0})
				x += dice.randf_range(230, 430)
			"doors":
				doors.append({"x": x + 150.0, "ph": dice.randf() * TAU})
				x += dice.randf_range(680, 900)
			"wind":
				drafts.append({"x": x, "w": dice.randf_range(190, 300), "up": dice.randf() < 0.5})
				x += dice.randf_range(480, 700)
			_:
				break
	if rules.foes == "hang":
		x = 1300.0
		while x < length - 400.0:
			things.append({"k": "hang", "p": Vector2(x, ceil_y(x)), "v": Vector2.ZERO, "hp": 1, "go": false, "t": dice.randf() * 1.5})
			x += dice.randf_range(420, 640)
	if rules.goal == "mail":
		x = 1100.0
		while x < length + 200.0:
			parcels.append({"p": Vector2(x, lerpf(ceil_y(x) + 55.0, floor_y(x) - 62.0, dice.randf()))})
			x += dice.randf_range(360, 480)
		need = int(parcels.size() * 0.7)
		things = things.filter(func(e): return e.k != "core")

## Ouverture d'une porte : centre du passage.
func door_y(d: Dictionary) -> float:
	var lo := ceil_y(d.x) + 82.0
	var hi := floor_y(d.x) - 82.0
	return lerpf(lo, hi, 0.5 + 0.5 * sin(t * 1.1 + d.ph))

## Creuse la caverne : relief en pente douce, couloir jamais plus étroit que 235 px.
func _dig() -> void:
	var n := int((length + 2.0 * PW) / STEP)
	var f := 455.0
	var c := 20.0
	var last_tank := 0.0
	var flat := 0
	for i in n:
		var x := i * STEP
		var p := x / length
		var open := p < 0.3  # première partie à ciel ouvert
		if x > length - 200.0:
			f = move_toward(f, 450.0, 26.0)
			c = move_toward(c, 40.0, 26.0)
			flat = 1
		elif flat > 0:
			flat -= 1
		elif i > 14:
			f = clampf(f + rng.randf_range(-46, 46), 330, 492)
			c = move_toward(c, 20.0, 30.0) if open else clampf(c + rng.randf_range(-36, 46), 30, 215)
			c = minf(c, f - 235.0)
		floor_h.append(f)
		ceil_h.append(c)
		if i > 16 and x < length - 500.0 and flat == 0 and rng.randf() < 0.43:
			# Les engins sont posés sur un replat de deux points.
			flat = 1
			var k := "rocket" if rng.randf() < 0.75 or rules.foes == "rockets" else "turret"
			if x - last_tank > 520.0:
				k = "tank"
				last_tank = x
			things.append({"k": k, "p": Vector2(x + STEP / 2.0, f), "v": Vector2.ZERO, "hp": 1, "go": false, "t": rng.randf() * 1.5})
	core = {"k": "core", "p": Vector2(length + 640.0, 450.0), "v": Vector2.ZERO, "hp": 16, "go": false, "t": 1.0}
	things.append({"k": "tank", "p": Vector2(length + 60.0, 450.0), "v": Vector2.ZERO, "hp": 1, "go": false, "t": 0.0})
	things.append({"k": "tank", "p": Vector2(length + 330.0, 450.0), "v": Vector2.ZERO, "hp": 1, "go": false, "t": 0.0})
	things.append(core)

func _at(h: Array, x: float) -> float:
	var i := clampi(int(x / STEP), 0, h.size() - 2)
	return lerpf(h[i], h[i + 1], clampf(x / STEP - i, 0, 1))

func floor_y(x: float) -> float:
	return _at(floor_h, x)

func ceil_y(x: float) -> float:
	return _at(ceil_h, x)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	cam = minf(cam + SCROLL * delta, length)
	pos += Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized() * 250.0 * delta
	for d in drafts:
		if absf(pos.x + cam - d.x) < d.w / 2.0:
			pos.y += (-125.0 if d.up else 125.0) * delta
	pos = pos.clamp(Vector2(50, 40), Vector2(520, 500))
	fuel -= delta * (4.2 if rules.fuel != "leak" else 7.0)
	if fuel <= 0.0:
		fuel = 70.0
		_hurt()
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.2
		Sfx.play("laser")
		var from := pos + Vector2(cam + 34, 2)
		match rules.gun:
			"bouncy":
				side = -side
				lasers.append({"p": from, "v": Vector2(720, 300 * side), "n": 4})
			"vee":
				fire_cd = 0.26
				for s in [-1, 1]:
					lasers.append({"p": from, "v": Vector2(720, 210 * s), "n": 0})
			_:
				if rules.gun == "cluster":
					fire_cd = 0.3
				lasers.append({"p": from, "v": Vector2(720, 0), "n": 0})
	if Input.is_action_just_pressed("btn_b") and bombs.size() < 3:
		Sfx.play("down")
		bombs.append({"p": pos + Vector2(cam, 14), "v": Vector2(SCROLL + 70, 60)})
	var wx := pos.x + cam
	if invuln <= 0.0:
		for off in [-26.0, 0.0, 28.0]:
			if pos.y > floor_y(wx + off) - 11.0 or pos.y < ceil_y(wx + off) + 11.0:
				_hurt()
				break
		for d in doors:
			if absf(d.x - wx) < 36.0 and absf(pos.y - door_y(d)) > 70.0:
				_hurt()
				break
	_goal(delta)
	if invuln > 0.0:
		# Après un choc, le vaisseau est ramené dans le couloir.
		pos.y = clampf(pos.y, ceil_y(wx) + 26.0, floor_y(wx) - 26.0)
	_things(delta)
	_shots(delta)

## Colis et ver géant.
func _goal(delta: float) -> void:
	if rules.goal == "mail":
		for q in parcels:
			if q.p.distance_to(pos + Vector2(cam, 0)) < 42.0:
				q.p.y = -999.0
				got += 1
				GameManager.add_score(12)
				Sfx.play("coin")
				fx.popup(pos + Vector2(cam, -24), "%d/%d" % [got, need], Color("ffe9a0"), 16)
		parcels = parcels.filter(func(q): return q.p.y > 0.0 and q.p.x > cam - 60)
		if finished:
			return
		if got >= need:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
		elif got + parcels.size() < need:
			finished = true
			fx.popup(pos + Vector2(cam, -24), "TROP DE COLIS PERDUS" if SaveSystem.lang == "fr" else "TOO MANY LOST", Color("ff7a5a"), 18)
			level_lost.emit()
	elif rules.goal == "worm":
		maw = minf(maw + (19.0 if cam < length else 9.0) * delta, 400.0)
		if pos.x < maw + 24.0 and invuln <= 0.0:
			maw = -10.0
			Sfx.play("chop")
			_hurt()

func _things(delta: float) -> void:
	air_t -= delta
	var p := cam / length
	if air_t <= 0.0 and cam < length - 300:
		air_t = rng.randf_range(1.6, 2.6)
		var x := cam + PW + 50
		var mid := (floor_y(x) + ceil_y(x)) / 2.0
		if rules.foes == "bats":
			for i in 5:
				things.append({"k": "bat", "p": Vector2(x + i * 44, mid + dice.randf_range(-70, 70)), "v": Vector2(-95, 0), "hp": 1, "go": true, "t": dice.randf() * 6.0})
		elif p > 0.3 and p < 0.68:
			things.append({"k": "ufo", "p": Vector2(x, mid), "v": Vector2(-60, 0), "hp": 1, "go": true, "t": rng.randf() * 6.0})
		elif p >= 0.68:
			things.append({"k": "meteor", "p": Vector2(x, mid + rng.randf_range(-70, 70)), "v": Vector2(-190, 0), "hp": 2, "go": true, "t": 0.0})
	var me := pos + Vector2(cam, 0)
	for e in things:
		e.t += delta
		e.p += e.v * delta
		match e.k:
			"rocket":
				if not e.go and e.p.x - me.x < 260.0 + fposmod(e.p.x, 90.0) and e.p.x > me.x - 40:
					e.go = true
					fx.puff(e.p, Color(1, 1, 1, 0.5), 8)
				if e.go:
					e.v.y = maxf(e.v.y - 420.0 * delta, -260.0)
			"spike":
				if not e.go and e.p.x - me.x < 175.0 and e.p.x > me.x - 20:
					e.go = true
					Sfx.play("tap", 0.7)
				if e.go:
					e.v.y += 560.0 * delta
					if e.p.y + 40.0 > floor_y(e.p.x):
						e.hp = 0
						fx.burst(e.p + Vector2(0, 40), Color("7fd0c8"), 8, 150, 4)
			"bat":
				e.p.y = clampf(e.p.y + cos(e.t * 4.5) * 150.0 * delta + clampf(me.y - e.p.y, -1, 1) * 26.0 * delta, ceil_y(e.p.x) + 22, floor_y(e.p.x) - 22)
			"ufo":
				e.p.y = clampf(e.p.y + cos(e.t * 3.0) * 120.0 * delta, ceil_y(e.p.x) + 30, floor_y(e.p.x) - 30)
			"turret", "core", "hang":
				var every := 3.0 if e.k != "core" else 1.1
				if e.t > every and e.p.x - cam < PW - 10 and e.p.x > me.x + 60:
					e.t = 0.0
					var from: Vector2 = e.p + Vector2(0, {"turret": -34, "hang": 34}.get(e.k, -90))
					Sfx.play("zap")
					shots.append({"p": from, "v": (me - from).normalized() * 210.0 + Vector2(SCROLL if cam < length else 0.0, 0) * 0.5})
		if invuln <= 0.0 and e.k != "tank" and Rect2(_box(e)).grow(12).has_point(me):
			if e.k != "core":
				e.hp = 0
				fx.boom(_box(e).get_center())
			_hurt()
	things = things.filter(func(e): return e.hp > 0 and e.p.x > cam - 80 and e.p.y > ceil_y(e.p.x) - 30)

## Zone touchée de chaque engin (p est au sol pour ceux qui y sont posés).
func _box(e: Dictionary) -> Rect2:
	match e.k:
		"rocket": return Rect2(e.p.x - 11, e.p.y - 46, 22, 46)
		"tank": return Rect2(e.p.x - 27, e.p.y - 38, 54, 38)
		"turret": return Rect2(e.p.x - 24, e.p.y - 40, 48, 40)
		"hang": return Rect2(e.p.x - 24, e.p.y, 48, 40)
		"spike": return Rect2(e.p.x - 12, e.p.y - 8, 24, 58)
		"bat": return Rect2(e.p.x - 15, e.p.y - 11, 30, 22)
		"core": return Rect2(e.p.x - 85, e.p.y - 130, 170, 130)
	return Rect2(e.p.x - 22, e.p.y - 17, 44, 34)

func _shots(delta: float) -> void:
	for l in lasers:
		l.p += (l.v + Vector2(SCROLL, 0)) * delta
		if l.p.y > floor_y(l.p.x) or l.p.y < ceil_y(l.p.x):
			l.n -= 1
			l.v.y = absf(l.v.y) * (-1.0 if l.p.y > floor_y(l.p.x) else 1.0)
			l.p.y = clampf(l.p.y, ceil_y(l.p.x) + 2.0, floor_y(l.p.x) - 2.0)
			if l.n < 0:
				fx.burst(l.p, Color("7fd0c8"), 4, 120.0, 3.0)
				l.p.x = INF
		elif _strike(l.p, 8.0, 1) or doors.any(func(d): return absf(d.x - l.p.x) < 18.0 and absf(l.p.y - door_y(d)) > 80.0):
			l.p.x = INF
	lasers = lasers.filter(func(l): return l.p.x < cam + PW + 40)
	var bits: Array = []
	for b in bombs:
		b.v.y += 520.0 * delta
		b.v.x = maxf(b.v.x - 60.0 * delta, 90.0)
		b.p += b.v * delta
		if b.p.y > floor_y(b.p.x) or _strike(b.p, 6.0, 0):
			fx.boom(b.p, 0.8)
			_strike(b.p, 34.0, 4)
			if rules.gun == "cluster" and not b.has("bit"):
				for i in 4:
					bits.append({"p": b.p - Vector2(0, 14), "v": Vector2(SCROLL * 0.6 + [-150.0, -50.0, 60.0, 170.0][i], -250.0), "bit": true})
			b.p.y = INF
	bombs = bombs.filter(func(b): return b.p.y < PH) + bits
	for s in shots:
		s.p += s.v * delta
		if invuln <= 0.0 and s.p.distance_to(pos + Vector2(cam, 0)) < 19.0:
			s.p.y = INF
			_hurt()
	shots = shots.filter(func(s): return s.p.y < floor_y(s.p.x) and s.p.y > ceil_y(s.p.x) and s.p.x > cam - 20)

## Touche le premier engin à portée. Renvoie vrai si quelque chose est touché.
func _strike(p: Vector2, r: float, dmg: int) -> bool:
	for e in things:
		if e.hp <= 0 or not _box(e).grow(r).has_point(p):
			continue
		if dmg > 0:
			e.hp -= dmg
			Sfx.play("metal", 1.0, -6.0)
			fx.burst(p, Color("ffd27a"), 6, 160.0, 3.0)
		if e.hp <= 0:
			var c := _box(e).get_center()
			fx.boom(c, 1.2)
			if e.k == "tank":
				fuel = minf(100.0, fuel + 32.0)
				fx.popup(c + Vector2(0, -20), "+FUEL", Color("ffcc44"))
				if rules.fuel == "fix" and hits < 4:
					hits += 1
					Sfx.play("life")
				elif rules.fuel == "boom":
					fx.boom(c, 3.0)
					fx.ring(c, Color("ffb04a"), 150.0)
					for q in things:
						if q != e and q.hp > 0 and q.k != "core" and _box(q).get_center().distance_to(c) < 170.0:
							q.hp = 0
							fx.boom(_box(q).get_center())
							GameManager.add_score(5)
					if c.distance_to(pos + Vector2(cam, 0)) < 82.0 and invuln <= 0.0:
						_hurt()
			elif e.k == "core":
				for i in 5:
					fx.boom(c + Vector2(rng.randf_range(-70, 70), rng.randf_range(-60, 50)), 1.6)
				fx.shake(16.0)
				finished = true
				GameManager.add_score(200)
				level_won.emit()
			GameManager.add_score(5)
			maw = maxf(-10.0, maw - 14.0)
		return true
	return false

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.4
	fx.boom(pos + Vector2(cam, 0), 1.4)
	fx.shake(12.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _ground(h: Array, dir: float) -> void:
	# Bandes de roche, de la surface vers la profondeur.
	for band in [[0.0, "8fe0d0"], [5.0, "2f8f8a"], [20.0, "226a72"], [52.0, "184a58"], [100.0, "10323f"]]:
		var edge := PH + 30.0 if dir > 0 else -30.0
		var pts := PackedVector2Array([Vector2(-20, edge)])
		var first := int((cam - 20) / STEP)
		for i in range(first, first + 23):
			var x := i * STEP - cam
			var y := _at(h, i * STEP)
			var q: float = y + dir * band[0]
			pts.append(Vector2(x, minf(q, edge - 1) if dir > 0 else maxf(q, edge + 1)))
		pts.append(Vector2(pts[pts.size() - 1].x, edge))
		draw_colored_polygon(pts, Color(band[1]))

func _draw() -> void:
	var o := fx.offset
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(PW, 0), Vector2(PW, PH), Vector2(0, PH)]), PackedColorArray([Color("071420"), Color("071420"), Color("1f5560"), Color("1f5560")]))
	for i in 40:
		draw_circle(Vector2(fposmod(i * 211.0 - cam * 0.05, PW), fposmod(i * 67.0, 300)), 1.2, Color(0.7, 1, 0.95, 0.25 + 0.25 * sin(t * 2 + i)))
	for i in 7:
		var x := fposmod(i * 190.0 - cam * 0.15, 1330.0) - 200
		Sprites.draw(self, ART + "peak.png", Rect2(x, 250 - i % 3 * 40, 280, 300 + i % 3 * 40), Color(0.12, 0.34, 0.4))
	for i in 9:
		var x := fposmod(i * 163.0 - cam * 0.45, 1467.0) - 150
		Sprites.draw(self, ART + "rock.png", Rect2(x, 330 - i % 3 * 45, 90, 240), Color(0.2, 0.5, 0.52))
		if cam > length * 0.2:
			Sprites.draw(self, ART + "rockDown.png", Rect2(x + 60, -70 + i % 4 * 22, 80, 210), Color(0.16, 0.42, 0.46))
	draw_set_transform(o)
	_draw_cave(o)
	_draw_things(o)
	_ground(floor_h, 1.0)
	_ground(ceil_h, -1.0)
	for l in lasers:
		Sprites.draw_rotated(self, ART + "shot.png", l.p - Vector2(cam, 0) + o, l.v.angle() + PI / 2, 0.8)
	for b in bombs:
		Sprites.draw_rotated(self, ART + "bomb.png", b.p - Vector2(cam, 0) + o, b.v.angle() + PI / 2, 0.8 if not b.has("bit") else 0.5)
	for s in shots:
		var p: Vector2 = s.p - Vector2(cam, 0) + o
		draw_circle(p, 9, Color(1, 0.4, 0.2, 0.35))
		draw_circle(p, 6, Color("ff7744"))
		draw_circle(p, 3, Color("fff0c0"))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		for k in [-12, 12]:
			Sprites.draw_rotated(self, ART + "flame.png", pos + Vector2(-34, k) + o, PI / 2, 1.0 + 0.25 * sin(t * 40.0 + k))
		Sprites.draw_rotated(self, ART + "ship.png", pos + o, -PI / 2, 0.52)
	draw_set_transform(Vector2.ZERO)
	if rules.goal == "worm":
		_draw_worm(o)
	fx.draw(self, Vector2(-cam, 0) + o)
	_draw_hud()

func _draw_cave(o: Vector2) -> void:
	for d in drafts:
		var x: float = d.x - cam
		if x < -200 or x > PW + 200:
			continue
		for i in 9:
			var px: float = x - d.w / 2.0 + d.w * (i + 0.5) / 9.0
			var q := fposmod((-t if d.up else t) * 260.0 + i * 131.0, 520.0)
			var dir := -1.0 if d.up else 1.0
			draw_line(Vector2(px, q), Vector2(px, q + 46.0 * dir), Color(0.7, 1, 0.95, 0.4), 3.0)
			draw_line(Vector2(px, q + 46.0 * dir), Vector2(px - 7, q + 34.0 * dir), Color(0.7, 1, 0.95, 0.4), 3.0)
			draw_line(Vector2(px, q + 46.0 * dir), Vector2(px + 7, q + 34.0 * dir), Color(0.7, 1, 0.95, 0.4), 3.0)
	for d in doors:
		var x: float = d.x - cam
		if x < -60 or x > PW + 60:
			continue
		var gap := door_y(d)
		for r in [Rect2(x - 17, -10, 34, gap - 80.0 + 10), Rect2(x - 17, gap + 80.0, 34, PH - gap)]:
			draw_rect(r, Color("c88a3a"))
			draw_rect(Rect2(r.position + Vector2(5, 0), Vector2(8, r.size.y)), Color("f0c06a"))
		for y in [gap - 80.0, gap + 80.0]:
			draw_rect(Rect2(x - 23, y - 7, 46, 14), Color("ff5a3a") if fmod(t, 0.5) < 0.25 else Color("ffd24a"))
	for q in parcels:
		var p: Vector2 = q.p - Vector2(cam, 0)
		if p.x < PW + 40:
			p.y += sin(t * 3.0 + q.p.x) * 4.0
			draw_circle(p, 25.0 + sin(t * 5.0) * 2.0, Color(1, 0.9, 0.5, 0.2))
			draw_rect(Rect2(p - Vector2(15, 12), Vector2(30, 24)), Color("d09a5a"))
			draw_rect(Rect2(p - Vector2(15, 12), Vector2(30, 24)), Color("5a3a1a"), false, 2.0)
			draw_rect(Rect2(p - Vector2(3, 12), Vector2(6, 24)), Color("ff6a5a"))

func _draw_worm(o: Vector2) -> void:
	var c := Vector2(maw - 60.0, clampf(pos.y, 130, 410)) + o
	for i in 5:
		draw_circle(c - Vector2(60 + i * 62, sin(t * 4.0 - i) * 16.0), 96.0 - i * 3, Color("8a3a6a") if i % 2 == 0 else Color("a04a7a"))
	draw_circle(c, 92, Color("b85a88"))
	draw_circle(c + Vector2(14, 0), 74, Color("3a0a24"))
	var bite := 8.0 + 8.0 * sin(t * 9.0)
	for i in 7:
		var a := -1.25 + i * 0.42
		var p := c + Vector2(14, 0) + Vector2.from_angle(a) * 76.0
		draw_colored_polygon(PackedVector2Array([p + Vector2.from_angle(a + PI / 2) * 11, p - Vector2.from_angle(a + PI / 2) * 11, p - Vector2.from_angle(a) * (26.0 + bite)]), Color("fff2d8"))
	for s in [-1, 1]:
		draw_circle(c + Vector2(-20, s * 62), 15, Color("ffe04a"))
		draw_circle(c + Vector2(-15, s * 62), 7, Color("2a0a1a"))

func _draw_things(o: Vector2) -> void:
	for e in things:
		var p: Vector2 = e.p - Vector2(cam, 0)
		if p.x > PW + 140 or e.hp <= 0:
			continue
		match e.k:
			"rocket":
				if e.go:
					Sprites.draw_rotated(self, ART + "flame.png", p + Vector2(0, 8) + o, PI, 1.1 + 0.3 * sin(t * 50.0))
					draw_set_transform(o)
				Sprites.draw(self, ART + "rocket.png", Rect2(p.x - 12, p.y - 48, 24, 50))
			"tank":
				Sprites.draw(self, ART + "tank.png", Rect2(p.x - 29, p.y - 37, 58, 39), Color(1.25, 0.95, 0.35))
				UiTheme.text(self, p + Vector2(1, -6), "FUEL", 9, Color("ffe9a0"), 0)
			"turret":
				Sprites.draw(self, ART + "turret.png", Rect2(p.x - 26, p.y - 32, 52, 34), Color(1.2, 0.7, 0.75))
				draw_circle(p + Vector2(0, -32), 7, Color("ff5544") if e.t > 2.5 else Color("772233"))
			"hang":
				draw_set_transform(p + o, PI)
				Sprites.draw(self, ART + "turret.png", Rect2(-26, -32, 52, 34), Color(1.2, 0.7, 0.75))
				draw_set_transform(o)
				draw_circle(p + Vector2(0, 32), 7, Color("ff5544") if e.t > 2.5 else Color("772233"))
			"spike":
				var w := sin(t * 40.0) * 2.0 if not e.go and e.p.x - cam - pos.x < 260.0 else 0.0
				draw_colored_polygon(PackedVector2Array([p + Vector2(-15 + w, -10), p + Vector2(15 + w, -10), p + Vector2(w, 52)]), Color("bff0e8"))
				draw_colored_polygon(PackedVector2Array([p + Vector2(2 + w, -10), p + Vector2(15 + w, -10), p + Vector2(w, 52)]), Color("4fa8a4"))
			"bat":
				var flap := sin(e.t * 22.0) * 11.0
				for s in [-1, 1]:
					draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(s * 15, -9 - flap * 0.6), p + Vector2(s * 25, 3 - flap), p + Vector2(s * 12, 4), p + Vector2(0, 7)]), Color("c070e0"))
				draw_circle(p, 8, Color("7a3a9a"))
				draw_circle(p + Vector2(-4, -2), 2.5, Color("ffe04a"))
				draw_circle(p + Vector2(3, -2), 2.5, Color("ffe04a"))
			"ufo":
				draw_set_transform(p + o, sin(e.t * 3) * 0.2, Vector2(0.52, 0.32))
				draw_texture(Sprites.tex(ART + "ufo.png"), Vector2(-45, -45))
				draw_set_transform(o)
			"meteor":
				for k in 4:
					draw_circle(p + Vector2(14 + k * 13, sin(t * 20 + k) * 3), 14 - k * 3, Color(1, 0.5, 0.15, 0.4 - k * 0.08))
				Sprites.draw_rotated(self, ART + "meteor.png", p + o, e.t * -4.0, 0.95, Color(1.3, 0.9, 0.8))
				draw_set_transform(o)
			"core":
				Sprites.draw(self, ART + "module.png", Rect2(p.x - 95, p.y - 74, 190, 78), Color(1, 0.9, 0.9))
				Sprites.draw(self, ART + "dome.png", Rect2(p.x - 90, p.y - 146, 180, 84), Color(1, 0.75, 0.75))
				var beat := 0.5 + 0.5 * sin(t * 6.0)
				draw_circle(p + Vector2(0, -102), 17 + beat * 4, Color(1, 0.2, 0.2, 0.4))
				draw_circle(p + Vector2(0, -102), 12, Color("ff4444"))
				if e.hp < 16:
					UiTheme.bar(self, Rect2(p.x - 60, p.y - 172, 120, 8), e.hp / 16.0, Color("ff5544"))

func _draw_hud() -> void:
	for i in hits:
		Sprites.draw_rotated(self, ART + "ship.png", Vector2(28 + i * 40, 22), PI, 0.26)
	UiTheme.text(self, Vector2(560, 27), "FUEL", 12, Color("ffcc44"), 1)
	UiTheme.bar(self, Rect2(572, 14, 200, 13), fuel / 100.0, Color("ffcc44") if fuel > 30 else Color("ff4433") if fmod(t, 0.4) < 0.25 else Color("ffaa88"))
	if rules.goal == "mail":
		UiTheme.text(self, Vector2(440, 27), ("COLIS %d/%d" if SaveSystem.lang == "fr" else "PARCELS %d/%d") % [got, need], 14, Color("ffe9a0"), 1)
		return
	UiTheme.text(self, Vector2(240, 27), "BASE", 12, Color("8fe0d0"), 1)
	UiTheme.bar(self, Rect2(252, 14, 200, 13), cam / length, Color("8fe0d0"))
