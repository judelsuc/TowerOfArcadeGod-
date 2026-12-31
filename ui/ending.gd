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
	Art.gradient(self, Rect2(0, 0, 960, 580), Color("2a1f6b"), Color("ff8a5c"))
	Art.glow(self, Vector2(480, 330), 330, Color(1.0, 0.9, 0.5, 0.5))
	for i in 60:
		draw_circle(Vector2(fposmod(i * i * 37.7 + sin(t * 2.0 + i) * 14.0, 960), fposmod(i * 89.3 + t * (40.0 + i % 7 * 9.0), 580)), 3.0 + i % 3, Color.from_hsv(fposmod(i * 0.13, 1.0), 0.8, 1.0))
	draw_rect(Rect2(372, 410, 216, 16), Color("a598ec"))
	draw_rect(Rect2(390, 426, 180, 160), Color("554a94"))
	for i in 8:
		draw_rect(Rect2(408 + (i % 4) * 38, 444 + (i / 4) * 56, 26, 34), Color("ffd75e"))
	hero.draw_on(self, Color("ffee00"), 5.0)
	for i in 2:
		var o := Vector2(3, 3) * (1 - i)
		draw_string(UiTheme.font(), Vector2(0, 140) + o, I18n.t("ending"), HORIZONTAL_ALIGNMENT_CENTER, 960, 28, Color("ffe14a") if i else Color("5a1f5c"))
		draw_string(UiTheme.font(), Vector2(0, 200) + o, "Score : %d" % GameManager.score, HORIZONTAL_ALIGNMENT_CENTER, 960, 18, Color.WHITE if i else Color("5a1f5c"))
