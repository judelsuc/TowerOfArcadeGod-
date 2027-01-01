extends Node2D
## Entre deux étages : le héros monte l'escalier en pensant à ce qu'il laisse derrière lui.

const DUR := 4.2
const SPEED := 55.0  # lettres par seconde
const STEPS := 9

var t := 0.0
var stick := StickMan.new()
var floor := 1
var done := false
var step := 0
var story: Label
var reminder: Label
var auto := 0.0

func _ready() -> void:
	floor = TowerManager.current_pick().floor
	stick.pos = Vector2(120, 456)
	stick.play("walk")
	var beaten: int = TowerManager.picks[maxi(TowerManager.current_index - 1, 0)].style_id
	story = Story.label(self, Rect2(366, 402, 556, 150), 14, Color.WHITE, Story.epilogue(beaten))
	story.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var extra := Story.reminder(floor)
	if extra != "":
		reminder = Story.label(self, Rect2(40, 86, 392, 20), 13, Color("ffe14a"), extra)
	auto = maxf(DUR, Story.reading_time(story.text + extra) + 1.5)

func _typed() -> float:
	return (story.text.length() + (reminder.text.length() if reminder else 0)) / SPEED

func _process(delta: float) -> void:
	t += delta
	var f := clampf(t / DUR, 0.0, 1.0) * STEPS
	var i := int(f)
	if i != step and i < STEPS:
		step = i
		Sfx.play("step", 1.0 + i * 0.04, 4.0)
	# Une marche : on avance, puis on se hisse.
	var rise := smoothstep(0.35, 0.8, f - i)
	stick.pos = Vector2(130.0 + f * 80.0, 456.0 - (i + rise) * 44.0)
	stick.update(delta)
	if t >= DUR:
		stick.play("idle")
	story.visible_characters = int(t * SPEED)
	if reminder:
		reminder.visible_characters = maxi(0, int(t * SPEED) - story.text.length())
	if not done and t >= auto:
		_next()
	queue_redraw()

func _next() -> void:
	done = true
	LevelLoader.show_interlude()

func _unhandled_input(event: InputEvent) -> void:
	if done or t < 0.3:
		return
	if event.is_action_pressed("pause"):
		done = true
		LevelLoader.show_menu()
	elif Story.is_next(event):
		# Premier appui : tout le texte. Deuxième : étage suivant.
		if t < _typed():
			t = _typed()
		else:
			_next()

func _draw() -> void:
	Art.gradient(self, Rect2(0, 0, 960, 580), Color("3a2f6b"), Color("191433"))
	for row in 15:
		for col in 11:
			var b := Rect2(col * 96 - (row % 2) * 48, row * 40, 92, 36)
			draw_rect(b, Color(1, 1, 1, 0.025 + 0.02 * ((row * 7 + col * 5) % 3)))
	for k in 3:
		var w := Vector2(170 + k * 250, 130 - k * 6)
		draw_circle(w, 47, Color("120e28"))
		draw_rect(Rect2(w.x - 47, w.y, 94, 84), Color("120e28"))
		draw_circle(w, 40, Color("26428f"))
		draw_rect(Rect2(w.x - 40, w.y, 80, 78), Color("26428f"))
		for s in 5:
			draw_circle(w + Vector2(s * 15 - 30, (s * 29) % 70 - 22), 1.6, Color("dfe9ff"))
		draw_line(w - Vector2(0, 40), w + Vector2(0, 78), Color("120e28"), 5)
		draw_line(w - Vector2(40, -20), w + Vector2(40, 20), Color("120e28"), 5)
	for i in STEPS + 2:
		var p := Vector2(80.0 + i * 80.0, 500.0 - i * 44.0)
		if i == 0:
			p.x = 0
		draw_rect(Rect2(p, Vector2(960 - p.x, 580 - p.y)), Color("554a94").darkened(0.05 * (i % 2)))
		draw_rect(Rect2(p, Vector2(960 - p.x, 9)), Color("a598ec"))
		draw_rect(Rect2(p + Vector2(0, 9), Vector2(960 - p.x, 4)), Color("2b2454"))
	for k in 3:
		var fire := Vector2(300 + k * 250, 190 - k * 40)
		var fl := 1.0 + 0.12 * sin(t * 17.0 + k * 2.0)
		Art.glow(self, fire, 90 * fl, Color(1.0, 0.65, 0.2, 0.35))
		draw_rect(Rect2(fire + Vector2(-4, 4), Vector2(8, 24)), Color("4a2f1c"))
		draw_circle(fire, 9 * fl, Color("ff8a2a"))
		draw_circle(fire + Vector2(0, -6), 6 * fl, Color("ffd84a"))
	stick.draw_on(self, Color("ffee00"), 4.0)
	var label := I18n.t("floor") % [floor, TowerManager.RUN_LENGTH]
	Art.panel(self, Rect2(24, 18, label.length() * 18 + 32, 44), Color(0.05, 0.04, 0.14, 0.9), Color("ffe14a"))
	UiTheme.text(self, Vector2(40, 50), label, 18, Color("ffe14a"))
	Art.panel(self, Rect2(350, 394, 588, 166), Color(0.06, 0.05, 0.17, 0.92), Color("a598ec"))
	if reminder and reminder.visible_characters > 0:
		Art.panel(self, Rect2(24, 72, 424, reminder.get_line_count() * (reminder.get_line_height() + 6) + 24), Color(0.06, 0.05, 0.17, 0.92), Color("ffe14a"))
	if not TouchControls.active:
		UiTheme.text(self, Vector2(930, 574), I18n.t("continue"), 9, Color(1, 1, 1, 0.7), 1)
