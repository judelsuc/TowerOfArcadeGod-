extends StyleBase
## Plongée au trésor (Scuba Diver, Treasure Diver) : descendre, ramasser, remonter les trésors à la barque.
## Tout tient dans l'oxygène : il baisse sous l'eau, une morsure en vole, la surface et les grosses bulles en rendent.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/diving/%s.png"
const INFO := {
	"title": "Palmes et Trésors",
	"title_en": "Flippers and Treasure",
	"fr": "Flèches : nager   Espace : harpon (ou propulseur)",
	"en": "Arrows: swim   Space: harpoon (or thruster)",
	"goal_fr": "Rapporte tout à la barque. Surveille l'oxygène.",
	"goal_en": "Bring everything to the boat. Watch your oxygen.",
}
const RULES := {
	"cargo": [["three", "", ""], ["heavy", "trésors lourds, un par un", "heavy loot, one at a time"], ["turtles", "bébés tortues à escorter", "escort baby turtles"], ["clams", "les huîtres pincent : attends", "oysters snap: wait"]],
	"gear": [["harpoon", "", ""], ["apnea", "apnée : peu d'air, beaucoup de bulles", "little air, lots of bubbles"], ["bubbles", "pas d'air en surface", "no air at the surface"], ["jet", "Espace : fonce et assomme, sans harpon", "Space: ram them, no harpoon"]],
	"sea": [["calm", "", ""], ["stream", "courants", "currents"], ["dark", "eaux noires", "dark waters"]],
	"danger": [["mix", "", ""], ["greedy", "requins attirés par le butin", "sharks smell loot"], ["mines", "mines", "mines"], ["swarm", "méduses en nuée", "jellyfish swarm"]],
}
const JET_COST := 5.0
const CLAM := 4.4                 # une huître : ouverte 2,8 s, fermée 1,6 s
const MINE := 92.0                # rayon d'explosion
const PW := 960.0
const PH := 540.0
const SEA := 130.0
const BED := 1110.0
const SPEED := 235.0
const BAG := 3
const BREATH := 40.0              # secondes d'air

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var clock := 0.0
var pos := Vector2(480, SEA + 30)
var vel := Vector2.ZERO
var aim := Vector2.RIGHT
var angle := 0.0
var air := 100.0
var hurt := 0.0
var shot: Dictionary = {}         # {p, d, left}
var reload := 0.0
var ledges: Array = []            # Rect2
var loot: Array = []              # {p, kind}
var bag: Array = []
var brought := 0
var goal := 5
var time_left := 120.0
var sharks: Array = []            # {p, dir, home, away, v}
var jellies: Array = []           # {p, home, ph, gone}
var vents: Array = []             # x
var bubbles: Array = []           # {p, r}
var vent_t := 0.0
var school: Array = []
var decor: Array = []
var cam := 0.0
var rules: Dictionary = {}
var bag_max := BAG
var breath := BREATH
var jet := 0.0
var mines: Array = []             # {p, ph}
var trail: Array = []             # anciennes positions, pour les tortues
var flow := 0.0
var night: GradientTexture2D

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1212
	palette = data.params.get("palette", {})
	goal = int(data.params.get("dv_target", 5))
	time_left = data.params.get("dv_time", 120.0)
	rules = data.params.rules
	if rules.cargo == "heavy":
		bag_max = 1
		goal = maxi(3, goal - 2)
	elif rules.cargo == "turtles":
		bag_max = 4
	if rules.gear == "apnea":
		breath = 21.0
	var right := rng.randf() < 0.5
	for i in 4:
		var w := 64.0 * rng.randi_range(3, 4)
		ledges.append(Rect2(PW - w if right else 0.0, 370.0 + i * 180.0 + rng.randf_range(-20, 20), w, 64))
		right = not right
	var spots: Array = []
	for l in ledges:
		spots.append(Vector2(l.position.x + l.size.x * 0.3, l.position.y - 16))
		spots.append(Vector2(l.position.x + l.size.x * 0.72, l.position.y - 16))
	for i in 5:
		spots.append(Vector2(110 + i * 185 + rng.randf_range(-40, 40), BED - 16))
	for i in goal + 1:
		var k := rng.randi_range(0, spots.size() - 1)
		loot.append({"p": spots[k], "kind": 3 if rules.cargo == "turtles" else 1 if rules.cargo == "clams" else rng.randi_range(0, 2), "ph": rng.randf() * CLAM})
		spots.remove_at(k)
	for i in 1 + goal / 3:
		var y := 480.0 + i * 220.0 + rng.randf_range(-30, 30)
		sharks.append({"p": Vector2(rng.randf_range(200, 760), y), "dir": 1.0 if rng.randf() < 0.5 else -1.0, "home": y, "away": 0.0, "v": Vector2.ZERO})
	for i in 10 if rules.danger == "swarm" else 5:
		var p := Vector2(rng.randf_range(120, 840), 330.0 + i * (80.0 if rules.danger == "swarm" else 160.0))
		jellies.append({"p": p, "home": p, "ph": rng.randf() * TAU, "gone": 0.0})
	vents = [rng.randf_range(330, 440), rng.randf_range(520, 630)]
	if rules.gear in ["apnea", "bubbles"]:
		vents += [rng.randf_range(150, 260), rng.randf_range(700, 810)]
	if rules.danger == "mines":
		jellies.clear()
		for tries in 200:
			var p := Vector2(rng.randf_range(90, PW - 90), rng.randf_range(290, BED - 90))
			if mines.size() < 10 and not ledges.any(func(l): return l.grow(62).has_point(p)) and not mines.any(func(m): return m.p.distance_to(p) < 150.0) and not loot.any(func(t): return t.p.distance_to(p) < 110.0):
				mines.append({"p": p, "ph": rng.randf() * TAU})
	var names := ["blue", "orange", "pink", "green", "red"]
	for i in 16:
		school.append({"n": names[rng.randi_range(0, 4)], "p": Vector2(rng.randf() * PW, rng.randf_range(220, BED - 60)), "v": rng.randf_range(20, 60) * (1.0 if rng.randf() < 0.5 else -1.0), "k": rng.randf_range(0.45, 0.8)})
	var plants := ["weed_green_a", "weed_green_b", "weed_green_c", "weed_pink_a", "weed_pink_c", "weed_orange_a", "weed_orange_b", "weed_grass_a", "weed_grass_b", "rock_a", "rock_b"]
	for i in 21:
		decor.append({"n": plants[rng.randi_range(0, 10)], "p": Vector2(i * 48.0 + rng.randf_range(-12, 12), BED + 10), "k": rng.randf_range(0.8, 1.4)})
	for l in ledges:
		for i in 3:
			decor.append({"n": plants[rng.randi_range(0, 10)], "p": Vector2(l.position.x + l.size.x * (0.1 + 0.4 * i) + rng.randf_range(-9, 9), l.position.y + 10), "k": rng.randf_range(0.6, 0.95)})

func at_boat() -> bool:
	return pos.y < SEA + 60.0 and absf(pos.x - 480.0) < 130.0

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	clock += delta
	cam = lerpf(cam, clampf(pos.y - 250.0, 0.0, BED + 60.0 - PH), 1.0 - exp(-5.0 * delta))
	for f in school:
		f.p.x = fposmod(f.p.x + f.v * delta + 60.0, PW + 120.0) - 60.0
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end(false)
		return
	_move(delta)
	_breathe(delta)
	_harpoon(delta)
	_enemies(delta)
	if finished:
		return
	for t in loot.duplicate():
		if rules.cargo == "clams" and pos.distance_to(t.p) < 44.0 and not clam_open(t):
			if clam_left(t) > CLAM - 1.9 - 0.25 and hurt <= 0.0:
				Snd.play(self, "click", 0.7)
				_bite(12.0, pos - t.p)
			continue
		if bag.size() < bag_max and pos.distance_to(t.p) < 44.0:
			loot.erase(t)
			bag.append(t.kind)
			Snd.play(self, "coin")
			GameManager.add_score(15)
			fx.burst(t.p, Color("ffe36b"), 14, 200.0, 4.0, 100.0)
			fx.popup(t.p + Vector2(0, -20), "%d/%d" % [bag.size(), bag_max], Color("ffe66b"), 18)
	if at_boat() and not bag.is_empty():
		brought += bag.size()
		GameManager.add_score(bag.size() * 30)
		fx.popup(Vector2(480, SEA - 60), "+%d" % bag.size(), Color("ffe66b"), 30)
		fx.burst(Vector2(480, SEA - 20), Color("ffd23b"), 26, 280.0, 5.0)
		Snd.play(self, "coin", 1.3)
		bag.clear()
		if brought >= goal:
			_end(true)

## Ouverte ou fermée ? (et depuis combien de temps elle est dans son cycle)
func clam_left(t: Dictionary) -> float:
	return fmod(clock + t.ph, CLAM)

func clam_open(t: Dictionary) -> bool:
	return clam_left(t) < 2.0

func _mines(delta: float) -> void:
	for m in mines.duplicate():
		m.ph += delta
		if pos.distance_to(m.p) < 44.0:
			_blow(m)
			if finished:
				return

## Une mine saute et entraîne ses voisines.
func _blow(m: Dictionary) -> void:
	if not m in mines:
		return
	mines.erase(m)
	GameManager.add_score(5)
	fx.boom(m.p, 1.3)
	fx.shake(10.0)
	if pos.distance_to(m.p) < MINE:
		_bite(24.0, pos - m.p)
	for s in sharks:
		if s.p.distance_to(m.p) < MINE * 1.4:
			s.away = 11.0
	for o in mines.duplicate():
		if o.p.distance_to(m.p) < MINE * 1.7:
			_blow(o)

func _move(delta: float) -> void:
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")).limit_length(1.0)
	jet = maxf(0.0, jet - delta)
	if jet <= 0.0:
		vel = vel.move_toward(dir * SPEED * (0.66 if rules.cargo == "heavy" and bag else 1.0), 700.0 * delta)
	if dir != Vector2.ZERO:
		aim = dir.normalized()
		if dir.x != 0.0:
			man.facing = 1 if dir.x > 0.0 else -1
	var next := pos + vel * delta
	if rules.sea == "stream":
		# Le courant change de sens à chaque étage et se renverse lentement.
		flow = sin(clock * 0.45) * 95.0 * (1.0 if int((pos.y - SEA) / 180.0) % 2 == 0 else -1.0)
		if pos.y > SEA + 90.0:
			next.x += flow * delta
	next.x = clampf(next.x, 24.0, PW - 24.0)
	next.y = clampf(next.y, SEA + 20.0, BED - 20.0)
	for l in ledges:
		var r: Rect2 = l.grow(18.0)
		if r.has_point(next):
			if not r.has_point(Vector2(pos.x, next.y)):
				next.x = pos.x
				vel.x = 0.0
			elif not r.has_point(Vector2(next.x, pos.y)):
				next.y = pos.y
				vel.y = 0.0
			else:
				next = pos
	pos = next
	if rules.cargo == "turtles" and (trail.is_empty() or pos.distance_to(trail[0]) > 6.0):
		trail.push_front(pos)
		trail.resize(mini(trail.size(), 40))
	var want := 0.25 * man.facing if dir == Vector2.ZERO else atan2(aim.x, -aim.y)
	angle = lerp_angle(angle, want, 1.0 - exp(-8.0 * delta))
	var beat := fmod(clock * (3.2 if dir != Vector2.ZERO else 1.2), 1.0) < 0.5
	var pose := StickMan.IDLE.duplicate()
	pose[3] = 0.9 if beat else 2.2
	pose[4] = 0.3
	pose[5] = -2.3 if beat else -2.8
	pose[7] = 2.7 if beat else 3.4
	pose[8] = 0.25
	pose[9] = -2.8 if beat else -3.5
	pose[10] = 0.25
	if man.target != pose:
		man.set_pose(pose)

func _breathe(delta: float) -> void:
	hurt = maxf(0.0, hurt - delta)
	if pos.y < SEA + 34.0 and rules.gear == "bubbles":
		air -= 50.0 / breath * delta
	elif pos.y < SEA + 34.0:
		air = minf(100.0, air + 90.0 * delta)
	else:
		var before := air
		air -= 100.0 / breath * delta
		if air < 25.0 and int(before / 4.0) != int(air / 4.0):
			Snd.play(self, "tick", 1.4)
		if fmod(clock, 0.9) < delta:
			bubbles.append({"p": pos + Vector2(0, -20), "r": 4.0})
	vent_t -= delta
	if vent_t <= 0.0:
		vent_t = 1.7 if rules.gear == "harpoon" or rules.gear == "jet" else 1.2
		for x in vents:
			bubbles.append({"p": Vector2(x, BED - 10), "r": 17.0})
	for b in bubbles.duplicate():
		b.p += Vector2(sin(clock * 3.0 + b.p.y * 0.03) * 16.0, -70.0) * delta
		if b.r > 10.0 and b.p.distance_to(pos) < 46.0:
			air = minf(100.0, air + 16.0)
			fx.ring(b.p, Color("bfeaff"), 40.0)
			fx.popup(b.p, "+O2", Color("bfeaff"), 14)
			Snd.play(self, "good", 1.2)
			bubbles.erase(b)
		elif b.p.y < SEA + 8.0:
			bubbles.erase(b)
	if air <= 0.0:
		_end(false)

func _harpoon(delta: float) -> void:
	reload = maxf(0.0, reload - delta)
	if rules.gear == "jet":
		if Input.is_action_just_pressed("ui_accept") and reload <= 0.0:
			reload = 0.9
			jet = 0.28
			vel = aim * 640.0
			air -= JET_COST
			Snd.play(self, "swish", 0.8)
			for i in 6:
				bubbles.append({"p": pos - aim * 20.0 + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12)), "r": 5.0})
		return
	if Input.is_action_just_pressed("ui_accept") and reload <= 0.0 and shot.is_empty():
		shot = {"p": pos + aim * 24.0, "d": aim, "left": 330.0}
		reload = 0.55
		Snd.play(self, "swish", 1.3)
	if shot.is_empty():
		return
	shot.p += shot.d * 620.0 * delta
	shot.left -= 620.0 * delta
	for s in sharks:
		if s.away <= 0.0 and absf(shot.p.x - s.p.x) < 70.0 and absf(shot.p.y - s.p.y) < 34.0:
			s.away = 11.0
			GameManager.add_score(20)
			fx.burst(shot.p, Color("ff6a6a"), 14, 200.0, 4.0, 0.0)
			fx.popup(s.p, "Touché !" if SaveSystem.lang == "fr" else "Hit!", Color.WHITE, 18)
			fx.shake(4.0)
			Snd.play(self, "hit")
			shot = {}
			return
	for m in mines:
		if shot.p.distance_to(m.p) < 34.0:
			shot = {}
			_blow(m)
			return
	for j in jellies:
		if j.gone <= 0.0 and shot.p.distance_to(j.p) < 32.0:
			j.gone = 12.0
			GameManager.add_score(5)
			fx.burst(j.p, Color("ff9af0"), 18, 220.0, 5.0, 0.0)
			Snd.play(self, "splash", 1.5)
			shot = {}
			return
	if shot.left <= 0.0 or ledges.any(func(l: Rect2) -> bool: return l.has_point(shot.p)):
		shot = {}

func _enemies(delta: float) -> void:
	for s in sharks:
		if s.away > 0.0:
			s.away -= delta
			s.p.x += s.dir * 330.0 * delta
			if s.away <= 0.0:
				s.p = Vector2(-120.0 if pos.x > 480.0 else PW + 120.0, s.home)
				s.dir = 1.0 if s.p.x < 0.0 else -1.0
			continue
		var to: Vector2 = pos - s.p
		var hunt: bool = to.length() < smell() and pos.y > SEA + 130.0 and hurt <= 0.0
		if hunt:
			s.v = s.v.move_toward(to.normalized() * (150.0 if rules.danger != "greedy" else 120.0 + 22.0 * bag.size()), 220.0 * delta)
			if absf(s.v.x) > 20.0:
				s.dir = signf(s.v.x)
		else:
			s.v = s.v.move_toward(Vector2(s.dir * 85.0, clampf(s.home - s.p.y, -40, 40)), 200.0 * delta)
			if s.p.x < 90.0:
				s.dir = 1.0
			elif s.p.x > PW - 90.0:
				s.dir = -1.0
		s.p += s.v * delta
		if absf(to.x) < 62.0 and absf(to.y) < 34.0:
			if jet > 0.0:
				s.away = 11.0
				_rammed(s.p)
			elif hurt <= 0.0:
				s.away = 4.0   # repu : il s'éloigne un moment
				_bite(26.0, to)
	_mines(delta)
	for j in jellies:
		if j.gone > 0.0:
			j.gone -= delta
			continue
		if rules.danger == "swarm":
			j.home.y -= 34.0 * delta
			if j.home.y < SEA + 110.0:
				j.home = Vector2(rng.randf_range(100, PW - 100), BED + 40.0)
		j.p = j.home + Vector2(sin(clock * 0.5 + j.ph) * 60.0, sin(clock * 0.9 + j.ph) * 46.0)
		if pos.distance_to(j.p) < 40.0 and jet > 0.0:
			j.gone = 12.0
			_rammed(j.p)
		elif pos.distance_to(j.p) < 40.0:
			_bite(14.0, pos - j.p)

## Percuté en plein jet : c'est l'autre qui fuit.
func _rammed(at: Vector2) -> void:
	jet = maxf(jet, 0.12)
	hurt = maxf(hurt, 0.5)
	GameManager.add_score(20)
	fx.burst(at, Color("ffe36b"), 16, 240.0, 5.0, 0.0)
	fx.popup(at, "BAM !" if SaveSystem.lang == "fr" else "BAM!", Color.WHITE, 22)
	fx.shake(6.0)
	Snd.play(self, "hit")

## Distance à laquelle un requin te repère.
func smell() -> float:
	return 190.0 + 190.0 * bag.size() / maxf(1.0, bag_max) * 1.6 if rules.danger == "greedy" else 270.0

func _bite(cost: float, away: Vector2) -> void:
	if hurt > 0.0:
		return
	hurt = 1.6
	air -= cost
	if rules.cargo == "turtles" and bag:
		# Une tortue effrayée lâche la file et attend là.
		bag.pop_back()
		loot.append({"p": Vector2(clampf(pos.x, 60, PW - 60), clampf(pos.y, SEA + 120, BED - 20)) - away.normalized() * 70.0, "kind": 3, "ph": 0.0})
	vel = away.normalized() * 330.0
	fx.shake(9.0)
	fx.burst(pos, Color("ff5a5a"), 16, 220.0, 5.0, 0.0)
	fx.popup(pos + Vector2(0, -40), "-%d O2" % int(cost), Color("ff8a7a"), 20)
	Snd.play(self, "hurt")

func _end(won: bool) -> void:
	finished = true
	if won:
		GameManager.add_score(120 + int(air * 0.5))
		level_won.emit()
	else:
		air = maxf(air, 0.0)
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _img(n: String, c: Vector2, k := 1.0, flip := false, rot := 0.0, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	draw_set_transform(c, rot, Vector2(-k if flip else k, k))
	draw_texture(t, -t.get_size() / 2, mul)
	draw_set_transform(Vector2.ZERO)

func _weed(n: String, foot: Vector2, k: float, sway: float, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	var s := t.get_size() * k
	draw_polygon(PackedVector2Array([foot + Vector2(-s.x / 2 + sway, -s.y), foot + Vector2(s.x / 2 + sway, -s.y), foot + Vector2(s.x / 2, 0), foot + Vector2(-s.x / 2, 0)]),
		PackedColorArray([mul, mul, mul, mul]), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), t)

func _draw() -> void:
	var g := Vector2(0, -cam) + fx.offset
	_draw_water(g)
	for f in school:
		_img(f.n, f.p + g + Vector2(0, sin(clock * 2.0 + f.p.x * 0.02) * 6.0), f.k, f.v < 0.0, 0.0, Color(0.62, 0.8, 0.95, 0.9))
	for l in ledges:
		_draw_ledge(l, g)
	for d in decor:
		_weed(d.n, d.p + g, d.k, 0.0 if d.n.begins_with("rock") else sin(clock * 1.4 + d.p.x) * 7.0)
	_draw_bed(g)
	for m in mines:
		_draw_mine(m, g)
	if rules.sea == "stream":
		for i in 46:
			var y := SEA + 100.0 + fmod(i * 137.0, BED - SEA - 130.0)
			var way := sin(clock * 0.45) * (1.0 if int((y - SEA) / 180.0) % 2 == 0 else -1.0)
			var x := fposmod(i * 211.0 + clock * 120.0 * signf(way), PW + 80.0) - 40.0
			draw_line(Vector2(x, y) + g, Vector2(x - 46.0 * way, y) + g, Color(0.85, 0.97, 1, 0.6 * absf(way)), 2.5, true)
	for t in loot:
		if rules.cargo == "clams":
			_draw_clam(t, g)
			continue
		Deco.glow(self, t.p + g, 38.0 + sin(clock * 4.0) * 5.0, Color(1, 0.9, 0.4, 0.55))
		_draw_loot(t.kind, t.p + g + Vector2(0, -2), 1.0)
	for b in bubbles:
		if b.r > 10.0:
			draw_circle(b.p + g, b.r, Color(0.75, 0.93, 1.0, 0.3))
			draw_arc(b.p + g, b.r, 0, TAU, 24, Color(0.9, 0.98, 1.0, 0.9), 2.5, true)
			draw_circle(b.p + g + Vector2(-6, -6), 4.0, Color(1, 1, 1, 0.8))
		else:
			_img("bubble", b.p + g, 0.5)
	for j in jellies:
		if j.gone <= 0.0:
			_draw_jelly(j.p + g, j.ph)
	for s in sharks:
		_draw_shark(s, g)
	if not shot.is_empty():
		var p: Vector2 = shot.p + g
		draw_line(pos + g, p - shot.d * 24.0, Color(1, 1, 1, 0.6), 1.5)
		draw_line(p - shot.d * 26.0, p, Deco.INK, 6.0)
		draw_line(p - shot.d * 26.0, p, Color("dfe7ee"), 3.0)
		var n: Vector2 = shot.d.orthogonal()
		Deco.shape(self, PackedVector2Array([p + shot.d * 12.0, p + n * 7.0, p - n * 7.0]), Color("ffb03a"), Deco.INK, 2.0)
	if rules.sea == "dark":
		_draw_dark(g)
	_draw_diver(g)
	_draw_surface(g)
	fx.draw(self, Vector2(0, -cam))
	_draw_hud()

func _draw_water(g: Vector2) -> void:
	# la mer s'assombrit avec la profondeur
	var cols := [Color("58c8e0"), Color("2b95cc"), Color("1c62a6"), Color("173f7c"), Color("122a58")]
	for i in 4:
		Deco.grad(self, Rect2(-20, SEA + i * 260.0 + g.y, 1000, 261), cols[i], cols[i + 1])
	for i in 7:
		var x := -20.0 + i * 170.0 + sin(clock * 0.4 + i) * 26.0
		draw_polygon(PackedVector2Array([Vector2(x, SEA + g.y), Vector2(x + 60, SEA + g.y), Vector2(x - 90, SEA + 620 + g.y), Vector2(x - 250, SEA + 620 + g.y)]), PackedColorArray([Color(1, 1, 0.9, 0.28), Color(1, 1, 0.9, 0.28), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
	var far := Color(0.3, 0.52, 0.78, 0.5)
	var h := g * 0.7 + Vector2(0, 330)
	for i in 12:
		var n: String = ["far_rock_a", "far_weed_a", "far_rock_b", "far_weed_c", "far_weed_g"][i % 5]
		_weed(n, Vector2(i * 92.0 - 20, BED - 310) + h, 2.6 + (i % 3) * 0.7, sin(clock + i) * 7.0 if n.begins_with("far_w") else 0.0, far)

func _draw_ledge(l: Rect2, g: Vector2) -> void:
	var n := int(l.size.x / 64.0)
	var left := l.position.x > 0.0
	# dessous rocheux
	var under := PackedVector2Array([Vector2(l.position.x, l.position.y + 40), Vector2(l.end.x, l.position.y + 40)])
	for i in 9:
		var u := i / 8.0
		var x := lerpf(l.end.x, l.position.x, u)
		var deep := u if not left else 1.0 - u
		under.append(Vector2(x, l.end.y + 4 + deep * 46.0 + (8.0 if i % 2 else 0.0)))
	for i in under.size():
		under[i] += g
	Deco.shape(self, under, Color("a8926a"), Color("5a4a34"), 4.0)
	for i in n:
		draw_texture(Sprites.tex(ART % ("sand_top_" + "abcd"[(i * 3) % 4])), Vector2(l.position.x + i * 64, l.position.y - 5) + g)

func _draw_bed(g: Vector2) -> void:
	for i in 16:
		draw_texture(Sprites.tex(ART % ("sand_top_" + "abcd"[(i * 7) % 4])), Vector2(i * 64 - 10, BED) + g)
		draw_texture(Sprites.tex(ART % ("sand_" + "abcd"[(i * 5) % 4])), Vector2(i * 64 - 10, BED + 63) + g)
	for x in vents:
		Deco.ball(self, Vector2(x, BED + 8) + g, Vector2(30, 12), Color("8a7a66"))
		draw_colored_polygon(Deco.oval(Vector2(x, BED + 3) + g, Vector2(15, 5)), Color("2a2230"))

func _draw_loot(kind: int, p: Vector2, k: float) -> void:
	match kind:
		0:  # coffre
			Deco.box(self, Rect2(p + Vector2(-20, -8) * k, Vector2(40, 24) * k), Color("a8602e"), 3, Deco.INK, 2)
			Deco.box(self, Rect2(p + Vector2(-21, -20) * k, Vector2(42, 15) * k), Color("c67a3c"), 6, Deco.INK, 2)
			draw_rect(Rect2(p + Vector2(-4, -20) * k, Vector2(8, 35) * k), Color("ffd23b"))
			draw_circle(p + Vector2(0, -3) * k, 3.0 * k, Deco.INK)
		1:  # perle dans sa coquille
			Deco.shape(self, Deco.oval(p + Vector2(0, -8) * k, Vector2(23, 15) * k, 0.0, 16), Color("e88ab8"), Deco.INK, 2.0)
			for i in range(-2, 3):
				draw_line(p + Vector2(0, 6) * k, p + Vector2(i * 8.5, -18 + absf(i) * 2.5) * k, Color("b85a8a"), 2.0)
			Deco.ball(self, p + Vector2(0, 2) * k, Vector2(9, 9) * k, Color("f6f2ff"), Deco.INK, 2.0)
			Deco.shape(self, Deco.oval(p + Vector2(0, 11) * k, Vector2(22, 6) * k, 0.0, 16), Color("f2a8cc"), Deco.INK, 2.0)
		3:  # bébé tortue
			for q in [Vector2(-13, 9), Vector2(11, 10), Vector2(-12, -8), Vector2(10, -9)]:
				Deco.ball(self, p + (q + Vector2(0, sin(clock * 7.0 + q.x) * 4.0)) * k, Vector2(8, 5) * k, Color("6fd06a"), Deco.INK, 2.0)
			Deco.ball(self, p + Vector2(18, -2) * k, Vector2(9, 8) * k, Color("8ee07a"), Deco.INK, 2.0)
			Deco.ball(self, p, Vector2(17, 13) * k, Color("3a9a5a"), Deco.INK, 2.0)
			for q in [Vector2(-6, -3), Vector2(5, -4), Vector2(0, 5)]:
				draw_circle(p + q * k, 3.5 * k, Color("2a7044"))
			draw_circle(p + Vector2(21, -4) * k, 2.4 * k, Deco.INK)
		_:  # amphore dorée
			for s in [-1.0, 1.0]:
				draw_arc(p + Vector2(10 * s, -8) * k, 7.0 * k, 0, TAU, 14, Color("7a4a10"), 5.0 * k)
				draw_arc(p + Vector2(10 * s, -8) * k, 7.0 * k, 0, TAU, 14, Color("ffc23d"), 2.5 * k)
			Deco.shape(self, PackedVector2Array([p + Vector2(-7, -21) * k, p + Vector2(7, -21) * k, p + Vector2(5, -13) * k, p + Vector2(14, -2) * k, p + Vector2(7, 16) * k, p + Vector2(-7, 16) * k, p + Vector2(-14, -2) * k, p + Vector2(-5, -13) * k]), Color("ffc23d"), Deco.INK, 2.0)
			draw_line(p + Vector2(-12, -2) * k, p + Vector2(12, -2) * k, Color("d8402f"), 4.0 * k)

func _draw_jelly(p: Vector2, ph: float) -> void:
	var beat := sin(clock * 4.0 + ph)
	Deco.glow(self, p, 52, Color(1, 0.5, 0.95, 0.35))
	for i in 5:
		var line := PackedVector2Array()
		for k in 7:
			line.append(p + Vector2((i - 2) * 9.0 + sin(clock * 4.0 + k * 0.9 + i) * 4.0, 4 + k * 7.0))
		draw_polyline(line, Color("ff9af0", 0.85), 3.5, true)
	var dome := PackedVector2Array()
	for i in 17:
		var a := PI + i * PI / 16.0
		dome.append(p + Vector2(cos(a) * (28.0 + beat * 3.0), sin(a) * (27.0 - beat * 3.0) + 6.0))
	for i in 5:
		dome.append(p + Vector2(20.0 - i * 10.0, 12.0 if i % 2 == 0 else 6.0))
	Deco.shape(self, dome, Color("e86ad8"), Color("7a2a78"), 3.0)
	draw_colored_polygon(Deco.oval(p + Vector2(-9, -9), Vector2(9, 5), -0.5), Color(1, 1, 1, 0.55))
	for s in [-1.0, 1.0]:
		draw_circle(p + Vector2(7 * s, 0), 3.0, Color("3a0f3a"))

func _draw_shark(s: Dictionary, g: Vector2) -> void:
	if s.p.x < -200.0 or s.p.x > PW + 200.0:
		return
	var tail := sin(clock * 9.0) * 9.0
	var hunt: bool = s.away <= 0.0 and pos.distance_to(s.p) < smell() and hurt <= 0.0
	draw_set_transform(s.p + g, clampf(s.v.y * 0.002, -0.3, 0.3) * s.dir, Vector2(s.dir, 1.0))
	var ink := Color("16243a")
	Deco.shape(self, PackedVector2Array([Vector2(-58, 0), Vector2(-92, -34 + tail), Vector2(-80, 0 + tail * 0.6), Vector2(-90, 24 + tail)]), Color("5f7f9f"), ink)
	Deco.shape(self, PackedVector2Array([Vector2(-14, -20), Vector2(-30, -52), Vector2(16, -22)]), Color("5f7f9f"), ink)
	Deco.shape(self, PackedVector2Array([Vector2(-62, 0), Vector2(-40, -15), Vector2(0, -25), Vector2(40, -20), Vector2(74, -4), Vector2(66, 6), Vector2(40, 18), Vector2(0, 23), Vector2(-40, 13)]), Color("7a9dbd"), ink)
	draw_colored_polygon(PackedVector2Array([Vector2(-50, 7), Vector2(0, 9), Vector2(60, 5), Vector2(38, 16), Vector2(0, 21), Vector2(-38, 12)]), Color("e8f1f6"))
	Deco.shape(self, PackedVector2Array([Vector2(8, 12), Vector2(-14, 40), Vector2(-14, 13)]), Color("5f7f9f"), ink)
	var open := 7.0 if hunt else 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(66, 2), Vector2(38, 4), Vector2(42, 6 + open), Vector2(60, 7 + open * 0.6)]), Color("6a1420"))
	for i in 4:
		draw_colored_polygon(PackedVector2Array([Vector2(41 + i * 6, 3), Vector2(47 + i * 6, 3), Vector2(44 + i * 6, 8)]), Color.WHITE)
	for i in 3:
		draw_line(Vector2(18 - i * 6, -8), Vector2(15 - i * 6, 7), ink, 2.0)
	draw_circle(Vector2(44, -8), 5.0, Color.WHITE)
	draw_circle(Vector2(46, -7), 2.8, Color("d8202f") if hunt else ink)
	draw_line(Vector2(37, -15), Vector2(51, -11), ink, 3.0)
	draw_set_transform(Vector2.ZERO)

func _draw_diver(g: Vector2) -> void:
	if hurt > 0.0 and fmod(hurt, 0.2) < 0.09:
		return
	Deco.glow(self, pos + g, 110, Color(1, 1, 0.8, 0.16))
	var d := float(man.facing)
	draw_set_transform(pos + g, angle, Vector2(1.05, 1.05))
	man.pos = Vector2(0, 12)
	var p := man.joints()
	# palmes
	for q in [[p[9], p[10]], [p[7], p[8]]]:
		var u: Vector2 = (q[1] - q[0]).normalized()
		var n := u.orthogonal()
		Deco.shape(self, PackedVector2Array([q[1] - n * 4.0, q[1] + n * 4.0, q[1] + u * 21.0 + n * 9.0, q[1] + u * 21.0 - n * 9.0]), Color("ff7a2e"), Deco.INK, 2.0)
	# bouteille
	var back := (p[0] + p[1]) / 2.0 + Vector2(-9.0 * d, -2)
	Deco.box(self, Rect2(back - Vector2(6, 14), Vector2(12, 27)), Color("ffd23b"), 5, Deco.INK, 2)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 4.4, Color(0, 0, 0, 0))
	# masque et tuba
	var head := p[2] + Vector2(0, -10)
	Deco.box(self, Rect2(head + Vector2(4.0 * d - 6.5, -6), Vector2(13, 10)), Color("9be8ff"), 4, Color("1b3a6a"), 2)
	draw_line(head + Vector2(-7 * d, -2), head + Vector2(-9 * d, -17), Color("ff5a4a"), 4.0)
	draw_set_transform(Vector2.ZERO)
	for i in bag.size() if rules.cargo == "turtles" else 0:
		var q: Vector2 = trail[mini(trail.size() - 1, 7 + i * 7)] if trail else pos
		_draw_loot(3, q + g + Vector2(0, sin(clock * 5.0 + i) * 3.0), 0.75)
	for i in bag.size() if rules.cargo != "turtles" else 0:
		_draw_loot(bag[i], pos + g + Vector2((i - (bag.size() - 1) * 0.5) * 24.0, 44), 0.5)

func _draw_surface(g: Vector2) -> void:
	if cam > SEA + 20.0:
		return
	Deco.grad(self, Rect2(-20, -30 + g.y, 1000, SEA + 30), Color("6fc3f2"), Color("e2f7ff"))
	draw_circle(Vector2(790, 52) + g, 26, Color("fff3b8"))
	for i in 4:
		var x := fposmod(i * 300.0 + clock * 7.0, 1200.0) - 120.0
		for c in 4:
			draw_circle(Vector2(x + c * 22, 58 + (i % 2) * 22 - (c % 2) * 9) + g, 17 - absf(c - 1.5) * 3, Color(1, 1, 1, 0.9))
	# barque avec drapeau de plongée
	var at := Vector2(480, SEA + 4 + sin(clock * 2.0) * 2.0) + g
	draw_set_transform(at, sin(clock * 1.6) * 0.03)
	draw_line(Vector2(-58, -20), Vector2(-58, -92), Color("5a3a24"), 5.0)
	Deco.shape(self, PackedVector2Array([Vector2(-56, -92), Vector2(-8, -88 + sin(clock * 5.0) * 3.0), Vector2(-8, -58 + sin(clock * 5.0) * 3.0), Vector2(-56, -60)]), Color("e8303a"), Deco.INK, 2.0)
	draw_line(Vector2(-54, -88), Vector2(-10, -61), Color.WHITE, 6.0)
	for i in mini(brought, 6):
		_draw_loot(3 if rules.cargo == "turtles" else i % 3, Vector2(-26 + (i % 3) * 32, -30 - (i / 3) * 20), 0.7)
	Deco.shape(self, PackedVector2Array([Vector2(-104, -22), Vector2(108, -26), Vector2(82, 18), Vector2(-78, 20)]), Color("3a7ad0"))
	draw_colored_polygon(PackedVector2Array([Vector2(-101, -19), Vector2(105, -23), Vector2(99, -12), Vector2(-96, -8)]), Color.WHITE)
	draw_line(Vector2(70, 14), Vector2(70, 44), Color("c3ccd8"), 4.0)
	draw_line(Vector2(88, 6), Vector2(88, 44), Color("c3ccd8"), 4.0)
	for i in 3:
		draw_line(Vector2(70, 20 + i * 10), Vector2(88, 20 + i * 10), Color("c3ccd8"), 4.0)
	draw_set_transform(Vector2.ZERO)
	var wave := PackedVector2Array()
	for i in 50:
		wave.append(Vector2(i * 20.0 - 10, SEA + sin(clock * 2.2 + i * 0.7) * 3.5) + g)
	var foam := wave.duplicate()
	for i in range(49, -1, -1):
		wave.append(Vector2(i * 20.0 - 10, SEA + 22) + g)
	draw_colored_polygon(wave, Color(0.35, 0.8, 0.9, 0.4))
	draw_polyline(foam, Color.WHITE, 3.0, true)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	var low := air < 28.0
	UiTheme.text(self, Vector2(24, 34), "Oxygène" if fr else "Oxygen", 14, Color("ff8a7a") if low and fmod(clock, 0.4) < 0.2 else Color.WHITE)
	UiTheme.bar(self, Rect2(24, 42, 260, 18), air / 100.0, Color("ff5a4a") if low else Color("5fd8ff"))
	UiTheme.text(self, Vector2(936, 34), ("Trésors %d/%d" if fr else "Treasures %d/%d") % [brought, goal], 16, Color("ffe66b"), 1)
	UiTheme.text(self, Vector2(936, 58), ("Sac %d/%d" if fr else "Bag %d/%d") % [bag.size(), bag_max], 13, Color.WHITE, 1)
	UiTheme.text(self, Vector2(480, 32), "%d s" % ceili(time_left), 16, Color.WHITE, 0)
	if low and pos.y > SEA + 60.0:
		UiTheme.text(self, Vector2(480, 80), ("De l'air ! Aux bulles !" if fr else "Air! Find bubbles!") if rules.gear == "bubbles" else "Remonte !" if fr else "Go up!", 22, Color("ff6a5a"), 0)
	elif bag.size() == bag_max:
		UiTheme.text(self, Vector2(480, 80), "À la barque !" if fr else "Back to the boat!", 16, Color("ffe66b"), 0)

func _draw_mine(m: Dictionary, g: Vector2) -> void:
	var q: Vector2 = m.p + g + Vector2(0, sin(m.ph * 1.5) * 4.0)
	if q.y < -60.0 or q.y > PH + 60.0:
		return
	var near := pos.distance_to(m.p) < MINE * 1.5
	for i in 5:
		draw_arc(q + Vector2(0, 24 + i * 9), 4.0, 0, TAU, 10, Color(0.1, 0.12, 0.2, 0.9 - i * 0.16), 2.5)
	for i in 8:
		var u := Vector2.from_angle(i * TAU / 8.0)
		draw_line(q + u * 14.0, q + u * 27.0, Deco.INK, 7.0)
		draw_line(q + u * 14.0, q + u * 25.0, Color("8a93a8"), 3.5)
	Deco.ball(self, q, Vector2(20, 20), Color("4a5268"), Deco.INK, 2.5)
	var lit := near and fmod(clock, 0.24) < 0.12 or fmod(clock + m.ph, 1.2) < 0.25
	if lit:
		Deco.glow(self, q, 46, Color(1, 0.2, 0.15, 0.7))
	draw_circle(q, 6.0, Color("ff4a3a") if lit else Color("6a1f1f"))

func _draw_clam(t: Dictionary, g: Vector2) -> void:
	var q: Vector2 = t.p + g
	var left := clam_left(t)
	if clam_open(t):
		# Elle tremble juste avant de se refermer.
		if left > 1.5:
			q.x += sin(clock * 60.0) * 2.5
		Deco.glow(self, q, 42.0, Color(1, 0.9, 0.5, 0.65))
		_draw_loot(1, q + Vector2(0, -2), 1.25)
		return
	Deco.shape(self, Deco.oval(q + Vector2(0, 0), Vector2(29, 12), 0.0, 18), Color("a85a80"), Deco.INK, 2.5)
	Deco.shape(self, Deco.oval(q + Vector2(0, 9), Vector2(29, 9), 0.0, 18), Color("c87aa0"), Deco.INK, 2.5)
	for i in 6:
		draw_colored_polygon(PackedVector2Array([q + Vector2(-24 + i * 8, 2), q + Vector2(-16 + i * 8, 2), q + Vector2(-20 + i * 8, 9)]), Color.WHITE)

func _draw_dark(g: Vector2) -> void:
	if night == null:
		night = GradientTexture2D.new()
		night.width = 256
		night.height = 256
		night.fill = GradientTexture2D.FILL_RADIAL
		night.fill_from = Vector2(0.5, 0.5)
		night.fill_to = Vector2(1.0, 0.5)
		night.gradient = Gradient.new()
		night.gradient.offsets = PackedFloat32Array([0.0, 0.12, 0.24, 1.0])
		night.gradient.colors = PackedColorArray([Color(0, 0.01, 0.05, 0), Color(0, 0.01, 0.05, 0.1), Color(0, 0.01, 0.05, 1), Color(0, 0.01, 0.05, 1)])
	# La nuit tombe avec la profondeur ; la lampe éclaire devant le plongeur.
	var k := clampf((pos.y - SEA - 60.0) / 160.0, 0.0, 0.93)
	draw_texture_rect(night, Rect2(pos + g + aim * 60.0 - Vector2(1100, 1100), Vector2(2200, 2200)), false, Color(1, 1, 1, k))
	for s in sharks:
		if s.away <= 0.0:
			draw_circle(s.p + g + Vector2(44 * s.dir, -8), 3.0, Color(1, 0.3, 0.3, k))
	for j in jellies:
		if j.gone <= 0.0:
			Deco.glow(self, j.p + g, 34, Color(1, 0.5, 0.95, 0.5 * k))
	for t in loot:
		Deco.glow(self, t.p + g, 16.0 + 4.0 * sin(clock * 3.0 + t.p.x), Color(1, 0.9, 0.4, 0.7 * k))
