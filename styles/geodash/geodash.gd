extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GROUND := 440.0
const GRAV := 2200.0
const JUMP := 780.0
const SPEED := 320.0

var man: StickMan = null
var obstacles: Array = []
var cam_x := 0.0
var target_dist := 3000.0
var on_ground := false
var vy := 0.0
var lives := 3
var rot := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8989
	palette = data.params.get("palette", {})
	target_dist = data.params.get("ge_dist", 3000.0)
	man = StickMan.new()
	man.pos = Vector2(120, GROUND - 36)
	obstacles.clear()
	var x := 500.0
	while x < target_dist + 400:
		var kind := "spike" if rng.randf() < 0.6 else "block"
		var w := 30.0 if kind == "spike" else 40.0
		var h := 40.0 if kind == "spike" else rng.randf_range(60, 120)
		obstacles.append({"x": x, "w": w, "h": h, "kind": kind})
		x += w + rng.randf_range(220, 420)
	cam_x = 0.0
	vy = 0.0
	lives = 3
	rot = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	cam_x += SPEED * delta
	var p := man.pos
	p.x = cam_x + 120
	if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_cancel") or (Input.is_action_pressed("ui_accept")):
		if on_ground:
			vy = -JUMP
			on_ground = false
	vy += GRAV * delta
	p.y += vy * delta
	on_ground = false
	if p.y >= GROUND - 36:
		p.y = GROUND - 36
		vy = 0
		on_ground = true
		rot = 0.0
	for o in obstacles:
		var sx := o.x - cam_x
		if p.x + 14 > sx and p.x - 14 < sx + o.w:
			if o.kind == "spike" and p.y + 36 > GROUND - o.h + 6:
				_lose()
				return
			elif o.kind == "block" and p.y + 36 > GROUND - o.h and p.y < GROUND:
				if vy >= 0 and p.y + 36 - vy * delta <= GROUND - o.h + 4:
					p.y = GROUND - o.h - 36
					vy = 0
					on_ground = true
					rot = 0.0
				elif p.x - 14 < sx + o.w and p.y + 36 > GROUND - o.h:
					_lose()
					return
	if p.y > PH + 60:
		_lose()
		return
	man.pos = p
	man.tilt = rot if not on_ground else 0.0
	if not on_ground:
		rot += 5 * delta
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	if cam_x >= target_dist:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _lose() -> void:
	lives -= 1
	if lives <= 0:
		finished = true
		man.start_ragdoll(PH - 6, Vector2(0, -300))
		man.update(0.5)
		level_lost.emit()
	else:
		cam_x = max(0.0, cam_x - 400)
		man.pos = Vector2(cam_x + 120, GROUND - 36)
		vy = 0

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "120a2a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color("2a1a4a"))
	draw_line(Vector2(0, GROUND), Vector2(PW, GROUND), Color(palette.get("wall", "00ffff")), 3.0)
	for o in obstacles:
		var sx := o.x - cam_x
		if sx < -60 or sx > PW + 60:
			continue
		if o.kind == "spike":
			draw_colored_polygon(PackedVector2Array([Vector2(sx, GROUND), Vector2(sx + o.w / 2, GROUND - o.h), Vector2(sx + o.w, GROUND)]), Color("dddddd"))
		else:
			draw_rect(Rect2(sx, GROUND - o.h, o.w, o.h), Color("5a3a8a"))
			draw_rect(Rect2(sx, GROUND - o.h, o.w, o.h), Color("cc88ff"), false, 2.0)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 300, 10), Color("2a1a4a"))
	draw_rect(Rect2(16, 16, 300 * min(1.0, cam_x / target_dist), 10), Color(palette.get("player", "ffee00")))
	draw_string(font, Vector2(16, 44), "Progression: %d%%   Vies: %d   Entree/Echap = saut" % [int(100 * cam_x / target_dist), lives], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
