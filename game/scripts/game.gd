extends Node
# Autoload named "Game". Shared by every screen and the 3D world.
# Reads the box data from your friend's "Box" autoload and handles calibration.

signal shot_resolved

# ---- Match these to the variable names in box.gd ----
const BOX_QUAT_VAR := "aim"           # latest aim as a Quaternion
const BOX_SHOTS_VAR := "shots"        # shot counter (int)
const BOX_RECENTER_VAR := "rc"        # recenter counter (int)
# ------------------------------------------------------

# Flip these if the crosshair moves the wrong way
const INVERT_X := false
const INVERT_Y := false

var aim_offset := Quaternion.IDENTITY

func box_quat() -> Quaternion:
	var box = get_node_or_null("/root/Box")
	if box == null:
		return Quaternion.IDENTITY
	var q = box.get(BOX_QUAT_VAR)
	return q if q is Quaternion else Quaternion.IDENTITY

func _box_int(var_name: String) -> int:
	var box = get_node_or_null("/root/Box")
	if box == null:
		return 0
	var v = box.get(var_name)
	return int(v) if v != null else 0

func shots() -> int:
	return _box_int(BOX_SHOTS_VAR)

func recenters() -> int:
	return _box_int(BOX_RECENTER_VAR)

# Make the current aim count as "straight ahead"
func calibrate() -> void:
	aim_offset = box_quat().inverse()

# Calibrated aim. The 3D world can use this for the camera rotation.
func aim() -> Quaternion:
	return aim_offset * box_quat()

# Calibrated aim as angles in radians: x = left/right (left is +), y = up/down (up is +)
func aim_angles() -> Vector2:
	var dir := Basis(aim()) * Vector3.FORWARD
	var yaw := atan2(-dir.x, -dir.z)
	var pitch := asin(clampf(dir.y, -1.0, 1.0))
	return Vector2(-yaw if INVERT_X else yaw, -pitch if INVERT_Y else pitch)
