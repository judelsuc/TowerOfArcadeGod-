class_name StickMan
extends RefCounted

const PARENTS := [-1, 0, 1, 1, 3, 1, 5, 0, 7, 0, 9]
const LENGTHS := [0.0, 30.0, 0.0, 18.0, 18.0, 18.0, 18.0, 22.0, 22.0, 22.0, 22.0]
const HEAD_RADIUS := 10.0

const IDLE := [0.0, 0.0, 0.0, 2.8, 0.25, -2.8, -0.25, 3.04, 0.05, -3.04, -0.05]
const IDLE_B := [0.0, 0.04, 0.0, 2.85, 0.35, -2.85, -0.35, 3.04, 0.05, -3.04, -0.05]
const WALK_A := [0.0, 0.06, 0.0, -2.4, -0.3, 2.4, 0.3, 2.2, 0.5, -2.6, -0.3]
const WALK_M1 := [0.0, 0.02, 0.0, -2.6, -0.25, 2.6, 0.25, 2.95, 0.1, -2.7, -0.9]
const WALK_B := [0.0, -0.06, 0.0, 2.4, 0.3, -2.4, -0.3, -2.2, -0.5, 2.6, 0.3]
const WALK_M2 := [0.0, -0.02, 0.0, 2.6, 0.25, -2.6, -0.25, 2.7, 0.9, -2.95, -0.1]
const JUMP_CROUCH := [0.0, 0.25, 0.0, 3.3, 0.2, -2.2, -0.2, 2.5, 1.0, -2.5, -1.0]
const JUMP_UP := [0.0, -0.1, 0.0, 1.2, 0.3, -1.2, -0.3, 2.9, 0.1, -2.9, -0.1]
const JUMP_AIR := [0.0, 0.1, 0.0, 1.8, 0.3, -1.8, -0.3, 1.9, 1.3, -2.4, -1.0]
const JUMP_LAND := [0.0, 0.3, 0.0, 2.4, 0.5, -2.4, -0.5, 2.4, 1.2, -2.4, -1.2]
const FALL_A := [0.0, -0.05, 0.0, 1.4, 0.3, -1.4, -0.3, 2.6, 0.4, -2.6, -0.4]
const FALL_B := [0.0, 0.05, 0.0, 1.7, 0.5, -1.7, -0.5, 2.8, 0.2, -2.8, -0.2]
const PUNCH_WINDUP := [0.0, 0.1, 0.0, 2.9, 0.6, -2.4, -1.4, 2.7, 0.2, -2.9, -0.2]
const KICK_WINDUP := [0.0, -0.1, 0.0, 2.4, 0.4, -2.4, -0.4, 1.8, 1.4, -3.0, -0.1]
const WIN_B := [0.0, 0.0, 0.0, 0.7, 0.4, -0.7, -0.4, 3.04, 0.05, -3.04, -0.05]
const PUNCH := [0.0, 0.15, 0.0, 1.57, 0.0, -2.6, -1.6, 2.6, 0.2, -2.8, -0.2]
const KICK := [0.0, -0.2, 0.0, 2.2, 0.4, -2.2, -0.4, 1.4, 0.1, -3.05, -0.05]
const HIT := [0.0, -0.35, 0.0, 2.2, -0.8, -2.2, 0.8, 2.7, 0.3, -2.7, -0.3]
const KO := [0.0, 0.2, 0.0, 2.9, 0.3, -2.9, -0.3, 2.9, 0.2, -2.9, -0.2]
const WIN := [0.0, 0.0, 0.0, 0.4, 0.3, -0.4, -0.3, 3.04, 0.05, -3.04, -0.05]


# Animations multi-frames : keys = [[temps, pose], ...], interpolation lerp_angle entre keys.
const ANIMS := {
	"idle": {"duration": 2.4, "loop": true, "keys": [[0.0, IDLE], [1.2, IDLE_B], [2.4, IDLE]]},
	"walk": {"duration": 0.6, "loop": true, "keys": [[0.0, WALK_A], [0.15, WALK_M1], [0.3, WALK_B], [0.45, WALK_M2], [0.6, WALK_A]]},
	"jump": {"duration": 0.55, "loop": false, "keys": [[0.0, JUMP_CROUCH], [0.12, JUMP_UP], [0.3, JUMP_AIR], [0.55, JUMP_LAND]]},
	"fall": {"duration": 0.4, "loop": true, "keys": [[0.0, FALL_A], [0.2, FALL_B], [0.4, FALL_A]]},
	"punch": {"duration": 0.35, "loop": false, "keys": [[0.0, PUNCH_WINDUP], [0.12, PUNCH], [0.35, IDLE]]},
	"kick": {"duration": 0.45, "loop": false, "keys": [[0.0, KICK_WINDUP], [0.15, KICK], [0.45, IDLE]]},
	"hit": {"duration": 0.35, "loop": false, "keys": [[0.0, HIT], [0.15, HIT], [0.35, IDLE]]},
	"ko": {"duration": 0.2, "loop": false, "keys": [[0.0, KO]]},
	"win": {"duration": 0.8, "loop": true, "keys": [[0.0, WIN], [0.4, WIN_B], [0.8, WIN]]},
}

var pos := Vector2.ZERO
var facing := 1
var tilt := 0.0
var angles: Array = IDLE.duplicate()
var target: Array = IDLE.duplicate()
var blend := 12.0

var current_anim := ""
var next_anim := ""
var anim_time := 0.0
var blend_time := 0.0
var blend_duration := 0.25
var anim_playing := false

var ragdoll := false
var points: Array[Vector2] = []
var vels: Array[Vector2] = []
var ragdoll_floor := 470.0
const LINKS := [[0, 1], [1, 2], [1, 3], [3, 4], [1, 5], [5, 6], [0, 7], [7, 8], [0, 9], [9, 10]]

func start_ragdoll(floor_y: float, impulse := Vector2(120, -260)) -> void:
	points = joints()
	ragdoll = true
	ragdoll_floor = floor_y
	vels.clear()
	for p in points:
		vels.append(impulse * randf_range(0.6, 1.3) + Vector2(randf_range(-40, 40), randf_range(-60, 0)))

func _ragdoll_step(delta: float) -> void:
	var gravity := 1400.0
	for i in points.size():
		vels[i].y += gravity * delta
		points[i] += vels[i] * delta
		if points[i].y > ragdoll_floor:
			points[i].y = ragdoll_floor
			vels[i].y *= -0.35
			vels[i].x *= 0.7
		if points[i].x < 10:
			points[i].x = 10
			vels[i].x = abs(vels[i].x) * 0.4
		elif points[i].x > 950:
			points[i].x = 950
			vels[i].x = -abs(vels[i].x) * 0.4
	for iter in 4:
		for link in LINKS:
			var a: int = link[0]
			var b: int = link[1]
			var diff := points[b] - points[a]
			var dist := diff.length()
			if dist == 0.0:
				continue
			var rest: float = (LENGTHS[a] + LENGTHS[b]) * 0.5
			if rest <= 0.0:
				rest = HEAD_RADIUS * 2.0
			var corr: Vector2 = diff * ((dist - rest) / dist) * 0.5
			points[a] += corr
			points[b] -= corr

func set_pose(pose: Array) -> void:
	anim_playing = false
	current_anim = ""
	next_anim = ""
	target = pose.duplicate()

func play(anim_name: String, with_blend := true, fade := 0.25) -> void:
	if not ANIMS.has(anim_name):
		return
	if anim_name == (next_anim if next_anim != "" else current_anim):
		return
	anim_playing = true
	if with_blend and current_anim != "":
		next_anim = anim_name
		blend_time = 0.0
		blend_duration = fade
	else:
		current_anim = anim_name
		anim_time = 0.0
		next_anim = ""
		blend_time = 0.0

func _blend_poses(a: Array, b: Array, t: float) -> Array:
	var out: Array = []
	for i in mini(a.size(), b.size()):
		out.append(lerp_angle(a[i], b[i], t))
	return out

func _sample_anim(anim_name: String, time: float) -> Array:
	var anim: Dictionary = ANIMS[anim_name]
	var duration: float = anim["duration"]
	var t := time
	if anim["loop"]:
		t = fposmod(t, duration)
	else:
		t = minf(t, duration)
	var keys: Array = anim["keys"]
	var prev: Array = keys[0]
	var nxt: Array = keys[keys.size() - 1]
	for i in range(keys.size() - 1):
		if t >= keys[i][0] and t <= keys[i + 1][0]:
			prev = keys[i]
			nxt = keys[i + 1]
			break
	if t <= prev[0]:
		return prev[1]
	if t >= nxt[0]:
		return nxt[1]
	var local_t: float = (t - prev[0]) / (nxt[0] - prev[0])
	return _blend_poses(prev[1], nxt[1], local_t)

func _update_anim(delta: float) -> void:
	if next_anim != "":
		blend_time += delta
		var blend_t := minf(blend_time / blend_duration, 1.0)
		var pose_a := _sample_anim(current_anim, anim_time)
		var pose_b := _sample_anim(next_anim, 0.0)
		angles = _blend_poses(pose_a, pose_b, blend_t)
		if blend_t >= 1.0:
			current_anim = next_anim
			next_anim = ""
			anim_time = 0.0
			blend_time = 0.0
		else:
			anim_time += delta
	else:
		anim_time += delta
		angles = _sample_anim(current_anim, anim_time).duplicate()  # les poses constantes sont en lecture seule
	var tilt_target := 1.35 if current_anim == "ko" else 0.0
	tilt = lerp_angle(tilt, tilt_target, 1.0 - exp(-blend * delta))

func update(delta: float) -> void:
	if ragdoll:
		_ragdoll_step(delta)
		return
	if anim_playing and current_anim != "":
		_update_anim(delta)
		return
	var k := 1.0 - exp(-blend * delta)
	for i in angles.size():
		angles[i] = lerp_angle(angles[i], target[i], k)
	tilt = lerp_angle(tilt, 0.0 if target != KO else 1.35, k)

func joints() -> Array[Vector2]:
	if ragdoll:
		return points
	var world_ang: Array[float] = []
	var pts: Array[Vector2] = []
	for i in PARENTS.size():
		var wa: float = tilt if i == 0 else world_ang[PARENTS[i]] + angles[i]
		world_ang.append(wa)
		var base: Vector2 = pos if i == 0 else pts[PARENTS[i]]
		var p: Vector2 = base + Vector2(sin(wa), -cos(wa)) * LENGTHS[i]
		pts.append(p)
	# Miroir à la fin : le faire en route inverserait chaque articulation une fois sur deux.
	if facing < 0:
		for i in pts.size():
			pts[i].x = 2.0 * pos.x - pts[i].x
	return pts

## Dessine le héros : contour sombre, membres arrondis, bras et jambe arrière ombrés, bandeau, yeux.
## scarf : couleur du bandeau (transparent = aucun).
func draw_on(c: CanvasItem, color: Color, width: float = 4.0, scarf := Color("e23b4e")) -> void:
	var p := joints()
	var w := width * 1.7
	var ink := color.darkened(0.78)
	ink.a = color.a
	var back := color.darkened(0.28)
	var dir := 1.0 if facing >= 0 else -1.0
	var head := p[2] + Vector2(0, -HEAD_RADIUS)
	var foot_a := p[8] + Vector2(dir * 5.0, 0)
	var foot_b := p[10] + Vector2(dir * 5.0, 0)
	var limbs := [
		[[p[1], p[5], p[6]], back, w], [[p[0], p[9], p[10], foot_b], back, w],
		[[p[0], p[1]], color, w * 1.5],
		[[p[0], p[7], p[8], foot_a], color, w], [[p[1], p[3], p[4]], color, w],
	]
	for l in limbs:
		_limb(c, l[0], ink, l[2] + 4.0)
	c.draw_circle(head, HEAD_RADIUS + 3.0, ink)
	for l in limbs:
		_limb(c, l[0], l[1], l[2])
	c.draw_circle(head, HEAD_RADIUS + 1.0, color)
	c.draw_circle(head + Vector2(-dir * 3.0, -4.0), HEAD_RADIUS * 0.35, color.lightened(0.45))
	if scarf.a > 0.0:
		var knot := head + Vector2(-dir * (HEAD_RADIUS + 0.5), -3.0)
		c.draw_line(knot, head + Vector2(dir * (HEAD_RADIUS + 0.5), -3.0), scarf, 4.0)
		var sway := sin(anim_time * 9.0 + pos.x * 0.05) * 3.0
		c.draw_line(knot, knot + Vector2(-dir * 9.0, 3.0 + sway), scarf, 3.0)
		c.draw_line(knot, knot + Vector2(-dir * 7.0, 8.0 - sway * 0.5), scarf.darkened(0.2), 3.0)
	c.draw_circle(head + Vector2(dir * 3.0, 2.0), 1.7, ink)
	c.draw_circle(head + Vector2(dir * 7.5, 2.0), 1.7, ink)

func _limb(c: CanvasItem, pts: Array, color: Color, w: float) -> void:
	for i in pts.size():
		c.draw_circle(pts[i], w * 0.5, color)
		if i > 0:
			c.draw_line(pts[i - 1], pts[i], color, w)
