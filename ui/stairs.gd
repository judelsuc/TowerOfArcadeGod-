extends Node2D

var t := 0.0
var stick := StickMan.new()
var floor := 1
var done := false

const DUR := 2.6
const STEPS := 9

func _ready() -> void:
	floor = TowerManager.current_pick().floor
	stick.pos = Vector2(120, 500)

func _process(delta: float) -> void:
	t += delta
	var k := clampf(t / DUR, 0.0, 1.0)
	var f := k * STEPS
	var i := int(f)
	var frac := f - i
	var x := 120.0 + i * 80.0 + frac * 80.0
	var y := 500.0 - i * 44.0 - frac * 44.0
	stick.pos = Vector2(x, y)
	stick.set_pose(StickMan.WALK_A if int(t * 6.0) % 2 == 0 else StickMan.WALK_B)
	stick.update(delta)
	if not done and t >= DUR:
		done = true
		queue_free()
		LevelLoader.load_current_level()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("0a0a20"))
	for i in STEPS + 1:
		var x := 120.0 + i * 80.0
		var y := 500.0 - i * 44.0
		draw_rect(Rect2(x, y, 80, 540 - y), Color("2a2a4a"))
		draw_line(Vector2(x, y), Vector2(x + 80, y), Color("8888cc"), 3.0)
	for i in 30:
		draw_circle(Vector2(fposmod(i * 137.0, 960), fposmod(i * 89.0, 200) + 20), 1.5, Color("445588"))
	stick.draw_on(self, Color("ffee00"), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(330, 60), I18n.t("floor") % [floor, TowerManager.RUN_LENGTH], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("00ffff"))
