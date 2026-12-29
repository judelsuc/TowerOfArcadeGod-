extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GROUND := 440.0
const GRAV := 1500.0

var man: StickMan = null
var chasers: Array = []
var obstacles: Array = []
var cam_y := 0.0
var dist := 0.0
var target_dist := 4000.0
var speed := 260.0
var vy := 0.0
var airborne := false
var tricks := 0
var lives := 3
var invuln := 0.0
var rot := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8585
	palette = data.params.get("palette", {})
	target_dist = data.params.get("sk_dist", 4000.0)
	man = StickMan.new()
	man.pos = Vector2(PW / 2, GROUND - 36)
	chasers = [{"pos": Vector2(PW / 2, PH + 80), "man": StickMan.new()}, {"pos": Vector2(PW / 2 - 40, PH + 130), "man": StickMan.new()}]
	obstacles.clear()
	var y := 500.0
	while y < target_dist + 600:
		var n := 1 + int(rng.randf() * 3)
		for i in n:
			obstacles.append({"pos": Vector2(rng.randf_range(60, PW - 60), y + rng.randf_range(0, 200)), "kind": "tree" if rng.randf() < 0.6 else "rock"})
		y += rng.randf_range(220, 420)
	cam_y = 0.0
	dist = 0.0
	speed = 260.0
	vy = 0.0
	airborne = false
	tricks = 0
	lives = 3
	invuln = 0.0
	finished = false

func _ground_y(x: float, d: float) -> float:
	return GROUND + sin((x + d) * 0.004) * 30

func _process(delta: float) -> void:
	if finished:
		return
	invuln = max(0.0, invuln - delta)
	dist += speed * delta * 0.5
	speed = min(420.0, speed + 6 * delta)
	cam_y = dist
	var p := man.pos
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	p.x = clamp(p.x + x * 300 * delta, 40, PW - 40)
	if airborne:
		if Input.is_action_just_pressed("ui_accept"):
			tricks += 1
			rot += PI
			GameManager.add_score(5)
		elif Input.is_action_just_pressed("ui_select"):
			tricks += 2
			rot += 2 * PI
			GameManager.add_score(10)
		vy += GRAV * delta
		p.y += vy * delta
	else:
		if Input.is_action_just_pressed("ui_cancel"):
			vy = -560
			airborne = true
			rot = 0.0
		var gy := _ground_y(p.x, dist)
		p.y = gy - 36
	for c in chasers:
		c.pos.y -= (speed * 0.55) * delta
		c.man.pos = c.pos
		c.man.update(delta)
	for o in obstacles:
		var oy = o.pos.y - dist
		var screen_y = GROUND - (o.pos.y - dist) * 0 + 0
		var sy = PH - (o.pos.y - dist) + GROUND - PH
		sy = PH - 60 - (o.pos.y - dist)
		if invuln <= 0 and abs(sy - p.y) < 30 and abs(o.pos.x - p.x) < 22:
			lives -= 1
			invuln = 1.5
			if lives <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
	for c in chasers:
		if c.pos.y < 60:
			lives -= 1
			c.pos.y = PH + 80
			invuln = 2.0
			if lives <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
	man.pos = p
	man.tilt = rot if airborne else 0.0
	man.set_pose(StickMan.WALK_A if not airborne and int(Time.get_ticks_msec() / 130) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	if dist >= target_dist:
		finished = true
		GameManager.add_score(300 + tricks * 10)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "cfe8ff"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, 0, PW, PH), Color("ffffff"))
	for i in 40:
		var tx = fposmod(i * 131.0, PW)
		var ty = fposmod(i * 77.0 + dist * 0.9, PH)
		draw_circle(Vector2(tx, PH - ty), 2, Color("bcd4ee"))
	for o in obstacles:
		var sy = PH - 60 - (o.pos.y - dist)
		if sy < -40 or sy > PH + 40:
			continue
		if o.kind == "tree":
			draw_colored_polygon(PackedVector2Array([Vector2(o.pos.x, sy - 34), Vector2(o.pos.x - 14, sy), Vector2(o.pos.x + 14, sy)]), Color("1a6a2a"))
		else:
			draw_rect(Rect2(o.pos.x - 12, sy - 10, 24, 12), Color("777777"))
	for c in chasers:
		if c.pos.y < PH + 20:
			c.man.draw_on(self, Color("cc2222"), 3.5)
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 300, 10), Color("9ab4cc"))
	draw_rect(Rect2(16, 16, 300 * min(1.0, dist / target_dist), 10), Color("2244aa"))
	draw_string(font, Vector2(16, 44), "Distance: %d/%d   Vies: %d   Figures: %d   Echap=saut Entree/Shift=figures" % [int(dist), int(target_dist), lives, tricks], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("223344"))
