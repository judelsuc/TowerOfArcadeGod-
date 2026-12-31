extends StyleBase
## Socle des jeux de plateforme vus de côté : déplacement avec collisions, saut, vie, chrono, dessin.
## Un jeu redéfinit tick(delta) et _draw(). `feet` est la position des pieds, dans le monde.

const PW := 960.0
const PH := 540.0
const FOE := Color("ff5a5a")

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var man_scale := 0.6
var cam := Vector2.ZERO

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
	queue_redraw()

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
	vel = Vector2(220.0 if feet.x >= from_x else -220.0, -260.0)
	if hp <= 0:
		die()
	else:
		strike(man, "hit", 0.25)
	return true

# --- Déplacement ---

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
	var s := slide(feet, vel, hw, tall, delta, oneway)
	feet = s.pos
	vel = s.vel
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
func jump(action: String, speed: float, delta: float) -> bool:
	_buffer = 0.1 if Input.is_action_just_pressed(action) else maxf(0.0, _buffer - delta)
	if Input.is_action_just_released(action) and vel.y < -speed * 0.45:
		vel.y = -speed * 0.45
	if _buffer > 0.0 and _coyote > 0.0:
		_buffer = 0.0
		_coyote = 0.0
		on_ground = false
		vel.y = -speed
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
func draw_man(m: StickMan, at: Vector2, col: Color, k := man_scale) -> void:
	if not m.ragdoll:
		m.pos = Vector2(480, -44)
	draw_set_transform(at - cam - Vector2(480.0 * k, 0), 0.0, Vector2(k, k))
	m.draw_on(self, Color(0, 0, 0, 0.55), 10.0)
	m.draw_on(self, col, 5.5)
	draw_set_transform(Vector2.ZERO)

func draw_hero(col := player_col()) -> void:
	if invuln <= 0.0 or finished or int(invuln * 12.0) % 2 == 0:
		draw_man(man, feet, col)

# --- Dessin ---

func player_col() -> Color:
	return Color(palette.get("player", "ffee00"))

func bg_col() -> Color:
	var c := Color(palette.get("background", "0d0518"))
	return Color.from_hsv(c.h, minf(c.s, 0.6), clampf(c.v, 0.1, 0.16))

func edge_col() -> Color:
	return Color.from_hsv(Color(palette.get("wall", "ff44cc")).h, 0.45, 0.85)

func view(r: Rect2) -> Rect2:
	return Rect2(r.position - cam, r.size)

func seen(r: Rect2) -> bool:
	return view(r).intersects(Rect2(-40, -40, PW + 80, PH + 80))

func draw_back(col := bg_col()) -> void:
	draw_rect(Rect2(0, 0, PW, PH), col)

func draw_block(r: Rect2, col: Color, top := edge_col()) -> void:
	if seen(r):
		var v := view(r)
		draw_rect(v, col)
		draw_rect(Rect2(v.position, Vector2(v.size.x, minf(5.0, v.size.y))), top)

func text(at: Vector2, s: String, size := 12, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(UiTheme.font(), at, s, align, width, size, 6, Color(0, 0, 0, 0.8))
	draw_string(UiTheme.font(), at, s, align, width, size, col)

func loc(fr: String, en: String) -> String:
	return en if SaveSystem.lang == "en" else fr

func draw_hearts(n := hp, total := hp_max) -> void:
	for i in total:
		var c := Vector2(26 + i * 26, 24)
		var col := Color("ff4466") if i < n else Color(1, 1, 1, 0.18)
		draw_circle(c + Vector2(-4, -3), 5.5, col)
		draw_circle(c + Vector2(4, -3), 5.5, col)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(9, 0), c + Vector2(0, 10)]), col)

func draw_clock() -> void:
	if time_left >= 0.0:
		text(Vector2(PW - 90, 32), "%3d" % ceili(time_left), 18, Color("ff6666") if time_left < 15.0 else Color.WHITE)

## Barre d'avancement vers la sortie, en haut au milieu.
func draw_progress(ratio: float) -> void:
	draw_rect(Rect2(330, 18, 300, 8), Color(1, 1, 1, 0.18))
	draw_rect(Rect2(330, 18, 300 * clampf(ratio, 0.0, 1.0), 8), player_col())

func draw_spikes(r: Rect2, col := Color("dfe3ee")) -> void:
	if not seen(r):
		return
	var v := view(r)
	var n := maxi(1, int(v.size.x / 12.0))
	var w := v.size.x / n
	for i in n:
		var x := v.position.x + i * w
		draw_colored_polygon(PackedVector2Array([Vector2(x, v.end.y), Vector2(x + w / 2, v.position.y), Vector2(x + w, v.end.y)]), col)

func draw_flag(at: Vector2) -> void:
	var p := at - cam
	draw_rect(Rect2(p.x - 3, p.y - 130, 6, 130), Color("e8e8e8"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(3, -128), p + Vector2(52, -110), p + Vector2(3, -92)]), Color("44dd66"))
	draw_circle(p + Vector2(0, -132), 6, Color("ffdd44"))
