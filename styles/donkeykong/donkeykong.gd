extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GIRDERS := 5
const GIRDER_H := 22.0
const LEVELS := [500.0, 415.0, 330.0, 245.0, 160.0]
const TOP_Y := 90.0

var slopes: Array = []
var ladders: Array = []
var barrels: Array = []
var man: StickMan = null
var climbing := false
var hp := 3
var invuln := 0.0
var spawn_t := 2.0
var time_left := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6262
	palette = data.params.get("palette", {})
	time_left = data.params.get("dk_time", 120.0)
	slopes.clear()
	ladders.clear()
	for i in GIRDERS:
		slopes.append(1 if i % 2 == 0 else -1)
		ladders.append(Rect2(rng.randf_range(150, PW - 250), LEVELS[i] - 85, 26, 85))
	barrels.clear()
	man = StickMan.new()
	man.pos = Vector2(80, LEVELS[0] - 36)
	hp = 3
	invuln = 0.0
	spawn_t = 1.5
	finished = false

func _girder_y(level: int, x: float) -> float:
	var base: float = LEVELS[level]
	return base - slopes[level] * (x - PW / 2) * 0.12

func _level_at(x: float, y: float) -> int:
	for i in GIRDERS:
		if y >= _girder_y(i, x) - 4 and y <= _girder_y(i, x) + GIRDER_H + 14:
			return i
	return -1

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	invuln = max(0.0, invuln - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var p := man.pos
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	var up := Input.is_action_pressed("ui_up")
	var down := Input.is_action_pressed("ui_down")
	var cur := _level_at(p.x, p.y + 36)
	var on_ladder := false
	for l in ladders:
		if l.has_point(Vector2(p.x, p.y)):
			on_ladder = true
	if on_ladder and (up or down):
		climbing = true
		p.y += (-140 if up else 140) * delta
		p.x = clamp(p.x + x * 60 * delta, l_global_x(p), l_global_x(p))
	else:
		climbing = false
		p.x = clamp(p.x + x * 200 * delta, 30, PW - 30)
		var li := _level_at(p.x, p.y + 36)
		if li >= 0:
			p.y = _girder_y(li, p.x) - 36
			if Input.is_action_just_pressed("ui_cancel"):
				p.y -= 46
	man.pos = p
	man.facing = 1 if x >= 0 else (-1 if x < 0 else man.facing)
	man.set_pose(StickMan.WALK_A if x != 0 and not climbing and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	spawn_t -= delta
	if spawn_t <= 0:
		spawn_t = rng.randf_range(1.2, 2.4)
		var li := 0
		barrels.append({"pos": Vector2(PW / 2 + rng.randf_range(-60, 60), _girder_y(0, PW / 2) - 20), "level": 0, "dir": slopes[0], "vy": 0.0})
	for b in barrels:
		var gy := _girder_y(b.level, b.pos.x)
		if b.pos.y < gy - 10:
			b.vy = min(b.vy + 900 * delta, 300)
			b.pos.y += b.vy * delta
		else:
			b.pos.y = gy - 10
			b.vy = 0.0
			b.pos.x += b.dir * 120 * delta
			if b.pos.x < 40 or b.pos.x > PW - 40:
				b.dir *= -1
			if b.level < GIRDERS - 1 and rng.randf() < 0.004:
				b.level += 1
				b.pos.y = _girder_y(b.level, b.pos.x) - 10
	if invuln <= 0:
		for b in barrels:
			if b.pos.distance_to(man.pos + Vector2(0, -14)) < 24:
				hp -= 1
				invuln = 2.0
				if hp <= 0:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(150, -300))
					man.update(0.5)
					level_lost.emit()
					return
	barrels = barrels.filter(func(b): return b.pos.y < PH + 40)
	if man.pos.y <= TOP_Y:
		finished = true
		GameManager.add_score(200 + hp * 50)
		level_won.emit()
		return
	queue_redraw()

func l_global_x(p: Vector2) -> float:
	return p.x

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "140a08"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	for i in GIRDERS:
		var y0 := _girder_y(i, 30)
		var y1 := _girder_y(i, PW - 30)
		draw_line(Vector2(30, y0), Vector2(PW - 30, y1), Color("aa5522"), GIRDER_H)
	for l in ladders:
		draw_rect(l, Color("cc8833"))
		draw_rect(l, Color("ffcc66"), false, 2.0)
	for b in barrels:
		draw_circle(b.pos, 11, Color("8a4a1a"))
		draw_circle(b.pos, 11, Color("ffcc66"), false, 2.0)
	draw_rect(Rect2(PW / 2 - 60, TOP_Y - 60, 120, 60), Color("5a1a1a"))
	draw_rect(Rect2(PW / 2 - 60, TOP_Y - 60, 120, 60), wall_col, false, 2.0)
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "PV / HP: %d   Temps: %d" % [hp, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))
