extends "res://styles/topdown.gd"
## SteamWorld Dig, vu de côté : creuser, remonter vendre, acheter une pioche d'acier, percer la roche, trouver l'étoile.

const INFO := {
	"title": "Pioche Toujours",
	"title_en": "Dig Another Day",
	"fr": "←→ : marcher   ↑ : sauter, grimper aux murs   Espace + direction : piocher",
	"en": "←→: walk   ↑: jump, climb walls   Space + direction: dig",
	"goal_fr": "Vends du minerai pour une pioche d'acier, perce la roche violette et trouve l'étoile.",
	"goal_en": "Sell ore at the shop for a steel pick, break the purple rock and find the star.",
}

const RULES := {
	"tool": [["pick", "", ""], ["jet", "réacteur dorsal (Haut)", "jetpack (Up)"], ["wide", "foreuse géante", "giant drill"]],
	"soil": [["plain", "", ""], ["falling", "les rochers tombent", "boulders fall"], ["gas", "roches vertes = gaz", "green rocks = gas"]],
	"foes": [["beetles", "", ""], ["bats", "chauves-souris", "bats"], ["worm", "un ver géant rôde", "a giant worm roams"]],
	"lamp": [["plain", "", ""], ["weak", "lampe faible", "weak lamp"]],
	"goal": [["star", "", ""], ["relics", "rapporte 3 reliques à la boutique", "bring 3 relics back to the shop"], ["cash", "vends pour 260 $", "sell for $260"], ["rival", "un robot te fait la course", "race a digging robot"]],
}

const DIR := "res://assets/sprites/steamworlddig/"
const SKY := 4  # rangées de ciel
const HALF := Vector2(13, 20)
const RUN := 190.0
const CLIMB := 150.0
const JUMP := 400.0
const GRAVITY := 1100.0
const PRICE := 150
const SHOP := Vector2i(3, 3)
const ORES := {"coin_gold_side": 10, "gem_green": 15, "gem_blue": 20, "gem_red": 30}

var time_left := 180.0
var kind := {}  # case -> sand, dirt, purple, stone, rock
var hits := {}
var ore := {}
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := 1
var floor_ok := false
var climbing := false
var dig_t := 0.0
var dig_dir := Vector2i.ZERO
var lamp := 1.0
var hp := 4
var safe_t := 0.0
var bag := 0
var bag_n := 0
var money := 0
var steel := false
var beetles: Array = []
var star := Vector2i.ZERO
var band := 0
var rules: Dictionary = {}
var fuel := 1.0
var gas := {}
var clouds: Array = []     # {pos, t}
var rolling: Array = []    # {pos, v, wait}
var worm := {"t": 9.0, "pos": Vector2.ZERO, "vel": Vector2.ZERO, "tail": []}
var relics: Array = []     # cases
var held := 0
var home_n := 0
var rival := {"c": Vector2i.ZERO, "t": 14.0, "pos": Vector2.ZERO}
var sold := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7878
	cs = 48.0
	time_left = data.params.get("sd_time", 120.0) + 70.0
	rules = data.params.rules
	_generate(clampi(data.params.get("sd_depth", 12), 10, 16) + 10)
	_extras()
	follow(pos)

func _extras() -> void:
	if rules.goal == "relics":
		# Trois reliques dans la terre tendre, chacune à son étage.
		for i in 3:
			for k in 300:
				var y := SKY + 2 + int((band - SKY - 3) * (i + rng.randf()) / 3.0)
				var c := Vector2i(rng.randi_range(1, w - 2), y)
				if cell(c) == WALL and kind[c] != "rock" and relics.all(func(q): return absi(q.x - c.x) > 4):
					ore.erase(c)
					relics.append(c)
					break
	if rules.soil == "gas":
		for k in 500:
			var c := Vector2i(rng.randi_range(0, w - 1), rng.randi_range(SKY + 1, h - 2))
			if gas.size() < 42 and cell(c) == WALL and not kind[c] in ["rock", "stone"] and not ore.has(c) and not c in relics:
				gas[c] = true
	if rules.foes == "bats":
		for b in beetles:
			b["bat"] = true
	elif rules.foes == "worm":
		beetles.clear()
	if rules.goal == "rival":
		rival.c = Vector2i(w - 3, SKY - 1)
		rival.pos = center(rival.c)

func _hurt(from_x: float, n := 1) -> void:
	if safe_t > 0.0:
		return
	hp -= n
	safe_t = 1.3
	vel = Vector2(260.0 * (1.0 if pos.x > from_x else -1.0), -220.0)
	fx.shake(6.0)
	fx.burst(pos, Color("ff5a5a"), 10)

func _dangers(delta: float) -> void:
	for q in clouds:
		q.t -= delta
		if q.pos.distance_to(pos) < 52.0 and q.t < 4.2:
			_hurt(q.pos.x)
	clouds = clouds.filter(func(q): return q.t > 0.0)
	if rules.soil == "falling":
		_boulders(delta)
	if rules.foes == "worm":
		_worm(delta)
	if rules.goal == "rival" and not finished:
		rival.t -= delta
		rival.pos = (rival.pos as Vector2).lerp(center(rival.c), 1.0 - exp(-6.0 * delta))
		if rival.t <= 0.0:
			rival.t = 5.0
			var c: Vector2i = rival.c
			if c.y < star.y:
				c.y += 1
			elif c.x != star.x:
				c.x += signi(star.x - c.x)
			rival.c = c
			if cell(c) == WALL:
				fx.burst(center(c), Color("dc7d4c"), 10, 190.0, 5.0)
				_empty(c)
				gas.erase(c)
			if c == star:
				finished = true
				fx.popup(pos - Vector2(0, 50), "Trop tard !" if SaveSystem.lang == "fr" else "Too late!", Color("ff8a8a"), 20)
				level_lost.emit()

## Un rocher tient tant que la case du dessous est pleine ; sinon il tremble puis tombe.
func _boulders(delta: float) -> void:
	for y in range(maxi(SKY, cell_at(cam).y - 2), mini(h - 1, cell_at(cam + VIEW).y + 1)):
		for x in w:
			var c := Vector2i(x, y)
			if kind.get(c) == "rock" and cell(c + Vector2i.DOWN) == FLOOR:
				_empty(c)
				rolling.append({"pos": center(c), "v": 0.0, "wait": 0.9})
				Sfx.play("tick", 0.5)
	for r in rolling:
		if r.wait > 0.0:
			r.wait -= delta
			continue
		r.v = minf(r.v + 900.0 * delta, 560.0)
		r.pos.y += r.v * delta
		if absf(r.pos.x - pos.x) < 32.0 and absf(r.pos.y - pos.y) < 40.0 and r.pos.y < pos.y + 10.0:
			_hurt(r.pos.x)
			fx.burst(r.pos, Color("aab6bd"), 18, 200.0, 5.0)
			r["dead"] = true
		for b in beetles.duplicate():
			if b.pos.distance_to(r.pos) < 36.0:
				beetles.erase(b)
				GameManager.add_score(25)
				fx.popup(b.pos, "+25")
		if solid(cell_at(r.pos + Vector2(0, 24.0))):
			r["dead"] = true
			fx.burst(r.pos, Color("aab6bd"), 18, 200.0, 5.0)
			fx.shake(4.0)
			Sfx.play("drop", 0.6)
	rolling = rolling.filter(func(r): return not r.has("dead"))

## Le ver traverse l'écran en ondulant, après un grondement.
func _worm(delta: float) -> void:
	worm.t -= delta
	if worm.t <= 0.0 and worm.vel == Vector2.ZERO:
		if pos.y < (SKY + 1) * cs:
			worm.t = 2.0
			return
		var s := 1.0 if rng.randf() < 0.5 else -1.0
		worm.pos = Vector2(pos.x - s * 620.0, pos.y)
		worm.vel = Vector2(s * 210.0, 0)
		worm.tail = []
		fx.shake(4.0)
		Sfx.play("bigboom", 0.5)
	if worm.vel == Vector2.ZERO:
		return
	worm.pos += worm.vel * delta
	worm.pos.y = maxf(worm.pos.y + cos(anim_t * 2.4) * 60.0 * delta, (SKY + 1) * cs)
	worm.tail.push_front(worm.pos)
	if worm.tail.size() > 70:
		worm.tail.pop_back()
	for i in range(0, worm.tail.size(), 8):
		if pos.distance_to(worm.tail[i]) < 36.0:
			_hurt(worm.tail[i].x)
			break
	if absf(worm.pos.x - pos.x) > 900.0 and signf(worm.pos.x - pos.x) == signf(worm.vel.x):
		worm.vel = Vector2.ZERO
		worm.t = rng.randf_range(7.0, 10.0)

func _generate(depth: int) -> void:
	w = 20
	h = SKY + depth
	band = SKY + int(depth * 0.6)
	for y in h:
		var row: Array = []
		for x in w:
			row.append(FLOOR if y < SKY else WALL)
			if y >= SKY:
				kind[Vector2i(x, y)] = "stone" if y == band else ("sand" if y < SKY + depth * 0.3 else ("dirt" if y < band else "purple"))
		grid.append(row)
	# Rochers isolés : on peut toujours les contourner.
	for i in 40:
		var c := Vector2i(rng.randi_range(1, w - 2), rng.randi_range(SKY + 1, h - 2))
		var alone := absi(c.y - band) > 1
		for y in range(-1, 2):
			for x in range(-1, 2):
				alone = alone and kind.get(c + Vector2i(x, y)) != "rock"
		if alone:
			kind[c] = "rock"
	star = Vector2i(rng.randi_range(3, w - 4), h - 2)
	for x in range(-1, 2):
		_empty(star + Vector2i(x, 0))
	# Poches avec un scarabée.
	for i in 5:
		var c := Vector2i(rng.randi_range(2, w - 6), rng.randi_range(SKY + 2, h - 4))
		if absi(c.y - band) > 1:
			for x in 4:
				_empty(c + Vector2i(x, 0))
			beetles.append({"pos": center(c + Vector2i(1, 0)), "dir": 1, "hp": 2, "hit": 0.0})
	var value := 0
	var tries := 0
	while (value < PRICE * (2.6 if rules.goal == "cash" else 1.8) or ore.size() < 16) and tries < 900:
		tries += 1
		var c := Vector2i(rng.randi_range(0, w - 1), rng.randi_range(SKY + 1, band - 1))
		if cell(c) == WALL and kind[c] != "rock" and not ore.has(c):
			var low := float(c.y - SKY) / (band - SKY)
			ore[c] = ["coin_gold_side", "gem_green", "gem_blue"][clampi(int(low * 2.2 + rng.randf() * 0.8), 0, 2)]
			value += ORES[ore[c]]
	for i in 8:
		var c := Vector2i(rng.randi_range(0, w - 1), rng.randi_range(band + 1, h - 1))
		if cell(c) == WALL and kind[c] != "rock":
			ore[c] = "gem_red"
	pos = Vector2((SHOP.x + 4.5) * cs, SKY * cs - HALF.y)

func _empty(c: Vector2i) -> void:
	grid[c.y][c.x] = FLOOR
	kind.erase(c)
	ore.erase(c)

func cell(c: Vector2i) -> int:
	return FLOOR if c.y < 0 and c.x >= 0 and c.x < w else super.cell(c)

func _blocked(p: Vector2) -> bool:
	for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)]:
		if solid(cell_at(p + o * (HALF - Vector2(0.1, 0.1)))):
			return true
	return false

func wall_side(p: Vector2) -> int:
	for s in [facing, -facing]:
		if _blocked(p + Vector2(s * 4.0, 0)):
			return s
	return 0

func can_break(c: Vector2i) -> bool:
	return cell(c) == WALL and kind.has(c) and kind[c] != "rock" and (steel or kind[c] != "stone")

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	safe_t -= delta
	dig_t -= delta
	var under := pos.y > (SKY + 1) * cs
	lamp = maxf(0.0, lamp - delta / (26.0 if rules.lamp == "weak" else 70.0)) if under else minf(1.0, lamp + delta * 1.5)
	_move(delta)
	if Input.is_action_pressed("ui_accept") and dig_t <= 0.0:
		_dig()
	_beetles(delta)
	_shop()
	_dangers(delta)
	follow(pos, delta)
	cam.y = maxf(cam.y, 0.0)
	if finished:
		return
	if rules.goal in ["relics", "cash"]:
		if home_n >= 3 or rules.goal == "cash" and sold >= 260:
			finished = true
			GameManager.add_score(150 + int(time_left / 2.0))
			Sfx.play("ok")
			fx.burst(pos, Color("ffe66b"), 40)
			level_won.emit()
	elif pos.distance_to(center(star)) < 34.0:
		finished = true
		GameManager.add_score(150 + int(time_left / 2.0))
		Sfx.play("ok")
		fx.ring(center(star), Color("ffe66b"), 160.0)
		fx.burst(center(star), Color("ffe66b"), 40)
		level_won.emit()
	if not finished and (hp <= 0 or time_left <= 0.0):
		finished = true
		fx.boom(pos, 0.9)
		level_lost.emit()

func _move(delta: float) -> void:
	var ax := Input.get_axis("ui_left", "ui_right")
	if absf(ax) > 0.3:
		facing = 1 if ax > 0 else -1
		vel.x = move_toward(vel.x, signf(ax) * RUN, 1600.0 * delta)
	else:
		vel.x = move_toward(vel.x, 0.0, 2200.0 * delta)
	floor_ok = _blocked(pos + Vector2(0, 2))
	var side := wall_side(pos)
	var fly := false
	if rules.tool == "jet":
		fuel = minf(1.0, fuel + delta * (1.4 if floor_ok else 0.0))
		fly = Input.is_action_pressed("ui_up") and fuel > 0.0
		side = 0
	climbing = Input.is_action_pressed("ui_up") and side != 0 and not (floor_ok and _blocked(pos - Vector2(0, 6)))
	if Input.is_action_just_pressed("ui_up") and floor_ok:
		vel.y = -JUMP
		Sfx.play("jump")
		fx.puff(pos + Vector2(0, 20), Color(1, 0.9, 0.7, 0.5), 3)
	elif fly:
		fuel = maxf(0.0, fuel - delta * 0.17)
		vel.y = move_toward(vel.y, -230.0, 1900.0 * delta)
		if fmod(anim_t, 0.06) < delta:
			fx.puff(pos + Vector2(-facing * 10, 20), Color("ffb040"), 2)
	elif climbing and vel.y > -CLIMB:
		vel.y = -CLIMB
	elif side != 0 and absf(ax) > 0.3 and vel.y > 60.0:
		vel.y = 60.0  # glisse le long du mur
	else:
		vel.y = minf(vel.y + GRAVITY * delta, 620.0)
	var step := vel * delta
	var n := int(ceilf(maxf(absf(step.x), absf(step.y)) / 4.0))
	for i in n:
		if not _blocked(pos + Vector2(step.x / n, 0)):
			pos.x += step.x / n
		else:
			vel.x = 0.0
		if not _blocked(pos + Vector2(0, step.y / n)):
			pos.y += step.y / n
		else:
			if step.y > 0.0:
				pos.y = floorf((pos.y + HALF.y + 4.0) / cs) * cs - HALF.y
			vel.y = 0.0
			step.y = 0.0

func _dig() -> void:
	dig_t = 0.24 if steel else 0.29
	dig_dir = Vector2i(facing, 0)
	if Input.is_action_pressed("ui_down"):
		dig_dir = Vector2i.DOWN
	elif Input.is_action_pressed("ui_up") and absf(Input.get_axis("ui_left", "ui_right")) < 0.3:
		dig_dir = Vector2i.UP
	var tip := pos + Vector2(dig_dir) * 34.0
	for b in beetles.duplicate():
		if b.pos.distance_to(tip) < 38.0:
			b.hp -= 2 if steel else 1
			b.hit = 0.12
			b.dir = signi(int(b.pos.x - pos.x)) if b.pos.x != pos.x else b.dir
			fx.burst(b.pos, Color("e2304a"), 8)
			if b.hp <= 0:
				beetles.erase(b)
				GameManager.add_score(15)
				fx.popup(b.pos, "+15")
	if rules.tool == "wide":
		dig_t *= 1.5
		for s in [-1, 1]:
			var q: Vector2i = cell_at(pos) + dig_dir + Vector2i(dig_dir.y, dig_dir.x).abs() * s
			if can_break(q) and not gas.has(q):
				_strike_cell(q)
	var c := cell_at(pos) + dig_dir
	_strike_cell(c)

func _strike_cell(c: Vector2i) -> void:
	if cell(c) != WALL or not kind.has(c):
		return
	var spark := center(c) - Vector2(dig_dir) * 22.0
	if not can_break(c):
		Sfx.play("metal", 1.2, -6.0)
		fx.burst(spark, Color("dfe8ff"), 5, 160.0, 2.5)
		if kind[c] == "stone" and int(anim_t * 4.0) % 5 == 0:
			fx.popup(spark - Vector2(0, 30), "Trop dur !" if SaveSystem.lang == "fr" else "Too hard!", Color("dfe8ff"))
		return
	hits[c] = hits.get(c, 0) + (2 if steel and kind[c] != "stone" else 1)
	var tone := {"sand": Color("f0b98a"), "dirt": Color("dc7d4c"), "purple": Color("b9c0cc"), "stone": Color("aab6bd")}[kind[c]] as Color
	Sfx.play("chop", 1.0, -4.0)
	fx.burst(spark, tone, 5, 150.0, 4.0)
	if hits[c] < (3 if kind[c] == "stone" else 2):
		return
	Sfx.play("drop", 0.8)
	fx.burst(center(c), tone, 12, 190.0, 5.0)
	fx.shake(1.5)
	if gas.has(c):
		gas.erase(c)
		clouds.append({"pos": center(c), "t": 5.0})
		Sfx.play("swish", 0.6)
	if c in relics:
		relics.erase(c)
		held += 1
		GameManager.add_score(30)
		Sfx.play("gem")
		fx.ring(center(c), Color("ffb0ff"), 60.0)
		fx.popup(center(c), "%d/3" % (held + home_n), Color("ffb0ff"))
	if ore.has(c):
		bag += ORES[ore[c]]
		bag_n += 1
		GameManager.add_score(5)
		fx.popup(center(c), "+%d $" % ORES[ore[c]], Color("ffe66b"))
	_empty(c)

func _beetles(delta: float) -> void:
	for b in beetles:
		b.hit -= delta
		if b.has("bat"):
			_bat(b, delta)
			continue
		var ahead: Vector2 = b.pos + Vector2(b.dir * 22.0, 0)
		if solid(cell_at(ahead)) or not solid(cell_at(ahead + Vector2(0, cs))):
			b.dir = -b.dir
		else:
			b.pos.x += b.dir * 55.0 * delta
		if not solid(cell_at(b.pos + Vector2(0, cs))):
			b.pos.y += 260.0 * delta
		else:
			b.pos.y = lerpf(b.pos.y, center(cell_at(b.pos)).y, 0.3)
		if b.pos.distance_to(pos) < 32.0 and safe_t <= 0.0:
			hp -= 1
			safe_t = 1.3
			vel = Vector2(260.0 * (1.0 if pos.x > b.pos.x else -1.0), -220.0)
			fx.shake(6.0)
			fx.burst(pos, Color("ff5a5a"), 10)

## Une chauve-souris dort au plafond de sa poche, puis fonce dès qu'elle te voit.
func _bat(b: Dictionary, delta: float) -> void:
	if b.pos.distance_to(pos) < 260.0 and sight(b.pos, pos):
		b["awake"] = 3.0
	b["awake"] = b.get("awake", 0.0) - delta
	if b.awake > 0.0:
		var v: Vector2 = b.pos.direction_to(pos) * 118.0 + Vector2(0, 60.0 * sin(anim_t * 9.0))
		b.pos = slide(b.pos, v * delta, 11.0)
		b.dir = 1 if pos.x > b.pos.x else -1
	if b.pos.distance_to(pos) < 30.0:
		_hurt(b.pos.x)
		b.pos = slide(b.pos, (b.pos - pos).normalized() * 26.0, 11.0)

func _shop() -> void:
	if pos.y > SKY * cs or absf(pos.x - center(SHOP).x) > 80.0:
		return
	if bag > 0:
		money += bag
		sold += bag
		fx.popup(center(SHOP) - Vector2(0, 40), "+%d $" % bag, Color("ffe66b"), 20)
		fx.burst(pos, Color("ffd84a"), 18)
		bag = 0
		bag_n = 0
	if held > 0:
		home_n += held
		held = 0
		Sfx.play("power")
		fx.popup(pos - Vector2(0, 40), "%d/3" % home_n, Color("ffb0ff"), 20)
	hp = 4
	if money >= PRICE and not steel:
		money -= PRICE
		steel = true
		GameManager.add_score(50)
		Sfx.play("power")
		fx.ring(pos, Color("9fd4ff"), 90.0)
		fx.popup(pos - Vector2(0, 50), "Pioche d'acier !" if SaveSystem.lang == "fr" else "Steel pick!", Color("9fd4ff"), 20)

func _img(name: String, p: Vector2, size := Vector2(48, 48), flip := false, tint := Color.WHITE) -> void:
	Kit.sprite(self, DIR + name + ".png", p, size, flip, tint)

func _draw() -> void:
	var o := world_origin()
	draw_set_transform(o)
	draw_rect(Rect2(cam - Vector2(20, 20), VIEW + Vector2(40, 40)), Color("bfe3ff"))
	if cam.y < SKY * cs:
		for i in 4:
			_img("background_color_desert", Vector2(128 + i * 256, SKY * cs - 74), Vector2(256, 256))
	var v := visible_cells()
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			var p := center(c)
			if y < SKY:
				continue
			if x < 0 or x >= w or y >= h:
				draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 48)), Color("2a1c2e"))
			elif cell(c) == FLOOR:
				var d := float(y - SKY) / (h - SKY)
				draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 48)), Color("6b3d2e").lerp(Color("2f2746"), d))
				if (x * 7 + y * 5) % 6 == 0:
					draw_circle(p + Vector2(8, -6), 5, Color(0, 0, 0, 0.12))
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			if not kind.has(c):
				continue
			var p := center(c)
			var k: String = kind[c]
			var soil := k
			if k == "rock":
				soil = "sand" if y < band * 0.6 else ("dirt" if y < band else "purple")
			_img(Kit.terrain(soil, cell(c + Vector2i.UP) == FLOOR, cell(c + Vector2i.DOWN) == FLOOR, cell(c + Vector2i.LEFT) == FLOOR, cell(c + Vector2i.RIGHT) == FLOOR).trim_suffix(".png"), p, Vector2(48, 48), false, Color(0.95, 0.7, 1.25) if k == "stone" else Color.WHITE)
			if k == "rock":
				_img("bricks_grey", p, Vector2(46, 46))
			if gas.has(c):
				for i in 3:
					var q := p + Vector2(-12 + i * 12, 6 * sin(anim_t * 3.0 + i * 2 + x))
					draw_circle(q, 7.0, Color("1c3a10"))
					draw_circle(q, 5.0, Color("8aff4a"))
			if c in relics:
				Kit.glow(self, p, 34, Color(1, 0.6, 1, 0.7))
				draw_circle(p + Vector2(0, 5), 13, Color("4a2040"))
				draw_circle(p + Vector2(0, 5), 11, Color("e0a0e8"))
				draw_rect(Rect2(p + Vector2(-7, -15), Vector2(14, 10)), Color("4a2040"))
				draw_rect(Rect2(p + Vector2(-5, -13), Vector2(10, 8)), Color("ffd0ff"))
				draw_line(p + Vector2(-9, 5), p + Vector2(9, 5), Color("8a4a90"), 3.0)
			if ore.has(c):
				Kit.glow(self, p, 26, Color(1, 1, 0.8, 0.45))
				_img(ore[c], p, Vector2(40, 40))
			if hits.has(c):
				for i in 3:
					var a := i * 2.1 + x
					draw_line(p, p + Vector2.from_angle(a) * 20.0, Color(0.15, 0.08, 0.1, 0.8), 2.5)
	_draw_shop()
	var sp := center(star)
	if not rules.goal in ["relics", "cash"]:
		Kit.glow(self, sp, 80 + 10 * sin(anim_t * 4.0), Color(1.0, 0.9, 0.4, 0.9))
		_img("star", sp + Vector2(0, sin(anim_t * 3.0) * 4.0), Vector2(60, 60))
	for r in rolling:
		_img("bricks_grey", r.pos + Vector2(sin(anim_t * 50.0) * 2.0 if r.wait > 0.0 else 0.0, 0), Vector2(46, 46))
	if rules.goal == "rival":
		var p: Vector2 = rival.pos
		draw_rect(Rect2(p + Vector2(-16, -20), Vector2(32, 30)), Color("2a2433"))
		draw_rect(Rect2(p + Vector2(-13, -17), Vector2(26, 24)), Color("c8443c"))
		for s in [-1, 1]:
			draw_circle(p + Vector2(s * 6, -8), 4, Color("fff09a"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-12, 10), p + Vector2(12, 10), p + Vector2(sin(anim_t * 40.0) * 3.0, 28)]), Color("aab6c8"))
	for b in beetles:
		if b.has("bat"):
			var f := 9.0 * sin(anim_t * 20.0) if b.get("awake", 0.0) > 0.0 else 10.0
			for s in [-1, 1]:
				draw_colored_polygon(PackedVector2Array([b.pos + Vector2(s * 3, -5), b.pos + Vector2(s * 26, -4 - f), b.pos + Vector2(s * 18, 6 - f * 0.3), b.pos + Vector2(s * 4, 8)]), Color("5a3a7a"))
			draw_circle(b.pos, 11, Color("2a1838"))
			draw_circle(b.pos, 9, Color(3, 3, 3) if b.hit > 0.0 else Color("8a5ab8"))
			for s in [-1, 1]:
				draw_circle(b.pos + Vector2(s * 4, -2), 2.5, Color("ffe66b"))
			continue
		_img("ladybug_walk_a" if fmod(anim_t, 0.3) < 0.15 else "ladybug_walk_b", b.pos + Vector2(0, 2), Vector2(46, 46), b.dir > 0, Color(3, 3, 3) if b.hit > 0.0 else Color.WHITE)
	if worm.vel != Vector2.ZERO:
		for i in range(worm.tail.size() - 1, -1, -8):
			var r := 30.0 - i * 0.2
			draw_circle(worm.tail[i], r + 3.0, Color("3a1420"))
			draw_circle(worm.tail[i], r, Color("e07a8a") if i / 8 % 2 else Color("f0a0a0"))
		var e: Vector2 = worm.pos + Vector2(signf(worm.vel.x) * 14, 0)
		draw_circle(e, 15, Color("3a1420"))
		for i in 6:
			draw_line(e + Vector2.from_angle(i * 1.05) * 15.0, e + Vector2.from_angle(i * 1.05) * 6.0, Color.WHITE, 4.0)
	if hp > 0 and (safe_t <= 0.0 or fmod(anim_t, 0.16) < 0.1):
		_draw_hero(o)
	if pos.y > SKY * cs:
		var under := clampf((pos.y - SKY * cs) / 200.0, 0.0, 1.0)
		var lights: Array = [[pos, (70.0 if rules.lamp == "weak" else 170.0) + (270.0 if rules.lamp == "weak" else 210.0) * lamp, 1.0]]
		if not rules.goal in ["relics", "cash"]:
			lights.append([sp, 150.0, 0.8])
		for c in relics:
			lights.append([center(c), 90.0, 0.7])
		if rules.goal == "rival":
			lights.append([rival.pos, 110.0, 0.8])
		if worm.vel != Vector2.ZERO:
			lights.append([worm.pos, 190.0, 0.9])
		for x in range(0, w + 1, 2):
			if absf(cam.y) < 260.0:
				lights.append([Vector2(x * cs, (SKY - 0.5) * cs), 210.0, 1.0])
		draw_darkness(lights, Color(0.05, 0.02, 0.1, 0.86 * under))
	for q in clouds:
		for i in 7:
			draw_circle(q.pos + Vector2.from_angle(i * 0.9 + anim_t * 0.4) * (26.0 if i else 0.0), 32.0 + 4.0 * sin(anim_t * 3.0 + i), Color(0.45, 0.9, 0.2, 0.22 * minf(1.0, q.t)))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0, 0, 960, 50), Color(0.12, 0.06, 0.12, 0.6))
	for i in 4:
		_img("heart", Vector2(26 + i * 30, 26), Vector2(40, 40), false, Color.WHITE if i < hp else Color(0.1, 0.1, 0.2, 0.6))
	_img("coin_gold", Vector2(170, 26), Vector2(40, 40))
	UiTheme.text(self, Vector2(192, 33), "%d$" % money if steel else "%d/%d$" % [money, PRICE], 15, Color("ffe66b"))
	UiTheme.text(self, Vector2(310, 33), ("Sac %d$" if SaveSystem.lang == "fr" else "Bag %d$") % bag, 15)
	UiTheme.bar(self, Rect2(450, 18, 130, 14), lamp, Color("ffb84d"))
	UiTheme.text(self, Vector2(590, 33), "Lampe" if SaveSystem.lang == "fr" else "Lamp", 12, Color("ffb84d"))
	UiTheme.text(self, Vector2(944, 33), "%d s" % ceili(time_left), 15, Color("ff6b6b") if time_left < 25 else Color.WHITE, 1)
	var fr := SaveSystem.lang == "fr"
	if rules.tool == "jet":
		UiTheme.bar(self, Rect2(660, 18, 90, 14), fuel, Color("ff8a4a"))
		UiTheme.text(self, Vector2(758, 33), "Jet", 12, Color("ff8a4a"))
	var tip := ""
	if rules.goal == "relics":
		tip = ("Reliques %d/3, remonte-les à la boutique" if fr else "Relics %d/3, bring them up to the shop") % (held + home_n)
	elif rules.goal == "cash":
		tip = ("Vendu : %d/260 $" if fr else "Sold: %d/260 $") % sold
	elif rules.goal == "rival" and not steel and money + bag < PRICE:
		tip = ("Le robot est à %d cases de l'étoile" if fr else "The robot is %d blocks from the star") % (absi(rival.c.x - star.x) + star.y - rival.c.y)
	elif steel:
		tip = "Perce la roche violette et descends jusqu'à l'étoile" if SaveSystem.lang == "fr" else "Break the purple rock and go down to the star"
	elif money + bag >= PRICE:
		tip = "Remonte vendre à la boutique !" if SaveSystem.lang == "fr" else "Go back up and sell at the shop!"
	if tip:
		UiTheme.text(self, Vector2(480, 64), tip, 13, Color("9fffb0"), 0)

func _draw_shop() -> void:
	var p := center(SHOP)
	if cam.y > SKY * cs:
		return
	for x in range(-1, 2):
		for y in range(-1, 1):
			_img("brick_brown", p + Vector2(x, y) * 48.0)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-88, -70), p + Vector2(88, -70), p + Vector2(62, -104), p + Vector2(-62, -104)]), Color("8a3b2e"))
	for i in 8:
		draw_colored_polygon(PackedVector2Array([p + Vector2(-88 + i * 22, -72), p + Vector2(-66 + i * 22, -72), p + Vector2(-66 + i * 22, -52), p + Vector2(-77 + i * 22, -44), p + Vector2(-88 + i * 22, -52)]), Color("fff3dc") if i % 2 else Color("e2543c"))
	_img("door_closed_top", p + Vector2(0, -48))
	_img("door_closed", p)
	_img("window", p + Vector2(-48, -4), Vector2(44, 44))
	_img("coin_gold", p + Vector2(50, -4), Vector2(52, 52))
	_img("sign", p + Vector2(118, 0))
	_img("cactus", Vector2(15.5 * cs, p.y))

func _draw_hero(o: Vector2) -> void:
	Kit.glow(self, pos + Vector2(0, 18), 20, Color(0, 0, 0, 0.4))
	var img := "character_beige_idle"
	if safe_t > 1.0:
		img = "character_beige_hit"
	elif climbing:
		img = "character_beige_climb_a" if fmod(anim_t, 0.3) < 0.15 else "character_beige_climb_b"
	elif not floor_ok:
		img = "character_beige_jump"
	elif absf(vel.x) > 20.0:
		img = "character_beige_walk_a" if fmod(anim_t, 0.26) < 0.13 else "character_beige_walk_b"
	# Les images ont de la marge : 62 px de haut pour un corps de 40.
	_img(img, pos + Vector2(0, -10), Vector2(62, 62), facing < 0)
	if climbing:
		return
	var a := 0.4
	if dig_t > 0.0:
		a = Vector2(dig_dir).angle() * (1.0 if facing > 0 or dig_dir.x == 0 else 0.0) + lerpf(0.5, -1.3, dig_t / 0.29)
	draw_set_transform(o + pos + Vector2(facing * 10.0, 4), a if facing > 0 else -a, Vector2(facing, 1))
	Kit.sprite(self, DIR + "pick.png", Vector2(12, -8), Vector2(30, 37), false, Color(0.7, 0.9, 1.4) if steel else Color.WHITE)
	draw_set_transform(o)
