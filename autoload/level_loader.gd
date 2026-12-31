extends Node
## Un seul écran à la fois : _switch() libère toujours le précédent.

const LEVEL := "res://core/level.tscn"
const MAIN := "res://ui/main.tscn"
const CREDITS := "res://ui/credits.tscn"
const OPTIONS := "res://ui/options.tscn"
const STAIRS := "res://ui/stairs.tscn"
const INTERLUDE := "res://ui/interlude.tscn"
const ENDING := "res://ui/ending.tscn"
const SELECT := "res://ui/select.tscn"
const PAUSE := "res://ui/pause.tscn"

var screen: Node = null
var current_level: Node = null
var pending_data: LevelData = null
## Style joué en entraînement, -1 pendant une vraie partie.
var practice := -1

func _switch(path: String) -> Node:
	get_tree().paused = false
	if is_instance_valid(screen):
		screen.queue_free()
	elif get_tree().current_scene and get_tree().current_scene.scene_file_path == MAIN:
		get_tree().current_scene.queue_free()
	current_level = null
	screen = (load(path) as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(screen)
	return screen

func start_run(seed_value: int) -> void:
	practice = -1
	TowerManager.new_run(seed_value)
	GameManager.reset()
	show_interlude()

func start_practice(style_id: int) -> void:
	practice = style_id
	TowerManager.new_practice(style_id)
	GameManager.reset()
	show_interlude()

func replay() -> void:
	if practice >= 0:
		start_practice(practice)
	else:
		start_run(randi())

func show_menu() -> void:
	_switch(MAIN)

func show_credits() -> void:
	_switch(CREDITS)

func show_options() -> void:
	_switch(OPTIONS)

func show_select() -> void:
	_switch(SELECT)

func show_pause() -> void:
	get_tree().paused = true
	get_tree().root.add_child.call_deferred((load(PAUSE) as PackedScene).instantiate())

func _generate() -> LevelData:
	var pick: Dictionary = TowerManager.current_pick()
	var data := LevelGenerator.generate(pick.style_id, pick.seed, pick.floor)
	MusicManager.play_theme(data.params.get("theme", "space"))
	return data

func show_interlude() -> void:
	pending_data = _generate()
	var inter := _switch(INTERLUDE)
	inter.setup(pending_data)
	inter.finished.connect(start_pending_level)

func start_pending_level() -> void:
	var data := pending_data
	pending_data = null
	_start_level(data)

func load_current_level() -> void:
	_start_level(_generate())

func _start_level(data: LevelData) -> void:
	current_level = _switch(LEVEL)
	current_level.ready.connect(current_level.start.bind(data), CONNECT_ONE_SHOT)

func next_level() -> void:
	if practice >= 0:
		TowerManager.next_practice()
		show_interlude()
		return
	GameManager.on_floor_cleared()
	if TowerManager.advance():
		_switch(STAIRS)
	else:
		GameManager.end_run()
		_switch(ENDING)
