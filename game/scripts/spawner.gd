extends Node3D

## Spawns waves of hawks at random free spawn points.

signal _spot_freed

const TOTAL_ROUNDS := 100
var HAWKS_PER_ROUND := 3
const ROUND_BREAK := 4

@export var target_scene: PackedScene
@export var spawn_every := 1.2

var _spots: Array = []
var _occupied: Array[Node3D] = []

func _ready() -> void:
	_spots = $SpawnPoints.get_children()
	if target_scene == null or _spots.is_empty():
		return

	var timer := Timer.new()
	timer.one_shot = true
	add_child(timer)
	for round_number in range(1, TOTAL_ROUNDS + 1):
		var spawn_interval := _spawn_interval_for_round(round_number)
		var hawks := _hawks_for_round(round_number)
		timer.start(spawn_interval if round_number == 1 else ROUND_BREAK)
		await timer.timeout
		await _play_round(timer, spawn_interval, hawks)

func _spawn_interval_for_round(round_number: int) -> float:
	var difficulty_step := floori((round_number - 1) / 5.0)
	return spawn_every * pow(0.95, difficulty_step)

func _hawks_for_round(round_number: int) -> int:
	var completed_steps := floori(round_number / 3.0)
	return HAWKS_PER_ROUND + (round_number - 1) + 3 * completed_steps

func _play_round(timer: Timer, spawn_interval: float, hawks: int) -> void:
	for hawk_number in range(hawks):
		if hawk_number > 0:
			timer.start(spawn_interval)
			await timer.timeout
		while _occupied.size() == _spots.size():
			await _spot_freed
		_spawn()
	while not _occupied.is_empty():
		await _spot_freed

func _spawn() -> void:
	if target_scene == null or _spots.is_empty():
		return

	var open_spots := _spots.filter(func(spot): return not _occupied.has(spot))
	if open_spots.is_empty():
		return

	var spot: Node3D = open_spots.pick_random()
	var bird := target_scene.instantiate() as Node3D
	bird.position = to_local(spot.global_position)
	_occupied.append(spot)
	bird.tree_exited.connect(_release_spot.bind(spot), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(bird)

func _release_spot(spot: Node3D) -> void:
	_occupied.erase(spot)
	_spot_freed.emit()
