extends Node

signal stats_changed
signal life_gained

const LIFE_SCORE_STEP := 1000
const LIFE_FLOOR_STEP := 10

var score: int = 0
var lives: int = 3
var run_active: bool = false
var _next_life_score: int = LIFE_SCORE_STEP
var _floors_since_life: int = 0

func reset() -> void:
	score = 0
	lives = 3
	run_active = true
	_next_life_score = LIFE_SCORE_STEP
	_floors_since_life = 0
	stats_changed.emit()

func add_score(points: int) -> void:
	score += points
	while score >= _next_life_score:
		lives += 1
		_next_life_score += LIFE_SCORE_STEP
		life_gained.emit()
	stats_changed.emit()

func on_floor_cleared() -> void:
	_floors_since_life += 1
	if _floors_since_life >= LIFE_FLOOR_STEP:
		_floors_since_life = 0
		lives += 1
		life_gained.emit()
		stats_changed.emit()

func lose_life() -> bool:
	lives -= 1
	stats_changed.emit()
	return lives > 0

func end_run() -> void:
	run_active = false
	if LevelLoader.practice >= 0:
		return
	SaveSystem.save_best(score)
	SaveSystem.add_ladder_entry(score, TowerManager.floors_cleared(), TowerManager.run_seed)
