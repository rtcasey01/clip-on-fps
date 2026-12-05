extends Label

func _process(_delta: float) -> void:
	text = "SCORE: %d" % ScoreCalculation.get_score()
