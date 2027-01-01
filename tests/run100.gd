extends Node
## Une partie complète de 100 étages jouée par les robots, du premier interlude à la fin.
## godot --headless --fixed-fps 60 --path . res://tests/run100.tscn -- [graine]
## Une défaite rejoue l'étage ; après trois, le niveau est noté et l'étage passé. Les vies sont rendues au robot : on teste l'enchaînement, pas son talent.

var bot: BotBase
var level: Node
var frame := 0
var losses := {}
var played := {}
var floor_seen := 0
var stuck := 0.0
var in_a_row := 0
var hard: Array = []   # niveaux que le robot n'a pas su gagner en trois essais

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000
	Input.use_accumulated_input = false
	get_window().size = Vector2i(960, 580)
	RenderingServer.render_loop_enabled = false
	var a := OS.get_cmdline_user_args()
	seed(int(a[0]) if a.size() > 0 else 1)
	LevelLoader.start_run.call_deferred(int(a[0]) if a.size() > 0 else 1)

func _finish(ok: bool, why: String) -> void:
	print("RUN100 %s %s étages=%d jeux=%d défaites=%s perdus=%s nœuds=%d orphelins=%d score=%d" % ["OK" if ok else "ECHEC", why, TowerManager.current_index, played.size(), losses, hard, get_tree().get_node_count(), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), GameManager.score])
	get_tree().quit(0 if ok else 1)

func _physics_process(delta: float) -> void:
	var sc: Node = LevelLoader.screen
	if not is_instance_valid(sc) or not sc.is_inside_tree():
		return
	stuck += delta
	if stuck > 400.0:
		_finish(false, "bloqué sur %s" % sc.scene_file_path)
		set_physics_process(false)
		return
	if sc.scene_file_path == LevelLoader.ENDING:
		_finish(played.size() == 100, "fin atteinte")
		set_physics_process(false)
		return
	if sc.scene_file_path in [LevelLoader.STAIRS, LevelLoader.INTRO]:
		if sc.t > 0.4 and Engine.get_physics_frames() % 10 == 0:
			_enter()
		return
	if sc.scene_file_path == LevelLoader.INTERLUDE:
		if sc.t > 0.4 and not sc.done:
			_enter()
		return
	if sc.scene_file_path != LevelLoader.LEVEL or sc.engine == null:
		return
	if sc != level:
		level = sc
		frame = 0
		stuck = 0.0
		var fam: String = StyleRegistry.FAMILIES[sc.data.style_id]
		played[fam] = true
		bot = load("res://tests/bots/%s.gd" % fam).new()
		bot.g = sc.engine
		if sc.data.floor != floor_seen:
			floor_seen = sc.data.floor
			print("étage %d %s nœuds=%d" % [floor_seen, fam, get_tree().get_node_count()])
	if sc.state == sc.State.PLAY:
		bot.step(frame)
		frame += 1
	elif sc.state == sc.State.RESULT and frame > 0:
		frame = -1
		bot.release_all()
		if not sc.won:
			var fam: String = StyleRegistry.FAMILIES[sc.data.style_id]
			losses[fam] = losses.get(fam, 0) + 1
			GameManager.lives += 1
			in_a_row += 1
			if in_a_row >= 3:
				hard.append("%s:%d" % [fam, sc.data.seed])
				in_a_row = 0
				sc.won = true
		else:
			in_a_row = 0

func _enter() -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ENTER
		e.physical_keycode = KEY_ENTER
		e.pressed = on
		Input.parse_input_event(e)
