extends Node2D
## Entre deux étages : le héros monte l'escalier de la tour.

const DUR := 2.6
const STEPS := 9

var t := 0.0
var stick := StickMan.new()
var floor := 1
var done := false
var step := 0

func _ready() -> void:
	floor = TowerManager.current_pick().floor
	stick.pos = Vector2(120, 456)
	stick.play("walk")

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
	if not done and t >= DUR:
		done = true
		LevelLoader.show_interlude()
	queue_redraw()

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
