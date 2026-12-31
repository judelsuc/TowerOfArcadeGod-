extends Node2D

@onready var title_label: Label = $TitleLabel
@onready var lang_label: Label = $LangLabel
@onready var music_label: Label = $MusicLabel
@onready var sound_label: Label = $SoundLabel
@onready var vibrate_label: Label = $VibrateLabel
@onready var back_label: Label = $BackLabel

func _ready() -> void:
	for l in [title_label, lang_label, music_label, sound_label, vibrate_label, back_label]:
		UiTheme.apply(l)
	title_label.text = I18n.t("options_title")
	back_label.text = "" if TouchControls.active else I18n.t("back")
	_refresh(false)

func _draw() -> void:
	Art.gradient(self, Rect2(0, 0, 960, 580), Color("231a4d"), Color("0c0a20"))
	Art.panel(self, Rect2(230, 90, 500, 390), Color(0.05, 0.04, 0.16, 0.9), Color("8f98ff"), 14, 3, 16)

func _refresh(click := true) -> void:
	lang_label.text = "%s :  < %s >" % [I18n.t("language"), SaveSystem.lang.to_upper()]
	music_label.text = "%s :  < %s >" % [I18n.t("music"), I18n.t("on") if SaveSystem.music_on else I18n.t("off")]
	if click:
		Sfx.play("switch")
	sound_label.text = "%s :  < %s >" % [I18n.t("sounds"), I18n.t("on") if SaveSystem.sound_on else I18n.t("off")]
	vibrate_label.text = "%s :  < %s >" % [I18n.t("vibrate"), I18n.t("on") if SaveSystem.vibrate_on else I18n.t("off")]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_LEFT or event.keycode == KEY_RIGHT:
			SaveSystem.set_lang("en" if SaveSystem.lang == "fr" else "fr")
			_refresh()
		elif event.keycode == KEY_M:
			SaveSystem.set_music_on(not SaveSystem.music_on)
			MusicManager.player.volume_db = -14.0 if SaveSystem.music_on else -80.0
			_refresh()
		elif event.keycode == KEY_S:
			SaveSystem.set_sound_on(not SaveSystem.sound_on)
			_refresh()
		elif event.keycode == KEY_V:
			SaveSystem.set_vibrate_on(not SaveSystem.vibrate_on)
			TouchControls.vibrate(60)
			_refresh()
		elif event.keycode == KEY_ESCAPE or event.keycode == KEY_O:
			LevelLoader.show_menu()
