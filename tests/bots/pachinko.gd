extends BotBase
## Appuie puis relâche après la durée qui mène à la poche voulue, comme un habitué de la machine :
## il anticipe la poche qui bouge ou se ferme, corrige le vent, et vise les poches encore vides.
## Son doigt n'est pas parfait : chaque appui dure jusqu'à 4 images de trop ou de moins.

const SLIP := 4

var rng := RandomNumberGenerator.new()
var frames := -1              # images restantes avant de lâcher
var wait := 40                # il regarde la bille avant la suivante

func tick(f: int) -> void:
	if f == 0:
		rng.seed = hash(g.pins.size() * 1000 + g.target)
	if frames >= 0:
		frames -= 1
		hold("accept", frames > 0)
		if frames <= 0:
			frames = -1
			wait = 36
		return
	wait -= 1
	if wait > 0 or g.finished:
		return
	var q: Dictionary = g.pockets[g.big]
	if g.rules.aim == "fill":
		for p in g.pockets:
			if p.got < p.need:
				q = p
				break
	var main: bool = q == g.pockets[g.big]
	var t: float = g.flight(q.pos.y)
	var need := 0.5
	# la durée d'appui retarde le départ, qui change la durée voulue : trois passes suffisent
	for k in 3:
		var go: float = g.clock + need
		var v := 0.0
		var drift := 0.0
		for i in 20:
			v += g.wind_at(go + t * i / 20.0) * t / 20.0
			drift += v * t / 20.0
		var x: float = g.big_x(go + t) if main else q.pos.x
		need = clampf(((x - g.L - 10.0 - drift) / t - 10.0) / 440.0, 0.0, 1.0) * g.CHARGE
	if main and g.lit_at(g.clock + need + t) < 0.6:
		return
	frames = maxi(8, roundi(need * 60.0) + rng.randi_range(-SLIP, SLIP))
	hold("accept")
