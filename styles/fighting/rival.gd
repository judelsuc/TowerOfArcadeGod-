extends RefCounted
## Cerveau d'un adversaire de duel : il répète en boucle ses phrases, chacune étant une liste de gestes [nom, valeur] :
## far d (s'approcher à d), away d (s'éloigner), tell t (annonce « ! »), punch / kick / cast / grab, wait t, block t, back t,
## hop (sauter par-dessus), leap (sauter vers), rush (charger), fake t (annonce sans coup), tired t (essoufflé : coups doublés), copy (rejoue ton dernier coup).
## Trop de coups de suite : il se dégage en garde, puis reprend à la phrase suivante.

const MAX_ROW := 3

var me                      # Fighter
var foe                     # Fighter
var steps: Array = []
var i := 0
var t := 0.0
var fresh := true
var dir := 0.0
var jump := false
var speed := 150.0
var walk := 150.0
var row := 0
var row_t := 0.0
var panic := 0.0
var flee_cd := 0.0           # acculé et frappé : il saute par-dessus toi pour se dégager
var shell := false           # garde dès qu'il n'attaque pas
var memory: Array = []       # coups du joueur, pour « copy »
var lo := 80.0               # il ne recule pas au-delà
var hi := 880.0

func setup(who, other, phrases: Array, rng: RandomNumberGenerator, pace: float) -> void:
	me = who
	foe = other
	walk = pace
	speed = pace
	var order: Array = range(phrases.size())
	for k in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var kept: int = order[k]
		order[k] = order[j]
		order[j] = kept
	steps.clear()
	for k in order:
		steps.append_array(phrases[k])
	restart()

func restart() -> void:
	i = 0
	fresh = true
	panic = 0.0
	row = 0
	dir = 0.0

func step_name() -> String:
	return "panic" if panic > 0.0 else steps[i][0]

func telling() -> bool:
	return panic <= 0.0 and not fresh and steps[i][0] in ["tell", "fake"]

func tired() -> bool:
	return panic <= 0.0 and not fresh and steps[i][0] == "tired"

## Prochain coup de la phrase : "" si aucun avant le prochain souffle.
func coming() -> String:
	for k in range(i, steps.size()):
		if steps[k][0] in ["punch", "kick", "cast", "grab", "copy"]:
			return steps[k][0]
		if steps[k][0] in ["tired", "fake"]:
			return ""
	return ""

func on_hit() -> void:
	row_t = 1.1
	if tired():
		return
	row += 1
	if steps[i][0] == "tell":
		fresh = true
	if row >= MAX_ROW:
		row = 0
		panic = 0.6
		_skip()

func _skip() -> void:
	for k in range(1, steps.size()):
		var j := (i + k) % steps.size()
		if steps[j][0] in ["far", "away"]:
			i = j
			break
	fresh = true

func _next() -> void:
	i = (i + 1) % steps.size()
	fresh = true
	speed = walk

func think(delta: float) -> void:
	jump = false
	row_t -= delta
	flee_cd -= delta
	if row_t <= 0.0:
		row = 0
	me.hold_guard = false
	if me.stun > 0.0 or me.ragdoll:
		dir = 0.0
		return
	if me.move != "":
		dir = 0.0
		return
	if not me.grounded():
		return
	var to: float = foe.feet.x - me.feet.x
	var toward := 1.0 if to >= 0.0 else -1.0
	if row > 0 and flee_cd <= 0.0 and not _room(-toward * 2.0) and absf(to) < 130.0:
		flee_cd = 3.0
		_skip()
		_hop(toward, 110.0)
		return
	if panic > 0.0:
		panic -= delta
		dir = -toward if _room(-toward) else 0.0
		me.hold_guard = true
		return
	var what: String = steps[i][0]
	if fresh:
		fresh = false
		t = steps[i][1] if steps[i].size() > 1 else 0.0
		if what == "tell" or what == "fake":
			Sfx.play("ok", 1.7)
		elif what == "away" or what == "back":
			t = 1.0 if what == "away" else t
	t -= delta
	dir = 0.0
	me.hold_guard = what == "block" or (shell and not what in ["tell", "tired", "punch", "kick", "cast", "grab"])
	match what:
		"far":
			if absf(to) <= steps[i][1]:
				_next()
			else:
				dir = toward
		"away":
			if absf(to) >= steps[i][1] or t <= 0.0 or not _room(-toward):
				_next()
			else:
				dir = -toward
		"back":
			if t <= 0.0 or not _room(-toward):
				_next()
			else:
				dir = -toward
		"rush":
			speed = 430.0
			dir = toward
			if absf(to) < 92.0:
				_next()
		"hop", "leap":
			_hop(toward, 100.0 if what == "hop" else -60.0)
			i = (i + 1) % steps.size()
			fresh = true
		"punch", "kick", "cast", "grab":
			me.strike(what)
			_next()
		"copy":
			me.strike(memory[int(steps[i][1]) % memory.size()] if not memory.is_empty() else "kick")
			_next()
		_:
			if t <= 0.0:
				_next()

func _hop(toward: float, past: float) -> void:
	var goal := clampf(foe.feet.x + toward * past, lo, hi)
	speed = clampf(absf(goal - me.feet.x) / (0.76 / me.fall), 40.0, 460.0)
	dir = signf(goal - me.feet.x)
	jump = true

func _room(d: float) -> bool:
	var x: float = me.feet.x + d * 20.0
	return x > lo and x < hi

func remember(m: String) -> void:
	memory.push_front(m)
	if memory.size() > 3:
		memory.pop_back()
