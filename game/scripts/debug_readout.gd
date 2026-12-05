extends Label

func _ready() -> void:
	Box.shot_fired.connect(func(): print("BANG"))

func _process(_delta: float) -> void:
	text = "msgs/sec: %d\naim: %s\nshots: %d\nrecenter: %d" % [
		Box.packets_per_sec, Box.aim, Box.shots, Box.rc]
