extends StyleBase
## Lemmings : une file qui marche tout droit, un terrain qu'on creuse et qu'on bâtit, une sortie tout en bas.
## Terrain en cases de 3 px. Trois étages : creuser le premier, passer l'obstacle du deuxième, franchir l'eau du troisième.

const INFO := {
	"title": "Suivez le Guide",
	"title_en": "Follow the Leader",
	"fr": "Clic : métier en bas, puis un lemming (retoucher un barreur le libère)   Espace : accélérer",
	"en": "Click: job below, then a lemming (tap a blocker again to free it)   Space: speed up",
	"goal_fr": "Conduis assez de lemmings jusqu'à la porte. Ils marchent tout droit, même dans l'eau !",
	"goal_en": "Lead enough lemmings to the door. They walk straight on, even into water!",
}

const RULES := {
	"crowd": [["plain", "", ""], ["fast", "ils ont trop bu de café", "they had too much coffee"], ["split", "ils partent dans les deux sens", "they walk off both ways"]],
	"tool": [["pick", "", ""], ["bomb", "une bombe à la place du perçoir", "bomb instead of basher"]],
	"hazard": [["water", "", ""], ["trap", "piège à loup : passe par-dessus", "bear trap: bridge over it"], ["crumble", "sol fragile : 3 passages", "weak floor: 3 walkers max"]],
	"light": [["plain", "", ""], ["dark", "nuit noire", "pitch dark"]],
	"goal": [["quota", "", ""], ["king", "sauve le roi", "save the king"], ["most", "3 pertes au plus", "lose 3 at most"], ["rush", "le temps presse", "time is short"]],
}

const Kit := preload("res://styles/kit.gd")
const PX := 3.0
const W := 320
const H := 142
const TICK := 1.0 / 20.0
const STEEL := 2
const TALL := 9
const FATAL := 62
const BRICKS := 12
const JOBS := ["dig", "bash", "build", "block"]
const NAMES_FR := {"dig": "Creuser", "bash": "Percer", "build": "Pont", "block": "Barrer"}
const NAMES_EN := {"dig": "Dig", "bash": "Bash", "build": "Bridge", "block": "Block"}
const SKIN := {"G": "3fd05a", "S": "ffd0a8", "B": "4a63f0", "W": "ffffff", "T": "b97a3c", "K": "5a6070"}
const WALK := [["..GGG...", ".GGGGG..", "GGGSSS..", ".G.SSS..", "..BBB...", ".BBBSS..", "..BBB...", "..BBBB..", ".WB..WW."], ["..GGG...", ".GGGGG..", ".GGSSS..", ".G.SSS..", "..BBB...", "..BSB...", "..BBB...", "..BBB...", "..WWW..."], [".GGGG...", "GGGGGG..", ".GGSSS..", "...SSS..", "..BBB...", "..BBSS..", "..BBB...", ".BBBB...", ".WW.WW.."]]
const FALL := [["G.GGG.G.", ".GGGGG..", "S.SSS.S.", "S.SSS.S.", ".BBBBB..", "..BBB...", "..BBB...", ".BB.BB..", ".W...W.."], [".GGGGG..", "G.GGG.G.", "S.SSS.S.", "S.SSS.S.", ".BBBBB..", "..BBB...", "..BBB...", "..B.B...", "..W.W..."]]
const DIG := [["........", "..GGG...", ".GGGGG..", ".GSSSG..", "..SSS...", ".BBBBB..", "S.BBB.S.", "S.BBB.S.", "..W.W..."], ["..GGG...", ".GGGGG..", ".GSSSG..", "..SSS...", ".BBBBB..", ".SBBBS..", "..BBB...", "..BBB...", ".WW.WW.."]]
const BASH := [["..GGG...", ".GGGGG..", ".GGSSS..", "...SSS..", "..BBBSSS", "..BBB.KK", "..BBB...", ".BBBB...", ".WW.WW.."], [".GGG..KK", "GGGGG.S.", ".GGSSSS.", "...SSS..", "..BBB...", "..BBB...", "..BBB...", ".BBBB...", ".WW.WW.."]]
const BUILD := [["..GGG...", ".GGGGG..", ".GGSSS..", "...SSS..", "..BBBS..", "..BBBSTT", "..BBB...", ".BBBB...", ".WW.WW.."], ["........", "..GGG...", ".GGGGG..", ".GGSSS..", "..BSSS..", "..BBB...", "..BBBSS.", ".BBBB.TT", ".WW.WW.."]]
const BLOCK := [["..GGG...", ".GGGGG..", "..SSS...", "..SSS...", "SSBBBSS.", "..BBB...", "..BBB...", ".BBBBB..", "WW...WW."], ["..GGG...", ".GGGGG..", "S.SSS.S.", ".SSSSS..", "..BBB...", "..BBB...", "..BBB...", ".BBBBB..", "WW...WW."]]

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var clock := 0.0
var acc := 0.0
var ticks := 0
var time_left := 120.0
var count := 10
var quota := 5
var spawned := 0
var saved := 0
var dead := 0
var stock := {"dig": 3, "bash": 3, "build": 4, "block": 2}
var job := "dig"
var lems: Array = []
var mask := PackedByteArray()
var image: Image
var tex: ImageTexture
var back: ImageTexture
var dirty := false
var mirror := false
var hatch := Vector2i.ZERO
var door := Vector2i.ZERO
var floors: Array[int] = [34, 76, 118]
var plan := {}  # repères du niveau, en coordonnées non retournées
var hue := 0.07
var rules: Dictionary = {}
var king_in := false
var worn := 0          # passages sur le sol fragile

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1991
	texture_filter = TEXTURE_FILTER_NEAREST
	count = clampi(data.params.get("lm_count", 10), 8, 14)
	quota = clampi(data.params.get("lm_quota", 4), 3, count - 4)
	time_left = data.params.get("lm_time", 110.0) + 25.0
	rules = data.params.rules
	if rules.tool == "bomb":
		count += 3
		stock.bash = 4
	if rules.goal == "most":
		quota = count - 3 - (2 if rules.tool == "bomb" else 0)
	elif rules.goal == "rush":
		time_left = 70.0
	if rules.hazard != "water":
		stock.build += 2
	if rules.hazard != "water" or rules.goal in ["king", "most"]:
		stock.block = 4
	_build()
	_paint()

## Coordonnée réelle d'un repère : le niveau peut être retourné.
func rx(x: int) -> int:
	return W - 1 - x if mirror else x

func solid(x: int, y: int) -> bool:
	if x < 0 or x >= W:
		return true
	return y >= 0 and y < H and mask[y * W + x] != 0

func _fill(x0: int, x1: int, y0: int, y1: int, v: int) -> void:
	for y in range(maxi(0, y0), mini(H, y1)):
		for x in range(maxi(0, x0), mini(W, x1)):
			mask[y * W + rx(x)] = v

func _build() -> void:
	mirror = rng.randf() < 0.5
	mask.resize(W * H)
	mask.fill(0)
	_fill(0, 6, 0, H, 1)
	_fill(W - 6, W, 0, H, 1)
	_fill(0, W, 0, 5, 1)
	for i in 2:
		_fill(0, W, floors[i], floors[i] + 9, 1)
	_fill(0, W, floors[2], H, 1)
	# Étage 1 : des plaques d'acier obligent à choisir où creuser.
	var a := rng.randi_range(70, 96)
	plan.dig_from = a
	plan.dig_to = a + 34
	_fill(20, a - 6, floors[0], floors[0] + 9, STEEL)
	_fill(a + 40, W - 8, floors[0], floors[0] + 9, STEEL)
	var h := rng.randi_range(170, 250)
	hatch = Vector2i(rx(h), 12)
	# Étage 2 : un mur à percer, ou une marche trop haute.
	plan.kind = "wall" if rng.randf() < 0.55 else "step"
	plan.x = rng.randi_range(176, 206)
	if plan.kind == "wall":
		plan.wide = rng.randi_range(12, 22)
		_fill(plan.x, plan.x + plan.wide, floors[0] + 9, floors[1], 1)
	else:
		_fill(plan.x, W, floors[1] - 13, floors[1], 1)
		stock.build = 5
	_fill(286, 306, floors[1] - 13, floors[1] + 9, 0)
	# Étage 3 : l'eau, puis parfois un dernier mur avant la porte.
	plan.gap = rng.randi_range(17, 21)
	plan.gap_x = rng.randi_range(150, 200)
	_fill(plan.gap_x, plan.gap_x + plan.gap, floors[2], H, 0)
	plan.last = rng.randf() < 0.5
	if plan.last:
		plan.last_x = rng.randi_range(80, 100)
		_fill(plan.last_x, plan.last_x + 10, floors[1] + 9, floors[2], 1)
	if rules.hazard != "water":
		plan.trap = rng.randi_range(243, 254)
	door = Vector2i(rx(rng.randi_range(26, 46)), floors[2])
	# Bosses et creux légers, sans jamais gêner la marche.
	for i in 2:
		for k in 6:
			var c := rng.randi_range(14, 280)
			if absi(c - int(plan.x)) > 34 and (i == 1 or true):
				var y: int = floors[i] - (13 if i == 1 and plan.kind == "step" and c > plan.x else 0)
				for j in 9:
					_fill(c + j, c + j + 1, y - [1, 2, 2, 3, 3, 3, 2, 2, 1][j], y, 1 if i or (c > a - 6 and c < a + 30) else STEEL)

func _noise(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 1023) / 1023.0

func _paint() -> void:
	hue = [0.07, 0.6, 0.78, 0.04][rng.randi_range(0, 3)]
	image = Image.create(W, H, false, Image.FORMAT_RGBA8)
	for x in W:
		var depth := 99
		for y in H:
			var v := mask[y * W + x]
			if v == 0:
				depth = 0
				continue
			depth += 1
			image.set_pixel(x, y, _soil(x, y, v, depth))
	tex = ImageTexture.create_from_image(image)
	# Fond : grotte lointaine en silhouettes.
	var b := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for x in W:
		var h1 := 60 + int(16 * sin(x * 0.045 + hue * 40) + 8 * sin(x * 0.13))
		var h2 := 96 + int(12 * sin(x * 0.07 + 2) + 7 * sin(x * 0.21 + hue * 9))
		var roof := 14 + int(9 * sin(x * 0.09 + 1) + 5 * sin(x * 0.31))
		for y in H:
			var c := Color.from_hsv(fposmod(hue + 0.55, 1.0), 0.55, 0.13 + 0.12 * y / H)
			if y > h1: c = Color.from_hsv(fposmod(hue + 0.52, 1.0), 0.5, 0.19)
			if y > h2 or y < roof: c = Color.from_hsv(fposmod(hue + 0.5, 1.0), 0.5, 0.13)
			if _noise(x, y) > 0.985: c = c.lightened(0.18)
			b.set_pixel(x, y, c)
	back = ImageTexture.create_from_image(b)

func _soil(x: int, y: int, v: int, depth: int) -> Color:
	var n := _noise(x, y)
	if v == STEEL:
		var edge := x % 12 == 0 or (y - 34) % 9 == 0
		var rivet := x % 12 == 2 and (y - 34) % 9 == 2
		return Color("dfe8f4") if rivet else (Color("4c586c") if edge else Color("8494ac").lightened(0.12 if y % 9 < 4 else 0.0))
	if depth <= 2 + int(_noise(x, 7) * 3.0):
		return Color("8ff05a") if depth == 1 else (Color("4fc040") if depth == 2 else Color("2f8a3a"))
	var brick := (y / 7) % 2 * 9
	var line := y % 7 == 0 or (x + brick) % 18 == 0
	var c := Color.from_hsv(hue, 0.58, 0.62 - 0.1 * float(n > 0.7) + 0.08 * float(n < 0.12))
	if y % 7 == 1:
		c = c.lightened(0.14)
	return c.darkened(0.4) if line else c

func _cut(x: int, y: int) -> bool:
	if x < 4 or x >= W - 4 or y < 4 or y >= H or mask[y * W + x] != 1:
		return false
	mask[y * W + x] = 0
	image.set_pixel(x, y, Color(0, 0, 0, 0))
	dirty = true
	return true

func _brick(x: int, y: int) -> void:
	if x < 0 or x >= W or y < 0 or y >= H or mask[y * W + x]:
		return
	mask[y * W + x] = 1
	image.set_pixel(x, y, Color("ffce6b") if x % 4 else Color("c07a32"))
	dirty = true

func _physics_process(delta: float) -> void:
	clock += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	var fast := 3.0 if Input.is_action_pressed("ui_accept") else 1.0
	time_left -= delta * fast
	acc += delta * fast
	while acc >= TICK and not finished:
		acc -= TICK
		ticks += 1
		if ticks % 26 == 10 and spawned < count:
			spawned += 1
			lems.append({"x": hatch.x, "y": hatch.y + 4, "px": hatch.x, "py": hatch.y + 4, "dir": rng_dir(), "st": "fall", "drop": 0, "n": 0, "wait": 0, "want": "", "king": rules.goal == "king" and spawned == 7})
		for l in lems.duplicate():
			_step(l)
		_check()
	if dirty:
		dirty = false
		tex.update(image)

func rng_dir() -> int:
	if rules.crowd == "split" and spawned % 2 == 0:
		return -1 if mirror else 1
	return 1 if mirror else -1  # tous partent du même côté, vers la zone à creuser

func _check() -> void:
	if saved >= quota and (rules.goal != "king" or king_in):
		finished = true
		GameManager.add_score(100 + (saved - quota) * 20 + int(time_left / 2.0))
		level_won.emit()
	elif time_left <= 0.0 or count - dead < quota or rules.goal == "king" and not king_in and spawned >= 7 and not lems.any(func(l): return l.king):
		finished = true
		level_lost.emit()

func _step(l: Dictionary) -> void:
	l.px = l.x
	l.py = l.y
	if l.y >= H - 3:
		_die(l, true)
		return
	var ground := solid(l.x, l.y + 1)
	if l.st != "fall" and l.st != "build" and not ground:
		var k := 1
		while k <= 4 and not solid(l.x, l.y + 1 + k):
			k += 1
		if k <= 4 and l.st in ["walk", "dig", "bash"]:
			l.y += k
		else:
			l.st = "fall"
			l.drop = 0
	match l.st:
		"fall":
			for i in 2:
				if solid(l.x, l.y + 1):
					if l.drop > FATAL:
						_die(l, false)
						return
					l.st = "walk"
					break
				l.y += 1
				l.drop += 1
		"walk":
			_walk(l)
			if rules.crowd == "fast" and l.st == "walk" and l in lems and ticks % 2 and solid(l.x, l.y + 1):
				_walk(l)
		"dig":
			if ticks % 2 == 0:
				var hit := false
				for x in range(-4, 5):
					hit = _cut(l.x + x, l.y + 1) or hit
				if not hit and solid(l.x, l.y + 1):
					l.st = "walk"  # acier
				elif hit and ticks % 6 == 0:
					Sfx.play("chop", 1.2, -6.0)
					fx.burst(at(l) + Vector2(0, 4), Color.from_hsv(hue, 0.55, 0.6), 4, 110.0, 3.0)
		"bash":
			_bash(l)
		"build":
			_build_step(l)
		"block":
			for o in lems:
				if o != l and o.st in ["walk", "bash", "build"] and absi(o.x - l.x) <= 4 and absi(o.y - l.y) < 9 and signi(l.x - o.x) == o.dir:
					o.dir = -o.dir
					if o.st == "build":
						o.st = "walk"
	if plan.has("trap") and l in lems:
		_hazard(l)
	if absi(l.x - door.x) <= 3 and absi(l.y + 1 - door.y) <= 4 and l.st != "fall" and l in lems:
		lems.erase(l)
		saved += 1
		king_in = king_in or l.king
		GameManager.add_score(10)
		Sfx.play("ok")
		fx.burst(px(door) - Vector2(0, 20), Color("ffe66b"), 14)
		fx.popup(px(door) - Vector2(0, 70), "%d/%d" % [saved, quota], Color("8ff05a"))

## Piège à loup ou sol fragile, au rez-de-chaussée.
func _hazard(l: Dictionary) -> void:
	var x := rx(l.x)
	var on: bool = absi(x - int(plan.trap)) <= (3 if rules.hazard == "trap" else 8) and l.y >= floors[2] - 2
	if rules.hazard == "trap":
		if on and plan.get("snap", 0) < ticks:
			plan["snap"] = ticks + 24
			Sfx.play("metal", 0.7)
			_die(l, false)
		return
	if on and not l.has("trod") and worn < 3:
		l["trod"] = true
		worn += 1
		Sfx.play("tick", 0.6)
		if worn == 3:
			Sfx.play("drop", 0.6)
			fx.shake(5.0)
			for px_ in range(int(plan.trap) - 9, int(plan.trap) + 10):
				for y in range(floors[2], H):
					_cut(rx(px_), y)

func _walk(l: Dictionary) -> void:
	var nx: int = l.x + l.dir
	var up := 0
	while up <= 4 and solid(nx, l.y - up):
		up += 1
	if up > 4 or solid(nx, l.y - up - 6):
		if l.want == "bash":
			l.want = ""
			if rules.tool == "bomb":
				_explode(l)
				return
			l.st = "bash"
			l.n = 0
			return
		l.dir = -l.dir
		return
	l.x = nx
	l.y -= up

## Le porteur de bombe saute au premier mur touché.
func _explode(l: Dictionary) -> void:
	var c := Vector2i(l.x + l.dir * 9, l.y - 6)
	for y in range(-15, 7):
		for x in range(-15, 16):
			if x * x + y * y * (1 if y < 0 else 0) < 230:
				_cut(c.x + x, c.y + y)
	fx.boom(at(l), 1.3)
	fx.shake(8.0)
	_die(l, false)

func _bash(l: Dictionary) -> void:
	l.n += 1
	if l.n % 2:
		return
	var hit := false
	for x in range(1, 5):
		for y in range(0, TALL + 1):
			hit = _cut(l.x + l.dir * x, l.y - y) or hit
	if hit and l.n % 6 == 0:
		Sfx.play("chop", 1.2, -6.0)
		fx.burst(at(l) + Vector2(l.dir * 14, -14), Color.from_hsv(hue, 0.55, 0.6), 4, 120.0, 3.0)
	if not solid(l.x + l.dir, l.y):
		l.x += l.dir
	else:
		l.dir = -l.dir
		l.st = "walk"
		return
	for x in range(1, 9):
		for y in range(1, TALL):
			if solid(l.x + l.dir * x, l.y - y):
				return
	l.st = "walk"

func _build_step(l: Dictionary) -> void:
	l.wait -= 1
	if l.wait > 0:
		return
	if l.n >= BRICKS:
		l.st = "walk"
		return
	for x in range(0, 5):
		_brick(l.x + l.dir * x, l.y)
	l.n += 1
	l.wait = 6
	if solid(l.x + l.dir * 2, l.y - 1) or solid(l.x + l.dir * 2, l.y - TALL):
		l.y -= 1
		l.st = "walk"
		return
	l.x += l.dir * 2
	l.y -= 1

func _die(l: Dictionary, water: bool) -> void:
	lems.erase(l)
	dead += 1
	if water:
		Sfx.play("splash")
		fx.burst(at(l), Color("9fe0ff"), 16, 180.0)
	else:
		Sfx.play("vanish")
		fx.burst(at(l), Color("3fd05a"), 12)
		fx.burst(at(l), Color("4a63f0"), 12)
	fx.popup(at(l) - Vector2(0, 20), "Oh non !" if SaveSystem.lang == "fr" else "Oh no!", Color("ff8a8a"))

func px(c: Vector2i) -> Vector2:
	return Vector2(c) * PX

## Milieu du corps d'un lemming à l'écran.
func at(l: Dictionary) -> Vector2:
	return Vector2(l.x + 0.5, l.y - 3.5) * PX

func button_rect(i: int) -> Rect2:
	return Rect2(14 + i * 158, 432, 148, 98)

func can(l: Dictionary, j: String) -> bool:
	return not l.king and l.st in ["walk", "bash", "build", "dig"] and l.st != j and l.want != j and stock[j] > 0

## Le lemming le plus proche du doigt qui peut encore recevoir ce métier.
func pick(p: Vector2, j: String) -> Variant:
	var best := 80.0
	var out: Variant = null
	for l in lems:
		if can(l, j):
			var d := at(l).distance_to(p) + (12.0 if l.st != "walk" or l.want else 0.0)
			if d < best:
				best = d
				out = l
	return out

func _unhandled_input(event: InputEvent) -> void:
	if finished or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var p: Vector2 = event.position
	for i in JOBS.size():
		if button_rect(i).has_point(p):
			job = JOBS[i]
			return
	if p.y > 428.0:
		return
	for o in lems:
		if o.st == "block" and at(o).distance_to(p) < 24.0:
			o.st = "walk"
			Sfx.play("click")
			fx.ring(at(o), Color("8ff05a"), 26.0)
			return
	var l: Variant = pick(p, job)
	if l == null:
		Sfx.play("error")
		fx.ring(p, Color(1, 1, 1, 0.5), 16.0)
		return
	stock[job] -= 1
	Sfx.play("click")
	fx.ring(at(l), Color("ffe66b"), 26.0)
	l.want = ""
	match job:
		"bash":
			l.st = "walk"
			l.want = "bash"  # il percera le prochain mur
		"build":
			l.st = "build"
			l.n = 0
			l.wait = 3
		_:
			l.st = job

func _pic(name: String, rows: Array, colors: Dictionary, p: Vector2, k := 3.0, flip := false, tint := Color.WHITE) -> void:
	var t := Kit.art(name, rows, colors)
	var s := t.get_size() * k
	draw_texture_rect(t, Rect2(p - s / 2.0, Vector2(-s.x if flip else s.x, s.y)), false, tint)

func _draw() -> void:
	var o := fx.offset
	draw_set_transform(o)
	draw_texture_rect(back, Rect2(-6, -6, W * PX + 12, H * PX + 12), false)
	for i in 6:
		Kit.glow(self, Vector2(90 + i * 160, 200 + 30 * sin(i * 2.0)), 110, Color.from_hsv(fposmod(hue + 0.5, 1.0), 0.5, 1.0, 0.10 + 0.03 * sin(clock + i)))
	_draw_water()
	draw_texture_rect(tex, Rect2(0, 0, W * PX, H * PX), false)
	_draw_door()
	_draw_hatch()
	if plan.has("trap"):
		_draw_trap()
	for l in lems:
		_draw_lemming(l)
	if rules.light == "dark":
		_draw_night()
	fx.draw(self, o)
	draw_set_transform(Vector2.ZERO)
	_draw_panel()

## Nuit par cases de 24 px : seuls les marcheurs, la trappe et la porte éclairent.
func _draw_night() -> void:
	var lights: Array = [[px(door) - Vector2(0, 30), 110.0], [px(hatch), 90.0], [get_local_mouse_position(), 90.0]]
	for l in lems:
		lights.append([at(l), 105.0])
	for y in 18:
		for x in 40:
			var p := Vector2(x * 24 + 12, y * 24 + 12)
			var a := 0.93
			for l in lights:
				a = minf(a, 0.93 * smoothstep(0.45, 1.0, p.distance_to(l[0]) / l[1]))
			if a > 0.02:
				draw_rect(Rect2(p - Vector2(12, 12), Vector2(24, 24)), Color(0.03, 0.02, 0.1, a))

func _draw_trap() -> void:
	var p := px(Vector2i(rx(plan.trap), floors[2]))
	if rules.hazard == "trap":
		var shut: bool = plan.get("snap", 0) > ticks
		for s in [-1, 1]:
			var a: Vector2 = p + Vector2(s * 15, -3)
			var b: Vector2 = p + Vector2(s * (3 if shut else 19), -24 if shut else -13)
			draw_line(a, b, Color("2a2433"), 9.0)
			draw_line(a, b, Color("c8d4e8"), 5.0)
			for i in 3:
				var q := a.lerp(b, 0.3 + i * 0.3)
				draw_line(q, q + Vector2(-s * 7, -3), Color.WHITE, 3.0)
		draw_rect(Rect2(p + Vector2(-17, -5), Vector2(34, 6)), Color("2a2433"))
		draw_circle(p + Vector2(0, -4), 5, Color("e2443c"))
		return
	if worn >= 3:
		draw_rect(Rect2(p + Vector2(-28, 36), Vector2(56, 40)), Color("2f7fd0"))
		draw_rect(Rect2(p + Vector2(-28, 33 + 2 * sin(clock * 3.0)), Vector2(56, 5)), Color("8fd0ff"))
		return
	draw_rect(Rect2(p + Vector2(-27, 0), Vector2(54, 9)), Color("e0a040"))
	for i in 3 + worn * 2:
		var x := -24.0 + i * 48.0 / (2 + worn * 2)
		draw_line(p + Vector2(x, 0), p + Vector2(x + 5 * sin(i * 9.0), 12 + worn * 6), Color("2a1810"), 3.0)

func _draw_water() -> void:
	var a := rx(plan.gap_x)
	var b := rx(plan.gap_x + plan.gap)
	var x0 := minf(a, b) * PX - 6.0
	var x1 := maxf(a, b) * PX + 6.0
	var top := (floors[2] + 12) * PX
	draw_rect(Rect2(x0, top, x1 - x0, 60), Color("2f7fd0"))
	var x := x0
	while x < x1:
		var h := 3.0 * roundf(1.0 + sin(clock * 3.0 + x * 0.12))
		draw_rect(Rect2(x, top - h, 6, h + 3), Color("8fd0ff"))
		draw_rect(Rect2(x, top + 15 + h, 6, 3), Color("5aa8ea"))
		x += 6.0

func _draw_door() -> void:
	var p := px(door)
	Kit.glow(self, p - Vector2(0, 24), 70 + 6 * sin(clock * 4.0), Color(1.0, 0.8, 0.3, 0.55))
	_pic("door", ["....KKKKKKKK....", "..KKRRRRRRRRKK..", ".KRRRRYYYYRRRRK.", ".KRRYYKKKKYYRRK.", "KRRYKKKKKKKKYRRK", "KRYKKDDDDDDKKYRK", "KRYKDDDDDDDDKYRK", "KRYKDDDDDDDDKYRK", "KRYKDDDDDDDDKYRK", "KRYKDDDDDDDDKYRK", "KRYKDDDDDDDDKYRK", "KRYKDDDDDDDDKYRK", "KRYKDDDDDDDDKYRK", "KKKKDDDDDDDDKKKK"], {"K": "3a2030", "R": "c8443c", "Y": "ffd84a", "D": "141022"}, p - Vector2(0, 21))
	for s in [-1, 1]:
		var f := int(clock * 8.0 + s) % 2
		_pic("flame%d" % f, [["..Y..", ".YOY.", ".ORO.", "..R..", "..T..", "..T..", "..T.."], [".Y...", ".OYY.", ".RO..", "..R..", "..T..", "..T..", "..T.."]][f], {"Y": "fff09a", "O": "ffb03a", "R": "f0602a", "T": "8a5a34"}, p + Vector2(s * 34, -20))

func _draw_hatch() -> void:
	var p := px(hatch) + Vector2(1, -6)
	_pic("hatch", ["KKKKKKKKKKKKKKKKKKKK", "KTTTTTTTTTTTTTTTTTTK", "KTLLLLLLLLLLLLLLLLTK", "KTTTTTTTTTTTTTTTTTTK", "KKKDDDDDDDDDDDDDDKKK", ".KTKDDDDDDDDDDDDKTK.", ".KTK............KTK.", "KTK..............KTK", "KTK..............KTK", "KK................KK"], {"K": "3a2418", "T": "b8743c", "L": "e0a868", "D": "141022"}, p)

func _draw_lemming(l: Dictionary) -> void:
	var k := clampf(acc / TICK, 0.0, 1.0)
	var c := Vector2(lerpf(l.px, l.x, k) + 0.5, lerpf(l.py, l.y, k) + 1.0) * PX
	var sheet: Array = {"walk": WALK, "fall": FALL, "dig": DIG, "bash": BASH, "build": BUILD, "block": BLOCK}[l.st]
	var f: int = (ticks / 3 + int(l.x) * int(l.st == "walk") * 0) % sheet.size()
	_pic("lem_%s%d" % [l.st, f], sheet[f], SKIN, c - Vector2(0, 13.5), 3.0, l.dir < 0)
	if l.king:
		var q := c - Vector2(0, 30)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-11, 3), q + Vector2(-13, -10), q + Vector2(-5, -4), q + Vector2(0, -13), q + Vector2(5, -4), q + Vector2(13, -10), q + Vector2(11, 3)]), Color("5a3a08"))
		draw_colored_polygon(PackedVector2Array([q + Vector2(-9, 1), q + Vector2(-10, -6), q + Vector2(-4, -1), q + Vector2(0, -9), q + Vector2(4, -1), q + Vector2(10, -6), q + Vector2(9, 1)]), Color("ffd84a"))
	if l.want == "bash" and rules.tool == "bomb":
		_bomb(c - Vector2(0, 36 + 2 * sin(clock * 6.0)), 8.0)
	elif l.want == "bash":
		_icon("bash", c - Vector2(0, 38 + 2 * sin(clock * 6.0)), 2.0)
	elif l.st == "build":
		UiTheme.text(self, c - Vector2(0, 32), str(BRICKS - l.n), 10, Color("ffe66b"), 0)

const ICONS := {
	"dig": ["....WW....", "....WW....", "....TT....", "....TT....", "....TT....", "...KKKK...", "...KLLK...", "...KLLK...", "....KK....", ".........."],
	"bash": ["..KKKKK...", ".KLLLLLK..", "KL..TT.LK.", "K...TT..K.", "....TT....", "....TT....", "....TT....", "....TT....", "....TT....", ".........."],
	"build": [".......YYY", ".......OOO", ".....YYY..", ".....OOO..", "...YYY....", "...OOO....", ".YYY......", ".OOO......", "YYY.......", "OOO......."],
	"block": ["...RRRR...", ".RRRRRRRR.", ".RRRRRRRR.", "RRRRRRRRRR", "RWWWWWWWWR", "RWWWWWWWWR", "RRRRRRRRRR", ".RRRRRRRR.", ".RRRRRRRR.", "...RRRR..."],
}

func _bomb(p: Vector2, r: float, tint := Color.WHITE) -> void:
	draw_circle(p, r + 2.0, Color("0c0a14"))
	draw_circle(p, r, Color("4a5068") * tint)
	draw_circle(p - Vector2(r, r) * 0.35, r * 0.3, Color("c8d4e8") * tint)
	draw_line(p + Vector2(r, -r) * 0.7, p + Vector2(r, -r) * 1.2, Color("b8743c"), r * 0.3)
	draw_circle(p + Vector2(r, -r) * 1.25, r * 0.3 * (1.0 + 0.3 * sin(clock * 20.0)), Color("ffb03a"))

func _icon(j: String, p: Vector2, k: float, tint := Color.WHITE) -> void:
	_pic("icon_" + j, ICONS[j], {"W": "ffffff", "T": "b8743c", "K": "5a6478", "L": "c8d4e8", "Y": "ffce6b", "O": "c07a32", "R": "e2443c"}, p, k, false, tint)

func _draw_panel() -> void:
	draw_rect(Rect2(0, 426, 960, 114), Color("241a33"))
	draw_rect(Rect2(0, 426, 960, 4), Color("8d74b8"))
	var fr := SaveSystem.lang == "fr"
	for i in JOBS.size():
		var j: String = JOBS[i]
		var r := button_rect(i)
		var on := job == j
		draw_rect(r, Color("5b3f8c") if on else Color("382850"))
		draw_rect(r, Color("ffe66b") if on else Color("6a5690"), false, 4.0 if on else 3.0)
		var dim := Color.WHITE if stock[j] > 0 else Color(0.4, 0.4, 0.5)
		if j == "bash" and rules.tool == "bomb":
			_bomb(r.position + Vector2(40, 44), 20.0, dim)
		else:
			_icon(j, r.position + Vector2(40, 40), 5.0, dim)
		UiTheme.text(self, r.position + Vector2(112, 50), str(stock[j]), 26, Color("ffe66b") if stock[j] > 0 else Color("7a6a90"), 0)
		UiTheme.text(self, r.position + Vector2(74, 88), ("Bombe" if fr else "Bomb") if j == "bash" and rules.tool == "bomb" else (NAMES_FR if fr else NAMES_EN)[j], 14, dim, 0)
	_pic("lem_walk0", WALK[0], SKIN, Vector2(676, 462), 4.0)
	UiTheme.text(self, Vector2(702, 470), ("Sauvés %d/%d" if fr else "Saved %d/%d") % [saved, quota], 17, Color("8ff05a") if saved else Color.WHITE)
	UiTheme.text(self, Vector2(664, 498), ("Restent %d" if fr else "Left %d") % (count - dead - saved), 13, Color("ff8a8a") if count - dead == quota else Color("c8b8e8"))
	UiTheme.text(self, Vector2(664, 524), ("Temps %d" if fr else "Time %d") % ceili(time_left), 13, Color("ff6b6b") if time_left < 20 else Color("c8b8e8"))
