extends Node
## godot --path . res://tests/play.tscn -- <famille> <bot|idle|random> <seed> <secondes> [dossier_images]
## Joue un niveau dans la vraie coquille (LevelLoader) et affiche une ligne RESULT.

const IDLE_KEYS := ["left", "right", "up", "down", "accept", "b", "c"]

var family := ""
var mode := ""
var secs := 0.0
var shots := ""
var bot: BotBase
var level: Node
var frame := 0
var done := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	family = a[0]
	mode = a[1]
	secs = float(a[3])
	shots = a[4] if a.size() > 4 else ""
	rng.seed = int(a[2])
	seed(int(a[2]))
	Input.use_accumulated_input = false
	# Sans écran, la fenêtre fait 64 px de large et les clics tomberaient hors du jeu.
	get_window().size = Vector2i(960, 580)
	process_physics_priority = -1000
	TowerManager.new_practice(StyleRegistry.FAMILIES.find(family))
	TowerManager.picks[0].seed = int(a[2])
	GameManager.reset()
	LevelLoader.practice = StyleRegistry.FAMILIES.find(family)
	bot = load("res://tests/bots/%s.gd" % family).new() if mode == "bot" else BotBase.new()
	LevelLoader.load_current_level()
	RenderingServer.render_loop_enabled = false  # le rendu ne sert qu'aux images : dix fois plus rapide sans

func _physics_process(_delta: float) -> void:
	if done:
		return
	level = LevelLoader.current_level
	if level == null or level.engine == null:
		return
	if level.state == level.State.RESULT:
		_end("WON" if level.won else "LOST")
		return
	if level.state != level.State.PLAY:
		return
	bot.g = level.engine
	if mode == "random":
		_random()
	bot.step(frame)
	if shots != "" and (frame in [30, 120, 300] or (frame > 300 and frame % 600 == 0)):
		_shot(str(frame).pad_zeros(5))
	frame += 1
	if frame >= int(secs * 60.0):
		_end("TIMEOUT")

func _random() -> void:
	if frame % 9 == 0:
		for k in IDLE_KEYS:
			bot.hold(k, rng.randf() < 0.3)
	if frame % 20 == 0:
		bot.click(Vector2(rng.randf_range(0, 960), rng.randf_range(0, 540)))
	if frame % 30 == 0:
		bot.type_letter(char(rng.randi_range(65, 90)) if rng.randf() < 0.9 else "E")

func _shot(tag: String) -> void:
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [shots, family, tag])
	RenderingServer.render_loop_enabled = false

func _end(result: String) -> void:
	done = true
	bot.release_all()
	print("RESULT %s %s %s %.1f score=%d used=%s" % [family, mode, result, frame / 60.0, GameManager.score, ",".join(bot.used.keys())])
	print("SOUNDS " + " ".join(Sfx.counts.keys().map(func(k: String) -> String: return "%s:%d" % [k, Sfx.counts[k]])))
	if shots != "":
		await get_tree().create_timer(0.3).timeout
		await _shot("end")
	get_tree().quit()
