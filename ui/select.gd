extends Node2D
## Choix d'un jeu en entraînement : pages de 20 vignettes. Un contact choisit, un second lance.

const COLS := 5
const PAGE := 20
static var sel := 0
var shown := -1

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	MusicManager.play_theme("day")
	shown = sel

static func tile(i: int) -> Rect2:
	var k := i % PAGE
	@warning_ignore("integer_division")
	return Rect2(48 + (k % COLS) * 175, 46 + (k / COLS) * 119, 164, 112)

func _turn(dir: int) -> void:
	var pages := ceili(StyleRegistry.FAMILIES.size() / float(PAGE))
	@warning_ignore("integer_division")
	sel = posmod(sel / PAGE + dir, pages) * PAGE

func _unhandled_input(event: InputEvent) -> void:
	var n := StyleRegistry.FAMILIES.size()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.x < 44:
			_turn(-1)
		elif event.position.x > 916:
			_turn(1)
		else:
			@warning_ignore("integer_division")
			var first: int = sel / PAGE * PAGE
			for i in range(first, mini(first + PAGE, n)):
				if tile(i).has_point(event.position):
					if sel == i:
						LevelLoader.start_practice(sel)
						return
					sel = i
	if event.is_action_pressed("ui_down", true):
		sel = posmod(sel + COLS, n)
	elif event.is_action_pressed("ui_up", true):
		sel = posmod(sel - COLS, n)
	elif event.is_action_pressed("ui_right", true):
		sel = posmod(sel + 1, n)
	elif event.is_action_pressed("ui_left", true):
		sel = posmod(sel - 1, n)
	elif event.is_action_pressed("ui_accept"):
		LevelLoader.start_practice(sel)
	elif event.is_action_pressed("pause"):
		LevelLoader.show_menu()
	if sel != shown:
		if shown >= 0:
			Sfx.play("tap")
		shown = sel
	queue_redraw()

func _draw() -> void:
	Art.gradient(self, Rect2(0, 0, 960, 580), Color("231a4d"), Color("0c0a20"))
	var n := StyleRegistry.FAMILIES.size()
	@warning_ignore("integer_division")
	var page: int = sel / PAGE
	UiTheme.text(self, Vector2(48, 32), I18n.t("select_title"), 18, Color("ffe14a"))
	UiTheme.text(self, Vector2(760, 32), "%d/%d" % [page + 1, ceili(n / float(PAGE))], 14, Color("cfd8ff"))
	for i in range(page * PAGE, mini((page + 1) * PAGE, n)):
		if i != sel:
			_tile(i)
	_tile(sel)
	for side in [-1.0, 1.0]:
		var c := Vector2(480 + side * 457, 282)
		draw_circle(c, 19, Color("3d3787"))
		draw_colored_polygon([c + Vector2(side * 9, 0), c + Vector2(-side * 6, -10), c + Vector2(-side * 6, 10)], Color("ffe14a"))
	if not TouchControls.active:
		UiTheme.text(self, Vector2(48, 548), I18n.t("select_help"), 10, Color("99d9ff"))

func _tile(i: int) -> void:
	var r := tile(i)
	var on := i == sel
	if on:
		r = r.grow(5)
	Art.panel(self, r, Color("4a42a8") if on else Color("1d1942"), Color("ffe14a") if on else Color("4c469a"), 8, 3 if on else 1, 8 if on else 3)
	var pic := GameInfo.picture(i)
	var view := Rect2(r.position + Vector2(6, 6), Vector2(r.size.x - 12, r.size.y - 27))
	if pic:
		var h := pic.get_width() * view.size.y / view.size.x
		draw_texture_rect_region(pic, view, Rect2(0, (pic.get_height() - h) / 2.0, pic.get_width(), h))
	var title := GameInfo.title(i)
	var px := clampi(int((r.size.x - 12) / maxi(1, title.length())), 6, 10)
	UiTheme.text(self, Vector2(r.position.x + 8, r.end.y - 7), title, px, Color.WHITE if on else Color("cfd8ff"))
