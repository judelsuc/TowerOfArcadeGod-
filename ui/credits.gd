extends Node2D

@onready var label: Label = $Label

const SCROLL_SPEED := 70.0

func _ready() -> void:
	UiTheme.apply(label)
	label.add_theme_color_override("font_color", Color("00ffff"))
	var f := FileAccess.open("res://assets/credits_%s.txt" % SaveSystem.lang, FileAccess.READ)
	label.text = f.get_as_text()
	f.close()
	label.position = Vector2(230, 580)

func _process(delta: float) -> void:
	label.position.y -= SCROLL_SPEED * delta
	if label.position.y < -label.size.y:
		label.position.y = 580.0

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_accept"):
		LevelLoader.show_menu()

func _draw() -> void:
	Art.gradient(self, Rect2(0, 0, 960, 580), Color("231a4d"), Color("0c0a20"))
