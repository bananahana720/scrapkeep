extends SceneTree

# A Warden with three drones around it: who looks near the Warden hooks the Warden. A drone takes the hook only with the
# aim on its body or clearly nearer to its edge. What the mark shows is what the press takes.
# PLANT --plant-no-lead -> [beside both, the Warden takes the hook]
# PLANT --plant-calls-up -> [a Warden that is not open yet is no target]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Intent := preload("res://src/movement/intent.gd")
const Warden := preload("res://src/combat/warden.gd")

const RATES := [60, 90, 120]
const BALL := Vector3(0.0, 200.0, 0.0)
const EYE := Vector3(0.0, 1.0, 5.0)
const WARDEN_M := 35.0
const WARDEN_RADIUS := 2.8
const DRONE_RADIUS := 0.8


class Machine extends StaticBody3D:
	var radius := 0.8
	var kind := "drone"
	var threat_level := 1.0
	var spec := {}

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position

	func anchor_velocity() -> Vector3:
		return Vector3.ZERO


class Big extends Machine:
	var open := true

	func draws_hook() -> bool:
		return open or T.plant_active("--plant-calls-up")


class Bare extends Machine:
	pass


class Fight:
	var opened := false

	func laid_open() -> bool:
		return opened


var t := T.new("harpoon_warden_first_test")
var _player
var _source := Intent.Scripted.new()
var _tuning := Tuning.new()
var _warden: Machine
var _drones: Array[Node3D] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_says_so()
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(_tuning, events, Vector3.ZERO)
	_player.source = _source
	_warden = _machine(Bare.new() if T.plant_active("--plant-no-lead") else Big.new(), WARDEN_RADIUS)
	for i in 3:
		_drones.append(_machine(Machine.new(), DRONE_RADIUS))
	await physics_frame
	await physics_frame
	await _who_wins()
	await _holds()
	await _crowd()
	if not T.plant_active("--plant-no-lead"):
		await _guarded()
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		await _press(hz)
	quit(t.verdict())


func _machine(body: Machine, radius: float) -> Machine:
	body.radius = radius
	body.collision_layer = Augments.ENEMY_MASK
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = radius
	body.add_child(shape)
	body.add_to_group("enemy")
	root.add_child(body)
	return body


# The real Warden: open to the hook, but for one whose fight says when.
func _says_so() -> void:
	var warden := Warden.new()
	t.check("every Warden draws the hook", warden.draws_hook())
	warden.mount_driver = RefCounted.new()
	t.check("also one whose fight says nothing of it", warden.draws_hook())
	var fight := Fight.new()
	warden.mount_driver = fight
	t.check("one whose fight opens it does not before", not warden.draws_hook())
	fight.opened = true
	t.check("and does then", warden.draws_hook())
	warden.free()


func _look(deg: float) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-deg))


# A body whose nearer EDGE lies so many degrees beside straight ahead, as the eye sees it: right of it, or left if negative.
func _put(body: Machine, edge_deg: float, metres: float) -> void:
	var half := rad_to_deg(atan(body.radius / metres))
	body.global_position = BALL + EYE + _look(edge_deg + (half if edge_deg >= 0.0 else -half)) * metres


func _apart() -> void:
	for i in 3:
		_drones[i].global_position = BALL + Vector3(0.0, 30.0 * i, 60.0)


func _fresh() -> void:
	_player.release_grapple()
	_player.reset_to(BALL)
	_player.kit.aim = Augments.no_aim()
	_player.kit.lock_body = null
	_player.kit.lock_best.clear()


func _aim(deg := 0.0) -> Dictionary:
	_player.kit.aim = Harpoon.target(_player.kit, _tuning, root.get_world_3d().direct_space_state, get_nodes_in_group("enemy"),
		BALL + EYE, _look(deg), BALL)
	return _player.kit.aim


func _settle() -> void:
	await physics_frame
	await physics_frame
	_fresh()


func _who_wins() -> void:
	# How far the edge of the nearest drone and the edge of the Warden lie beside the aim, and who takes the hook.
	for case in [[4.0, 5.0, true], [3.0, 5.5, true], [6.0, 5.0, true], [1.0, 5.0, false], [0.5, 8.0, false], [2.0, 2.5, true]]:
		for metres in [8.0, 15.0, 30.0]:
			_put(_drones[0], case[0], metres)
			_put(_drones[1], -case[0] - 9.0, metres)
			_put(_drones[2], case[0] + 7.0, metres)
			_put(_warden, -case[1], WARDEN_M)
			await _settle()
			var got = _aim().get("body")
			var name := "drone %.1f degrees and %.0f m away, Warden %.1f" % [case[0], metres, case[1]]
			if case[2]:
				t.check("beside both, the Warden takes the hook", got == _warden, name)
			else:
				t.check("a drone clearly nearer to the aim takes it", got == _drones[0], name)
	_apart()
	_put(_warden, -4.0, WARDEN_M)
	_drones[0].global_position = BALL + EYE + _look(0.0) * 12.0
	await _settle()
	t.check("a drone with the aim on its body takes it", _aim().get("body") == _drones[0], "in front of the Warden")
	_put(_drones[0], 1.5, 12.0)
	_warden.global_position = BALL + EYE + _look(0.0) * WARDEN_M
	await _settle()
	t.check("the aim on the Warden takes the Warden", _aim().get("body") == _warden, "drone 1.5 degrees beside the aim")


# The hand trembles where the choice tips over: the mark changes once at most.
func _holds() -> void:
	_apart()
	_put(_drones[0], 0.0, 15.0)
	_put(_warden, -9.0, WARDEN_M)
	await _settle()
	var most := 0
	for step in 90:
		var middle := 2.0 - step * 0.1
		var flips := 0
		var last = null
		for shake in 24:
			var body = _aim(middle + (0.3 if shake % 2 == 0 else -0.3)).get("body")
			flips += int(shake > 0 and body != last)
			last = body
		most = maxi(most, flips)
	t.check("a trembling aim never makes the mark jump to and fro", most <= 1, "most changes at one place: %d" % most)


# Only a few machines are looked at closely. A crowd nearer to the aim, but not clearly nearer, never pushes the Warden out.
func _crowd() -> void:
	var more: Array[Node3D] = []
	for i in 120:
		var drone := _machine(Machine.new(), DRONE_RADIUS)
		_put(drone, 5.0 + 0.1 * i, 8.0 + 0.2 * i)
		more.append(drone)
	_apart()
	_put(_warden, -7.0, WARDEN_M)
	await _settle()
	_fresh()
	var lost := 0
	for look in 20:
		lost += int(_aim().get("body") != _warden)
	t.check("a crowd never hides the Warden", lost == 0, "lost in %d of 20 looks" % lost)
	for drone in more:
		drone.free()


func _guarded() -> void:
	_apart()
	_put(_warden, -1.0, WARDEN_M)
	await _settle()
	t.check("the open Warden is the target", _aim().get("body") == _warden)
	_warden.open = false
	var aim := _aim()
	t.check("a Warden that is not open yet is no target", aim.get("body") == null and not aim.has("beyond"), str(aim))
	_put(_warden, -1.0, _tuning.f("rope_range") + 8.0)
	await _settle()
	aim = _aim()
	t.check("nor is it named as too far", not aim.has("beyond"), str(aim))
	_warden.open = true
	t.check("an open one is", _aim().get("beyond", {}).get("body") == _warden)


# The aim wanders from a drone over to the Warden and back, and the press comes at another moment each time.
func _press(hz: int) -> void:
	var wrong := 0
	var took := {}
	for moment in 12:
		_apart()
		_put(_drones[0], 0.0, 15.0)
		_put(_warden, -6.0, WARDEN_M)
		await _settle()
		_player.kit.rewind_left = 0.0
		_player.chain.reset()
		var ticks := roundi((0.1 + moment * 0.07) * hz)
		var shown = null
		for tick in ticks:
			_player.reset_to(BALL)
			shown = _aim(1.0 - 8.0 * sin(PI * tick / hz)).get("body")
			if tick == ticks - 1:
				_source.hold = {"harpoon_held": true}
				_source.press = {"harpoon_pressed": true}
			await physics_frame
		await physics_frame
		_source.hold = {}
		var body = _player.kit.anchor_body if _player.kit.hooked else null
		took[body] = true
		wrong += int(body == null or body != shown)
	t.check("the press takes what the mark showed", wrong == 0, "%d Hz: %d of 12 wrong" % [hz, wrong])
	t.check("both were taken", took.size() == 2, "%d Hz: %d" % [hz, took.size()])
