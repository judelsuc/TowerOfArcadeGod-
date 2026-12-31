extends StyleBase

const INFO := {
	"sides": true,
	"title": "Flipper",
	"title_en": "Pinball",
	"fr": "Gauche/droite : flippers   Espace (maintenir, relâcher) : lancer",
	"en": "Left/right: flippers   Space (hold, release): launch",
	"goal_fr": "Marque assez de points avec 3 billes.",
	"goal_en": "Score enough points with 3 balls.",
}

@onready var bg: ParallaxBG = $ParallaxBG

const L := 280.0
const LANE := 640.0  # couloir de lancement entre LANE et RIGHT
const RIGHT := 676.0
const R := 8.0
const G := 620.0
const MAX_V := 900.0
const STEPS := 10
const FLIP_LEN := 66.0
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

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1717
	palette = data.params.get("palette", {})
	bg.visible = false
	target = 1800 + rng.randi_range(0, 3) * 400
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
	_new_ball()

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
	return f.pivot + Vector2(cos(f.angle) * f.side, sin(f.angle)) * FLIP_LEN

func _score(n: int) -> void:
	points += n * bonus
	GameManager.add_score(n * bonus / 25)

func _physics_process(delta: float) -> void:
	queue_redraw()
	msg_t = maxf(0.0, msg_t - delta)
	clock += delta
	fx.update(delta)
	trail.push_front(ball)
	trail.resize(mini(trail.size(), 9))
	for b in bumpers + slings:
		b.flash = maxf(0.0, b.flash - delta)
	if finished:
		return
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
				saver = 13.0
			plunger = 0.0
		for f in flippers:
			_turn(f, delta)
		return
	saver = maxf(0.0, saver - delta)
	for i in STEPS:
		for f in flippers:
			_turn(f, delta / STEPS)
		_move(delta / STEPS)
	if ball.y > 560:
		_lost()
	elif ball.x > LANE and ball.y > 495 and vel.length() < 60:
		_new_ball()  # lancer trop faible : la bille est redescendue
	if points >= target and not finished:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

func _turn(f: Dictionary, dt: float) -> void:
	var up := Input.is_action_pressed("ui_left" if f.side == 1 else "ui_right")
	if up and f.angle == REST:
		Sfx.play("switch", 0.7, 3.0)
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
	vel.y += G * dt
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
	for f in flippers:
		var q := Geometry2D.get_closest_point_to_segment(ball, f.pivot, tip(f))
		var arm: Vector2 = q - f.pivot
		_hit(f.pivot, tip(f), R + 7, 0.25, Vector2(-arm.y, arm.x) * f.speed * f.side)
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
	Art.ball(self, ball, R + 1.5, Color("e8f0ff"))
	if saver > 0.0 and not in_lane:
		UiTheme.text(self, Vector2(mid, 532), "BILLE PROTÉGÉE" if fr else "BALL SAVE", 11, Color("66ff99") if fmod(saver, 0.5) > 0.2 else Color("2a7a50"), 0)
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(24, 36, 210, 240), Color("150b38e8"), Color("d9b8ff"), 14, 3)
	Art.stat(self, Vector2(44, 70), "POINTS", str(points), Color("ffd84a"))
	UiTheme.text(self, Vector2(44, 130), "/ %d" % target, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(44, 140, 170, 12), clampf(float(points) / target, 0, 1), Color("ffd84a"))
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
