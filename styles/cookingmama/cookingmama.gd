extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0

var steps: Array = []
var step_idx := 0
var step_timer := 0.0
var step_window := 2.0
var ok := 0
var miss := 0
var time_left := 60.0
var man: StickMan = null
var msg := ""
var msg_color := Color.WHITE

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5555
	palette = data.params.get("palette", {})
	time_left = data.params.get("cm_time", 60.0)
	var count := data.params.get("cm_steps", 8)
	steps.clear()
	var kinds := ["cut", "stir", "fry", "serve", "chop", "mix"]
	for i in count:
		steps.append(kinds[rng.randi_range(0, kinds.size() - 1)])
	step_idx = 0
	ok = 0
	miss = 0
	finished = false
	man = StickMan.new()
	man.pos = Vector2(PW / 2 - 160, PH - 120)
	_next_step()

func _next_step() -> void:
	if step_idx >= steps.size():
		finished = true
		if ok >= int(ceil(steps.size() * 0.6)):
			GameManager.add_score(ok * 30)
			level_won.emit()
		else:
			level_lost.emit()
		return
	var s: String = steps[step_idx]
	match s:
		"cut", "chop":
			msg = "COUPE ! (Entree)"
		"stir", "mix":
			msg = "MELANGE ! (fleches)"
		"fry":
			msg = "FAIS SAUTER ! (Echap)"
		"serve":
			msg = "SERS ! (clic souris)"
	msg_color = Color(palette.get("player", "ffee00"))
	step_timer = 0.0
	step_window = max(1.2, 2.4 - step_idx * 0.12)
	man.set_pose(StickMan.PUNCH)

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	step_timer += delta
	if step_timer > step_window:
		miss += 1
		msg = "RATE ! / Missed!"
		msg_color = Color("ff5555")
		man.set_pose(StickMan.HIT)
		step_idx += 1
		await get_tree().create_timer(0.5).timeout
		if not finished:
			_next_step()
		return
	man.update(delta)
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if finished or step_idx >= steps.size():
		return
	var s: String = steps[step_idx]
	var good := false
	match s:
		"cut", "chop":
			good = event.is_action_pressed("ui_accept")
		"stir", "mix":
			good = event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")
		"fry":
			good = event.is_action_pressed("ui_cancel")
		"serve":
			good = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if good and step_timer <= step_window:
		ok += 1
		GameManager.add_score(30)
		msg = "BON ! / Good! +30"
		msg_color = Color("55ff88")
		man.set_pose(StickMan.WIN)
		step_idx += 1
		await get_tree().create_timer(0.4).timeout
		if not finished:
			_next_step()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "201018"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var counter := Rect2(PW / 2 - 60, PH - 150, 120, 90)
	draw_rect(counter, Color("8a6a4a"))
	draw_rect(counter, Color("5a4030"), false, 3.0)
	if man != null:
		man.draw_on(self, Color(palette.get("pellet", "ffffff")), 4.0)
	var pot := Vector2(PW / 2 + 120, PH - 100)
	draw_circle(pot, 34, Color("333333"))
	draw_circle(pot, 34, Color("888888"), false, 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(30, 40), "Etape / Step: %d/%d   OK %d   Rate / Miss %d" % [step_idx + 1, steps.size(), ok, miss], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))
	draw_string(font, Vector2(PW / 2 - 200, 120), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, msg_color)
	if step_idx < steps.size():
		var bw := 300.0 * (1.0 - step_timer / step_window)
		draw_rect(Rect2(PW / 2 - 150, 150, bw, 12), Color("55ff88"))
	draw_string(font, Vector2(PW - 90, 40), "%d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(palette.get("wall", "00ffff")))
