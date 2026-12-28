extends StyleBase

@onready var bg: ParallaxBG = $ParallaxBG

const PX0 := 240.0
const PX1 := 720.0
const LANE := 682.0
const PH := 540.0

var balls: Array = []
var flippers: Array = []
var bumpers: Array = []
var rollovers: Array = []
var tunnels: Array = []
var walls: Array = []
var plunger := 0.0
var was_held := false
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var built := false
var lit_count := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	if built:
		return
	built = true
	rng.seed = data.seed + 1717
	palette = data.params.get("palette", {})
	bg.z_index = -100
	bg.setup_bg(data.seed, palette, "casino")
	_build_table()

func _add_wall(x1: float, y1: float, x2: float, y2: float, thick := 8.0) -> void:
	var sb := StaticBody2D.new()
	var cs := CollisionShape2D.new()
	var seg := SegmentShape2D.new()
	seg.a = Vector2(x1, y1)
	seg.b = Vector2(x2, y2)
	cs.shape = seg
	cs.thickness = thick
	sb.add_child(cs)
	add_child(sb)
	walls.append({"a": Vector2(x1, y1), "b": Vector2(x2, y2), "t": thick})

func _add_bumper(pos: Vector2, r := 22.0, multiball := false) -> void:
	var sb := StaticBody2D.new()
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = r
	cs.shape = c
	sb.position = pos
	sb.add_child(cs)
	add_child(sb)
	bumpers.append({"node": sb, "pos": pos, "r": r, "flash": 0.0, "multiball": multiball})

func _add_rollover(pos: Vector2) -> void:
	rollovers.append({"pos": pos, "lit": false})

func _add_tunnel(a: Vector2, b: Vector2) -> void:
	tunnels.append({"in": a, "out": b})

func _add_flipper(pivot: Vector2, side: int) -> void:
	var ab := AnimatableBody2D.new()
	ab.sync_to_physics = true
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(78, 14)
	cs.shape = rect
	cs.position = Vector2(39 if side == 1 else -39, 0)
	ab.add_child(cs)
	ab.position = pivot
	add_child(ab)
	flippers.append({"node": ab, "side": side, "rest": 0.5 if side == 1 else PI - 0.5, "up": -0.6 if side == 1 else PI + 0.6, "angle": 0.5 if side == 1 else PI - 0.5})

func _spawn_ball(pos: Vector2) -> RigidBody2D:
	var b := RigidBody2D.new()
	var bcs := CollisionShape2D.new()
	var bc := CircleShape2D.new()
	bc.radius = 9
	bcs.shape = bc
	b.add_child(bcs)
	b.linear_damp = 0.05
	b.contact_monitor = true
	b.max_contacts_reported = 8
	b.body_entered.connect(_on_ball_entered)
	add_child(b)
	b.position = pos
	balls.append(b)
	return b

func _build_table() -> void:
	_add_wall(PX0, 0, PX0, PH)
	_add_wall(PX1, 0, PX1, PH)
	_add_wall(PX0, 0, PX1, 0)
	_add_wall(LANE, 120, PX1, 120)
	_add_wall(LANE, 120, LANE, PH)
	_add_wall(PX0, 60, PX0 + 60, 0)
	_add_wall(PX1, 60, PX1 - 60, 0)
	_add_wall(PX0, 140, LANE - 40, 220)
	_add_wall(PX1 - 40, 140, LANE - 40, 220)
	_add_wall(PX0 + 40, 320, PX0 + 120, 400)
	_add_wall(PX1 - 40, 320, PX1 - 120, 400)
	_add_wall(PX0 + 120, 400, LANE - 90, 470)
	_add_wall(PX1 - 120, 400, LANE - 90, 470)
	var n := 3 + rng.randi_range(0, 3)
	for i in n:
		_add_bumper(Vector2(rng.randf_range(PX0 + 80, LANE - 80), rng.randf_range(90, 240)), 22.0, i == 0)
	for i in 3:
		_add_rollover(Vector2(PX0 + 70 + i * 70, 300 + rng.randf_range(-20, 20)))
	if rng.randf() < 0.8:
		_add_tunnel(Vector2(PX0 + 60, 180 + rng.randf_range(0, 60)), Vector2(LANE - 60, 260 + rng.randf_range(0, 60)))
	if rng.randf() < 0.6:
		_add_wall(PX0 + 60, 380, PX0 + 160, 340)
	_add_flipper(Vector2(PX0 + 95, 480), 1)
	_add_flipper(Vector2(LANE - 95, 480), -1)
	_spawn_ball(Vector2((LANE + PX1) / 2, 500))

func _on_ball_entered(body: Node) -> void:
	for b in bumpers:
		if body == b.node:
			for ball in balls:
				var dir := (ball.global_position - b.pos).normalized()
				ball.apply_central_impulse(dir * 500)
			b.flash = 0.3
			GameManager.add_score(100)
			if b.multiball and balls.size() < 3:
				_spawn_ball(b.pos + Vector2(0, -40))
				GameManager.add_score(500)

func _physics_process(delta: float) -> void:
	if finished:
		return
	for f in flippers:
		var target: float = f.up if (f.side == 1 and Input.is_action_pressed("ui_left")) or (f.side == -1 and Input.is_action_pressed("ui_right")) else f.rest
		f.angle = lerp_angle(f.angle, target, 1.0 - exp(-18.0 * delta))
		f.node.rotation = f.angle
	for b in bumpers:
		b.flash = max(0.0, b.flash - delta)
	if Input.is_action_pressed("ui_accept"):
		plunger = min(1400.0, plunger + 1600.0 * delta)
		was_held = true
	elif was_held:
		for ball in balls:
			ball.apply_central_impulse(Vector2(0, -plunger))
		plunger = 0.0
		was_held = false
	for ball in balls:
		for t in tunnels:
			if ball.position.distance_to(t.in) < 18:
				ball.position = t.out
				ball.linear_velocity = ball.linear_velocity.normalized() * 420
	for r in rollovers:
		if not r.lit:
			for ball in balls:
				if ball.position.distance_to(r.pos) < 16:
					r.lit = true
					lit_count += 1
					GameManager.add_score(250)
	balls = balls.filter(func(b: RigidBody2D) -> bool: return b.position.y <= PH + 20)
	if balls.is_empty():
		finished = true
		level_lost.emit()
		return
	if lit_count >= rollovers.size():
		finished = true
		GameManager.add_score(1000)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bgc := Color(palette.get("background", "12041f"))
	var wall_col := Color(palette.get("wall", "ffd24a"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, 960, 540), bgc)
	for w in walls:
		draw_line(w.a, w.b, wall_col, w.t)
	for t in tunnels:
		draw_arc(t.in, 14, 0, TAU, 20, Color(0.6, 0.3, 1.0), 3.0)
		draw_arc(t.out, 14, 0, TAU, 20, Color(0.3, 0.8, 1.0), 3.0)
	for b in bumpers:
		var c := Color(1, 1, 1) if b.flash > 0 else (Color(1, 0.4, 0.8) if b.multiball else player_col)
		draw_circle(b.pos, b.r, c)
		draw_arc(b.pos, b.r, 0, TAU, 24, wall_col, 2.0)
	for r in rollovers:
		draw_arc(r.pos, 12, 0, TAU, 20, pellet_col if r.lit else Color(0.4, 0.4, 0.4), 3.0)
	for ball in balls:
		draw_circle(ball.position, 9, pellet_col)
	draw_rect(Rect2((LANE + PX1) / 2 - 4, 380, 8, 160), Color(0.5, 0.5, 0.5))
	draw_rect(Rect2((LANE + PX1) / 2 - 4, 380 + 160 - plunger / 1400.0 * 160, 8, plunger / 1400.0 * 160), player_col)
