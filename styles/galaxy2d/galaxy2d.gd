extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GRAV := 500.0
const MOVE := 200.0
const JUMP := 380.0

var planets: Array = []
var stars: Array = []
var got := 0
var man: StickMan = null
var vel := Vector2()
var on_planet := false
var time_left := 90.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6060
	palette = data.params.get("palette", {})
	time_left = data.params.get("gx_time", 90.0)
	planets.clear()
	stars.clear()
	var n := 4 + rng.randi_range(0, 3)
	planets.append({"pos": Vector2(160, 420), "r": 70.0})
	for i in n - 1:
		planets.append({"pos": Vector2(rng.randf_range(300, PW - 120), rng.randf_range(120, PH - 120)), "r": rng.randf_range(40, 70)})
	for i in 3 + rng.randi_range(0, 2):
		var p: Dictionary = planets[rng.randi_range(1, planets.size() - 1)]
		var a := rng.randf() * TAU
		stars.append({"pos": p.pos + Vector2(cos(a), sin(a)) * (p.r + 30), "got": false})
	man = StickMan.new()
	man.pos = planets[0].pos + Vector2(0, -planets[0].r - 34)
	vel = Vector2()
	got = 0
	finished = false

func _nearest_planet(p: Vector2) -> Dictionary:
	var best: Dictionary = planets[0]
	var bd := 1e18
	for pl in planets:
		var d: float = p.distance_squared_to(pl.pos)
		if d < bd:
			bd = d
			best = pl
	return best

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var pl: Dictionary = _nearest_planet(man.pos)
	var up = (man.pos - pl.pos).normalized()
	var right := Vector2(-up.y, up.x)
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	vel += right * x * MOVE * delta * 6
	vel += up * -GRAV * delta
	var on := false
	var np := man.pos + vel * delta
	var pl2: Dictionary = _nearest_planet(np)
	var surf = pl2.pos + (np - pl2.pos).normalized() * (pl2.r + 32)
	if np.distance_to(pl2.pos) <= pl2.r + 32:
		np = surf
		vel = vel - (np - pl2.pos).normalized() * vel.dot((np - pl2.pos).normalized())
		on = true
		if Input.is_action_just_pressed("ui_cancel"):
			vel += (np - pl2.pos).normalized() * -JUMP
	man.pos = np
	on_planet = on
	man.facing = 1 if x >= 0 else -1
	man.set_pose(StickMan.WALK_A if x != 0 and on and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	for s in stars:
		if not s.got and man.pos.distance_to(s.pos) < 24:
			s.got = true
			got += 1
			GameManager.add_score(40)
	if got >= stars.size():
		finished = true
		GameManager.add_score(100)
		level_won.emit()
		return
	if np.distance_to(pl2.pos) > pl2.r + 400:
		finished = true
		man.start_ragdoll(PH - 6, vel * 0.3)
		man.update(0.5)
		level_lost.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "050514"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var font := UiTheme.font()
	for i in 120:
		var sx = fposmod(i * 137.5 + 40, PW)
		var sy = fposmod(i * 89.3 + 20, PH)
		draw_circle(Vector2(sx, sy), 1.2, Color("8888aa"))
	for pl in planets:
		draw_circle(pl.pos, pl.r, Color("2a4a6a"))
		draw_circle(pl.pos, pl.r, Color("66aaff"), false, 2.0)
	var star_col: Color = Color(palette.get("player", "ffee00"))
	for s in stars:
		if s.got:
			continue
		draw_circle(s.pos, 9, star_col)
		draw_circle(s.pos, 4, Color("ffffff"))
	man.draw_on(self, Color(palette.get("pellet", "ffffff")), 3.0)
	draw_string(font, Vector2(16, 30), "Etoiles / Stars: %d/%d   Temps: %d" % [got, stars.size(), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))
