extends StyleBase
## Route pseudo-3D commune à OutRun, Hang-On et Enduro.
## z = distance le long de la route, x = position en travers (1 = demi-largeur de la route).

const PW := 960.0
const PH := 540.0
const SEG := 200.0
const RW := 2000.0
const CAM_H := 1400.0
const DEPTH := 0.84
const HORIZON := 235.0
const PZ := 1300.0
const DRAW := 150
const VMAX := 12000.0
const FORK_LEN := 240
const FORK_END := 3.5

var rng := RandomNumberGenerator.new()
var finished := false
var curve := PackedFloat32Array()
var hy := PackedFloat32Array()
var fork := PackedFloat32Array()
var ghost := {}
var deco := {}
var cars: Array = []
var pos := 0.0
var speed := 0.0
var x := 0.0
var side := 1.0
var steer := 0.0
var crash_t := 0.0
var bg_x := 0.0
var centrifugal := 0.3
var accel := VMAX / 4.0
var turn := 2.2
const ART := "res://assets/sprites/road3d/"
var fx := Fx.new()
var fog := 0.004
var fog_col := Color.WHITE

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

# --- construction ---

func add_section(enter: int, hold: int, leave: int, c: float, dy := 0.0) -> void:
	var y0 := hy[-1] if hy.size() else 0.0
	var n := enter + hold + leave
	for i in n:
		var k := 1.0
		if i < enter:
			k = float(i) / enter
			k *= k
		elif i >= enter + hold:
			k = 1.0 - smoothstep(0.0, 1.0, float(i - enter - hold) / leave)
		curve.append(c * k)
		hy.append(y0 + dy * SEG * smoothstep(0.0, 1.0, float(i + 1) / n))
		fork.append(0.0)

## Tronçon varié : ligne droite, virages, bosses.
func add_random(count: int, cmax: float, hills: float) -> void:
	var end := curve.size() + count
	var sgn := 1.0 if rng.randf() < 0.5 else -1.0
	while curve.size() < end:
		var left := end - curve.size()
		if left < 60:
			add_section(1, left - 2, 1, 0.0, -hy[-1] / SEG)
			return
		var n := mini(rng.randi_range(60, 150), left)
		var dy := clampf(rng.randf_range(-hills, hills), -20.0 - hy[-1] / SEG, 30.0 - hy[-1] / SEG)
		if rng.randf() < 0.25:
			add_section(n / 3, n / 3, n / 3, 0.0, dy)
		else:
			sgn = -sgn if rng.randf() < 0.7 else sgn
			add_section(n / 3, n / 3, n / 3, sgn * rng.randf_range(cmax * 0.35, cmax), dy)

func add_fork() -> void:
	for i in FORK_LEN:
		curve.append(0.0)
		hy.append(hy[-1])
		var k := float(i) / FORK_LEN
		fork.append(FORK_END * pow(k, 1.5) + 0.01)
	# la route non choisie continue de s'éloigner après la fourche
	for j in 130:
		ghost[curve.size() + j] = 2.0 * FORK_END + j * 0.04 + j * j * 0.002

func put(seg: int, off: float, kind: String) -> void:
	if not deco.has(seg):
		deco[seg] = []
	deco[seg].append([off, kind])

# --- état ---

func seg_at(z: float) -> int:
	return clampi(int(z / SEG), 0, curve.size() - 1)

func my_seg() -> int:
	return seg_at(pos + PZ)

## Écart au centre de la route (ou de la branche suivie).
func rel() -> float:
	var d := fork[my_seg()]
	return x - (signf(x) if x != 0.0 else 1.0) * d if d > 0.0 else x

## Avance d'une image. Renvoie vrai si la voiture vient de percuter quelque chose.
func drive(delta: float, dir: float, gas: bool, brake: bool, grip := 1.0) -> bool:
	Sfx.engine(speed / VMAX)
	if crash_t > 0.0:
		crash_t -= delta
		speed = move_toward(speed, 0.0, VMAX * delta)
		_advance(speed * delta)
		if crash_t <= 0.0:
			x -= rel()
			speed = 0.0
			steer = 0.0
		return false
	var pct := speed / VMAX
	steer = move_toward(steer, dir, 7.0 * grip * delta)
	x += steer * turn * maxf(pct, 0.3 if speed > 100.0 else 0.0) * delta
	x -= curve[my_seg()] * centrifugal * turn * pct * pct * delta
	if gas:
		speed += accel * (1.15 - pct) * delta * 1.6
	elif brake:
		speed -= VMAX * 0.9 * delta
	else:
		speed -= VMAX * 0.15 * delta
	if absf(rel()) > 1.05 and speed > VMAX * 0.25:
		speed -= VMAX * 0.7 * delta
	speed = clampf(speed, 0.0, VMAX)
	x = clampf(x, -FORK_END - 3.0, FORK_END + 3.0) if fork[my_seg()] > 0.0 else clampf(x, -2.4, 2.4)
	var before := my_seg()
	_advance(speed * delta)
	for s in range(before + 1, my_seg() + 1):
		for d in deco.get(s, []):
			if absf(d[0]) < 90.0 and solid(d[1]) and absf(x - d[0]) < 0.28:
				return true
	return false

func _advance(dz: float) -> void:
	var was := fork[my_seg()]
	pos += dz
	bg_x += curve[my_seg()] * dz * 0.012
	if was > 1.0 and fork[my_seg()] == 0.0:
		x -= signf(x) * FORK_END

## Première voiture touchée, ou null.
func hit_car(half := 0.25) -> Variant:
	for c in cars:
		var dz: float = c.z - pos - PZ
		if dz > -120.0 and dz < 260.0 and absf(car_x(c) - x) < half:
			return c
	return null

func car_x(c: Dictionary) -> float:
	var s := seg_at(c.z)
	if ghost.has(s) and c.side != side:
		return c.off - side * ghost[s]
	return c.off + c.side * fork[s]

func gas_key() -> bool:
	return Input.is_action_pressed("ui_up") or Input.is_action_pressed("ui_accept")

func solid(_kind: String) -> bool:
	return true

# --- dessin (du fond vers l'avant) ---

func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_primitive(PackedVector2Array([a, b, c, d]), PackedColorArray([col, col, col, col]), PackedVector2Array())

func _strip(x1: float, y1: float, w1: float, x2: float, y2: float, w2: float, col: Color) -> void:
	quad(Vector2(x1 - w1, y1), Vector2(x1 + w1, y1), Vector2(x2 + w2, y2), Vector2(x2 - w2, y2), col)

## Couleurs d'un segment : [herbe, bordure, route, ligne].
func seg_colors(_seg: int, _alt: bool) -> Array:
	return []

func draw_sprite(_kind: String, _p: Vector2, _s: float, _seg: int) -> void:
	pass

func draw_vehicle(_c: Dictionary, _p: Vector2, _s: float) -> void:
	pass

func draw_player(_p: Vector2, _s: float) -> void:
	pass

## Demi-distance de la mer à gauche de la route (0 = pas de mer).
func sea(_seg: int) -> float:
	return 0.0

func draw_road() -> void:
	var base := seg_at(pos)
	var frac := fposmod(pos, SEG) / SEG
	var here := my_seg()
	var hf := fposmod(pos + PZ, SEG) / SEG
	var cam_y := CAM_H + lerpf(hy[here], hy[mini(here + 1, hy.size() - 1)], hf)
	var count := mini(DRAW, curve.size() - 2 - base)
	var sx := PackedFloat32Array()
	var sy := PackedFloat32Array()
	var sc := PackedFloat32Array()
	var xa := 0.0
	var dx := -curve[base] * frac
	var fork_end := -1
	if fork[here] > 0.0:
		fork_end = here
		while fork_end < fork.size() and fork[fork_end] > 0.0:
			fork_end += 1
	var past := fork[base] > 0.0 and fork[here] == 0.0
	if fork[here] > 0.0:
		side = -1.0 if x < 0.0 else 1.0
	for n in count + 1:
		var i := base + n
		var scale := DEPTH / maxf(i * SEG - pos, 90.0)
		var shift := 0.0
		if fork_end >= 0 and i >= fork_end:
			shift = side * FORK_END
		elif past and fork[i] > 0.0:
			shift = -side * FORK_END
		sx.append(PW / 2 + scale * (xa + (shift - x) * RW) * PW / 2)
		sy.append(HORIZON + scale * (cam_y - hy[i]) * PH / 2)
		sc.append(scale * PW / 2)
		xa += dx
		dx += curve[i]
	var by_seg := {}
	for c in cars:
		var s := seg_at(c.z) - base
		if s >= 1 and s < count:
			if not by_seg.has(s):
				by_seg[s] = []
			by_seg[s].append(c)
	draw_rect(Rect2(0, minf(sy[count], HORIZON + 40) - 1, PW, PH), _fogged(seg_colors(base + count, false)[0], count))
	for n in range(count - 1, -1, -1):
		var i := base + n
		var y1 := sy[n]
		var y2 := sy[n + 1]
		if y2 < y1 and y2 < PH:
			_draw_seg(i, n, sx, y1, y2, sc)
		for d in deco.get(i, []):
			if n > 1:
				draw_sprite(d[1], Vector2(sx[n] + d[0] * RW * sc[n], y1), sc[n], i)
		if by_seg.has(n):
			by_seg[n].sort_custom(func(a, b): return a.z > b.z)
			for c in by_seg[n]:
				var k := fposmod(c.z, SEG) / SEG
				var s: float = DEPTH / (c.z - pos) * PW / 2
				if s < 2.0:
					draw_vehicle(c, Vector2(lerpf(sx[n] + car_x(c) * RW * sc[n], sx[n + 1] + car_x(c) * RW * sc[n + 1], k), lerpf(y1, y2, k)), s)
		if i == here:
			draw_player(Vector2(PW / 2, HORIZON + DEPTH / PZ * CAM_H * PH / 2), DEPTH / PZ * PW / 2)

func _fogged(c: Color, n: int) -> Color:
	return c.lerp(fog_col, 1.0 - exp(-fog * n)) if fog > 0.0 else c

func _draw_seg(i: int, n: int, sx: PackedFloat32Array, y1: float, y2: float, sc: PackedFloat32Array) -> void:
	var cols := seg_colors(i, (i / 3) % 2 == 0)
	var grass := _fogged(cols[0], n)
	var rumble := _fogged(cols[1], n)
	var road := _fogged(cols[2], n)
	draw_rect(Rect2(0, y2, PW, y1 - y2 + 1.0), grass)
	var w1 := RW * sc[n]
	var w2 := RW * sc[n + 1]
	var sd := sea(i)
	if sd > 0.0:
		var a := sx[n] - sd * w1
		var b := sx[n + 1] - sea(i + 1) * w2
		if a > 0.0 or b > 0.0:
			quad(Vector2(minf(0, a), y1), Vector2(a, y1), Vector2(b, y2), Vector2(minf(0, b), y2), _fogged(Color("2f9fd8") if i % 4 < 2 else Color("3aa9e0"), n))
			quad(Vector2(a, y1), Vector2(a + w1 * 0.25, y1), Vector2(b + w2 * 0.25, y2), Vector2(b, y2), _fogged(Color("f2fbff"), n))
	var c1 := _centres(i)
	var c2 := _centres(i + 1) if c1.size() == _centres(i + 1).size() else c1
	for k in c1.size():
		_strip(sx[n] + c1[k] * w1, y1 + 0.5, w1 * 1.1, sx[n + 1] + c2[k] * w2, y2, w2 * 1.1, rumble)
	for k in c1.size():
		_strip(sx[n] + c1[k] * w1, y1 + 0.5, w1, sx[n + 1] + c2[k] * w2, y2, w2, road)
	if (i / 3) % 2 == 0 and (fork[i] == 0.0 or fork[i] > 1.0):
		var line := _fogged(cols[3], n)
		for k in c1.size():
			for l in [-0.333, 0.333]:
				_strip(sx[n] + (c1[k] + l) * w1, y1, w1 * 0.015, sx[n + 1] + (c2[k] + l) * w2, y2, w2 * 0.015, line)

## Centres des routes d'un segment : [gauche, droite] à une fourche, sinon [0].
func _centres(i: int) -> Array:
	if fork[i] > 0.0:
		return [-fork[i], fork[i]]
	if ghost.has(i):
		return [0.0, ghost[i]] if side < 0.0 else [-ghost[i], 0.0]
	return [0.0]

## Image posée au sol, w = largeur en unités de route.
func spr(img: String, p: Vector2, w: float, s: float, mod := Color.WHITE) -> void:
	var u := w * s
	if u < 1.5 or p.x + u < 0 or p.x - u > PW:
		return
	var t := Sprites.tex(ART + img)
	draw_texture_rect(t, Rect2(p.x - u / 2, p.y - u * t.get_height() / t.get_width(), u, u * t.get_height() / t.get_width()), false, mod)

## Bande de décor lointain qui défile dans les virages.
func layer(img: String, y: float, h: float, factor: float, col: Color) -> void:
	var t := Sprites.tex(ART + img)
	var w := h * t.get_width() / t.get_height()
	var ox := -fposmod(bg_x * factor, w)
	while ox < PW:
		draw_texture_rect(t, Rect2(ox, y, w + 1.0, h), false, col)
		ox += w

func sky_gradient(top: Color, low: Color) -> void:
	for i in 24:
		draw_rect(Rect2(0, i * 12.0, PW, 13), top.lerp(low, i / 23.0))

func gate(p: Vector2, s: float, label: String, col: Color) -> void:
	var hw := RW * 1.25 * s
	var h := 1900.0 * s
	for k in [-1.0, 1.0]:
		spr("gate.svg", p + Vector2(k * hw, 0), 240.0, s)
	var r := Rect2(p.x - hw - 60 * s, p.y - h - 100 * s, hw * 2 + 120 * s, 520 * s)
	draw_rect(r.grow(18 * s), Color("1a1626"))
	draw_rect(r, col)
	draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.18)), col.lightened(0.3))
	var c := r.size.y * 0.16
	if c > 1.0:
		for i in int(r.size.x / c):
			draw_rect(Rect2(r.position.x + i * c, r.end.y - c * (1 + i % 2), c, c), Color.WHITE if i % 2 == 0 else Color("e8e8e8"))
	# le texte est dessiné à taille fixe puis réduit, pour ne pas créer une police par image
	var k := 300.0 * s / 32.0
	draw_set_transform(Vector2(p.x, r.position.y + r.size.y * 0.7) + fx.offset, 0.0, Vector2(k, k))
	draw_string(UiTheme.font(), Vector2(-400, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 800, 32, Color.WHITE)
	draw_set_transform(fx.offset)

## Poussière, fumée des pneus et étincelles à l'arrière du véhicule du joueur.
func trail(delta: float, dust: Color, w: float) -> void:
	fx.update(delta)
	if finished or crash_t > 0.0 or speed < 2500.0:
		return
	var y := HORIZON + DEPTH / PZ * CAM_H * PH / 2
	var side_x := w * (1.0 if fposmod(pos, 400.0) < 200.0 else -1.0)
	if absf(rel()) > 1.05:
		fx.puff(Vector2(PW / 2 + side_x, y), dust, 2)
	elif absf(steer) > 0.9 and speed > VMAX * 0.7 and absf(curve[my_seg()]) > 2.0:
		fx.puff(Vector2(PW / 2 + side_x, y), Color(1, 1, 1, 0.35), 1)

func txt(p: Vector2, s: String, size := 14, col := Color.WHITE, align := -1) -> void:
	UiTheme.text(self, p, s, size, col, align)

func hud(label: String, label_col: Color, kmh: float, ratio: float) -> void:
	draw_rect(Rect2(0, 0, PW, 44), Color(0.04, 0.04, 0.1, 0.55))
	txt(Vector2(16, 31), label, 18, label_col)
	txt(Vector2(PW - 16, 31), "%d km/h" % int(kmh), 18, Color.WHITE, 1)
	if ratio >= 0.0:
		UiTheme.bar(self, Rect2(280, 16, 400, 14), ratio, Color("ffd52e"))
