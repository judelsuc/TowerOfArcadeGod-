extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TRAMP_Y := 470.0
const GRAV := 1600.0

var man: StickMan = null
var vy := 0.0
var airborne := false
var figures := 0
var score := 0
var target := 10
var bonuses: Array = []
var time_left := 90.0
var rot := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7777
	palette = data.params.get("palette", {})
	target = data.params.get("tr_target", 10)
	time_left = data.params.get("tr_time", 90.0)
	man = StickMan.new()
	man.pos = Vector2(PW / 2, TRAMP_Y - 36)
	vy = -700.0
	airborne = true
	figures = 0
	score = 0
	rot = 0.0
	bonuses.clear()
	for i in 6:
		bonuses.append({"pos": Vector2(rng.randf_range(100, PW - 100), rng.randf_range(80, 380)), "got": false})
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
	var p := man.pos
	vy += GRAV * delta
	p.y += vy * delta
	if airborne:
		if Input.is_action_just_pressed("ui_accept"):
			figures += 1
			rot += PI
			GameManager.add_score(5)
		elif Input.is_action_just_pressed("ui_select"):
			figures += 2
			rot += 2 * PI
			GameManager.add_score(10)
		elif Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
			figures += 1
			rot += PI * 0.5
			GameManager.add_score(3)
	if p.y >= TRAMP_Y - 36:
		p.y = TRAMP_Y - 36
		vy = -min(1050.0, 620.0 + figures * 30.0)
		airborne = true
		figures = 0
		rot = 0.0
	else:
		airborne = p.y < TRAMP_Y - 40
	p.x = clamp(p.x, 60, PW - 60)
	man.pos = p
	man.tilt = rot if airborne else 0.0
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	for b in bonuses:
		if not b.got and man.pos.distance_to(b.pos) < 26:
			b.got = true
			score += 2
			GameManager.add_score(20)
	if score >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1030"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	for b in bonuses:
		if b.got:
			continue
		draw_circle(b.pos, 10, Color("ffcc00"))
		draw_circle(b.pos, 5, Color("ffffff"))
	var tw := 200.0
	draw_line(Vector2(PW / 2 - tw / 2, TRAMP_Y), Vector2(PW / 2 + tw / 2, TRAMP_Y), Color("888888"), 4.0)
	draw_line(Vector2(PW / 2 - tw / 2, TRAMP_Y), Vector2(PW / 2 - tw / 2 + 20, TRAMP_Y + 40), Color("888888"), 4.0)
	draw_line(Vector2(PW / 2 + tw / 2, TRAMP_Y), Vector2(PW / 2 + tw / 2 - 20, TRAMP_Y + 40), Color("888888"), 4.0)
	draw_line(Vector2(PW / 2 - tw / 2, TRAMP_Y + 4), Vector2(PW / 2 + tw / 2, TRAMP_Y + 4), Color(palette.get("player", "ffee00")), 5.0)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Figures / Score: %d/%d   Temps: %d   En l'air: Entree=salto Shift=double salto Fleche=vrille" % [score, target, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pellet_col)
