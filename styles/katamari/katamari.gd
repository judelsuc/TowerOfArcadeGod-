extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GROUND := 480.0

var ball_pos := Vector2(120, GROUND)
var ball_r := 16.0
var target_r := 120.0
var man: StickMan = null
var items: Array = []
var time_left := 120.0
var vx := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8888
	palette = data.params.get("palette", {})
	target_r = data.params.get("kt_target", 120.0)
	time_left = data.params.get("kt_time", 120.0)
	ball_pos = Vector2(120, GROUND)
	ball_r = 16.0
	man = StickMan.new()
	man.pos = Vector2(120, GROUND - 36)
	items.clear()
	var x := 220.0
	while x < 4000:
		var s := rng.randf_range(10, 60)
		items.append({"pos": Vector2(x, GROUND - s), "r": s, "stuck": false, "color": Color(rng.randf(), rng.randf(), rng.randf()).lightened(0.3)})
		x += s * 2 + rng.randf_range(30, 120)
	vx = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var dir := 0
	if Input.is_action_pressed("ui_left"):
		dir -= 1
	if Input.is_action_pressed("ui_right"):
		dir += 1
	vx = lerp(vx, dir * (120 + ball_r * 3), 4 * delta)
	ball_pos.x += vx * delta
	man.pos = Vector2(ball_pos.x - ball_r - 14, GROUND - 36)
	man.facing = 1 if vx >= 0 else -1
	man.set_pose(StickMan.WALK_A if vx != 0 and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	for it in items:
		if it.stuck:
			continue
		if abs(it.pos.x - ball_pos.x) < ball_r + it.r * 0.6 and abs(it.pos.y - (GROUND - ball_r)) < ball_r + it.r:
			if it.r < ball_r * 1.1:
				it.stuck = true
				ball_r += it.r * 0.12
				GameManager.add_score(10)
	if ball_r >= target_r:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "1a2a4a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color("3a5a3a"))
	var cam := ball_pos.x - 200
	for it in items:
		var sx := it.pos.x - cam
		if sx < -80 or sx > PW + 80:
			continue
		if it.stuck:
			continue
		draw_circle(Vector2(sx, it.pos.y), it.r, it.color)
	draw_circle(Vector2(ball_pos.x - cam, GROUND - ball_r), ball_r, Color("3a7a3a"))
	draw_circle(Vector2(ball_pos.x - cam, GROUND - ball_r), ball_r, Color("88ff88"), false, 2.0)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 300, 12), Color("222244"))
	draw_rect(Rect2(16, 16, 300 * min(1.0, ball_r / target_r), 12), Color("88ff88"))
	draw_string(font, Vector2(16, 44), "Taille: %.0f / %.0f   Temps: %d" % [ball_r, target_r, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
