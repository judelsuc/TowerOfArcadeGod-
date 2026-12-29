extends StyleBase

@onready var bg: ParallaxBG = $ParallaxBG

var paddle := {"x": 480.0, "w": 110.0}
var balls: Array = []
var bricks: Array = []
var powerups: Array = []
var lasers: Array = []
var laser_cd := 0.0
var wide_timer := 0.0
var laser_timer := 0.0
var slow_timer := 0.0
var rng := RandomNumberGenerator.new()
var _brick_styles: Array = []
var _paddle_style: StyleBoxTexture = null
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const BRICK_H := 22

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9091
	palette = data.params.get("palette", {})
	bg.z_index = -100
	bg.setup_bg(data.seed, palette, data.params.get("theme", "candy"))
	_brick_styles.clear()
	for i in 5:
		_brick_styles.append(Sprites.style("res://assets/sprites/breakout/brick_%d.png" % i, 10))
	_brick_styles.append(Sprites.style("res://assets/sprites/breakout/brick_metal.png", 10))
	_paddle_style = Sprites.style("res://assets/sprites/breakout/brick_0.png", 6)
	var cols: int = data.params.get("brick_cols", 12)
	var rows: int = data.params.get("brick_rows", 5)
	_generate(cols, rows)
	balls.append({"pos": Vector2(paddle.x, 480), "vel": Vector2(180, -320).normalized() * 380})

func _generate(cols: int, rows: int) -> void:
	bricks.clear()
	var bw := (PW - 80) / cols
	for r in rows:
		for c in cols:
			if rng.randf() < 0.15:
				continue
			var metal := rng.randf() < 0.12
			bricks.append({
				"rect": Rect2(40 + c * bw + 2, 80 + r * (BRICK_H + 4), bw - 4, BRICK_H),
				"hp": 2 if metal else 1,
				"metal": metal,
				"color": r % 5,
				"power": ["wide", "multi", "laser", "slow", "1up"][rng.randi_range(0, 4)] if rng.randf() < 0.18 else ""
			})

func _physics_process(delta: float) -> void:
	if finished:
		return
	wide_timer = max(0.0, wide_timer - delta)
	laser_timer = max(0.0, laser_timer - delta)
	slow_timer = max(0.0, slow_timer - delta)
	laser_cd = max(0.0, laser_cd - delta)
	var spd := 230.0 if Input.is_action_pressed("ui_left") else -230.0 if Input.is_action_pressed("ui_right") else 0.0
	paddle.x = clamp(paddle.x + spd * delta, 40 + paddle.w / 2, PW - 40 - paddle.w / 2)
	if Input.is_action_just_pressed("ui_accept") and laser_timer > 0.0 and laser_cd <= 0.0:
		laser_cd = 0.25
		lasers.append(Vector2(paddle.x, 470))
	var ball_speed := 380.0 * (0.7 if slow_timer > 0.0 else 1.0)
	for b in balls:
		b.pos += b.vel.normalized() * ball_speed * delta
		if b.pos.x < 12:
			b.pos.x = 12
			b.vel.x = abs(b.vel.x)
		if b.pos.x > PW - 12:
			b.pos.x = PW - 12
			b.vel.x = -abs(b.vel.x)
		if b.pos.y < 40:
			b.pos.y = 40
			b.vel.y = abs(b.vel.y)
		if b.pos.y > PH + 30:
			b.remove = true
		var pr := Rect2(paddle.x - paddle.w / 2, 480, paddle.w, 14)
		if b.vel.y > 0 and Rect2(b.pos - Vector2(8, 8), Vector2(16, 16)).intersects(pr):
			var rel = (b.pos.x - paddle.x) / (paddle.w / 2)
			b.vel = Vector2(rel * 420, -abs(b.vel.y)).normalized() * ball_speed
			b.pos.y = 472
		for br in bricks:
			if Rect2(b.pos - Vector2(8, 8), Vector2(16, 16)).intersects(br.rect):
				br.hp -= 1
				b.vel = _bounce(b, br.rect)
				if br.hp <= 0:
					br.dead = true
					if br.power != "":
						powerups.append({"pos": br.rect.get_center(), "type": br.power, "vel": Vector2(0, 120)})
					GameManager.add_score(20)
				break
	for l in lasers:
		l.y -= 600.0 * delta
		for br in bricks:
			if Rect2(l - Vector2(2, 8), Vector2(4, 16)).intersects(br.rect):
				br.hp -= 1
				l.y = -999
				if br.hp <= 0:
					br.dead = true
					if br.power != "":
						powerups.append({"pos": br.rect.get_center(), "type": br.power, "vel": Vector2(0, 120)})
					GameManager.add_score(20)
				break
	for p in powerups:
		p.pos += p.vel * delta
		var pr := Rect2(paddle.x - paddle.w / 2, 480, paddle.w, 14)
		if Rect2(p.pos - Vector2(10, 10), Vector2(20, 20)).intersects(pr):
			p.taken = true
			_apply_power(p.type)
	powerups = powerups.filter(func(p: Dictionary) -> bool: return not p.get("taken", false) and p.pos.y < PH + 20)
	lasers = lasers.filter(func(l: Vector2) -> bool: return l.y > 30)
	bricks = bricks.filter(func(b: Dictionary) -> bool: return not b.get("dead", false))
	balls = balls.filter(func(b: Dictionary) -> bool: return not b.get("remove", false))
	if balls.is_empty():
		finished = true
		level_lost.emit()
		return
	if bricks.is_empty():
		finished = true
		GameManager.add_score(500)
		level_won.emit()
		return
	queue_redraw()

func _bounce(b: Dictionary, r: Rect2) -> Vector2:
	var v: Vector2 = b.vel
	var ball_r := Rect2(b.pos - Vector2(8, 8), Vector2(16, 16))
	var overlap_x = min(ball_r.end.x - r.position.x, r.end.x - ball_r.position.x)
	var overlap_y = min(ball_r.end.y - r.position.y, r.end.y - ball_r.position.y)
	if overlap_x < overlap_y:
		v.x = -v.x
	else:
		v.y = -v.y
	return v

func _apply_power(t: String) -> void:
	GameManager.add_score(50)
	match t:
		"wide":
			paddle.w = 190.0
			wide_timer = 10.0
		"multi":
			for b in balls:
				balls.append({"pos": b.pos, "vel": Vector2(-b.vel.x, b.vel.y)})
		"laser":
			laser_timer = 10.0
		"slow":
			slow_timer = 8.0
		"1up":
			GameManager.lives += 1
			GameManager.life_gained.emit()
			GameManager.stats_changed.emit()

func _draw() -> void:
	if wide_timer <= 0.0:
		paddle.w = 110.0
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, 36, PW, 4), wall_col)
	for br in bricks:
		var idx: int = 5 if br.metal else int(br.color)
		draw_style_box(_brick_styles[idx], br.rect)
	for p in powerups:
		draw_circle(p.pos, 10, player_col)
		draw_string(ThemeDB.fallback_font, p.pos + Vector2(-5, 5), p.type[0].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0))
	for l in lasers:
		draw_rect(Rect2(l - Vector2(2, 8), Vector2(4, 16)), Color(1, 0.2, 0.2))
	_paddle_style.modulate_color = player_col
	draw_style_box(_paddle_style, Rect2(paddle.x - paddle.w / 2, 480, paddle.w, 14))
	for b in balls:
		Sprites.draw_centered(self, "res://assets/sprites/breakout/ball.png", b.pos, Vector2(18, 18))
