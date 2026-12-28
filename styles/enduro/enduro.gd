extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var car := {"x": 480.0, "y": 440.0, "speed": 200.0}
var traffic: Array = []
var scroll := 0.0
var dist := 0.0
var target_dist := 6000.0
var spawn_t := 0.0
var day_t := 0.0
var round_time := 75.0

const PW := 960.0
const PH := 540.0
const ROAD_L := 240.0
const ROAD_R := 720.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1213
	palette = data.params.get("palette", {})
	round_time = data.params.get("en_time", 75.0)
	target_dist = data.params.get("en_dist", 6000.0)

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	day_t += delta
	scroll += car.speed * delta
	dist += car.speed * delta
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.35, 0.8) * max(0.4, 1.0 - dist / target_dist)
		traffic.append({"x": rng.randf_range(ROAD_L + 24, ROAD_R - 24), "y": -40, "speed": rng.randf_range(120, 200)})
	if Input.is_action_pressed("ui_left"):
		car.x = max(ROAD_L + 22, car.x - 320.0 * delta)
	elif Input.is_action_pressed("ui_right"):
		car.x = min(ROAD_R - 22, car.x + 320.0 * delta)
	if Input.is_action_pressed("ui_up"):
		car.speed = min(420.0, car.speed + 500.0 * delta)
	elif Input.is_action_pressed("ui_down"):
		car.speed = max(120.0, car.speed - 500.0 * delta)
	else:
		car.speed = lerp(car.speed, 200.0, 1.0 - exp(-1.5 * delta))
	_update(delta)
	if round_time <= 0.0:
		_end(false)
		return
	if dist >= target_dist:
		_end(true)
		return
	queue_redraw()

func _update(delta: float) -> void:
	for t in traffic:
		t.y += (car.speed + t.speed) * delta
		if t.y > PH + 40:
			t.remove = true
		if abs(t.x - car.x) < 34 and abs(t.y - car.y) < 40:
			_end(false)
			return
	traffic = traffic.filter(func(t): return not t.get("remove", false))

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var day := 0.5 + 0.5 * sin(day_t * 0.2)
	draw_rect(Rect2(0, 0, PW, PH), Color(0.1 + 0.15 * day, 0.25 + 0.2 * day, 0.1 + 0.1 * day))
	draw_rect(Rect2(ROAD_L, 0, ROAD_R - ROAD_L, PH), Color(0.28, 0.28, 0.3))
	for i in 14:
		var ly := fposmod(i * 80.0 + scroll, PH)
		draw_line(Vector2(ROAD_L, ly), Vector2(ROAD_L, min(ly + 36, PH)), pellet_col, 4.0)
		draw_line(Vector2(ROAD_R, ly), Vector2(ROAD_R, min(ly + 36, PH)), pellet_col, 4.0)
		draw_line(Vector2((ROAD_L + ROAD_R) / 2, ly), Vector2((ROAD_L + ROAD_R) / 2, min(ly + 46, PH)), Color(1, 1, 0.6, 0.7), 4.0)
	for t in traffic:
		var col := [Color("5577cc"), Color("cc7744"), Color("77cc77")][int(fposmod(t.x, 3))]
		draw_rect(Rect2(t.x - 17, t.y - 13, 34, 26), col)
	draw_rect(Rect2(car.x - 19, car.y - 15, 38, 30), player_col)
	draw_rect(Rect2(car.x - 15, car.y - 9, 30, 11), Color(0.2, 0.2, 0.3))
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(dist / target_dist, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 52), "Vitesse / Speed: %d" % int(car.speed), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
