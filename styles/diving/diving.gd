extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const SURFACE := 80.0
const SEABED := 500.0

var phase := "boat"
var spots: Array = []
var spot_idx := 0
var man: StickMan = null
var sharks: Array = []
var treasures: Array = []
var shots: Array = []
var oxygen := 100.0
var hp := 3
var got := 0
var target := 5
var fire_cd := 0.0
var invuln := 0.0
var time_left := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9191
	palette = data.params.get("palette", {})
	target = data.params.get("dv_target", 5)
	time_left = data.params.get("dv_time", 120.0)
	spots = [Vector2(200, SURFACE), Vector2(480, SURFACE), Vector2(760, SURFACE)]
	spot_idx = 0
	phase = "boat"
	man = StickMan.new()
	man.pos = Vector2(120, 40)
	sharks.clear()
	treasures.clear()
	shots.clear()
	oxygen = 100.0
	hp = 3
	got = 0
	fire_cd = 0.0
	invuln = 0.0
	finished = false

func _dive() -> void:
	phase = "dive"
	man.pos = spots[spot_idx] + Vector2(0, 20)
	for i in 3:
		sharks.append({"pos": Vector2(rng.randf_range(100, PW - 100), rng.randf_range(SURFACE + 60, SEABED - 60)), "dir": 1 if rng.randf() < 0.5 else -1, "speed": rng.randf_range(60, 110), "t": rng.randf() * 6})
	for i in target + 3:
		treasures.append({"pos": Vector2(rng.randf_range(60, PW - 60), rng.randf_range(SURFACE + 80, SEABED - 30)), "got": false, "cave": rng.randf() < 0.3})

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	fire_cd = max(0.0, fire_cd - delta)
	invuln = max(0.0, invuln - delta)
	if phase == "boat":
		if Input.is_action_just_pressed("ui_left"):
			spot_idx = (spot_idx - 1 + spots.size()) % spots.size()
		elif Input.is_action_just_pressed("ui_right"):
			spot_idx = (spot_idx + 1) % spots.size()
		elif Input.is_action_just_pressed("ui_accept"):
			_dive()
		man.update(delta)
		queue_redraw()
		return
	if time_left <= 0 or oxygen <= 0:
		finished = true
		level_lost.emit()
		return
	oxygen = max(0.0, oxygen - delta * 1.5)
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv != Vector2.ZERO:
		man.pos += mv.normalized() * 150 * delta
	man.pos.x = clamp(man.pos.x, 30, PW - 30)
	man.pos.y = clamp(man.pos.y, SURFACE + 10, SEABED - 20)
	man.facing = 1 if mv.x >= 0 else (-1 if mv.x < 0 else man.facing)
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.4
		shots.append({"pos": man.pos + Vector2(man.facing * 24, -6), "vel": Vector2(man.facing * 480, 0)})
	for s in shots:
		s.pos += s.vel * delta
	var keep: Array = []
	for s in shots:
		var dead := s.pos.x < -10 or s.pos.x > PW + 10
		for sh in sharks:
			if sh.pos.distance_to(s.pos) < 20:
				sh.dead = true
				dead = true
				GameManager.add_score(20)
		if not dead:
			keep.append(s)
	shots = keep
	sharks = sharks.filter(func(s): return not s.get("dead", false))
	for sh in sharks:
		sh.t += delta
		sh.pos.x += sh.dir * sh.speed * delta
		if sh.pos.x < 40 or sh.pos.x > PW - 40:
			sh.dir *= -1
		sh.pos.y += sin(sh.t * 2) * 20 * delta
		if invuln <= 0 and sh.pos.distance_to(man.pos) < 24:
			hp -= 1
			invuln = 1.5
			if hp <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
	for t in treasures:
		if not t.got and t.pos.distance_to(man.pos) < 22:
			t.got = true
			got += 1
			GameManager.add_score(40)
	if got >= target:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	man.set_pose(StickMan.WALK_A if mv != Vector2.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	queue_redraw()

func _draw() -> void:
	if phase == "boat":
		var sky: Color = Color(palette.get("bg", "0a2a4a"))
		draw_rect(Rect2(0, 0, PW, PH), sky)
		draw_rect(Rect2(0, SURFACE, PW, PH - SURFACE), Color("1a4a8a"))
		draw_rect(Rect2(80, 40, 120, 40), Color("8a5a2a"))
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
		for i in spots.size():
			draw_circle(spots[i] + Vector2(0, 14), 12, Color("66ccff") if i == spot_idx else Color("2a6aaa"))
		draw_string(UiTheme.font(), Vector2(PW / 2 - 200, 200), "Choisis un spot (fleches), Entree = plonger", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffffff"))
		return
	var bg: Color = Color("062038")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, 0, PW, SURFACE), Color("1a5a8a"))
	draw_line(Vector2(0, SURFACE), Vector2(PW, SURFACE), Color("66ccff"), 2.0)
	for t in treasures:
		if t.got:
			continue
		if t.cave:
			draw_rect(Rect2(t.pos.x - 12, t.pos.y - 8, 24, 16), Color("6a4a1a"))
			draw_circle(t.pos, 5, Color("ffcc00"))
		else:
			draw_circle(t.pos, 8, Color("ffcc00"))
	for sh in sharks:
		var p := sh.pos
		draw_colored_polygon(PackedVector2Array([p + Vector2(sh.dir * 20, 0), p + Vector2(-sh.dir * 12, -10), p + Vector2(-sh.dir * 16, 0), p + Vector2(-sh.dir * 12, 10)]), Color("8899aa"))
	for s in shots:
		draw_line(s.pos, s.pos - s.vel * 0.03, Color("ffcc00"), 3.0)
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 140, 10), Color("112233"))
	draw_rect(Rect2(16, 16, 140 * oxygen / 100.0, 10), Color("44aaff"))
	draw_string(font, Vector2(16, 44), "Trésors: %d/%d   Requins: %d   PV: %d   O2: %d%%   Temps: %d   Entree=harpon" % [got, target, sharks.size(), hp, int(oxygen), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffffff"))
