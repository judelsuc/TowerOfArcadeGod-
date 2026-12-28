class_name UiTheme
extends RefCounted

const FONT_PATH := "res://assets/fonts/PressStart2P-Regular.ttf"

static var _font: Font

static func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH)
	return _font

static func apply(node: Control) -> void:
	node.add_theme_font_override("font", font())
