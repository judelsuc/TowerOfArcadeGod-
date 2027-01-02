extends "res://styles/arena_base.gd"
## Bubble Bobble : enfermer les monstres dans des bulles, puis les faire éclater.

const INFO := {
	"title": "Bulles de Bain",
	"title_en": "Bath Time Bubbles",
	"fr": "←→ : bouger   Haut ou X : sauter   Espace : souffler une bulle",
	"en": "←→: move   Up or X: jump   Space: blow a bubble",
	"goal_fr": "Enferme chaque monstre dans une bulle, puis touche-la pour l'éclater.",
	"goal_en": "Trap every monster in a bubble, then touch it to pop it.",
}
const RULES := {
	"air": [["up", "", ""], ["sink", "les bulles tombent", "bubbles sink"], ["wind", "courants d'air", "draughts"], ["still", "bulles immobiles : saute dessus", "bubbles stay put: jump on them"]],
	"magic": [["plain", "", ""], ["water", "monstre éclaté = torrent", "popped monster = torrent"], ["bolt", "monstre éclaté = éclair devant toi", "popped monster = bolt ahead of you"], ["fire", "monstre éclaté = pluie de feu", "popped monster = rain of fire"]],
	"foes": [["mix", "", ""], ["shells", "carapaces : deux bulles", "shells: two bubbles"], ["split", "ils se coupent en deux", "they split in two"], ["bees", "abeilles", "bees"]],
	"goal": [["clear", "", ""], ["king", "20 bulles sur le roi !", "20 bubbles on the king!"], ["letters", "attrape les 6 lettres BULLES", "catch the 6 letters BUBBLE"]],
}
const KING := 20
const WORDS := {"fr": "BULLES", "en": "BUBBLE"}

const RUN := 215.0
const SWEETS := ["cherry", "cupCake", "candyRed", "candyBlue", "candyYellow", "cookiePink", "cookieChoco", "creamPink"]
const KINDS := ["mouse", "slime_normal", "ladybug", "snail"]

var bubbles: Array = []
var blow_cd := 0.0
var choco := false
var total := 0
var rules: Dictionary = {}
var streams: Array = []    # torrents, éclairs, flammes : {kind, pos, vel, t, dead}
var gust := 0.0
var king := {}
var letters := 0
var letter_t := 3.0
var back_t := 4.0

func setup(data: LevelData) -> void:
	init_arena(data, 86)
	hp = 5
	hp_max = 5
	choco = rng.randf() < 0.5
	time_left = maxf(80.0, data.params.get("bb_time", 100.0))
	total = rng.randi_range(8, 10)
	rules = data.params.rules
	match rules.foes:
		"split": total = 6
		"bees": total = 7
		"shells": total = 7
	if rules.goal != "clear":
		total = 4
	if rules.goal == "king":
		king = {"pos": Vector2(480, 200), "vel": Vector2(1, 0.6), "hp": KING, "hit": 0.0}
	for i in total:
		_arrive(i)
	pose_man()

func _arrive(i: int) -> void:
	var fly: bool = rules.foes == "bees" or rules.foes == "mix" and i % 4 == 3
	var kind: String = "bee" if fly else KINDS[rng.randi() % KINDS.size()]
	if rules.foes == "shells":
		kind = "ladybug"
	elif rules.foes == "split":
		kind = "slime_normal"
	var e := new_foe(perch(i), kind, fly)
	e.shell = rules.foes == "shells"
	e.mini = false
	foes.append(e)

func tick(delta: float) -> void:
	blow_cd = maxf(0.0, blow_cd - delta)
	run(RUN, delta)
	jump("jump", JUMP, delta)
	move(delta)
	pose_man()
	if Input.is_action_just_pressed("ui_accept") and blow_cd <= 0.0:
		Sfx.play("pluck", 0.8)
		blow_cd = 0.28
		strike(man, "punch", 0.18)
		bubbles.append({"pos": feet + Vector2(face * 22, -30), "d": face, "go": 0.42, "t": 0.0, "foe": null, "r": 12.0, "dead": false})
	var fury := 1.5 if time_left < 25.0 else 1.0
	for e in foes:
		walk_foe(e, (112.0 if e.get("angry", false) else 78.0) * fury, delta)
		if e.wait <= 0.0 and box().grow(-2).intersects(body(e)):
			hurt(e.pos.x)
	if rules.air == "wind":
		gust = sin(clock_fx * 0.8)
	_update_bubbles(delta)
	_update_streams(delta)
	if king:
		_update_king(delta, fury)
	foes = foes.filter(func(e): return not e.dead)
	update_fruits(delta, 20)
	if finished:
		return
	if rules.goal != "clear":
		_reinforce(delta)
		return
	if foes.is_empty() and not bubbles.any(func(b): return b.foe != null):
		end_t = 2.2 if end_t < 0.0 else end_t - delta
		if end_t <= 0.0 or fruits.is_empty():
			end(true, 250 + int(time_left))

## Roi et lettres : les monstres reviennent, seul le but compte.
func _reinforce(delta: float) -> void:
	back_t -= delta
	if back_t <= 0.0 and foes.size() < (4 if rules.foes != "split" else 3):
		back_t = 4.0
		_arrive(rng.randi_range(0, 7))
	if rules.goal == "letters":
		letter_t -= delta
		if letter_t <= 0.0:
			letter_t = 4.5
			bubbles.append({"pos": Vector2(rng.randf_range(130, 830), 470.0 if rules.air != "sink" else 90.0), "d": 1, "go": 0.0, "t": 0.0, "foe": null, "r": 12.0, "dead": false, "letter": true})
		if letters >= 6:
			end(true, 250 + int(time_left))
	elif king.hp <= 0:
		end(true, 250 + int(time_left))

func king_box() -> Rect2:
	return Rect2(king.pos - Vector2(40, 36), Vector2(80, 72))

## Le roi flotte et rebondit ; chaque bulle reçue le fait reculer et enrager.
func _update_king(delta: float, fury: float) -> void:
	king.hit -= delta
	var v: Vector2 = king.vel
	king.pos += v * (62.0 + 3.5 * (KING - king.hp)) * fury * delta
	if king.pos.x < 115.0 or king.pos.x > PW - 115.0:
		king.vel.x = signf(480.0 - king.pos.x)
	if king.pos.y < 90.0 or king.pos.y > 455.0:
		king.vel.y = signf(280.0 - king.pos.y) * rng.randf_range(0.4, 0.9)
	for b in bubbles:
		if b.foe == null and not b.dead and not b.has("letter") and king_box().grow(8).has_point(b.pos):
			b.dead = true
			king.hp -= 1
			king.hit = 0.25
			king.pos.x = clampf(king.pos.x + b.d * 12.0, 115.0, PW - 115.0)
			Sfx.play("bump")
			fx.burst(b.pos, Color("bff4ff"), 14, 220.0)
			if king.hp % 5 == 0 and king.hp > 0:
				# vexé, il reparaît de l'autre côté
				fx.puff(king.pos, Color(1, 0.8, 1, 0.8), 20)
				king.pos = Vector2(PW - king.pos.x, rng.randf_range(130.0, 420.0))
				fx.ring(king.pos, Color("ff9ad8"), 80.0)
				Sfx.play("teleport")
			fx.popup(king.pos + Vector2(-10, -56), str(maxi(0, king.hp)), Color("ffe36b"), 22)
			if king.hp <= 0:
				fx.boom(king.pos, 2.0)
	if king.hp > 0 and box().grow(-3).intersects(king_box().grow(-6)):
		hurt(king.pos.x)

## Ce qui jaillit d'un monstre éclaté selon la magie du jour.
func _release(p: Vector2) -> void:
	match rules.magic:
		"water":
			for i in 7:
				streams.append({"kind": "water", "pos": p + Vector2(0, -i * 9.0), "vel": Vector2(face * 250.0, 0), "t": -i * 0.05, "dead": false})
			Sfx.play("splash")
		"bolt":
			streams.append({"kind": "bolt", "pos": p, "vel": Vector2(face * 760.0, 0), "t": 0.0, "dead": false})
			Sfx.play("zap")
		"fire":
			for k in [-1.0, 0.0, 1.0]:
				streams.append({"kind": "fire", "pos": p, "vel": Vector2(k * 120.0, -120.0), "t": 0.0, "dead": false})
			Sfx.play("throw", 0.7)

func _update_streams(delta: float) -> void:
	for s in streams:
		s.t += delta
		if s.t < 0.0:
			continue
		if s.kind == "bolt":
			s.pos += s.vel * delta
			if s.pos.x < 76.0 or s.pos.x > PW - 76.0:
				s.dead = true
		else:
			s.vel.y = minf(s.vel.y + gravity * 0.8 * delta, 420.0)
			var r := slide(s.pos, s.vel, 8, 16, delta)
			s.pos = r.pos
			if r.wall != 0:
				s.vel.x = -s.vel.x
			if r.ground:
				s.vel.y = 0.0
				if s.kind == "fire":
					s.vel.x = 0.0
			if s.t > (2.0 if s.kind == "water" else 3.0):
				s.dead = true
		for e in foes:
			if not e.dead and body(e).grow(4 if s.kind != "bolt" else 12).has_point(s.pos + Vector2(0, -8 if s.kind != "bolt" else 0)):
				e.dead = true
				_catch(e.pos + Vector2(0, -14))
		if king and s.kind == "bolt" and king.hit <= 0.0 and king_box().has_point(s.pos):
			s.dead = true
			king.hp -= 2
			king.hit = 0.25
	streams = streams.filter(func(s: Dictionary) -> bool: return not s.dead)

func _catch(p: Vector2) -> void:
	GameManager.add_score(30)
	fx.popup(p + Vector2(-12, -26), "+30")
	fx.burst(p, Color("ffe36b"), 14, 200.0)
	Sfx.play("hit")
	drop_fruit(p + Vector2(0, 10), SWEETS)

## Une bulle éclate, et avec elle les bulles pleines qui la touchent.
func _pop(b: Dictionary) -> void:
	b.dead = true
	fx.burst(b.pos, Color("d8f8ff"), 14, 200.0)
	if b.has("letter"):
		letters += 1
		Sfx.play("gem", 1.0 + letters * 0.08)
		fx.popup(b.pos, WORDS[loc("fr", "en")][letters - 1], Color("ffe36b"), 30)
		return
	if b.foe != null:
		fx.shake(3.0)
		if b.foe.mini or rules.foes != "split":
			_catch(b.pos)
		else:
			for k in [-1, 1]:
				var e := new_foe(b.pos + Vector2(k * 16, 10), b.foe.kind)
				e.merge({"shell": false, "mini": true, "dir": k, "wait": 1.2}, true)
				foes.append(e)
			GameManager.add_score(15)
		_release(b.pos)
	for o in bubbles:
		if o.foe != null and not o.dead and o.go <= 0.0 and o.pos.distance_to(b.pos) < 50.0 and o.t > 0.35:
			_pop(o)

func _update_bubbles(delta: float) -> void:
	for b in bubbles:
		b.t += delta
		b.r = minf(21.0, b.r + 40.0 * delta)
		if b.go > 0.0:
			b.go -= delta
			b.pos.x += b.d * 400.0 * delta
			for e in foes:
				if b.foe == null and not b.dead and not e.dead and body(e).grow(12).has_point(b.pos):
					if e.shell:
						e.shell = false
						b.dead = true
						e.wait = 0.8
						Sfx.play("glass")
						fx.burst(e.pos + Vector2(0, -20), Color("ff8a5a"), 14, 220.0)
						continue
					b.foe = e
					b.go = 0.0
					b.t = 0.0
					e.dead = true
					Sfx.play("magic")
					fx.ring(b.pos, Color("bff4ff"), 34.0)
		else:
			# La bulle monte, puis dérive sous le plafond vers le centre.
			match rules.air:
				"still":
					b.pos.y += sin(b.t * 3.0) * 0.15
				"sink":
					b.pos.y = minf(b.pos.y + 40.0 * delta, 478.0)
				_:
					b.pos.y += -(46.0 if b.pos.y > 100.0 else 0.0) * delta + sin(b.t * 3.0) * 0.3
			b.pos.x += gust * 85.0 * delta
			if b.pos.y <= 101.0 and rules.air == "up":
				b.pos.x += signf(480.0 - b.pos.x) * 22.0 * delta
			for o in bubbles:
				if o != b and o.pos.distance_squared_to(b.pos) < 1400.0:
					b.pos += (b.pos - o.pos).normalized() * 40.0 * delta
		b.pos.x = clampf(b.pos.x, 92, PW - 92)
		if b.dead:
			continue
		if b.foe != null and b.t > 9.0:
			# Trop tard : le monstre sort, furieux.
			var e: Dictionary = b.foe
			e.dead = false
			e.angry = true
			e.pos = b.pos + Vector2(0, 14)
			e.vel = Vector2.ZERO
			e.wait = 0.4
			foes.append(e)
			b.dead = true
			fx.burst(b.pos, Color("ff7a7a"), 14)
			continue
		if b.foe == null and b.t > (5.0 if not b.has("letter") else 12.0):
			b.dead = true
			fx.burst(b.pos, Color("d8f8ff"), 5, 90.0, 2.0)
			continue
		if b.go <= 0.0 and (b.foe == null or b.t > 0.35) and box().grow(b.r * 0.7).has_point(b.pos):
			if b.foe == null and not b.has("letter") and vel.y > 0.0 and b.pos.y > feet.y - 12 and Input.is_action_pressed("jump"):
				vel.y = -JUMP * 0.95
				Sfx.play("jump", 1.3)
				fx.ring(b.pos, Color("bff4ff"), 26.0)
				continue
			_pop(b)
	bubbles = bubbles.filter(func(b): return not b.dead)

func paint() -> void:
	sky(Color("ffb3dc"), Color("ffe9c4"))
	for i in 5:
		spr("bg/cloud%d" % (i % 4 + 1), Vector2(fposmod(i * 260.0 + clock_fx * (5 + i), PW + 260) - 130, 70 + (i * 97) % 200), Vector2(190, 96), false, Color(1, 0.94, 1, 0.75))
	var dim := Color(1.0, 0.86, 0.94, 0.55)
	for i in 6:
		var x := 120.0 + i * 145.0
		var h := 120.0 + (i * 71) % 110
		tiled("candy/canePink", Rect2(x - 12, 500 - h, 24, h), Vector2(24, 40), dim)
		spr("candy/" + ["lollipopRed", "lollipopGreen", "lollipopFruitYellow"][i % 3], Vector2(x, 480 - h), Vector2(92, 92), false, dim, sin(clock_fx + i) * 0.05)
	var c := "choco" if choco else "cake"
	for w in [Rect2(0, -10, 70, 520), Rect2(890, -10, 70, 520)]:
		tiled("candy/%sCenter" % c, w, Vector2(70, 65))
		for j in 9:
			spr("candy/" + ["candyRed", "candyBlue", "candyGreen", "candyYellow"][j % 4], Vector2(w.position.x + 35, 30 + j * 60), Vector2(30, 30), false, Color.WHITE, j * 1.3)
	tiled("candy/%sMid" % c, Rect2(-8, 500, PW + 16, 60), Vector2(61, 60))
	for p: Rect2 in plats:
		var n := maxi(2, roundi(p.size.x / 44.0))
		var s := p.size.x / n
		for i in n:
			var part := "Left" if i == 0 else ("Right" if i == n - 1 else "Mid")
			draw_texture_rect(Sprites.tex(ART + "candy/%sHalf%s.png" % [c, part]), Rect2(p.position.x + i * s, p.position.y, s + 0.6, 44), false)
	draw_fruits("candy/")
	for e in foes:
		_paint_foe(e, e.pos, 40 if not e.mini else 27, Color(1, 1, 1, 0.55 if e.wait > 0 else 1.0))
		if e.shell:
			draw_arc(e.pos + Vector2(0, -18), 24, PI, TAU, 18, Color("7a4a12"), 9.0)
			draw_arc(e.pos + Vector2(0, -18), 24, PI + 0.06, TAU - 0.06, 18, Color("ffc04a"), 5.0)
	if king:
		_paint_king()
	for s in streams:
		_paint_stream(s)
	for b in bubbles:
		_paint_bubble(b)
	draw_hero()
	fx.draw(self)
	if gust != 0.0:
		for i in 20:
			var p := Vector2(fposmod(i * 173.0 - cos(clock_fx * 0.8) * 320.0, PW), 60 + (i * 71) % 430)
			draw_line(p, p - Vector2(gust * (34 + i % 4 * 12), 0), Color(1, 1, 1, 0.5), 2.5)
	draw_hearts()
	if king:
		UiTheme.bar(self, Rect2(360, 14, 240, 14), king.hp / float(KING), Color("ff5a9a"))
		draw_clock()
		return
	if rules.goal == "letters":
		var word: String = WORDS[loc("fr", "en")]
		for i in 6:
			text(Vector2(405 + i * 30, 32), word[i], 24, Color("ffe36b") if i < letters else Color(0.4, 0.2, 0.4, 0.45), 0)
		draw_clock()
		return
	var left: int = foes.size() + bubbles.filter(func(b): return b.foe != null).size()
	text(Vector2(480, 24), loc("Monstres : %d", "Monsters: %d") % left, 14, Color.WHITE, 0)
	if time_left < 25.0 and frame(2, 4) == 0 and not finished:
		text(Vector2(480, 50), loc("VITE !", "HURRY UP!"), 20, Color("ff5a7a"), 0)
	draw_clock()

func _paint_foe(e: Dictionary, p: Vector2, h: float, tint: Color) -> void:
	var angry: bool = e.get("angry", false)
	if angry:
		tint = tint * Color(1.0, 0.55, 0.55)
	var ab: String = ["a", "b"][frame(2, 9.0 if angry else 6.0, e.t)]
	stand("foes/" + ("bee_" + ab if e.fly else e.kind + "_walk_" + ab), p, h, e.dir > 0, tint)

func _paint_bubble(b: Dictionary) -> void:
	var p: Vector2 = b.pos
	var r: float = b.r * (1.0 + 0.05 * sin(b.t * 8.0))
	var col := Color("7fdcff")
	if b.has("letter"):
		r += 4.0
		col = Color("ffe36b")
		text(p + Vector2(0, 10), WORDS[loc("fr", "en")][mini(letters, 5)], 22, Color("ff5a9a"), 0)
	if b.foe != null:
		if b.t > 6.0 and frame(2, 8) == 0:
			col = Color("ff6a6a")
		_paint_foe(b.foe, p + Vector2(sin(b.t * 14) * 2, 14), 30 if not b.foe.mini else 22, Color.WHITE)
	draw_circle(p, r, Color(col, 0.28))
	draw_arc(p, r, 0, TAU, 28, Color("3a6ea8", 0.8), 3.0, true)
	draw_arc(p, r - 2, 0, TAU, 28, Color(col.lightened(0.5), 0.9), 1.5, true)
	draw_arc(p, r * 0.68, -2.7, -1.7, 8, Color(1, 1, 1, 0.95), 3.5, true)
	draw_circle(p + Vector2(r, r) * 0.42, 2.5, Color(1, 1, 1, 0.8))

func _paint_stream(s: Dictionary) -> void:
	if s.t < 0.0:
		return
	match s.kind:
		"water":
			draw_circle(s.pos + Vector2(0, -9), 12, Color("3a7ad8"))
			draw_circle(s.pos + Vector2(0, -10), 9, Color("7ac8ff"))
			draw_circle(s.pos + Vector2(-3, -13), 3, Color.WHITE)
		"bolt":
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(s.pos - Vector2(signf(s.vel.x) * i * 17.0, (9.0 if i % 2 else -9.0) * sin(clock_fx * 40.0 + i)))
			draw_polyline(pts, Color("ffe36b", 0.5), 14.0)
			draw_polyline(pts, Color.WHITE, 5.0)
		"fire":
			spr("tiles/fireball", s.pos + Vector2(0, -12 + 2 * sin(clock_fx * 18.0 + s.vel.x)), Vector2(34, 34), false, Color.WHITE, -PI / 2)

func _paint_king() -> void:
	var p: Vector2 = king.pos
	var tint := Color(1, 0.55, 0.55) if king.hit > 0.0 else Color(1.0, 0.75, 1.0)
	spr("foes/bee_" + ["a", "b"][frame(2, 12)], p, Vector2(96, 96), king.vel.x > 0, tint)
	var c := p + Vector2(0, -50)
	var pts := PackedVector2Array([c + Vector2(-20, 10), c + Vector2(-24, -12), c + Vector2(-10, -1), c + Vector2(0, -17), c + Vector2(10, -1), c + Vector2(24, -12), c + Vector2(20, 10)])
	draw_colored_polygon(pts, Color("ffd23b"))
	pts.append(pts[0])
	draw_polyline(pts, Color("7a4a12"), 3.0)
