extends Control
# First screen: aim at the target, press Calibrate (on screen or the box's
# recenter button), then go to the menu.
# Looks for child nodes named "Instructions" (Label) and "CalibrateButton" (Button).

const MENU_SCENE := "res://scenes/menu_screen.tscn"
const WORLD_SCENE := "res://scenes/main.tscn"   # for the dev skip button

const BG := Color("#0F1218")
const ACCENT := Color("#F5B841")
const GOOD := Color("#22C55E")
const TARGET_RADIUS := 60.0   # size of the bullseye (pixels)

@onready var instructions := find_child("Instructions", true, false) as Label
@onready var calibrate_button := find_child("CalibrateButton", true, false) as Button

var overlay: Control   # the target is drawn on this layer, above any background image/video

var calibrated := false
var t := 0.0

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_calibrate()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # make this screen fill the window
	if calibrate_button:
		calibrate_button.text = "Calibrate"
		calibrate_button.pressed.connect(_calibrate)
	if instructions:
		instructions.text = "Aim your blaster at the target and press Calibrate."
	# Calibrate when the box's button is pressed (or R on the keyboard) - Box emits "recentered"
	var box := get_node_or_null("/root/Box")
	if box:
		box.recentered.connect(_calibrate)

	# Target layer on top of the background (and ignores the mouse)
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	move_child(overlay, _first_ui_index())
	overlay.draw.connect(_draw_target)

func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	overlay.queue_redraw()
	

func _calibrate() -> void:
	if calibrated:
		return
	calibrated = true
	Game.calibrate()
	if instructions:
		instructions.text = "Calibrated!"
	if calibrate_button:
		calibrate_button.disabled = true
	var tween := create_tween().set_parallel(true)
	for child in get_children():
		if child is CanvasItem and not child.name in ["Background", "Blur", "Dim"]:
			tween.tween_property(child, "modulate:a", 0.0, 0.5)
	await tween.finished
	get_tree().change_scene_to_file(MENU_SCENE)

func _draw() -> void:
	# Plain color background, unless the scene has a "Background" node (image or video)
	if find_child("Background", false, false) == null:
		draw_rect(Rect2(Vector2.ZERO, size), BG)

func _draw_target() -> void:
	# Classic red-and-white bullseye in the center of the screen.
	# Pulses gently until calibrated, then the red turns green.
	var c := size / 2.0
	var red := Color("#D7262E")
	var white := Color("#FFFFFF")
	var ring := GOOD if calibrated else red
	var pulse := 1.0 if calibrated else 1.0 + 0.04 * sin(t * 3.0)
	var outer := TARGET_RADIUS * pulse
	var rings := 5
	# soft shadow so it stands out on any background
	overlay.draw_circle(c + Vector2(0, 6), outer + 4.0, Color(0, 0, 0, 0.35))
	for i in range(rings):
		var r := outer * float(rings - i) / float(rings)
		overlay.draw_circle(c, r, ring if i % 2 == 0 else white)
	overlay.draw_arc(c, outer, 0.0, TAU, 128, Color(0, 0, 0, 0.6), 3.0, true)

# Put the target just above the background (and any dimmer), below the text and buttons
func _first_ui_index() -> int:
	var i := 0
	for child in get_children():
		if child.name in ["Background", "Blur", "Dim"]:
			i = child.get_index() + 1
	return i


func _go_to_world() -> void:
	print("Dev skip -> ", WORLD_SCENE)
	var err := get_tree().change_scene_to_file(WORLD_SCENE)
	if err != OK:
		push_error("Could not open %s (error %d) - check WORLD_SCENE" % [WORLD_SCENE, err])
