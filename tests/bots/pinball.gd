extends BotBase
## Tire le lanceur, puis lève un flipper quand la bille arrive sur lui.

var hold_f := 0

func tick(f: int) -> void:
	if g.in_lane:
		hold("left", false)
		hold("right", false)
		hold_f += 1
		hold("accept", hold_f > 20 and hold_f < 60 + g.balls * 8)
		return
	hold_f = 0
	hold("accept", false)
	for i in 2:
		var fl: Dictionary = g.flippers[i]
		var key: String = ["left", "right"][i]
		var p: Vector2 = g.ball + g.vel * 0.03
		var along: float = (p.x - fl.pivot.x) * fl.side
		var surface: float = fl.pivot.y + along * 0.52 - 16
		var near: bool = along > 22 and along < 80 and p.y > surface - 14 and g.ball.y < 520
		hold(key, near and f % 40 < 30)
