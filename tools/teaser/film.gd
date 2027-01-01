extends Node
## Filme de vraies parties jouées par les robots des tests.
## godot --path . --fixed-fps 30 --resolution 1920x1160 res://tools/teaser/film.tscn -- <dossier> <style:début:images[:pas]>...
## Décors : intro-<quête>:début:images, summit-<quête>:début:images, stairs-<style>:début:images, over-<quête>:début:images (début en images de film).
## début et pas en images de jeu (60 par seconde). Écrit <style>_<n>.jpg et <style>.txt (bruitages : image nom).

var out := ""
var shots: Array = []
var shot: Array = []
var level: Node = null
var bot: BotBase
var frame := 0
var taken := 0
var set_piece := false
var heard := {}
var log := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -1000
	Input.use_accumulated_input = false
	var a := OS.get_cmdline_user_args()
	out = a[0]
	for s in a.slice(1):
		var parts := s.split(":")
		var one: Array = [parts[0]]
		for p in parts.slice(1):
			one.append(int(p))
		shots.append(one)
	RenderingServer.frame_post_draw.connect(_grab)
	_next.call_deferred()

func _next() -> void:
	if bot:
		bot.release_all()
	if taken > 0:
		FileAccess.open("%s/%s.txt" % [out, shot[0]], FileAccess.WRITE).store_string(log)
	if shots.is_empty():
		get_tree().quit()
		return
	shot = shots.pop_front()
	bot = null
	level = null
	frame = 0
	taken = 0
	log = ""
	RenderingServer.render_loop_enabled = false
	set_piece = not shot[0].is_valid_int()
	if set_piece:
		_set_piece(shot[0].get_slice("-", 0), shot[0].get_slice("-", 1))
		return
	var id := int(shot[0])
	seed(7 + id)
	LevelLoader.start_practice(id)

func _quest(id: String) -> void:
	for q: Dictionary in Story.quests():
		if q.id == id:
			Story.quest = q

func _set_piece(kind: String, what: String) -> void:
	seed(3)
	LevelLoader.practice = -1
	TowerManager.new_run(3)
	GameManager.reset()
	match kind:
		"intro", "summit":
			_quest(what)
			var intro := LevelLoader._switch(LevelLoader.INTRO)
			await intro.ready
			for l: Label in intro.labels:
				l.hide()
			intro.walk_at = 3.4 if kind == "intro" else 99.0
			intro.text_end = 8.0 if kind == "intro" else 999.0
		"stairs":
			Story.quest = {}
			TowerManager.picks[0].style_id = int(what)
			TowerManager.current_index = 1
			LevelLoader._switch(LevelLoader.STAIRS)
		"over":
			_quest(what)
			GameManager.lives = 1
			TowerManager.picks[0].style_id = 68
			LevelLoader.load_current_level()
			await LevelLoader.current_level.ready
			await get_tree().create_timer(3.0).timeout
			LevelLoader.current_level._on_lost()
	RenderingServer.render_loop_enabled = true

func _physics_process(_delta: float) -> void:
	var sc: Node = LevelLoader.screen
	if set_piece:
		return
	if shot.is_empty() or not is_instance_valid(sc) or not sc.is_inside_tree():
		return
	if sc.scene_file_path == LevelLoader.INTERLUDE:
		if sc.t > 0.4 and not sc.done and bot == null:
			sc.done = true
			sc.finished.emit()
		return
	if sc.scene_file_path != LevelLoader.LEVEL or sc.engine == null:
		return
	if sc != level:
		level = sc
		bot = load("res://tests/bots/%s.gd" % StyleRegistry.FAMILIES[sc.data.style_id]).new()
		bot.g = sc.engine
		if taken == 0:
			frame = 0
	if sc.state == sc.State.PLAY:
		bot.step(frame)
	frame += 1
	RenderingServer.render_loop_enabled = frame >= shot[1]

func _grab() -> void:
	if set_piece:
		frame += 1
		if frame <= shot[1]:
			return
	elif bot == null or frame < shot[1] or shot.is_empty():
		return
	for n: String in Sfx.counts:
		if heard.get(n, 0) != Sfx.counts[n]:
			heard[n] = Sfx.counts[n]
			log += "%d %s\n" % [taken, n]
	var step: int = shot[3] if shot.size() > 3 else 1
	if not set_piece and step > 1 and frame < shot[1] + taken * step:
		return
	get_viewport().get_texture().get_image().save_jpg("%s/%s_%03d.jpg" % [out, shot[0], taken], 0.95)
	taken += 1
	if taken >= shot[2]:
		_next.call_deferred()
