extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GRAV := 900.0
const FRUITS := ["ff5555", "ffaa33", "55dd55", "dd55ff", "ffff55"]

var fruits: Array = []
var spawn_t := 0.5
var score := 0
var target := 15
var misses := 0
var time_left := 60.0
var trail: Array = []
var slicing := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7272
	palette = data.params.get("palette", {})
	target = data.params.get("fn_target", 15)
	time_left = data.params.get("fn_time", 60.0)
	fruits.clear()
	spawn_t = 0.5
	score = 0
	misses = 0
	trail.clear()
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		if score >= target:
			GameManager.add_score(200)
			level_won.emit()
		else:
			level_lost.emit()
		return
	spawn_t -= delta
	if spawn_t <= 0:
		spawn_t = rng.randf_range(0.5, 1.1)
		var n := 1 + int(rng.randf() * 2.5)
		for i in n:
			var bomb := rng.randf() < 0.18
			fruits.append({"pos": Vector2(rng.randf_range(80, PW - 80), PH + 20), "vel": Vector2(rng.randf_range(-120, 120), -rng.randf_range(550, 750)), "color": "222222" if bomb else FRUITS[rng.randi_range(0, FRUITS.size() - 1)], "bomb": bomb, "r": 16})
	for f in fruits:
		f.vel.y += GRAV * delta
		f.pos += f.vel * delta
	for f in fruits:
		if f.pos.y > PH + 30 and not f.bomb:
			misses += 1
			f.dead = true
			if misses >= 3:
				finished = true
				level_lost.emit()
				return
	fruits = fruits.filter(func(f): return not f.get("dead", false))
	if slicing:
		trail.append(get_global_mouse_position())
	else:
		trail.clear()
	if trail.size() > 12:
		trail.pop_front()
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton:
		slicing = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if slicing:
			_check_slice(event.position)
	elif event is InputEventMouseMotion and slicing:
		_check_slice(event.position)

func _check_slice(pos: Vector2) -> void:
	for f in fruits:
		if f.get("dead", false):
			continue
		if f.pos.distance_to(pos) < f.r + 8:
			f.dead = true
			if f.bomb:
				misses += 3
				if misses >= 3:
					finished = true
					level_lost.emit()
					return
			else:
				score += 1
				GameManager.add_score(10)
				if score >= target:
					finished = true
					GameManager.add_score(200)
					level_won.emit()
					return

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "1a1a08"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for f in fruits:
		draw_circle(f.pos, f.r, Color(f.color))
		if f.bomb:
			draw_circle(f.pos, f.r, Color("ff3333"), false, 3.0)
			draw_line(f.pos + Vector2(-5, -5), f.pos + Vector2(5, 5), Color("ffcc00"), 2.0)
	if trail.size() > 1:
		for i in range(1, trail.size()):
			draw_line(trail[i - 1], trail[i], Color("ffffff"), 3.0)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Fruits: %d/%d   Fautes / Miss: %d/3   Temps: %d" % [score, target, misses, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
