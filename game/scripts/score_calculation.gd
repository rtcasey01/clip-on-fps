extends Node
## Autoload "ScoreCalculation": tracks score, hits and shots for one game.
## The Spawner calls reset() when a game starts and finish() when the last round ends.

var score := 0
var hits := 0
var shots := 0
var playing := false

func _ready() -> void:
	Box.target_hit.connect(_on_target_hit)
	Game.shot_resolved.connect(_on_shot)

func reset() -> void:
	score = 0
	hits = 0
	shots = 0
	playing = true

func finish() -> void:
	playing = false

func _on_target_hit(_target: Node3D) -> void:
	if not playing:
		return
	hits += 1
	score += 100

func _on_shot() -> void:
	if playing:
		shots += 1

func get_score() -> int:
	return score

func get_accuracy() -> int:
	# Percent of shots that hit a bird (0 if no shots fired)
	return 0 if shots == 0 else int(round(100.0 * hits / shots))
