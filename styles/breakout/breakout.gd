extends StyleBase

const INFO := {
	"title": "Casse-briques",
	"title_en": "Brick Breaker",
	"fr": "Flèches ou Glisser : raquette   Espace : lancer la balle, tirer",
	"en": "Arrows or Drag: paddle   Space: launch the ball, fire",
	"goal_fr": "Casse les briques sans perdre tes 3 balles.",
	"goal_en": "Break the bricks without losing your 3 balls.",
}
const RULES := {
	"wall": [["classic", "", ""], ["bombs", "briques explosives", "exploding bricks"], ["drift", "les rangées glissent", "sliding rows"],
		["fall", "le mur descend", "the wall is coming down"], ["gems", "vise les 3 joyaux", "only the 3 gems matter"]],
	"ball": [["classic", "", ""], ["moon", "balle lourde qui retombe", "heavy ball that falls back"], ["twin", "deux balles", "two balls"],
		["paint", "la balle ne casse que sa couleur", "the ball only breaks its own color"]],
	"sides": [["wall", "", ""], ["loop", "sortie à gauche, retour à droite", "leave left, come back right"], ["bumper", "champignons de flipper", "pinball bumpers"]],
	"paddle": [["classic", "", ""], ["sticky", "raquette collante", "sticky paddle"], ["split", "raquette trouée", "paddle with a hole"],
		["top", "pas de plafond, deux raquettes", "no ceiling, two paddles"]],
	"bonus": [["caps", "", ""], ["cursed", "capsules piégées", "some capsules are traps"], ["gun", "canon, mais aucun bonus", "a cannon but no bonus"]],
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
	"small": ["!", "7a1fd0"], "fast": ["!", "7a1fd0"],  # pièges
}
const HOLE := 46.0          # trou de la raquette
const TOP_Y := 52.0         # raquette du haut : sa face de dessous
const LINE_Y := 430.0       # le mur qui descend ne doit pas toucher cette ligne
const FALL_T := 11.0
const MOON_G := 250.0
const BUMPERS := [Vector2(300, 330), Vector2(480, 290), Vector2(660, 330)]
const BUMP_R := 20.0
const PAINTS := ["ff8a3c", "49bdf0"]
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
var rules: Dictionary = {}
var small_t := 0.0
var fast_t := 0.0
var fall_t := FALL_T
var full_w := 108.0
var bump_t := [0.0, 0.0, 0.0]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9091
	rules = data.params.rules
	full_w = 176.0 if rules.paddle == "split" else 108.0
	paddle_w = full_w
	palette = data.params.get("palette", {})
	_generate(clampi(data.params.get("brick_rows", 5), 4, 6))
	_dress_wall()
	total = _left()
	_new_ball()

## Applique la règle du mur : bombes, joyaux, couleurs, place pour la raquette du haut.
func _dress_wall() -> void:
	for br in bricks:
		br.kind = ""
		br.paint = -1
		if rules.paddle == "top":
			br.rect.position.y += 34.0
		if rules.ball == "paint" and not br.metal:
			br.paint = br.row % 2
		if rules.bonus == "gun":
			br.power = ""
		elif rules.bonus == "cursed" and rng.randf() < 0.16:
			br.power = POWERS.keys()[rng.randi_range(4, 5)]
		if rules.wall == "bombs" and not br.metal and rng.randf() < 0.16:
			br.kind = "bomb"
			br.power = ""
	if rules.wall == "gems":
		for k in 3:  # un joyau par tiers de mur, le plus haut possible, gardé par du métal
			var third := bricks.filter(func(b: Dictionary) -> bool: return b.kind == "" and int((b.rect.position.x - L) / (RIGHT - L) * 3.0) == k)
			var gem: Dictionary = third[rng.randi_range(0, mini(3, third.size() - 1))]
			for b in third:
				if b != gem and not b.metal and (b.rect as Rect2).grow(6).intersects(gem.rect):
					b.merge({"metal": true, "hp": 2, "color": 5, "paint": -1}, true)
			gem.merge({"kind": "gem", "hp": 4, "metal": false, "power": "", "paint": -1}, true)

## Ce qu'il reste à casser pour gagner.
func _left() -> int:
	return bricks.filter(func(b: Dictionary) -> bool: return b.hp > 0 and (rules.wall != "gems" or b.kind == "gem")).size()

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
				"rect": Rect2(L + c * BW + 1, 78 + r * BH, BW - 2, BH - 2), "hp": 2 if metal else 1, "metal": metal, "row": r,
				"color": 5 if metal else r % 5, "flash": 0.0,
				"power": POWERS.keys()[rng.randi_range(0, 3)] if rng.randf() < 0.2 else "",
			})

func _new_ball() -> void:
	balls.clear()
	for k in 2 if rules.ball == "twin" else 1:
		balls.append({"pos": Vector2(paddle_x, PADDLE_Y - R), "vel": Vector2(0, -1), "stuck": true, "wait": -2.0 * k, "at": 0.6 if rules.paddle == "split" else 0.0, "fresh": true, "paint": k % 2})

## Poussée donnée par la raquette : la balle lourde part plus fort, sinon elle ne monterait pas.
func _kick() -> float:
	return 500.0 / speed if rules.ball == "moon" else 1.0

func _launch() -> bool:
	for b in balls:
		if b.stuck:
			b.stuck = false
			b.vel = Vector2(rng.randf_range(-0.5, 0.5), -1).normalized() if b.fresh else Vector2.UP.rotated(b.at * _tilt())
			b.vel *= _kick()
			b.fresh = false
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
	small_t = maxf(0.0, small_t - delta)
	fast_t = maxf(0.0, fast_t - delta)
	for i in 3:
		bump_t[i] = maxf(0.0, bump_t[i] - delta)
	speed = minf(speed + delta * 2.0, 480.0)
	paddle_w = move_toward(paddle_w, full_w * (1.55 if wide_t > 0.0 else 1.0) * (0.62 if small_t > 0.0 else 1.0), 300 * delta)
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if dir != 0:
		paddle_x += dir * PADDLE_SPEED * delta
	elif drag_x >= 0.0:
		paddle_x = move_toward(paddle_x, drag_x, PADDLE_SPEED * 2 * delta)
	paddle_x = clampf(paddle_x, L + paddle_w / 2, RIGHT - paddle_w / 2)
	if Input.is_action_just_pressed("ui_accept") and not _launch():
		_fire()
	if laser_t < 1.0 and (rules.bonus == "gun" or _left() <= (1 if rules.wall == "gems" else 3)):
		laser_t = 1.0  # évite de chercher longtemps la dernière brique
	_move_wall(delta)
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
	balls = balls.filter(func(b): return b.pos.y < 570 and b.pos.y > -20)
	if _left() == 0:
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
			small_t = 0.0
			fast_t = 0.0
			powerups.clear()
			speed = maxf(370.0, speed - 60)
			_new_ball()

## Rangées qui glissent, ou mur qui descend d'un cran à la fois.
func _move_wall(delta: float) -> void:
	if rules.wall == "drift":
		for br in bricks:
			br.rect.position.x += (38.0 if br.row % 2 else -38.0) * delta
			var mid: float = br.rect.get_center().x
			if mid < L or mid > RIGHT:
				br.rect.position.x += (RIGHT - L) * (1 if mid < L else -1)
	elif rules.wall == "fall" and not bricks.is_empty():
		fall_t -= delta
		if fall_t <= 0.0:
			fall_t = FALL_T
			Sfx.play("drop")
			for br in bricks:
				br.rect.position.y += BH
			if bricks.any(func(b: Dictionary) -> bool: return b.rect.end.y > LINE_Y):
				var high: float = bricks.map(func(b: Dictionary) -> float: return b.rect.position.y).min()
				for br in bricks:
					br.rect.position.y -= high - 78.0
				balls.clear()  # une vie de moins, et le mur remonte

func _fire() -> void:
	if laser_t > 0.0 and laser_cd <= 0.0:
		laser_cd = 1.4 if rules.bonus == "gun" and _left() > 3 else 0.22
		for k in [-1, 1]:
			Sfx.play("laser", 1.2)
			lasers.append({"pos": Vector2(paddle_x + k * (paddle_w / 2 - 12), PADDLE_Y - 8)})

func _move_ball(b: Dictionary, dt: float) -> void:
	if b.stuck:
		b.pos = Vector2(paddle_x + b.at * paddle_w / 2, PADDLE_Y - R)
		b.wait += dt
		if b.wait > (8.0 if b.fresh else 3.0):
			_launch()
		return
	if rules.ball == "moon":
		b.vel.y += MOON_G / speed * dt
	b.pos += b.vel * speed * (0.65 if slow_t > 0.0 else 1.0) * (1.3 if fast_t > 0.0 else 1.0) * dt
	if rules.sides == "loop":
		if b.pos.x < L or b.pos.x > RIGHT:
			b.pos.x += (RIGHT - L) * (1 if b.pos.x < L else -1)
			Sfx.play("swish", 1.4, -8.0)
	elif b.pos.x < L + R or b.pos.x > RIGHT - R:
		Sfx.play("tap", 1.0, -4.0)
		b.pos.x = clampf(b.pos.x, L + R, RIGHT - R)
		b.vel.x = absf(b.vel.x) * (1 if b.pos.x < 480 else -1)
	if rules.paddle == "top":
		if b.vel.y < 0 and b.pos.y < TOP_Y + R and b.pos.y > TOP_Y - 16 and _on_paddle(b.pos.x):
			b.vel = Vector2.DOWN.rotated(-clampf((b.pos.x - paddle_x) / (paddle_w / 2), -1, 1) * _tilt())
			b.pos.y = TOP_Y + R
			Sfx.play("pluck", 1.2)
			_repaint(b)
	elif b.pos.y < TOP + R:
		Sfx.play("tap", 1.0, -4.0)
		b.pos.y = TOP + R
		b.vel.y = absf(b.vel.y)
	if b.vel.y > 0 and b.pos.y > PADDLE_Y - R and b.pos.y < PADDLE_Y + 14 and _on_paddle(b.pos.x):
		# L'angle dépend de l'endroit touché : 60° au bord de la raquette.
		var rel := clampf((b.pos.x - paddle_x) / (paddle_w / 2), -1, 1)
		b.vel = Vector2.UP.rotated(rel * _tilt()) * _kick()
		b.pos.y = PADDLE_Y - R
		_repaint(b)
		if rules.paddle == "sticky":
			b.stuck = true
			b.at = rel
			b.wait = 0.0
			Sfx.play("drop")
			return
		Sfx.play("pluck")
		fx.puff(b.pos + Vector2(0, R), Color(1, 1, 1, 0.5), 3)
	if rules.sides == "bumper":
		for i in 3:
			var off: Vector2 = b.pos - BUMPERS[i]
			if off.length() < R + BUMP_R and b.vel.dot(off) < 0.0:
				b.vel = off.normalized() * b.vel.length()
				b.pos = BUMPERS[i] + off.normalized() * (R + BUMP_R)
				bump_t[i] = 0.2
				Sfx.play("bump", 1.3)
				fx.ring(BUMPERS[i], Color("ffe14a"), 34)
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
		if br.paint >= 0 and br.paint != b.paint:
			Sfx.play("tap", 0.7)
			fx.burst(b.pos, Color(PAINTS[br.paint]), 4, 90, 3)
		else:
			_hit_brick(br)
		break
	if rules.ball != "moon" and absf(b.vel.y) < 0.25:  # jamais de trajet presque horizontal
		b.vel = Vector2(b.vel.x, 0.25 * (1.0 if b.vel.y >= 0 else -1.0)).normalized()

## La raquette trouée laisse passer la balle au milieu.
func _on_paddle(x: float) -> bool:
	var d := absf(x - paddle_x)
	return d < paddle_w / 2 + R and (rules.paddle != "split" or d > HOLE / 2 - R * 0.5)

func _tilt() -> float:
	return PI / 5 if rules.ball == "moon" else PI / 3

func _repaint(b: Dictionary) -> void:
	if rules.ball == "paint":
		b.paint = 1 - b.paint

func _explode(br: Dictionary) -> void:
	fx.boom(br.rect.get_center(), 1.2)
	for other in bricks:
		if other.hp > 0 and (other.rect as Rect2).grow_individual(BW * 0.6, BH * 0.6, BW * 0.6, BH * 0.6).intersects(br.rect):
			_hit_brick(other)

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
	GameManager.add_score(50 if br.kind == "gem" else 5)
	if br.kind == "bomb":
		_explode(br)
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
		"small": "PIÈGE : RÉTRÉCIE !" if fr else "TRAP: SHRUNK!", "fast": "PIÈGE : TROP VITE !" if fr else "TRAP: TOO FAST!",
	}[t], Color(POWERS[t][1]).lightened(0.3), 18)
	match t:
		"wide":
			wide_t = 14.0
		"laser":
			laser_t = 10.0
		"slow":
			slow_t = 8.0
		"small":
			small_t = 9.0
			wide_t = 0.0
		"fast":
			fast_t = 7.0
			slow_t = 0.0
		"multi":
			var more: Array = []
			for b in balls:
				if not b.stuck and balls.size() + more.size() < 8:
					for a in [-0.4, 0.4]:
						more.append(b.merged({"vel": b.vel.rotated(a)}, true))
			balls.append_array(more)

func _capsule(p: Vector2, type: String) -> void:
	var col := Color(POWERS[type][1])
	Art.glow(self, p, 26, Color(col, 0.6))
	Art.block(self, Rect2(p - Vector2(19, 11), Vector2(38, 22)), col, 11, 4)
	UiTheme.text(self, p + Vector2(0, 6), POWERS[type][0], 14, Color.WHITE, 0)

func _draw_paddle(y: float) -> void:
	var path := ART + ("paddle_laser" if laser_t > 0.0 else "paddle") + ".png"
	if rules.paddle == "split":
		var half := (paddle_w - HOLE) / 2
		for k in [-1, 1]:
			Sprites.draw(self, path, Rect2(paddle_x + k * (HOLE + half) / 2 - half / 2, y, half, 22))
	else:
		Sprites.draw(self, path, Rect2(paddle_x - paddle_w / 2, y, paddle_w, 22))
		if rules.paddle == "sticky":
			draw_rect(Rect2(paddle_x - paddle_w / 2 + 6, y - 3, paddle_w - 12, 6), Color("7ed957"))
			for k in 4:
				draw_circle(Vector2(paddle_x + (k - 1.5) * paddle_w * 0.23, y + 4), 4.0 + k % 2, Color("7ed957"))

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
	if rules.paddle != "top":
		Art.block(self, Rect2(L - 16, TOP - 20, RIGHT - L + 32, 20), Color("b9c6da"), 6, 5)
	if rules.sides == "loop":
		for x in [L - 8, RIGHT + 8]:
			for k in 9:
				var y := 50.0 + fposmod(k * 56.0 + clock * 40.0, 504.0)
				Art.glow(self, Vector2(x, y), 24, Color(0.4, 0.9, 1.0, 0.8))
	if rules.wall == "fall":
		for x in range(int(L), int(RIGHT), 24):
			draw_rect(Rect2(x, LINE_Y, 14, 3), Color(1, 0.3, 0.35, 0.75))
		UiTheme.bar(self, Rect2(L + 6, LINE_Y + 9, 90, 5), fall_t / FALL_T, Color("ff4a5e"))
	if rules.sides == "bumper":
		for i in 3:
			var size: float = BUMP_R + bump_t[i] * 30.0
			Art.glow(self, BUMPERS[i], size * 1.9, Color(1, 0.8, 0.2, 0.5))
			Art.ball(self, BUMPERS[i], size, Color("ff5a9e"))
			Art.ball(self, BUMPERS[i], size * 0.55, Color("ffe14a"))
	for br in bricks:
		draw_rect(Rect2(br.rect.position + Vector2(4, 6), br.rect.size), Color(0, 0, 0, 0.35))
	for br in bricks:
		var tint := Color.WHITE if br.flash <= 0.0 else Color(2.2, 2.2, 2.2)
		if br.paint >= 0:
			Art.block(self, br.rect, Color(PAINTS[br.paint]) * tint, 5, 5)
		elif rules.ball == "paint" and not br.metal:
			Art.block(self, br.rect, Color("d8dce4") * tint, 5, 5)
		else:
			Sprites.draw(self, ART + ("metal" if br.metal else "brick_%d" % br.color) + ".png", br.rect, tint)
		if br.kind == "bomb":
			Art.ball(self, br.rect.get_center() + Vector2(0, 1), 10, Color("2a2030"))
			Art.glow(self, br.rect.get_center() + Vector2(6, -9), 7 + 3 * sin(clock * 11), Color("ffd23a"))
		elif br.kind == "gem":
			var g: Vector2 = br.rect.get_center()
			draw_rect(br.rect.grow(2), Color("2a1040"))
			Art.glow(self, g, 34 + 5 * sin(clock * 5), Color(1, 0.4, 0.9, 0.8))
			draw_colored_polygon([g + Vector2(-16, -3), g + Vector2(-9, -10), g + Vector2(9, -10), g + Vector2(16, -3), g + Vector2(0, 11)], Color("ff5ad0"))
			draw_colored_polygon([g + Vector2(-9, -10), g + Vector2(9, -10), g + Vector2(5, -3), g + Vector2(-5, -3)], Color("ffd0f4"))
			for k in br.hp:
				draw_circle(br.rect.position + Vector2(6, 5 + k * 7), 2.4, Color.WHITE)
		if br.metal and br.hp == 1:
			var m: Vector2 = br.rect.get_center()
			draw_polyline(PackedVector2Array([m + Vector2(-9, -11), m + Vector2(-2, -3), m + Vector2(-6, 3), m + Vector2(4, 11)]), Color("3a4252"), 2.0)
			draw_polyline(PackedVector2Array([m + Vector2(-2, -3), m + Vector2(9, -6)]), Color("3a4252"), 2.0)
	for p in powerups:
		_capsule(p.pos, p.type)
	for l in lasers:
		Art.glow(self, l.pos, 16, Color(1, 0.3, 0.3))
		draw_line(l.pos, l.pos + Vector2(0, 16), Color("ffd0d0"), 4.0)
	_draw_paddle(PADDLE_Y)
	if rules.paddle == "top":
		_draw_paddle(TOP_Y - 22)
	if laser_t > 0.0 and (rules.bonus != "gun" or laser_cd <= 0.3):
		for k in [-1, 1]:
			Art.block(self, Rect2(paddle_x + k * (paddle_w / 2 - 12) - 4, PADDLE_Y - 9, 8, 14), Color("ff4a5e"), 3, 3)
	for b in balls:
		var tail := Color(PAINTS[b.paint]) if rules.ball == "paint" else Color("c0c0c8") if rules.ball == "moon" else Color(0.45, 0.85, 1)
		if not b.stuck:
			for k in 5:
				draw_circle(b.pos - b.vel * (k + 1) * 6.0, R * (0.85 - k * 0.14), Color(tail, 0.22 - k * 0.04))
		if rules.ball == "paint" or rules.ball == "moon":
			Art.ball(self, b.pos, R * 1.15, Color(PAINTS[b.paint]) if rules.ball == "paint" else Color("59606e"))
		else:
			Sprites.draw_centered(self, ART + "ball.png", b.pos, Vector2(R, R) * 2.2)
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(8, 60, 118, 206), Color("0a1c33e8"), Color("5fd0ff"), 12, 2)
	Art.stat(self, Vector2(20, 90), ("JOYAUX" if fr else "GEMS") if rules.wall == "gems" else "BRIQUES" if fr else "BRICKS", str(_left()), Color("ffd84a"))
	UiTheme.bar(self, Rect2(20, 142, 94, 10), 1.0 - float(_left()) / total, Color("5fd0ff"))
	UiTheme.text(self, Vector2(20, 190), "BALLES" if fr else "BALLS", 14, Color("c9d2f0"))
	for i in lives:
		Sprites.draw_centered(self, ART + "ball.png", Vector2(34 + i * 32, 222), Vector2(24, 24))
	Art.panel(self, Rect2(834, 60, 118, 206), Color("0a1c33e8"), Color("5fd0ff"), 12, 2)
	UiTheme.text(self, Vector2(893, 88), "BONUS", 14, Color("c9d2f0"), 0)
	var names := {"wide": "large" if fr else "wide", "multi": "balles" if fr else "balls", "laser": "laser", "slow": "lent" if fr else "slow"}
	var y := 114.0
	for t in (["laser"] if rules.bonus == "gun" else ["wide", "multi", "laser", "slow"]):
		var left: float = {"wide": wide_t / 14.0, "laser": laser_t / 10.0, "slow": slow_t / 8.0, "multi": 0.0}[t]
		_capsule(Vector2(862, y), t)
		UiTheme.text(self, Vector2(886, y + 5), names[t], 10, Color.WHITE if left > 0.0 else Color("8fa3c0"))
		if left > 0.0:
			UiTheme.bar(self, Rect2(843, y + 13, 100, 5), minf(left, 1.0), Color(POWERS[t][1]))
		y += 38
	if balls.any(func(b): return b.stuck) and not finished:
		UiTheme.text(self, Vector2(480, 400), "ESPACE : LANCER" if fr else "SPACE: LAUNCH", 18, Color(1, 1, 0.6, 0.6 + 0.4 * sin(clock * 6)), 0)
	fx.draw(self)
