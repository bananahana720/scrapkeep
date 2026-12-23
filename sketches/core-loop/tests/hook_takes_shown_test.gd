extends SceneTree

# Two or three steps of the game lie between two pictures. A quick turn can pass another machine in them, and the press
# comes before the next picture. The hook takes what the player saw last, as long as it can still be hooked.
# PLANT --plant-newest -> [the press takes what the last picture showed]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const BALL := Vector3(0.0, 200.0, 0.0)
const EYE := Vector3(0.0, 1.0, 5.0)
const SEEN_DEG := -12.0
const PASSED_DEG := 12.0


class Machine extends StaticBody3D:
	var radius := 1.0
	var kind := "drone"
	var threat_level := 1.0
	var spec := {}
	var open := true

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func draws_hook() -> bool:
		return open


var t := T.new("hook_takes_shown_test")
var _player
var _source := Intent.Scripted.new()
var _tuning := Tuning.new()
var _seen: Machine
var _passed: Machine
var _wall: StaticBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(_tuning, events, Vector3.ZERO)
	_player.source = _source
	_seen = _machine()
	_passed = _machine()
	_wall = StaticBody3D.new()
	_wall.collision_layer = Augments.WORLD_MASK
	_wall.add_child(_shape(BoxShape3D.new()))
	root.add_child(_wall)
	await _drawn()
	_player.set_process(false)
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _case(hz, "the press takes what the last picture showed", _seen)
		await _case(hz, "also with nothing under the aim any more", _seen, "nothing")
		await _case(hz, "a picture that shows the new one counts", _passed, "", 1)
		await _case(hz, "an old picture does not count", _passed, "", 0, ceili(0.1 * hz) + 1)
		await _case(hz, "one that broke meanwhile does not count", _passed, "broken")
		await _case(hz, "nor one that can not be hooked now", _passed, "shut")
		await _case(hz, "nor one out of reach", _passed, "far")
		await _case(hz, "nor one behind a wall", _passed, "wall")
		await _case(hz, "nor one the view has left behind", _passed, "behind")
	quit(t.verdict())


func _shape(form: Shape3D) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	shape.shape = form
	return shape


func _machine() -> Machine:
	var body := Machine.new()
	body.collision_layer = Augments.ENEMY_MASK
	body.collision_mask = 0
	body.add_child(_shape(SphereShape3D.new()))
	body.add_to_group("enemy")
	root.add_child(body)
	return body


func _look(deg: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-deg))


func _aim(deg: float) -> Node3D:
	var kit = _player.kit
	kit.aim = Harpoon.target(kit, _tuning, root.get_world_3d().direct_space_state, get_nodes_in_group("enemy"),
		BALL + EYE, _look(deg), BALL)
	kit.view_aim = kit.aim
	return kit.aim.get("body")


func _picture() -> void:
	_player.kit.shown_aim = {} if T.plant_active("--plant-newest") else _player.kit.view_aim
	_player.kit.shown_tick = Engine.get_physics_frames()


# The game's own picture notes what the hook's mark is on, and forgets it while the rope holds.
func _drawn() -> void:
	_stand()
	await physics_frame
	await physics_frame
	_player.reset_to(BALL)
	_aim(SEEN_DEG)
	await process_frame
	await process_frame
	t.check("each picture notes the target it shows", _player.kit.shown_aim.get("body") == _seen)
	_player.grapple_to(_seen.global_position, Vector3.UP, _seen)
	await process_frame
	await process_frame
	t.check("none while the rope holds", _player.kit.shown_aim.is_empty())
	_player.release_grapple()


func _stand() -> void:
	_seen.global_position = BALL + EYE + _look(SEEN_DEG) * 25.0
	_seen.collision_layer = Augments.ENEMY_MASK
	_seen.open = true
	_passed.global_position = BALL + EYE + _look(PASSED_DEG) * 15.0
	_wall.global_position = BALL + Vector3.DOWN * 62.0


func _case(hz: int, name: String, wanted: Node3D, change := "", later_picture := 0, wait := 1) -> void:
	_stand()
	await physics_frame
	await physics_frame
	_player.release_grapple()
	_player.reset_to(BALL)
	_player.chain.reset()
	var first := _aim(SEEN_DEG)
	_picture()
	match change:
		"nothing":
			_passed.global_position = BALL + Vector3.BACK * 62.0
		"broken":
			_seen.collision_layer = 0
		"shut":
			_seen.open = false
		"far":
			_seen.global_position = BALL + EYE + _look(SEEN_DEG) * 62.0
		"wall":
			_wall.global_position = BALL.lerp(_seen.global_position, 0.5)
		"behind":
			_seen.global_position = BALL + Vector3(-8.0, 0.0, 9.0)
	for step in wait:
		await physics_frame
		_player.body().linear_velocity = Vector3.ZERO
	var now := _aim(PASSED_DEG + (25.0 if change == "nothing" else 0.0))
	if later_picture > 0:
		_picture()
	_source.hold = {"harpoon_held": true}
	_source.press = {"harpoon_pressed": true}
	await physics_frame
	_source.press = {}
	_source.hold = {}
	var took = _player.kit.anchor_body if _player.kit.hooked else null
	t.check(name, first == _seen and now == (null if change == "nothing" else _passed) and took == wanted,
		"%d Hz: saw %s, then %s, took %s" % [hz, _name(first), _name(now), _name(took)])


func _name(body) -> String:
	return "the first" if body == _seen else "the second" if body == _passed else "nothing"
