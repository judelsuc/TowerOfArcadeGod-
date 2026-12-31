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

const RUN := 215.0
const SWEETS := ["cherry", "cupCake", "candyRed", "candyBlue", "candyYellow", "cookiePink", "cookieChoco", "creamPink"]
const KINDS := ["mouse", "slime_normal", "ladybug", "snail"]

var bubbles: Array = []
var blow_cd := 0.0
var choco := false
var total := 0

func setup(data: LevelData) -> void:
	init_arena(data, 86)
	hp = 4
	hp_max = 4
	choco = rng.randf() < 0.5
	time_left = maxf(80.0, data.params.get("bb_time", 100.0))
	total = rng.randi_range(6, 8)
	for i in total:
		var fly := i % 4 == 3
		foes.append(new_foe(perch(i), "bee" if fly else KINDS[rng.randi() % KINDS.size()], fly))
	pose_man()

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
	_update_bubbles(delta)
	foes = foes.filter(func(e): return not e.dead)
	update_fruits(delta, 20)
	if finished:
		return
	if foes.is_empty() and not bubbles.any(func(b): return b.foe != null):
		end_t = 2.2 if end_t < 0.0 else end_t - delta
		if end_t <= 0.0 or fruits.is_empty():
			end(true, 250 + int(time_left))

func _update_bubbles(delta: float) -> void:
	for b in bubbles:
		b.t += delta
		b.r = minf(21.0, b.r + 40.0 * delta)
		if b.go > 0.0:
			b.go -= delta
			b.pos.x += b.d * 400.0 * delta
			for e in foes:
				if b.foe == null and not e.dead and body(e).grow(12).has_point(b.pos):
					b.foe = e
					b.go = 0.0
					b.t = 0.0
					e.dead = true
					Sfx.play("magic")
					fx.ring(b.pos, Color("bff4ff"), 34.0)
		else:
			# La bulle monte, puis dérive sous le plafond vers le centre.
			b.pos.y += -(46.0 if b.pos.y > 100.0 else 0.0) * delta + sin(b.t * 3.0) * 0.3
			if b.pos.y <= 101.0:
				b.pos.x += signf(480.0 - b.pos.x) * 22.0 * delta
			for o in bubbles:
				if o != b and o.pos.distance_squared_to(b.pos) < 1400.0:
					b.pos += (b.pos - o.pos).normalized() * 40.0 * delta
		b.pos.x = clampf(b.pos.x, 92, PW - 92)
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
		if b.foe == null and b.t > 5.0:
			b.dead = true
			fx.burst(b.pos, Color("d8f8ff"), 5, 90.0, 2.0)
			continue
		if b.go <= 0.0 and (b.foe == null or b.t > 0.35) and box().grow(b.r * 0.7).has_point(b.pos):
			if b.foe == null and vel.y > 0.0 and b.pos.y > feet.y - 12 and Input.is_action_pressed("jump"):
				vel.y = -JUMP * 0.95
				Sfx.play("jump", 1.3)
				fx.ring(b.pos, Color("bff4ff"), 26.0)
				continue
			b.dead = true
			fx.burst(b.pos, Color("d8f8ff"), 14, 200.0)
			if b.foe != null:
				GameManager.add_score(30)
				fx.popup(b.pos + Vector2(-12, -26), "+30")
				fx.shake(3.0)
				drop_fruit(b.pos + Vector2(0, 10), SWEETS)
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
		_paint_foe(e, e.pos, 40, Color(1, 1, 1, 0.55 if e.wait > 0 else 1.0))
	for b in bubbles:
		_paint_bubble(b)
	draw_hero()
	fx.draw(self)
	draw_hearts()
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
	if b.foe != null:
		if b.t > 6.0 and frame(2, 8) == 0:
			col = Color("ff6a6a")
		_paint_foe(b.foe, p + Vector2(sin(b.t * 14) * 2, 14), 30, Color.WHITE)
	draw_circle(p, r, Color(col, 0.28))
	draw_arc(p, r, 0, TAU, 28, Color("3a6ea8", 0.8), 3.0, true)
	draw_arc(p, r - 2, 0, TAU, 28, Color(col.lightened(0.5), 0.9), 1.5, true)
	draw_arc(p, r * 0.68, -2.7, -1.7, 8, Color(1, 1, 1, 0.95), 3.5, true)
	draw_circle(p + Vector2(r, r) * 0.42, 2.5, Color(1, 1, 1, 0.8))
