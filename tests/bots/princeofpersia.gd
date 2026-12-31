extends "res://tests/bots/side_bot.gd"
## Marche sur les pics, attend les lames, pare le garde puis riposte.

func hit(s: Dictionary, t: float) -> bool:
	if s.pos.y > 600.0:
		return true
	for b in g.blades:
		if absf(b.x - s.pos.x) < g.hw + 14 and g.blade_closed(b, t):
			return true
	for k in g.spikes:
		if s.ground and absf(s.vel.x) > g.WALK + 5 and k.rect.grow(6).intersects(g.box(s.pos)):
			return true
	return false

func value(s: Dictionary) -> float:
	return -absf(goal.x - s.pos.x) - s.pos.y * 0.05

func tick(f: int) -> void:
	jump_speed = g.JUMP
	goal.x = g.world_len + 40.0
	run_speed = g.RUN
	for k in g.spikes:
		var dx: float = k.rect.get_center().x - g.feet.x
		if dx > -60 and dx < 115:
			run_speed = g.WALK
	hold("c", run_speed == g.WALK)
	for e in g.guards:
		var dx: float = e.pos.x - g.feet.x
		if e.hp > 0 and dx > 0 and dx < 130 and absf(e.pos.y - g.feet.y) < 40:
			hold("down", e.state == "aim")
			axis_x(1 if dx > 58 and e.state != "aim" else 0)
			if e.state == "stun" and g.atk_cd <= 0.0 and not _down.get(KEYS.down, false):
				tap("accept")
			return
	hold("down", false)
	play_side(f)
