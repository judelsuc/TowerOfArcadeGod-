class_name Story
extends RefCounted
## Le récit d'une partie : une quête tirée au sort (intro, rappels, défaite, fin) et un épilogue par jeu vaincu.
## Textes dans lore/story.json, au format « français / English ».

const PATH := "res://lore/story.json"
## Étages atteints où l'escalier rappelle la quête.
const STEPS := [10, 30, 60]

static var _data: Dictionary = {}
static var quest: Dictionary = {}

static func _load() -> void:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))

static func quests() -> Array:
	_load()
	return _data.quests

## Toutes les quêtes passent, d'une partie à l'autre, avant qu'une seule ne revienne.
static func new_quest() -> void:
	var left := quests().filter(func(q: Dictionary) -> bool: return not q.id in SaveSystem.quests_seen)
	if left.is_empty():
		var last: String = SaveSystem.quests_seen.back()
		SaveSystem.quests_seen.clear()
		left = quests().filter(func(q: Dictionary) -> bool: return q.id != last)
	quest = left.pick_random()
	SaveSystem.add_quest(quest.id)

static func _t(text: String) -> String:
	var s := LoreDB._pick(text)
	var m := RegEx.create_from_string("\\{(\\d+)\\}").search(s)
	return s.replace(m.get_string(), GameInfo.title(int(m.get_string(1)))) if m else s

static func sky() -> String:
	return quest.get("sky", "night")

static func intro() -> Array:
	return quest.get("intro", []).map(_t)

## Rappel de la quête en arrivant à cet étage, ou "".
static func reminder(floor: int) -> String:
	var i := STEPS.find(floor)
	return _t(quest.steps[i]) if i >= 0 and not quest.is_empty() else ""

static func failure() -> String:
	return _t(quest.fail) if not quest.is_empty() else ""

static func ending() -> String:
	return _t(quest.end) if not quest.is_empty() else ""

## Ce que le héros laisse derrière lui. Certains jeux comptent plus que d'autres pour sa quête.
static func epilogue(style_id: int) -> String:
	_load()
	var key := str(style_id % StyleRegistry.FAMILIES.size())
	return _t(quest.get("special", {}).get(key, _data.epilogues[key]))

## Texte qui s'écrit peu à peu, sans que les lignes bougent.
static func label(parent: Node, rect: Rect2, size: int, color: Color, text := "") -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.1, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_constant_override("line_spacing", 6)
	UiTheme.apply(l)
	parent.add_child(l)
	return l

static func reading_time(text: String) -> float:
	return 1.6 + text.length() * 0.055

## Entrée, espace ou un doigt n'importe où.
static func is_next(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	return event.is_action_pressed("ui_accept") and not event.is_echo()
