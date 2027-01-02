extends Node2D

signal finished

const AUTO := 20.0

var data: LevelData = null
var done := false
var t := 0.0
var picture: Texture2D

func setup(level_data: LevelData) -> void:
	data = level_data
	var palette: Dictionary = data.params.get("palette", {})
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture = GameInfo.picture(data.style_id)
	var floor_label := _make_label(Vector2(0, 62), Vector2(960, 40), 16)
	floor_label.text = I18n.t("floor") % [data.floor, TowerManager.RUN_LENGTH]
	floor_label.add_theme_color_override("font_color", Color(palette.get("wall", "00ffff")).lightened(0.4))
	var title_label := _make_label(Vector2(0, 88), Vector2(960, 40), 26)
	title_label.text = GameInfo.title(data.style_id)
	var god_label := _make_label(Vector2(80, 140), Vector2(800, 50), 16)
	god_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	god_label.text = "⚡ %s" % data.god_name
	god_label.add_theme_color_override("font_color", Color(palette.get("player", "ffee00")))
	var challenge_label := _make_label(Vector2(100, 195), Vector2(760, 50), 13)
	var rules := Variants.text(data.style_id, data.seed)
	challenge_label.text = data.challenge if rules == "" else "%s %d : %s" % ["Variation", data.seed + 1, rules]
	challenge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	challenge_label.add_theme_color_override("font_color", Color(palette.get("wall", "00ffff")).lightened(0.4) if rules == "" else Color("7dffb0"))
	var anecdote_label := _make_label(Vector2(90, 245), Vector2(780, 112), 14)
	anecdote_label.text = data.anecdote
	anecdote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	anecdote_label.add_theme_color_override("font_color", Color(palette.get("pellet", "ffffff")))
	var goal_label := _make_label(Vector2(90, 372), Vector2(780, 45), 14)
	goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_label.text = GameInfo.goal(data.style_id)
	goal_label.add_theme_color_override("font_color", Color("ffee66"))
	var keys_label := _make_label(Vector2(90, 425), Vector2(780, 45), 12)
	keys_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys_label.text = GameInfo.controls(data.style_id)
	keys_label.add_theme_color_override("font_color", Color("99d9ff"))
	var hint_label := _make_label(Vector2(0, 492), Vector2(960, 40), 14)
	hint_label.text = "" if TouchControls.active else I18n.t("begin")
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
	if t > 0.3 and event.is_action_pressed("ui_accept") and not event.is_echo():
		_finish()
	elif event.is_action_pressed("pause"):
		done = true
		LevelLoader.show_menu()

func _finish() -> void:
	if done:
		return
	done = true
	finished.emit()

## Le jeu à venir, en fond : l'image agrandie est floue, elle suggère sans gêner la lecture.
func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 580), Color("0a0a20"))
	if picture:
		var k := 1.06 + 0.04 * sin(t * 0.4)
		var size := Vector2(1031, 580) * k
		draw_texture_rect(picture, Rect2(Vector2(480, 290) - size / 2.0, size), false, Color(0.75, 0.75, 0.85))
	Art.panel(self, Rect2(70, 44, 820, 476), Color(0.03, 0.03, 0.12, 0.8), Color("8f98ff"), 14, 3, 16)
	Art.panel(self, Rect2(90, 362, 780, 112), Color(0.1, 0.09, 0.28, 0.85), Color(1, 1, 1, 0.12), 10, 1, 0)
