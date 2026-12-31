extends Node
## Commandes tactiles : godot --path . --resolution LxH res://tests/touch.tscn [-- dossier_images]

var fails := 0
var shots := ""
var got := Vector2.INF

func _ready() -> void:
	shots = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""
	process_mode = Node.PROCESS_MODE_ALWAYS
	run.call_deferred()

func check(label: String, ok: bool) -> void:
	print("%s %s" % ["OK " if ok else "KO ", label])
	fails += 0 if ok else 1

func wait(n := 8) -> void:
	for i in n:
		await get_tree().process_frame

func touch(i: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = get_window().get_final_transform() * p
	e.pressed = pressed
	Input.parse_input_event(e)

func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = get_window().get_final_transform() * p
	Input.parse_input_event(e)

func tap(label: String) -> void:
	for b in TouchControls.buttons:
		if b.label == label:
			touch(0, b.pos, true)
			await wait(3)
			touch(0, b.pos, false)
			await wait(12)
			return
	check("bouton " + label, false)

func shot(n: String) -> void:
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/touch_%s_%d.png" % [shots, n, get_window().size.x])

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		got = event.position

func run() -> void:
	SaveSystem.lang = "fr"
	LevelLoader.show_menu()
	touch(0, Vector2(5, 5), true)
	touch(0, Vector2(5, 5), false)
	await wait()
	check("activé au premier contact", TouchControls.active)
	await shot("menu")
	await tap("CHOISIR UN JEU")
	check("écran de choix", TouchControls._screen_name() == "select")
	# Snake est sur la dernière page : la flèche de gauche y mène.
	touch(0, Vector2(22, 282), true)
	await wait(3)
	touch(0, Vector2(22, 282), false)
	await wait()
	var p: Vector2 = load("res://ui/select.gd").tile(StyleRegistry.FAMILIES.find("snake")).get_center()
	touch(0, p, true)
	await wait(3)
	touch(0, p, false)
	await wait()
	check("snake touché", StyleRegistry.FAMILIES[load("res://ui/select.gd").sel] == "snake")
	check("position du clic exacte", got.distance_to(p) < 1.5)
	await shot("choix")
	await tap("JOUER")
	await wait(20)
	await shot("interlude")
	await tap("COMMENCER")
	await wait(75)
	check("niveau lancé", LevelLoader.current_level.state == 1)
	var g: Node = LevelLoader.current_level.engine
	check("joystick présent, aucun bouton inutile", TouchControls.stick_on and TouchControls.buttons.size() == 1)
	var c := TouchControls.stick_center
	touch(1, c, true)
	drag(1, c + Vector2(10, -60))
	await wait(20)
	check("serpent tourné vers le haut", g.dir == Vector2i.UP)
	drag(1, c + Vector2(-70, 12))
	await wait(20)
	check("puis vers la gauche", g.dir == Vector2i.LEFT)
	await shot("snake")
	touch(1, c, false)
	await wait()
	check("touches relâchées", not Input.is_action_pressed("ui_left") and not Input.is_action_pressed("ui_up"))
	await tap("II")
	check("pause", get_tree().paused)
	await shot("pause")
	await tap("REPRENDRE")
	check("reprise", not get_tree().paused)
	await tap("II")
	await tap("MENU")
	check("retour au menu", TouchControls._screen_name() == "main")
	# Joystick et bouton en même temps, boutons nommés par leur action.
	LevelLoader.start_practice(StyleRegistry.FAMILIES.find("dungeoncrawler"))
	await wait(30)
	await tap("COMMENCER")
	await wait(75)
	c = TouchControls.stick_center
	touch(1, c + Vector2(60, 0), true)
	var b: Dictionary = TouchControls.buttons[0]
	check("boutons nommés par leur action", b.label == "ATTENDRE" and TouchControls.buttons[1].label == "POTION")
	touch(2, b.pos, true)
	await wait(2)
	check("joystick et bouton ensemble", Input.is_action_pressed("ui_right") and Input.is_action_pressed("ui_accept"))
	await shot("tous")
	touch(1, c, false)
	touch(2, b.pos, false)
	# Flipper : un bouton de chaque côté, utilisables ensemble.
	LevelLoader.start_practice(StyleRegistry.FAMILIES.find("pinball"))
	await wait(30)
	await tap("COMMENCER")
	await wait(75)
	var by := {}
	for q in TouchControls.buttons:
		by[q.label] = q.pos
	check("flipper : boutons à gauche et à droite, pas de joystick", by.has("<") and by.has(">") and by.has("LANCER") and not TouchControls.stick_on)
	var n := TouchControls.buzzes
	touch(1, by["<"], true)
	touch(2, by[">"], true)
	await wait(6)
	var up: Array = LevelLoader.current_level.engine.flippers.map(func(f: Dictionary) -> bool: return f.angle != LevelLoader.current_level.engine.REST)
	check("chaque appui vibre", TouchControls.buzzes >= n + 2)
	check("les deux flippers levés ensemble", up == [true, true])
	await shot("flipper")
	touch(1, by["<"], false)
	touch(2, by[">"], false)
	await wait()
	LevelLoader.show_options()
	await wait(20)
	check("boutons des options dans l'écran", TouchControls.buttons.all(func(q: Dictionary) -> bool: return q.pos.x - q.size.x / 2.0 >= 0.0 and q.pos.x + q.size.x / 2.0 <= 960.0))
	await shot("options")
	print("TOUCH %s" % ("OK" if fails == 0 else "%d ECHECS" % fails))
	get_tree().quit(mini(fails, 1))
