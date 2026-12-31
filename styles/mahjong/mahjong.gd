extends StyleBase

const INFO := {
	"title": "Mahjong Solitaire",
	"fr": "Clic : choisir deux tuiles identiques   Espace : indice (-10 s)",
	"en": "Click: pick two matching tiles   Space: hint (-10 s)",
	"goal_fr": "Retire les paires. Une tuile est libre à gauche ou à droite.",
	"goal_en": "Remove the pairs. A tile must be free on its left or right.",
}

const TW := 68.0
const TH := 88.0
const LIFT := 7.0
const ART := "res://assets/sprites/mahjong/"
## Tuiles par rangée pour chaque étage, centrées.
const LAYOUTS := [
	[[8, 10, 10, 8], [6, 6], [2]],
	[[7, 7, 7, 7, 7], [5, 5, 5], [2]],
	[[4, 8, 8, 8, 4], [4, 6, 4], [2, 2]],
]
const PIPS := [
	[Vector2(0, 0)],
	[Vector2(0, -1), Vector2(0, 1)],
	[Vector2(-1, -1), Vector2(0, 0), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)],
]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var free: Array = []  # vrai si la tuile est libre, recalculé à chaque retrait
var order: Array = []  # ordre de dessin
var tiles: Array = []  # {x, y, z, face} ; x et y en demi-tuiles, dessinées de bas en haut
var selected := -1
var hint: Array = []
var hint_t := 0.0
var time_left := 200.0
var total := 0
var gone: Array = []  # animation des paires retirées
var bad_t := 0.0
var msg_t := 0.0
var fx := Fx.new()
var clock := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5151
	palette = data.params.get("palette", {})
	time_left = data.params.get("mj_time", 120.0) + 80.0
	var layout: Array = LAYOUTS[rng.randi_range(0, LAYOUTS.size() - 1)]
	for z in layout.size():
		var rows: Array = layout[z]
		for r in rows.size():
			for i in rows[r]:
				tiles.append({"x": i * 2 - rows[r] + 1, "y": r * 2 - rows.size() + 1, "z": z, "face": 0})
	total = tiles.size()
	var types := range(34)
	var faces: Array = []
	while faces.size() < total / 2:
		var t: int = types.pop_at(rng.randi_range(0, types.size() - 1))
		faces.append(t)
		faces.append(t)
	faces.resize(total / 2)
	_assign(faces)
	_refresh()

## Distribue les paires en retirant à l'envers des tuiles libres : il existe toujours une solution.
func _assign(faces: Array) -> void:
	for attempt in 300:
		var left := range(tiles.size())
		var pool := faces.duplicate()
		while not left.is_empty():
			var open := left.filter(func(i): return _is_free(i, left))
			if open.size() < 2:
				break
			var face: int = pool.pop_at(rng.randi_range(0, pool.size() - 1))
			for k in 2:
				var i: int = open.pop_at(rng.randi_range(0, open.size() - 1))
				tiles[i].face = face
				left.erase(i)
		if left.is_empty():
			return
	# Restes empilés, impossibles à séparer : on les remet à plat.
	for i in tiles.size():
		tiles[i].merge({"x": i % 10 * 2 - 9, "y": i / 10 * 2 - 1, "z": 0}, true)
	_assign(faces)

func _is_free(i: int, among: Array) -> bool:
	var a: Dictionary = tiles[i]
	var l := false
	var r := false
	for j in among:
		var b: Dictionary = tiles[j]
		if j == i or absi(b.y - a.y) >= 2:
			continue
		if b.z == a.z + 1 and absi(b.x - a.x) < 2:
			return false
		if b.z == a.z:
			l = l or b.x == a.x - 2
			r = r or b.x == a.x + 2
	return not (l and r)

func is_free(i: int) -> bool:
	return free[i]

func _refresh() -> void:
	var all := range(tiles.size())
	free = all.map(func(i): return _is_free(i, all))
	order = all
	order.sort_custom(func(a, b): return [tiles[a].z, -tiles[a].x, tiles[a].y] < [tiles[b].z, -tiles[b].x, tiles[b].y])

func find_pair() -> Array:
	var seen := {}
	for i in tiles.size():
		if is_free(i):
			if seen.has(tiles[i].face):
				return [seen[tiles[i].face], i]
			seen[tiles[i].face] = i
	return []

func tile_pos(t: Dictionary) -> Vector2:
	return Vector2(466 + (t.x - 1) * TW / 2 + t.z * LIFT, 300 + (t.y - 1) * TH / 2 - t.z * LIFT)

func _process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	bad_t = maxf(0.0, bad_t - delta)
	msg_t = maxf(0.0, msg_t - delta)
	hint_t = maxf(0.0, hint_t - delta)
	for g in gone:
		g.t += delta
	gone = gone.filter(func(g): return g.t < 0.3)
	if finished:
		return
	time_left -= delta
	if Input.is_action_just_pressed("ui_accept") and hint_t <= 0.0:
		Sfx.play("magic")
		hint = find_pair()
		hint_t = 2.0
		time_left -= 10.0
	if time_left <= 0.0:
		finished = true
		level_lost.emit()

func _unhandled_input(event: InputEvent) -> void:
	if finished or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit := -1
	for i in tiles.size():
		if Rect2(tile_pos(tiles[i]), Vector2(TW, TH)).has_point(event.position) and (hit < 0 or tiles[i].z > tiles[hit].z):
			hit = i
	if hit < 0:
		selected = -1
	elif not is_free(hit):
		Sfx.play("error")
		bad_t = 0.8
	elif selected >= 0 and hit != selected and tiles[hit].face == tiles[selected].face:
		Sfx.play("chip")
		_remove(selected, hit)
	else:
		Sfx.play("tap")
		selected = -1 if hit == selected else hit

func _remove(a: int, b: int) -> void:
	for i in [a, b]:
		gone.append({"tile": tiles[i], "t": 0.0})
		fx.burst(tile_pos(tiles[i]) + Vector2(TW, TH) / 2, Color("ffd76a"), 10, 260, 5)
	fx.popup(tile_pos(tiles[b]) + Vector2(TW / 2, 10), "+10", Color("ffe66b"), 20)
	tiles.remove_at(maxi(a, b))
	tiles.remove_at(mini(a, b))
	_refresh()
	selected = -1
	hint_t = 0.0
	GameManager.add_score(10)
	if tiles.is_empty():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif find_pair().is_empty():
		msg_t = 2.0
		var faces: Array = tiles.map(func(t): return t.face)
		faces.sort()
		var half: Array = []
		for i in range(0, faces.size(), 2):
			half.append(faces[i])
		_assign(half)
		_refresh()

func _lantern(p: Vector2, s: float) -> void:
	var sway := sin(clock * 1.2 + p.x) * 0.06
	draw_set_transform(Vector2(p.x, 0), sway, Vector2.ONE)
	draw_line(Vector2.ZERO, Vector2(0, p.y), Color("3a1a14"), 2)
	Art.glow(self, Vector2(0, p.y + 24 * s), 70 * s, Color(1, 0.6, 0.2, 0.5))
	draw_set_transform(Vector2(p.x, 0) + Vector2(-sin(sway), cos(sway)) * (p.y + 24 * s), sway, Vector2(1.25, 1) * s)
	Art.ball(self, Vector2.ZERO, 26, Color("f0342c"))
	for k in [-0.5, 0.0, 0.5]:
		draw_line(Vector2(k * 22, -20), Vector2(k * 22, 20), Color("8a141066"), 1.5)
	draw_rect(Rect2(-10, -29, 20, 6), Color("e8b030"))
	draw_rect(Rect2(-10, 22, 20, 6), Color("e8b030"))
	draw_line(Vector2(0, 28), Vector2(0, 46), Color("e8b030"), 3)
	draw_set_transform(Vector2.ZERO)

func _tile(p: Vector2, face: int, dark: bool, edge: Color, width := 1.5) -> void:
	var ivory := Color("fff8e6") if not dark else Color("b9b19c")
	Art.panel(self, Rect2(p + Vector2(-6, 6), Vector2(TW, TH)), Color("1f8a5a") if not dark else Color("17563b"), Color("0d3a26"), 9, 1, 5)
	Art.panel(self, Rect2(p + Vector2(-3, 3), Vector2(TW, TH)), Color("e2d6b4") if not dark else Color("8f8873"), Color("a89a74"), 9, 1, 0)
	Art.panel(self, Rect2(p, Vector2(TW, TH)), ivory, edge, 9, int(maxf(1, width)), 0)
	var mid := p + Vector2(TW / 2, TH / 2)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	if face < 27:
		var n := face % 9 + 1
		var col: Color = [Color("2255bb"), Color("1f8a3d"), Color("c02626")][face / 9]
		draw_string(font, p + Vector2(7, 20), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		if face / 9 == 2:
			# Caractères : grand chiffre au-dessus d'un sceau rouge
			draw_string(font, mid + Vector2(-13, 10), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("26304a"))
			var o := mid + Vector2(0, 25)
			for k in [[-14, -7, 14, -7], [-6, -11, -6, -4], [6, -11, 6, -4], [-10, -2, 10, -2], [-10, 4, 10, 4], [-10, -2, -10, 4], [10, -2, 10, 4], [0, -2, 0, 11], [-13, 11, 13, 11]]:
				draw_line(o + Vector2(k[0], k[1]), o + Vector2(k[2], k[3]), col, 2.5)
		else:
			for q in PIPS[n - 1]:
				var c: Vector2 = mid + Vector2(q.x * 19, q.y * 24 + 6)
				if face / 9 == 0:
					var big := 1.9 if n == 1 else 1.0
					var hue: Color = [col, Color("c02626"), Color("1f8a3d")][int(absf(q.y) + absf(q.x)) % 3]
					draw_circle(c, 9 * big, hue)
					draw_circle(c, 6 * big, ivory)
					draw_circle(c, 4 * big, hue)
					draw_circle(c, 1.5 * big, ivory)
				else:
					var stem := Color("c02626") if q == Vector2.ZERO and n in [5, 9] else col
					for k in 2:
						Art.panel(self, Rect2(c + Vector2(-4, -11 + k * 11), Vector2(8, 11)), stem, stem.darkened(0.35), 4, 1, 0)
					draw_line(c + Vector2(-1, -8), c + Vector2(-1, 8), Color(1, 1, 1, 0.45), 1.5)
	elif face < 31:
		var l: String = ["N", "E", "S", "O" if fr else "W"][face - 27]
		draw_arc(mid + Vector2(0, 2), 26, 0, TAU, 32, Color("c9a24a"), 2.0, true)
		for k in 4:
			var d := Vector2.from_angle(k * PI / 2)
			draw_colored_polygon(PackedVector2Array([mid + Vector2(0, 2) + d * 33, mid + Vector2(0, 2) + d * 26 + d.orthogonal() * 5, mid + Vector2(0, 2) + d * 26 - d.orthogonal() * 5]), Color("c9a24a"))
		draw_string(font, mid + Vector2(-15, 18), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color("26304a"))
	else:
		var col2: Color = [Color("d02020"), Color("16a34a"), Color("5b7fd0")][face - 31]
		Art.panel(self, Rect2(mid - Vector2(20, 30), Vector2(40, 60)), Color(col2, 0.12), col2, 6, 4, 0)
		if face < 33:
			for k in 4:
				var d := Vector2.from_angle(k * PI / 2)
				draw_colored_polygon(PackedVector2Array([mid, mid + d * 9 + d.orthogonal() * 7, mid + d * 19, mid + d * 9 - d.orthogonal() * 7]), col2)
			draw_circle(mid, 4, ivory)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	# Soir d'automne : soleil, nuages, érables, table laquée
	Art.gradient(self, Rect2(0, 0, 960, 540), Color("f2784a"), Color("5a1c3c"))
	Sprites.draw_centered(self, ART + "sun.png", Vector2(480, 150), Vector2(230, 230), Color(1, 0.9, 0.6, 0.9))
	for i in 4:
		Sprites.draw(self, ART + ["cloud1", "cloud3"][i % 2] + ".png", Rect2(fposmod(i * 290.0 + clock * 5, 1160) - 180, 40 + i * 37 % 90, 170, 70), Color(1, 0.8, 0.7, 0.5))
	for q in [["treeLongOrange", 0, 90, 260], ["treeOrange", 850, 130, 280], ["treeLongOrange", 760, 190, 200], ["treeOrange", 100, 190, 220]]:
		var t := Sprites.tex(ART + q[0] + ".png")
		draw_texture_rect(t, Rect2(q[1], 420 - q[3], t.get_width() * q[3] / float(t.get_height()), q[3]), false, Color(0.75, 0.35, 0.4))
	Art.panel(self, Rect2(22, 44, 916, 488), Color("4a1016e0"), Color("e0a83c"), 22, 5, 14)
	Art.panel(self, Rect2(36, 58, 888, 460), Color("7a1f22c0"), Color("e0a83c80"), 14, 2, 0)
	for i in order:
		var edge := Color("b3a57c")
		var width := 1.5
		if i == selected:
			edge = Color("ff8800")
			width = 5.0
			Art.glow(self, tile_pos(tiles[i]) + Vector2(TW, TH) / 2, 74, Color(1, 0.7, 0.2, 0.9))
		elif hint_t > 0.0 and hint.has(i) and int(hint_t * 6) % 2 == 0:
			edge = Color("22bbff")
			width = 5.0
		_tile(tile_pos(tiles[i]) - Vector2(0, 5 if i == selected else 0), tiles[i].face, not is_free(i), edge, width)
	for g in gone:
		_tile(tile_pos(g.tile) - Vector2(0, g.t * 160), g.tile.face, false, Color("44ff88"), 4.0)
	_lantern(Vector2(52, 62), 0.7)
	_lantern(Vector2(908, 62), 0.7)
	Art.panel(self, Rect2(16, 4, 260, 38), Color("4a1016e8"), Color("e0a83c"), 10, 2, 4)
	UiTheme.text(self, Vector2(30, 31), "%s %d/%d" % ["PAIRES" if fr else "PAIRS", (total - tiles.size()) / 2, total / 2], 16)
	Art.panel(self, Rect2(752, 4, 192, 38), Color("4a1016e8"), Color("e0a83c"), 10, 2, 4)
	UiTheme.text(self, Vector2(930, 31), "%s %d" % ["TEMPS" if fr else "TIME", ceili(maxf(0.0, time_left))], 16, Color("ff9a80") if time_left < 30 else Color.WHITE, 1)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(510, 30), "PLUS DE COUP : MÉLANGE" if fr else "NO MOVE: SHUFFLED", 14, Color("ffee66"), 0)
	elif bad_t > 0.0:
		UiTheme.text(self, Vector2(510, 30), "TUILE BLOQUÉE" if fr else "TILE IS BLOCKED", 14, Color("fff0a0"), 0)
	fx.draw(self)
