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
		bad_t = 0.8
	elif selected >= 0 and hit != selected and tiles[hit].face == tiles[selected].face:
		_remove(selected, hit)
	else:
		selected = -1 if hit == selected else hit

func _remove(a: int, b: int) -> void:
	for i in [a, b]:
		gone.append({"tile": tiles[i], "t": 0.0})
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

func _tile(p: Vector2, face: int, dark: bool, edge: Color, width := 1.5) -> void:
	draw_rect(Rect2(p + Vector2(-5, 5), Vector2(TW, TH)), Color("2e7d4f") if not dark else Color("205538"))
	draw_rect(Rect2(p, Vector2(TW, TH)), Color("faf4e0") if not dark else Color("b3ad9a"))
	draw_rect(Rect2(p, Vector2(TW, TH)), edge, false, width)
	var mid := p + Vector2(TW / 2, TH / 2)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	if face < 27:
		var n := face % 9 + 1
		var col: Color = [Color("2255bb"), Color("1f8a3d"), Color("c02626")][face / 9]
		draw_string(font, p + Vector2(4, 16), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		if face / 9 == 2:
			draw_string(font, mid + Vector2(-13, 18), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, col)
			draw_line(mid + Vector2(-16, 24), mid + Vector2(16, 24), col, 4.0)
		else:
			for q in PIPS[n - 1]:
				var c: Vector2 = mid + Vector2(q.x * 19, q.y * 24 + 6)
				if face / 9 == 0:
					draw_circle(c, 8, col)
					draw_circle(c, 3, Color("faf4e0"))
				else:
					draw_rect(Rect2(c - Vector2(3, 8), Vector2(6, 16)), col)
					draw_rect(Rect2(c - Vector2(5, 1), Vector2(10, 3)), col.darkened(0.3))
	elif face < 31:
		var l: String = ["N", "E", "S", "O" if fr else "W"][face - 27]
		draw_string(font, mid + Vector2(-17, 18), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("333344"))
	else:
		var col2: Color = [Color("d02020"), Color("16a34a"), Color("5b7fd0")][face - 31]
		draw_rect(Rect2(mid - Vector2(17, 25), Vector2(34, 50)), col2, false, 4.0)
		if face < 33:
			draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -18), mid + Vector2(12, 0), mid + Vector2(0, 18), mid + Vector2(-12, 0)]), col2)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	var font := UiTheme.font()
	draw_rect(Rect2(0, 0, 960, 540), Color("123528"))
	for i in order:
		var edge := Color("6b6450")
		var width := 1.5
		if i == selected:
			edge = Color("ff8800")
			width = 5.0
		elif hint_t > 0.0 and hint.has(i) and int(hint_t * 6) % 2 == 0:
			edge = Color("22bbff")
			width = 5.0
		_tile(tile_pos(tiles[i]), tiles[i].face, not is_free(i), edge, width)
	for g in gone:
		_tile(tile_pos(g.tile) - Vector2(0, g.t * 120), g.tile.face, false, Color("44ff88"), 4.0)
	draw_string(font, Vector2(24, 34), "%s %d/%d" % ["PAIRES" if fr else "PAIRS", (total - tiles.size()) / 2, total / 2], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_string(font, Vector2(730, 34), "%s %d" % ["TEMPS" if fr else "TIME", ceili(maxf(0.0, time_left))], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ff7766") if time_left < 30 else Color.WHITE)
	if msg_t > 0.0:
		draw_string(font, Vector2(0, 34), "PLUS DE COUP : MÉLANGE" if fr else "NO MOVE: SHUFFLED", HORIZONTAL_ALIGNMENT_CENTER, 960, 14, Color("ffdd55"))
	elif bad_t > 0.0:
		draw_string(font, Vector2(0, 34), "TUILE BLOQUÉE" if fr else "TILE IS BLOCKED", HORIZONTAL_ALIGNMENT_CENTER, 960, 14, Color("ff7766"))
