extends RefCounted

# Shown once, before the player's first slam: a load of ore drops onto the skip with the mark, the skip goes down, the
# lid comes up, the Warden under it is seen, and the lid shuts again. The load is only drawn. It strikes nobody, it
# starts only while the ball is well away, and it opens nothing: no piece can be lost by it.

const Hoist := preload("res://src/combat/pit_hoist.gd")

const DROP := 45.0
const FALL_SECONDS := 1.3
# The ball stays at least this far from the skip until the load is down, however fast it goes.
const CLEAR := 15.0

enum Stage { WAITS, FALLS, SHOWS, OVER }

var stage := Stage.WAITS
var skip := -1

var _age := 0.0
var _load: Node3D


func busy() -> bool:
	return stage == Stage.FALLS or stage == Stage.SHOWS


# Whether a load can drop on a skip at `at` without coming near a ball here.
static func clear_of(at: Vector3, ball: Vector3, speed: float) -> bool:
	return Vector2(ball.x - at.x, ball.z - at.z).length() >= CLEAR + speed * FALL_SECONDS


# True in the one step in which the load lands.
func step(delta: float, rig: Node3D, hoist: Hoist, marked: int, ball: Vector3, speed: float) -> bool:
	match stage:
		Stage.WAITS:
			if marked >= 0 and hoist.at_rest() and clear_of(rig.skip_mark(marked), ball, speed):
				skip = marked
				_age = 0.0
				_load = rig.make_load()
				_load.scale = Vector3.ONE * 1.6
				_place(rig)
				stage = Stage.FALLS
		Stage.FALLS:
			_age += delta
			_place(rig)
			if _age >= FALL_SECONDS:
				rig.shatter_rock(_load)
				_drop_load()
				hoist.demonstrate(skip)
				stage = Stage.SHOWS
				return true
		Stage.SHOWS:
			if hoist.at_rest():
				stage = Stage.OVER
	return false


# The player has slammed: there is nothing left to show.
func end() -> void:
	_drop_load()
	stage = Stage.OVER


func _place(rig: Node3D) -> void:
	var share := minf(1.0, _age / FALL_SECONDS)
	_load.global_position = rig.skip_mark(skip) + Vector3.UP * (1.0 + DROP * (1.0 - share * share))


func _drop_load() -> void:
	if is_instance_valid(_load):
		_load.queue_free()
	_load = null
