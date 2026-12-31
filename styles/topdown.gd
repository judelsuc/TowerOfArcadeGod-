extends StyleBase
## Base des jeux vus de dessus : carte de cases, salles reliées, glissement le long des murs, champ de distances, carte réduite.

const Kit := preload("res://styles/kit.gd")
const DIRS4 := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const VIEW := Vector2(960, 540)

enum {FLOOR, WALL, GATE}

var rng := RandomNumberGenerator.new()
var finished := false
var cs := 48.0  # taille d'une case
var w := 0
var h := 0
var grid: Array = []
var rooms: Array = []  # {rect, links: [indices], seen}
var room_cols := 1
var gates: Array[Vector2i] = []
var cam := Vector2.ZERO
var flow := {}
var flow_from := Vector2i(-1, -1)
var anim_t := 0.0
var fx := Fx.new()

func cell(c: Vector2i) -> int:
	return grid[c.y][c.x] if c.x >= 0 and c.y >= 0 and c.x < w and c.y < h else WALL

func solid(c: Vector2i) -> bool:
	return cell(c) != FLOOR

func cell_at(p: Vector2) -> Vector2i:
	return Vector2i((p / cs).floor())

func center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * cs

## Salles rw x rh en damier nx x ny, séparées par un mur, portes de deux cases. Tout est relié ;
## extra est la chance d'ouvrir un passage en plus de l'arbre.
func make_rooms(nx: int, ny: int, rw: int, rh: int, extra: float) -> void:
	room_cols = nx
	w = nx * (rw + 1) + 1
	h = ny * (rh + 1) + 1
	for y in h:
		var row: Array = []
		for x in w:
			row.append(WALL if x % (rw + 1) == 0 or y % (rh + 1) == 0 else FLOOR)
		grid.append(row)
	for y in ny:
		for x in nx:
			rooms.append({"rect": Rect2i(x * (rw + 1) + 1, y * (rh + 1) + 1, rw, rh), "links": [], "seen": false})
	var stack := [rng.randi_range(0, rooms.size() - 1)]
	var done := {stack[0]: true}
	while stack:
		var r: int = stack.back()
		var next := _neighbours(r, nx, ny).filter(func(o): return not done.has(o))
		if next.is_empty():
			stack.pop_back()
			continue
		var o: int = next[rng.randi_range(0, next.size() - 1)]
		_open(r, o)
		done[o] = true
		stack.append(o)
	for r in rooms.size():
		for o in _neighbours(r, nx, ny):
			if o > r and not o in rooms[r].links and rng.randf() < extra:
				_open(r, o)

func _neighbours(r: int, nx: int, ny: int) -> Array:
	var out := []
	if r % nx > 0: out.append(r - 1)
	if r % nx < nx - 1: out.append(r + 1)
	if r >= nx: out.append(r - nx)
	if r < nx * (ny - 1): out.append(r + nx)
	return out

## Cases de la porte entre deux salles voisines.
func door_cells(a: int, b: int) -> Array[Vector2i]:
	return rooms[mini(a, b)].get("door%d" % maxi(a, b), [] as Array[Vector2i])

func _open(a: int, b: int) -> void:
	var lo := mini(a, b)
	var hi := maxi(a, b)
	var r: Rect2i = rooms[lo].rect
	var out: Array[Vector2i] = []
	if hi == lo + 1:
		var y := rng.randi_range(r.position.y + 1, r.end.y - 3)
		out = [Vector2i(r.end.x, y), Vector2i(r.end.x, y + 1)]
	else:
		var x := rng.randi_range(r.position.x + 1, r.end.x - 3)
		out = [Vector2i(x, r.end.y), Vector2i(x + 1, r.end.y)]
	for c in out:
		grid[c.y][c.x] = FLOOR
	rooms[lo]["door%d" % hi] = out
	rooms[a].links.append(b)
	rooms[b].links.append(a)

## Ferme toutes les portes d'une salle par une grille.
func lock_room(r: int) -> void:
	for o in rooms[r].links:
		for c in door_cells(r, o):
			grid[c.y][c.x] = GATE
			gates.append(c)

func room_of(c: Vector2i) -> int:
	for i in rooms.size():
		if rooms[i].rect.has_point(c):
			return i
	return -1

func room_center(r: int) -> Vector2i:
	return rooms[r].rect.get_center()

## Nombre de salles à traverser depuis from.
func room_steps(from: int, without := -1) -> Dictionary:
	var dist := {from: 0}
	var todo := [from]
	while todo:
		var r: int = todo.pop_front()
		for o in rooms[r].links:
			if not dist.has(o) and o != without:
				dist[o] = dist[r] + 1
				todo.append(o)
	return dist

## Case libre au hasard dans une salle, loin des murs si possible.
func spot(r: int, taken: Dictionary, margin := 1) -> Vector2i:
	var q: Rect2i = rooms[r].rect.grow(-margin)
	for i in 200:
		var c := Vector2i(rng.randi_range(q.position.x, q.end.x - 1), rng.randi_range(q.position.y, q.end.y - 1))
		if cell(c) == FLOOR and not taken.has(c):
			taken[c] = true
			return c
	return room_center(r)

func _hits(p: Vector2, r: float) -> bool:
	for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		if solid(cell_at(p + o)):
			return true
	return false

## Déplacement avec glissement le long des murs. r : demi-largeur du corps.
func slide(p: Vector2, motion: Vector2, r: float) -> Vector2:
	var out := p
	if not _hits(out + Vector2(motion.x, 0), r):
		out.x += motion.x
	elif motion.y == 0.0:
		out.y += _nudge(out, Vector2(signf(motion.x), 0), r) * absf(motion.x)
	if not _hits(out + Vector2(0, motion.y), r):
		out.y += motion.y
	elif motion.x == 0.0:
		out.x += _nudge(out, Vector2(0, signf(motion.y)), r) * absf(motion.y)
	return out

## Aide à passer un angle : décale doucement vers l'ouverture la plus proche.
func _nudge(p: Vector2, dir: Vector2, r: float) -> float:
	var side := Vector2(absf(dir.y), absf(dir.x))
	for s in [1.0, -1.0]:
		var q: Vector2 = p + side * s * r * 1.2
		if not _hits(q, r) and not _hits(q + dir * 4.0, r):
			return s
	return 0.0

func sight(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / (cs * 0.3)) + 1
	for i in range(1, n):
		if solid(cell_at(a.lerp(b, float(i) / n))):
			return false
	return true

## Distances (en cases) jusqu'au joueur, recalculées quand il change de case.
func update_flow(p: Vector2, limit := 16) -> void:
	var c := cell_at(p)
	if c == flow_from:
		return
	flow_from = c
	flow = field(c, limit)

func field(c: Vector2i, limit := 999) -> Dictionary:
	var out := {c: 0}
	var todo: Array[Vector2i] = [c]
	var i := 0
	while i < todo.size():
		var q := todo[i]
		i += 1
		if out[q] >= limit:
			continue
		for d: Vector2i in DIRS4:
			if not out.has(q + d) and not solid(q + d):
				out[q + d] = out[q] + 1
				todo.append(q + d)
	return out

## Direction vers la source d'un champ de distances, ZERO si inaccessible.
func descend(p: Vector2, dist: Dictionary) -> Vector2:
	var c := cell_at(p)
	if not dist.has(c):
		return Vector2.ZERO
	var best: int = dist[c]
	var to := c
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := c + Vector2i(x, y)
			if dist.get(n, 9999) < best and not solid(c + Vector2i(x, 0)) and not solid(c + Vector2i(0, y)):
				best = dist[n]
				to = n
	return p.direction_to(center(to))

func input_dir() -> Vector2:
	var v := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	return v.normalized() if v.length() > 0.25 else Vector2.ZERO

func follow(p: Vector2, delta := 0.0) -> void:
	var size := Vector2(w, h) * cs
	var to := (p - VIEW / 2.0).clamp(Vector2.ZERO, (size - VIEW).max(Vector2.ZERO))
	if size.x < VIEW.x: to.x = (size.x - VIEW.x) / 2.0
	if size.y < VIEW.y: to.y = (size.y - VIEW.y) / 2.0
	cam = to if delta == 0.0 else cam.lerp(to, 1.0 - exp(-9.0 * delta))

func see_room(p: Vector2) -> void:
	var r := room_of(cell_at(p))
	if r >= 0:
		rooms[r].seen = true

## Repère du monde pour les dessins qui suivent ; sprite et héros gardent ce repère.
func world_origin() -> Vector2:
	return (fx.offset - cam).round()

func visible_cells() -> Rect2i:
	var a := cell_at(cam) - Vector2i.ONE
	var b := cell_at(cam + VIEW) + Vector2i(2, 2)
	return Rect2i(a, b - a)

## Carte réduite des salles vues, marks : [[case, couleur], ...].
func draw_minimap(corner: Vector2, k: float, marks: Array) -> void:
	draw_rect(Rect2(corner - Vector2(5, 5), Vector2(w, h) * k + Vector2(10, 10)), Color(0.03, 0.03, 0.08, 0.72))
	for i in rooms.size():
		if not rooms[i].seen:
			continue
		var r: Rect2i = rooms[i].rect
		draw_rect(Rect2(corner + Vector2(r.position) * k, Vector2(r.size) * k), Color(0.75, 0.8, 0.95, 0.45))
		for o in rooms[i].links:
			for c in door_cells(i, o):
				draw_rect(Rect2(corner + Vector2(c) * k, Vector2(k, k)), Color("ffb84d") if cell(c) == GATE else Color(0.75, 0.8, 0.95, 0.45))
	for m in marks:
		draw_circle(corner + (Vector2(m[0]) + Vector2(0.5, 0.5)) * k, 3.0, m[1])

## Fait avancer un poursuivant : tout droit s'il voit le joueur, sinon par le champ de distances ; pack évite l'empilement.
func chase(m: Dictionary, target: Vector2, step: float, radius: float, stop: float, pack: Array) -> void:
	var d: Vector2 = target - (m.pos as Vector2)
	var dir := d.normalized() if d.length() < cs * 1.2 or (d.length() < cs * 5.0 and sight(m.pos, target)) else descend(m.pos, flow)
	var push := Vector2.ZERO
	for o in pack:
		var e: Vector2 = m.pos - o.pos
		if o != m and e.length() < radius * 2.0:
			push += e.normalized() if e != Vector2.ZERO else Vector2.RIGHT
	if d.length() <= stop:
		dir = Vector2.ZERO
	m.pos = slide(m.pos, (dir + push * 0.6).limit_length(1.0) * step, radius)
	if absf(d.x) > 6.0:
		m.left = d.x < 0

## Écarte un monstre après un choc.
func shove(m: Dictionary, from: Vector2, dist: float, radius: float) -> void:
	var away: Vector2 = from.direction_to(m.pos)
	if away == Vector2.ZERO:
		away = Vector2.RIGHT
	for i in 5:
		m.pos = slide(m.pos, away * dist / 5.0, radius)

## Visée qui s'accroche à la cible la plus proche dans un petit cône devant le héros.
func aim(from: Vector2, face: Vector2, targets: Array, reach := 420.0, cone := 0.42) -> Vector2:
	var best := reach
	var out := face
	for p: Vector2 in targets:
		var d := p - from
		if d.length() < best and absf(face.angle_to(d)) < cone and sight(from, p):
			best = d.length()
			out = d.normalized()
	return out

## Murs lisses avec bord lumineux et ombre portée au sol. Appeler après le sol.
func draw_smooth_walls(top: Color, edge: Color, front: Color) -> void:
	var v := visible_cells()
	for pass_i in 2:
		for y in range(v.position.y, v.end.y):
			for x in range(v.position.x, v.end.x):
				var c := Vector2i(x, y)
				if cell(c) != WALL:
					continue
				var r := Rect2(Vector2(c) * cs, Vector2(cs, cs))
				if pass_i == 0:
					draw_rect(Rect2(r.position + Vector2(7, 10), r.size), Color(0, 0, 0, 0.28))
					continue
				draw_rect(r, top)
				if cell(c + Vector2i.DOWN) != WALL:
					draw_rect(Rect2(r.position + Vector2(0, cs * 0.62), Vector2(cs, cs * 0.38)), front)
				for d in DIRS4:
					if cell(c + d) != WALL:
						var y0 := cs * 0.62 if d == Vector2i.DOWN else (cs - 4.0 if d.y > 0 else 0.0)
						if d.y != 0:
							draw_rect(Rect2(r.position + Vector2(0, y0), Vector2(cs, 4)), edge)
						else:
							var tall := cs * 0.62 + 4.0 if cell(c + Vector2i.DOWN) != WALL else cs
							draw_rect(Rect2(r.position + Vector2(cs - 4.0 if d.x > 0 else 0.0, 0), Vector2(4, tall)), edge)

## Obscurité lissée d'une case à l'autre. lights : [[position, rayon, force], ...]. À dessiner dans le repère du monde.
func draw_darkness(lights: Array, dark: Color) -> void:
	var v := visible_cells()
	var near := lights.filter(func(l): return Rect2(cam, VIEW).grow(l[1]).has_point(l[0]))
	var level: Array = []
	for y in range(v.position.y, v.end.y + 1):
		var row := PackedColorArray()
		for x in range(v.position.x, v.end.x + 1):
			var p := Vector2(x, y) * cs
			var a := 0.0
			for l in near:
				a += l[2] * smoothstep(1.0, 0.15, p.distance_to(l[0]) / l[1])
			row.append(Color(dark, dark.a * (1.0 - minf(a, 1.0))))
		level.append(row)
	for y in v.size.y:
		for x in v.size.x:
			var p := Vector2(v.position + Vector2i(x, y)) * cs
			draw_polygon([p, p + Vector2(cs, 0), p + Vector2(cs, cs), p + Vector2(0, cs)], [level[y][x], level[y][x + 1], level[y + 1][x + 1], level[y + 1][x]])
