extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const HAND_L := Vector2(PW / 2 - 140, PH - 90)
const HAND_R := Vector2(PW / 2 + 140, PH - 90)
const GRAV := 1500.0

var balls: Array = []
var man: StickMan = null
var combo := 0
var best := 0
var target := 20
var drops := 0
var time_left := 90.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6767
	palette = data.params.get("palette", {})
	target = data.params.get("jg_target", 20)
	time_left = data.params.get("jg_time", 90.0)
	balls.clear()
	var n := 3 + rng.randi_range(0, 2)
	for i in n:
		balls.append({"pos": HAND_L if i % 2 == 0 else HAND_R, "vel": Vector2(rng.randf_range(-40, 40), -rng.randf_range(500, 650)), "held": i % 2})
	man = StickMan.new()
	man.pos = Vector2(PW / 2, PH - 60)
	combo = 0
	best = 0
	drops = 0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		if combo >= target:
			GameManager.add_score(200)
			level_won.emit()
		else:
			level_lost.emit()
		return
	for b in balls:
		b.vel.y += GRAV * delta
		b.pos += b.vel * delta
		if b.pos.y > PH - 40 and b.vel.y > 0:
			drops += 1
			combo = 0
			if drops >= 3:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
			_respawn_ball(b)
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	queue_redraw()

func _respawn_ball(b: Dictionary) -> void:
	var from_left: bool = b.pos.x < PW / 2
	b.pos = HAND_L if from_left else HAND_R
	b.vel = Vector2((HAND_R.x - HAND_L.x) * 0.9 + rng.randf_range(-30, 30), -rng.randf_range(560, 700))

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		_juggle()

func _juggle() -> void:
	var caught := false
	for b in balls:
		var near_l := b.pos.distance_to(HAND_L) < 46 and b.vel.y > 0
		var near_r := b.pos.distance_to(HAND_R) < 46 and b.vel.y > 0
		if near_l or near_r:
			caught = true
			combo += 1
			best = maxi(best, combo)
			GameManager.add_score(5)
			var from_left := near_l
			b.pos = HAND_L if from_left else HAND_R
			b.vel = Vector2((HAND_R.x - HAND_L.x) * (1.0 if from_left else -1.0) * 0.9 + rng.randf_range(-20, 20), -rng.randf_range(560, 700))
		if caught and combo >= target:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
			return

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "1a0a1a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	for b in balls:
		draw_circle(b.pos, 10, Color("ffcc44") if b.pos.distance_to(HAND_L) > 46 and b.pos.distance_to(HAND_R) > 46 else Color("88ff88"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	draw_circle(HAND_L, 8, pellet_col)
	draw_circle(HAND_R, 8, pellet_col)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Combo: %d (best %d) / Cible: %d   Ratés / Drops: %d   Temps: %d   Entree = jongler" % [combo, best, target, drops, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
