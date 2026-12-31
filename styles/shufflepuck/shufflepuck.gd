extends StyleBase
## Shufflepuck Café : table vue en perspective, la raquette avance et recule, son élan passe au palet.

const INFO := {
	"title": "Shufflepuck",
	"fr": "Flèches ou Glisser : bouger la raquette (avancer = smash)",
	"en": "Arrows or Drag: move the paddle (push forward = smash)",
	"goal_fr": "Envoie le palet derrière l'adversaire avant qu'il ne marque ses points.",
	"goal_en": "Send the puck past your opponent before he scores his points.",
}
const PW := 960.0
const PH := 540.0
const HALF_W := 200.0        # table : x de -200 à 200, z de 0 (joueur) à 1000 (adversaire)
const LEN := 1000.0
const PUCK_R := 18.0
const PAD := 48.0
const P_ZMAX := 260.0
const P_SPEED := 620.0
const AI_Z := 945.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var pad := Vector2(0, 90)
var pad_v := Vector2.ZERO
var ai_x := 0.0
var ai_speed := 260.0
var ai_err := 0.0
var ai_sloppy := 90.0
var puck := Vector2(0, 500)
var puck_v := Vector2.ZERO
var serve_t := 1.0
var serve_dir := -1.0
var p_score := 0
var ai_score := 0
var goal_to := 5
var round_time := 120.0
var goal_flash := 0.0
var goal_mine := false
var use_mouse := false
var mouse_goal := Vector2.ZERO
var trail: Array = []
var hit_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1919
	palette = data.params.get("palette", {})
	goal_to = data.params.get("sh_goal", 5)
	round_time = data.params.get("sh_time", 120.0)
	ai_speed = rng.randf_range(230.0, 310.0)
	ai_sloppy = rng.randf_range(75.0, 105.0)

static func project(p: Vector2, h := 0.0) -> Vector2:
	var s := 1.0 / (1.0 + p.y / 600.0)
	return Vector2(480.0 + p.x * 1.9 * s, 110.0 + (400.0 - h) * s)

## Position sur la table d'un point de l'écran.
static func unproject(q: Vector2) -> Vector2:
	var s := clampf((q.y - 110.0) / 400.0, 0.3, 1.0)
	return Vector2((q.x - 480.0) / (1.9 * s), 600.0 * (1.0 / s - 1.0))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		use_mouse = true
		mouse_goal = unproject(event.position)

func _physics_process(delta: float) -> void:
	queue_redraw()
	if finished:
		return
	round_time -= delta
	goal_flash = maxf(0.0, goal_flash - delta)
	hit_t = maxf(0.0, hit_t - delta)
	_move_pad(delta)
	_move_ai(delta)
	if serve_t > 0.0:
		serve_t -= delta
		if serve_t <= 0.0:
			puck_v = Vector2(rng.randf_range(-140, 140), serve_dir * 380.0)
			ai_err = rng.randf_range(-0.5, 0.5) * ai_sloppy
	else:
		_move_puck(delta)
	if p_score >= goal_to or ai_score >= goal_to:
		_end(p_score > ai_score)
	elif round_time <= 0.0:
		_end(p_score > ai_score)

func _move_pad(delta: float) -> void:
	var old := pad
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_down", "ui_up"))
	if dir != Vector2.ZERO:
		use_mouse = false
		pad += dir * P_SPEED * delta
	elif use_mouse:
		pad = pad.move_toward(mouse_goal, 1500.0 * delta)
	pad.x = clampf(pad.x, -HALF_W + PAD, HALF_W - PAD)
	pad.y = clampf(pad.y, 30.0, P_ZMAX)
	pad_v = (pad - old) / delta

func _move_ai(delta: float) -> void:
	var goal := 0.0
	if puck_v.y > 0.0 and puck.y > 250.0:
		goal = _arrival_x() + ai_err
	ai_x = move_toward(ai_x, clampf(goal, -HALF_W + PAD, HALF_W - PAD), ai_speed * delta)

## Où le palet arrivera sur la ligne de l'adversaire, rebonds compris.
func _arrival_x() -> float:
	var x := puck.x + puck_v.x * (AI_Z - puck.y) / maxf(puck_v.y, 1.0)
	var w := HALF_W - PUCK_R
	x = fposmod(x + w, 4.0 * w)
	return x - w if x <= 2.0 * w else 3.0 * w - x

func _move_puck(delta: float) -> void:
	trail.append(puck)
	if trail.size() > 10:
		trail.pop_front()
	var old := puck
	puck += puck_v * delta
	var w := HALF_W - PUCK_R
	if absf(puck.x) > w:
		puck.x = signf(puck.x) * (2.0 * w - absf(puck.x))
		puck_v.x = -puck_v.x
	# raquette du joueur : test sur tout le trajet, raquette mobile comprise
	var pad_old := pad.y - pad_v.y * delta
	if puck_v.y - pad_v.y < 0.0 and old.y >= pad_old - 6.0 and puck.y - PUCK_R <= pad.y and absf(puck.x - pad.x) < PAD + PUCK_R:
		puck.y = pad.y + PUCK_R + 1.0
		puck_v.y = clampf(absf(puck_v.y) * 0.75 + 130.0 + maxf(0.0, pad_v.y) * 0.75, 360.0, 1050.0)
		puck_v.x = clampf(puck_v.x + (puck.x - pad.x) * 4.0 + clampf(pad_v.x, -P_SPEED, P_SPEED) * 0.35, -600.0, 600.0)
		ai_err = rng.randf_range(-1.0, 1.0) * ai_sloppy * clampf(puck_v.y / 700.0, 0.6, 1.4)
		hit_t = 0.15
		GameManager.add_score(2)
	if puck_v.y > 0.0 and old.y <= AI_Z and puck.y + PUCK_R >= AI_Z and absf(puck.x - ai_x) < PAD + PUCK_R:
		puck.y = AI_Z - PUCK_R - 1.0
		puck_v.y = -clampf(puck_v.y * 0.7 + rng.randf_range(80.0, 200.0), 360.0, 680.0)
		puck_v.x = clampf(puck_v.x * 0.7 + (puck.x - ai_x) * 3.0 + rng.randf_range(-90, 90), -320.0, 320.0)
		hit_t = 0.15
	if puck.y < -40.0:
		ai_score += 1
		_point(false)
	elif puck.y > LEN + 40.0:
		p_score += 1
		GameManager.add_score(40)
		_point(true)

func _point(mine: bool) -> void:
	goal_flash = 1.0
	goal_mine = mine
	serve_dir = 1.0 if mine else -1.0
	serve_t = 0.9
	puck = Vector2(0, 500)
	puck_v = Vector2.ZERO
	trail.clear()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([project(a), project(b), project(c), project(d)]), col)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ffaa44"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg.lightened(0.05))
	draw_rect(Rect2(0, 0, PW, 245), bg.lightened(0.12))
	_draw_rival(Color("ff6655"))
	# bords puis plateau
	var e := HALF_W + 16.0
	_quad(Vector2(-e, -20), Vector2(e, -20), Vector2(e, LEN + 25), Vector2(-e, LEN + 25), wall_col.darkened(0.3))
	_quad(Vector2(-HALF_W, -20), Vector2(HALF_W, -20), Vector2(HALF_W, LEN), Vector2(-HALF_W, LEN), Color("1d5a78"))
	draw_line(project(Vector2(-HALF_W, 500)), project(Vector2(HALF_W, 500)), Color(1, 1, 1, 0.6), 3.0)
	draw_line(project(Vector2(-HALF_W, P_ZMAX + 20)), project(Vector2(HALF_W, P_ZMAX + 20)), Color(1, 1, 1, 0.2), 2.0)
	var ring := PackedVector2Array()
	for i in 33:
		ring.append(project(Vector2(0, 500) + Vector2.from_angle(i * TAU / 32.0) * 70.0))
	draw_polyline(ring, Color(1, 1, 1, 0.6), 3.0)
	_paddle(Vector2(ai_x, AI_Z), Color("ff6655"))
	for i in trail.size():
		var q: Vector2 = project(trail[i])
		_disc(q, PUCK_R * 1.9 / (1.0 + trail[i].y / 600.0) * 0.8, Color(1, 1, 1, 0.05 + 0.02 * i))
	var pr := PUCK_R * 1.9 / (1.0 + puck.y / 600.0)
	var pp := project(puck)
	if finished == false or absf(puck.y - 500.0) < 1.0:
		_disc(pp + Vector2(0, 3), pr, Color("555566"))
		_disc(pp - Vector2(0, pr * 0.25), pr, Color.WHITE)
	_paddle(pad, player_col)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_string(font, Vector2(40, 60), "%d" % p_score, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, player_col)
	draw_string(font, Vector2(760, 60), "%d" % ai_score, HORIZONTAL_ALIGNMENT_RIGHT, 160, 44, Color("ff6655"))
	draw_string(font, Vector2(40, 84), "TOI" if fr else "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, player_col)
	draw_string(font, Vector2(760, 84), "RIVAL", HORIZONTAL_ALIGNMENT_RIGHT, 160, 12, Color("ff6655"))
	draw_string(font, Vector2(40, 108), ("en %d points" if fr else "first to %d") % goal_to, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	draw_string(font, Vector2(760, 108), "%d s" % ceili(maxf(0.0, round_time)), HORIZONTAL_ALIGNMENT_RIGHT, 160, 12, Color.WHITE)
	if goal_flash > 0.0 and not finished:
		var t := ("POINT !" if fr else "POINT!") if goal_mine else ("RATÉ !" if fr else "MISSED!")
		draw_string_outline(font, Vector2(0, 330), t, HORIZONTAL_ALIGNMENT_CENTER, PW, 40, 12, Color.BLACK)
		draw_string(font, Vector2(0, 330), t, HORIZONTAL_ALIGNMENT_CENTER, PW, 40, Color("66ffcc") if goal_mine else Color("ff6655"))

func _disc(p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		pts.append(p + Vector2(cos(i * TAU / 20.0) * r, sin(i * TAU / 20.0) * r * 0.5))
	draw_colored_polygon(pts, col)

func _paddle(p: Vector2, col: Color) -> void:
	var a := project(p + Vector2(-PAD, 0))
	var b := project(p + Vector2(PAD, 0))
	var h := (b.x - a.x) * 0.3
	draw_colored_polygon(PackedVector2Array([a, b, b - Vector2(0, h), a - Vector2(0, h)]), Color(col, 0.55))
	draw_rect(Rect2(a - Vector2(0, h), Vector2(b.x - a.x, h)), col, false, 3.0)
	draw_line(a, b, col.lightened(0.4), 5.0)

func _draw_rival(col: Color) -> void:
	var c := Vector2(480 + ai_x * 0.45, 176)
	draw_line(c + Vector2(0, 100), c + Vector2(0, 20), col, 26.0)
	var hand := project(Vector2(ai_x, AI_Z), 10.0)
	draw_line(c + Vector2(-30, 26), hand + Vector2(-10, 0), col, 9.0)
	draw_line(c + Vector2(30, 26), hand + Vector2(10, 0), col, 9.0)
	draw_line(c + Vector2(-34, 26), c + Vector2(34, 26), col, 14.0)
	draw_circle(c - Vector2(0, 14), 30, col)
	for s in [-1, 1]:
		var look := Vector2(clampf(puck.x * 0.03, -4, 4), 4)
		draw_circle(c + Vector2(s * 12, -18), 8, Color.WHITE)
		draw_circle(c + Vector2(s * 12, -18) + look, 4, Color.BLACK)
	var smile := 8.0 if ai_score >= p_score else -8.0
	draw_polyline(PackedVector2Array([c + Vector2(-12, 2), c + Vector2(0, 2 + smile * 0.6), c + Vector2(12, 2)]), Color.BLACK, 3.0)
