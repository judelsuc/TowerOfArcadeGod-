extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 13
const LANE_H := 40.0
const TOP := 60.0
const OX := (PW - COLS * LANE_H) / 2

var lanes: Array = []
var man: StickMan = null
var lives := 3
var goal_slots: Array = []
var filled := 0
var target := 5
var time_left := 60.0
var move_cd := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6666
	palette = data.params.get("palette", {})
	target = data.params.get("fg_target", 5)
	time_left = data.params.get("fg_time", 60.0)
	lanes.clear()
	for i in 9:
		var y := TOP + 40 + i * LANE_H
		if i < 4:
			var dir := 1 if i % 2 == 0 else -1
			lanes.append({"y": y, "kind": "road", "dir": dir, "speed": rng.randf_range(80, 150) + i * 10, "items": []})
		else:
			lanes.append({"y": y, "kind": "water", "dir": 1 if i % 2 == 0 else -1, "speed": rng.randf_range(60, 110), "items": []})
	for l in lanes:
		var n := 3 + int(rng.randf_range(0, 3))
		for i in n:
			l.items.append(rng.randf_range(0, PW))
	goal_slots.clear()
	for i in 5:
		goal_slots.append(OX + (2 + i * 2) * LANE_H + LANE_H / 2)
	filled = 0
	lives = 3
	man = StickMan.new()
	man.pos = Vector2(PW / 2, PH - 30)
	finished = false
	move_cd = 0.0

func _lane_at(y: float) -> Dictionary:
	for l in lanes:
		if abs(y - l.y) < LANE_H / 2:
			return l
	return {}

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	move_cd = max(0.0, move_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	for l in lanes:
		for i in l.items.size():
			l.items[i] += l.dir * l.speed * delta
			if l.dir > 0 and l.items[i] > PW + 60:
				l.items[i] = -60.0
			elif l.dir < 0 and l.items[i] < -60:
				l.items[i] = PW + 60.0
	var p := man.pos
	if move_cd <= 0:
		if Input.is_action_just_pressed("ui_left"):
			p.x -= LANE_H
			move_cd = 0.15
		elif Input.is_action_just_pressed("ui_right"):
			p.x += LANE_H
			move_cd = 0.15
		elif Input.is_action_just_pressed("ui_up"):
			p.y -= LANE_H
			move_cd = 0.15
		elif Input.is_action_just_pressed("ui_down"):
			p.y += LANE_H
			move_cd = 0.15
		p.x = clamp(p.x, OX + LANE_H / 2, OX + COLS * LANE_H - LANE_H / 2)
		p.y = clamp(p.y, TOP, PH - 20)
	man.pos = p
	var l := _lane_at(p.y)
	if not l.is_empty():
		if l.kind == "road":
			for it in l.items:
				if abs(it - p.x) < 26:
					_lose_life()
					return
		else:
			var on_log := false
			for it in l.items:
				if abs(it - p.x) < 34:
					on_log = true
					p.x = it
					break
			if not on_log:
				_lose_life()
				return
			man.pos.x = p.x
	man.set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	if p.y <= TOP + 20:
		var best := -1
		var bd := 1e9
		for i in goal_slots.size():
			var d: float = abs(goal_slots[i] - p.x)
			if d < bd:
				bd = d
				best = i
		if bd < LANE_H / 2:
			filled += 1
			GameManager.add_score(50)
			man.pos = Vector2(PW / 2, PH - 30)
			if filled >= target:
				finished = true
				GameManager.add_score(150)
				level_won.emit()
				return
		else:
			_lose_life()
			return
	queue_redraw()

func _lose_life() -> void:
	lives -= 1
	if lives <= 0:
		finished = true
		man.start_ragdoll(PH - 6, Vector2(0, -300))
		man.update(0.5)
		level_lost.emit()
	else:
		man.pos = Vector2(PW / 2, PH - 30)

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1a3a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, TOP, PW, 40), Color("1a5a2a"))
	for g in goal_slots:
		draw_rect(Rect2(g - LANE_H / 2 + 4, TOP, LANE_H - 8, 40), Color("2a7a3a"))
	for l in lanes:
		if l.kind == "water":
			draw_rect(Rect2(0, l.y - LANE_H / 2, PW, LANE_H), Color("1a3a8a"))
		else:
			draw_rect(Rect2(0, l.y - LANE_H / 2, PW, LANE_H), Color("222222"))
		for it in l.items:
			if l.kind == "water":
				draw_rect(Rect2(it - 30, l.y - 10, 60, 20), Color("7a5a2a"))
			else:
				draw_rect(Rect2(it - 20, l.y - 12, 40, 24), Color("cc4444"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Vies / Lives: %d   But / Goal: %d/%d   Temps: %d" % [lives, filled, target, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))
