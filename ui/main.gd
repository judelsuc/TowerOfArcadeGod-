extends Node2D
## Menu : la tour défile, chaque étage montre un des jeux.

const TOWER := Rect2(590, 0, 290, 580)
const FLOOR_H := 176.0

var t := 0.0
var hero := StickMan.new()
var order: Array = []
var items: Array = []   # [texte, action]

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	order = GameInfo.repaired_ids()
	order.shuffle()
	items = [
		[I18n.t("play"), func() -> void: LevelLoader.start_run(randi())],
		[I18n.t("random"), LevelLoader.start_random],
		[I18n.t("practice"), LevelLoader.show_select],
		[I18n.t("options"), LevelLoader.show_options],
	]
	if not OS.has_feature("web"):
		items.append([I18n.t("quit"), get_tree().quit])
	MusicManager.play_theme("day")
	var bg := ParallaxBG.new()
	bg.z_index = -100
	add_child(bg)
	bg.setup_bg(7, {}, "title")
	hero.play("walk")

func _process(delta: float) -> void:
	t += delta
	hero.pos = Vector2(TOWER.position.x - 34, 580 - 44 - 26)
	hero.update(delta)
	queue_redraw()

func _item_rect(i: int) -> Rect2:
	return Rect2(44, 196 + i * 48, 440, 38)

func _draw() -> void:
	Art.gradient(self, Rect2(0, 380, 960, 200), Color(0.05, 0.03, 0.15, 0.0), Color(0.05, 0.03, 0.15, 0.9))
	_tower()
	for y in [0.0, 1.0]:
		var col := Color("ff4fa0") if y == 0.0 else Color("ffe14a")
		UiTheme.text(self, Vector2(44 + 3 * (1 - y), 74 + 3 * (1 - y)), "THE TEMPLE OF", 22, col)
		UiTheme.text(self, Vector2(44 + 4 * (1 - y), 126 + 4 * (1 - y)), "ARCADE GODS", 38, col)
	for i in items.size():
		var r := _item_rect(i)
		Art.panel(self, r, Color("2b2f7a") if i == 0 else Color(0.07, 0.07, 0.2, 0.88), Color("ffe14a") if i == 0 else Color("6a74d8"), 9, 2, 5)
		UiTheme.text(self, r.position + Vector2(16, 25), _label(items[i][0]), 11, Color("fff3b0") if i == 0 else Color("cfd8ff"))
	_ladder()
	hero.draw_on(self, Color("ffee00"), 4.0)

## Au doigt, le nom de la touche n'a pas de sens.
func _label(s: String) -> String:
	if not TouchControls.active:
		return s
	var bare := s.get_slice(":", 1).strip_edges()
	return bare.left(1).to_upper() + bare.substr(1)

func _ladder() -> void:
	var top := _item_rect(items.size()).position.y + 10
	UiTheme.text(self, Vector2(48, top + 12), I18n.t("record") % SaveSystem.best_score, 11, Color("7fe8ff"))
	for i in mini(3, SaveSystem.ladder.size()):
		var e: Dictionary = SaveSystem.ladder[i]
		UiTheme.text(self, Vector2(48, top + 34 + i * 19), I18n.t("ladder_line") % [i + 1, e.score, e.floors], 9, Color("a9b4e8"))

func _tower() -> void:
	draw_rect(TOWER.grow_individual(18, 0, 18, 0), Color("15122e"))
	draw_rect(TOWER, Color("3a3463"))
	for x in [TOWER.position.x - 18, TOWER.end.x]:
		Art.gradient(self, Rect2(x, 0, 18, 580), Color("6d62b0"), Color("433b7c"))
	var shift := fposmod(t * 26.0, FLOOR_H)
	var base := int(t * 26.0 / FLOOR_H)
	for k in range(-1, 4):
		var y := k * FLOOR_H + shift
		var n: int = base - k + 1000 * order.size()
		var id: int = order[n % order.size()]
		var screen := Rect2(TOWER.position.x + 18, y + 14, 254, 143)
		draw_rect(Rect2(TOWER.position.x - 18, y - 10, TOWER.size.x + 36, 14), Color("8f83d6"))
		draw_rect(Rect2(TOWER.position.x - 18, y + 1, TOWER.size.x + 36, 3), Color("2a2450"))
		draw_rect(screen.grow(5), Color("0d0b20"))
		var pic := GameInfo.picture(id)
		if pic:
			draw_texture_rect(pic, screen, false)
		draw_rect(Rect2(screen.position + Vector2(0, 121), Vector2(254, 22)), Color(0, 0, 0, 0.6))
		UiTheme.text(self, screen.position + Vector2(8, 137), GameInfo.title(id).to_upper().left(24), 9, Color("ffe14a"))
		draw_rect(screen.grow(3), Color("ffe14a", 0.55), false, 2.0)
	Art.gradient(self, Rect2(0, 536, 960, 44), Color("2a6b4a"), Color("143726"))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in items.size():
			if _item_rect(i).has_point(event.position):
				items[i][1].call()
				return
	if event is InputEventKey and event.pressed:
		if event.is_action_pressed("ui_accept"):
			LevelLoader.start_run(randi())
		elif event.keycode == KEY_R:
			LevelLoader.start_random()
		elif event.keycode == KEY_E:
			LevelLoader.show_select()
		elif event.keycode == KEY_O:
			LevelLoader.show_options()
		elif event.keycode == KEY_ESCAPE and not OS.has_feature("web"):
			get_tree().quit()
