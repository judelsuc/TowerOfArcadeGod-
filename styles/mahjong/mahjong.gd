extends StyleBase

const INFO := {
	"title": "Mahjong",
	"fr": "Clic : choisir deux tuiles assorties   Espace : indice (-10 s)",
	"en": "Click: pick two matching tiles   Space: hint (-10 s)",
	"goal_fr": "Retire les tuiles par paires avant la fin du temps.",
	"goal_en": "Remove the tiles in pairs before time runs out.",
}
const RULES := {
	"match": [["same", "", ""], ["ten", "paires qui font 10", "pairs that make 10"], ["number", "même chiffre, toutes familles", "same number, any suit"]],
	"open": [["side", "libre à gauche ou à droite", "free on its left or right"], ["top", "libre si rien n'est dessus", "free if nothing is on top"],
		["link", "relie par deux virages au plus", "link with two turns at most"]],
	"mode": [["pairs", "", ""], ["tray", "barquette de 5 places", "a tray with 5 slots"], ["gold", "sors les 4 tuiles d'or", "remove the 4 gold tiles"]],
	"faces": [["up", "", ""], ["hidden", "tuiles bloquées cachées", "blocked tiles are hidden"]],
	"extra": [["none", "", ""], ["clock", "chaque paire donne du temps", "every pair gives time"], ["bomb", "tuiles piégées", "ticking tiles"]],
}
## Sans étages ni ordre, la barquette n'a pas de sens.
const RULES_OUT := [{"open": "link", "mode": "tray"}]
const TRAY := 5
const FLAT := [[12, 12, 12, 12]]
const PAIR_TIME := 6.0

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
var rules: Dictionary = {}
var tray: Array = []  # faces mises de côté
var wire := PackedVector2Array()  # dernier lien tracé
var wire_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5151
	palette = data.params.get("palette", {})
	time_left = data.params.get("mj_time", 120.0) + 80.0
	rules = data.params.rules
	if rules.extra == "clock":
		time_left = 60.0
	var layout: Array = FLAT if rules.open == "link" else LAYOUTS[rng.randi_range(0, LAYOUTS.size() - 1)]
	for z in layout.size():
		var rows: Array = layout[z]
		for r in rows.size():
			for i in rows[r]:
				tiles.append({"x": i * 2 - rows[r] + 1, "y": r * 2 - rows.size() + 1, "z": z, "face": 0, "gold": false, "fuse": 0})
	total = tiles.size()
	_assign(_new_pairs(total / 2))
	if rules.mode == "gold":
		_place_gold()
	if rules.extra == "bomb":
		for k in 3:
			tiles[rng.randi_range(0, total - 1)].fuse = 7 + k * 5
	_refresh()

## Paires de faces selon la règle : [face, face].
func _new_pairs(n: int) -> Array:
	var out: Array = []
	if rules.match == "same":
		var types := range(34)
		while out.size() < n:
			var t: int = types.pop_at(rng.randi_range(0, types.size() - 1))
			out.append([t, t])
			out.append([t, t])
		out.resize(n)
		return out
	for k in n:
		var v := k % 9
		out.append([v + 9 * rng.randi_range(0, 2), (v if rules.match == "number" else 8 - v) + 9 * rng.randi_range(0, 2)])
	return out

## Deux faces vont-elles ensemble ?
func matches(a: int, b: int) -> bool:
	match rules.match:
		"ten":
			return a % 9 + b % 9 == 8
		"number":
			return a % 9 == b % 9
	return a == b

## Quatre tuiles d'or parmi les plus enfouies.
func _place_gold() -> void:
	var deep := range(tiles.size())
	deep.sort_custom(func(a: int, b: int) -> bool: return tiles[a].z * 100 + absi(tiles[a].x) + absi(tiles[a].y) * 2 < tiles[b].z * 100 + absi(tiles[b].x) + absi(tiles[b].y) * 2)
	for k in 4:
		tiles[deep.pop_at(rng.randi_range(0, 5))].gold = true

## Distribue les paires en retirant à l'envers des tuiles libres : il existe toujours une solution.
func _assign(pairs: Array) -> void:
	for attempt in 300:
		var left := range(tiles.size())
		var pool := pairs.duplicate()
		while not left.is_empty():
			var open := left.filter(func(i): return _is_free(i, left))
			if open.size() < 2:
				break
			var i: int = open.pop_at(rng.randi_range(0, open.size() - 1))
			if rules.open == "link":
				open = open.filter(func(j: int) -> bool: return not link(i, j, left).is_empty())
				if open.is_empty():
					continue
			var j: int = open[rng.randi_range(0, open.size() - 1)]
			var pair: Array = pool.pop_at(rng.randi_range(0, pool.size() - 1))
			tiles[i].face = pair[0]
			tiles[j].face = pair[1]
			left.erase(i)
			left.erase(j)
		if left.is_empty():
			return
	# Restes empilés, impossibles à séparer : on les remet à plat.
	for i in tiles.size():
		tiles[i].merge({"x": i % 10 * 2 - 9, "y": i / 10 * 2 - 1, "z": 0}, true)
	_assign(pairs)

## Chemin de i à j par les cases vides, deux virages au plus. Vide s'il n'y en a pas. Le tour du plateau est libre.
func link(i: int, j: int, among: Array) -> Array:
	var full := {}
	for k in among:
		full[Vector2i(tiles[k].x, tiles[k].y)] = true
	var from := Vector2i(tiles[i].x, tiles[i].y)
	var to := Vector2i(tiles[j].x, tiles[j].y)
	var ends := func(p: Vector2i) -> Array:  # cases atteintes en ligne droite
		var out := {p: true}
		for d: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var q := p + d
			while absi(q.x) <= 13 and absi(q.y) <= 5 and not full.has(q):
				out[q] = true
				q += d
		return out.keys()
	var clear := func(a: Vector2i, b: Vector2i) -> bool:
		var d := (b - a).sign() * 2
		var q := a + d
		while q != b:
			if full.has(q):
				return false
			q += d
		return true
	var near_to: Array = ends.call(to)
	for a: Vector2i in ends.call(from):
		for b: Vector2i in near_to:
			if (a.x == b.x or a.y == b.y) and (a == b or clear.call(a, b)) and (a != to and b != from or a == to and b == to):
				return [from, a, b, to]
	if (from.x == to.x or from.y == to.y) and clear.call(from, to):
		return [from, from, to, to]
	return []

func can_pair(a: int, b: int) -> bool:
	if a == b or not free[a] or not free[b] or not matches(tiles[a].face, tiles[b].face):
		return false
	return rules.open != "link" or not link(a, b, range(tiles.size())).is_empty()

func _is_free(i: int, among: Array) -> bool:
	var a: Dictionary = tiles[i]
	var l := false
	var r := false
	if rules.open == "link":
		for d: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			if not among.any(func(j: int) -> bool: return tiles[j].x == a.x + d.x and tiles[j].y == a.y + d.y):
				return true
		return false
	for j in among:
		var b: Dictionary = tiles[j]
		if j == i or absi(b.y - a.y) >= 2:
			continue
		if b.z == a.z + 1 and absi(b.x - a.x) < 2:
			return false
		if b.z == a.z:
			l = l or b.x == a.x - 2
			r = r or b.x == a.x + 2
	return rules.open == "top" or not (l and r)

func is_free(i: int) -> bool:
	return free[i]

func _refresh() -> void:
	var all := range(tiles.size())
	free = all.map(func(i): return _is_free(i, all))
	order = all
	order.sort_custom(func(a, b): return [tiles[a].z, -tiles[a].x, tiles[a].y] < [tiles[b].z, -tiles[b].x, tiles[b].y])

## Une paire jouable. Avec la barquette, une seule tuile suffit si sa sœur y attend déjà.
func find_pair() -> Array:
	var open := range(tiles.size()).filter(is_free)
	for i in open:
		if tray.any(func(f: int) -> bool: return matches(f, tiles[i].face)):
			return [i]
	for i in open:
		for j in open:
			if j > i and can_pair(i, j):
				return [i, j]
	return []

func tile_pos(t: Dictionary) -> Vector2:
	return Vector2(466 + (t.x - 1) * TW / 2 + t.z * LIFT, (300 if rules.mode != "tray" else 268) + (t.y - 1) * TH / 2 - t.z * LIFT)

func _process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	bad_t = maxf(0.0, bad_t - delta)
	msg_t = maxf(0.0, msg_t - delta)
	hint_t = maxf(0.0, hint_t - delta)
	wire_t = maxf(0.0, wire_t - delta)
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
	elif rules.mode == "tray":
		_to_tray(hit)
	elif selected >= 0 and can_pair(selected, hit):
		Sfx.play("chip")
		if rules.open == "link":
			wire.clear()
			for p: Vector2i in link(selected, hit, range(tiles.size())):
				wire.append(tile_pos({"x": p.x, "y": p.y, "z": 0}) + Vector2(TW, TH) / 2)
			wire_t = 0.5
		_remove([selected, hit])
	else:
		Sfx.play("tap")
		selected = -1 if hit == selected else hit

## Met une tuile de côté. Deux tuiles assorties s'en vont ; barquette pleine, c'est perdu.
func _to_tray(i: int) -> void:
	var face: int = tiles[i].face
	for k in tray.size():
		if matches(tray[k], face):
			tray.remove_at(k)
			Sfx.play("chip")
			_remove([i])
			return
	Sfx.play("card_place")
	tray.append(face)
	_take([i])
	if tray.size() >= TRAY:
		finished = true
		fx.shake(8.0)
		level_lost.emit()

func _take(which: Array) -> void:
	which.sort()
	which.reverse()
	for i in which:
		gone.append({"tile": tiles[i], "t": 0.0})
		fx.burst(tile_pos(tiles[i]) + Vector2(TW, TH) / 2, Color("ffd76a"), 10, 260, 5)
		tiles.remove_at(i)
	_refresh()
	selected = -1
	hint_t = 0.0

func golds() -> int:
	return tiles.filter(func(t: Dictionary) -> bool: return t.gold).size()

## Une paire s'en va : temps gagné, mèches qui brûlent, victoire ou mélange.
func _remove(which: Array) -> void:
	var at := tile_pos(tiles[which[-1]]) + Vector2(TW / 2, 10)
	_take(which)
	fx.popup(at, "+10", Color("ffe66b"), 20)
	GameManager.add_score(10)
	if rules.extra == "clock":
		time_left += PAIR_TIME
		fx.popup(Vector2(850, 70), "+%d s" % PAIR_TIME, Color("8df59a"), 16)
	for t in tiles:
		if t.fuse > 0:
			t.fuse -= 1
			if t.fuse == 0:
				fx.boom(tile_pos(t) + Vector2(TW, TH) / 2, 2.0)
				fx.shake(10.0)
				fx.popup(tile_pos(t) + Vector2(TW / 2, 0), "-30 s", Color("ff7a6a"), 22)
				time_left = maxf(1.0, time_left - 30.0)
	if tiles.is_empty() or (rules.mode == "gold" and golds() == 0):
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif find_pair().is_empty() and tray.is_empty():
		msg_t = 2.0
		var faces: Array = tiles.map(func(t): return t.face)
		var pairs: Array = []
		while not faces.is_empty():
			var a: int = faces.pop_back()
			for k in faces.size():
				if matches(a, faces[k]):
					pairs.append([a, faces.pop_at(k)])
					break
		_assign(pairs)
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
	if face < 0:  # dos de tuile
		Art.panel(self, Rect2(p + Vector2(6, 6), Vector2(TW - 12, TH - 12)), Color("1b6a48"), Color("0f4a30"), 6, 2, 0)
		for k in 3:
			draw_arc(mid, 8.0 + k * 8.0, 0, TAU, 24, Color("3f9a70"), 2.0)
		return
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

func _draw_tray() -> void:
	Art.panel(self, Rect2(330, 472, 300, 62), Color("2a0c10f0"), Color("e0a83c"), 12, 3)
	for k in TRAY:
		var at := Vector2(342 + k * 57, 478)
		Art.panel(self, Rect2(at, Vector2(44, 50)), Color(0, 0, 0, 0.4), Color("e0a83c80") if k < TRAY - 1 else Color("ff5a4a"), 6, 2, 0)
		if k < tray.size():
			draw_set_transform(at + Vector2(2, 0), 0.0, Vector2(0.58, 0.56))
			_tile(Vector2.ZERO, tray[k], false, Color("b3a57c"))
			draw_set_transform(Vector2.ZERO)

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
		var t: Dictionary = tiles[i]
		if t.gold:
			edge = Color("ffc21a") if i != selected else edge
			width = 5.0
			Art.glow(self, tile_pos(t) + Vector2(TW, TH) / 2, 66 + 6 * sin(clock * 4.0), Color(1, 0.8, 0.1, 0.9))
		var hide: bool = rules.faces == "hidden" and not is_free(i)
		_tile(tile_pos(t) - Vector2(0, 5 if i == selected else 0), -1 if hide else t.face, not is_free(i), edge, width)
		if t.gold:
			draw_circle(tile_pos(t) + Vector2(TW - 13, 13), 7, Color("ffc21a"))
		if t.fuse > 0:
			var c := tile_pos(t) + Vector2(TW - 17, TH - 17)
			Art.ball(self, c, 15, Color("3a3040"))
			Art.glow(self, c + Vector2(9, -14), 8 + 3 * sin(clock * 18.0), Color(1, 0.7, 0.2))
			UiTheme.text(self, c + Vector2(0, 6), str(t.fuse), 12, Color("ff8a7a") if t.fuse < 4 else Color.WHITE, 0)
	if wire_t > 0.0:
		draw_polyline(wire, Color(1, 0.95, 0.4, wire_t * 2.0), 7.0, true)
	if rules.mode == "tray":
		_draw_tray()
	for g in gone:
		_tile(tile_pos(g.tile) - Vector2(0, g.t * 160), g.tile.face, false, Color("44ff88"), 4.0)
	_lantern(Vector2(52, 62), 0.7)
	_lantern(Vector2(908, 62), 0.7)
	Art.panel(self, Rect2(16, 4, 260, 38), Color("4a1016e8"), Color("e0a83c"), 10, 2, 4)
	UiTheme.text(self, Vector2(30, 31), ("%s %d/4" % ["OR" if fr else "GOLD", 4 - golds()]) if rules.mode == "gold" else "%s %d/%d" % ["PAIRES" if fr else "PAIRS", (total - tiles.size() - tray.size()) / 2, total / 2], 16)
	Art.panel(self, Rect2(752, 4, 192, 38), Color("4a1016e8"), Color("e0a83c"), 10, 2, 4)
	UiTheme.text(self, Vector2(930, 31), "%s %d" % ["TEMPS" if fr else "TIME", ceili(maxf(0.0, time_left))], 16, Color("ff9a80") if time_left < 30 else Color.WHITE, 1)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(510, 30), "PLUS DE COUP : MÉLANGE" if fr else "NO MOVE: SHUFFLED", 14, Color("ffee66"), 0)
	elif bad_t > 0.0:
		UiTheme.text(self, Vector2(510, 30), "TUILE BLOQUÉE" if fr else "TILE IS BLOCKED", 14, Color("fff0a0"), 0)
	fx.draw(self)
