extends StyleBase
## Punch-Out!! : le boxeur est vu de dos, le champion annonce ses coups, on esquive puis on punit.

const INFO := {
	"title": "Punch-Out",
	"fr": "←→ : esquiver  ↓ : garde  Espace : frapper  Maj : uppercut (1 étoile)",
	"en": "←→: dodge  ↓: block  Space: punch  Shift: uppercut (1 star)",
	"goal_fr": "Esquive quand son gant clignote, puis frappe. Rouge : la garde ne suffit pas !",
	"goal_en": "Dodge when his glove flashes, then hit back. Red: blocking won't save you!",
}
const PW := 960.0
const PH := 540.0
const DODGE_LEN := 0.42
const DODGE_CD := 0.62
const STRIKE_LEN := 0.3
const COUNTER_WINDOW := 0.14

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var won := false

# joueur
var p_hp := 100.0
var p_state := "ready"      # ready, dodge, punch, upper, block, hurt
var p_t := 0.0
var p_side := 1
var p_cd := 0.0
var p_x := 0.0
var stars := 0

# champion
var e_max := 100.0
var e_hp := 100.0
var e_state := "guard"      # guard, tell, strike, open, hurt, down
var e_t := 0.0
var e_side := 1
var e_red := false
var e_open := 0.0           # durée d'ouverture restante
var e_hit := 0.0            # secousse après un coup reçu
var e_downs := 0
var tell_len := 0.6
var pause_min := 0.7

var round_time := 90.0
var msg := ""
var msg_col := Color.WHITE
var msg_t := 0.0
var shake := 0.0
var clock := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4141
	palette = data.params.get("palette", {})
	round_time = data.params.get("po_time", 90.0)
	e_max = data.params.get("po_hp", 100.0)
	e_hp = e_max
	tell_len = rng.randf_range(0.55, 0.7)
	pause_min = rng.randf_range(0.5, 0.9)
	e_t = 1.2

func _physics_process(delta: float) -> void:
	clock += delta
	msg_t = maxf(0.0, msg_t - delta)
	shake = maxf(0.0, shake - delta * 30.0)
	e_hit = maxf(0.0, e_hit - delta)
	queue_redraw()
	if finished:
		return
	round_time -= delta
	_player(delta)
	_enemy(delta)
	if finished:
		return
	if p_hp <= 0.0:
		_end(false)
	elif round_time <= 0.0:
		_end(e_hp / e_max + (1.0 if e_downs == 0 else 0.0) < p_hp / 100.0)

func _player(delta: float) -> void:
	p_t = maxf(0.0, p_t - delta)
	p_cd = maxf(0.0, p_cd - delta)
	if p_t <= 0.0:
		p_state = "ready"
	p_x = move_toward(p_x, p_side * 120.0 if p_state == "dodge" else 0.0, 900.0 * delta)
	if p_state != "ready" and p_state != "block":
		return
	p_state = "ready"
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		if p_cd <= 0.0:
			p_side = -1 if Input.is_action_just_pressed("ui_left") else 1
			p_state = "dodge"
			p_t = DODGE_LEN
			p_cd = DODGE_CD
	elif Input.is_action_just_pressed("btn_c") and stars > 0:
		stars -= 1
		p_state = "upper"
		p_t = 0.45
		_hit(24.0)
	elif Input.is_action_just_pressed("ui_accept"):
		p_side = -p_side
		p_state = "punch"
		p_t = 0.22
		_hit(5.0)
	elif Input.is_action_pressed("ui_down"):
		p_state = "block"

func _hit(dmg: float) -> void:
	match e_state:
		"open":
			_damage(dmg)
			e_open -= 0.1
		"tell":
			if e_t <= COUNTER_WINDOW:
				stars = mini(3, stars + 1)
				_say("CONTRE ! +1 ÉTOILE", "COUNTER! +1 STAR", Color("ffdd44"))
				_damage(dmg + 5.0)
				if e_state != "down":
					e_state = "open"
					e_open = 0.9
			else:
				_blocked()
		"guard", "strike":
			_blocked()

func _blocked() -> void:
	p_t = 0.5
	_say("BLOQUÉ", "BLOCKED", Color("99aacc"))
	if e_state == "guard":
		e_t = minf(e_t, 0.15)

func _damage(dmg: float) -> void:
	e_hp = maxf(0.0, e_hp - dmg)
	e_hit = 0.12
	shake = 3.0
	GameManager.add_score(int(dmg))
	if e_hp <= 0.0:
		e_downs += 1
		e_state = "down"
		e_t = 3.2
		shake = 8.0
		if e_downs >= 2:
			_say("K.O. !", "K.O.!", Color("ffdd44"))
			_end(true)

func _enemy(delta: float) -> void:
	e_t -= delta
	match e_state:
		"guard":
			if e_t <= 0.0:
				e_state = "tell"
				e_side = 1 if rng.randf() < 0.5 else -1
				e_red = rng.randf() < 0.35
				e_t = tell_len * (0.8 if e_downs > 0 else 1.0)
		"tell":
			if e_t <= 0.0:
				e_state = "strike"
				e_t = STRIKE_LEN
				_strike()
		"strike":
			if e_t <= 0.0:
				_guard()
		"open":
			e_open -= delta
			if e_open <= 0.0:
				_guard()
		"down":
			if e_t <= 0.0:
				e_hp = e_max * 0.6
				_say("IL SE RELÈVE !", "HE GETS UP!", Color("ff8866"))
				_guard()

func _guard() -> void:
	e_state = "guard"
	e_t = rng.randf_range(pause_min, pause_min + 0.7)

func _strike() -> void:
	if p_state == "dodge":
		_say("ESQUIVÉ ! FRAPPE !", "DODGED! HIT HIM!", Color("66ffcc"))
		GameManager.add_score(5)
		e_state = "open"
		e_open = 1.45
	elif p_state == "block" and not e_red:
		_say("PARÉ", "BLOCKED IT", Color("66ccff"))
		e_state = "open"
		e_open = 0.6
	else:
		p_hp = maxf(0.0, p_hp - (20.0 if e_red else 14.0))
		p_state = "hurt"
		p_t = 0.5
		shake = 9.0
		stars = 0
		_say("TOUCHÉ !", "OUCH!", Color("ff5555"))

func _say(fr: String, en: String, col: Color) -> void:
	msg = fr if SaveSystem.lang == "fr" else en
	msg_col = col
	msg_t = 0.9

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		GameManager.add_score(200 + int(p_hp))
		level_won.emit()
	else:
		p_state = "down"
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var player_col := Color(palette.get("player", "ffee00"))
	var off := Vector2(sin(clock * 90.0), cos(clock * 70.0)) * shake
	draw_rect(Rect2(0, 0, PW, PH), bg.lightened(0.06))
	# public, cordes et tapis vu en perspective
	for i in 60:
		draw_circle(Vector2((i * 97) % 960, 110 + (i * 53) % 130), 13, bg.lightened(0.14 + 0.04 * (i % 3)))
	draw_colored_polygon(PackedVector2Array([Vector2(190, 330), Vector2(770, 330), Vector2(960, 540), Vector2(0, 540)]), Color("35618a"))
	for i in 3:
		var y := 235.0 + i * 32.0
		draw_line(Vector2(190, y), Vector2(770, y), wall_col, 4.0)
		draw_line(Vector2(190, y), Vector2(0, y - 40 + i * 30), wall_col, 4.0)
		draw_line(Vector2(770, y), Vector2(960, y - 40 + i * 30), wall_col, 4.0)
	for x in [190, 770]:
		draw_line(Vector2(x, 215), Vector2(x, 335), Color.WHITE, 10.0)
	draw_set_transform(off)
	_draw_enemy(Color("ff7755"))
	_draw_player(player_col)
	draw_set_transform(Vector2.ZERO)
	_bar(Rect2(40, 34, 330, 22), p_hp / 100.0, player_col, true)
	_bar(Rect2(590, 34, 330, 22), e_hp / e_max, Color("ff7755"), false)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	draw_string(font, Vector2(40, 78), "TOI" if fr else "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, player_col)
	draw_string(font, Vector2(590, 78), "CHAMPION", HORIZONTAL_ALIGNMENT_RIGHT, 330, 12, Color("ff7755"))
	draw_string(font, Vector2(410, 58), "%d" % ceili(maxf(0.0, round_time)), HORIZONTAL_ALIGNMENT_CENTER, 140, 26, Color.WHITE)
	for i in 3:
		_star(Vector2(130 + i * 28, 72), 11, Color("ffdd44") if i < stars else Color("333344"))
	if msg_t > 0.0:
		_text(msg, 118, 22, msg_col)
	if e_state == "down" and not finished:
		_text("%d" % clampi(int((3.2 - e_t) / 0.4) + 1, 1, 8), 190, 44, Color.WHITE)

func _text(t: String, y: float, size: int, col: Color) -> void:
	draw_string_outline(UiTheme.font(), Vector2(0, y), t, HORIZONTAL_ALIGNMENT_CENTER, PW, size, 10, Color.BLACK)
	draw_string(UiTheme.font(), Vector2(0, y), t, HORIZONTAL_ALIGNMENT_CENTER, PW, size, col)

func _star(p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(p + Vector2.from_angle(-PI / 2 + i * TAU / 10.0) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)

## Articulations : épaules, coudes à mi-chemin, gants.
func _arm(sh: Vector2, glove: Vector2, bend: Vector2, col: Color, w: float, r: float, glove_col: Color) -> void:
	var elbow := (sh + glove) * 0.5 + bend
	draw_line(sh, elbow, col, w)
	draw_line(elbow, glove, col, w)
	draw_circle(elbow, w * 0.5, col)
	draw_circle(glove, r + 2, Color(0, 0, 0, 0.5))
	draw_circle(glove, r, glove_col)

func _draw_enemy(col: Color) -> void:
	var f := Vector2(480, 420)
	if e_state == "down":
		draw_line(f + Vector2(-110, 0), f + Vector2(20, -8), col, 16.0)
		draw_line(f + Vector2(20, -8), f + Vector2(110, 10), col, 14.0)
		draw_circle(f + Vector2(-145, -6), 30, col)
		draw_circle(f + Vector2(-60, 26), 20, Color("cc2222"))
		draw_circle(f + Vector2(60, -28), 20, Color("cc2222"))
		return
	var bob := sin(clock * 6.0) * 5.0
	var lean := Vector2(sin(clock * 3.0) * 14.0, bob)
	if e_state == "tell":
		lean = Vector2(e_side * 26.0, 8)
	elif e_state == "strike":
		lean = Vector2(-e_side * 10.0, 26)
	elif e_state == "open":
		lean = Vector2(sin(clock * 10.0) * 16.0, 14)
	if e_hit > 0.0:
		lean += Vector2(p_side * -18.0, -8)
	var hip := f + Vector2(lean.x * 0.3, -105)
	var chest := f + Vector2(lean.x, -200 + lean.y)
	var body := Color.WHITE if e_hit > 0.0 else col
	for s in [-1, 1]:
		draw_line(hip, f + Vector2(s * 34, -50), body, 14.0)
		draw_line(f + Vector2(s * 34, -50), f + Vector2(s * 38, 0), body, 14.0)
	draw_line(hip, chest, body, 26.0)
	draw_rect(Rect2(hip + Vector2(-30, -12), Vector2(60, 34)), Color("3344cc"))
	draw_line(chest + Vector2(-42, 0), chest + Vector2(42, 0), body, 18.0)
	var head := chest + Vector2(0, -48)
	draw_circle(head, 34, body)
	# visage
	var eye := Color.BLACK if e_state != "tell" else Color("ff2222")
	for s in [-1, 1]:
		if e_state == "open":
			draw_line(head + Vector2(s * 12 - 5, -10), head + Vector2(s * 12 + 5, 0), Color.BLACK, 3.0)
			draw_line(head + Vector2(s * 12 + 5, -10), head + Vector2(s * 12 - 5, 0), Color.BLACK, 3.0)
		else:
			draw_circle(head + Vector2(s * 12, -5), 5, eye)
			draw_line(head + Vector2(s * 20, -16), head + Vector2(s * 5, -11), Color.BLACK, 3.0)
	draw_line(head + Vector2(-10, 15), head + Vector2(10, 15), Color.BLACK, 4.0)
	var red := Color("cc2222")
	for s in [-1, 1]:
		var g := chest + Vector2(s * 26, -26 + bob)
		var r := 21.0
		var gc := red
		if e_state == "open":
			g = chest + Vector2(s * 66, 80)
		elif e_state == "tell" and s == e_side:
			g = chest + Vector2(s * 105, -60)
			var warn := Color("ff2200") if e_red else Color("ffee22")
			gc = warn if fmod(clock, 0.14) < 0.07 else Color.WHITE
			r = 27.0
		elif e_state == "strike" and s == e_side:
			g = Vector2(480, 372)
			r = 36.0
		_arm(chest + Vector2(s * 42, 0), g, Vector2(s * 26, 18), body, 13.0, r, gc)
	if e_state == "tell":
		_text("!", head.y - 40, 34, Color("ff3311") if e_red else Color("ffee22"))
	if e_state == "open":
		for i in 4:
			_star(head + Vector2(cos(clock * 5.0 + i * TAU / 4.0) * 52, -40 + sin(clock * 5.0 + i * TAU / 4.0) * 10), 9, Color("ffdd44"))

func _draw_player(col: Color) -> void:
	var c := Vector2(480 + p_x, 470)
	if p_state == "down":
		draw_line(Vector2(400, 505), Vector2(520, 510), col, 14.0)
		draw_line(Vector2(520, 510), Vector2(600, 500), col, 12.0)
		draw_circle(Vector2(372, 500), 22, col)
		return
	if p_state == "hurt":
		c += Vector2(sin(clock * 50.0) * 6.0, 14)
		col = col.lerp(Color.RED, 0.5)
	elif p_state == "punch":
		c.y -= 26
	elif p_state == "upper":
		c.y -= 52
	elif p_state == "block":
		c.y += 10
	c.y += sin(clock * 8.0) * 3.0
	var tilt := p_x * 0.18
	var chest := c + Vector2(tilt, -84)
	for s in [-1, 1]:
		draw_line(c, c + Vector2(s * 22 - p_x * 0.1, 36), col, 11.0)
		draw_line(c + Vector2(s * 22 - p_x * 0.1, 36), Vector2(480 + p_x * 0.8 + s * 26, 536), col, 11.0)
	draw_line(c, chest, col, 20.0)
	draw_rect(Rect2(c + Vector2(-23, -10), Vector2(46, 28)), Color("22aa55"))
	draw_line(chest + Vector2(-30, 0), chest + Vector2(30, 0), col, 14.0)
	var glove := Color("22cc66")
	for s in [-1, 1]:
		var g := chest + Vector2(s * 44, -10)
		var bend := Vector2(s * 16, 16)
		if p_state == "block":
			g = chest + Vector2(s * 17, -44)
		elif (p_state == "punch" or p_state == "upper") and s == p_side:
			g = Vector2(480 + s * 14, 215 if p_state == "punch" else 185)
			bend = Vector2(s * 12, 0)
		_arm(chest + Vector2(s * 30, 0), g, bend, col, 10.0, 17.0, glove)
	draw_circle(chest + Vector2(tilt * 0.4, -34), 25, col.darkened(0.12))
	draw_circle(chest + Vector2(tilt * 0.4, -37), 23, Color("222222"))

func _bar(r: Rect2, v: float, col: Color, from_right: bool) -> void:
	draw_rect(r.grow(3), Color.WHITE)
	draw_rect(r, Color("441111"))
	var w := r.size.x * clampf(v, 0.0, 1.0)
	draw_rect(Rect2(r.end.x - w if from_right else r.position.x, r.position.y, w, r.size.y), col)
