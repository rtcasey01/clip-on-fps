extends Label

func _ready() -> void:
	Box.shot_fired.connect(func(): print("BANG"))

func _process(_delta: float) -> void:
	text = "msgs/sec: %d\nAim: %s\nShots: %d\nRecenter: %d\nSCORE: %d" % [
		Box.packets_per_sec, Box.aim, Box.shots, Box.rc, ScoreCalculation.get_score()]
