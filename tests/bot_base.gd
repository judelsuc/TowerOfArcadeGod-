class_name BotBase
extends RefCounted
## Un robot lit l'état du jeu (g) mais n'agit que par de vrais événements clavier/souris.
## Sous-classe : tests/bots/<famille>.gd, redéfinir tick(f), f = numéro d'image depuis le début du jeu.

const KEYS := {"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN, "accept": KEY_SPACE, "jump": KEY_UP, "b": KEY_X, "c": KEY_SHIFT, "enter": KEY_ENTER}

var g: StyleBase
var _down := {}
var _release_at := {}
var _frame := 0
var used := {}
var mouse := Vector2.ZERO
var mouse_down := false

func tick(_f: int) -> void:
	pass

func step(f: int) -> void:
	_frame = f
	for k in _release_at.keys():
		if f >= _release_at[k]:
			_release_at.erase(k)
			_key(k, false)
	tick(f)
	Input.flush_buffered_events()

func _key(k: int, pressed: bool) -> void:
	if _down.get(k, false) == pressed:
		return
	_down[k] = pressed
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pressed
	Input.parse_input_event(e)

## Maintient ou relâche une touche.
func hold(name: String, on := true) -> void:
	if on:
		used[name] = true
	if _release_at.has(KEYS[name]) and not on:
		return
	_key(KEYS[name], on)

## Direction exclusive : -1, 0, 1.
func axis_x(v: float) -> void:
	hold("left", v < 0)
	hold("right", v > 0)

func axis_y(v: float) -> void:
	hold("up", v < 0)
	hold("down", v > 0)

## Appui bref. Sans effet si la touche est encore enfoncée.
func tap(name: String, frames := 2) -> void:
	tap_key(KEYS[name], frames)
	used[name] = true

func tap_key(k: int, frames := 2) -> void:
	if _down.get(k, false):
		return
	_key(k, true)
	_release_at[k] = _frame + frames

func type_letter(c: String) -> void:
	var k := c.to_upper().unicode_at(0)
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = k
	e.pressed = true
	Input.parse_input_event(e)
	var r := e.duplicate()
	r.pressed = false
	Input.parse_input_event(r)

func move_mouse(p: Vector2) -> void:
	used["mouse"] = true
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	m.relative = p - mouse
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if mouse_down else 0
	mouse = p
	Input.parse_input_event(m)

func button(pressed: bool, p := mouse, index := MOUSE_BUTTON_LEFT) -> void:
	used["mouse"] = true
	mouse_down = pressed
	var b := InputEventMouseButton.new()
	b.button_index = index
	b.pressed = pressed
	b.position = p
	b.global_position = p
	Input.parse_input_event(b)

func click(p: Vector2) -> void:
	move_mouse(p)
	button(true, p)
	button(false, p)

func release_all() -> void:
	for k in _down.keys():
		_key(k, false)
	if mouse_down:
		button(false)
	_release_at.clear()
