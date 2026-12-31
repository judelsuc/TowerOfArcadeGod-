extends Node

const RUN_LENGTH := 100
const TOTAL_STYLES := 100
const SEEDS_PER_STYLE := 100

var run_seed: int = 0
var picks: Array = []
var current_index: int = 0

func new_run(seed_value: int) -> void:
	run_seed = seed_value
	picks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var styles := GameInfo.repaired_ids()
	# On épuise tous les jeux, mélangés, avant d'en revoir un.
	var bag: Array = []
	for i in RUN_LENGTH:
		if bag.is_empty():
			bag = styles.duplicate()
			for j in range(bag.size() - 1, 0, -1):
				var k := rng.randi_range(0, j)
				var tmp = bag[j]
				bag[j] = bag[k]
				bag[k] = tmp
		var style_id: int = bag.pop_back()
		var level_seed: int = rng.randi_range(0, SEEDS_PER_STYLE - 1)
		picks.append({"style_id": style_id, "seed": level_seed, "floor": i + 1})
	current_index = 0

## Entraînement : un seul jeu, un niveau différent à chaque victoire.
func new_practice(style_id: int) -> void:
	run_seed = 0
	picks = [{"style_id": style_id, "seed": randi_range(0, SEEDS_PER_STYLE - 1), "floor": 1}]
	current_index = 0

func next_practice() -> void:
	picks[0].seed = randi_range(0, SEEDS_PER_STYLE - 1)
	picks[0].floor += 1

func current_pick() -> Dictionary:
	return picks[current_index]

func floors_cleared() -> int:
	return current_index

func advance() -> bool:
	current_index += 1
	return current_index < picks.size()
