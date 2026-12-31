class_name Fx
extends RefCounted
## Petits effets communs. Dans un jeu :
##   var fx := Fx.new()
##   fx.burst(pos, Color.ORANGE)          éclats       fx.popup(pos, "+100")   texte qui monte
##   fx.ring(pos, Color.WHITE)            onde         fx.shake(6.0)           secousse
##   fx.boom(pos)                         explosion    fx.puff(pos)            poussière
##   dans _process : fx.update(delta)     dans _draw, en dernier : fx.draw(self)
##   secousse : décaler le dessin du décor de fx.offset
## Les explosions, gains « +… », secousses et éclats font aussi leur bruit (voir Sfx.auto).
## Aucun effet sur le jeu : son hasard est à part.

var offset := Vector2.ZERO
var mute := false     # pour les jeux qui font leur propre musique
var _parts: Array = []
var _texts: Array = []
var _rings: Array = []
var _shake := 0.0
var _boom := 0.0      # demandes de son de cette image
var _gain := false
var _jolt := 0.0
var _pop := false
var _rng := RandomNumberGenerator.new()

func burst(pos: Vector2, color: Color, n := 14, speed := 220.0, size := 4.0, gravity := 420.0) -> void:
	_pop = _pop or n >= 8
	for i in n:
		_parts.append({"p": pos, "v": Vector2.from_angle(_rng.randf() * TAU) * speed * _rng.randf_range(0.3, 1.0), "g": gravity,
			"c": color.lightened(_rng.randf() * 0.4), "s": size * _rng.randf_range(0.6, 1.3), "t": 0.0, "d": _rng.randf_range(0.3, 0.7), "grow": 0.0})

func puff(pos: Vector2, color := Color(1, 1, 1, 0.5), n := 5) -> void:
	for i in n:
		_parts.append({"p": pos + Vector2(_rng.randf_range(-8, 8), 0), "v": Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, -5)), "g": 0.0,
			"c": color, "s": _rng.randf_range(3, 6), "t": 0.0, "d": _rng.randf_range(0.3, 0.5), "grow": 14.0})

func boom(pos: Vector2, size := 1.0) -> void:
	_boom = maxf(_boom, size)
	burst(pos, Color("ff9a2e"), int(16 * size), 260.0 * size, 6.0 * size, 100.0)
	burst(pos, Color("ffe36b"), int(10 * size), 160.0 * size, 5.0 * size, 0.0)
	puff(pos, Color(0.35, 0.33, 0.35, 0.6), int(8 * size))
	ring(pos, Color("fff2c0"), 46.0 * size)

func ring(pos: Vector2, color: Color, radius := 40.0) -> void:
	_rings.append({"p": pos, "c": color, "r": radius, "t": 0.0})

func popup(pos: Vector2, text: String, color := Color("ffe66b"), size := 14) -> void:
	_gain = _gain or text.begins_with("+")
	_texts.append({"p": pos, "s": text, "c": color, "z": size, "t": 0.0})

func shake(amount := 6.0) -> void:
	_shake = maxf(_shake, amount)
	_jolt = maxf(_jolt, amount)

func _sounds() -> void:
	if mute:
		pass
	elif _boom > 0.0:
		Sfx.auto("boom", _boom)
	elif _gain:
		Sfx.auto("coin")
	elif _jolt > 0.0:
		Sfx.auto("shake", _jolt)
	elif _pop:
		Sfx.auto("pop")
	_boom = 0.0
	_gain = false
	_jolt = 0.0
	_pop = false

func update(delta: float) -> void:
	_sounds()
	for q in _parts:
		q.t += delta
		q.v.y += q.g * delta
		q.p += q.v * delta
		q.s += q.grow * delta
	_parts = _parts.filter(func(q: Dictionary) -> bool: return q.t < q.d)
	for r in _rings:
		r.t += delta
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r.t < 0.35)
	for t in _texts:
		t.t += delta
	_texts = _texts.filter(func(t: Dictionary) -> bool: return t.t < 0.9)
	_shake = move_toward(_shake, 0.0, delta * 24.0)
	offset = Vector2(_rng.randf_range(-_shake, _shake), _rng.randf_range(-_shake, _shake)) if _shake > 0.0 else Vector2.ZERO

## shift : décalage de caméra du jeu, si les positions données sont dans le monde.
func draw(c: CanvasItem, shift := Vector2.ZERO) -> void:
	for q in _parts:
		var col: Color = q.c
		col.a *= 1.0 - q.t / q.d
		c.draw_circle(q.p + shift, q.s * (1.0 if q.grow > 0.0 else 1.0 - 0.5 * q.t / q.d), col)
	for r in _rings:
		var k: float = r.t / 0.35
		var col: Color = r.c
		col.a *= 1.0 - k
		c.draw_arc(r.p + shift, r.r * k + 2.0, 0, TAU, 32, col, 5.0 * (1.0 - k) + 1.0, true)
	for t in _texts:
		var col: Color = t.c
		col.a = clampf((0.9 - t.t) * 3.0, 0.0, 1.0)
		UiTheme.text(c, t.p + shift + Vector2(0, -36.0 * t.t), t.s, t.z, col, 0)
