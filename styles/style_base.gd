class_name StyleBase
extends Node2D

signal level_won
signal level_lost

var level_data: LevelData

func setup(data: LevelData) -> void:
	level_data = data
