class_name IsoLand
extends StyleBase
## Terrain isométrique en cases aux coins de hauteur libre, avec des corps qui roulent dessus.
## Partagé par Spindizzy et Marble Madness. x descend vers la droite de l'écran, y vers la gauche, z monte.

const PW := 960.0
const PH := 540.0
const HW := 34.0
const HH := 17.0
const UZ := 24.0
const G := 26.0

var rng := RandomNumberGenerator.new()
var fx := Fx.new()
var time := 0.0
var finished := false
var cells := {}
var order: Array = []
var cam := Vector2.ZERO
## couleurs par type : [case claire, case foncée, face droite, face gauche]
var skins := {}
var ink := Color("1a1626")
var abyss := Color("1a1440")
var deep := 5.0
var bodies: Array = []

## Case dont les quatre coins ont une hauteur : arrière, droite, avant, gauche.
func put(x: int, y: int, h: Array, kind := "a") -> void:
	cells[Vector2i(x, y)] = {"h": h, "k": kind, "top": maxf(maxf(h[0], h[1]), maxf(h[2], h[3]))}

func flat(x: int, y: int, z: float, kind := "a") -> void:
	put(x, y, [z, z, z, z], kind)

func finish_land() -> void:
	order = cells.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x + a.y < b.x + b.y or a.x + a.y == b.x + b.y and a.x < b.x)

func cell_at(p: Vector2) -> Variant:
	return cells.get(Vector2i(int(floorf(p.x)), int(floorf(p.y))))

func height(p: Vector2) -> float:
	var c: Variant = cell_at(p)
	if c == null:
		return -INF
	var u := p.x - floorf(p.x)
	var w := p.y - floorf(p.y)
	var h: Array = c.h
	return lerpf(lerpf(h[0], h[1], u), lerpf(h[3], h[2], u), w)

func grad(p: Vector2) -> Vector2:
	var c: Variant = cell_at(p)
	if c == null:
		return Vector2.ZERO
	var u := p.x - floorf(p.x)
	var w := p.y - floorf(p.y)
	var h: Array = c.h
	return Vector2(lerpf(h[1] - h[0], h[2] - h[3], w), lerpf(h[3] - h[0], h[2] - h[1], u))

func body(p: Vector2, r := 0.3) -> Dictionary:
	var b := {"p": p, "z": height(p), "v": Vector2.ZERO, "vz": 0.0, "air": false, "r": r, "drop": 0.0, "basis": Basis(), "bump": 0.0, "landed": 0.0}
	bodies.append(b)
	return b

## Avance un corps. acc en cases/s² ; drag = freinage. landed > 0 l'image où il retombe (hauteur de chute).
func roll(b: Dictionary, acc: Vector2, drag: float, delta: float) -> void:
	b.landed = 0.0
	b.bump = 0.0
	if not b.air:
		acc -= grad(b.p) * 11.0
	else:
		acc *= 0.35
	b.v = (b.v + acc * delta) * exp(-(drag if not b.air else 0.1) * delta)
	for axis in 2:
		var step := Vector2.ZERO
		step[axis] = b.v[axis] * delta
		var to: Vector2 = b.p + step
		var probe := to
		probe[axis] += signf(step[axis]) * b.r
		var h := height(probe)
		if h > b.z + 0.42 and step[axis] != 0.0:
			b.bump = maxf(b.bump, absf(b.v[axis]))
			b.v[axis] *= -0.45
		else:
			b.p = to
	var g := height(b.p)
	if b.air:
		b.vz -= G * delta
		b.z += b.vz * delta
		if g > -INF and b.z <= g and b.z > g - 1.2:
			b.landed = maxf(0.01, b.drop - g)
			b.z = g
			b.vz = 0.0
			b.air = false
	elif g < b.z - 0.22:
		b.air = true
		b.drop = b.z
		b.vz = 0.0
	else:
		b.z = g
	var d: Vector2 = b.v * delta / b.r
	if d.length() > 0.0001:
		# axe de roulement dans le repère écran (x à droite, y en bas, z vers l'œil)
		var s := Vector2(d.x - d.y, (d.x + d.y) * 0.7)
		b.basis = (Basis(Vector3(-s.y, s.x, 0).normalized(), s.length() * 0.8) * b.basis).orthonormalized()

func to_iso(dir: Vector2) -> Vector2:
	return Vector2(dir.x + dir.y, dir.y - dir.x).limit_length(1.0) if dir != Vector2.ZERO else Vector2.ZERO

func input_iso() -> Vector2:
	return to_iso(Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")))

func scr(p: Vector2, z: float) -> Vector2:
	return Vector2((p.x - p.y) * HW, (p.x + p.y) * HH - z * UZ) - cam

func follow(p: Vector2, z: float, delta: float, ahead := Vector2.ZERO) -> void:
	var want := Vector2((p.x - p.y) * HW, (p.x + p.y) * HH - z * UZ) + ahead - Vector2(PW / 2, PH / 2 + 10)
	cam = want if time < 0.1 else cam.lerp(want, 1.0 - exp(-5.0 * delta))

# ---------------------------------------------------------------- dessin

## Rang d'affichage d'un objet : juste avant la première case devant lui qui le dépasse.
func _slot(p: Vector2, z: float, slots: Dictionary, e: Variant) -> void:
	var o := Vector2i(int(floorf(p.x)), int(floorf(p.y)))
	for d in range(1, 11):
		for i in range(d + 1):
			if absi(i - (d - i)) > 1:
				continue
			var q := o + Vector2i(i, d - i)
			var c: Variant = cells.get(q)
			if c != null and c.top > z + 0.3 and (c.top - z) * UZ > (d - 1) * HH:
				if not slots.has(q):
					slots[q] = []
				slots[q].append(e)
				return
	if not slots.has(null):
		slots[null] = []
	slots[null].append(e)

## things : [position, hauteur, fonction de dessin] ; appelée avec la position écran.
func draw_land(things: Array) -> void:
	var slots := {}
	things.sort_custom(func(a, b): return a[0].x + a[0].y < b[0].x + b[0].y)
	for t in things:
		_slot(t[0], t[1], slots, t)
	for q in order:
		var at := scr(Vector2(q), cells[q].top)
		var seen: bool = at.x > -60.0 and at.x < PW + 60.0 and at.y > -60.0 and at.y < PH + 80.0
		if slots.has(q):
			for t in slots[q]:
				t[2].call(scr(t[0], t[1]))
		if seen:
			_draw_cell(q, cells[q])
	for t in slots.get(null, []):
		t[2].call(scr(t[0], t[1]))

func _draw_cell(q: Vector2i, c: Dictionary) -> void:
	var h: Array = c.h
	var a := scr(Vector2(q), h[0])
	var b := scr(Vector2(q) + Vector2(1, 0), h[1])
	var d := scr(Vector2(q) + Vector2(1, 1), h[2])
	var e := scr(Vector2(q) + Vector2(0, 1), h[3])
	var sk: Array = skins[c.k]
	_side(d, b, cells.get(q + Vector2i(1, 0)), h[2], h[1], 3, 0, sk[2])
	_side(e, d, cells.get(q + Vector2i(0, 1)), h[3], h[2], 0, 1, sk[3])
	var col: Color = sk[(q.x + q.y) & 1]
	var tilt: float = (h[0] + h[1] - h[2] - h[3]) * 0.05 - (h[1] + h[2] - h[0] - h[3]) * 0.09
	col = col.lightened(tilt) if tilt > 0.0 else col.darkened(-tilt)
	draw_primitive(PackedVector2Array([a, b, d, e]), PackedColorArray([col.lightened(0.05), col, col.darkened(0.03), col]), PackedVector2Array())
	var thin := col.darkened(0.14)
	draw_line(a, b, thin, 1.5)
	draw_line(a, e, thin, 1.5)
	_edge(b, d, cells.get(q + Vector2i(1, 0)), h[1], h[2], 0, 3)
	_edge(e, d, cells.get(q + Vector2i(0, 1)), h[3], h[2], 0, 1)
	_edge(a, b, cells.get(q + Vector2i(0, -1)), h[0], h[1], 3, 2)
	_edge(a, e, cells.get(q + Vector2i(-1, 0)), h[0], h[3], 1, 2)

## Trait noir au bord d'une marche ou du vide.
func _edge(a: Vector2, b: Vector2, n: Variant, za: float, zb: float, ia: int, ib: int) -> void:
	if n == null or absf(n.h[ia] - za) > 0.05 or absf(n.h[ib] - zb) > 0.05:
		draw_line(a, b, ink, 3.0, true)

func _side(a: Vector2, b: Vector2, n: Variant, za: float, zb: float, ia: int, ib: int, col: Color) -> void:
	var da := deep
	var db := deep
	if n != null:
		da = za - n.h[ia]
		db = zb - n.h[ib]
		if da <= 0.02 and db <= 0.02:
			return
		da = maxf(da, 0.0)
		db = maxf(db, 0.0)
	var low := abyss if n == null else col.darkened(0.2)
	var pa := a + Vector2(0, da * UZ)
	var pb := b + Vector2(0, db * UZ)
	draw_primitive(PackedVector2Array([a, b, pb, pa]), PackedColorArray([col, col, low, low]), PackedVector2Array())
	var i := 1
	while i * UZ < maxf(da, db) * UZ - 2.0:
		var k := 1.0 - i / (deep + 0.01) if n == null else 1.0
		draw_line(a + Vector2(0, minf(i, da) * UZ), b + Vector2(0, minf(i, db) * UZ), Color(col.lightened(0.16), k * 0.8), 2.0)
		i += 1

func shadow(at: Vector2, r: float, a := 0.3) -> void:
	draw_set_transform(at + fx.offset, 0.0, Vector2(1, 0.5))
	draw_circle(Vector2.ZERO, r, Color(0, 0, 0, a))
	draw_set_transform(fx.offset)

const SPOTS: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
	Vector3(0.58, 0.58, 0.58), Vector3(-0.58, 0.58, 0.58), Vector3(0.58, -0.58, 0.58), Vector3(-0.58, -0.58, 0.58), Vector3(0.58, 0.58, -0.58), Vector3(-0.58, 0.58, -0.58), Vector3(0.58, -0.58, -0.58), Vector3(-0.58, -0.58, -0.58)]

## Bille qui roule vraiment : des pastilles tournent sur la sphère. at = point de contact au sol.
func draw_ball(at: Vector2, r: float, basis: Basis, col: Color, dot: Color) -> void:
	var c := at + Vector2(0, -r * 0.86)
	draw_circle(c, r + 2.5, ink)
	draw_circle(c, r, col)
	for s in SPOTS:
		var q: Vector3 = basis * s
		if q.z > 0.12:
			var o := Vector2(q.x, q.y)
			var out := o.angle() if o.length() > 0.01 else 0.0
			draw_set_transform(c + o * r * 0.86 + fx.offset, out, Vector2(maxf(0.25, q.z), 1.0))
			draw_circle(Vector2.ZERO, r * 0.24, dot)
	draw_set_transform(c + fx.offset)
	draw_arc(Vector2(0, 0), r * 0.82, 0.15, 1.75, 14, Color(0, 0, 0, 0.22), r * 0.32, true)
	draw_circle(Vector2(-r * 0.36, -r * 0.42), r * 0.25, Color(1, 1, 1, 0.85))
	draw_circle(Vector2(-r * 0.02, -r * 0.62), r * 0.1, Color(1, 1, 1, 0.7))
	draw_set_transform(fx.offset)
