extends Node2D
## Planche des poses du héros : xvfb-run godot --path . res://tests/hero.tscn -- fichier.png
func _ready() -> void:
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	get_tree().quit()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 580), Color("6fb7e0"))
	var x := 60.0
	for pose in [StickMan.IDLE, StickMan.WALK_A, StickMan.WALK_M1, StickMan.WALK_B, StickMan.JUMP_AIR, StickMan.PUNCH, StickMan.KICK, StickMan.HIT, StickMan.WIN]:
		for row in 3:
			var m := StickMan.new()
			m.angles = pose.duplicate()
			m.pos = Vector2(x, 130 + row * 170)
			m.facing = 1 if row != 1 else -1
			m.draw_on(self, [Color("ffd21f"), Color("ff5566"), Color("f4f4f4")][row], [4.0, 4.0, 2.5][row])
		x += 104.0
	UiTheme.text(self, Vector2(480, 30), "PV 12   Score 3400", 16, Color.WHITE, 0)
	UiTheme.bar(self, Rect2(20, 14, 200, 14), 0.6, Color("4fd35a"))
