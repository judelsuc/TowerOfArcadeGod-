extends CanvasLayer
## Joystick et boutons virtuels. Ils envoient de vraies touches : aucun jeu n'a besoin de les connaître.
## Actifs d'office sur téléphone, sinon dès le premier contact tactile.
## Un doigt posé ailleurs agit comme le bouton gauche de la souris.
## Paysage : commandes dans les marges. Portrait : commandes sous le jeu.

const GAME := Vector2(960, 580)
## Durées de vibration, en millisecondes. Sous 15 ms, beaucoup de téléphones ne bougent pas.
const TOUCH_MS := 22
const STICK_MS := 15
const ARROWS := {"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN}

var active := false
var portrait := false
var origin := Vector2.ZERO  # position du jeu dans l'écran
var screen_size := GAME
var pad := Node2D.new()

var stick_on := false
var stick_four := false     # une seule direction à la fois (jeux sur grille)
var stick_center := Vector2.ZERO
var stick_r := 85.0
var stick_finger := -1
var stick_vec := Vector2.ZERO

var buttons: Array = []     # {label, key, pos, size (Vector2), round, finger}
var mouse_finger := -1
var signature := ""
var held := {}
var buzz_end := 0
var buzzes := 0              # demandes de vibration (tests)

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pad)
	pad.draw.connect(_draw_pad)
	if OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile"):
		enable()

func enable() -> void:
	if active:
		return
	active = true
	Input.emulate_mouse_from_touch = false
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_window().size_changed.connect(func() -> void: signature = "")

func _process(_delta: float) -> void:
	if not active:
		return
	var s := _signature()
	if s != signature:
		signature = s
		_release_all()
		_layout()
	pad.queue_redraw()

func _screen_name() -> String:
	if get_tree().root.has_node("Pause"):
		return "pause"
	var scr: Node = LevelLoader.screen
	if not is_instance_valid(scr):
		return "main"
	var n := scr.scene_file_path.get_file().get_basename()
	if n == "level" and scr.state == scr.State.OVER:
		return "over"
	return n

func _signature() -> String:
	var n := _screen_name()
	if n == "level" and LevelLoader.screen.data:
		n += str(LevelLoader.screen.data.style_id)
	return "%s %s %s" % [n, get_window().size, SaveSystem.lang]

func _layout() -> void:
	var root := get_window()
	screen_size = root.get_visible_rect().size
	portrait = screen_size.y > GAME.y * 1.35
	origin = ((screen_size - GAME) / 2.0).floor()
	if portrait:
		origin.y = minf(60.0, origin.y)
	root.global_canvas_transform = Transform2D(0.0, origin)
	buttons.clear()
	stick_on = false
	var n := _screen_name()
	if n == "level":
		_level_controls(LevelLoader.screen.data.style_id)
	else:
		_menu_controls(n)

func _fr(fr: String, en: String) -> String:
	return fr if SaveSystem.lang == "fr" else en

func _level_controls(style_id: int) -> void:
	var info := GameInfo.of(style_id)
	var labels := GameInfo.actions(style_id)
	var text: String = info.get("fr", "")
	var all := text == ""
	stick_on = all or _has(text, "Flèche|Haut|Bas|Gauche|Droite|[←→↑↓]")
	stick_four = info.get("stick4", false)
	if info.get("sides", false):
		_side_buttons(labels)
		return
	var keys: Array = []
	for k in labels:
		keys.append([labels[k].to_upper(), k])
	if portrait:
		var top := GAME.y + 30.0
		var mid := top + clampf((screen_size.y - origin.y - top) * 0.5, 230.0, 600.0)
		stick_r = 170.0
		stick_center = Vector2(240, mid)
		var spots := [Vector2(800, mid + 110), Vector2(610, mid + 10), Vector2(800, mid - 110)]
		for i in keys.size():
			_round(keys[i][0], keys[i][1], spots[i], 95.0)
		_round("II", KEY_ESCAPE, Vector2(480, mid + 200), 50.0)
	else:
		stick_r = 85.0
		var m := origin.x
		stick_center = Vector2(-m + maxf(m / 2.0, 100.0), 400)
		var x := GAME.x + m - maxf(m / 2.0, 66.0)
		for i in keys.size():
			_round(keys[i][0], keys[i][1], Vector2(x, 455.0 - i * 124.0), 58.0)
		_round("II", KEY_ESCAPE, Vector2(x, 60), 30.0)

## Flipper, jonglage : un gros bouton par main au lieu du joystick.
func _side_buttons(labels: Dictionary) -> void:
	stick_on = false
	var left := Vector2(170, 0)
	var right := Vector2(790, 0)
	var middle := Vector2(480, 0)
	var r := 140.0
	if portrait:
		var top := GAME.y + 30.0
		var mid := top + clampf((screen_size.y - origin.y - top) * 0.5, 230.0, 600.0)
		left.y = mid
		right.y = mid
		middle.y = mid - 20.0
		_round("II", KEY_ESCAPE, Vector2(480, mid + 200), 50.0)
	else:
		var m := maxf(origin.x / 2.0, 68.0)
		r = 66.0
		left = Vector2(-origin.x + m, 420)
		right = Vector2(GAME.x + origin.x - m, 420)
		middle = Vector2(right.x, 255)
		_round("II", KEY_ESCAPE, Vector2(right.x, 60), 30.0)
	_round("<", KEY_LEFT, left, r)
	_round(">", KEY_RIGHT, right, r)
	if labels.has(KEY_SPACE):
		_round(labels[KEY_SPACE].to_upper(), KEY_SPACE, middle, r * 0.68)

func _has(text: String, pattern: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null

func _menu_controls(n: String) -> void:
	var row: Array = {
		"main": [[_fr("JOUER", "PLAY"), KEY_ENTER], [_fr("AU HASARD", "RANDOM"), KEY_R], [_fr("CHOISIR UN JEU", "PICK A GAME"), KEY_E], ["OPTIONS", KEY_O]],
		"options": [[_fr("LANGUE", "LANGUAGE"), KEY_LEFT], [_fr("MUSIQUE", "MUSIC"), KEY_M], [_fr("BRUITAGES", "SOUNDS"), KEY_S], [_fr("VIBRATIONS", "VIBRATION"), KEY_V], [_fr("RETOUR", "BACK"), KEY_ESCAPE]],
		"interlude": [[_fr("COMMENCER", "START"), KEY_ENTER], ["MENU", KEY_ESCAPE]],
		"select": [[_fr("JOUER", "PLAY"), KEY_ENTER], [_fr("RETOUR", "BACK"), KEY_ESCAPE]],
		"pause": [[_fr("REPRENDRE", "RESUME"), KEY_ESCAPE], [_fr("RECOMMENCER", "RESTART"), KEY_R], ["MENU", KEY_M]],
		"over": [[_fr("REJOUER", "RETRY"), KEY_ENTER], ["MENU", KEY_ESCAPE]],
		"credits": [["MENU", KEY_ESCAPE]],
		"ending": [[_fr("SUITE", "NEXT"), KEY_ENTER]],
		"intro": [[_fr("SUITE", "NEXT"), KEY_ENTER]],
		"stairs": [[_fr("SUITE", "NEXT"), KEY_ENTER]],
	}.get(n, [])
	var size := Vector2(300, 110) if portrait else Vector2(250, 50)
	size.x = minf(size.x, (GAME.x - 15.0 * row.size()) / maxf(1.0, row.size()))
	var y := GAME.y + 130.0 if portrait else 550.0
	for i in row.size():
		var x := GAME.x / 2.0 + (i - (row.size() - 1) / 2.0) * (size.x + 15.0)
		buttons.append({"label": row[i][0], "key": row[i][1], "pos": Vector2(x, y), "size": size, "round": false, "finger": -1})

func _round(label: String, key: int, pos: Vector2, r: float) -> void:
	buttons.append({"label": label, "key": key, "pos": pos, "size": Vector2(r, r), "round": true, "finger": -1})

# ---------- doigts

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not active:
			enable()
			return
		if event.pressed and not event.canceled:
			_down(event.index, event.position)
		else:
			_up(event.index, event.position)
	elif event is InputEventScreenDrag and active:
		_move(event.index, event.position)

## Retour haptique, seulement avec les commandes tactiles. Une vibration forte n'est pas coupée par une petite.
## Safari sur iPhone ne permet pas à une page de vibrer : sans effet.
func vibrate(ms: int) -> void:
	if not active or not SaveSystem.vibrate_on:
		return
	var now := Time.get_ticks_msec()
	if ms < buzz_end - now:
		return
	buzz_end = now + ms
	buzzes += 1
	Input.vibrate_handheld(ms)

func _button_at(p: Vector2) -> Dictionary:
	for b in buttons:
		if b.round and p.distance_to(b.pos) < b.size.x * 1.2:
			return b
		if not b.round and Rect2(b.pos - b.size / 2.0, b.size).grow(6).has_point(p):
			return b
	return {}

func _down(i: int, p: Vector2) -> void:
	var b := _button_at(p)
	if not b.is_empty():
		if b.finger < 0:
			b.finger = i
			vibrate(TOUCH_MS)
			_key(b.key, true)
		return
	if stick_on and stick_finger < 0 and p.distance_to(stick_center) < stick_r * 1.5:
		stick_finger = i
		_steer(p)
		return
	if mouse_finger < 0 and Rect2(0, 0, GAME.x, 540).has_point(p):
		mouse_finger = i
		_mouse_move(p)
		_mouse_button(p, true)

func _move(i: int, p: Vector2) -> void:
	if i == stick_finger:
		_steer(p)
	elif i == mouse_finger:
		_mouse_move(p)

func _up(i: int, p: Vector2) -> void:
	if i == stick_finger:
		stick_finger = -1
		stick_vec = Vector2.ZERO
		_apply_stick()
	elif i == mouse_finger:
		mouse_finger = -1
		_mouse_button(p, false)
	for b in buttons:
		if b.finger == i:
			b.finger = -1
			_key(b.key, false)

func _steer(p: Vector2) -> void:
	stick_vec = ((p - stick_center) / stick_r).limit_length(1.0)
	_apply_stick()

func _apply_stick() -> void:
	var before := _stick_keys()
	var v := stick_vec
	if v.length() < 0.28:
		v = Vector2.ZERO
	elif stick_four:
		v = Vector2(signf(v.x), 0) if absf(v.x) > absf(v.y) else Vector2(0, signf(v.y))
	else:
		v = v.normalized()
	_key(KEY_LEFT, v.x < -0.38)
	_key(KEY_RIGHT, v.x > 0.38)
	_key(KEY_UP, v.y < -0.5)
	_key(KEY_DOWN, v.y > 0.5)
	var now := _stick_keys()
	if now != before and now != 0:
		vibrate(STICK_MS)

func _stick_keys() -> int:
	return int(held.get(KEY_LEFT, false)) + 2 * int(held.get(KEY_RIGHT, false)) + 4 * int(held.get(KEY_UP, false)) + 8 * int(held.get(KEY_DOWN, false))

func _release_all() -> void:
	for k in held.keys():
		_key(k, false)
	if mouse_finger >= 0:
		_mouse_button(get_window().get_mouse_position(), false)
	stick_finger = -1
	mouse_finger = -1
	stick_vec = Vector2.ZERO

# ---------- événements envoyés au jeu

func _key(k: int, pressed: bool) -> void:
	if held.get(k, false) == pressed:
		return
	held[k] = pressed
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pressed
	Input.parse_input_event(e)

func _mouse_move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = get_window().get_final_transform() * p
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if mouse_finger >= 0 else 0
	Input.parse_input_event(e)

func _mouse_button(p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = get_window().get_final_transform() * p
	e.global_position = e.position
	Input.parse_input_event(e)

# ---------- dessin

## Nom de l'action, un mot par ligne, aussi gros que le bouton le permet.
func _round_label(b: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	var words: PackedStringArray = b.label.split(" ")
	var wide := 1.0
	for q in words:
		wide = maxf(wide, font.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x)
	var fs := int(minf(b.size.x * (0.62 if words.size() == 1 else 0.44), 40.0 * b.size.x * 1.66 / wide))
	var y: float = b.pos.y + fs * 0.36 - (words.size() - 1) * fs * 0.5
	for i in words.size():
		for o in [Vector2(0.6, 0), Vector2(-0.6, 0)]:  # un peu plus gras
			pad.draw_string(font, Vector2(b.pos.x - b.size.x, y + i * fs) + o, words[i], HORIZONTAL_ALIGNMENT_CENTER, b.size.x * 2.0, fs, Color.WHITE)

func _draw_pad() -> void:
	if not active:
		return
	# Cache ce que les jeux dessinent hors de leur zone.
	var dark := Color("0a0a16")
	var full := Rect2(-origin, screen_size)
	pad.draw_rect(Rect2(full.position.x, full.position.y, origin.x, full.size.y), dark)
	pad.draw_rect(Rect2(GAME.x, full.position.y, origin.x + 1.0, full.size.y), dark)
	pad.draw_rect(Rect2(0, full.position.y, GAME.x, origin.y), dark)
	pad.draw_rect(Rect2(0, GAME.y, GAME.x, full.end.y - GAME.y), dark)
	var font := UiTheme.font()
	if stick_on:
		pad.draw_circle(stick_center, stick_r, Color(1, 1, 1, 0.10))
		pad.draw_arc(stick_center, stick_r, 0, TAU, 48, Color(1, 1, 1, 0.45), 3.0, true)
		pad.draw_circle(stick_center + stick_vec * stick_r * 0.6, stick_r * 0.42, Color(1, 0.93, 0, 0.75 if stick_finger >= 0 else 0.45))
	for b in buttons:
		var on: bool = b.finger >= 0
		var fill := Color(0.35, 0.6, 1.0, 0.75 if on else 0.35)
		var fs := 14
		if b.round:
			pad.draw_circle(b.pos, b.size.x, fill)
			pad.draw_arc(b.pos, b.size.x, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0, true)
			_round_label(b)
			continue
		else:
			var r := Rect2(b.pos - b.size / 2.0, b.size)
			fill.a = 1.0
			pad.draw_rect(r, Color("5a90ff") if on else Color("26407a"))
			pad.draw_rect(r, Color("99bbff"), false, 2.0)
			fs = int(minf(20 if portrait else 15, (b.size.x - 12.0) / b.label.length()))
		pad.draw_string(font, Vector2(b.pos.x - b.size.x, b.pos.y + fs * 0.5), b.label, HORIZONTAL_ALIGNMENT_CENTER, b.size.x * 2.0, fs, Color.WHITE)
