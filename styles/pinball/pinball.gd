extends StyleBase
## Flipper : la variation choisit la table, les billes, ce qu'il faut réussir et une bizarrerie de pesanteur ou de flippers.

const INFO := {
	"sides": true,
	"title": "Flipper",
	"title_en": "Pinball",
	"fr": "Gauche/droite : flippers   Espace (maintenir, relâcher) : lancer",
	"en": "Left/right: flippers   Space (hold, release): launch",
	"goal_fr": "Remplis l'objectif affiché avant de perdre toutes tes billes.",
	"goal_en": "Complete the goal on display before you lose every ball.",
}

const RULES := {
	"table": [["ufos", "", ""], ["bank", "cibles à abattre", "drop targets"], ["pegs", "forêt de plots", "peg forest"], ["hole", "un trou noir avale et recrache", "a black hole swallows and spits"]],
	"balls": [["three", "", ""], ["double", "deux billes à la fois", "two balls at once"], ["single", "une bille : marquer rallume le filet", "one ball: scoring relights the save"]],
	"aim": [["points", "", ""], ["lights", "allume le haut ; un flipper décale les lumières", "light the top; flippers shift the lights"], ["hunt", "touche la soucoupe allumée", "hit the lit saucer"]],
	"twist": [["none", "", ""], ["moon", "pesanteur lunaire", "moon gravity"], ["tilt", "la table penche et balance", "the table sways"], ["short", "petits flippers, plot sauveur", "short flippers, center post"], ["magnet", "un aimant attire la bille", "a magnet pulls the ball"]],
}
const HUNT_LEN := 9.0         # la soucoupe allumée change après ce temps
const HOLE_R := 20.0
const PEG_R := 7.0
@onready var bg: ParallaxBG = $ParallaxBG

const L := 280.0
const LANE := 640.0  # couloir de lancement entre LANE et RIGHT
const RIGHT := 676.0
const R := 8.0
const G := 620.0
const MAX_V := 900.0
const STEPS := 10
const FLIP_LEN := 70.0
const FLIP_SPEED := 17.0
const REST := 0.48
const UP := -0.5
const ART := "res://assets/sprites/pinball/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var walls: Array = []  # {a, b, e} ; e = rebond
var slings: Array = []  # {a, b, flash}
var bumpers: Array = []  # {pos, r, flash}
var targets: Array = []  # {pos, lit} : couloirs du haut
var flippers: Array = []  # {pivot, side, angle, speed}
var ball := Vector2.ZERO
var vel := Vector2.ZERO
var in_lane := true
var balls := 3
var plunger := 0.0
var saved := false  # chaque bille n'est rendue qu'une fois
var lane_t := 0.0  # la bille part seule après 12 s
var saver := 0.0  # secondes pendant lesquelles une bille perdue est rendue
var points := 0
var target := 3000
var bonus := 1
var msg := ""
var msg_t := 0.0
var fx := Fx.new()
var clock := 0.0
var trail: Array = []

var rules: Dictionary = {}
var spare: Array = []         # autres billes en jeu : {p, v}
var held: Array = []          # billes dans le trou noir : {t}
var drops: Array = []         # cibles à abattre : {pos, up, t}
var pegs: Array = []
var hole := Vector2.INF
var hole_cd := 0.0
var magnet := Vector2.INF
var post := Vector2.INF
var flip_len := FLIP_LEN
var lit := 0                  # soucoupe à toucher
var lit_t := HUNT_LEN
var hunts := 0
var stuck_at := Vector2.ZERO
var stuck_t := 0.0
var best_step := 0            # progrès déjà récompensés (bille unique)
var rounds := 0
var need := 1
var awake := false            # un flipper a frappé la bille : sans ça, pas de victoire

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1717
	palette = data.params.get("palette", {})
	bg.visible = false
	rules = data.params.rules
	target = 1600 + rng.randi_range(0, 3) * 400
	if rules.balls == "double":
		target = int(target * 1.5 / 100.0) * 100
	elif rules.balls == "single":
		balls = 1
		target = int(target * 0.75 / 100.0) * 100
	if rules.twist in ["short", "tilt"] or rules.table == "pegs":
		target = int(target * 0.8 / 100.0) * 100
	_wall([Vector2(L, 420), Vector2(L, 100), Vector2(L + 30, 50), Vector2(L + 90, 22), Vector2(RIGHT - 80, 22), Vector2(RIGHT - 28, 46), Vector2(RIGHT, 100), Vector2(RIGHT, 540)], 0.45)
	_wall([Vector2(LANE, 540), Vector2(LANE, 130)], 0.45)
	# Couloirs qui ramènent la bille vers les flippers
	_wall([Vector2(L, 420), Vector2(L + 92, 470)], 0.2)
	_wall([Vector2(LANE, 420), Vector2(LANE - 92, 470)], 0.2)
	slings = [{"a": Vector2(L + 48, 330), "b": Vector2(L + 92, 405), "flash": 0.0}, {"a": Vector2(LANE - 92, 405), "b": Vector2(LANE - 48, 330), "flash": 0.0}]
	_wall([Vector2(L + 48, 330), Vector2(L + 48, 380), Vector2(L + 92, 405)], 0.4)
	_wall([Vector2(LANE - 48, 330), Vector2(LANE - 48, 380), Vector2(LANE - 92, 405)], 0.4)
	var mid := (L + LANE) / 2
	var spread := rng.randf_range(58, 78)
	var low := rng.randf_range(205, 235)
	bumpers = [
		{"pos": Vector2(mid - spread, 150), "r": 25.0, "flash": 0.0},
		{"pos": Vector2(mid + spread, 150), "r": 25.0, "flash": 0.0},
		{"pos": Vector2(mid + rng.randf_range(-20, 20), low), "r": 25.0, "flash": 0.0},
	]
	for i in 3:
		targets.append({"pos": Vector2(mid - 60 + i * 60, 72), "lit": false})
	for x in [mid - 90, mid - 30, mid + 30, mid + 90]:
		_wall([Vector2(x, 60), Vector2(x, 86)], 0.4)
	flippers = [{"pivot": Vector2(L + 92, 474), "side": 1, "angle": REST, "speed": 0.0}, {"pivot": Vector2(LANE - 92, 474), "side": -1, "angle": REST, "speed": 0.0}]
	_build_table(mid)
	_new_ball()

## Ce que la variation ajoute sur la table.
func _build_table(mid: float) -> void:
	match rules.table:
		"bank":
			for k in 3:
				drops.append({"pos": Vector2(L + 16, 190.0 + k * 34.0), "up": true, "t": 0.0})
				drops.append({"pos": Vector2(LANE - 16, 190.0 + k * 34.0), "up": true, "t": 0.0})
		"pegs":
			bumpers.pop_back()
			for r in 2:
				for c in 5 - r % 2:
					pegs.append(Vector2(mid + (c - (4 - r % 2) / 2.0) * 58.0, 232.0 + r * 40.0))
		"hole":
			hole = Vector2(mid + (-95.0 if rng.randf() < 0.5 else 95.0), 268.0)
	match rules.twist:
		"short":
			flip_len = 60.0
			post = Vector2(mid, 512.0)
		"magnet":
			magnet = Vector2(mid, 345.0)
	match rules.aim:
		"lights":
			need = 2 if rules.balls != "single" and not rules.twist in ["tilt", "short"] else 1
		"hunt":
			need = (7 if rules.balls != "double" else 10) - (1 if rules.table == "pegs" else 0)
	lit = rng.randi_range(0, bumpers.size() - 1)

func _goal_done() -> bool:
	if not awake:
		return false
	match rules.aim:
		"lights":
			return rounds >= need
		"hunt":
			return hunts >= need
	return points >= target

func lit_count() -> int:
	return targets.filter(func(t: Dictionary) -> bool: return t.lit).size()

func gravity() -> Vector2:
	match rules.twist:
		"moon":
			return Vector2(0, 340)
		"tilt":
			return Vector2(sin(clock * 0.9) * 170.0, 600)
	return Vector2(0, G)

func _table_rules(delta: float) -> void:
	hole_cd = maxf(0.0, hole_cd - delta)
	# une bille coincée finit par être secouée
	if in_lane or ball.distance_to(stuck_at) > 14.0:
		stuck_at = ball
		stuck_t = 0.0
	stuck_t += delta
	if stuck_t > 2.0:
		stuck_t = 0.0
		vel = Vector2(rng.randf_range(-260, 260), 260.0)
		fx.shake(6.0)
		Sfx.play("bump")
	for d in drops:
		d.t = maxf(0.0, d.t - delta)
	if rules.aim == "hunt" and not in_lane:
		lit_t -= delta
		if lit_t <= 0.0:
			_relight()
	for h in held:
		h.t -= delta
		if h.t <= 0.0:
			h.out = true
			hole_cd = 0.8
			Sfx.play("throw", 1.3)
			fx.ring(hole, Color("c080ff"), 60.0)
			spare.append({"p": hole + Vector2(0, -2), "v": Vector2(rng.randf_range(-260, 260), -rng.randf_range(380, 560))})
	held = held.filter(func(h: Dictionary) -> bool: return not h.has("out"))

func _relight() -> void:
	lit_t = HUNT_LEN
	lit = (lit + rng.randi_range(1, bumpers.size() - 1)) % bumpers.size()

## Ce que la bille courante touche en plus. Renvoie vrai si le trou noir l'avale.
func _extras(dt: float) -> bool:
	for q in pegs:
		if _round(q, PEG_R, 0.62, 0.0) and vel.length() > 80.0:
			_score(10)
	if post != Vector2.INF and _round(post, 9.0, 0.7, 260.0):
		Sfx.play("tap")
	for d in drops:
		if d.up and absf(ball.y - d.pos.y) < 17.0 and absf(ball.x - d.pos.x) < R + 7.0:
			d.up = false
			d.t = 0.2
			vel.x = absf(vel.x) * 0.7 * (1.0 if d.pos.x < 460.0 else -1.0) + (90.0 if d.pos.x < 460.0 else -90.0)
			Sfx.play("coin", 0.8)
			fx.burst(d.pos, Color("7dffb0"), 8, 200, 4)
			_score(80)
			if drops.all(func(x: Dictionary) -> bool: return not x.up):
				for x in drops:
					x.up = true
				Sfx.play("life")
				msg = "TOUTES ! +500" if SaveSystem.lang == "fr" else "CLEARED! +500"
				msg_t = 1.5
				_score(500)
	if magnet != Vector2.INF and not in_lane:
		var to := magnet - ball
		if to.length() < 130.0 and to.length() > 12.0:
			vel += to.normalized() * 560.0 * (1.0 - to.length() / 130.0) * dt
	if hole != Vector2.INF and hole_cd <= 0.0:
		var to := hole - ball
		if to.length() < 62.0:
			vel += to.normalized() * 1100.0 * dt
		if to.length() < HOLE_R - 4.0:
			held.append({"t": 1.1})
			hole_cd = 0.3
			Sfx.play("teleport")
			_score(150)
			fx.popup(hole + Vector2(0, -24), "+%d" % (150 * bonus), Color("d8a0ff"), 16)
			return true
	return false

## Choc sur un plot rond.
func _round(at: Vector2, r: float, e: float, kick: float) -> bool:
	var d := ball - at
	if d.length() >= r + R or d == Vector2.ZERO:
		return false
	var n := d.normalized()
	ball = at + n * (r + R)
	if vel.dot(n) < 0.0:
		vel -= n * vel.dot(n) * (1.0 + e)
		vel += n * kick
	return true

## La bille courante quitte la table ; une autre prend sa place s'il en reste. Renvoie faux s'il n'y en a plus.
func _next_ball() -> bool:
	if spare.is_empty():
		return false
	ball = spare[0].p
	vel = spare[0].v
	spare.pop_front()
	trail.clear()
	return true

func _wall(pts: Array, e: float) -> void:
	for i in pts.size() - 1:
		walls.append({"a": pts[i], "b": pts[i + 1], "e": e})

func _new_ball() -> void:
	ball = Vector2((LANE + RIGHT) / 2, 500)
	trail.clear()
	vel = Vector2.ZERO
	in_lane = true
	plunger = 0.0
	lane_t = 0.0

func tip(f: Dictionary) -> Vector2:
	return f.pivot + Vector2(cos(f.angle) * f.side, sin(f.angle)) * flip_len

func _score(n: int) -> void:
	points += n * bonus
	GameManager.add_score(n * bonus / 25)

func _physics_process(delta: float) -> void:
	queue_redraw()
	msg_t = maxf(0.0, msg_t - delta)
	clock += delta
	fx.update(delta)
	if ball != Vector2.INF:
		trail.push_front(ball)
	trail.resize(mini(trail.size(), 9))
	for b in bumpers + slings:
		b.flash = maxf(0.0, b.flash - delta)
	if finished:
		return
	_table_rules(delta)
	if in_lane:
		lane_t += delta
		if lane_t > 12.0 and plunger == 0.0:
			plunger = 0.7
		elif Input.is_action_pressed("ui_accept"):
			plunger = minf(1.0, plunger + delta * 1.1)
		elif plunger > 0.0:
			Sfx.play("throw")
			vel = Vector2(0, -lerpf(500, 1000, plunger))
			in_lane = false
			if not saved:
				saver = 26.0 if rules.balls != "single" else 45.0
			elif rules.balls == "single":
				saver = 20.0
			plunger = 0.0
			if rules.balls == "double":
				spare.append({"p": Vector2(L + 120, 200), "v": Vector2(rng.randf_range(-120, 120), -200)})
		for f in flippers:
			_turn(f, delta)
		return
	saver = maxf(0.0, saver - delta)
	# bille unique : chaque progrès rallume le filet pour un moment
	var step := points / 500 + hunts + rounds + lit_count()
	if rules.balls == "single" and step > best_step:
		best_step = step
		saver = maxf(saver, 14.0)
	for i in STEPS:
		for f in flippers:
			_turn(f, delta / STEPS)
		if ball != Vector2.INF:
			_move(delta / STEPS)
			if _extras(delta / STEPS):
				ball = Vector2.INF
		for s in spare:
			var main := [ball, vel]
			ball = s.p
			vel = s.v
			_move(delta / STEPS)
			s.gone = _extras(delta / STEPS) or ball.y > 560.0
			s.p = ball
			s.v = vel
			ball = main[0]
			vel = main[1]
		spare = spare.filter(func(s: Dictionary) -> bool: return not s.gone)
	if ball == Vector2.INF:
		_next_ball()
	elif ball.y > 560:
		if not _next_ball():
			if held.is_empty():
				_lost()
			else:
				ball = Vector2.INF
	elif ball.x > LANE and ball.y > 495 and vel.length() < 60:
		_new_ball()  # lancer trop faible : la bille est redescendue
	if _goal_done() and not finished:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

func _turn(f: Dictionary, dt: float) -> void:
	var up := Input.is_action_pressed("ui_left" if f.side == 1 else "ui_right")
	if up and f.angle == REST:
		Sfx.play("switch", 0.7, 3.0)
		if rules.aim == "lights":
			# comme sur les vraies tables, chaque flipper décale les couloirs allumés
			var on := targets.map(func(t: Dictionary) -> bool: return t.lit)
			for i in 3:
				targets[i].lit = on[(i + f.side + 3) % 3]
	var next := move_toward(f.angle, UP if up else REST, FLIP_SPEED * dt)
	f.speed = (next - f.angle) / dt
	f.angle = next

func _lost() -> void:
	if saver > 0.0:
		Sfx.play("ok")
		saved = true
		saver = 0.0
		msg = "BILLE RENDUE" if SaveSystem.lang == "fr" else "BALL SAVED"
		msg_t = 1.5
		_new_ball()
		return
	Sfx.play("down")
	balls -= 1
	saved = false
	if balls <= 0:
		finished = true
		level_lost.emit()
	else:
		_new_ball()

func _move(dt: float) -> void:
	vel += (gravity() if ball.x < LANE else Vector2(0, G)) * dt
	vel = vel.limit_length(MAX_V if ball.x < LANE else 1100.0)
	ball += vel * dt
	for w in walls:
		_hit(w.a, w.b, R + 3, w.e, Vector2.ZERO)
	# La bille sort du couloir de lancement et ne peut pas y retomber.
	if ball.x > LANE - 4 and ball.y < 130 and vel.x > -60 and vel.y > -200:
		vel.x -= 900 * dt
	for s in slings:
		if _hit(s.a, s.b, R + 4, 0.5, Vector2.ZERO):
			var n: Vector2 = (s.b - s.a).orthogonal().normalized()
			vel += (n if n.y < 0 else -n) * 330
			s.flash = 0.15
			Sfx.play("pluck")
			fx.burst(ball, Color("ff8ae0"), 6, 200, 4)
			_score(20)
	for b in bumpers:
		var d: Vector2 = ball - b.pos
		if d.length() < b.r + R:
			var n := d.normalized() if d != Vector2.ZERO else Vector2.UP
			ball = b.pos + n * (b.r + R)
			vel = vel.bounce(n) if vel.dot(n) < 0 else vel
			vel = n * maxf(vel.dot(n), 380) + n.orthogonal() * vel.dot(n.orthogonal())
			b.flash = 0.15
			Sfx.play("zap", 1.4)
			fx.ring(b.pos, Color("fff2a0"), 46)
			fx.burst(ball, Color("ffd84a"), 7, 240, 4)
			fx.popup(b.pos + Vector2(0, -20), "+%d" % (50 * bonus), Color("ffe66b"), 14)
			fx.shake(3)
			_score(50)
			if rules.aim == "hunt" and bumpers.find(b) == lit:
				hunts += 1
				fx.popup(b.pos + Vector2(0, -44), "%d/%d" % [mini(hunts, need), need], Color("7dff8a"), 22)
				Sfx.play("coin")
				_relight()
	for f in flippers:
		var q := Geometry2D.get_closest_point_to_segment(ball, f.pivot, tip(f))
		var arm: Vector2 = q - f.pivot
		if _hit(f.pivot, tip(f), R + 7, 0.25, Vector2(-arm.y, arm.x) * f.speed * f.side) and f.speed != 0.0:
			awake = true
	for t in targets:
		if not t.lit and ball.distance_to(t.pos) < 20:
			t.lit = true
			Sfx.play("select")
			fx.ring(t.pos, Color("ffee55"), 34)
			_score(100)
			if targets.all(func(x): return x.lit):
				for x in targets:
					x.lit = false
				Sfx.play("life")
				bonus = mini(bonus + 1, 5)
				rounds += 1
				msg = "BONUS x%d" % bonus
				msg_t = 1.5
				_score(300)

## Choc de la bille sur un segment dont le point touché bouge à la vitesse surf.
func _hit(a: Vector2, b: Vector2, dist: float, e: float, surf: Vector2) -> bool:
	var d := ball - Geometry2D.get_closest_point_to_segment(ball, a, b)
	if d.length() >= dist or d == Vector2.ZERO:
		return false
	var n := d.normalized()
	ball += n * (dist - d.length())
	var into := (vel - surf).dot(n)
	if into >= 0.0:
		return false
	vel -= n * into * (1.0 + e)
	return true

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	var night := Sprites.tex(ART + "bg.png")
	for y in 3:
		for x in 5:
			draw_texture_rect(night, Rect2(x * 256 - fposmod(clock * 6, 256), y * 256, 256, 256), false)
	for m in [["meteor1", 120, 420, 0.2], ["meteor2", 820, 300, -0.3], ["meteor1", 900, 470, 0.15]]:
		Sprites.draw_rotated(self, ART + m[0] + ".png", Vector2(m[1], m[2] + sin(clock * 0.7 + m[1]) * 8), clock * m[3], 0.9)
	draw_set_transform(fx.offset)
	# Table
	Art.panel(self, Rect2(L - 16, 4, RIGHT - L + 32, 560), Color("7a3bd0"), Color("d9b8ff"), 40, 4, 16)
	var table := PackedVector2Array([Vector2(L, 540), Vector2(L, 100), Vector2(L + 30, 50), Vector2(L + 90, 22), Vector2(RIGHT - 80, 22), Vector2(RIGHT - 28, 46), Vector2(RIGHT, 100), Vector2(RIGHT, 540)])
	draw_polygon(table, PackedColorArray([Color("0a1038"), Color("2b2a80"), Color("35309a"), Color("3f36ac"), Color("3f36ac"), Color("35309a"), Color("2b2a80"), Color("0a1038")]))
	var mid := (L + LANE) / 2
	Art.glow(self, Vector2(mid, 180), 170, Color(0.7, 0.4, 1, 0.35))
	# Planète peinte sur la table
	Art.ball(self, Vector2(mid, 345), 46, Color("4a58c8"))
	draw_set_transform(Vector2(mid, 345) + fx.offset, -0.3, Vector2(1, 0.28))
	draw_arc(Vector2.ZERO, 70, 0, PI, 30, Color("8f9cff99"), 9, true)
	draw_set_transform(fx.offset)
	for i in 3:
		var on := int(clock * 5) % 3 == i
		for k in [-1, 1]:
			var q := Vector2(mid + k * 34, 440 - i * 20)
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -7), q + Vector2(8, 5), q + Vector2(-8, 5)]), Color("5cf0ff") if on else Color("31508f"))
	for k in [[L, 1], [LANE, -1]]:
		draw_polygon(PackedVector2Array([Vector2(k[0], 420), Vector2(k[0] + 92 * k[1], 470), Vector2(k[0] + 92 * k[1], 540), Vector2(k[0], 540)]), PackedColorArray([Color("8a4be0"), Color("6a35b8"), Color("35186a"), Color("35186a")]))
	for s in slings:
		var x: float = L + 48 if s.a.x < 460 else LANE - 48
		var hot: bool = s.flash > 0
		if hot:
			Art.glow(self, (s.a + s.b) / 2, 60, Color("ff8ae0"))
		draw_polygon(PackedVector2Array([s.a, s.b, Vector2(x, 380)]), PackedColorArray([Color("ff5cc0"), Color("ffa0dc") if hot else Color("c02f8f"), Color("7a1c66")]))
	for w in walls:
		draw_line(w.a, w.b, Color("3d3f78"), 9.0, true)
		draw_circle(w.a, 4.5, Color("3d3f78"))
		draw_circle(w.b, 4.5, Color("3d3f78"))
	for w in walls:
		draw_line(w.a, w.b, Color("cfd8ff"), 4.0, true)
		draw_circle(w.a, 2, Color("cfd8ff"))
		draw_circle(w.b, 2, Color("cfd8ff"))
	for t in targets:
		if t.lit:
			Art.glow(self, t.pos, 30, Color("ffe64a"))
		Art.ball(self, t.pos, 12, Color("ffe64a") if t.lit else Color("545a96"))
	for i in bumpers.size():
		var b: Dictionary = bumpers[i]
		if b.flash > 0:
			Art.glow(self, b.pos, 56, Color(1, 1, 0.7))
		var z: float = 2.0 * (b.r + 3) / 91.0 * (1.15 if b.flash > 0 else 1.0)
		Sprites.draw_rotated(self, ART + ["ufoRed", "ufoGreen", "ufoYellow"][i] + ".png", b.pos, clock * 0.8, z)
		draw_set_transform(fx.offset)
		UiTheme.text(self, b.pos + Vector2(0, 6), str(50 * bonus), 11, Color.WHITE, 0)
	_draw_extras()
	for f in flippers:
		var t := tip(f)
		for w in [[18.0, Color("7a3a00")], [14.0, Color("ffb52e")]]:
			draw_line(f.pivot, t, w[1], w[0], true)
			draw_circle(f.pivot, w[0] * 0.6, w[1])
			draw_circle(t, w[0] * 0.5, w[1])
		draw_line(f.pivot + Vector2(0, -4), t + Vector2(0, -3), Color("fff0b0"), 3.0, true)
		Art.ball(self, f.pivot, 7, Color("ff5a4a"))
	# Ressort du lanceur
	var spring := 512.0 + plunger * 22
	for i in 6:
		var y := lerpf(spring + 6, 538, i / 5.0)
		draw_line(Vector2(LANE + 9, y), Vector2(RIGHT - 9, y - 3), Color("b8c0dc"), 3)
	Art.block(self, Rect2(LANE + 6, spring - 2, RIGHT - LANE - 12, 9), Color("ff5566"), 4, 3)
	for i in trail.size():
		draw_circle(trail[i], R * (1.0 - i * 0.1), Color(0.7, 0.85, 1, 0.22 - i * 0.022))
	if ball != Vector2.INF:
		Art.ball(self, ball, R + 1.5, Color("e8f0ff"))
	for s in spare:
		Art.ball(self, s.p, R + 1.5, Color("ffd0a0"))
	if saver > 0.0 and not in_lane:
		UiTheme.text(self, Vector2(mid, 532), "BILLE PROTÉGÉE" if fr else "BALL SAVE", 11, Color("66ff99") if fmod(saver, 0.5) > 0.2 else Color("2a7a50"), 0)
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(24, 36, 210, 240), Color("150b38e8"), Color("d9b8ff"), 14, 3)
	var have := points
	var goal := target
	var what := "POINTS"
	if rules.aim == "lights":
		have = rounds
		goal = need
		what = "SÉRIES" if fr else "SETS"
	elif rules.aim == "hunt":
		have = hunts
		goal = need
		what = "SOUCOUPES" if fr else "SAUCERS"
	Art.stat(self, Vector2(44, 70), what, str(have), Color("ffd84a"))
	UiTheme.text(self, Vector2(44, 130), "/ %d" % goal, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(44, 140, 170, 12), clampf(float(have) / goal, 0, 1), Color("ffd84a"))
	UiTheme.text(self, Vector2(44, 192), "BILLES" if fr else "BALLS", 14, Color("c9d2f0"))
	for i in balls:
		Art.ball(self, Vector2(58 + i * 34, 220), 13, Color("e8f0ff"))
	Art.panel(self, Rect2(716, 36, 222, 116), Color("150b38e8"), Color("d9b8ff"), 14, 3)
	UiTheme.text(self, Vector2(734, 68), "3 lumières :" if fr else "3 lights:", 12, Color("c9d2f0"))
	UiTheme.text(self, Vector2(734, 96), "bonus x%d" % mini(bonus + 1, 5), 18, Color("ffee55"))
	for i in 3:
		Art.ball(self, Vector2(744 + i * 30, 126), 10, Color("ffe64a") if targets[i].lit else Color("545a96"))
	if in_lane:
		UiTheme.bar(self, Rect2(716, 500, 200, 24), plunger, Color("ff5566"))
		UiTheme.text(self, Vector2(716, 488), "LANCE !" if fr else "LAUNCH!", 18, Color("66ff99"))
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(mid, 290), msg, 22, Color("fff06a"), 0)
	fx.draw(self)

## Trou noir, cibles, plots, aimant, pente et soucoupe allumée.
func _draw_extras() -> void:
	if magnet != Vector2.INF:
		for i in 3:
			var k := fposmod(-clock * 0.7 + i / 3.0, 1.0)
			draw_arc(magnet, 20.0 + 110.0 * k, 0, TAU, 36, Color(1, 0.35, 0.4, 0.55 * (1.0 - k)), 3.0, true)
		draw_arc(magnet + Vector2(0, -2), 15.0, PI, TAU, 16, Color("1a1626"), 15.0)
		draw_arc(magnet + Vector2(0, -2), 15.0, PI, TAU, 16, Color("ff4a50"), 10.0)
		for k in [-15.0, 15.0]:
			draw_rect(Rect2(magnet + Vector2(k - 5, -2), Vector2(10, 9)), Color("ff4a50"))
			draw_rect(Rect2(magnet + Vector2(k - 5, 7), Vector2(10, 8)), Color.WHITE)
	if hole != Vector2.INF:
		Art.glow(self, hole, 70, Color(0.7, 0.3, 1, 0.6))
		draw_circle(hole, HOLE_R + 3.0, Color("c080ff"))
		draw_circle(hole, HOLE_R, Color("08021a"))
		for i in 3:
			var a := clock * 4.0 + i * TAU / 3.0
			draw_arc(hole, 8.0 + i * 5.0, a, a + 2.2, 12, Color(0.8, 0.5, 1, 0.8), 2.5, true)
		if held.size() > 0:
			Art.ball(self, hole + Vector2(randf_range(-2, 2), 0), R * 0.7, Color("e8f0ff"))
	for d in drops:
		if d.up:
			Art.block(self, Rect2(d.pos - Vector2(6, 14), Vector2(12, 28)), Color("3de08a"), 3, 3)
		else:
			draw_rect(Rect2(d.pos - Vector2(4, 13), Vector2(8, 26)), Color(0.1, 0.25, 0.2, 0.9))
	for q in pegs:
		Art.ball(self, q, PEG_R + 1.0, Color("ffb060"))
	if post != Vector2.INF:
		Art.glow(self, post, 26, Color(0.4, 1, 0.6, 0.5))
		Art.ball(self, post, 10.0, Color("4ae08a"))
	if rules.aim == "hunt":
		var b: Dictionary = bumpers[lit]
		var late := lit_t < 2.0 and int(clock * 8.0) % 2 == 0
		if not late:
			Art.glow(self, b.pos, 62, Color(0.4, 1, 0.5, 0.8))
			draw_arc(b.pos, b.r + 8.0 + 3.0 * sin(clock * 7.0), 0, TAU, 32, Color("7dff8a"), 5.0, true)
	if rules.twist == "tilt":
		# niveau à bulle : de quel côté la bille va partir
		var c := Vector2((L + LANE) / 2, 506)
		var k := sin(clock * 0.9)
		draw_rect(Rect2(c - Vector2(52, 8), Vector2(104, 16)), Color("1a1626"))
		draw_rect(Rect2(c - Vector2(49, 5), Vector2(98, 10)), Color("b8f070"))
		draw_circle(c + Vector2(-k * 40.0, 0), 5.0, Color.WHITE)
		var ar := Vector2(signf(k), 0)
		if absf(k) > 0.25:
			draw_colored_polygon(PackedVector2Array([c + ar * 76.0, c + ar * 60.0 + Vector2(0, -9), c + ar * 60.0 + Vector2(0, 9)]), Color("ffe066"))
