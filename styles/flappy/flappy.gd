extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GRAV := 1400.0
const FLAP := 430.0
const SPEED := 190.0

var man: StickMan = null
var vy := 0.0
var pipes: Array = []
var spawn_t := 0.0
var score := 0
var target := 10
var started := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6363
	palette = data.params.get("palette", {})
	target = data.params.get("fl_target", 10)
	man = StickMan.new()
	man.pos = Vector2(180, PH / 2)
	vy = 0.0
	pipes.clear()
	spawn_t = 1.2
	score = 0
	started = false
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	if not started:
		queue_redraw()
		return
	vy = min(vy + GRAV * delta, 700.0)
	man.pos.y += vy * delta
	man.pos.x = 180
	spawn_t -= delta
	if spawn_t <= 0:
		spawn_t = 1.6
		var gap := rng.randf_range(140, PH - 200)
		pipes.append({"x": PW + 40, "gap_y": gap, "gap_h": 130.0, "passed": false})
	for p in pipes:
		p.x -= SPEED * delta
		if not p.passed and p.x < 180:
			p.passed = true
			score += 1
			GameManager.add_score(20)
	pipes = pipes.filter(func(p): return p.x > -60)
	for p in pipes:
		if 180 + 12 > p.x and 180 - 12 < p.x + 52:
			if man.pos.y - 16 < p.gap_y - p.gap_h / 2 or man.pos.y + 16 > p.gap_y + p.gap_h / 2:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(80, -200))
				man.update(0.5)
				level_lost.emit()
				return
	if man.pos.y > PH - 10 or man.pos.y < -20:
		finished = true
		level_lost.emit()
		return
	if score >= target:
		finished = true
		GameManager.add_score(150)
		level_won.emit()
		return
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		started = true
		vy = -FLAP

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a2a4a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var pipe_col: Color = Color("3fae4a")
	for p in pipes:
		var gy := p.gap_y
		draw_rect(Rect2(p.x, 0, 52, gy - p.gap_h / 2), pipe_col)
		draw_rect(Rect2(p.x, gy + p.gap_h / 2, 52, PH), pipe_col)
	var pcol: Color = Color(palette.get("player", "ffee00"))
	man.draw_on(self, pcol, 3.5)
	var font := UiTheme.font()
	draw_string(font, Vector2(PW / 2 - 60, 60), "%d / %d" % [score, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("ffffff"))
	if not started and not finished:
		draw_string(font, Vector2(PW / 2 - 220, PH / 2 + 80), "Clic / Entree / Echap pour voler !", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))
