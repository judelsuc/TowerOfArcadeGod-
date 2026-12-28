extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var bike := {"x": 120.0, "speed": 160.0}
var papers := 10
var delivered := 0
var quota := 6
var houses: Array = []
var obstacles: Array = []
var flying: Array = []
var world_len := 4200.0
var cam := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const GROUND := 460.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1414
	palette = data.params.get("palette", {})
	round_time = data.params.get("pb_time", 90.0)
	quota = data.params.get("pb_quota", 6)
	papers = quota + 4
	world_len = 3600.0 + rng.randf() * 1500.0
	houses.clear()
	obstacles.clear()
	var x := 400.0
	while x < world_len - 300:
		houses.append({"x": x, "delivered": false})
		x += rng.randf_range(220, 380)
		for i in rng.randi_range(0, 2):
			obstacles.append({"x": x + rng.randf_range(-80, 200), "kind": "dog" if rng.randf() < 0.5 else "cone"})
	man.pos = Vector2(bike.x, GROUND - 34)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	bike.x += bike.speed * delta
	bike.speed = 160.0 + (30.0 if Input.is_action_pressed("ui_up") else 0.0) - (40.0 if Input.is_action_pressed("ui_down") else 0.0)
	cam = clamp(bike.x - 200, 0, world_len - PW + 200)
	if Input.is_action_just_pressed("ui_accept") and papers > 0:
		papers -= 1
		var dir := 1 if Input.is_action_pressed("ui_right") else -1
		flying.append({"x": bike.x + dir * 20, "y": GROUND - 40, "vx": dir * 380.0, "vy": -160.0})
	_update(delta)
	man.pos = Vector2(bike.x - cam, GROUND - 34)
	man.set_pose(StickMan.WALK_A if int(bike.x / 20) % 2 == 0 else StickMan.WALK_B)
	man.update(delta)
	if round_time <= 0.0 or bike.x >= world_len - 100:
		_end(delivered >= quota)
		return
	queue_redraw()

func _update(delta: float) -> void:
	for f in flying:
		f.vy += 700.0 * delta
		f.x += f.vx * delta
		f.y += f.vy * delta
		if f.y >= GROUND - 30:
			f.remove = true
			for h in houses:
				if not h.delivered and abs(h.x - f.x) < 60:
					h.delivered = true
					delivered += 1
					GameManager.add_score(200)
					break
	for o in obstacles:
		if abs(o.x - bike.x) < 26 and not o.get("hit", false):
			o.hit = true
			bike.speed = 60.0
			GameManager.add_score(-20) if false else GameManager.add_score(0)
	flying = flying.filter(func(f): return not f.get("remove", false))

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + papers * 50)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.55, 0.75, 0.9))
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color(0.4, 0.42, 0.38))
	draw_line(Vector2(0, GROUND), Vector2(PW, GROUND), Color(0.3, 0.32, 0.28), 3.0)
	for h in houses:
		var hx := h.x - cam
		if hx < -120 or hx > PW + 120:
			continue
		draw_rect(Rect2(hx - 50, GROUND - 90, 100, 90), Color(0.85, 0.75, 0.6))
		draw_colored_polygon(PackedVector2Array([Vector2(hx - 60, GROUND - 90), Vector2(hx, GROUND - 130), Vector2(hx + 60, GROUND - 90)]), Color(0.6, 0.25, 0.2))
		draw_rect(Rect2(hx - 12, GROUND - 40, 24, 40), Color(0.4, 0.25, 0.15))
		if h.delivered:
			draw_circle(Vector2(hx + 30, GROUND - 70), 8, Color("44ff88"))
	for o in obstacles:
		var ox := o.x - cam
		if ox < -40 or ox > PW + 40:
			continue
		if o.kind == "dog":
			draw_circle(Vector2(ox, GROUND - 10), 10, Color("8a6a4a"))
			draw_circle(Vector2(ox + 8, GROUND - 16), 6, Color("8a6a4a"))
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(ox, GROUND - 22), Vector2(ox + 9, GROUND), Vector2(ox - 9, GROUND)]), Color("ff6633"))
	for f in flying:
		draw_rect(Rect2(f.x - cam - 5, f.y - 4, 10, 8), Color("ffffff"))
	var bx := bike.x - cam
	draw_circle(Vector2(bx - 14, GROUND - 6), 8, Color(0.15, 0.15, 0.15))
	draw_circle(Vector2(bx + 14, GROUND - 6), 8, Color(0.15, 0.15, 0.15))
	draw_line(Vector2(bx - 14, GROUND - 6), Vector2(bx + 14, GROUND - 6), Color("cc3333"), 4.0)
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Journaux / Papers: %d  |  Livrés / Delivered: %d/%d" % [papers, delivered, quota], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.BLACK)
