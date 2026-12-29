extends Node

var level_scene := preload("res://core/level.tscn")
var main_scene := preload("res://ui/main.tscn")
var credits_scene := preload("res://ui/credits.tscn")
var options_scene := preload("res://ui/options.tscn")
var stairs_scene := preload("res://ui/stairs.tscn")
var interlude_scene := preload("res://ui/interlude.tscn")
var current_level: Node = null
var pending_data: LevelData = null

func start_run(seed_value: int) -> void:
	var menu := get_tree().root.get_node_or_null("Main")
	if menu:
		menu.queue_free()
	TowerManager.new_run(seed_value)
	GameManager.reset()
	show_interlude()

func show_menu() -> void:
	if current_level:
		current_level.queue_free()
		current_level = null
	get_tree().root.add_child(main_scene.instantiate())

func show_credits() -> void:
	if current_level:
		current_level.queue_free()
		current_level = null
	get_tree().root.add_child(credits_scene.instantiate())

func show_options() -> void:
	if current_level:
		current_level.queue_free()
		current_level = null
	var menu := get_tree().root.get_node_or_null("Main")
	if menu:
		menu.queue_free()
	get_tree().root.add_child(options_scene.instantiate())

func show_interlude() -> void:
	if current_level:
		current_level.queue_free()
		current_level = null
	var pick: Dictionary = TowerManager.current_pick()
	pending_data = LevelGenerator.generate(pick.style_id, pick.seed, pick.floor)
	MusicManager.play_theme(pending_data.params.get("theme", "space"))
	var inter := interlude_scene.instantiate()
	get_tree().root.add_child.call_deferred(inter)
	inter.setup(pending_data)
	inter.finished.connect(start_pending_level)

func start_pending_level() -> void:
	if pending_data == null:
		return
	var data := pending_data
	pending_data = null
	current_level = level_scene.instantiate()
	get_tree().root.add_child(current_level)
	current_level.start(data)

func load_current_level() -> void:
	if current_level:
		current_level.queue_free()
		current_level = null
	var pick: Dictionary = TowerManager.current_pick()
	var data := LevelGenerator.generate(pick.style_id, pick.seed, pick.floor)
	MusicManager.play_theme(data.params.get("theme", "space"))
	current_level = level_scene.instantiate()
	get_tree().root.add_child(current_level)
	current_level.start(data)

func next_level() -> void:
	GameManager.on_floor_cleared()
	if TowerManager.advance():
		if current_level:
			current_level.queue_free()
			current_level = null
		get_tree().root.add_child(stairs_scene.instantiate())
	else:
		GameManager.end_run()
