extends Node2D
## Choix d'un jeu en entraînement.

const COLS := 4
const ROWS := 25
static var sel := 0

func _ready() -> void:
	MusicManager.play_theme("day")

func _unhandled_input(event: InputEvent) -> void:
	var n := StyleRegistry.FAMILIES.size()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var col := int((event.position.x - 10) / 237)
		var row := int((event.position.y - 52) / 18.4)
		if col >= 0 and col < COLS and row >= 0 and row < ROWS and event.position.y >= 52:
			if sel == col * ROWS + row:
				LevelLoader.start_practice(sel)
				return
			sel = col * ROWS + row
	if event.is_action_pressed("ui_down", true):
		sel = posmod(sel + 1, n)
	elif event.is_action_pressed("ui_up", true):
		sel = posmod(sel - 1, n)
	elif event.is_action_pressed("ui_right", true):
		sel = posmod(sel + ROWS, n)
	elif event.is_action_pressed("ui_left", true):
		sel = posmod(sel - ROWS, n)
	elif event.is_action_pressed("ui_accept"):
		LevelLoader.start_practice(sel)
	elif event.is_action_pressed("pause"):
		LevelLoader.show_menu()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 580), Color("0a0a20"))
	var font := UiTheme.font()
	draw_string(font, Vector2(0, 34), I18n.t("select_title"), HORIZONTAL_ALIGNMENT_CENTER, 960, 18, Color("ffee00"))
	for i in StyleRegistry.FAMILIES.size():
		var p := Vector2(14 + (i / ROWS) * 237, 66 + (i % ROWS) * 18.4)
		if i == sel:
			draw_rect(Rect2(p + Vector2(-4, -14), Vector2(232, 18)), Color("4040a0"))
		draw_string(font, p, "%02d %s" % [i, GameInfo.title(i)], HORIZONTAL_ALIGNMENT_LEFT, 226, 9, (Color.WHITE if i == sel else Color("99e0aa")) if GameInfo.repaired(i) else Color("5a5a70"))
	if GameInfo.repaired_ids().size() < StyleRegistry.FAMILIES.size():
		draw_string(font, Vector2(0, 50), I18n.t("select_wip"), HORIZONTAL_ALIGNMENT_CENTER, 960, 9, Color("8888a0"))
	draw_string(font, Vector2(0, 568), I18n.t("select_help"), HORIZONTAL_ALIGNMENT_CENTER, 960, 10, Color("99d9ff"))
