extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var car := {"x": 480.0, "y": 430.0, "hp": 100.0}
var traffic: Array = []
var bullets: Array = []
var pickups: Array = []
var scroll := 0.0
var dist := 0.0
var target_dist := 5000.0
var spawn_t := 0.0
var fire_cd := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const ROAD_L := 260.0
const ROAD_R := 700.0
const SCROLL_SPD := 260.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2121
	palette = data.params.get("palette", {})
	round_time = data.params.get("sh2_time", 90.0)
	target_dist = data.params.get("sh2_dist", 5000.0)

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	scroll += SCROLL_SPD * delta
	dist += SCROLL_SPD * delta
	fire_cd = max(0.0, fire_cd - delta)
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.4, 0.9)
		_spawn()
	if Input.is_action_pressed("ui_left"):
		car.x = max(ROAD_L + 20, car.x - 300.0 * delta)
	elif Input.is_action_pressed("ui_right"):
		car.x = min(ROAD_R - 20, car.x + 300.0 * delta)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.25
		bullets.append({"x": car.x, "y": car.y - 20, "vy": -600.0})
	_update(delta)
	if car.hp <= 0 or round_time <= 0.0:
		_end(false)
		return
	if dist >= target_dist:
		_end(true)
		return
	queue_redraw()

func _spawn() -> void:
	var r := rng.randf()
	if r < 0.6:
		traffic.append({"x": rng.randf_range(ROAD_L + 20, ROAD_R - 20), "y": -40, "vy": rng.randf_range(60, 140), "hostile": rng.randf() < 0.4, "fire_cd": 1.5})
	else:
		pickups.append({"x": rng.randf_range(ROAD_L + 20, ROAD_R - 20), "y": -40, "vy": 200.0, "type": "oil" if rng.randf() < 0.5 else "wrench"})

func _update(delta: float) -> void:
	for t in traffic:
		t.y += (SCROLL_SPD + t.vy) * delta
		if t.hostile:
			t.fire_cd -= delta
			if t.fire_cd <= 0.0 and t.y > 0 and t.y < PH - 100:
				t.fire_cd = 1.6
				traffic.append({"x": t.x, "y": t.y + 14, "vy": -320.0, "hostile": false, "bullet": true})
			if t.y > 0 and t.y < PH and abs(t.x - car.x) < 30 and abs(t.y - car.y) < 34:
				car.hp -= 25.0
				t.remove = true
		if t.y > PH + 40:
			t.remove = true
	for b in bullets:
		b.y += b.vy * delta
		if b.y < -20:
			b.remove = true
			continue
		if b.get("bullet", false):
			if abs(b.x - car.x) < 22 and abs(b.y - car.y) < 26:
				car.hp -= 8.0
				b.remove = true
			continue
		for t in traffic:
			if not t.get("remove", false) and abs(b.x - t.x) < 24 and abs(b.y - t.y) < 24:
				t.remove = true
				b.remove = true
				GameManager.add_score(100)
				break
	for p in pickups:
		p.y += (SCROLL_SPD + p.vy) * delta
		if p.y > PH + 40:
			p.remove = true
		if abs(p.x - car.x) < 26 and abs(p.y - car.y) < 26:
			if p.type == "wrench":
				car.hp = min(100.0, car.hp + 25.0)
			else:
				car.hp = min(100.0, car.hp + 0.0)
				GameManager.add_score(50)
			p.remove = true
	traffic = traffic.filter(func(t): return not t.get("remove", false))
	bullets = bullets.filter(func(b): return not b.get("remove", false))
	pickups = pickups.filter(func(p): return not p.get("remove", false))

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
	draw_rect(Rect2(0, 0, PW, PH), Color(0.2, 0.3, 0.18))
	draw_rect(Rect2(ROAD_L, 0, ROAD_R - ROAD_L, PH), Color(0.25, 0.25, 0.28))
	for i in 12:
		var ly := fposmod(i * 90.0 + scroll, PH)
		draw_line(Vector2(ROAD_L, ly), Vector2(ROAD_L, min(ly + 40, PH)), pellet_col, 4.0)
		draw_line(Vector2(ROAD_R, ly), Vector2(ROAD_R, min(ly + 40, PH)), pellet_col, 4.0)
		draw_line(Vector2((ROAD_L + ROAD_R) / 2, ly), Vector2((ROAD_L + ROAD_R) / 2, min(ly + 50, PH)), Color(1, 1, 0.6, 0.7), 4.0)
	for t in traffic:
		var col := Color("aa3333") if t.hostile else (Color("8888aa") if t.get("bullet", false) else Color("5577cc"))
		draw_rect(Rect2(t.x - 16, t.y - 12, 32, 24), col)
	for p in pickups:
		draw_circle(Vector2(p.x, p.y), 10, Color("44ddff") if p.type == "oil" else Color("ffee66"))
	for b in bullets:
		draw_circle(Vector2(b.x, b.y), 4, Color("ffee66") if not b.get("bullet", false) else Color("ff6666"))
	draw_rect(Rect2(car.x - 18, car.y - 14, 36, 28), player_col)
	draw_rect(Rect2(car.x - 14, car.y - 8, 28, 10), Color(0.2, 0.2, 0.3))
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(car.hp / 100.0, 0, 1), 12), player_col)
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color("44ddff"))
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
