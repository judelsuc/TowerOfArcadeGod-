class_name StyleBase
extends Node2D

signal level_won
signal level_lost

var level_data: LevelData

func setup(data: LevelData) -> void:
	level_data = data

## Atterrissage sur des plateformes traversables par le dessous.
## prev / now : position des pieds avant et après le déplacement de l'image.
## Renvoie la hauteur du sol touché, ou INF. Teste tout le trajet : pas de traversée à grande vitesse.
static func landing_y(prev: Vector2, now: Vector2, half_w: float, rects: Array) -> float:
	var best := INF
	if now.y < prev.y:
		return best
	for r: Rect2 in rects:
		if now.x + half_w <= r.position.x or now.x - half_w >= r.end.x:
			continue
		if prev.y <= r.position.y + 0.5 and now.y >= r.position.y:
			best = minf(best, r.position.y)
	return best
