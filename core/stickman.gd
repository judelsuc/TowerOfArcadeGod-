class_name StickMan
extends RefCounted

const PARENTS := [-1, 0, 1, 1, 3, 1, 5, 0, 7, 0, 9]
const LENGTHS := [0.0, 30.0, 0.0, 18.0, 18.0, 18.0, 18.0, 22.0, 22.0, 22.0, 22.0]
const HEAD_RADIUS := 10.0

const IDLE := [0.0, 0.0, 0.0, 2.8, 0.25, -2.8, -0.25, 3.04, 0.05, -3.04, -0.05]
const WALK_A := [0.0, 0.06, 0.0, 2.2, 0.3, -2.9, -0.2, 2.2, 0.5, -2.6, -0.3]
const WALK_B := [0.0, -0.06, 0.0, 2.9, 0.2, -2.2, -0.3, 2.6, 0.3, -2.2, -0.5]
const PUNCH := [0.0, 0.15, 0.0, 1.57, 0.0, -2.6, -1.6, 2.6, 0.2, -2.8, -0.2]
const KICK := [0.0, -0.2, 0.0, 2.2, 0.4, -2.2, -0.4, 1.4, 0.1, -3.05, -0.05]
const HIT := [0.0, -0.35, 0.0, 2.2, -0.8, -2.2, 0.8, 2.7, 0.3, -2.7, -0.3]
const KO := [0.0, 0.2, 0.0, 2.9, 0.3, -2.9, -0.3, 2.9, 0.2, -2.9, -0.2]
const WIN := [0.0, 0.0, 0.0, 0.4, 0.3, -0.4, -0.3, 3.04, 0.05, -3.04, -0.05]

var pos := Vector2.ZERO
var facing := 1
var tilt := 0.0
var angles: Array = IDLE.duplicate()
var target: Array = IDLE.duplicate()
var blend := 12.0

var ragdoll := false
var points: Array[Vector2] = []
var vels: Array[Vector2] = []
var ragdoll_floor := 470.0
const LINKS := [[0, 1], [1, 2], [1, 3], [3, 4], [1, 5], [5, 6], [0, 7], [7, 8], [0, 9], [9, 10]]

func start_ragdoll(floor_y: float, impulse := Vector2(120, -260)) -> void:
	ragdoll = true
	ragdoll_floor = floor_y
	points = joints()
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
	target = pose.duplicate()

func update(delta: float) -> void:
	if ragdoll:
		_ragdoll_step(delta)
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
		if facing < 0:
			p.x = pos.x - (p.x - pos.x)
		pts.append(p)
	return pts

func draw_on(c: CanvasItem, color: Color, width: float = 4.0) -> void:
	var p := joints()
	c.draw_circle(p[2] + Vector2(0, -HEAD_RADIUS), HEAD_RADIUS, color)
	c.draw_line(p[0], p[1], color, width)
	c.draw_line(p[1], p[3], color, width)
	c.draw_line(p[3], p[4], color, width)
	c.draw_line(p[1], p[5], color, width)
	c.draw_line(p[5], p[6], color, width)
	c.draw_line(p[0], p[7], color, width)
	c.draw_line(p[7], p[8], color, width)
	c.draw_line(p[0], p[9], color, width)
	c.draw_line(p[9], p[10], color, width)
