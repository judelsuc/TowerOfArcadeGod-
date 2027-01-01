extends Node2D

var t := 0.0
var hero := StickMan.new()
var story: Label

func _ready() -> void:
	hero.pos = Vector2(480, 366)
	hero.play("win")
	story = Story.label(self, Rect2(110, 92, 740, 130), 16, Color.WHITE, Story.ending())
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _process(delta: float) -> void:
	t += delta
	hero.update(delta)
	story.visible_characters = int((t - 1.0) * 40.0)
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if t < 1.0:
		return
	var typed := 1.0 + story.text.length() / 40.0
	if Story.is_next(event) and t < typed:
		t = typed
	elif Story.is_next(event) or event.is_action_pressed("pause"):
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
	Art.panel(self, Rect2(90, 84, 780, 146), Color(0.08, 0.05, 0.22, 0.85), Color("ffe14a"))
	hero.draw_on(self, Color("ffee00"), 5.0)
	for i in 2:
		var o := Vector2(3, 3) * (1 - i)
		draw_string(UiTheme.font(), Vector2(0, 62) + o, I18n.t("ending"), HORIZONTAL_ALIGNMENT_CENTER, 960, 28, Color("ffe14a") if i else Color("5a1f5c"))
		draw_string(UiTheme.font(), Vector2(0, 258) + o, "Score : %d" % GameManager.score, HORIZONTAL_ALIGNMENT_CENTER, 960, 18, Color.WHITE if i else Color("5a1f5c"))
