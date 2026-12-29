extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 30.0
const COLS := 32
const ROWS := 18
const GRAV := 1600.0
const MOVE := 220.0
const JUMP := 560.0
const DASH := 460.0

var solid: Array = []
var spikes: Array = []
var goal := Rect2()
var spawn := Vector2()
var man: StickMan = null
var vel := Vector2()
var deaths := 0
var elapsed := 0.0
var on_ground := false
var dash_cd := 0.0
var dash_dir := Vector2()
var dashing := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5454
	palette = data.params.get("palette", {})
	_build()
	_respawn()
	finished = false
	deaths = 0
	elapsed = 0.0

func _build() -> void:
	solid.clear()
	spikes.clear()
	for i in COLS * ROWS:
		solid.append(false)
	for c in COLS:
		solid[(ROWS - 1) * COLS + c] = true
	for r in ROWS:
		solid[r * COLS] = true
		solid[r * COLS + COLS - 1] = true
	var plat := 5 + rng.randi_range(0, 4)
	var c := 3
	while c < COLS - 4:
		var w := 2 + rng.randi_range(0, 3)
		var r := 5 + rng.randi_range(0, 9)
		for i in w:
			if c + i < COLS - 1:
				solid[r * COLS + c + i] = true
		if rng.randf() < 0.7 and r > 2:
			spikes.append(Vector2((c + w / 2) * TILE, (r - 1) * TILE + TILE))
		c += w + 1 + rng.randi_range(0, 3)
	goal = Rect2((COLS - 3) * TILE, (ROWS - 3) * TILE, TILE * 2, TILE * 2)
	spawn = Vector2(2 * TILE, (ROWS - 3) * TILE)

func _respawn() -> void:
	man = StickMan.new()
	man.pos = spawn
	vel = Vector2()
	dashing = 0.0
	dash_cd = 0.0

func _cell(c: int, r: int) -> bool:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return true
	return solid[r * COLS + c]

func _rect_solid(rect: Rect2) -> bool:
	var c0 := int(rect.position.x / TILE)
	var c1 := int((rect.end.x - 0.01) / TILE)
	var r0 := int(rect.position.y / TILE)
	var r1 := int((rect.end.y - 0.01) / TILE)
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			if _cell(c, r):
				return true
	return false

func _process(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	dash_cd = max(0.0, dash_cd - delta)
	var input := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		input.x -= 1
	if Input.is_action_pressed("ui_right"):
		input.x += 1
	if dashing > 0:
		dashing -= delta
		vel = dash_dir * DASH
	else:
		vel.x = input.x * MOVE
		if Input.is_action_just_pressed("ui_cancel") and on_ground:
			vel.y = -JUMP
			if Input.is_action_pressed("ui_select") and dash_cd <= 0:
				dash_cd = 0.5
				dashing = 0.15
				dash_dir = Vector2(input.x if input.x != 0 else float(man.facing), -0.35).normalized()
	vel.y = min(vel.y + GRAV * delta, 900.0)
	var p := man.pos
	var w := 16.0
	var h := 40.0
	var new_x := p.x + vel.x * delta
	if not _rect_solid(Rect2(new_x - w / 2, p.y - h / 2 + 2, w, h - 2)):
		p.x = new_x
	else:
		vel.x = 0
	var new_y := p.y + vel.y * delta
	on_ground = false
	if not _rect_solid(Rect2(p.x - w / 2, new_y - h / 2 + 2, w, h - 2)):
		p.y = new_y
	else:
		if vel.y > 0:
			on_ground = true
		vel.y = 0
		while _rect_solid(Rect2(p.x - w / 2, p.y - h / 2 + 2, w, h - 2)):
			p.y -= 1
	man.pos = p
	man.facing = 1 if vel.x >= 0 else -1
	if dashing <= 0:
		man.set_pose(StickMan.WALK_A if int(elapsed * 8) % 2 == 0 and on_ground else StickMan.IDLE)
	man.update(delta)
	for s in spikes:
		if Rect2(p.x - w / 2, p.y - h / 2, w, h).has_point(s + Vector2(0, -6)) or p.distance_to(s + Vector2(0, -8)) < 14:
			deaths += 1
			man.start_ragdoll(PH - 4, Vector2(vel.x * 0.3, -300))
			man.update(0.5)
			_respawn()
			break
	if Rect2(p.x - w / 2, p.y - h / 2, w, h).intersects(goal):
		finished = true
		GameManager.add_score(max(0, 500 - deaths * 50 - int(elapsed) * 2))
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "180a0a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	for r in ROWS:
		for c in COLS:
			if solid[r * COLS + c]:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("7a2020"))
	for s in spikes:
		var p := s + Vector2(0, -8)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-10, 8), p + Vector2(0, -8), p + Vector2(10, 8)]), Color("dddddd"))
	draw_rect(goal, Color("ff88aa"))
	draw_rect(goal, Color("ffffff"), false, 2.0)
	if man != null:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(40, 30), "Morts / Deaths: %d   Temps / Time: %.1fs" % [deaths, elapsed], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	draw_string(font, Vector2(goal.position.x - 20, goal.position.y - 8), "GO!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, wall_col)
