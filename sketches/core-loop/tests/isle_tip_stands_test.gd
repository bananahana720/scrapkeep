# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# The mountain comes down while the ball is in a place of its own. The tip stands beside the road and does not wait for it:
# it stops a ball as soon as none is in the room it stands in. The road waits until the ball is off its strip.
#   gates  the ball waits near the gates, beside the place where it comes down: the tip is solid, no road comes up under the ball, and it is not moved
#   inside the ball flies in the tip's own room: the rock lets it out and closes behind it
#   away   the ball is elsewhere: tip and road stand as soon as the tip is as deep as it goes
# PLANT --plant-waits -> [gates: the standing tip is solid, 60 Hz], [gates: it stops a ball, 60 Hz]
# PLANT --plant-shuts -> [inside: the rock stays soft round the ball, 60 Hz]
const T := preload("res://tests/support/t.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const Augments := preload("res://src/movement/augments.gd")

const RIG := "res://src/world/park/isle_rig.gd"
const GROUND := 46.0
const GATES := Vector3(0, 47.05, 655)
# So long after the last blow the mountain goes with the ball no more.
const SETTLED_S := 3.2
const PLANTS := {
	"--plant-waits": ["	if _is_solid() or _bored() < 1.0 or not _tip_is_clear():", "	if _is_solid() or _bored() < 1.0 or not _tip_is_clear() or not _road_is_clear():"],
	"--plant-shuts": ["	if _is_solid() or _bored() < 1.0 or not _tip_is_clear():", "	if _is_solid() or _bored() < 1.0:"],
}

class Bowl:
	func surface_moved() -> void:
		pass

	func height(_x: float, _z: float) -> float:
		return GROUND

	func heights(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		out.resize(points.size())
		out.fill(GROUND)
		return out

var t := T.new("isle_tip_stands_test")
var _script: GDScript
var _solid: Shape3D
var _world: Node3D
var _player: Player
var _rig
var _hz := 60


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_script = _rig_script()
	var scene: Node = load("res://assets/models/park/landmark_sky_island_tip.glb").instantiate()
	_solid = scene.find_children("*", "CollisionShape3D", true, false)[0].shape
	scene.free()
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_hz = hz
		await _gates()
		await _inside()
		await _away()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


# The rig as it is, or with one line of it spoilt.
func _rig_script() -> GDScript:
	for word in OS.get_cmdline_user_args():
		if not PLANTS.has(word):
			continue
		var plain := FileAccess.get_file_as_string(RIG)
		var spoilt := plain.replace(PLANTS[word][0], PLANTS[word][1])
		t.check("the fault is planted", spoilt != plain)
		var script := GDScript.new()
		script.source_code = spoilt
		script.take_over_path(RIG)
		script.reload()
		return script
	return load(RIG)


func _gates() -> void:
	await _build(GATES)
	_rig.bring_to(_rig.FALLING, Bowl.new(), _player)
	await _wait(SETTLED_S)
	var waits: Vector3 = _rig.grave() + Vector3(0.0, 1.05, -14.0)
	_player.reset_to(waits)
	await _until_down(func() -> void: pass)
	await _wait(1.0)
	t.check(_named("gates: the ball is where it was"), _player.shown_position().distance_to(waits) < 0.3, "%.2v" % _player.shown_position())
	t.check(_named("gates: no road comes up under it"), not _rig.has_road())
	t.check(_named("gates: the standing tip is solid"), _is_solid())
	var foot: Vector3 = _rig.tip_point()
	for turn: float in [1.0, -1.0]:
		_player.reset_to(Vector3(foot.x, 47.05, foot.z + 22.0 * turn), Vector3.FORWARD * 26.0 * turn)
		var near := INF
		for k in 2 * _hz:
			await physics_frame
			near = minf(near, _off(foot))
		t.check(_named("gates: it stops a ball"), near > 1.5 and near < 12.0, "%.1f m from its middle" % near)
	_player.reset_to(Vector3(-80, 47.05, 520))
	await _wait(1.0)
	t.check(_named("gates: the road comes when the ball is off its strip"), _rig.has_road())
	_close()


func _inside() -> void:
	await _build(Vector3(0, 47.05, 540))
	_rig.bring_to(_rig.FALLING, Bowl.new(), _player)
	# Held in the air where the rock is, all the way down and a second longer.
	var hold := func() -> void:
		_player.reset_to(_rig.tip_point() + Vector3(3.0, 14.0, 0.0))
	await _until_down(hold)
	for k in _hz:
		hold.call()
		await physics_frame
	t.check(_named("inside: the rock stays soft round the ball"), not _is_solid())
	var foot: Vector3 = _rig.tip_point()
	var from := foot + Vector3(3.0, 14.0, 0.0)
	_player.reset_to(from, Vector3.RIGHT * 24.0)
	var slowest := INF
	var out := 0.0
	for k in _hz:
		await physics_frame
		slowest = minf(slowest, _player.state.velocity.slide(Vector3.UP).length())
		out = _off(foot)
		if out > 18.0:
			break
	t.check(_named("inside: it flies out as if there were no rock"), out > 18.0 and slowest > 20.0, "%.1f m out, slowest %.1f m/s" % [out, slowest])
	await _wait(0.2)
	t.check(_named("inside: the rock closes behind it"), _is_solid())
	_close()


func _away() -> void:
	await _build(Vector3(-80, 47.05, 520))
	_rig.bring_to(_rig.FALLING, Bowl.new(), _player)
	await _until_down(func() -> void: pass)
	await _wait(_rig.SINKS_S + 0.2)
	t.check(_named("away: tip and road stand at once"), _is_solid() and _rig.has_road())
	_close()


func _build(ball: Vector3) -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(600, 2, 600)
	deck.add_child(plate)
	deck.position = Vector3(0, GROUND - 1.0, 520)
	_world.add_child(deck)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	_world.add_child(island)
	var shape := CollisionShape3D.new()
	shape.shape = _solid
	_rig = _script.attach(island, shape)
	_player = Player.new()
	var events := Events.new()
	_world.add_child(events)
	_world.add_child(_player)
	_player.source = Intent.Scripted.new()
	_player.setup(Tuning.new(), events, ball)
	_player.reset_to(ball)
	_rig.bring_to(_rig.HANGING, Bowl.new(), _player)
	await physics_frame


func _close() -> void:
	_world.free()


func _until_down(each_tick: Callable) -> void:
	for k in 16 * _hz:
		if _rig.state() == _rig.LANDED:
			return
		each_tick.call()
		await physics_frame
	t.check(_named("the mountain comes down"), false)


func _wait(seconds: float) -> void:
	for k in roundi(seconds * _hz):
		await physics_frame


func _is_solid() -> bool:
	return _rig.tip.collision_layer == Augments.WORLD_MASK and not _rig.tip in _player.body().get_collision_exceptions()


# How far the ball is from the middle of the tip, seen from above.
func _off(foot: Vector3) -> float:
	return (_player.shown_position() - foot).slide(Vector3.UP).length()


func _named(what: String) -> String:
	return "%s, %d Hz" % [what, _hz]
