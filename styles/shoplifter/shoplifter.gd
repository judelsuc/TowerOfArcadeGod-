extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var copter := {"pos": Vector2(120, 300), "vel": Vector2.ZERO}
var walls_top: Array = []
var walls_bot: Array = []
var loot: Array = []
var world_len := 4000.0
var cam := 0.0
var loot_needed := 5
var loot_got := 0
var round_time := 80.0

const PW := 960.0
const PH := 540.0
const THRUST := 700.0
const GRAV := 350.0
const DRAG := 0.98

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8585
	palette = data.params.get("palette", {})
	round_time = data.params.get("sl_time", 80.0)
	loot_needed = data.params.get("sl_loot", 5)
	world_len = 3000.0 + rng.randf() * 2000.0
	walls_top.clear()
	walls_bot.clear()
	var x := 300.0
	while x < world_len - 200:
		var gap := rng.randf_range(180, 300)
		var h := rng.randf_range(60, 180)
		walls_top.append({"x0": x, "x1": x + rng.randf_range(60, 140), "h": h})
		walls_bot.append({"x0": x, "x1": x + rng.randf_range(60, 140), "h": rng.randf_range(60, 180)})
		x += gap + rng.randf_range(60, 140)
	loot.clear()
	for i in loot_needed:
		loot.append({"pos": Vector2(rng.randf_range(500, world_len - 300), rng.randf_range(120, 420)), "taken": false})
	man.pos = copter.pos + Vector2(0, 8)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	if Input.is_action_pressed("ui_up"):
		copter.vel.y -= THRUST * delta
	if Input.is_action_pressed("ui_right"):
		copter.vel.x += THRUST * 0.8 * delta
	elif Input.is_action_pressed("ui_left"):
		copter.vel.x -= THRUST * 0.8 * delta
	copter.vel.y += GRAV * delta
	copter.vel *= DRAG
	copter.vel.x = clamp(copter.vel.x, -260, 320)
	copter.vel.y = clamp(copter.vel.y, -300, 300)
	copter.pos += copter.vel * delta
	for w in walls_top:
		if copter.pos.x > w.x0 and copter.pos.x < w.x1 and copter.pos.y - 14 < w.h:
			_end(false)
			return
	for w in walls_bot:
		if copter.pos.x > w.x0 and copter.pos.x < w.x1 and copter.pos.y + 14 > PH - w.h:
			_end(false)
			return
	if copter.pos.y < 16 or copter.pos.y > PH - 16 or copter.pos.x < 16:
		_end(false)
		return
	for l in loot:
		if not l.taken and copter.pos.distance_to(l.pos) < 24:
			l.taken = true
			loot_got += 1
			GameManager.add_score(150)
	cam = clamp(copter.pos.x - 300, 0, world_len - PW + 200)
	man.pos = copter.pos + Vector2(0, 8)
	man.update(delta)
	if round_time <= 0.0:
		_end(false)
		return
	if loot_got >= loot_needed:
		_end(true)
		return
	queue_redraw()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.08, 0.08, 0.12))
	for w in walls_top:
		var x0 := w.x0 - cam
		var x1 := w.x1 - cam
		if x1 < 0 or x0 > PW:
			continue
		draw_rect(Rect2(x0, 0, x1 - x0, w.h), Color(0.25, 0.2, 0.3))
		draw_rect(Rect2(x0, w.h - 4, x1 - x0, 4), wall_col)
	for w in walls_bot:
		var x0 := w.x0 - cam
		var x1 := w.x1 - cam
		if x1 < 0 or x0 > PW:
			continue
		draw_rect(Rect2(x0, PH - w.h, x1 - x0, w.h), Color(0.25, 0.2, 0.3))
		draw_rect(Rect2(x0, PH - w.h, x1 - x0, 4), wall_col)
	for l in loot:
		if l.taken:
			continue
		var lp := l.pos - Vector2(cam, 0)
		draw_rect(Rect2(lp.x - 9, lp.y - 7, 18, 14), Color("ffee66"))
		draw_rect(Rect2(lp.x - 9, lp.y - 7, 18, 14), Color("cc9900"), false, 2.0)
	var cp := copter.pos - Vector2(cam, 0)
	draw_circle(cp + Vector2(0, 10), 12, Color(0, 0, 0, 0.4))
	draw_rect(Rect2(cp.x - 18, cp.y - 6, 36, 14), Color("66aaff"))
	draw_rect(Rect2(cp.x - 6, cp.y - 12, 12, 8), Color("aaddff"))
	draw_line(Vector2(cp.x, cp.y - 8), Vector2(cp.x + 22, cp.y - 16), Color("cccccc"), 3.0)
	man.pos = cp + Vector2(0, 2)
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Butin / Loot: %d/%d" % [loot_got, loot_needed], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
