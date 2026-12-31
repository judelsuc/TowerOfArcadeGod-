extends StyleBase
## Socle des jeux de plateforme vus de côté : déplacement avec collisions, saut, vie, chrono, dessin.
## Un jeu redéfinit tick(delta) et paint(). `feet` est la position des pieds, dans le monde.

const PW := 960.0
const PH := 540.0
const FOE := Color("ff5a5a")
const ART := "res://assets/sprites/plateforme/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var man_scale := 0.6
var cam := Vector2.ZERO
var fx := Fx.new()

var feet := Vector2.ZERO
var vel := Vector2.ZERO
var face := 1
var on_ground := false
var touching := 0        # mur touché à cette image : -1, 0, 1
var roof = null          # Rect2 heurté par la tête à cette image
var hw := 10.0           # demi-largeur du corps
var tall := 52.0         # hauteur du corps
var gravity := 1500.0
var max_fall := 900.0
var _coyote := 0.0
var _buffer := 0.0
var act_t := 0.0         # tant que > 0, le geste en cours (coup, tir) garde l'animation

var plats: Array = []    # plateformes traversables par le dessous
var walls: Array = []    # blocs pleins

var hp := 3
var hp_max := 3
var invuln := 0.0
var time_left := -1.0    # négatif : pas de chrono

func init_side(data: LevelData, salt: int) -> void:
	super.setup(data)
	rng.seed = data.seed + salt
	palette = data.params.get("palette", {})

func tick(_delta: float) -> void:
	pass

## Appelé aussi après la fin du niveau, pour les animations restantes.
func after(_delta: float) -> void:
	pass

func _physics_process(delta: float) -> void:
	if not finished:
		invuln = maxf(0.0, invuln - delta)
		act_t = maxf(0.0, act_t - delta)
		if time_left > 0.0:
			time_left -= delta
			if time_left <= 0.0:
				time_left = 0.0
				die()
		if not finished:
			tick(delta)
	man.update(delta)
	after(delta)
	fx.update(delta)
	clock_fx += delta
	queue_redraw()

func paint() -> void:
	pass

func _draw() -> void:
	cam -= fx.offset
	paint()
	cam += fx.offset

func end(victory: bool, points := 0) -> void:
	if finished:
		return
	finished = true
	if victory:
		GameManager.add_score(points)
		anim(man, "win")
		level_won.emit()
	else:
		level_lost.emit()

func die() -> void:
	if finished:
		return
	ragdoll(man, Vector2(-face * 160.0, -420.0))
	end(false)

func hurt(from_x: float, n := 1) -> bool:
	if invuln > 0.0 or finished:
		return false
	hp -= n
	invuln = 1.4
	fx.burst(feet + Vector2(0, -30), Color("ff4455"), 12)
	Sfx.play("hurt")
	fx.shake(7.0)
	vel = Vector2(220.0 if feet.x >= from_x else -220.0, -260.0)
	if hp <= 0:
		die()
	else:
		strike(man, "hit", 0.25)
	return true

# --- Déplacement ---

## Ajoute un bloc de sol jusqu'en bas, soudé au précédent s'il est à la même hauteur. Renvoie sa fin.
func add_ground(x: float, y: float, w: float) -> float:
	for i in walls.size():
		var q: Rect2 = walls[i]
		if absf(q.end.x - x) < 0.5 and absf(q.position.y - y) < 0.5:
			walls.remove_at(i)
			walls.append(Rect2(q.position, Vector2(x + w - q.position.x, q.size.y)))
			return x + w
	walls.append(Rect2(x, y, w, 700.0 - y))
	return x + w

## Blocs pleins proches de `area`. Redéfini par les jeux à tuiles.
func solids(_area: Rect2) -> Array:
	return walls

func box(p := feet, w := hw, h := tall) -> Rect2:
	return Rect2(p.x - w, p.y - h, w * 2.0, h)

## Déplace un corps (pieds en `pos`) et renvoie pos, vel, ground, wall, roof.
func slide(pos: Vector2, v: Vector2, w: float, h: float, delta: float, oneway := true) -> Dictionary:
	var hit := 0
	var np := pos + Vector2(v.x * delta, 0)
	var area := Rect2(np.x - w, np.y - h, w * 2.0, h - 1.0)
	for r: Rect2 in solids(area.grow(2.0)):
		if v.x != 0.0 and area.intersects(r):
			hit = 1 if v.x > 0.0 else -1
			np.x = r.position.x - w if hit > 0 else r.end.x + w
			area.position.x = np.x - w
	if hit != 0:
		v.x = 0.0
	var prev := np
	np.y += v.y * delta
	var ground := false
	var bump = null
	if v.y >= 0.0:
		var list: Array = solids(Rect2(np.x - w, prev.y - 1.0, w * 2.0, np.y - prev.y + 2.0))
		if oneway:
			list = list + plats
		var y := landing_y(prev, np, w, list)
		if y < INF:
			np.y = y
			v.y = 0.0
			ground = true
	else:
		area = Rect2(np.x - w, np.y - h, w * 2.0, h - 1.0)
		var best := INF
		for r: Rect2 in solids(area):
			if area.intersects(r) and absf(r.get_center().x - np.x) < best:
				best = absf(r.get_center().x - np.x)
				bump = r
		if bump != null:
			np.y = bump.end.y + h
			v.y = 0.0
	return {"pos": np, "vel": v, "ground": ground, "wall": hit, "roof": bump}

func move(delta: float, oneway := true) -> void:
	vel.y = minf(vel.y + gravity * delta, max_fall)
	var fall := vel.y
	var s := slide(feet, vel, hw, tall, delta, oneway)
	feet = s.pos
	vel = s.vel
	if s.ground and not on_ground and fall > 260.0:
		fx.puff(s.pos, Color(1, 1, 1, 0.45), 6)
	on_ground = s.ground
	touching = s.wall
	roof = s.roof
	_coyote = 0.09 if on_ground else maxf(0.0, _coyote - delta)

func dir_x() -> float:
	return Input.get_axis("ui_left", "ui_right")

## Course : vitesse atteinte vite, un peu d'inertie en l'air.
func run(speed: float, delta: float) -> float:
	var d := dir_x()
	vel.x = move_toward(vel.x, d * speed, (3200.0 if on_ground else 2000.0) * delta)
	if d != 0.0:
		face = 1 if d > 0.0 else -1
	return d

## Saut avec mémoire de l'appui (0,1 s) et tolérance au bord. Relâcher tôt donne un petit saut.
## alt : seconde touche facultative.
func jump(action: String, speed: float, delta: float, alt := "") -> bool:
	_buffer = 0.1 if Input.is_action_just_pressed(action) or (alt != "" and Input.is_action_just_pressed(alt)) else maxf(0.0, _buffer - delta)
	if (Input.is_action_just_released(action) or (alt != "" and Input.is_action_just_released(alt))) and vel.y < -speed * 0.45:
		vel.y = -speed * 0.45
	if _buffer > 0.0 and _coyote > 0.0:
		_buffer = 0.0
		_coyote = 0.0
		on_ground = false
		vel.y = -speed
		fx.puff(feet, Color(1, 1, 1, 0.4), 4)
		Sfx.play("jump")
		return true
	return false

func follow_x(world_len: float, delta: float, ahead := 80.0) -> void:
	var goal := clampf(feet.x - PW * 0.42 + face * ahead, 0.0, maxf(0.0, world_len - PW))
	cam.x = lerpf(cam.x, goal, 1.0 - exp(-6.0 * delta))

# --- Personnages ---

## Change d'animation sans relancer un fondu déjà commencé.
func anim(m: StickMan, n: String) -> void:
	if m.ragdoll or m.next_anim == n or (m.next_anim == "" and m.current_anim == n):
		return
	m.play(n, true, 0.08)

func strike(m: StickMan, n: String, t: float) -> void:
	m.next_anim = ""
	m.current_anim = ""
	m.play(n, false)
	if m == man:
		act_t = t

## Pose fixe. StickMan.play() laisse dans `angles` un tableau constant : on le copie avant.
func pose(m: StickMan, p: Array) -> void:
	if m.ragdoll:
		return
	m.angles = m.angles.duplicate()
	m.set_pose(p)

func pose_man() -> void:
	man.facing = face
	if act_t > 0.0:
		return
	if not on_ground:
		anim(man, "jump" if vel.y < 0.0 else "fall")
	else:
		anim(man, "walk" if absf(vel.x) > 20.0 else "idle")

func ragdoll(m: StickMan, impulse: Vector2) -> void:
	m.pos = Vector2(480, -44)
	m.points = m.joints()  # start_ragdoll lit joints() après être passé en mode ragdoll
	m.start_ragdoll(0.0, impulse)

## Dessine un bonhomme les pieds en `at` (monde).
func draw_man(m: StickMan, at: Vector2, col: Color, k := man_scale, scarf := Color("e23b4e")) -> void:
	if not m.ragdoll:
		m.pos = Vector2(480, -44)
	draw_set_transform(at - cam - Vector2(480.0 * k, 0), 0.0, Vector2(k, k))
	m.draw_on(self, col, 5.0, scarf)
	draw_set_transform(Vector2.ZERO)

func draw_hero(col := player_col()) -> void:
	if invuln <= 0.0 or finished or int(invuln * 12.0) % 2 == 0:
		draw_man(man, feet, col)

# --- Dessin ---

func player_col() -> Color:
	return Color(palette.get("player", "ffee00"))

func view(r: Rect2) -> Rect2:
	return Rect2(r.position - cam, r.size)

func seen(r: Rect2) -> bool:
	return view(r).intersects(Rect2(-40, -40, PW + 80, PH + 80))

## Image centrée en `at` (monde), `size` en pixels écran. flip : miroir horizontal.
func spr(n: String, at: Vector2, size: Vector2, flip := false, tint := Color.WHITE, rot := 0.0) -> void:
	var t := Sprites.tex(ART + n + ".png")
	var p := at - cam
	if t == null or p.x < -size.x or p.x > PW + size.x or p.y < -size.y or p.y > PH + size.y:
		return
	draw_set_transform(p, rot, Vector2(-1 if flip else 1, 1))
	draw_texture_rect(t, Rect2(-size / 2.0, size), false, tint)
	draw_set_transform(Vector2.ZERO)

## Image posée au sol en `at`, haute de `h`, proportions gardées.
func stand(n: String, at: Vector2, h: float, flip := false, tint := Color.WHITE, rot := 0.0) -> void:
	var t := Sprites.tex(ART + n + ".png")
	if t != null:
		spr(n, at - Vector2(0, h / 2.0), Vector2(h * t.get_width() / t.get_height(), h), flip, tint, rot)

## Image répétée sur toute la largeur, plus lente que le décor (speed < 1).
func backdrop(n: String, speed: float, y: float, h: float, tint := Color.WHITE) -> void:
	var t := Sprites.tex(ART + "bg/" + n + ".png")
	if t == null:
		return
	var w := h * t.get_width() / t.get_height()
	var x := -fposmod(cam.x * speed, w)
	while x < PW:
		draw_texture_rect(t, Rect2(x, y, w + 1.0, h), false, tint)
		x += w

## Grand décor plein écran (images carrées background*.png), voilé pour laisser ressortir le premier plan.
func scenery(n: String, speed := 0.2, y := -150.0, h := 860.0, tint := Color.WHITE, haze := Color(1, 1, 1, 0.3)) -> void:
	backdrop(n, speed, y, h, tint)
	draw_rect(Rect2(0, 0, PW, PH), haze)

func sky(top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(PW, 0), Vector2(PW, PH), Vector2(0, PH)]), PackedColorArray([top, top, bottom, bottom]))

## Bloc de terrain (monde) en tuiles : theme = dirt, grass, purple, sand, snow, stone.
func ground(r: Rect2, theme: String, tint := Color.WHITE, size := 40.0) -> void:
	if not seen(r):
		return
	var v := view(r)
	var flat := v.size.y < size * 1.4
	var nx := maxi(1, roundi(v.size.x / size))
	var ny := 1 if flat else maxi(1, roundi(v.size.y / size))
	var cell := Vector2(v.size.x / nx, v.size.y / ny)
	for i in range(maxi(0, int(-v.position.x / cell.x)), mini(nx, int((PW - v.position.x) / cell.x) + 1)):
		var side := "" if nx == 1 else ("_left" if i == 0 else ("_right" if i == nx - 1 else ""))
		for j in range(maxi(0, int(-v.position.y / cell.y)), mini(ny, int((PH - v.position.y) / cell.y) + 1)):
			var n := "terrain_%s_" % theme
			if flat:
				n += "horizontal" + (side if side else "_middle") if nx > 1 else "block"
			elif nx == 1:
				n += "vertical_" + ("top" if j == 0 else ("bottom" if j == ny - 1 else "middle"))
			else:
				var row := "_top" if j == 0 else ("_bottom" if j == ny - 1 else "")
				n += "block" + row + side if row or side else "block_center"
			var t := Sprites.tex(ART + "tiles/" + n + ".png")
			if t != null:
				draw_texture_rect(t, Rect2(v.position + Vector2(i, j) * cell, cell + Vector2(0.6, 0.6)), false, tint)

## Plateforme fine en tuiles « nuage » ; le dessus de l'image est le dessus du sol.
func shelf(r: Rect2, theme: String, tint := Color.WHITE, size := 36.0) -> void:
	if not seen(r):
		return
	var v := view(r)
	var nx := maxi(2, roundi(v.size.x / size))
	var w := v.size.x / nx
	for i in nx:
		var part := "left" if i == 0 else ("right" if i == nx - 1 else "middle")
		draw_texture_rect(Sprites.tex(ART + "tiles/terrain_%s_cloud_%s.png" % [theme, part]), Rect2(v.position + Vector2(i * w, 0), Vector2(w + 0.6, size)), false, tint)

func tiled(n: String, r: Rect2, size: Vector2, tint := Color.WHITE) -> void:
	if not seen(r):
		return
	var nx := maxi(1, roundi(r.size.x / size.x))
	var ny := maxi(1, roundi(r.size.y / size.y))
	var c := Vector2(r.size.x / nx, r.size.y / ny)
	var t := Sprites.tex(ART + n + ".png")
	for i in nx:
		for j in ny:
			draw_texture_rect(t, Rect2(r.position - cam + Vector2(i, j) * c, c + Vector2(0.5, 0.5)), false, tint)

## Projectile rond : halo, contour, reflet.
func orb(at: Vector2, r: float, col: Color) -> void:
	var p := at - cam
	draw_circle(p, r * 1.9, Color(col, 0.25))
	draw_circle(p, r + 2.0, col.darkened(0.65))
	draw_circle(p, r, col)
	draw_circle(p - Vector2(r, r) * 0.3, r * 0.4, Color(1, 1, 1, 0.85))

func text(at: Vector2, s: String, size := 12, col := Color.WHITE, align := -1) -> void:
	UiTheme.text(self, at, s, size, col, align)

func loc(fr: String, en: String) -> String:
	return en if SaveSystem.lang == "en" else fr

func draw_hearts(n := hp, total := hp_max) -> void:
	for i in total:
		draw_texture_rect(Sprites.tex(ART + ("tiles/hud_heart.png" if i < n else "tiles/hud_heart_empty.png")), Rect2(8 + i * 34, 4, 40, 40), false)

func draw_clock() -> void:
	if time_left >= 0.0:
		text(Vector2(PW - 16, 34), "%d" % ceili(time_left), 20, Color("ff6666") if time_left < 15.0 else Color.WHITE, 1)

## Barre d'avancement vers la sortie, en haut au milieu.
func draw_progress(ratio: float) -> void:
	UiTheme.bar(self, Rect2(330, 18, 300, 10), ratio, Color("ffcc33"))
	spr("tiles/flag_green_a", cam + Vector2(648, 18), Vector2(34, 34))

func draw_spikes(r: Rect2, tint := Color.WHITE) -> void:
	tiled("tiles/spikes", Rect2(r.position - Vector2(0, r.size.y * 0.1), Vector2(r.size.x, r.size.y * 1.1)), Vector2(maxf(26.0, r.size.y * 1.5), r.size.y * 1.1), tint)

## Numéro d'image d'une animation : n images, fps par seconde.
var clock_fx := 0.0
func frame(n: int, fps: float, shift := 0.0) -> int:
	return int(fposmod((clock_fx + shift) * fps, n))
