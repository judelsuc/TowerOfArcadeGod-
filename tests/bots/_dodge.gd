extends BotBase
## Esquive commune aux jeux de tir : choisit la meilleure des 9 directions.
## Décide toutes les 6 images (0,1 s) pour rester proche d'un humain.

var _dir := Vector2.ZERO
var info := ""

## threats : [[position, vitesse, rayon de danger], ...] ; want : où le robot aimerait être.
func best_dir(f: int, pos: Vector2, speed: float, want: Vector2, threats: Array, area: Rect2, horizon := 0.8) -> Vector2:
	if f % 6 != 0:
		return _dir
	var best := INF
	for x in [0, -1, 1]:
		for y in [0, -1, 1]:
			var v := Vector2(x, y).normalized() * speed
			var cost := (pos + v * 0.12).distance_to(want) * 0.02
			var s := 0.05
			while s <= horizon:
				var p := (pos + v * minf(s, 0.4)).clamp(area.position, area.end)
				for th in threats:
					var d: float = p.distance_to(th[0] + th[1] * s) - th[2]
					if d < 0.0:
						cost += 40.0 * (1.2 - s / horizon)
					elif d < 25.0:
						cost += (25.0 - d) * 0.05
				s += 0.08
			if cost < best:
				best = cost
				_dir = Vector2(x, y)
	return _dir

func go(d: Vector2) -> void:
	axis_x(d.x)
	axis_y(d.y)

## Position du jeu -> position dans la fenêtre. Sans écran, la fenêtre fait 64x64 : sans cela la souris vise ailleurs.
func at(p: Vector2) -> Vector2:
	return g.get_viewport().get_final_transform() * p
