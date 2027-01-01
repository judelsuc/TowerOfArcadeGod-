extends Node2D
## Début de partie : on descend du sommet de la tour jusqu'au héros, pendant que sa raison de monter s'écrit.

const SKIES := {
	"night": ["0b0a2a", "3a2f7c", "120f2e"], "storm": ["0a0f1c", "3b4a63", "0d131f"],
	"dawn": ["2b2a6b", "ff9a6a", "2a1c48"], "snow": ["16264d", "8fa9d8", "22345c"],
}
const TOP := -1180.0        # hauteur du sommet, le sol est à GROUND
const GROUND := 478.0
const TOWER_X := 720.0
const DOOR := 726.0
const SPEED := 42.0         # lettres par seconde

var t := 0.0
var sky: String = Story.sky()
var labels: Array[Label] = []
var starts: Array[float] = []
var text_end := 0.0         # tout est lu
var walk_at := 0.0          # le héros entre en scène
var hero := StickMan.new()
var cam := TOP
var leaving := 0.0

func _ready() -> void:
	var lines := Story.intro()
	var at := 0.9
	for i in lines.size():
		var l := Story.label(self, Rect2(44, 84 + i * 112, 500, 104), 16, [Color("ffffff"), Color("d9e2ff"), Color("ffe14a")][i], lines[i])
		l.visible_characters = 0
		labels.append(l)
		starts.append(at)
		if i == lines.size() - 1:
			walk_at = at - 0.6
		at += Story.reading_time(lines[i])
	text_end = at + 0.6
	hero.pos = Vector2(-40, GROUND - 44)
	hero.play("walk")

func _process(delta: float) -> void:
	t += delta
	for i in labels.size():
		labels[i].visible_characters = clampi(int((t - starts[i]) * SPEED), 0, labels[i].text.length())
	cam = lerpf(TOP, 0.0, smoothstep(1.2, walk_at + 0.4, t))
	# Il marche jusqu'au pied de la tour, lève les yeux, puis entre.
	var stop := DOOR - 130.0
	var target := stop if leaving == 0.0 else DOOR
	if t > walk_at:
		hero.pos.x = move_toward(hero.pos.x, target, delta * (210.0 if leaving == 0.0 else 170.0))
	hero.play("idle" if hero.pos.x == stop else "walk")
	hero.update(delta)
	if leaving == 0.0 and t > text_end:
		_leave()
	if leaving > 0.0 and t > leaving + 1.3:
		leaving = INF
		LevelLoader.show_interlude()
	queue_redraw()

func _leave() -> void:
	leaving = t
	Sfx.play("door")

func _unhandled_input(event: InputEvent) -> void:
	if leaving > 0.0 or t < 0.3:
		return
	if event.is_action_pressed("pause"):
		leaving = INF
		LevelLoader.show_menu()
	elif Story.is_next(event):
		# Premier appui : tout le texte. Deuxième : on y va.
		if t < starts.back() + labels.back().text.length() / SPEED:
			t = starts.back() + labels.back().text.length() / SPEED
			hero.pos.x = maxf(hero.pos.x, DOOR - 330.0)
		else:
			_leave()

func _draw() -> void:
	var c: Array = SKIES[sky]
	Art.gradient(self, Rect2(0, 0, 960, 580), Color(c[0]), Color(c[1]))
	var down := -cam  # de 1180 (sommet) à 0 (sol)
	if sky != "storm":
		for i in 70:
			var p := Vector2(fposmod(i * i * 31.7, 960), fposmod(i * 83.9 + down * 0.12, 580))
			draw_circle(p, 1.0 + i % 3 * 0.5, Color(1, 1, 1, (0.35 + 0.3 * sin(t * 2.0 + i)) * (0.5 if sky == "dawn" else 1.0)))
	var moon := Vector2(600, 110 + down * 0.1)
	if sky == "dawn":
		moon = Vector2(430, 420 + down * 0.25)
	Art.glow(self, moon, 190, Color(1.0, 0.9, 0.7, 0.4))
	draw_circle(moon, 44, Color("fff1c9") if sky != "storm" else Color("9aa8bd"))
	var flash := sky == "storm" and fposmod(t, 3.7) > 3.55
	if flash:
		draw_rect(Rect2(0, 0, 960, 580), Color(0.85, 0.9, 1.0, 0.45))
		var b := Vector2(470, 0)
		for k in 7:
			var n := b + Vector2(sin(k * 4.7 + floorf(t / 3.7)) * 46.0, 60)
			draw_line(b, n, Color.WHITE, 4.0)
			b = n
	_hills(0.35, 360.0, 90.0, Color(c[2]).lightened(0.18), down)
	_hills(0.65, 420.0, 55.0, Color(c[2]).lightened(0.07), down)
	_tower(down)
	var g := GROUND + down
	draw_rect(Rect2(0, g, 960, maxf(0.0, 580.0 - g)), Color(c[2]))
	draw_rect(Rect2(0, g, 960, 5), Color("eaf2ff") if sky == "snow" else Color(c[2]).lightened(0.25))
	for k in 9:
		_cloud(Vector2(fposmod(k * 217.0 + t * (8.0 + k % 3 * 6.0), 1200) - 120, -560.0 + (k % 4) * 90.0 + down * 1.25), 46.0 + k % 3 * 16.0)
	if cam > -400.0:
		hero.pos.y += down
		if hero.pos.x < DOOR - 2.0:
			hero.draw_on(self, Color("ffee00"), 4.0)
		hero.pos.y -= down
	_weather()
	Art.gradient(self, Rect2(0, 0, 960, 90), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0))
	if leaving > 0.0 and leaving != INF:
		draw_rect(Rect2(0, 0, 960, 580), Color(0.02, 0.02, 0.06, clampf((t - leaving - 0.6) / 0.6, 0.0, 1.0)))
		for l in labels:
			l.modulate.a = clampf(1.0 - (t - leaving) / 0.6, 0.0, 1.0)
	elif not TouchControls.active:
		UiTheme.text(self, Vector2(944, 562), I18n.t("continue"), 11, Color(1, 1, 1, 0.65), 1)

func _hills(depth: float, y: float, h: float, color: Color, down: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		pts.append(Vector2(i * 40, y + down * depth - absf(sin(i * 0.9 + depth * 9.0)) * h - sin(i * 2.3) * 12.0))
	if pts[0].y - h > 580.0:
		return
	pts.append(Vector2(960, 1400))
	pts.append(Vector2(0, 1400))
	draw_colored_polygon(pts, color)

func _cloud(p: Vector2, r: float) -> void:
	if p.y < -100 or p.y > 680:
		return
	var col := Color("5b6880", 0.75) if sky == "storm" else (Color("ffd9c4", 0.75) if sky == "dawn" else Color("aab4ea", 0.55))
	for k in 5:
		Art.glow(self, p + Vector2((k - 2) * r * 0.8, sin(k * 2.1) * r * 0.2), r * (1.9 - absf(k - 2) * 0.3), col)

func _tower(down: float) -> void:
	var w := 190.0
	var x := TOWER_X - w / 2.0
	var top := TOP + 250.0 + down
	var bottom := GROUND + down
	draw_rect(Rect2(x, top, w, bottom - top), Color("3a3463"))
	Art.gradient(self, Rect2(x, maxf(top, -20), 26, minf(bottom, 600) - maxf(top, -20)), Color("6d62b0"), Color("5a5096"))
	draw_rect(Rect2(x + w - 30, top, 30, bottom - top), Color(0, 0, 0, 0.25))
	var n := 0
	var y := top
	while y < bottom - 60.0:
		if y > -80.0 and y < 600.0:
			var ground_floor := y + 82.0 > bottom - 74.0
			draw_rect(Rect2(x - 8, y, w + 16, 9), Color("8f83d6"))
			draw_rect(Rect2(x - 8, y + 9, w + 16, 3), Color("2a2450"))
			for k in (0 if ground_floor else 3):
				var r := Rect2(x + 38 + k * 46, y + 28, 22, 32)
				var lit := (n * 7 + k * 5) % 4 != 0
				var col := Color.from_hsv(fposmod(n * 0.17 + k * 0.31, 1.0), 0.55, 1.0) if lit else Color("1a1636")
				if lit:
					Art.glow(self, r.get_center(), 30, Color(col, 0.35))
				draw_circle(r.position + Vector2(11, 0), 11, col)
				draw_rect(r, col)
		y += 82.0
		n += 1
	# Sommet : créneaux, flèche et fanion, baignés de lumière.
	Art.glow(self, Vector2(TOWER_X, top - 60), 240 + 14 * sin(t * 2.0), Color(1.0, 0.85, 0.4, 0.55))
	draw_rect(Rect2(x - 16, top - 26, w + 32, 30), Color("6d62b0"))
	for k in 6:
		draw_rect(Rect2(x - 16 + k * 39.5, top - 46, 24, 22), Color("6d62b0"))
	draw_colored_polygon(PackedVector2Array([Vector2(TOWER_X - 46, top - 26), Vector2(TOWER_X + 46, top - 26), Vector2(TOWER_X, top - 128)]), Color("ffcf4a"))
	draw_line(Vector2(TOWER_X, top - 126), Vector2(TOWER_X, top - 168), Color("dfe6ff"), 3.0)
	var wave := sin(t * 5.0) * 5.0
	draw_colored_polygon(PackedVector2Array([Vector2(TOWER_X, top - 168), Vector2(TOWER_X + 42, top - 156 + wave), Vector2(TOWER_X, top - 142)]), Color("ff4f6a"))
	# Porte
	var d := Rect2(DOOR - 24, bottom - 74, 48, 74)
	var open := leaving > 0.0
	Art.glow(self, d.get_center(), 90 if open else 60, Color(1.0, 0.75, 0.3, 0.7 if open else 0.3))
	draw_circle(Vector2(DOOR, d.position.y), 31, Color("8f83d6"))
	draw_rect(d.grow_individual(7, 0, 7, 0), Color("8f83d6"))
	draw_circle(Vector2(DOOR, d.position.y), 24, Color("ffd98a") if open else Color("5a3a22"))
	draw_rect(d, Color("ffd98a") if open else Color("5a3a22"))

func _weather() -> void:
	if sky == "storm":
		for i in 90:
			var p := Vector2(fposmod(i * 71.3 - t * 160.0, 1000), fposmod(i * 47.9 + t * 900.0, 620) - 20)
			draw_line(p, p + Vector2(-4, 20), Color(0.75, 0.85, 1.0, 0.35), 1.5)
	elif sky == "snow":
		for i in 80:
			draw_circle(Vector2(fposmod(i * 71.3 + sin(t + i) * 24.0, 960), fposmod(i * 47.9 + t * (36.0 + i % 5 * 12.0), 600) - 10), 1.5 + i % 3, Color(1, 1, 1, 0.8))
