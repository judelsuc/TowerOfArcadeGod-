extends Node2D

@onready var intro_label: Label = $IntroLabel
@onready var god_label: Label = $GodLabel
@onready var challenge_label: Label = $ChallengeLabel
@onready var anecdote_label: Label = $AnecdoteLabel
@onready var hud_label: Label = $HUDLabel
@onready var end_label: Label = $EndLabel
@onready var life_label: Label = $LifeLabel

var engine: StyleBase
var over: bool = false

func start(data: LevelData) -> void:
	UiTheme.apply(intro_label)
	UiTheme.apply(god_label)
	UiTheme.apply(challenge_label)
	UiTheme.apply(anecdote_label)
	UiTheme.apply(hud_label)
	UiTheme.apply(end_label)
	UiTheme.apply(life_label)
	over = false
	end_label.visible = false
	life_label.visible = false
	var palette: Dictionary = data.params.get("palette", {})
	intro_label.text = I18n.t("floor") % [data.floor, TowerManager.RUN_LENGTH]
	god_label.text = "⚡ %s" % data.god_name
	challenge_label.text = data.challenge
	anecdote_label.text = data.anecdote
	intro_label.add_theme_color_override("font_color", Color(palette.get("pellet", "ffffff")))
	god_label.add_theme_color_override("font_color", Color(palette.get("player", "ffee00")))
	challenge_label.add_theme_color_override("font_color", Color(palette.get("wall", "00ffff")))
	anecdote_label.add_theme_color_override("font_color", Color(palette.get("pellet", "ffffff")))
	var ghosts_arr: Array = palette.get("ghosts", [])
	hud_label.add_theme_color_override("font_color", Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color.GREEN)
	intro_label.visible = true
	god_label.visible = true
	challenge_label.visible = true
	anecdote_label.visible = true
	_refresh_hud()
	GameManager.stats_changed.connect(_refresh_hud)
	GameManager.life_gained.connect(_on_life_gained)
	var engine_scene := StyleRegistry.get_scene(data.style_id)
	engine = engine_scene.instantiate()
	add_child(engine)
	engine.setup(data)
	engine.level_won.connect(_on_won)
	engine.level_lost.connect(_on_lost)
	var t := get_tree().create_timer(3.0)
	t.timeout.connect(func() -> void:
		intro_label.visible = false
		god_label.visible = false
		challenge_label.visible = false
		anecdote_label.visible = false)

func _exit_tree() -> void:
	if GameManager.stats_changed.is_connected(_refresh_hud):
		GameManager.stats_changed.disconnect(_refresh_hud)
	if GameManager.life_gained.is_connected(_on_life_gained):
		GameManager.life_gained.disconnect(_on_life_gained)

func _on_life_gained() -> void:
	life_label.text = "1UP!"
	life_label.visible = true
	var t := get_tree().create_timer(1.5)
	t.timeout.connect(func() -> void: life_label.visible = false)

func _refresh_hud() -> void:
	hud_label.text = "%s | %s" % [I18n.t("floor") % [TowerManager.current_pick().floor, TowerManager.RUN_LENGTH], I18n.t("hud") % [GameManager.score, GameManager.lives, SaveSystem.best_score]]

func _on_won() -> void:
	GameManager.add_score(100)
	LevelLoader.next_level()

func _on_lost() -> void:
	if GameManager.lose_life():
		LevelLoader.load_current_level()
	else:
		over = true
		GameManager.end_run()
		end_label.text = "%s\n%s" % [I18n.t("gameover") % GameManager.score, I18n.t("new_run")]
		end_label.visible = true
		var t := get_tree().create_timer(4.0)
		t.timeout.connect(func() -> void:
			if over and end_label.visible:
				LevelLoader.show_credits())

func _unhandled_input(event: InputEvent) -> void:
	if over and event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		LevelLoader.start_run(randi())
