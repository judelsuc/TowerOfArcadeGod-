extends StyleBase
## Versus fighting à la Street Fighter II : deux manches gagnantes, saut, garde, poing, pied et boule de feu.

const Fighter := preload("res://styles/fighting/fighter.gd")
const Rival := preload("res://styles/fighting/rival.gd")
const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Rue de la Castagne",
	"title_en": "Knuckle Street",
	"fr": "←→ : bouger/garde  ↑ : saut  Espace : poing  Maj : pied  X : ton coup spécial",
	"en": "←→: move/guard  ↑: jump  Space: punch  Shift: kick  X: your special",
	"goal_fr": "Gagne ! Son style se répète : pare ou saute après le « ! », punis quand il souffle.",
	"goal_en": "Win! His style repeats: guard or jump after the \"!\", punish when he catches his breath.",
}
const RULES := {
	"style": [["monk", "Le Moine : boules en rafale", "The Monk: fireball volleys"], ["wrestler", "Le Lutteur : ses prises percent la garde", "The Wrestler: grabs beat guards"],
		["acrobat", "L'Acrobate : tout vient d'en haut", "The Acrobat: all from above"], ["boxer", "Le Boxeur : rafales de poings", "The Boxer: fist flurries"],
		["mirror", "Le Miroir : il rejoue tes coups", "The Mirror: he replays your moves"], ["drunk", "L'Ivrogne : que des feintes", "The Drunk: feints galore"]],
	"street": [["dock", "", ""], ["moon", "gravité lunaire", "moon gravity"], ["scooter", "un livreur fonce : saute !", "delivery scooter: jump!"],
		["crates", "des caisses tombent", "crates fall"], ["belt", "sol roulant", "moving floor"]],
	"special": [["ball", "", ""], ["boomerang", "X : boomerang", "X: boomerang"], ["dash", "X : ruée qui traverse tout", "X: dash through anything"], ["mine", "X : pose une mine", "X: drop a mine"]],
	"law": [["rounds", "", ""], ["gauntlet", "3 rivaux, une seule vie", "3 rivals, one life"], ["fury", "blessé = coups doublés", "hurt = double damage"], ["single", "une seule longue manche", "one long round"]],
}
const FLOOR_Y := 450.0
const SPEED := 230.0
const AI_SPEED := 190.0
const BALL_SPEED := 380.0
const BALL_DMG := 8.0
const BALL_CD := 1.6
const FURY := 30.0
const STYLES := {
	"monk": {"fr": "LE MOINE", "en": "THE MONK", "gi": "e07a20", "skin": "e8b080", "slow": 1.3, "power": 1.15, "reach": 1.0, "phrases": [
		[["away", 330], ["tell", 0.3], ["cast"], ["wait", 0.55], ["cast"], ["tired", 0.5]],
		[["away", 400], ["cast"], ["wait", 0.9], ["tell", 0.3], ["cast"], ["leap"], ["kick"], ["tired", 0.9]],
		[["far", 100], ["tell", 0.3], ["kick"], ["back", 0.5]]]},
	"wrestler": {"fr": "LE LUTTEUR", "en": "THE WRESTLER", "gi": "b02a2a", "skin": "c87a4a", "slow": 1.45, "power": 1.3, "reach": 1.3, "phrases": [
		[["far", 84], ["tell", 0.5], ["grab"], ["tired", 1.0]],
		[["far", 240], ["tell", 0.5], ["rush"], ["grab"], ["tired", 1.1]],
		[["far", 110], ["tell", 0.35], ["kick"], ["far", 84], ["tell", 0.35], ["grab"], ["tired", 0.8]]]},
	"acrobat": {"fr": "L'ACROBATE", "en": "THE ACROBAT", "gi": "2fc8a8", "skin": "f0b48a", "slow": 1.2, "power": 1.15, "reach": 1.05, "phrases": [
		[["far", 260], ["tell", 0.25], ["leap"], ["kick"], ["punch"], ["tired", 0.8]],
		[["far", 200], ["hop"], ["tell", 0.25], ["kick"], ["hop"], ["tell", 0.25], ["punch"], ["tired", 0.8]],
		[["far", 240], ["leap"], ["wait", 0.1], ["hop"], ["tell", 0.3], ["kick"], ["back", 0.4]]]},
	"boxer": {"fr": "LE BOXEUR", "en": "THE BOXER", "gi": "3a3f4a", "skin": "9a5a3a", "slow": 1.15, "power": 1.15, "reach": 1.1, "phrases": [
		[["far", 80], ["tell", 0.35], ["punch"], ["punch"], ["tired", 0.7]],
		[["far", 80], ["tell", 0.35], ["punch"], ["punch"], ["punch"], ["wait", 0.3], ["punch"], ["tired", 1.0]],
		[["far", 240], ["tell", 0.35], ["rush"], ["punch"], ["punch"], ["back", 0.4]]]},
	"mirror": {"fr": "LE MIROIR", "en": "THE MIRROR", "gi": "d8e8ff", "skin": "b8d8ff", "slow": 1.3, "power": 1.3, "reach": 1.05, "phrases": [
		[["far", 90], ["tell", 0.4], ["copy", 0], ["tired", 0.6]],
		[["far", 90], ["tell", 0.35], ["copy", 2], ["copy", 1], ["copy", 0], ["tired", 1.0]],
		[["far", 240], ["tell", 0.35], ["cast"], ["far", 90], ["copy", 1], ["copy", 0], ["tired", 0.8]]]},
	"drunk": {"fr": "L'IVROGNE", "en": "THE DRUNK", "gi": "7a8a3a", "skin": "ff9a8a", "slow": 1.25, "power": 1.6, "reach": 1.1, "phrases": [
		[["far", 105], ["fake", 0.35], ["wait", 0.25], ["tell", 0.3], ["kick"], ["tired", 0.9]],
		[["far", 130], ["fake", 0.3], ["back", 0.3], ["far", 105], ["fake", 0.3], ["far", 80], ["tell", 0.3], ["punch"], ["kick"], ["tired", 1.1]],
		[["far", 150], ["fake", 0.35], ["hop"], ["wait", 0.3], ["tell", 0.3], ["punch"], ["tired", 0.7]]]},
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var player := Fighter.new()
var enemy := Fighter.new()
var wins := [0, 0]
var round_no := 1
var round_len := 45.0
var time_left := 45.0
var pause_t := 0.0
var banner := ""
var balls: Array = []
var ball_cd := [0.0, 0.0]
var sparks: Array = []
var fx := Fx.new()
var queued := ""          # touche pressée pendant l'arrêt sur image
var freeze := 0.0
var clock := 0.0
var cheer := 0.0

var rules: Dictionary = {}
var style: Dictionary = {}
var brain := Rival.new()
var ladder: Array = []     # rivaux successifs en mode « 3 rivaux »
var dash_t := 0.0
var dash_hit := false
var mines: Array = []
var scooter := {}          # {x, dir, wait}
var crates: Array = []
var event_t := 4.0
var belt := 1.0
var belt_v := 0.0
var belt_x := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5656
	palette = data.params.get("palette", {})
	rules = data.params.rules
	round_len = data.params.get("vf_time", 60.0)
	if rules.law == "single":
		round_len += 20.0
	elif rules.law == "gauntlet":
		round_len += 45.0
	var all: Array = STYLES.keys()
	var at := all.find(rules.style)
	ladder = [rules.style, all[(at + 1 + rng.randi_range(0, 1)) % all.size()], all[(at + 3 + rng.randi_range(0, 2)) % all.size()]]
	player.gi = Color("3a6fe0")
	player.belt = Color("ffd23b")
	enemy.belt = Color("f4e9d0")
	enemy.band = Color("f4e9d0")
	if rules.street == "moon":
		player.fall = 0.45
		enemy.fall = 0.45
	_new_rival(rules.style)
	_start_round()

func _new_rival(id: String) -> void:
	style = STYLES[id]
	enemy.slow = style.slow
	enemy.power = style.power
	enemy.reach_k = style.reach
	enemy.gi = Color(style.gi)
	brain.setup(enemy, player, style.phrases, rng, AI_SPEED)

func _start_round() -> void:
	player.reset(Vector2(260, FLOOR_Y), 1)
	enemy.reset(Vector2(700, FLOOR_Y), -1)
	balls.clear()
	ball_cd = [0.0, 1.0]
	time_left = round_len
	brain.restart()
	mines.clear()
	crates.clear()
	scooter = {}
	event_t = 3.5
	dash_t = 0.0
	banner = "ROUND %d" % round_no
	pause_t = 0.8

func _tapped(action: String) -> bool:
	if Input.is_action_just_pressed(action) or queued == action:
		queued = ""
		return true
	return false

func _physics_process(delta: float) -> void:
	clock += delta
	cheer = maxf(0.0, cheer - delta)
	fx.update(delta)
	freeze -= delta
	for s in sparks:
		s.t -= delta
	sparks = sparks.filter(func(s): return s.t > 0.0)
	queue_redraw()
	if freeze > 0.0 and not finished:
		for a in ["btn_b", "btn_c", "ui_accept", "ui_up"]:
			if Input.is_action_just_pressed(a):
				queued = a
		return
	if finished:
		player.update(delta)
		enemy.update(delta)
		return
	if pause_t > 0.0:
		pause_t -= delta
		player.update(delta)
		enemy.update(delta)
		if pause_t <= 0.0:
			banner = ""
			if player.hp <= 0.0 or enemy.hp <= 0.0 or time_left <= 0.0:
				var keep := [minf(100.0, player.hp + 15.0), time_left]
				if rules.law == "gauntlet":
					_new_rival(ladder[wins[0]])
				_start_round()
				if rules.law == "gauntlet":
					player.hp = keep[0]
					time_left = keep[1]
		return
	time_left -= delta
	for i in 2:
		ball_cd[i] = maxf(0.0, ball_cd[i] - delta)
	if _tapped("ui_accept"):
		if player.strike("punch"):
			brain.remember("punch")
			Snd.play(self, "swish")
	elif _tapped("btn_c"):
		if player.strike("kick"):
			brain.remember("kick")
			Snd.play(self, "swish", 0.8)
	elif _tapped("btn_b"):
		_special()
	brain.think(delta)
	_street(delta)
	dash_t -= delta
	var a: String = player.step(delta, Input.get_axis("ui_left", "ui_right"), SPEED, _tapped("ui_up"), enemy.feet.x) if dash_t <= 0.0 else player.step(delta, player.facing, 640.0, false, player.feet.x + player.facing)
	var b: String = enemy.step(delta, brain.dir, brain.speed, brain.jump, player.feet.x)
	Fighter.separate(player, enemy)
	_impact(player, enemy, a)
	_impact(enemy, player, b)
	_update_balls(delta)
	_dash_and_mines(delta)
	if player.hp <= 0.0 or enemy.hp <= 0.0 or time_left <= 0.0:
		_end_round()

## X : boule, boomerang, ruée ou mine selon la variation.
func _special() -> void:
	if ball_cd[0] > 0.0 or not player.is_free() or (not player.grounded() and rules.special != "dash"):
		return
	ball_cd[0] = BALL_CD
	match rules.special:
		"dash":
			dash_t = 0.34
			dash_hit = false
			Snd.play(self, "swish", 0.5)
		"mine":
			ball_cd[0] = 2.2
			mines = mines.slice(-1)
			mines.append({"x": clampf(player.feet.x + player.facing * 34.0, 60.0, 900.0), "t": 0.0})
			Snd.play(self, "tick", 1.4)
		_:
			player.strike("cast")
			brain.remember("cast")

func _dash_and_mines(delta: float) -> void:
	if dash_t > 0.0 and not dash_hit and absf(enemy.feet.x - player.feet.x) < 62.0 and absf(enemy.feet.y - player.feet.y) < 80.0:
		dash_hit = true
		_land(player, enemy, 11.0, 0.5, 380.0, player.facing, enemy.chest())
	for m in mines:
		m.t += delta
		if m.t > 0.5 and absf(enemy.feet.x - m.x) < 32.0 and enemy.feet.y > FLOOR_Y - 20.0:
			m.dead = true
			fx.boom(Vector2(m.x, FLOOR_Y - 20), 1.1)
			_land(player, enemy, 15.0, 0.7, 300.0, 1 if enemy.feet.x >= m.x else -1, enemy.chest(), true)
	mines = mines.filter(func(m: Dictionary) -> bool: return not m.has("dead"))

## Le décor se mêle du combat : scooter, caisses, tapis roulant. Il frappe les deux camps.
func _street(delta: float) -> void:
	event_t -= delta
	match rules.street:
		"belt":
			if event_t <= 0.0:
				event_t = 5.0
				belt = -belt
				Snd.play(self, "tick", 0.6)
			belt_v = move_toward(belt_v, belt * 105.0, 200.0 * delta)
			belt_x += belt_v * delta
			for who in [player, enemy]:
				if who.grounded():
					who.feet.x = clampf(who.feet.x + belt_v * delta, who.min_x, who.max_x)
		"scooter":
			if event_t <= 0.0:
				event_t = rng.randf_range(4.5, 7.0)
				var way := 1.0 if rng.randf() < 0.5 else -1.0
				scooter = {"x": 480.0 - way * 560.0, "dir": way, "wait": 1.1, "hit": []}
				Snd.play(self, "good", 0.5)
			if scooter.is_empty():
				return
			scooter.wait -= delta
			if scooter.wait > 0.0:
				return
			scooter.x += scooter.dir * 560.0 * delta
			if absf(scooter.x - enemy.feet.x + scooter.dir * 90.0) < 20.0 and enemy.is_free() and rng.randf() < 0.3:
				brain.jump = true
			for who in [player, enemy]:
				if not who in scooter.hit and absf(who.feet.x - scooter.x) < 46.0 and who.feet.y > FLOOR_Y - 48.0:
					scooter.hit.append(who)
					_land(enemy if who == player else player, who, 9.0, 0.5, 300.0, int(scooter.dir), who.chest(), true)
			if absf(scooter.x - 480.0) > 600.0:
				scooter = {}
		"crates":
			if event_t <= 0.0:
				event_t = rng.randf_range(2.0, 3.2)
				crates.append({"x": clampf((player.feet.x if rng.randf() < 0.6 else enemy.feet.x) + rng.randf_range(-40, 40), 90, 870), "t": 1.0, "y": -60.0})
			for c in crates:
				c.t -= delta
				if c.t <= 0.0:
					c.y += 1000.0 * delta
				for who in [player, enemy]:
					if c.y > who.feet.y - 125.0 and absf(c.x - who.feet.x) < 44.0 and not c.has("dead"):
						c.dead = true
						_land(enemy if who == player else player, who, 10.0, 0.5, 150.0, 1 if who.feet.x >= c.x else -1, who.chest(), true)
				if c.y > FLOOR_Y - 24.0:
					c.dead = true
				if c.has("dead"):
					fx.burst(Vector2(c.x, c.y), Color("c88a4a"), 14, 260.0, 6.0)
					Snd.play(self, "hit", 0.6)
			crates = crates.filter(func(c: Dictionary) -> bool: return not c.has("dead"))

func _impact(from: Fighter, to: Fighter, m: String) -> void:
	if m == "cast":
		Snd.play(self, "jump", 0.7)
		balls.append({"pos": from.feet + Vector2(from.facing * 60, -105), "dir": from.facing, "from": from, "gone": 0.0, "back": from == player and rules.special == "boomerang"})
	elif m != "" and from.reaches(m, to):
		var mv: Dictionary = Fighter.MOVES[m]
		_land(from, to, mv.dmg, mv.stun, mv.push, from.facing, Vector2(to.feet.x - from.facing * 14.0, to.feet.y - (118.0 if m == "punch" else 88.0)), m == "grab")

func _land(from: Fighter, to: Fighter, dmg: float, stun: float, push: float, dir: int, at: Vector2, pierce := false) -> void:
	dmg *= from.power
	if from == player:
		dmg *= 0.8 * (1.8 if brain.tired() else 1.0)
	if rules.law == "fury" and from.hp < FURY:
		dmg *= 2.0
	elif rules.law == "single":
		dmg *= 0.6
	elif rules.law == "gauntlet":
		dmg *= 1.9 if from == player else 0.65
	if not pierce and to.guard and to.facing == -dir:
		to.vel.x = dir * push
		to.stun = 0.12
		sparks.append({"pos": at, "t": 0.25, "col": Color("88ccff"), "r": 20.0})
		Snd.play(self, "tick", 0.5)
		return
	to.hurt(dmg, stun, dir * push)
	if to == enemy:
		brain.on_hit()
	sparks.append({"pos": at, "t": 0.25, "col": Color("ff7ad8"), "r": 30.0 + dmg * 2.0})
	fx.burst(at, Color("fff0a0"), 12, 280.0, 4.0)
	fx.shake(dmg)
	freeze = 0.05 + dmg * 0.005
	cheer = 0.6
	Snd.play(self, "hit", maxf(0.55, 1.3 - dmg * 0.05))
	if from == player:
		GameManager.add_score(int(dmg))

func _update_balls(delta: float) -> void:
	for b in balls:
		b.pos.x += b.dir * BALL_SPEED * delta
		b.gone += BALL_SPEED * delta
		if b.back and (b.gone > 360.0 or absf(b.pos.x - 480.0) > 460.0):
			b.back = false
			b.dir = -b.dir
			b.erase("struck")
			b.home = true
		var to: Fighter = enemy if b.from == player else player
		if b.has("home") and absf(b.pos.x - player.feet.x) < 26.0:
			b.dead = true
			ball_cd[0] = minf(ball_cd[0], 0.15)
		if to == player and dash_t > 0.0:
			continue
		if not b.has("struck") and absf(b.pos.x - to.feet.x) < 30.0 and to.feet.y > b.pos.y + 20.0:
			b.struck = true
			b.dead = not (b.back or b.has("home"))
			_land(b.from, to, BALL_DMG, 0.4, 240.0, b.dir, b.pos)
	for b in balls:
		for c in balls:
			if b.from != c.from and b.dir != c.dir and absf(b.pos.x - c.pos.x) < 24.0:
				b.dead = true
				c.dead = true
				sparks.append({"pos": b.pos, "t": 0.25, "col": Color.WHITE, "r": 40.0})
				Snd.play(self, "splash", 1.6)
	balls = balls.filter(func(b): return not b.get("dead", false) and b.pos.x > -30.0 and b.pos.x < 990.0)

func _end_round() -> void:
	var win := player.hp > enemy.hp
	var draw := player.hp == enemy.hp
	var loser := enemy if win else player
	var winner := player if win else enemy
	if loser.hp <= 0.0:
		Snd.play(self, "big")
		fx.shake(15.0)
		fx.ring(loser.chest(), Color.WHITE, 130.0)
		cheer = 3.0
		loser.start_ragdoll(FLOOR_Y, Vector2(winner.facing * 70, -240))
	if not draw:
		winner.set_pose(StickMan.WIN)
		wins[0 if win else 1] += 1
	banner = "K.O." if loser.hp <= 0.0 else ("TEMPS !" if SaveSystem.lang == "fr" else "TIME!")
	pause_t = 1.6
	round_no += 1
	balls.clear()
	# trois manches au plus : une égalité ne sert pas à jouer sans fin
	if rules.law == "gauntlet" and win and loser.hp <= 0.0 and wins[0] < 3:
		pause_t = 1.4
		return
	if rules.law == "gauntlet" or rules.law == "single" or wins[0] >= 2 or wins[1] >= 2 or round_no > 4:
		finished = true
		banner = ""
		if wins[0] > wins[1] and (rules.law != "gauntlet" or wins[0] >= 3):
			GameManager.add_score(300)
			level_won.emit()
		else:
			level_lost.emit()

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_harbour()
	var player_col := Color(palette.get("player", "ffee00"))
	_draw_street()
	enemy.paint(self, Color(style.skin), -fx.offset)
	player.paint(self, player_col, -fx.offset)
	_draw_signs()
	for b in balls:
		if b.from == player and rules.special == "boomerang":
			var a := clock * 22.0
			Deco.limb(self, [b.pos + Vector2.from_angle(a) * 24.0, b.pos, b.pos + Vector2.from_angle(a + 1.9) * 24.0], Color("ffd23b"), 9.0)
			continue
		var c: Color = Color("4fc3ff") if b.from == player else Color("ff8a2b")
		Deco.glow(self, b.pos, 62, Color(c, 0.7))
		for i in 4:
			var q: Vector2 = b.pos - Vector2(b.dir * (16 + i * 15), sin(clock * 30.0 + i * 2.0) * 5.0)
			draw_circle(q, 15.0 - i * 3.4, Color(c, 0.75 - i * 0.16))
		draw_circle(b.pos, 19, c)
		draw_colored_polygon(Deco.star(b.pos, 18, clock * 14.0), c.lightened(0.6))
		draw_circle(b.pos, 8, Color.WHITE)
	for s in sparks:
		Deco.impact(self, s.pos, s.r, s.t / 0.25, s.col)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	Deco.life(self, Rect2(40, 28, 360, 24), player.hp / 100.0, player.late, Color("4fd8ff") if player.hp > 30.0 else Color("ff5a4a"), true)
	Deco.life(self, Rect2(560, 28, 360, 24), enemy.hp / 100.0, enemy.late, Color("ff8a2b") if enemy.hp > 30.0 else Color("ff5a4a"), false)
	UiTheme.text(self, Vector2(44, 80), "TOI" if SaveSystem.lang == "fr" else "YOU", 14, Color("9be8ff"))
	UiTheme.text(self, Vector2(916, 80), style.fr if SaveSystem.lang == "fr" else style.en, 14, Color("ffc08a"), 1)
	UiTheme.text(self, Vector2(480, 56), "%d" % ceili(maxf(0.0, time_left)), 30, Color("ffe66b"), 0)
	for i in 2:
		if rules.law in ["rounds", "fury"]:
			_pip(Vector2(392 - i * 28, 74), wins[0] > i)
			_pip(Vector2(568 + i * 28, 74), wins[1] > i)
	if rules.law == "gauntlet":
		for i in 3:
			_pip(Vector2(392 - i * 28, 74), wins[0] > i)
	if banner != "":
		draw_colored_polygon(PackedVector2Array([Vector2(0, 176), Vector2(960, 160), Vector2(960, 236), Vector2(0, 252)]), Color(0.05, 0.02, 0.12, 0.75))
		UiTheme.text(self, Vector2(480, 228), banner, 50, Color("ffe66b"), 0)
	elif player.is_free() and ball_cd[0] <= 0.0 and clock < 8.0 and wins == [0, 0]:
		var what: Array = {"ball": ["boule", "fireball"], "boomerang": ["boomerang", "boomerang"], "dash": ["ruée", "dash"], "mine": ["mine", "mine"]}[rules.special]
		UiTheme.text(self, Vector2(44, 104), "X : %s" % what[0] if SaveSystem.lang == "fr" else "X: %s" % what[1], 14, Color.WHITE)

func _draw_street() -> void:
	match rules.street:
		"moon":
			Deco.grad(self, Rect2(-20, 420, 1000, 140), Color("c8c4d8"), Color("6a6488"))
			for i in 9:
				var c := Vector2(40 + i * 113.0, 446 + (i * 37) % 70)
				draw_colored_polygon(Deco.oval(c, Vector2(44, 9)), Color("8a84a8"))
				draw_colored_polygon(Deco.oval(c + Vector2(0, 3), Vector2(38, 6)), Color("aaa4c4"))
			Deco.ball(self, Vector2(690, 130), Vector2(52, 52), Color("3a8ae0"))
			for q in [Vector2(-16, -10), Vector2(14, 12), Vector2(20, -20)]:
				draw_colored_polygon(Deco.oval(Vector2(690, 130) + q, Vector2(17, 11), 0.5), Color("4fc86a"))
		"belt":
			draw_rect(Rect2(-20, 440, 1000, 30), Color("2a2438"))
			for i in 26:
				var x := fposmod(i * 40.0 + belt_x, 1040.0) - 40.0
				var k := 9.0 * belt
				draw_polyline(PackedVector2Array([Vector2(x - k, 446), Vector2(x + k, 455), Vector2(x - k, 464)]), Color("ffd23b"), 4.0)
	for m in mines:
		var at := Vector2(m.x, FLOOR_Y - 3)
		Deco.ball(self, at, Vector2(20, 9), Color("5a6a7a"))
		draw_circle(at - Vector2(0, 9), 5, Color("ff3a3a") if fmod(m.t, 0.4) < 0.2 else Color("6a1a1a"))
	for c in crates:
		draw_colored_polygon(Deco.oval(Vector2(c.x, FLOOR_Y + 2), Vector2(46, 11) * (1.2 - 0.5 * clampf(c.t, 0, 1))), Color(1, 0.2, 0.2, 0.55))

func _draw_signs() -> void:
	var fr := SaveSystem.lang == "fr"
	if not scooter.is_empty():
		var x: float = scooter.x
		if scooter.wait > 0.0:
			var at := 60.0 if scooter.dir > 0 else 900.0
			if fmod(clock, 0.24) < 0.16:
				Deco.shape(self, PackedVector2Array([Vector2(at - 26 * scooter.dir, 384), Vector2(at + 30 * scooter.dir, 412), Vector2(at - 26 * scooter.dir, 440)]), Color("ff4a4a"))
				UiTheme.text(self, Vector2(at, 372), "TUT !" if fr else "HONK!", 18, Color("ffe66b"), 0)
		else:
			var k: float = scooter.dir
			for s in [-30.0, 30.0]:
				Deco.ball(self, Vector2(x + s, FLOOR_Y - 12), Vector2(13, 13), Color("3a3a48"))
			Deco.limb(self, [Vector2(x - 30 * k, FLOOR_Y - 26), Vector2(x + 18 * k, FLOOR_Y - 20), Vector2(x + 30 * k, FLOOR_Y - 56)], Color("ff4f6a"), 12.0)
			Deco.box(self, Rect2(x - 34 * k - 17, FLOOR_Y - 70, 34, 32), Color("ffd23b"), 5)
			Deco.limb(self, [Vector2(x - 4 * k, FLOOR_Y - 32), Vector2(x, FLOOR_Y - 62), Vector2(x + 24 * k, FLOOR_Y - 54)], Color("3fe0ff"), 9.0)
			Deco.ball(self, Vector2(x + 3 * k, FLOOR_Y - 80), Vector2(13, 13), Color("f4f4ff"))
	for c in crates:
		if c.t <= 0.0:
			Deco.box(self, Rect2(c.x - 30, c.y - 30, 60, 60), Color("c88a4a"), 4)
			draw_line(Vector2(c.x - 24, c.y - 24), Vector2(c.x + 24, c.y + 24), Color("8a5a2a"), 7.0)
			draw_line(Vector2(c.x + 24, c.y - 24), Vector2(c.x - 24, c.y + 24), Color("8a5a2a"), 7.0)
	if dash_t > 0.0:
		for i in 4:
			Deco.glow(self, player.chest() - Vector2(player.facing * i * 34.0, 0), 50.0 - i * 8.0, Color(0.3, 0.8, 1.0, 0.8 - i * 0.15))
	if rules.law == "fury":
		for who in [player, enemy]:
			if who.hp > 0.0 and who.hp < FURY:
				Deco.glow(self, who.chest(), 80.0 + 10.0 * sin(clock * 12.0), Color(1, 0.25, 0.1, 0.7))
	if finished or pause_t > 0.0:
		return
	var over := enemy.head() - Vector2(0, 30)
	if brain.telling():
		var fake := brain.step_name() == "fake"
		var grab := brain.coming() == "grab"
		UiTheme.text(self, over, "?" if fake else ("SAUTE !" if fr else "JUMP!") if grab else "!", 22 if grab else 40, Color("c8b8ff") if fake else Color("ff4a4a"), 0)
	elif brain.tired():
		UiTheme.text(self, over, "PFIOU…" if fr else "PHEW...", 16, Color("7dffb0"), 0)
		for i in 3:
			var k := fmod(clock * 1.6 + i * 0.33, 1.0)
			draw_circle(enemy.head() + Vector2((i - 1) * 18.0 * (1.0 + k), -10 + 26.0 * k * k), 4.0, Color(0.5, 0.85, 1.0, 1.0 - k))

func _pip(p: Vector2, on: bool) -> void:
	draw_colored_polygon(Deco.star(p, 13), Deco.INK)
	draw_colored_polygon(Deco.star(p, 9.5), Color("ffd23b") if on else Color("5a5070"))

## Quai de nuit : gratte-ciel, enseignes au néon, reflets, foule et sol mouillé.
func _draw_harbour() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 330), Color("150c38"), Color("7a2a78"))
	for i in 40:
		var p := Vector2((i * 211) % 970, (i * 97) % 170)
		draw_circle(p, 1.0 + (i % 3) * 0.5, Color(1, 1, 1, 0.35 + 0.35 * absf(sin(clock + i))))
	Deco.glow(self, Vector2(250, 120), 120, Color(1, 0.85, 0.95, 0.35))
	draw_circle(Vector2(250, 120), 44, Color("ffe9d8"))
	draw_circle(Vector2(236, 108), 9, Color("f0cfc4"))
	draw_circle(Vector2(264, 134), 6, Color("f0cfc4"))
	# deux rangées d'immeubles
	for row in 2:
		for i in 13:
			var w := 74.0
			var h: float = (150.0 if row == 0 else 88.0) + (i * (73 + row * 31)) % 100
			var x := i * 78.0 - 30.0 + row * 34.0
			var c := Color("4a2468") if row == 0 else Color("241446")
			Deco.grad(self, Rect2(x, 340 - h, w, h), c, c.lightened(0.1))
			if i % 4 == row:
				draw_line(Vector2(x + w / 2, 340 - h), Vector2(x + w / 2, 310 - h), c, 4.0)
				draw_circle(Vector2(x + w / 2, 310 - h), 3.0, Color(1, 0.2, 0.3, 0.5 + 0.5 * sin(clock * 3.0 + i)))
			for ky in int(h / 17.0):
				for kx in 5:
					var n := (i * 31 + ky * 17 + kx * 7 + row * 5) % 10
					if n < 5:
						draw_rect(Rect2(x + 8 + kx * 13, 340 - h + 9 + ky * 17, 7, 9), Color([Color("ffd88a"), Color("7ae0ff"), Color("ff9ad8")][n % 3], 0.35 + 0.45 * row))
	# mer et reflets
	Deco.grad(self, Rect2(-20, 338, 1000, 60), Color("5a2470"), Color("1c1242"))
	for i in 30:
		var x := (i * 83.0) - 10.0 - 960.0 * int(i * 83.0 / 960.0)
		draw_line(Vector2(x + sin(clock * 2 + i) * 7, 344 + (i * 13) % 44), Vector2(x + 34 + sin(clock * 2 + i) * 7, 344 + (i * 13) % 44), Color([Color("ff7ad8"), Color("6ae0ff"), Color("ffd88a")][i % 3], 0.4), 2.5)
	# hangars avec enseignes
	_shop(Rect2(-20, 214, 214, 190), Color("3a2258"), Color("ff4fa8"), "RAMEN")
	_shop(Rect2(770, 200, 214, 204), Color("1f2a5a"), Color("3fe0ff"), "HOTEL")
	# foule derrière la barrière
	for i in 27:
		var x := 176.0 + i * 23.0
		var up := absf(sin(clock * (8.0 if cheer > 0.0 else 2.0) + i * 1.7)) * (11.0 if cheer > 0.0 else 2.5)
		var c := Color.from_hsv(fmod(0.72 + (i * 5 % 9) * 0.035, 1.0), 0.45, 0.42 + (i % 3) * 0.06)
		var p := Vector2(x, 374.0 - up + (i % 2) * 7)
		draw_circle(p + Vector2(0, 24), 14, c)
		draw_circle(p, 9.5, Color("c98a70").darkened(0.25 + (i % 4) * 0.12))
		draw_arc(p, 8.5, PI, TAU, 8, c.darkened(0.55), 5.0)
		if cheer > 0.0 and i % 2 == 0:
			draw_line(p + Vector2(10, 18), p + Vector2(15, -14), c, 5.0)
	for y in [394.0, 408.0]:
		draw_line(Vector2(176, y), Vector2(790, y), Color("c9b8e8"), 4.0)
	for i in 9:
		draw_line(Vector2(182 + i * 75.0, 388), Vector2(182 + i * 75.0, 424), Color("9a8ac0"), 6.0)
	# quai mouillé
	Deco.grad(self, Rect2(-20, 420, 1000, 140), Color("4a3a78"), Color("1d1638"))
	for i in 15:
		var x := (i - 7) * 86.0
		draw_line(Vector2(480 + x, 420), Vector2(480 + x * 1.8, 552), Color("251c48"), 2.5)
	for y in [446.0, 486.0]:
		draw_line(Vector2(-20, y), Vector2(980, y), Color("251c48"), 2.5)
	for q in [[90.0, "ff4fa8"], [880.0, "3fe0ff"], [480.0, "ffd88a"]]:
		draw_colored_polygon(Deco.oval(Vector2(q[0], 490), Vector2(150, 26)), Color(Color(q[1]), 0.13 + 0.04 * sin(clock * 5.0 + q[0])))
		draw_colored_polygon(Deco.oval(Vector2(q[0], 486), Vector2(80, 13)), Color(Color(q[1]), 0.2))
	draw_line(Vector2(-20, 421), Vector2(980, 421), Color("ffd23b"), 5.0)
	for i in 25:
		draw_colored_polygon(PackedVector2Array([Vector2(i * 40.0, 418), Vector2(i * 40.0 + 18, 418), Vector2(i * 40.0 + 10, 424), Vector2(i * 40.0 - 8, 424)]), Deco.INK)

func _shop(r: Rect2, col: Color, neon: Color, word: String) -> void:
	Deco.grad(self, r, col.lightened(0.08), col.darkened(0.2))
	for i in int(r.size.x / 18.0):
		draw_line(Vector2(r.position.x + i * 18.0, r.position.y), Vector2(r.position.x + i * 18.0, r.end.y), Color(0, 0, 0, 0.16), 3.0)
	draw_rect(Rect2(r.position - Vector2(6, 8), Vector2(r.size.x + 12, 13)), col.darkened(0.5))
	var c := r.get_center()
	var on := 1.0 if fmod(clock + c.x, 5.0) > 0.18 else 0.4
	Deco.glow(self, Vector2(c.x, r.position.y + 42), 120, Color(neon, 0.35 * on))
	Deco.box(self, Rect2(c.x - 72, r.position.y + 18, 144, 46), Color("120a26"), 8, Color(neon, on), 4)
	UiTheme.text(self, Vector2(c.x, r.position.y + 51), word, 22, Color(neon.lightened(0.45), on), 0)
	# porte éclairée et caisses
	Deco.grad(self, Rect2(c.x - 30, r.end.y - 92, 60, 92), Color("ffd88a"), Color("ff9a5a"))
	draw_rect(Rect2(c.x - 3, r.end.y - 92, 6, 92), col.darkened(0.4))
	for i in 5:
		draw_colored_polygon(PackedVector2Array([Vector2(c.x - 42 + i * 17, r.end.y - 106), Vector2(c.x - 25 + i * 17, r.end.y - 106), Vector2(c.x - 27 + i * 17, r.end.y - 80), Vector2(c.x - 40 + i * 17, r.end.y - 80)]), neon if i % 2 == 0 else Color("fff4e0"))
