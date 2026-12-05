extends Control
# Menu: a crosshair follows the gun. Aim at a button and pull the trigger to press it.
# Buttons still work with a mouse too.
# Needs unique-name nodes: %StartGameButton, %RecalibrateButton (Buttons)

const WORLD_SCENE := "res://scenes/main.tscn"                # your friend's world scene
const CALIBRATE_SCENE := "res://scenes/calibrate_screen.tscn"

const DEGREES_TO_EDGE := 25.0   # how far you turn the toy to reach the screen edge
const BG := Color("#0F1218")
const CROSSHAIR := Color.WHITE
const HIGHLIGHT := Color("#F5B841")

var cursor := Vector2.ZERO
var last_shots := 0
var overlay: Control
var buttons: Array[Button] = []
var hovered: Button = null

func _ready() -> void:
	last_shots = Game.shots()
	cursor = size / 2.0

	# Crosshair layer drawn on top of everything, ignores the mouse
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_draw_crosshair)

	%StartGameButton.text = "Start Game"
	%RecalibrateButton.text = "Recalibrate"
	%StartGameButton.pressed.connect(func(): get_tree().change_scene_to_file(WORLD_SCENE))
	%RecalibrateButton.pressed.connect(func(): get_tree().change_scene_to_file(CALIBRATE_SCENE))

	var skip := get_node_or_null("%SkipButton") as Button
	if skip:
		skip.text = "Skip to game (dev)"
		skip.pressed.connect(func(): get_tree().change_scene_to_file(WORLD_SCENE))

	for b in find_children("*", "Button", true, false):
		if b != skip:
			buttons.append(b)

func _unhandled_input(event: InputEvent) -> void:
	# Dev bypass: the backslash key jumps straight into the game
	if event is InputEventKey and event.pressed and event.keycode == KEY_BACKSLASH:
		get_tree().change_scene_to_file(WORLD_SCENE)

func _process(delta: float) -> void:
	# Move the crosshair with the gun (smoothed)
	var a: Vector2 = Game.aim_angles()
	var px_per_rad := (size.x / 2.0) / deg_to_rad(DEGREES_TO_EDGE)
	var target := size / 2.0 + Vector2(-a.x, -a.y) * px_per_rad
	target = target.clamp(Vector2.ZERO, size)
	cursor = cursor.lerp(target, clampf(delta * 20.0, 0.0, 1.0))

	# Which button is under the crosshair?
	var global_cursor := get_global_transform() * cursor
	hovered = null
	for b in buttons:
		var over := b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(global_cursor)
		b.modulate = Color(1.25, 1.25, 1.25) if over else Color.WHITE
		if over:
			hovered = b

	# Trigger pull presses the hovered button
	var s: int = Game.shots()
	if s != last_shots:
		last_shots = s
		if hovered:
			hovered.pressed.emit()

	overlay.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)

func _draw_crosshair() -> void:
	if hovered:
		var r := hovered.get_global_rect()
		r.position -= get_global_position()
		overlay.draw_rect(r.grow(6.0), HIGHLIGHT, false, 3.0)
	var c := cursor
	overlay.draw_arc(c, 18.0, 0.0, TAU, 48, CROSSHAIR, 2.5, true)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		overlay.draw_line(c + d * 8.0, c + d * 26.0, CROSSHAIR, 2.5, true)
	overlay.draw_circle(c, 2.5, CROSSHAIR)
