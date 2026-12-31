extends Node2D

@onready var label: Label = $Label
@onready var ladder_label: Label = $LadderLabel

const TOWER_W := 180.0
const TOWER_X := 390.0
const FLOOR_H := 60.0
const PERIOD := 600.0
var scroll := 0.0
var hero := StickMan.new()

func _hash(n: float) -> float:
	return fposmod(sin(n * 12.9898) * 43758.5453, 1.0)

func _process(delta: float) -> void:
	scroll += delta * 55.0
	hero.pos = Vector2(480, 456)
	hero.update(delta)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 380, 960, 200), Color(0.11, 0.16, 0.33, 0.55))
	for i in 50:
		var sx := _hash(i + 1.0) * 960.0
		var sy := _hash(i + 77.0) * 300.0
		draw_circle(Vector2(sx, sy), 1.5, Color("aaccff") if _hash(i + 33.0) > 0.3 else Color("556688"))
	var cam := fposmod(scroll, PERIOD)
	var wy_ground := cam + 560.0
	var gy := 540.0 + cam - wy_ground + 540.0 - 540.0
	var hill_y := 540.0 - fposmod(scroll * 0.25, PERIOD) * 0.0
	draw_rect(Rect2(0, 500, 960, 80), Color("14301c"))
	for i in 24:
		var hx := i * 44.0
		var hh := 26.0 + 20.0 * sin(i * 1.7)
		draw_colored_polygon([Vector2(hx, 540), Vector2(hx + 22, 540 - hh), Vector2(hx + 44, 540)], Color("1d4526"))
	var tower_top_world := cam + 540.0
	var tower_bot_world := cam - 40.0
	draw_rect(Rect2(TOWER_X, 0, TOWER_W, 580), Color("232338"))
	draw_line(Vector2(TOWER_X, 0), Vector2(TOWER_X, 580), Color("4a4a70"), 2.0)
	draw_line(Vector2(TOWER_X + TOWER_W, 0), Vector2(TOWER_X + TOWER_W, 580), Color("4a4a70"), 2.0)
	var f0 := int(floor(tower_bot_world / FLOOR_H)) - 1
	var f1 := int(ceil(tower_top_world / FLOOR_H)) + 1
	for f in range(f0, f1 + 1):
		var wy := f * FLOOR_H
		var sy := 540.0 + cam - wy - FLOOR_H
		var fy := fposmod(f + 1000.0, 10.0)
		draw_rect(Rect2(TOWER_X + 6, sy + 8, TOWER_W - 12, FLOOR_H - 10), Color("2c2c48") if fy < 5.0 else Color("3a2c48"))
		for w in 4:
			var lit := _hash(fy * 91.7 + w * 17.3) > 0.45
			var wx := TOWER_X + 18 + w * 40.0
			draw_rect(Rect2(wx, sy + 16, 22, 26), Color("ffd75e") if lit else Color("101024"))
	for g in range(-1, 5):
		var wy := g * 200.0
		var sy := 540.0 + cam - wy
		if sy < -30 or sy > 570:
			continue
		for x in range(0, 961, 48):
			var sag := 16.0 * sin(PI * (x % 240) / 240.0)
			draw_circle(Vector2(x, sy + sag), 5.0, Color("dfe9ff"))
			draw_circle(Vector2(x, sy + sag), 5.0, Color("ffffff"), false, 1.0)
	draw_rect(Rect2(150, 40, 660, 330), Color(0.02, 0.02, 0.1, 0.8))
	hero.draw_on(self, Color("ffee00"), 3.0)

func _ready() -> void:
	UiTheme.apply(label)
	UiTheme.apply(ladder_label)
	label.text = "THE TEMPLE OF ARCADE GODS\n\n%s\n%s\n%s\n%s\n\n%s" % [I18n.t("play"), I18n.t("practice"), I18n.t("options"), I18n.t("quit"), I18n.t("record") % SaveSystem.best_score]
	label.add_theme_color_override("font_color", Color("ffee00"))
	ladder_label.add_theme_color_override("font_color", Color("00ffff"))
	MusicManager.play_theme("day")
	_refresh_ladder()
	var bg := ParallaxBG.new()
	bg.z_index = -100
	add_child(bg)
	bg.setup_bg(7, {}, "title")
	hero.play("walk")

func _refresh_ladder() -> void:
	var lines := [I18n.t("ladder_title")]
	if SaveSystem.ladder.is_empty():
		lines.append(I18n.t("ladder_empty"))
	else:
		for i in mini(5, SaveSystem.ladder.size()):
			var e: Dictionary = SaveSystem.ladder[i]
			lines.append("%d. %d pts — %d étages — seed %d" % [i + 1, e.score, e.floors, e.seed])
	ladder_label.text = "\n".join(lines)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.is_action_pressed("ui_accept"):
			LevelLoader.start_run(randi())
		elif event.keycode == KEY_E:
			LevelLoader.show_select()
		elif event.keycode == KEY_O:
			LevelLoader.show_options()
		elif event.keycode == KEY_ESCAPE:
			get_tree().quit()
