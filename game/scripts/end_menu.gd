extends Control
## End-of-game menu, created by the Spawner after the last round.
## Left: this game's score + accuracy and the buttons. Right: top 5 high scores
## (saved on this computer, so they survive closing the game).
## Aim the crosshair at a button and pull the trigger to press it (mouse clicks work too).

const MAIN_MENU_SCENE := "res://scenes/menu_screen.tscn"
const FONT := preload("res://assets/PressStart2P-Regular.ttf")
const ACCEPT_DELAY := 1.5          # ignore trigger pulls for a moment so nobody skips it by accident
const HIGHLIGHT := Color("#F5B841")
const NEW_COLOR := Color("#22C55E")
const DIM := Color(0.75, 0.75, 0.75)

const SAVE_PATH := "user://highscores.cfg"   # stored in Godot's per-user data folder
const MAX_SCORES := 5

var _buttons: Array[Button] = []
var _crosshair: Control
var _accept_at := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair = get_node_or_null("../Crosshair")
	_accept_at = Time.get_ticks_msec() / 1000.0 + ACCEPT_DELAY

	var s := ScoreCalculation
	var board := _load_scores()
	var my_rank := _record_score(board, s.get_score(), s.get_accuracy())

	# Dim the game behind the menu
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	center.add_child(page)
	page.add_child(_label("GAME OVER", 24, HIGHLIGHT))

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	page.add_child(columns)

	# ---- Left column: this game + buttons ----
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	columns.add_child(left)
	left.add_child(_label("SCORE: %d" % s.get_score(), 16))
	left.add_child(_label("ACCURACY: %d%%" % s.get_accuracy(), 12))
	left.add_child(_label("%d HITS / %d SHOTS" % [s.hits, s.shots], 8, DIM))
	if my_rank == 0:
		left.add_child(_label("NEW HIGH SCORE!", 8, NEW_COLOR))
	left.add_child(_spacer(4))

	var play_again := _button("PLAY AGAIN")
	play_again.pressed.connect(func(): get_tree().reload_current_scene())
	left.add_child(play_again)

	var main_menu := _button("MAIN MENU")
	main_menu.pressed.connect(func(): get_tree().change_scene_to_file(MAIN_MENU_SCENE))
	left.add_child(main_menu)
	left.add_child(_label("AIM + PULL TRIGGER", 8, DIM))

	# ---- Right column: high score board ----
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	columns.add_child(right)
	right.add_child(_label("HIGH SCORES", 12, HIGHLIGHT))
	right.add_child(_spacer(2))
	for i in range(MAX_SCORES):
		var row_text := "%d.  ----" % (i + 1)
		var color := Color.WHITE
		if i < board.size():
			var e: Dictionary = board[i]
			row_text = "%d. %5d  %3d%%  %s" % [i + 1, int(e["score"]), int(e["acc"]), str(e["time"])]
			if i == my_rank:
				color = NEW_COLOR          # this game's entry
		else:
			color = DIM
		var row := _label(row_text, 8, color)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		right.add_child(row)

	Box.shot_fired.connect(_on_trigger)

func _input(event: InputEvent) -> void:
	# Mouse clicks get the shotgun sound too (the gun's trigger already plays it in-game)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Music.play_shot()

func _process(_delta: float) -> void:
	# Light up whichever button the crosshair is over
	var hovered := _button_under_crosshair()
	for b in _buttons:
		b.modulate = HIGHLIGHT if b == hovered else Color.WHITE

func _on_trigger() -> void:
	if Time.get_ticks_msec() / 1000.0 < _accept_at:
		return
	var b := _button_under_crosshair()
	if b:
		b.pressed.emit()

func _button_under_crosshair() -> Button:
	if _crosshair == null:
		return null
	var c := _crosshair.get_global_rect().get_center()
	for b in _buttons:
		if b.get_global_rect().has_point(c):
			return b
	return null

# ---------- high scores ----------
func _load_scores() -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return []
	return cfg.get_value("scores", "list", [])

## Adds this game to the board if it makes the top 5, saves it, and returns its
## position (0 = first place), or -1 if it didn't make the board.
func _record_score(board: Array, score: int, acc: int) -> int:
	if score <= 0:
		return -1
	var now := Time.get_time_dict_from_system()
	var entry := {"score": score, "acc": acc, "time": "%02d:%02d" % [now["hour"], now["minute"]]}
	var pos := board.size()
	for i in range(board.size()):
		var e: Dictionary = board[i]
		if score > int(e["score"]) or (score == int(e["score"]) and acc > int(e["acc"])):
			pos = i
			break
	if pos >= MAX_SCORES:
		return -1
	board.insert(pos, entry)
	while board.size() > MAX_SCORES:
		board.pop_back()
	var cfg := ConfigFile.new()
	cfg.set_value("scores", "list", board)
	cfg.save(SAVE_PATH)
	return pos

# ---------- small UI helpers ----------
func _label(text: String, font_size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 26)
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", 10)
	_buttons.append(b)
	return b

func _spacer(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c
