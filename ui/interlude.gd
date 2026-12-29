extends Node2D

signal finished

const AUTO := 8.0

var data: LevelData = null
var done := false
var t := 0.0

func setup(level_data: LevelData) -> void:
	data = level_data
	var palette: Dictionary = data.params.get("palette", {})
	var bg := ParallaxBG.new()
	bg.z_index = -100
	add_child(bg)
	bg.setup_bg(data.seed, palette, data.params.get("theme", "space"))
	var floor_label := _make_label(Vector2(0, 70), Vector2(960, 40), 28)
	floor_label.text = I18n.t("floor") % [data.floor, TowerManager.RUN_LENGTH]
	floor_label.add_theme_color_override("font_color", Color(palette.get("wall", "00ffff")))
	var god_label := _make_label(Vector2(0, 130), Vector2(960, 50), 22)
	god_label.text = "⚡ %s" % data.god_name
	god_label.add_theme_color_override("font_color", Color(palette.get("player", "ffee00")))
	var challenge_label := _make_label(Vector2(120, 205), Vector2(720, 60), 16)
	challenge_label.text = data.challenge
	challenge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	challenge_label.add_theme_color_override("font_color", Color(palette.get("wall", "00ffff")))
	var anecdote_label := _make_label(Vector2(120, 285), Vector2(720, 150), 14)
	anecdote_label.text = data.anecdote
	anecdote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	anecdote_label.add_theme_color_override("font_color", Color(palette.get("pellet", "ffffff")))
	var hint_label := _make_label(Vector2(0, 465), Vector2(960, 40), 16)
	hint_label.text = I18n.t("begin")
	hint_label.add_theme_color_override("font_color", Color(palette.get("pellet", "ffffff")))

func _make_label(pos: Vector2, size: Vector2, font_size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	UiTheme.apply(l)
	add_child(l)
	return l

func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	if not done and t >= AUTO:
		_finish()

func _unhandled_input(event: InputEvent) -> void:
	if done:
		return
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE):
		_finish()

func _finish() -> void:
	if done:
		return
	done = true
	finished.emit()
	queue_free()

func _draw() -> void:
	draw_rect(Rect2(70, 50, 820, 440), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(70, 50, 820, 440), Color("8888cc"), false, 2.0)
