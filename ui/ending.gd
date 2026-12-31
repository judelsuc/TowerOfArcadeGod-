extends Node2D

var t := 0.0
var hero := StickMan.new()

func _ready() -> void:
	hero.pos = Vector2(480, 366)
	hero.play("win")

func _process(delta: float) -> void:
	t += delta
	hero.update(delta)
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if t > 1.0 and (event.is_action_pressed("ui_accept") or event.is_action_pressed("pause")):
		LevelLoader.show_credits()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 580), Color("0a0a20"))
	for i in 60:
		draw_circle(Vector2(fposmod(i * 137.0, 960), fposmod(i * 89.0 + t * 40.0, 580)), 3.0, Color.from_hsv(fposmod(i * 0.13, 1.0), 0.8, 1.0))
	draw_rect(Rect2(390, 410, 180, 170), Color("232338"))
	hero.draw_on(self, Color("ffee00"), 5.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(0, 140), I18n.t("ending"), HORIZONTAL_ALIGNMENT_CENTER, 960, 24, Color("ffee00"))
	draw_string(font, Vector2(0, 200), "Score : %d" % GameManager.score, HORIZONTAL_ALIGNMENT_CENTER, 960, 18, Color.WHITE)
