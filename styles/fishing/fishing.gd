extends StyleBase
## Pêche en barque (Sega Bass Fishing) : descendre le leurre devant un poisson, ferrer, puis remonter
## en gardant la tension dans le vert. Ligne cassée : un leurre perdu.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/fishing/%s.png"
const INFO := {
	"title": "Ça Mord ?",
	"title_en": "Any Bites?",
	"fr": "← → : barque   Espace : lancer, ferrer au « ! », maintenir pour remonter",
	"en": "← → : boat   Space: cast, hook on the \"!\", hold to reel in",
	"goal_fr": "Pêche assez de kilos avant la nuit. Relâche Espace quand la ligne va casser.",
	"goal_en": "Catch enough kilos before night. Release Space when the line is about to snap.",
}
const PW := 960.0
const PH := 540.0
const SEA := 196.0
const BED := 476.0
const LURES := 4
const KINDS := {
	"pink": [1.0, 0.75, 60.0], "orange": [2.0, 0.85, 55.0], "blue": [3.0, 1.0, 50.0],
	"green": [4.0, 1.1, 42.0], "red": [5.0, 1.2, 40.0], "brown": [6.0, 1.3, 30.0], "eel": [8.0, 1.1, 55.0],
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var clock := 0.0
var state := "boat"               # boat, lure, bite, fight, land
var boat_x := 300.0
var boat_v := 0.0
var lure := Vector2.ZERO
var fish: Array = []              # {kind, p, v, dir, shy, bob}
var hooked: Dictionary = {}
var bite_t := 0.0
var tension := 40.0
var slack := 0.0
var rage := 0.0
var rage_wait := 1.5
var land_t := 0.0
var goal := 14.0
var kilos := 0.0
var lures := LURES
var time_left := 120.0
var time_max := 120.0
var decor: Array = []
var bubbles: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9090
	palette = data.params.get("palette", {})
	goal = 4.0 + floorf(1.7 * data.params.get("fs_target", 5))
	time_left = data.params.get("fs_time", 120.0) + 20.0
	time_max = time_left
	for i in 9:
		_new_fish(rng.randf_range(60, 900))
	var near := ["weed_green_a", "weed_green_b", "weed_green_c", "weed_pink_a", "weed_pink_c", "weed_orange_a", "weed_orange_b", "weed_grass_a", "weed_grass_b", "rock_a", "rock_b"]
	for i in 22:
		decor.append({"n": near[rng.randi_range(0, 10)], "x": i * 45.0 + rng.randf_range(-14, 14), "k": rng.randf_range(0.8, 1.35), "w": rng.randf() * TAU})
	for i in 14:
		bubbles.append(Vector2(rng.randf() * PW, rng.randf_range(SEA, BED)))

func _new_fish(x: float) -> void:
	var names := KINDS.keys()
	var k: String = names[mini(rng.randi_range(0, 6), rng.randi_range(0, 7))]
	var depth: float = 250.0 + KINDS[k][0] * 22.0 + rng.randf_range(-20, 40)
	fish.append({"kind": k, "p": Vector2(x, minf(depth, 440.0)), "dir": 1.0 if rng.randf() < 0.5 else -1.0, "shy": 0.0, "bob": rng.randf() * TAU, "rot": 0.0})

func rod_tip() -> Vector2:
	return Vector2(boat_x + 92.0, SEA - 74.0 + sin(clock * 2.0) * 3.0 + (tension * 0.22 if state == "fight" else 0.0))

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	clock += delta
	for i in bubbles.size():
		bubbles[i].y -= 26.0 * delta
		if bubbles[i].y < SEA + 6.0:
			bubbles[i] = Vector2(fposmod(bubbles[i].x + 213.0, PW), BED)
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end(false)
		return
	var dir := Input.get_axis("ui_left", "ui_right")
	if state == "fight" or state == "land":
		dir = 0.0
	boat_v = move_toward(boat_v, dir * 190.0, 420.0 * delta)
	boat_x = clampf(boat_x + boat_v * delta, 90.0, 800.0)
	var hold := Input.is_action_pressed("ui_accept")
	var press := Input.is_action_just_pressed("ui_accept")
	for f in fish:
		if f != hooked:
			_swim(f, delta)
	match state:
		"boat":
			man.set_pose(StickMan.PUNCH_WINDUP)
			if press:
				state = "lure"
				lure = Vector2(rod_tip().x, SEA)
				fx.burst(lure, Color("d8f3ff"), 12, 160.0, 4.0)
				Snd.play(self, "splash", 1.5)
				man.set_pose(StickMan.PUNCH)
		"lure":
			lure.x = lerpf(lure.x, rod_tip().x, 1.0 - exp(-4.0 * delta))
			lure.y += (-125.0 if hold else 95.0) * delta
			if lure.y > BED - 14.0:
				lure.y = BED - 14.0
			if lure.y < SEA - 4.0:
				state = "boat"
		"bite":
			bite_t -= delta
			hooked.p = lure + Vector2(-hooked.dir * 24.0, sin(clock * 40.0) * 2.0)
			if press:
				state = "fight"
				tension = 45.0
				slack = 0.0
				rage = 0.0
				rage_wait = 1.0
				fx.shake(5.0)
				fx.popup(lure + Vector2(0, -40), "Ferré !" if SaveSystem.lang == "fr" else "Hooked!", Color("ffe66b"), 22)
				Snd.play(self, "hit")
			elif bite_t <= 0.0:
				hooked.shy = 4.0
				hooked = {}
				state = "lure"
		"fight":
			_fight(delta, hold)
		"land":
			land_t += delta
			if land_t > 0.7:
				_landed()

func _swim(f: Dictionary, delta: float) -> void:
	f.shy = maxf(0.0, f.shy - delta)
	var speed: float = KINDS[f.kind][2]
	f.rot = lerpf(f.rot, 0.0, 4.0 * delta)
	if state == "lure" and f.shy <= 0.0 and lure.y > SEA + 30.0:
		var to: Vector2 = lure - f.p
		if to.length() < 175.0:
			if absf(to.x) > 6.0:
				f.dir = signf(to.x)
			f.p += to.normalized() * (speed + 45.0) * delta
			if to.length() < 24.0:
				state = "bite"
				hooked = f
				bite_t = 1.1
				Snd.play(self, "good", 1.5)
			return
	f.p.x += f.dir * speed * (2.6 if f.shy > 2.5 else 1.0) * delta
	f.p.y = clampf(f.p.y + sin(clock * 1.3 + f.bob) * 9.0 * delta, SEA + 34.0, BED - 24.0)
	if f.p.x < 30.0:
		f.dir = 1.0
	elif f.p.x > PW - 30.0:
		f.dir = -1.0

func _fight(delta: float, hold: bool) -> void:
	var kg: float = KINDS[hooked.kind][0]
	if rage > 0.0:
		rage -= delta
		if rage <= 0.0:
			rage_wait = rng.randf_range(1.1, 2.2)
	else:
		rage_wait -= delta
		if rage_wait <= 0.0:
			rage = rng.randf_range(0.6, 1.0)
			hooked.dir = -hooked.dir
			fx.burst(hooked.p, Color(1, 1, 1, 0.7), 8, 150.0, 4.0, -60.0)
	var wild := rage > 0.0
	if hold:
		tension += (34.0 + kg * 2.0 + (46.0 if wild else 0.0)) * delta
		hooked.p.y -= (24.0 if wild else 78.0 / (1.0 + kg * 0.07)) * delta
	else:
		tension -= (12.0 if wild else 62.0) * delta
		hooked.p.y += (46.0 if wild else 14.0) * delta
	tension = maxf(0.0, tension)
	hooked.p.y = minf(hooked.p.y, BED - 20.0)
	hooked.p.x = clampf(lerpf(hooked.p.x, rod_tip().x, delta * 0.8) + hooked.dir * (95.0 if wild else 28.0) * delta, 30.0, PW - 30.0)
	hooked.rot = lerpf(hooked.rot, (0.4 if wild else -0.7) + sin(clock * 26.0) * 0.12, 8.0 * delta)
	lure = hooked.p
	slack = slack + delta if tension < 6.0 else 0.0
	man.set_pose(StickMan.PUNCH if fmod(clock, 0.3) < 0.15 or not hold else StickMan.PUNCH_WINDUP)
	if fmod(clock, 0.14) < delta and hold:
		Snd.play(self, "tick", 0.8 + tension / 120.0)
	var fr := SaveSystem.lang == "fr"
	if tension >= 100.0:
		lures -= 1
		fx.shake(9.0)
		Snd.play(self, "hurt")
		fx.popup(rod_tip(), "Cassé !" if fr else "Snap!", Color("ff6a5a"), 24)
		_lose_fish()
		if lures <= 0:
			_end(false)
	elif slack > 1.4:
		fx.popup(hooked.p, "Il s'échappe !" if fr else "It got away!", Color("ffb08a"), 20)
		_lose_fish()
	elif hooked.p.y < SEA + 14.0:
		state = "land"
		land_t = 0.0
		lure = hooked.p
		fx.burst(hooked.p, Color("e8f8ff"), 26, 300.0, 6.0)
		Snd.play(self, "splash")
		man.set_pose(StickMan.WIN)

func _lose_fish() -> void:
	hooked.shy = 5.0
	hooked = {}
	state = "boat"
	tension = 0.0

func _landed() -> void:
	var kg: float = KINDS[hooked.kind][0]
	kilos += kg
	GameManager.add_score(int(kg) * 14)
	fx.popup(Vector2(boat_x, SEA - 130), "+%d kg" % int(kg), Color("ffe66b"), 22 + int(kg))
	Snd.play(self, "coin")
	fish.erase(hooked)
	hooked = {}
	state = "boat"
	tension = 0.0
	_new_fish(-20.0 if boat_x > 480.0 else PW + 20.0)
	if kilos >= goal:
		_end(true)

func _end(won: bool) -> void:
	finished = true
	if won:
		man.set_pose(StickMan.WIN)
		GameManager.add_score(200 + lures * 20)
		level_won.emit()
	else:
		man.set_pose(StickMan.HIT)
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _img(n: String, c: Vector2, k := 1.0, flip := false, rot := 0.0, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	draw_set_transform(c, rot, Vector2(-k if flip else k, k))
	draw_texture(t, -t.get_size() / 2, mul)
	draw_set_transform(Vector2.ZERO)

## Image plantée au sol qui ondule : quatre points, le haut se décale.
func _weed(n: String, foot: Vector2, k: float, sway: float, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	var s := t.get_size() * k
	var pts := PackedVector2Array([foot + Vector2(-s.x / 2 + sway, -s.y), foot + Vector2(s.x / 2 + sway, -s.y), foot + Vector2(s.x / 2, 0), foot + Vector2(-s.x / 2, 0)])
	draw_polygon(pts, PackedColorArray([mul, mul, mul, mul]), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), t)

func _draw() -> void:
	var o := fx.offset
	var dusk := 1.0 - time_left / time_max
	_draw_sky(o, dusk)
	_draw_sea(o, dusk)
	for f in fish:
		if f != hooked:
			_draw_fish(f, f.p + o, f.rot)
	_draw_line_and_lure(o)
	if not hooked.is_empty() and state != "land":
		_draw_fish(hooked, hooked.p + o, hooked.rot)
	# surface de l'eau par-dessus
	_draw_boat(o)
	var wave := PackedVector2Array()
	for i in 49:
		wave.append(Vector2(i * 20.0, SEA + sin(clock * 2.0 + i * 0.7) * 3.0) + o)
	var foam := wave.duplicate()
	for i in range(48, -1, -1):
		wave.append(Vector2(i * 20.0, SEA + 26.0) + o)
	draw_colored_polygon(wave, Color(0.25, 0.6, 0.8, 0.38))
	draw_polyline(foam, Color(1, 1, 1, 0.75), 3.0, true)
	if state == "land":
		var u := land_t / 0.7
		var p := lure.lerp(Vector2(boat_x - 10, SEA - 20), u) + Vector2(0, -190.0 * sin(u * PI))
		_draw_fish(hooked, p + o, clock * 9.0)
	fx.draw(self)
	_draw_hud()

func _draw_sky(o: Vector2, dusk: float) -> void:
	Deco.grad(self, Rect2(-10, -10, 980, 130), Color("5a4a9c").lerp(Color("1d1b4a"), dusk), Color("f0787a").lerp(Color("6b3a7a"), dusk))
	Deco.grad(self, Rect2(-10, 119, 980, 80), Color("f0787a").lerp(Color("6b3a7a"), dusk), Color("ffd08a").lerp(Color("d8705a"), dusk))
	var sun := Vector2(660, 96 + dusk * 92) + o
	Deco.glow(self, sun, 130, Color(1, 0.8, 0.4, 0.55))
	draw_circle(sun, 36, Color("fff0b0").lerp(Color("ff9a5a"), dusk))
	for i in 5:
		_img("cloud%d" % (i % 2 + 1), Vector2(fposmod(i * 260.0 + clock * (4 + i), 1200.0) - 120.0, 40 + (i * 37) % 60), 0.7, false, 0.0, Color(1.0, 0.75, 0.72, 0.75))
	var t := Sprites.tex(ART % "hills")
	draw_texture_rect(t, Rect2(Vector2(-260, 116) + o * 0.5, Vector2(1300, 190)), false, Color("8a5a9a"))
	draw_texture_rect(t, Rect2(Vector2(-30, 142) + o * 0.5, Vector2(1040, 150)), false, Color("6b4488"))
	# îlot
	draw_colored_polygon(Deco.oval(Vector2(868, 202) + o, Vector2(86, 26)), Color("3f2c5c"))
	_img("palm", Vector2(850, 126) + o, 0.85, false, -0.08, Color("4a3568"))
	_img("palm", Vector2(896, 146) + o, 0.6, true, 0.1, Color("4a3568"))

func _draw_sea(o: Vector2, dusk: float) -> void:
	Deco.grad(self, Rect2(-10, SEA, 980, PH - SEA + 10), Color("3aa0c8").lerp(Color("2a5a9a"), dusk), Color("123a6a").lerp(Color("0c1f48"), dusk))
	for i in 6:
		var x := 40.0 + i * 180.0 + sin(clock * 0.4 + i) * 26.0
		draw_polygon(PackedVector2Array([Vector2(x, SEA), Vector2(x + 54, SEA), Vector2(x - 50, BED + 30), Vector2(x - 170, BED + 30)]), PackedColorArray([Color(1, 0.95, 0.75, 0.2), Color(1, 0.95, 0.75, 0.2), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
	for i in 9:
		draw_line(Vector2(660 - 34 + (i * 23) % 40 + sin(clock * 3 + i) * 8, SEA + 6 + i * 3) + o, Vector2(700 + (i * 17) % 40 + sin(clock * 3 + i) * 8, SEA + 6 + i * 3) + o, Color(1, 0.85, 0.5, 0.5), 2.0)
	var far := Color(0.35, 0.62, 0.85, 0.55)
	for i in 13:
		var n: String = ["far_rock_a", "far_weed_a", "far_rock_b", "far_weed_c", "far_weed_g"][i % 5]
		_weed(n, Vector2(i * 82.0, BED + 6) + o * 0.5, 1.9 + (i % 3) * 0.4, sin(clock + i) * 5.0 if n.begins_with("far_w") else 0.0, far)
	for b in bubbles:
		_img("bubble", b + Vector2(sin(clock * 2 + b.y * 0.05) * 6, 0) + o, 0.5, false, 0.0, Color(1, 1, 1, 0.6))
	for d in decor:
		if not d.n.begins_with("rock"):
			_weed(d.n, Vector2(d.x, BED + 12) + o, d.k, sin(clock * 1.4 + d.w) * 7.0)
		else:
			_weed(d.n, Vector2(d.x, BED + 12) + o, d.k, 0.0)
	for i in 16:
		var n := "abcd"[(i * 7) % 4]
		draw_texture(Sprites.tex(ART % ("sand_top_" + n)), Vector2(i * 64 - 10, BED) + o)
		draw_texture(Sprites.tex(ART % ("sand_" + "abcd"[(i * 5) % 4])), Vector2(i * 64 - 10, BED + 63) + o)

func _draw_fish(f: Dictionary, p: Vector2, rot: float) -> void:
	var k: float = KINDS[f.kind][1]
	var flip: bool = f.dir < 0.0
	if f.kind == "eel":
		for s in 2:
			var t := Sprites.tex(ART % ("grey_long_a" if s == 0 else "grey_long_b"))
			draw_set_transform(p, rot if not flip else -rot, Vector2(-k if flip else k, k * (1.0 + 0.05 * sin(clock * 9.0))))
			draw_texture(t, Vector2(-t.get_width() + s * t.get_width(), -t.get_height() / 2.0))
		draw_set_transform(Vector2.ZERO)
		return
	_img(f.kind, p, k * (1.0 + 0.03 * sin(clock * 9.0 + f.bob)), flip, rot if not flip else -rot)

func _draw_line_and_lure(o: Vector2) -> void:
	if state == "boat" or state == "land":
		return
	var tip := rod_tip() + o
	var end := lure + o
	var line := PackedVector2Array()
	var bend := 0.0 if state == "fight" and tension > 20.0 else 14.0
	for i in 15:
		var u := i / 14.0
		line.append(tip.lerp(end, u) + Vector2(sin(u * PI) * bend, 0))
	draw_polyline(line, Color.WHITE.lerp(Color("ff5a4a"), clampf((tension - 60.0) / 40.0, 0.0, 1.0)) if state == "fight" else Color(1, 1, 1, 0.85), 2.0, true)
	if state != "fight":
		Deco.ball(self, end, Vector2(6, 9), Color("ff4a4a"), Deco.INK, 2.0)
		draw_arc(end + Vector2(3, 13), 5.0, -0.6, PI, 10, Color("e8eef6"), 2.5)
	if state == "bite":
		var p := end + Vector2(0, -52 + sin(clock * 20.0) * 4.0)
		Deco.ball(self, p, Vector2(20, 20), Color("ffe66b"))
		UiTheme.text(self, p + Vector2(1, 10), "!", 24, Color("ff3b3b"), 0)

func _draw_boat(o: Vector2) -> void:
	var tilt := sin(clock * 1.7) * 0.03 + boat_v * 0.0003 + (tension * 0.0012 if state == "fight" else 0.0)
	var at := Vector2(boat_x, SEA + 2 + sin(clock * 2.0) * 2.0) + o
	draw_set_transform(at, tilt)
	# tabouret et seau
	Deco.box(self, Rect2(-66, -40, 26, 30), Color("8fa3b8"), 4)
	Deco.ball(self, Vector2(-53, -40), Vector2(13, 4), Color("4a6a8a"), Deco.INK, 2)
	draw_set_transform(at + Vector2(4, -64).rotated(tilt), tilt, Vector2(1.25, 1.25))
	man.pos = Vector2.ZERO
	man.facing = 1
	var hand := man.joints()[4]
	man.draw_on(self, Color(palette.get("player", "ffee00")), 4.6)
	# chapeau de paille
	var head := man.joints()[2] + Vector2(0, -17)
	draw_colored_polygon(Deco.oval(head, Vector2(19, 5)), Color("7a5a20"))
	draw_colored_polygon(Deco.oval(head, Vector2(17, 3.6)), Color("f0d080"))
	Deco.shape(self, PackedVector2Array([head + Vector2(-9, -1), head + Vector2(-6, -11), head + Vector2(6, -11), head + Vector2(9, -1)]), Color("f0d080"), Color("7a5a20"), 1.5)
	draw_set_transform(Vector2.ZERO)
	var h := at + (Vector2(4, -64) + hand * 1.25).rotated(tilt)
	var tip := rod_tip() + o
	var rod := PackedVector2Array()
	for i in 9:
		var u := i / 8.0
		rod.append(h.lerp(tip, u) + Vector2(0, -26.0 * sin(u * PI) * (0.4 + tension / 100.0)))
	draw_polyline(rod, Deco.INK, 6.0, true)
	draw_polyline(rod, Color("d8a05a"), 3.0, true)
	draw_circle(h, 5, Color("c3ccd8"))
	draw_set_transform(at, tilt)
	Deco.shape(self, PackedVector2Array([Vector2(-104, -20), Vector2(104, -24), Vector2(82, 16), Vector2(60, 24), Vector2(-70, 24), Vector2(-88, 14)]), Color("b5613a"))
	draw_colored_polygon(PackedVector2Array([Vector2(-101, -17), Vector2(101, -21), Vector2(97, -11), Vector2(-97, -7)]), Color("f4e2c0"))
	draw_line(Vector2(-90, 5), Vector2(88, 2), Color("8a4426"), 3.0)
	draw_line(Vector2(-82, 15), Vector2(80, 13), Color("8a4426"), 3.0)
	draw_set_transform(Vector2.ZERO)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(24, 34), "%d / %d kg" % [int(kilos), int(goal)], 18, Color("ffe66b"))
	UiTheme.bar(self, Rect2(24, 44, 220, 14), kilos / goal, Color("ffd23b"))
	UiTheme.text(self, Vector2(480, 32), "%d s" % ceili(time_left), 16, Color.WHITE, 0)
	for i in LURES:
		var p := Vector2(930 - i * 30, 24)
		Deco.ball(self, p, Vector2(6, 9), Color("ff4a4a") if i < lures else Color(0.3, 0.3, 0.35), Deco.INK, 2.0)
		draw_arc(p + Vector2(3, 13), 5.0, -0.6, PI, 10, Color("e8eef6") if i < lures else Color(0.3, 0.3, 0.35), 2.5)
	if state == "fight":
		# jauge de tension à zones
		var r := Rect2(290, 84, 380, 24)
		Deco.box(self, r.grow(4), Deco.INK, 8)
		draw_rect(r, Color("5a7a9a"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.2, 0), Vector2(r.size.x * 0.52, 24)), Color("4fbf4a"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.72, 0), Vector2(r.size.x * 0.15, 24)), Color("ffb03a"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.87, 0), Vector2(r.size.x * 0.13, 24)), Color("e8402f"))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 7)), Color(1, 1, 1, 0.25))
		var x := r.position.x + r.size.x * clampf(tension / 100.0, 0.0, 1.0)
		Deco.shape(self, PackedVector2Array([Vector2(x, 100), Vector2(x - 12, 76), Vector2(x + 12, 76)]), Color.WHITE)
		var word := ("Il tire ! Relâche !" if fr else "It pulls! Let go!") if rage > 0.0 else ("Maintiens Espace" if fr else "Hold Space")
		UiTheme.text(self, Vector2(480, 134), word, 16, Color("ff8a7a") if rage > 0.0 else Color.WHITE, 0)
	elif state == "boat" and not finished:
		UiTheme.text(self, Vector2(480, 84), "Espace : lancer le leurre" if fr else "Space: cast the lure", 14, Color.WHITE, 0)
