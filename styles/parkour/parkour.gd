extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GRAV := 1700.0
const RUN := 300.0
const JUMP := 640.0

var platforms: Array = []
var man: StickMan = null
var cam_x := 0.0
var lives := 3
var dist := 0.0
var target_dist := 3000.0
var on_ground := false
var sliding := 0.0
var vel_y := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8484
	palette = data.params.get("palette", {})
	target_dist = data.params.get("pk_dist", 3000.0)
	platforms.clear()
	var x := 0.0
	while x < target_dist + 800:
		var w := rng.randf_range(120, 260)
		var gap := rng.randf_range(70, 150)
		var y := rng.randf_range(320, 470)
		platforms.append(Rect2(x, y, w, PH - y + 40))
		x += w + gap
	man = StickMan.new()
	man.pos = Vector2(60, 300)
	cam_x = 0.0
	lives = 3
	dist = 0.0
	vel_y = 0.0
	on_ground = false
	sliding = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	var p := man.pos
	cam_x += RUN * 0.4 * delta
	p.x = cam_x + 120
	dist = cam_x
	if sliding > 0:
		sliding -= delta
		if Input.is_action_just_pressed("ui_cancel"):
			vel_y = -JUMP * 0.9
			on_ground = false
	elif Input.is_action_just_pressed("ui_cancel"):
		if on_ground:
			vel_y = -JUMP
			on_ground = false
	elif Input.is_action_just_pressed("ui_select"):
		sliding = 0.5
	vel_y = min(vel_y + GRAV * delta, 1000.0)
	p.y += vel_y * delta
	on_ground = false
	for r in platforms:
		if p.x > r.position.x - 10 and p.x < r.end.x + 10 and p.y + 36 > r.position.y and p.y + 36 - vel_y * delta <= r.position.y + 4 and vel_y >= 0:
			p.y = r.position.y - 36
			vel_y = 0
			on_ground = true
	if p.y > PH + 60:
		lives -= 1
		if lives <= 0:
			finished = true
			man.start_ragdoll(PH - 6, Vector2(0, -300))
			man.update(0.5)
			level_lost.emit()
			return
		p.y = 200
		vel_y = 0
	man.pos = p
	man.set_pose(StickMan.WALK_A if on_ground and int(Time.get_ticks_msec() / 120) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	if dist >= target_dist:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1420"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var skyline := Color("16283c")
	for i in 30:
		var bx := PW - fposmod(i * 173.0 + cam_x * 0.3, PW + 200) + 100
		var bh = 120 + fposmod(i * 67.0, 200)
		draw_rect(Rect2(bx, PH - bh, 90, bh), skyline)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	for r in platforms:
		var sx = r.position.x - cam_x
		if sx > PW + 50 or sx + r.size.x < -50:
			continue
		draw_rect(Rect2(sx, r.position.y, r.size.x, PH - r.position.y), Color("8a2a2a"))
		draw_rect(Rect2(sx, r.position.y, r.size.x, 6), wall_col)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 300, 10), Color("222244"))
	draw_rect(Rect2(16, 16, 300 * min(1.0, dist / target_dist), 10), Color(palette.get("player", "ffee00")))
	draw_string(font, Vector2(16, 44), "Distance: %d/%d   Vies: %d   Echap=sauter Shift=glisser" % [int(dist), int(target_dist), lives], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
