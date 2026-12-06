extends Camera3D

## Gun aim -> crosshair on screen. The camera stays still; only the crosshair moves.
## The crosshair stops at the edges of the screen. Shots fire wherever the crosshair is.

@export var invert_up_down := true
@export var invert_left_right := false
@export_range(0.5, 5.0) var sensitivity := 5.0   # 1 = real angles, 2 = crosshair moves twice as far
@export_range(0.05, 1.0) var smoothing := 0.3    # lower = smoother but laggier
@export_range(0.3, 1.0) var edge := 0.95         # how close to the screen edge the crosshair can go
@export_range(0.0, 1.0) var aim_assist := 0.12          # pull toward a nearby bird each frame (0 = off)
@export_range(0.5, 15.0) var aim_assist_degrees := 4.0  # how close the crosshair must be for the pull
@export var crosshair: Control                     # leave empty to auto-find HUD/Crosshair

var _yaw_offset := 0.0
var _pitch_offset := 0.0
var _gun_yaw := 0.0      # where the gun points (smoothed)
var _gun_pitch := 0.0

@onready var _ray: RayCast3D = $RayCast3D

func _ready() -> void:
	Box.recentered.connect(_recenter)
	if crosshair == null:
		crosshair = get_node_or_null("../HUD/Crosshair")
	# Start from the calibration done on the calibrate screen (if any),
	# so the crosshair begins centered without pressing recenter again.
	if Game.aim_offset != Quaternion.IDENTITY:
		var a := _angles_of(Game.aim_offset.inverse())   # the aim captured at calibration
		_yaw_offset = a.x
		_pitch_offset = a.y

func _recenter() -> void:
	# Wherever the gun points right now becomes the center of the screen
	var a := _read_angles()
	_yaw_offset = a.x
	_pitch_offset = a.y
	_gun_yaw = 0.0
	_gun_pitch = 0.0

func _read_angles() -> Vector2:
	return _angles_of(Box.aim)

func _angles_of(q: Quaternion) -> Vector2:
	var g := Quaternion(-q.x, q.z, q.y, q.w)       # sensor axes -> Godot axes (don't touch w)
	var fwd := Basis(g) * Vector3.FORWARD           # direction the gun points
	var yaw := atan2(-fwd.x, -fwd.z)                # left/right angle
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))     # up/down angle
	return Vector2(yaw, pitch)

func _process(_delta: float) -> void:
	# 1. Gun angles, relative to the last recenter
	var a := _read_angles()
	var yaw := wrapf(a.x - _yaw_offset, -PI, PI)
	var pitch := a.y - _pitch_offset
	if invert_left_right:
		yaw = -yaw
	if invert_up_down:
		pitch = -pitch
	yaw *= sensitivity
	pitch *= sensitivity

	# 2. Limit to what's on screen, so the crosshair stops at the edges
	var half_v := deg_to_rad(fov) * 0.5
	var vp := get_viewport().get_visible_rect().size
	var half_h := atan(tan(half_v) * vp.x / vp.y)
	yaw = clampf(yaw, -half_h * edge, half_h * edge)
	pitch = clampf(pitch, -half_v * edge, half_v * edge)

	_gun_yaw = lerp_angle(_gun_yaw, yaw, smoothing)
	_gun_pitch = lerpf(_gun_pitch, pitch, smoothing)

	# 2b. Slight aim assist: nudge the crosshair toward a bird that's up and close to it
	_apply_aim_assist()

	# 3. Direction the gun points (relative to the camera, which never moves)
	var aim_dir := Basis.from_euler(Vector3(_gun_pitch, _gun_yaw, 0.0)) * Vector3.FORWARD

	# 4. Shots go where the crosshair is
	_ray.target_position = aim_dir * 100.0

	# 5. Draw the crosshair where the gun points on screen
	if crosshair:
		var p := unproject_position(global_position + global_basis * aim_dir)
		crosshair.position = (p - crosshair.size * 0.5).round()

func _apply_aim_assist() -> void:
	if aim_assist <= 0.0:
		return
	var radius := deg_to_rad(aim_assist_degrees)
	var best_dist := radius
	var best := Vector2.ZERO
	var found := false
	for t in get_tree().get_nodes_in_group("targets"):
		if not t.has_method("is_aimable") or not t.call("is_aimable"):
			continue
		var d: Vector3 = global_basis.inverse() * (t.call("aim_point") - global_position)
		if d.z >= 0.0:   # behind the camera
			continue
		var t_yaw := atan2(-d.x, -d.z)
		var t_pitch := asin(clampf(d.y / d.length(), -1.0, 1.0))
		var dist := Vector2(wrapf(t_yaw - _gun_yaw, -PI, PI), t_pitch - _gun_pitch).length()
		if dist < best_dist:
			best_dist = dist
			best = Vector2(t_yaw, t_pitch)
			found = true
	if found:
		var pull := aim_assist * (1.0 - best_dist / radius)   # stronger the closer you already are
		_gun_yaw = lerp_angle(_gun_yaw, best.x, pull)
		_gun_pitch = lerpf(_gun_pitch, best.y, pull)
