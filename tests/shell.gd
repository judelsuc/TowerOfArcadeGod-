extends Node
## Parcours des écrans avec de vraies touches. godot --path . res://tests/shell.tscn [-- dossier_images]

var bot := BotBase.new()
var shots := ""
var fails := 0

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	shots = a[0] if a.size() > 0 else ""
	Input.use_accumulated_input = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	run.call_deferred()

func wait(n := 10) -> void:
	for i in n:
		await get_tree().process_frame

func press(k: int) -> void:
	bot._key(k, true)
	await wait(3)
	bot._key(k, false)
	await wait(8)

## Vérifie qu'un seul écran est présent, et que c'est le bon.
func expect(name: String) -> void:
	var names: Array = []
	for c in get_tree().root.get_children():
		if c != self and c.scene_file_path != "" :
			names.append(c.scene_file_path.get_file().get_basename())
	var ok := names == [name]
	print("%s attendu=%s présent=%s" % ["OK " if ok else "KO ", name, names])
	fails += 0 if ok else 1
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/shell_%s.png" % [shots, name.replace(",", "_")])

func check(label: String, ok: bool) -> void:
	print("%s %s" % ["OK " if ok else "KO ", label])
	fails += 0 if ok else 1

func run() -> void:
	SaveSystem.lang = "fr"
	LevelLoader.show_menu()
	await wait()
	await expect("main")
	await press(KEY_O)
	await expect("options")
	var before := SaveSystem.sound_on
	await press(KEY_V)
	check("vibrations réglables", not SaveSystem.vibrate_on)
	await press(KEY_V)
	await press(KEY_S)
	check("bruitages coupés ou remis", SaveSystem.sound_on != before)
	await press(KEY_S)
	await press(KEY_ESCAPE)
	await expect("main")
	await press(KEY_R)
	await expect("interlude")
	check("jeu au hasard", LevelLoader.practice >= 0 and LevelLoader.surprise)
	var first := LevelLoader.practice
	LevelLoader.next_level()
	await wait()
	check("un autre jeu au hasard ensuite", LevelLoader.practice != first and TowerManager.current_pick().style_id == LevelLoader.practice)
	await wait(20)
	await press(KEY_ESCAPE)
	await expect("main")
	await press(KEY_E)
	await press(KEY_RIGHT)
	await expect("select")
	await press(KEY_ENTER)
	check("jeu choisi en entraînement", LevelLoader.practice == 1)
	await expect("interlude")
	await wait(20)
	await press(KEY_ESCAPE)
	await expect("main")
	await press(KEY_ENTER)
	await wait(30)
	await press(KEY_ENTER)
	await expect("intro")
	await press(KEY_ENTER)
	await wait(90)
	await expect("interlude")
	await wait(20)
	await press(KEY_ENTER)
	await expect("level")
	await wait(70)
	await press(KEY_ESCAPE)
	check("pause", get_tree().paused)
	var pause := get_tree().root.get_node_or_null("Pause")
	check("écran de pause", pause != null)
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots + "/shell_pause.png")
	await press(KEY_ESCAPE)
	check("reprise", not get_tree().paused)
	# Défaites jusqu'au Game Over.
	for i in 3:
		LevelLoader.current_level.state = 1
		LevelLoader.current_level._on_lost()
		check("vies = %d" % (2 - i), GameManager.lives == 2 - i)
		await wait(100)
	check("game over", LevelLoader.current_level.state == 3)
	await expect("level")
	check("phrase de défaite", Story.failure() != "")
	await wait(20)
	await press(KEY_ENTER)
	check("nouvelle partie", GameManager.lives == 3 and GameManager.run_active)
	await wait(30)
	await press(KEY_ENTER)
	await press(KEY_ENTER)
	await wait(90)
	await expect("interlude")
	# Victoire : escalier puis interlude suivant.
	await wait(20)
	await press(KEY_ENTER)
	await wait(70)
	LevelLoader.current_level._on_won()
	await wait(115)
	await press(KEY_ENTER)
	await expect("stairs")
	await press(KEY_ENTER)
	check("étage 2", TowerManager.current_pick().floor == 2)
	await expect("interlude")
	# Dernier étage.
	TowerManager.current_index = TowerManager.RUN_LENGTH - 1
	await wait(25)
	await press(KEY_ENTER)
	await wait(75)
	LevelLoader.current_level._on_won()
	await wait(100)
	await expect("ending")
	await wait(70)
	await press(KEY_ENTER)
	await press(KEY_ENTER)
	await expect("credits")
	await press(KEY_ESCAPE)
	await expect("main")
	print("SHELL %s" % ("OK" if fails == 0 else "%d ECHECS" % fails))
	get_tree().quit(mini(fails, 1))
