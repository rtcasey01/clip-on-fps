extends Camera3D

var offset := Quaternion.IDENTITY

func _ready() -> void:
	Box.recentered.connect(func(): offset = _remap(Box.aim).inverse())

func _process(_delta: float) -> void:
	var target := offset * _remap(Box.aim)
	quaternion = quaternion.slerp(target, 0.3)   # smoothing

func _remap(q: Quaternion) -> Quaternion:
	return Quaternion(-q.x, q.z, q.y, q.w)   # sensor -> Godot axes (was: q.x, q.z, -q.y)
