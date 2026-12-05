extends Label

var shots_fired := 0
var targets_hit := 0

func _ready() -> void:
	Box.target_hit.connect(_on_target_hit)
	Game.shot_resolved.connect(_on_shot_resolved)
	text = "ACCURACY: --"

func _on_target_hit(_target: Node3D) -> void:
	targets_hit += 1

func _on_shot_resolved() -> void:
	shots_fired += 1
	var accuracy := 100.0 * targets_hit / shots_fired
	text = "ACCURACY: %.0f%%" % accuracy
