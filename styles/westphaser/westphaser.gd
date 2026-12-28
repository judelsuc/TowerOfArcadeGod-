extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var targets: Array = []
var shots := 20
var hits := 0
var quota := 12
var round_time := 60.0
var spawn_timer := 0.0
var crosshair := Vector2.ZERO
var flash := 0.0
var hit_text := ""
var hit_timer := 0.0

const PW := 960.0
const PH := 540.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	palette = data.params.get("palette", {})
	shots = data.params.get("wp_shots", 20)
	quota = data.params.get("wp_quota", 12)
	round_time = data.params.get("wp_time", 60.0)
	spawn_timer = 0.5

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseMotion:
		crosshair = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		crosshair = event.position
		_shoot(event.position)

func _shoot(p: Vector2) -> void:
	if shots <= 0:
		return
	shots -= 1
	flash = 0.08
	for t in targets:
		if t.alive and p.distance_to(t.pos + Vector2(0, -30)) < 26:
			t.alive = false
			if t.friendly:
				hit_text = "SHÉRIF TOUCHÉ! / SHERIFF HIT!"
				hit_timer = 0.8
				shots = max(0, shots - 3)
			else:
				hits += 1
				hit_text = "BIM!" if SaveSystem.lang == "en" else "PAF!"
				hit_timer = 0.5
				GameManager.add_score(100)
			break

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	flash = max(0.0, flash - delta)
	hit_timer = max(0.0, hit_timer - delta)
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = rng.randf_range(0.5, 1.1)
		_spawn()
	for t in targets:
		if not t.alive:
			continue
		t.t += delta
		if t.t > t.dur:
			t.alive = false
	targets = targets.filter(func(t): return t.alive)
	if round_time <= 0.0 or shots <= 0:
		_end(hits >= quota)
		return
	if hits >= quota:
		_end(true)
		return
	queue_redraw()

func _spawn() -> void:
	var spots := [Vector2(200, 300), Vector2(400, 260), Vector2(600, 310), Vector2(780, 270), Vector2(300, 400), Vector2(550, 420), Vector2(750, 410)]
	var s: Vector2 = spots[rng.randi_range(0, spots.size() - 1)]
	var friendly := rng.randf() < 0.25
	targets.append({"pos": s, "t": 0.0, "dur": rng.randf_range(1.0, 1.8), "alive": true, "friendly": friendly, "man": StickMan.new()})
	targets[targets.size() - 1].man.pos = s

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + shots * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.75, 0.6, 0.4))
	draw_rect(Rect2(0, 440, PW, 100), Color(0.6, 0.45, 0.28))
	draw_rect(Rect2(0, 440, PW, 6), Color(0.45, 0.32, 0.18))
	for x in range(0, PW, 80):
		draw_line(Vector2(x, 446), Vector2(x, 540), Color(0.5, 0.38, 0.22), 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 160, 200), "W E S T E R N", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0.4, 0.25, 0.12))
	for t in targets:
		if not t.alive:
			continue
		var col := Color("dddddd") if t.friendly else Color("cc3333")
		t.man.draw_on(self, col)
		if t.friendly:
			draw_string(ThemeDB.fallback_font, t.pos + Vector2(-30, -60), "SHÉRIF" if SaveSystem.lang == "fr" else "SHERIFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("2244aa"))
	if flash > 0.0:
		draw_circle(crosshair, 18, Color(1, 1, 0.6, flash * 8))
	if hit_timer > 0.0:
		draw_string(ThemeDB.fallback_font, crosshair + Vector2(10, -10), hit_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("ffdd44"))
	draw_line(crosshair + Vector2(-14, 0), crosshair + Vector2(-4, 0), player_col, 2.0)
	draw_line(crosshair + Vector2(4, 0), crosshair + Vector2(14, 0), player_col, 2.0)
	draw_line(crosshair + Vector2(0, -14), crosshair + Vector2(0, -4), player_col, 2.0)
	draw_line(crosshair + Vector2(0, 4), crosshair + Vector2(0, 14), player_col, 2.0)
	draw_circle(crosshair, 3, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Tirs: %d  |  But: %d/%d  (évite les shérifs !)" % [shots, hits, quota] if SaveSystem.lang == "fr" else "Shots: %d  |  Hits: %d/%d  (avoid sheriffs!)" % [shots, hits, quota], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.BLACK)
