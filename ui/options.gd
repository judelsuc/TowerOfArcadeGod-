extends Node2D

@onready var title_label: Label = $TitleLabel
@onready var lang_label: Label = $LangLabel
@onready var music_label: Label = $MusicLabel
@onready var back_label: Label = $BackLabel

func _ready() -> void:
	for l in [title_label, lang_label, music_label, back_label]:
		UiTheme.apply(l)
	title_label.text = I18n.t("options_title")
	back_label.text = I18n.t("back")
	_refresh()

func _refresh() -> void:
	lang_label.text = "%s :  < %s >" % [I18n.t("language"), SaveSystem.lang.to_upper()]
	music_label.text = "%s :  < %s >" % [I18n.t("music"), I18n.t("on") if SaveSystem.music_on else I18n.t("off")]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_LEFT or event.keycode == KEY_RIGHT:
			SaveSystem.set_lang("en" if SaveSystem.lang == "fr" else "fr")
			_refresh()
		elif event.keycode == KEY_M:
			SaveSystem.set_music_on(not SaveSystem.music_on)
			MusicManager.player.volume_db = -14.0 if SaveSystem.music_on else -80.0
			_refresh()
		elif event.keycode == KEY_ESCAPE or event.keycode == KEY_O:
			LevelLoader.show_menu()
