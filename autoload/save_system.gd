extends Node

const SAVE_PATH := "user://save.json"
const LADDER_SIZE := 10

var best_score: int = 0
var ladder: Array = []
var lang: String = "fr"
var music_on: bool = true
var sound_on: bool = true
var vibrate_on: bool = true
var quests_seen: Array = []

func _ready() -> void:
	load_save()

func set_lang(value: String) -> void:
	lang = value
	_write_save()

func set_music_on(value: bool) -> void:
	music_on = value
	_write_save()

func set_sound_on(value: bool) -> void:
	sound_on = value
	_write_save()

func set_vibrate_on(value: bool) -> void:
	vibrate_on = value
	_write_save()

func add_quest(id: String) -> void:
	quests_seen.append(id)
	_write_save()

func save_best(score: int) -> void:
	if score > best_score:
		best_score = score
		_write_save()

func add_ladder_entry(score: int, floors: int, seed_value: int) -> void:
	ladder.append({
		"score": score,
		"floors": floors,
		"seed": seed_value,
		"date": Time.get_datetime_string_from_system(false, true),
	})
	ladder.sort_custom(func(a, b) -> bool: return a.score > b.score)
	ladder = ladder.slice(0, LADDER_SIZE)
	_write_save()

func _write_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"best_score": best_score, "ladder": ladder, "lang": lang, "music_on": music_on, "sound_on": sound_on, "vibrate_on": vibrate_on, "quests_seen": quests_seen}, "  "))
	f.close()

func load_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text())
		f.close()
		if data:
			best_score = data.get("best_score", 0)
			ladder = data.get("ladder", [])
			lang = data.get("lang", "fr")
			music_on = data.get("music_on", true)
			sound_on = data.get("sound_on", true)
			vibrate_on = data.get("vibrate_on", true)
			quests_seen = data.get("quests_seen", [])
