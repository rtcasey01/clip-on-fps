extends Node3D

signal _spot_freed

## Difficulty per round. Tune these numbers to change how hard each round is.
##   birds:  how many birds pop up this round
##   gap:    seconds between one bird popping up and the next
##   up:     seconds each bird stays fully up before ducking
##   max_up: most birds allowed up at the same time
##   assist: aim-assist strength this round (camera pull toward nearby birds)
## Note: the gun has a 0.5 s cooldown after every shot, so a player gets about 2 shots per second.
const ROUNDS := [
	{"birds": 3,  "gap": 3.0,  "up": 6.0, "max_up": 1, "assist": 0.30},  # 1: practically can't miss
	{"birds": 5,  "gap": 2.2,  "up": 4.5, "max_up": 1, "assist": 0.22},  # 2: easy warm-up
	{"birds": 6,  "gap": 2.0,  "up": 4.0, "max_up": 2, "assist": 0.20},  # 3: two birds can be up now
	{"birds": 7,  "gap": 1.8,  "up": 3.5, "max_up": 2, "assist": 0.17},  # 4: a bit quicker
	{"birds": 8,  "gap": 1.6,  "up": 3.0, "max_up": 2, "assist": 0.14},  # 5: hardest, beatable after a few games
]
const TOTAL_ROUNDS := 5
const FIRST_ROUND_DELAY := 7.0
const SPOT_COOLDOWN := 2.5        # seconds a bush stays empty after its bird is gone
const AFTER_FREE_DELAY := 0.7     # pause before a new bird replaces one that just left/died
const ROUND_BREAK := 8.5
const TREE_SCENE := preload("res://scenes/tree.tscn")
const END_MENU := preload("res://scripts/end_menu.gd")

signal game_over   # emitted after the last round is cleared

@export var target_scene: PackedScene
@export var extra_forest_trees := 100

var _spots: Array = []
var current_round := 0
var _occupied: Array[Node3D] = []
var _freed_at := {}               # spot -> time its last bird disappeared

## enemy spawn/waves
func _ready() -> void:
	ScoreCalculation.reset()   # fresh score/accuracy every game
	_layout_arena()
	_spots = $SpawnPoints.get_children()
	if target_scene == null or _spots.is_empty():
		return

	var timer := Timer.new()
	timer.one_shot = true
	add_child(timer)
	current_round = 1

	var camera := get_node_or_null("../Camera3D")
	for round_number in range(1, ROUNDS.size() + 1):
		var cfg: Dictionary = ROUNDS[round_number - 1]
		timer.start(FIRST_ROUND_DELAY if round_number == 1 else ROUND_BREAK)
		current_round = round_number
		if camera and "aim_assist" in camera:
			camera.aim_assist = cfg["assist"]
		await timer.timeout
		await _play_round(timer, cfg)

	# All rounds done: short pause, then the end-of-game menu
	timer.start(1.5)
	await timer.timeout
	ScoreCalculation.finish()
	game_over.emit()
	_show_end_menu()

func _show_end_menu() -> void:
	var hud := get_node_or_null("../HUD")
	if hud == null:
		return
	for label_name in ["Score", "Accuracy"]:   # the menu shows these now
		var label := hud.get_node_or_null(label_name)
		if label:
			label.hide()
	var menu: Control = END_MENU.new()
	hud.add_child(menu)
	hud.move_child(menu, 0)   # keep the crosshair drawn on top of the menu

func _play_round(timer: Timer, cfg: Dictionary) -> void:
	var limit := mini(int(cfg["max_up"]), _spots.size())
	for bird_number in range(int(cfg["birds"])):
		if bird_number > 0:
			timer.start(cfg["gap"])
			await timer.timeout
		if _occupied.size() >= limit:       # too many birds up: wait for one to go away...
			while _occupied.size() >= limit:
				await _spot_freed
			timer.start(AFTER_FREE_DELAY)     # ...then pause so a kill doesn't look like the bird came right back
			await timer.timeout
		_spawn(cfg["up"])
	while not _occupied.is_empty():          # round ends when the last bird is gone
		await _spot_freed

func _spawn(up_time: float) -> void:
	if target_scene == null or _spots.is_empty():
		return

	var open_spots := _spots.filter(func(spot): return not _occupied.has(spot))
	if open_spots.is_empty():
		return

	# Prefer bushes that have been empty for a while, so a new bird never pops up
	# right where one was just shot. If every open bush is "cooling down", use the
	# one that has been empty the longest.
	var now := Time.get_ticks_msec() / 1000.0
	var rested := open_spots.filter(func(spot): return now - float(_freed_at.get(spot, -INF)) >= SPOT_COOLDOWN)
	var spot: Node3D
	if not rested.is_empty():
		spot = rested.pick_random()
	else:
		spot = open_spots[0]
		for candidate in open_spots:
			if float(_freed_at.get(candidate, -INF)) < float(_freed_at.get(spot, -INF)):
				spot = candidate
	var bird := target_scene.instantiate() as Node3D
	bird.position = to_local(spot.global_position)
	bird.set("up_time", up_time)             # set BEFORE add_child (the bird starts moving in _ready)
	_occupied.append(spot)
	bird.tree_exited.connect(_release_spot.bind(spot), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(bird)

func _release_spot(spot: Node3D) -> void:
	_freed_at[spot] = Time.get_ticks_msec() / 1000.0
	_occupied.erase(spot)
	_spot_freed.emit()


## Arena spawn
func _layout_arena() -> void:
	var camera: Camera3D = $"../Camera3D"
	var origin := camera.global_position
	origin.y = 0.0

	var forest: Node3D = $"../Forest"
	for _i in range(extra_forest_trees):
		var tree := TREE_SCENE.instantiate() as Node3D
		tree.scale = Vector3.ONE * randf_range(1.0, 1.5)
		forest.add_child(tree)

	var trees := forest.get_children()
	for i in range(trees.size()):
		var tree := trees[i] as Node3D
		var direction := _arc_direction(i, trees.size(), 180)
		tree.global_position = origin + direction * randf_range(16, 40)

	var bushes := get_node("../Bushes").get_children()
	for i in range(bushes.size()):
		var bush := bushes[i] as Node3D
		var direction := _arc_direction(i, bushes.size(), 55)
		bush.global_position = origin + direction * randf_range(6, 14)

		var marker := Marker3D.new()
		marker.name = "Spot%d" % (i + 1)
		$SpawnPoints.add_child(marker)
		marker.global_position = bush.global_position + direction * 1.2
		marker.global_position += Vector3.UP * 0.3

func _arc_direction(index: int, count: int, rang: float) -> Vector3:
	var fraction := (index + randf_range(0.35, 0.65)) / count
	var angle := deg_to_rad(lerpf(-rang, rang, fraction))
	return Vector3(sin(angle), 0.0, -cos(angle))
