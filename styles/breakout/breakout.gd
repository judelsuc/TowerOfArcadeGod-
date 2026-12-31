extends StyleBase

const INFO := {
	"title": "Casse-briques",
	"title_en": "Brick Breaker",
	"fr": "Flèches ou Glisser : raquette   Espace : lancer la balle, tirer",
	"en": "Arrows or Drag: paddle   Space: launch the ball, fire",
	"goal_fr": "Casse toutes les briques sans perdre tes 3 balles.",
	"goal_en": "Break every brick without losing your 3 balls.",
}

const ART := "res://assets/sprites/breakout/"
const L := 150.0
const RIGHT := 810.0
const TOP := 30.0
const PADDLE_Y := 494.0
const R := 9.0
const COLS := 12
const BW := (RIGHT - L) / COLS
const BH := 26.0
const PADDLE_SPEED := 640.0
const POWERS := {
	"wide": ["W", "ff9f2e"], "multi": ["3", "4fc3ff"], "laser": ["L", "ff4a5e"], "slow": ["S", "7ed957"],
}
const COLORS := ["ff4a4a", "ffcf33", "8fd43a", "49bdf0", "9a6bc8", "d8dce4"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var paddle_x := 480.0
var paddle_w := 108.0
var drag_x := -1.0  # position visée par le doigt, -1 si aucun
var balls: Array = []  # {pos, vel, stuck}
var bricks: Array = []  # {rect, hp, metal, color, power, flash}
var powerups: Array = []  # {pos, type}
var lasers: Array = []
var lives := 3
var speed := 370.0
var wide_t := 0.0
var laser_t := 0.0
var slow_t := 0.0
var laser_cd := 0.0
var total := 0
var clock := 0.0
var fx := Fx.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9091
	palette = data.params.get("palette", {})
	_generate(clampi(data.params.get("brick_rows", 5), 4, 6))
	total = bricks.size()
	_new_ball()

## Cinq dessins de mur, toujours symétriques.
func _generate(rows: int) -> void:
	var shape := rng.randi_range(0, 4)
	for r in rows:
		for c in COLS:
			var side := mini(c, COLS - 1 - c)  # 0 au bord, 5 au centre
			var keep: bool = [
				true,
				side >= rows - 1 - r,  # pyramide
				(side + r) % 3 != 2,
				side % 3 != 2,  # colonnes
				absi(side - 3) + absi(r - rows / 2) <= 3,  # deux losanges
			][shape]
			if not keep:
				continue
			var metal := r == rows - 1 and side % 2 == 1
			bricks.append({
				"rect": Rect2(L + c * BW + 1, 78 + r * BH, BW - 2, BH - 2), "hp": 2 if metal else 1, "metal": metal,
				"color": 5 if metal else r % 5, "flash": 0.0,
				"power": POWERS.keys()[rng.randi_range(0, 3)] if rng.randf() < 0.2 else "",
			})

func _new_ball() -> void:
	balls = [{"pos": Vector2(paddle_x, PADDLE_Y - R), "vel": Vector2(0, -1), "stuck": true, "wait": 0.0}]

func _launch() -> bool:
	for b in balls:
		if b.stuck:
			b.stuck = false
			b.vel = Vector2(rng.randf_range(-0.5, 0.5), -1).normalized()
			Sfx.play("throw")
			fx.ring(b.pos, Color.WHITE, 26)
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed and drag_x >= 0.0:
			_launch()
		drag_x = event.position.x if event.pressed else -1.0
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		drag_x = event.position.x

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	for br in bricks:
		br.flash = maxf(0.0, br.flash - delta)
	if finished:
		return
	wide_t = maxf(0.0, wide_t - delta)
	laser_t = maxf(0.0, laser_t - delta)
	slow_t = maxf(0.0, slow_t - delta)
	laser_cd = maxf(0.0, laser_cd - delta)
	speed = minf(speed + delta * 2.0, 480.0)
	paddle_w = move_toward(paddle_w, 170.0 if wide_t > 0.0 else 108.0, 300 * delta)
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if dir != 0:
		paddle_x += dir * PADDLE_SPEED * delta
	elif drag_x >= 0.0:
		paddle_x = move_toward(paddle_x, drag_x, PADDLE_SPEED * 2 * delta)
	paddle_x = clampf(paddle_x, L + paddle_w / 2, RIGHT - paddle_w / 2)
	if Input.is_action_just_pressed("ui_accept") and not _launch():
		_fire()
	if bricks.size() <= 3 and laser_t < 1.0:
		laser_t = 1.0  # évite de chercher longtemps la dernière brique
	for i in 3:
		for b in balls:
			_move_ball(b, delta / 3.0)
	for l in lasers:
		l.pos.y -= 700.0 * delta
		for br in bricks:
			if br.hp > 0 and br.rect.has_point(l.pos):
				_hit_brick(br)
				l.pos.y = -100.0
				break
	_move_powers(delta)
	lasers = lasers.filter(func(l): return l.pos.y > TOP)
	bricks = bricks.filter(func(b): return b.hp > 0)
	balls = balls.filter(func(b): return b.pos.y < 570)
	if bricks.is_empty():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif balls.is_empty():
		lives -= 1
		fx.shake(8)
		fx.boom(Vector2(paddle_x, PADDLE_Y + 6), 1.2)
		if lives <= 0:
			finished = true
			level_lost.emit()
		else:
			wide_t = 0.0
			laser_t = 0.0
			powerups.clear()
			speed = maxf(370.0, speed - 60)
			_new_ball()

func _fire() -> void:
	if laser_t > 0.0 and laser_cd <= 0.0:
		laser_cd = 0.22
		for k in [-1, 1]:
			Sfx.play("laser", 1.2)
			lasers.append({"pos": Vector2(paddle_x + k * (paddle_w / 2 - 12), PADDLE_Y - 8)})

func _move_ball(b: Dictionary, dt: float) -> void:
	if b.stuck:
		b.pos = Vector2(paddle_x, PADDLE_Y - R)
		b.wait += dt
		if b.wait > 8.0:
			_launch()
		return
	b.pos += b.vel * speed * (0.65 if slow_t > 0.0 else 1.0) * dt
	if b.pos.x < L + R or b.pos.x > RIGHT - R:
		Sfx.play("tap", 1.0, -4.0)
		b.pos.x = clampf(b.pos.x, L + R, RIGHT - R)
		b.vel.x = absf(b.vel.x) * (1 if b.pos.x < 480 else -1)
	if b.pos.y < TOP + R:
		Sfx.play("tap", 1.0, -4.0)
		b.pos.y = TOP + R
		b.vel.y = absf(b.vel.y)
	if b.vel.y > 0 and b.pos.y > PADDLE_Y - R and b.pos.y < PADDLE_Y + 14 and absf(b.pos.x - paddle_x) < paddle_w / 2 + R:
		# L'angle dépend de l'endroit touché : 60° au bord de la raquette.
		var rel := clampf((b.pos.x - paddle_x) / (paddle_w / 2), -1, 1)
		b.vel = Vector2.UP.rotated(rel * PI / 3)
		b.pos.y = PADDLE_Y - R
		Sfx.play("pluck")
		fx.puff(b.pos + Vector2(0, R), Color(1, 1, 1, 0.5), 3)
	for br in bricks:
		if br.hp <= 0:
			continue
		var near: Vector2 = b.pos.clamp(br.rect.position, br.rect.end)
		var d: Vector2 = b.pos - near
		if d.length_squared() >= R * R:
			continue
		if absf(d.x) > absf(d.y):
			b.vel.x = absf(b.vel.x) * signf(d.x)
		else:
			var side: float = signf(d.y) if d.y != 0 else -signf(b.vel.y)
			b.vel.y = absf(b.vel.y) * side
		_hit_brick(br)
		break
	if absf(b.vel.y) < 0.25:  # jamais de trajet presque horizontal
		b.vel = Vector2(b.vel.x, 0.25 * (1.0 if b.vel.y >= 0 else -1.0)).normalized()

func _hit_brick(br: Dictionary) -> void:
	br.hp -= 1
	br.flash = 0.12
	var mid: Vector2 = br.rect.get_center()
	if br.hp > 0:
		Sfx.play("metal")
		fx.burst(mid, Color.WHITE, 4, 120, 3)
		return
	fx.burst(mid, Color(COLORS[br.color]), 12, 230, 6)
	fx.popup(mid, "+5", Color(COLORS[br.color]).lightened(0.4), 14)
	GameManager.add_score(5)
	if br.power != "":
		powerups.append({"pos": mid, "type": br.power})

func _move_powers(delta: float) -> void:
	for p in powerups:
		p.pos.y += 130 * delta
		if p.pos.y > PADDLE_Y - 12 and p.pos.y < PADDLE_Y + 26 and absf(p.pos.x - paddle_x) < paddle_w / 2 + 18:
			_apply_power(p.type)
			p.pos.y = 999
	powerups = powerups.filter(func(p): return p.pos.y < 560)

func _apply_power(t: String) -> void:
	Sfx.play("power")
	fx.ring(Vector2(paddle_x, PADDLE_Y), Color(POWERS[t][1]), 70)
	var fr := SaveSystem.lang == "fr"
	fx.popup(Vector2(paddle_x, PADDLE_Y - 30), {
		"wide": "GRANDE RAQUETTE" if fr else "WIDE PADDLE", "multi": "3 BALLES" if fr else "3 BALLS",
		"laser": "LASER : ESPACE" if fr else "LASER: SPACE", "slow": "BALLE LENTE" if fr else "SLOW BALL",
	}[t], Color(POWERS[t][1]).lightened(0.3), 18)
	match t:
		"wide":
			wide_t = 14.0
		"laser":
			laser_t = 10.0
		"slow":
			slow_t = 8.0
		"multi":
			var more: Array = []
			for b in balls:
				if not b.stuck and balls.size() + more.size() < 8:
					for a in [-0.4, 0.4]:
						more.append({"pos": b.pos, "vel": b.vel.rotated(a), "stuck": false})
			balls.append_array(more)

func _capsule(p: Vector2, type: String) -> void:
	var col := Color(POWERS[type][1])
	Art.glow(self, p, 26, Color(col, 0.6))
	Art.block(self, Rect2(p - Vector2(19, 11), Vector2(38, 22)), col, 11, 4)
	UiTheme.text(self, p + Vector2(0, 6), POWERS[type][0], 14, Color.WHITE, 0)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.gradient(self, Rect2(0, 0, 960, 540), Color("0b3a4f"), Color("071425"))
	# Mur d'hexagones qui s'allume par vagues
	for r in 13:
		for c in 21:
			var p := Vector2(c * 48 + (24 if r % 2 else 0), r * 44)
			var wave := 0.5 + 0.5 * sin(clock * 1.3 + p.x * 0.012 + p.y * 0.017)
			Sprites.draw_centered(self, ART + "hexa.png", p, Vector2(48, 48), Color(0.25, 0.75, 0.95, 0.10 + 0.14 * wave))
	draw_set_transform(fx.offset)
	draw_rect(Rect2(L, TOP, RIGHT - L, 510), Color(0.01, 0.04, 0.1, 0.55))
	# Tuyaux de l'arène
	for x in [L - 16, RIGHT]:
		Art.gradient(self, Rect2(x, TOP - 16, 16, 530), Color("dfe7f2"), Color("5f7392"))
		draw_rect(Rect2(x + 3, TOP, 4, 510), Color(1, 1, 1, 0.55))
		draw_rect(Rect2(x, TOP - 16, 16, 530), Color("26364f"), false, 2.0)
		for y in 4:
			Art.block(self, Rect2(x - 3, 90 + y * 130, 22, 24), Color("ff7a3c"), 4, 4)
	Art.block(self, Rect2(L - 16, TOP - 20, RIGHT - L + 32, 20), Color("b9c6da"), 6, 5)
	for br in bricks:
		draw_rect(Rect2(br.rect.position + Vector2(4, 6), br.rect.size), Color(0, 0, 0, 0.35))
	for br in bricks:
		var tint := Color.WHITE if br.flash <= 0.0 else Color(2.2, 2.2, 2.2)
		Sprites.draw(self, ART + ("metal" if br.metal else "brick_%d" % br.color) + ".png", br.rect, tint)
		if br.metal and br.hp == 1:
			var m: Vector2 = br.rect.get_center()
			draw_polyline(PackedVector2Array([m + Vector2(-9, -11), m + Vector2(-2, -3), m + Vector2(-6, 3), m + Vector2(4, 11)]), Color("3a4252"), 2.0)
			draw_polyline(PackedVector2Array([m + Vector2(-2, -3), m + Vector2(9, -6)]), Color("3a4252"), 2.0)
	for p in powerups:
		_capsule(p.pos, p.type)
	for l in lasers:
		Art.glow(self, l.pos, 16, Color(1, 0.3, 0.3))
		draw_line(l.pos, l.pos + Vector2(0, 16), Color("ffd0d0"), 4.0)
	Sprites.draw(self, ART + ("paddle_laser" if laser_t > 0.0 else "paddle") + ".png", Rect2(paddle_x - paddle_w / 2, PADDLE_Y, paddle_w, 22))
	if laser_t > 0.0:
		for k in [-1, 1]:
			Art.block(self, Rect2(paddle_x + k * (paddle_w / 2 - 12) - 4, PADDLE_Y - 9, 8, 14), Color("ff4a5e"), 3, 3)
	for b in balls:
		if not b.stuck:
			for k in 5:
				draw_circle(b.pos - b.vel * (k + 1) * 6.0, R * (0.85 - k * 0.14), Color(0.45, 0.85, 1, 0.22 - k * 0.04))
		Sprites.draw_centered(self, ART + "ball.png", b.pos, Vector2(R, R) * 2.2)
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(8, 60, 118, 206), Color("0a1c33e8"), Color("5fd0ff"), 12, 2)
	Art.stat(self, Vector2(20, 90), "BRIQUES" if fr else "BRICKS", str(bricks.size()), Color("ffd84a"))
	UiTheme.bar(self, Rect2(20, 142, 94, 10), 1.0 - float(bricks.size()) / total, Color("5fd0ff"))
	UiTheme.text(self, Vector2(20, 190), "BALLES" if fr else "BALLS", 14, Color("c9d2f0"))
	for i in lives:
		Sprites.draw_centered(self, ART + "ball.png", Vector2(34 + i * 32, 222), Vector2(24, 24))
	Art.panel(self, Rect2(834, 60, 118, 206), Color("0a1c33e8"), Color("5fd0ff"), 12, 2)
	UiTheme.text(self, Vector2(893, 88), "BONUS", 14, Color("c9d2f0"), 0)
	var names := {"wide": "large" if fr else "wide", "multi": "balles" if fr else "balls", "laser": "laser", "slow": "lent" if fr else "slow"}
	var y := 114.0
	for t in POWERS:
		var left: float = {"wide": wide_t / 14.0, "laser": laser_t / 10.0, "slow": slow_t / 8.0, "multi": 0.0}[t]
		_capsule(Vector2(862, y), t)
		UiTheme.text(self, Vector2(886, y + 5), names[t], 10, Color.WHITE if left > 0.0 else Color("8fa3c0"))
		if left > 0.0:
			UiTheme.bar(self, Rect2(843, y + 13, 100, 5), minf(left, 1.0), Color(POWERS[t][1]))
		y += 38
	if balls.any(func(b): return b.stuck) and not finished:
		UiTheme.text(self, Vector2(480, 400), "ESPACE : LANCER" if fr else "SPACE: LAUNCH", 18, Color(1, 1, 0.6, 0.6 + 0.4 * sin(clock * 6)), 0)
	fx.draw(self)
