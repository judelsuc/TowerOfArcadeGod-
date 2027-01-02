extends StickMan
## Combattant des jeux de duel : repère aux pieds, coups avec élan, impact et récupération, garde en reculant.

const SCALE := 1.7
const MOVES := {
	"punch": {"hit": 0.12, "len": 0.34, "reach": 84.0, "dmg": 5.0, "stun": 0.3, "push": 170.0},
	"kick": {"hit": 0.18, "len": 0.5, "reach": 108.0, "dmg": 7.0, "stun": 0.38, "push": 260.0},
	"cast": {"hit": 0.22, "len": 0.6, "reach": 0.0, "dmg": 0.0, "stun": 0.0, "push": 0.0},
	"grab": {"hit": 0.16, "len": 0.55, "reach": 74.0, "dmg": 14.0, "stun": 0.7, "push": 420.0},
}
const GRAV := 1900.0
const STANCE := [0.0, 0.05, 0.0, 2.6, -1.5, 2.2, -1.5, 2.8, 0.35, -2.75, -0.4]
const STANCE_B := [0.0, 0.1, 0.0, 2.5, -1.4, 2.1, -1.4, 2.7, 0.5, -2.65, -0.55]
const GUARD := [0.0, -0.12, 0.0, 2.3, -2.0, 1.9, -1.7, 2.7, 0.4, -2.75, -0.35]
const CAST := [0.0, 0.2, 0.0, 1.6, 0.0, 1.8, -0.2, 2.5, 0.4, -2.6, -0.2]

var size := SCALE
var min_x := 80.0
var max_x := 880.0
var down := false      # à terre jusqu'à la fin du stun
var feet := Vector2.ZERO
var vel := Vector2.ZERO
var ground := 460.0
var hp := 100.0
var move := ""
var move_t := 0.0
var slow := 1.0       # > 1 : coups plus lents, donc lisibles
var stun := 0.0
var guard := false    # recule : pare les coups de face
var flash := 0.0
var clock := 0.0
var late := 1.0        # vie affichée qui rattrape la vraie
var gi := Color(0, 0, 0, 0)     # tenue (transparent = aucune)
var belt := Color("1b1426")
# réglages des variantes de duel
var hold_guard := false      # garde sans reculer
var grip := 0.0              # accélération au sol (0 = immédiate ; faible = glace)
var fall := 1.0              # pesanteur
var power := 1.0             # dégâts donnés
var reach_k := 1.0           # allonge
var staff := 0.0             # longueur du bâton tenu
var band := Color("e23b4e")

func reset(p: Vector2, dir: int) -> void:
	feet = p
	pos = p - Vector2(0, 44)
	ground = p.y
	vel = Vector2.ZERO
	facing = dir
	hp = 100.0
	late = 1.0
	move = ""
	stun = 0.0
	guard = false
	flash = 0.0
	ragdoll = false
	tilt = 0.0
	set_pose(STANCE)
	angles = STANCE.duplicate()

func grounded() -> bool:
	return feet.y >= ground - 0.01

func is_free() -> bool:
	return move == "" and stun <= 0.0 and not ragdoll

func strike(m: String) -> bool:
	if not is_free():
		return false
	move = m
	move_t = 0.0
	guard = false
	if m == "cast" or m == "grab":
		set_pose(CAST)
	else:
		current_anim = ""
		play(m, false)
	return true

func hurt(dmg: float, stun_t: float, push: float) -> void:
	hp = maxf(0.0, hp - dmg)
	stun = stun_t
	move = ""
	guard = false
	flash = 0.15
	vel.x = push
	set_pose(HIT)
	angles = HIT.duplicate()

func knock_down(t: float, push: float) -> void:
	down = true
	stun = t
	move = ""
	vel = Vector2(push, -330.0)
	set_pose(KO)

## dir : -1, 0, 1 ; jump : saute si possible. Renvoie le nom du coup qui porte à cette image, ou "".
func step(delta: float, dir: float, speed: float, jump: bool, foe_x: float) -> String:
	clock += delta
	flash = maxf(0.0, flash - delta)
	late = move_toward(late, hp / 100.0, delta * 0.35)
	var impact := ""
	if ragdoll:
		update(delta)
		return ""
	if move != "":
		var before := move_t
		move_t += delta / slow
		if before < MOVES[move].hit and move_t >= MOVES[move].hit:
			impact = move
		if move_t >= MOVES[move].len:
			move = ""
	stun = maxf(0.0, stun - delta)
	if stun <= 0.0:
		down = false
	guard = false
	if is_free():
		if grounded():
			facing = 1 if foe_x >= feet.x else -1
			vel.x = dir * speed if grip <= 0.0 else move_toward(vel.x, dir * speed, grip * delta)
			guard = dir * facing < 0 or hold_guard
			if jump:
				vel.y = -720.0
				Sfx.play("jump", 0.8)
				guard = false
		_pose(dir)
	elif grounded():
		vel.x = move_toward(vel.x, 0.0, (900.0 if grip <= 0.0 else grip * 0.5) * delta)
	if not grounded() or vel.y < 0.0:
		vel.y += GRAV * fall * delta
	feet += vel * delta
	if feet.y >= ground:
		feet.y = ground
		vel.y = 0.0
	feet.x = clampf(feet.x, min_x, max_x)
	pos = feet - Vector2(0, 12 if down else 44)
	update(delta / slow)
	return impact

func _pose(dir: float) -> void:
	if not grounded():
		set_pose(JUMP_AIR)
	elif guard:
		set_pose(GUARD)
	elif dir != 0:
		if current_anim != "walk":
			current_anim = ""
			play("walk", false)
	else:
		set_pose(STANCE if fmod(clock, 0.6) < 0.3 else STANCE_B)

func reaches(m: String, foe) -> bool:
	var dx: float = (foe.feet.x - feet.x) * facing
	return dx > -20.0 and dx < MOVES[m].reach * reach_k and absf(foe.feet.y - feet.y) < 90.0

func chest() -> Vector2:
	return feet - Vector2(0, 105)

func paint(c: CanvasItem, color: Color, cam := Vector2.ZERO) -> void:
	c.draw_set_transform(Vector2(feet.x, ground) - cam, 0.0, Vector2(1.0, 0.25))
	c.draw_circle(Vector2.ZERO, 26.0 * size, Color(0, 0, 0, 0.45))
	c.draw_set_transform(feet * (1.0 - size) - cam, 0.0, Vector2(size, size))
	var tint := Color.WHITE if flash > 0.0 and not ragdoll else color
	draw_on(c, tint, 5.0, band)
	if staff > 0.0 and not ragdoll:
		var h := joints()[4]
		var aim := Vector2(facing, -0.1) if move != "" else Vector2(facing * 0.5, -1.0).normalized()
		c.draw_line(h - aim * staff * 0.4, h + aim * staff, Color("3a2418"), 7.0)
		c.draw_line(h - aim * staff * 0.4, h + aim * staff, Color("d8a05a"), 4.0)
	if gi.a > 0.0:
		_dress(c, tint)
	c.draw_set_transform(-cam)

## Veste croisée et ceinture par-dessus le tronc, puis le bras avant redessiné devant.
func _dress(c: CanvasItem, tint: Color) -> void:
	var p := joints()
	var up := (p[1] - p[0]).normalized()
	var side := up.orthogonal() * (-1.0 if facing > 0 else 1.0)
	var cloth := Color.WHITE if flash > 0.0 else gi
	var ink := cloth.darkened(0.75)
	var pts := PackedVector2Array([p[1] + up * 2 - side * 8.5, p[1] + up * 2 + side * 8.5, p[0] + side * 8 - up * 1, p[0] + side * 10 - up * 9, p[0] - side * 10 - up * 9, p[0] - side * 8 - up * 1])
	c.draw_colored_polygon(pts, cloth)
	pts.append(pts[0])
	c.draw_polyline(pts, ink, 2.0)
	c.draw_line(p[1] + side * 6, p[0] + up * 5 - side * 3, ink, 1.6)
	c.draw_line(p[1] - side * 4, p[0] + up * 12 + side * 3, ink, 1.6)
	c.draw_line(p[0] + up * 3 - side * 8.5, p[0] + up * 3 + side * 8.5, belt, 4.0)
	c.draw_line(p[0] + up * 3 + side * 3, p[0] - up * 8 + side * 7, belt, 3.0)
	c.draw_line(p[0] + up * 3 + side * 3, p[0] - up * 9 + side * 2, belt, 3.0)
	_limb(c, [p[1], p[3], p[4]], tint.darkened(0.78), 12.5)
	_limb(c, [p[1], p[3], p[4]], tint, 8.5)
	_limb(c, [p[1], p[1].lerp(p[3], 0.6)], ink, 14.0)
	_limb(c, [p[1], p[1].lerp(p[3], 0.6)], cloth, 11.0)

## Deux corps ne se traversent pas au sol.
static func separate(a, b) -> void:
	if a.ragdoll or b.ragdoll or absf(a.feet.y - b.feet.y) > 90.0:
		return
	var d: float = b.feet.x - a.feet.x
	var overlap := 50.0 - absf(d)
	if overlap > 0.0:
		var s := 1.0 if d >= 0.0 else -1.0
		a.feet.x = clampf(a.feet.x - s * overlap * 0.5, a.min_x, a.max_x)
		b.feet.x = clampf(b.feet.x + s * overlap * 0.5, b.min_x, b.max_x)

## Une animation peut laisser `angles` sur un tableau constant : on le copie avant d'interpoler dessus.
func set_pose(pose: Array) -> void:
	super.set_pose(pose)
	if angles.is_read_only():
		angles = angles.duplicate()

## La version de base vide les articulations avant de les lire.
func start_ragdoll(floor_y: float, impulse := Vector2(120, -260)) -> void:
	points = joints()
	super.start_ragdoll(floor_y, impulse)

func head() -> Vector2:
	return feet + (joints()[2] + Vector2(0, -HEAD_RADIUS) - feet) * size

func hand() -> Vector2:
	return feet + (joints()[4] - feet) * size
