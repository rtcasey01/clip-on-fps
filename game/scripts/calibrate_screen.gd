extends Control
# First screen: aim at the target, press Calibrate (on screen or the box's
# recenter button), then go to the menu.
# Needs unique-name nodes: %Instructions (Label), %CalibrateButton (Button)

const MENU_SCENE := "res://scenes/menu_screen.tscn"

const BG := Color("#0F1218")
const ACCENT := Color("#F5B841")
const GOOD := Color("#22C55E")

var calibrated := false
var last_recenter := 0
var t := 0.0

func _ready() -> void:
	%CalibrateButton.text = "Calibrate"
	%CalibrateButton.pressed.connect(_calibrate)
	%Instructions.text = "Aim your blaster at the target and press Calibrate."
	last_recenter = Game.recenters()

func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	var r := Game.recenters()
	if r != last_recenter:
		last_recenter = r
		_calibrate()

func _calibrate() -> void:
	if calibrated:
		return
	calibrated = true
	Game.calibrate()
	%Instructions.text = "Calibrated!"
	%CalibrateButton.disabled = true
	await get_tree().create_timer(0.8).timeout
	get_tree().change_scene_to_file(MENU_SCENE)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	var c := size / 2.0
	var col := GOOD if calibrated else ACCENT
	var pulse := 1.0 + 0.06 * sin(t * 3.0)
	draw_arc(c, 90.0 * pulse, 0.0, TAU, 96, col, 3.0, true)
	draw_arc(c, 50.0, 0.0, TAU, 64, col, 3.0, true)
	draw_circle(c, 7.0, col)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 110.0, c + d * 135.0, col, 3.0, true)
