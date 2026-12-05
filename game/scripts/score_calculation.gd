extends Node

var score := 0

func _ready() -> void:
	Box.target_hit.connect(_on_target_hit)

func _on_target_hit(_target: Node3D) -> void:
	score += 100

func get_score() -> int:
	return score
