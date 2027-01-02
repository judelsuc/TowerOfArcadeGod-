extends StyleBase
## Duel à la Karateka / Yie Ar Kung-Fu : un seul round, distance, poing court, pied long, garde en reculant.
## Chaque rival a son école : des phrases de coups répétées en boucle (rival.gd), annoncées par « ! », puis un moment d'essoufflement.

const Fighter := preload("res://styles/fighting/fighter.gd")
const Rival := preload("res://styles/fighting/rival.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Kung-Fu Duel",
	"fr": "←→ : bouger (reculer = garde)  Espace : poing  Maj : pied",
	"en": "←→: move (back = guard)  Space: punch  Shift: kick",
	"goal_fr": "Apprends ses enchaînements : pare après le « ! », frappe fort quand il est essoufflé.",
	"goal_en": "Learn his routine: guard after the \"!\", hit hard when he is out of breath.",
}
const RULES := {
	"school": [["heron", "Le Héron : jambes sans fin", "The Heron: endless legs"], ["bear", "L'Ours : lent, rien ne l'arrête", "The Bear: slow, unstoppable"],
		["monkey", "Le Singe : il te saute par-dessus", "The Monkey: he jumps over you"], ["turtle", "La Tortue : toujours en garde", "The Turtle: always guarding"],
		["snake", "Le Serpent : trois poings de suite", "The Snake: triple punches"], ["ninja", "Le Lanceur : étoiles, puis charge", "The Thrower: stars, then a rush"]],
	"place": [["court", "", ""], ["roof", "sur un toit : tomber, c'est perdre", "on a roof: falling means losing"], ["ice", "sol gelé", "frozen floor"],
		["fire", "un brasier à chaque bout", "a fire at each end"], ["wind", "rafales de vent", "wind gusts"]],
	"body": [["normal", "", ""], ["staff", "ton bâton : long, nul de près", "your staff: long, useless up close"], ["feet", "mains liées : tout au pied", "hands tied: kicks only"],
		["fists", "pied foulé : tout au poing", "sprained foot: punches only"], ["dragon", "parer charge un coup triple", "a parry charges a triple hit"]],
	"law": [["ko", "", ""], ["points", "touches : premier à 7", "first to 7 touches"], ["poison", "thé empoisonné : frapper te soigne", "poisoned tea: hitting heals you"],
		["cousin", "son cousin attend son tour", "his cousin is next"]],
}
const FLOOR_Y := 450.0
const SPEED := 210.0
const AI_SPEED := 150.0
const EDGE := 130.0          # bords du toit, et braseros
const TOUCHES := 7
const CHARGE_LEN := 1.3
## Phrases de chaque école ; la graine en mélange l'ordre.
const SCHOOLS := {
	"heron": {"fr": "LE HÉRON", "en": "THE HERON", "gi": "e8eef4", "skin": "ffb0a0", "slow": 1.35, "power": 1.3, "reach": 1.35, "phrases": [
		[["far", 128], ["tell", 0.4], ["kick"], ["tired", 0.7]],
		[["far", 128], ["tell", 0.35], ["kick"], ["kick"], ["back", 0.5], ["wait", 0.3]],
		[["far", 128], ["fake", 0.35], ["wait", 0.35], ["tell", 0.3], ["kick"], ["tired", 0.9]]]},
	"bear": {"fr": "L'OURS", "en": "THE BEAR", "gi": "6a4428", "skin": "d89060", "slow": 1.5, "power": 2.4, "reach": 1.05, "phrases": [
		[["far", 78], ["tell", 0.65], ["punch"], ["tired", 1.0]],
		[["far", 86], ["tell", 0.65], ["kick"], ["tell", 0.5], ["punch"], ["tired", 1.2]],
		[["far", 86], ["tell", 0.8], ["rush"], ["kick"], ["tired", 1.0]]]},
	"monkey": {"fr": "LE SINGE", "en": "THE MONKEY", "gi": "e0a020", "skin": "f0b48a", "slow": 1.25, "power": 1.15, "reach": 1.0, "phrases": [
		[["far", 180], ["hop"], ["tell", 0.3], ["punch"], ["punch"], ["tired", 0.7]],
		[["far", 180], ["hop"], ["wait", 0.15], ["hop"], ["tell", 0.3], ["kick"], ["tired", 0.9]],
		[["far", 100], ["tell", 0.3], ["kick"], ["hop"], ["wait", 0.5]]]},
	"turtle": {"fr": "LA TORTUE", "en": "THE TURTLE", "gi": "2f7a4a", "skin": "c8d080", "slow": 1.35, "power": 1.4, "reach": 1.0, "phrases": [
		[["far", 92], ["block", 0.8], ["tell", 0.35], ["kick"], ["tired", 1.1]],
		[["far", 76], ["block", 0.5], ["tell", 0.35], ["punch"], ["punch"], ["tired", 1.2]],
		[["far", 92], ["block", 1.2], ["fake", 0.35], ["block", 0.4], ["tell", 0.3], ["kick"], ["tired", 1.3]]]},
	"snake": {"fr": "LE SERPENT", "en": "THE SNAKE", "gi": "6a2fb0", "skin": "ff8a9a", "slow": 1.1, "power": 1.0, "reach": 1.1, "phrases": [
		[["far", 80], ["tell", 0.35], ["punch"], ["punch"], ["punch"], ["tired", 0.9]],
		[["far", 90], ["tell", 0.35], ["kick"], ["punch"], ["back", 0.4], ["wait", 0.2]],
		[["far", 80], ["tell", 0.3], ["punch"], ["wait", 0.35], ["punch"], ["kick"], ["tired", 1.0]]]},
	"ninja": {"fr": "LE LANCEUR", "en": "THE THROWER", "gi": "2f2a4a", "skin": "ff5566", "slow": 1.3, "power": 1.3, "reach": 1.0, "phrases": [
		[["away", 330], ["tell", 0.35], ["cast"], ["cast"], ["wait", 0.4]],
		[["away", 260], ["tell", 0.3], ["cast"], ["tell", 0.3], ["rush"], ["kick"], ["tired", 1.1]],
		[["far", 100], ["tell", 0.35], ["kick"], ["tired", 0.5]]]},
}

var player := Fighter.new()
var enemy := Fighter.new()
var round_time := 60.0
var finished := false
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var sparks: Array = []
var fx := Fx.new()
var queued := ""          # touche pressée pendant l'arrêt sur image
var freeze := 0.0        # arrêt sur image des gros coups
var clock := 0.0
var petals: Array = []

var rules: Dictionary = {}
var school: Dictionary = {}
var brain := Rival.new()
var spare := ""            # école du cousin
var score := [0, 0]        # touches
var stars: Array = []      # étoiles lancées
var pause := 0.0           # après une touche, ou à l'arrivée du cousin
var msg := ""
var msg_t := 0.0
var charge := 0.0          # coup triple prêt
var gust := 0.0
var gust_t := 2.5
var gust_side := 1.0
var burn := [0.0, 0.0]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 31337
	palette = data.params.get("palette", {})
	rules = data.params.rules
	round_time = data.params.get("round_time", 60.0) + 15.0
	player.reset(Vector2(280, FLOOR_Y), 1)
	player.gi = Color("f7f3ea")
	if rules.body == "staff":
		player.staff = 62.0
		player.reach_k = 1.5
		player.slow = 1.3
	_new_rival(rules.school)
	if rules.law == "cousin":
		var others: Array = SCHOOLS.keys().filter(func(k: String) -> bool: return k != rules.school)
		spare = others[rng.randi_range(0, others.size() - 1)]
		round_time += 20.0
	for who in [player, enemy]:
		if rules.place == "ice":
			who.grip = 520.0
		elif rules.place == "roof":
			who.min_x = -60.0
			who.max_x = 1020.0
			who.feet.x = 360.0 if who == player else 600.0
	for i in 26:
		petals.append(Vector3(randf() * 960.0, randf() * 460.0, randf() * TAU))

func _new_rival(id: String) -> void:
	school = SCHOOLS[id]
	enemy.reset(Vector2(680, FLOOR_Y), -1)
	enemy.slow = school.slow
	enemy.power = school.power
	enemy.reach_k = school.reach
	enemy.gi = Color(school.gi)
	enemy.belt = Color("e23b4e")
	enemy.band = Color("1b1426")
	brain.setup(enemy, player, school.phrases, rng, AI_SPEED)
	brain.shell = id == "turtle"
	if rules.place in ["roof", "fire"]:
		brain.lo = EDGE + 50.0
		brain.hi = 960.0 - brain.lo

func _say(fr: String, en: String) -> void:
	msg = fr if SaveSystem.lang == "fr" else en
	msg_t = 1.2

func _tapped(action: String) -> bool:
	if Input.is_action_just_pressed(action) or queued == action:
		queued = ""
		return true
	return false

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	freeze -= delta
	for i in petals.size():
		var q: Vector3 = petals[i]
		petals[i] = Vector3(fposmod(q.x - (26.0 + 14.0 * sin(clock + q.z)) * delta, 980.0), fposmod(q.y + 30.0 * delta, 470.0), q.z)
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
	if freeze > 0.0 and not finished:
		for a in ["btn_c", "ui_accept"]:
			if Input.is_action_just_pressed(a):
				queued = a
		return
	if finished:
		player.update(delta)
		enemy.update(delta)
		return
	msg_t -= delta
	if pause > 0.0:
		pause -= delta
		player.update(delta)
		enemy.update(delta)
		return
	round_time -= delta
	charge -= delta
	var fist := _tapped("ui_accept")
	if fist or _tapped("btn_c"):
		var m := "kick" if rules.body == "feet" else ("punch" if rules.body == "fists" or fist else "kick")
		if player.strike(m):
			Snd.play(self, "swish", 1.0 if m == "punch" else 0.8)
	brain.think(delta)
	var a: String = player.step(delta, Input.get_axis("ui_left", "ui_right"), SPEED, false, enemy.feet.x)
	var b: String = enemy.step(delta, brain.dir, brain.speed, brain.jump, player.feet.x)
	Fighter.separate(player, enemy)
	if a != "":
		_impact(player, enemy, a)
	if b != "":
		_impact(enemy, player, b)
	_move_stars(delta)
	_place(delta)
	if rules.law == "poison":
		player.hp -= 1.6 * delta
	if finished or pause > 0.0:
		return
	if player.hp <= 0.0:
		_finish(false)
	elif enemy.hp <= 0.0:
		_rival_down()
	elif round_time <= 0.0:
		_finish(score[0] > score[1] if rules.law == "points" else spare == "" and player.hp > enemy.hp)

## Ce que fait le lieu : vent, braseros, bord du toit.
func _place(delta: float) -> void:
	if rules.place == "wind":
		gust_t -= delta
		if gust_t <= 0.0:
			gust_t = rng.randf_range(2.0, 3.2)
			gust_side = -gust_side
			Snd.play(self, "swish", 0.4)
		gust = move_toward(gust, gust_side * 120.0, 260.0 * delta)
		for who in [player, enemy]:
			who.feet.x = clampf(who.feet.x + gust * delta, who.min_x, who.max_x)
	for i in 2:
		var who: Fighter = [player, enemy][i]
		burn[i] -= delta
		if rules.place == "fire" and burn[i] <= 0.0 and (who.feet.x < EDGE or who.feet.x > 960.0 - EDGE):
			burn[i] = 0.8
			var out := 1.0 if who.feet.x < 480.0 else -1.0
			who.hurt(9.0, 0.35, out * 420.0)
			fx.burst(who.chest(), Color("ff8a2b"), 16, 260.0, 5.0)
			Snd.play(self, "splash", 0.7)
			_scored(1 - i, "AÏE, ÇA BRÛLE !", "OUCH, HOT!")
		elif rules.place == "roof":
			if who.feet.x < EDGE - 12.0 or who.feet.x > 972.0 - EDGE:
				who.ground = 900.0
			if who.feet.y > 620.0:
				_fell(i)

func _fell(i: int) -> void:
	fx.shake(10.0)
	Snd.play(self, "big", 0.7)
	if rules.law == "points":
		player.ground = FLOOR_Y
		enemy.ground = FLOOR_Y
		_scored(1 - i, "TOMBÉ DU TOIT !", "OFF THE ROOF!")
	elif i == 0:
		_finish(false)
	else:
		_rival_down()

## En match aux touches, chaque coup net arrête le combat et remet chacun à sa marque.
func _scored(by: int, fr := "TOUCHE !", en := "TOUCH!") -> void:
	if rules.law != "points" or pause > 0.0 or finished:
		return
	score[by] += 1
	_say(fr, en)
	fx.popup((enemy if by == 0 else player).chest() - Vector2(0, 70), "+1", Color("ffe66b") if by == 0 else Color("ff8a8a"), 22)
	if score[by] >= TOUCHES:
		_finish(by == 0)
		return
	pause = 0.9
	stars.clear()
	player.reset(Vector2(330, FLOOR_Y), 1)
	enemy.reset(Vector2(630, FLOOR_Y), -1)
	brain.panic = 0.0
	brain._skip()

func _rival_down() -> void:
	if spare == "":
		_finish(true)
		return
	_new_rival(spare)
	spare = ""
	player.hp = minf(100.0, player.hp + 30.0)
	pause = 1.3
	stars.clear()
	Snd.play(self, "big")
	fx.shake(12.0)
	_say("LE COUSIN ARRIVE !", "HERE COMES THE COUSIN!")
	msg_t = 1.6

func _move_stars(delta: float) -> void:
	for s in stars:
		s.pos.x += s.dir * 430.0 * delta
		if absf(s.pos.x - player.feet.x) < 26.0:
			s.dead = true
			_land(enemy, player, "cast", 6.0, 0.3, 200.0, s.dir, s.pos)
	stars = stars.filter(func(s: Dictionary) -> bool: return not s.get("dead", false) and absf(s.pos.x - 480.0) < 520.0)

func _impact(from: Fighter, to: Fighter, m: String) -> void:
	if m == "cast":
		Snd.play(self, "swish", 1.6)
		stars.append({"pos": from.feet + Vector2(from.facing * 40, -108), "dir": from.facing})
		return
	if not from.reaches(m, to):
		return
	if from.staff > 0.0 and absf(to.feet.x - from.feet.x) < 74.0:
		_say("TROP PRÈS !", "TOO CLOSE!")
		return
	var mv: Dictionary = Fighter.MOVES[m]
	_land(from, to, m, mv.dmg * from.power, mv.stun, mv.push, from.facing, Vector2(to.feet.x - from.facing * 14.0, to.feet.y - (118.0 if m == "punch" else 88.0)))

func _land(from: Fighter, to: Fighter, m: String, dmg: float, stun: float, push: float, side: int, at: Vector2) -> void:
	if rules.place == "roof":
		push *= 1.3
	if to.guard and to.facing == -side:
		to.vel.x = side * push
		to.stun = 0.12
		sparks.append({"pos": at, "t": 0.25, "col": Color("88ccff"), "r": 20.0})
		Snd.play(self, "tick", 0.5)
		if to == player and rules.body == "dragon":
			charge = CHARGE_LEN
			Snd.play(self, "good", 1.3)
		return
	var breath := to == enemy and brain.tired()
	if from == player:
		dmg *= 0.62 * (1.8 if breath else 1.0)
		if charge > 0.0:
			dmg *= 3.0
			charge = 0.0
			_say("COUP DU DRAGON !", "DRAGON HIT!")
			fx.ring(at, Color("ff8a2b"), 90.0)
		if rules.law == "poison":
			player.hp = minf(100.0, player.hp + dmg * 0.6)
	# l'Ours encaisse sans broncher pendant qu'il arme et frappe
	if to == enemy and school.fr == "L'OURS" and (to.move != "" or brain.telling()):
		to.hp = maxf(0.0, to.hp - dmg * 0.5)
		to.flash = 0.12
		sparks.append({"pos": at, "t": 0.25, "col": Color("c8a070"), "r": 24.0})
		Snd.play(self, "tick", 0.3)
		_scored(0)
		return
	to.hurt(dmg, stun, side * push)
	if to == enemy:
		brain.on_hit()
	sparks.append({"pos": at, "t": 0.25, "col": Color("ffb03a"), "r": 34.0 if m == "punch" else 46.0})
	fx.burst(at, Color("ffe36b"), 10, 260.0, 4.0)
	fx.shake(4.0 if dmg < 7.0 else 8.0)
	freeze = 0.05 if dmg < 7.0 else 0.09
	Snd.play(self, "hit", 1.1 if m == "punch" else 0.8)
	if from == player:
		GameManager.add_score(int(dmg))
	_scored(0 if from == player else 1)

func _finish(win: bool) -> void:
	if finished:
		return
	finished = true
	var loser := enemy if win else player
	var winner := player if win else enemy
	winner.set_pose(StickMan.WIN)
	if loser.hp <= 0.0 or rules.law == "points":
		Snd.play(self, "big")
		fx.shake(14.0)
		fx.puff(loser.feet, Color(1, 0.95, 0.85, 0.7), 14)
		loser.start_ragdoll(FLOOR_Y, Vector2(winner.facing * 70, -240))
	if win:
		GameManager.add_score(200 + int(player.hp))
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_place()
	_draw_rules_back()
	enemy.paint(self, Color(school.skin), -fx.offset)
	player.paint(self, Color(palette.get("player", "ffee00")), -fx.offset)
	_draw_rules_front()
	for s in sparks:
		Deco.impact(self, s.pos, s.r, s.t / 0.25, s.col)
	for q in petals:
		var a: float = q.z + clock * 2.0
		draw_colored_polygon(Deco.oval(Vector2(q.x, q.y), Vector2(5, 2.6), a, 8), Color("ffc2d8"))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	if rules.law == "points":
		for i in TOUCHES:
			for k in 2:
				var at := Vector2(64 + i * 40 if k == 0 else 896 - i * 40, 42)
				Deco.shape(self, Deco.star(at, 17), (Color("ffe66b") if k == 0 else Color("ff5566")) if score[k] > i else Color("4a3a58"))
	else:
		Deco.life(self, Rect2(40, 30, 360, 22), player.hp / 100.0, player.late, Color("7ee06b") if player.hp > 30.0 else Color("ff8a2b"), true)
		Deco.life(self, Rect2(560, 30, 360, 22), enemy.hp / 100.0, enemy.late, Color("ff5566"), false)
	UiTheme.text(self, Vector2(44, 78), "TOI" if fr else "YOU", 14, Color("ffe66b"))
	Deco.box(self, Rect2(710, 60, 212, 24), Color(0.1, 0.05, 0.14, 0.75), 8, Color(0, 0, 0, 0), 0)
	UiTheme.text(self, Vector2(916, 78), (school.fr if fr else school.en) + ("  (+1)" if spare != "" else ""), 14, Color("ff8a8a"), 1)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(480, 180), msg, 32, Color("ffe66b"), 0)
	Deco.ball(self, Vector2(480, 44), Vector2(36, 32), Color("7a2436"))
	UiTheme.text(self, Vector2(481, 55), "%d" % ceili(maxf(0.0, round_time)), 24, Color.WHITE, 0)

func _draw_rules_back() -> void:
	match rules.place:
		"roof":
			# le toit s'arrête net : à gauche et à droite, le vide
			for k in 2:
				var x0 := -30.0 if k == 0 else 960.0 - EDGE + 12.0
				Deco.grad(self, Rect2(x0, 376, EDGE + 18.0, 190), Color("56356e"), Color("1a0f2a"))
				for j in 3:
					draw_colored_polygon(Deco.oval(Vector2(x0 + 70 + sin(clock + j) * 20, 440 + j * 40), Vector2(60, 9)), Color(1, 0.85, 0.9, 0.25))
				var ex := EDGE - 12.0 if k == 0 else 972.0 - EDGE
				draw_line(Vector2(ex, 418), Vector2(ex, 560), Color("3a2018"), 9.0)
				for j in 5:
					draw_line(Vector2(ex - 9, 424 + j * 26), Vector2(ex + 9, 436 + j * 26), Color("ffd23b"), 5.0)
		"ice":
			Deco.grad(self, Rect2(-20, 420, 1000, 140), Color(0.75, 0.95, 1.0, 0.85), Color(0.35, 0.65, 0.9, 0.85))
			for i in 12:
				draw_line(Vector2(i * 86.0, 440 + (i * 37) % 80), Vector2(i * 86.0 + 54, 432 + (i * 37) % 80), Color(1, 1, 1, 0.6), 3.0)
		"fire":
			for x in [EDGE - 50.0, 1010.0 - EDGE]:
				Deco.glow(self, Vector2(x, 420), 110, Color(1, 0.5, 0.1, 0.5))
				Deco.shape(self, PackedVector2Array([Vector2(x - 40, 428), Vector2(x + 40, 428), Vector2(x + 24, 462), Vector2(x - 24, 462)]), Color("4a3a48"))
				for j in 5:
					var h := 44.0 + 22.0 * sin(clock * 11.0 + j * 2.1 + x)
					var fx0: float = x - 30 + j * 15
					draw_colored_polygon(PackedVector2Array([Vector2(fx0 - 12, 430), Vector2(fx0 + sin(clock * 8 + j) * 6, 430 - h), Vector2(fx0 + 12, 430)]), [Color("ff5a2a"), Color("ffb03a"), Color("ffe66b")][j % 3])
		"wind":
			for i in 14:
				var y := 110.0 + (i * 61) % 320
				var x := fposmod(i * 97.0 + clock * gust * 7.0, 1160.0) - 100.0
				draw_line(Vector2(x, y), Vector2(x + gust * 0.9, y + sin(i) * 4.0), Color(1, 1, 1, 0.5), 3.0)

func _draw_rules_front() -> void:
	var fr := SaveSystem.lang == "fr"
	for s in stars:
		Deco.shape(self, Deco.star(s.pos, 15, clock * 20.0), Color("c8d4e8"))
	if finished or pause > 0.0:
		return
	var over := enemy.head() - Vector2(0, 30)
	if brain.telling():
		var fake := brain.step_name() == "fake"
		UiTheme.text(self, over, "?" if fake else "!", 40, Color("c8b8ff") if fake else Color("ff4a4a"), 0)
	elif brain.tired():
		UiTheme.text(self, over, "PFIOU… FRAPPE !" if fr else "PHEW... HIT HIM!", 15, Color("7dffb0"), 0)
		for i in 3:
			var k := fmod(clock * 1.6 + i * 0.33, 1.0)
			draw_circle(enemy.head() + Vector2((i - 1) * 18.0 * (1.0 + k), -10 + 26.0 * k * k), 4.0, Color(0.5, 0.85, 1.0, 1.0 - k))
	if charge > 0.0:
		Deco.glow(self, player.hand(), 52, Color("ff8a2b"))
		Deco.glow(self, player.feet - Vector2(0, 20), 52, Color("ff8a2b"))
	if rules.body == "feet":
		var h := player.hand()
		draw_line(player.chest(), h, Color("d8b070"), 4.0)
		draw_circle(h, 8, Color("d8b070"))
	elif rules.body == "fists":
		draw_circle(player.feet + Vector2(player.facing * 4, -6), 11, Color("fff4e0"))
	if rules.law == "poison":
		for i in 3:
			var k := fmod(clock * 0.7 + i * 0.33, 1.0)
			draw_arc(player.head() + Vector2((i - 1) * 16.0, -14 - k * 40), 5.0, 0, TAU, 10, Color(0.5, 1.0, 0.3, 1.0 - k), 2.5)

## Cour de dojo au soleil couchant : mont enneigé, pagode, portique, cerisier, plancher.
func _draw_place() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 200), Color("5b3a86"), Color("e8607a"))
	Deco.grad(self, Rect2(-20, 179, 1000, 200), Color("e8607a"), Color("ffd58a"))
	Deco.glow(self, Vector2(610, 232), 210, Color(1, 0.8, 0.45, 0.5))
	draw_circle(Vector2(610, 232), 78, Color("fff0b8"))
	for i in 6:
		var x := fposmod(i * 190.0 + clock * (5.0 + i % 3), 1160.0) - 100.0
		var y := 92.0 + (i * 47) % 110
		for k in 3:
			draw_colored_polygon(Deco.oval(Vector2(x + k * 34, y + (k % 2) * 7), Vector2(58, 7)), Color(1, 0.82, 0.76, 0.5))
	# mont enneigé
	draw_colored_polygon(PackedVector2Array([Vector2(60, 350), Vector2(200, 238), Vector2(268, 168), Vector2(312, 160), Vector2(352, 172), Vector2(430, 246), Vector2(590, 350)]), Color("6a4a8e"))
	draw_colored_polygon(PackedVector2Array([Vector2(312, 160), Vector2(352, 172), Vector2(430, 246), Vector2(590, 350), Vector2(400, 350)]), Color("5a3d80"))
	draw_colored_polygon(PackedVector2Array([Vector2(222, 216), Vector2(268, 168), Vector2(312, 160), Vector2(352, 172), Vector2(396, 214), Vector2(370, 206), Vector2(352, 228), Vector2(326, 204), Vector2(302, 232), Vector2(276, 206), Vector2(250, 226)]), Color("fff1ee"))
	for w in [[Color("7a4a86"), 330.0, 0.011, 20.0], [Color("56356e"), 366.0, 0.017, 16.0]]:
		var pts := PackedVector2Array()
		for i in 34:
			pts.append(Vector2(i * 30.0 - 15.0, w[1] - sin(i * 30.0 * w[2] + w[1]) * w[3] - sin(i * 1.9) * 5.0))
		pts.append(Vector2(980, 460))
		pts.append(Vector2(-20, 460))
		draw_colored_polygon(pts, w[0])
	_pagoda(Vector2(150, 404), 1.0)
	_torii(Vector2(740, 420))
	_cherry()
	# muret puis plancher
	draw_rect(Rect2(-20, 392, 1000, 34), Color("e9d9bd"))
	draw_rect(Rect2(-20, 384, 1000, 11), Color("3b2946"))
	for i in 34:
		draw_circle(Vector2(i * 30.0 - 10, 395), 7, Color("4c3658"))
	Deco.grad(self, Rect2(-20, 418, 1000, 140), Color("c98a52"), Color("7d4a30"))
	for i in 17:
		var x := (i - 8) * 74.0
		draw_line(Vector2(480 + x, 418), Vector2(480 + x * 1.7, 552), Color("5e3424"), 2.5)
	draw_line(Vector2(-20, 419), Vector2(980, 419), Color("4a2820"), 5.0)
	draw_line(Vector2(-20, 424), Vector2(980, 424), Color(1, 0.85, 0.6, 0.5), 2.0)
	for x in [60.0, 480.0, 900.0]:
		draw_line(Vector2(x, -20), Vector2(x, 92), Deco.INK, 2.0)
		Deco.lantern(self, Vector2(x + sin(clock * 1.2 + x) * 3.0, 122), 0.95, Color("ff5a3a"))

func _pagoda(b: Vector2, k: float) -> void:
	for i in 4:
		var w := (92.0 - i * 15.0) * k
		var y := b.y - i * 58.0 * k
		draw_rect(Rect2(b.x - w * 0.62, y - 44 * k, w * 1.24, 46 * k), Color("8a3242"))
		for j in 4:
			draw_rect(Rect2(b.x - w * 0.5 + j * w * 0.28, y - 34 * k, w * 0.15, 24 * k), Color("ffd88a"))
		var pts := PackedVector2Array([Vector2(b.x - w * 1.12, y - 40 * k), Vector2(b.x - w * 0.8, y - 50 * k), Vector2(b.x - w * 0.5, y - 66 * k), Vector2(b.x + w * 0.5, y - 66 * k), Vector2(b.x + w * 0.8, y - 50 * k), Vector2(b.x + w * 1.12, y - 40 * k)])
		draw_colored_polygon(pts, Color("3a2648"))
		draw_line(pts[0], pts[5], Color("22142e"), 4.0)
	draw_line(Vector2(b.x, b.y - 240 * k), Vector2(b.x, b.y - 280 * k), Color("22142e"), 5.0)
	for i in 3:
		draw_circle(Vector2(b.x, b.y - (250 + i * 10) * k), 5.0 - i, Color("d8a03a"))

func _torii(b: Vector2) -> void:
	var red := Color("c8303c")
	for s in [-1.0, 1.0]:
		Deco.shape(self, PackedVector2Array([Vector2(b.x + s * 62 - 8, b.y - 142), Vector2(b.x + s * 62 + 8, b.y - 142), Vector2(b.x + s * 70 + 9, b.y), Vector2(b.x + s * 70 - 9, b.y)]), red, Color("4a1020"), 2.5)
		draw_rect(Rect2(b.x + s * 70 - 12, b.y - 14, 24, 14), Color("2a1428"))
	Deco.shape(self, PackedVector2Array([Vector2(b.x - 88, b.y - 112), Vector2(b.x + 88, b.y - 112), Vector2(b.x + 88, b.y - 100), Vector2(b.x - 88, b.y - 100)]), red, Color("4a1020"), 2.5)
	Deco.shape(self, PackedVector2Array([Vector2(b.x - 112, b.y - 168), Vector2(b.x, b.y - 156), Vector2(b.x + 112, b.y - 168), Vector2(b.x + 100, b.y - 142), Vector2(b.x - 100, b.y - 142)]), red, Color("4a1020"), 2.5)
	draw_polyline(PackedVector2Array([Vector2(b.x - 114, b.y - 171), Vector2(b.x, b.y - 159), Vector2(b.x + 114, b.y - 171)]), Color("2a1428"), 8.0)

func _cherry() -> void:
	var bark := Color("4a2a3a")
	draw_polyline(PackedVector2Array([Vector2(980, 330), Vector2(930, 230), Vector2(880, 150), Vector2(800, 104), Vector2(730, 96)]), bark, 16.0)
	draw_polyline(PackedVector2Array([Vector2(905, 190), Vector2(850, 196), Vector2(806, 180)]), bark, 8.0)
	draw_polyline(PackedVector2Array([Vector2(870, 140), Vector2(880, 90), Vector2(850, 50)]), bark, 9.0)
	for i in 34:
		var q: Vector2 = [Vector2(735, 96), Vector2(790, 100), Vector2(850, 128), Vector2(810, 178), Vector2(852, 56), Vector2(900, 88), Vector2(930, 190)][i % 7]
		var p := q + Vector2.from_angle(i * 2.4) * (8.0 + (i * 11) % 30) + Vector2(sin(clock + i) * 1.5, 0)
		draw_circle(p, 15 + i % 6, [Color("e87aa4"), Color("f79abc"), Color("ffc2d8")][(i / 7 + i) % 3])
