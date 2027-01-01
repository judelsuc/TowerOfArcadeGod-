extends Node2D
## Coquille commune : le jeu occupe 960x540, la barre du bas affiche étage, score, vies et touches.

enum State { READY, PLAY, RESULT, OVER }

const READY_TIME := 1.0
const RESULT_TIME := 1.4
const OVER_TIME := 8.0
const BAR_Y := 540.0

@onready var hud_label: Label = $HUD/HUDLabel
@onready var help_label: Label = $HUD/HelpLabel
@onready var center: ColorRect = $HUD/Center
@onready var center_label: Label = $HUD/Center/Label
@onready var life_label: Label = $HUD/LifeLabel

var engine: StyleBase
var data: LevelData
var state := State.READY
var won := false
var t := 0.0
var life_t := 0.0

func start(level_data: LevelData) -> void:
	data = level_data
	for l: Label in [hud_label, help_label, center_label, life_label]:
		UiTheme.apply(l)
	help_label.text = GameInfo.controls(data.style_id)
	_fit_help()
	_refresh_hud()
	GameManager.stats_changed.connect(_refresh_hud)
	GameManager.life_gained.connect(_on_life_gained)
	engine = StyleRegistry.get_scene(data.style_id).instantiate()
	add_child(engine)
	move_child(engine, 0)
	engine.setup(data)
	engine.level_won.connect(_on_won)
	engine.level_lost.connect(_on_lost)
	engine.process_mode = Node.PROCESS_MODE_DISABLED
	_show_center(I18n.t("ready"))

## Le résultat s'affiche en haut, en bandeau fin, pour laisser voir la fin du jeu.
func _show_center(text: String, thin := false) -> void:
	center.position.y = 60.0 if thin else 215.0
	center.size.y = 56.0 if thin else 110.0
	center_label.size.y = center.size.y
	center_label.text = text
	center.visible = true

func _process(delta: float) -> void:
	t += delta
	if life_t > 0.0:
		life_t -= delta
		life_label.visible = life_t > 0.0
	match state:
		State.READY:
			if t >= READY_TIME:
				state = State.PLAY
				center.visible = false
				engine.process_mode = Node.PROCESS_MODE_INHERIT
		State.RESULT:
			if t >= RESULT_TIME:
				_leave()
		State.OVER:
			if t >= OVER_TIME:
				LevelLoader.show_credits()

func _leave() -> void:
	if won:
		LevelLoader.next_level()
	elif GameManager.lives > 0:
		LevelLoader.load_current_level()
	else:
		state = State.OVER
		t = 0.0
		GameManager.end_run()
		_show_center("%s\n\n%s" % [I18n.t("gameover") % GameManager.score, I18n.t("new_run")])
		if LevelLoader.practice < 0:
			center.size.y = 180.0
			var l := Story.label(center, Rect2(100, 108, 760, 60), 14, Color("ffe14a"), Story.failure())
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _on_won() -> void:
	if state != State.PLAY:
		return
	won = true
	_result("won")
	GameManager.add_score(100)

func _on_lost() -> void:
	if state != State.PLAY:
		return
	won = false
	_result("lost")
	GameManager.lose_life()

func _result(key: String) -> void:
	state = State.RESULT
	t = 0.0
	_show_center(I18n.t(key), true)
	Sfx.play("win" if won else "lose")

func _on_life_gained() -> void:
	life_t = 1.5
	life_label.visible = true
	Sfx.play("life")

func _refresh_hud() -> void:
	hud_label.text = "%s | %s" % [I18n.t("floor") % [data.floor, TowerManager.RUN_LENGTH], I18n.t("hud") % [GameManager.score, GameManager.lives, SaveSystem.best_score]]

func _unhandled_input(event: InputEvent) -> void:
	if state == State.OVER:
		if t > 0.5 and event.is_action_pressed("ui_accept"):
			LevelLoader.replay()
		elif event.is_action_pressed("pause"):
			LevelLoader.show_menu()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		LevelLoader.show_pause()
		get_viewport().set_input_as_handled()

## Aide du bas : sur téléphone les boutons portent déjà leur nom, on coupe leur description si ça dépasse.
func _fit_help() -> void:
	var font := help_label.get_theme_font("font")
	var width := func(size: int) -> float: return font.get_string_size(help_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if TouchControls.active and width.call(10) > 940.0:
		help_label.text = RegEx.create_from_string("(\\[[^\\]]+\\])[^\\[]*").sub(help_label.text, "$1  ", true)
	var size := 10
	while size > 7 and width.call(size) > 940.0:
		size -= 1
	help_label.add_theme_font_size_override("font_size", size)
