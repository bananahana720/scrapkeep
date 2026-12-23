# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# A mountain has landed, and a pilot who looks elsewhere knows it: the camera shakes once, a ring of dust rolls past the
# ball and stones jump round it. None of it has a body or turns the ball, it stays low, it lies thin over the way out, and
# nothing is left of it. With reduced motion the camera does not shake. A mountain that came down unseen does none of it.
# PLANT --plant-still -> [the ring rolls past the ball]
# PLANT --plant-veil -> [the way out stays in sight]
# PLANT --plant-calm -> [the camera is shaken once]
# PLANT --plant-tall -> [a pilot looks over it]
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

const RIG := "res://src/world/park/isle_rig.gd"
const WAVE := "res://src/world/park/landing_wave.gd"
const RAYS := 96
const GROUND := 46.0
const GATES := Vector3(0, 46, 666)
const PLANTS := {
	"--plant-still": [WAVE, "(1.0 - exp(-age / SLOWS_S))", "0.1"],
	"--plant-veil": [WAVE, "const HAZE := 0.2", "const HAZE := 1.0"],
	"--plant-calm": [RIG, "		_pilot.shockwave.emit(foot, LAND_SHAKE)", "		pass"],
	"--plant-tall": [WAVE, "const FLAT := 0.42", "const FLAT := 1.6"],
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

var t := T.new("isle_landing_test")
var _script: GDScript
var _solid: Shape3D
var _world: Node3D
var _player: Player
var _rig
var _hz := 60
var _kept: Array[GDScript] = []
var _shakes: Array[float] = []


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
		await _rolls_past()
		await _unseen()
	Engine.physics_ticks_per_second = rate
	_camera_obeys()
	quit(t.verdict())


# The rig as it is, or with one line of it spoilt.
func _rig_script() -> GDScript:
	for word in OS.get_cmdline_user_args():
		if not PLANTS.has(word):
			continue
		var path: String = PLANTS[word][0]
		var plain := FileAccess.get_file_as_string(path)
		var spoilt := plain.replace(PLANTS[word][1], PLANTS[word][2])
		t.check("the fault is planted", spoilt != plain)
		var script := GDScript.new()
		script.source_code = spoilt
		script.take_over_path(path)
		script.reload()
		_kept.append(script)
		if path == RIG:
			return script
	return load(RIG)


# The ball rolls away from the mountain, and the pilot has his back to it.
func _rolls_past() -> void:
	await _build(Vector3(-60, 47.05, 500))
	_rig.bring_to(_rig.FALLING, Bowl.new(), _player)
	# Held until the blow, so that it is the same roll at every rate.
	await _until_down(func() -> void: _player.reset_to(Vector3(-60, 47.05, 500)))
	_player.reset_to(Vector3(-60, 47.05, 500), Vector3.FORWARD * 24.0)
	var waves := _world.find_children("LandingWave", "", true, false)
	t.check(_named("a ring of dust starts"), waves.size() == 1 and waves[0].visible)
	t.check(_named("the camera is shaken once"), _shakes.size() == 1 and _shakes[0] > 0.0, str(_shakes))
	if waves.size() != 1:
		_close()
		return
	var wave = waves[0]
	t.check(_named("it has no body"), wave.find_children("*", "CollisionObject3D", true, false).is_empty())
	var foot: Vector3 = _rig.tip_point()
	var passed := INF
	var jumped := 0
	var top := 0.0
	var veil := 0.0
	var beside := 0.0
	var bent := 0.0
	for k in 7 * _hz:
		await physics_frame
		if not is_instance_valid(wave) or wave.is_queued_for_deletion():
			break
		var ball := _player.shown_position()
		bent = maxf(bent, absf(ball.x + 60.0))
		if passed == INF and wave.radius() > (ball - foot).slide(Vector3.UP).length():
			passed = float(k) / _hz
		jumped = maxi(jumped, wave.jumping())
		for i in RAYS:
			var one: Dictionary = wave.puff(i)
			top = maxf(top, one.at.y + one.size.y * 0.5 - one.ground)
			var way := Vector2(one.at.x - foot.x, one.at.z - foot.z).angle()
			var off := absf(angle_difference(way, Vector2(GATES.x - foot.x, GATES.z - foot.z).angle()))
			if off < 0.3:
				veil = maxf(veil, one.thick)
			elif off > 1.0:
				beside = maxf(beside, one.thick)
	t.check(_named("the ring rolls past the ball"), passed < 3.0, "after %.2f s" % passed)
	t.check(_named("stones jump round it"), jumped >= 5, "%d at once" % jumped)
	t.check(_named("a pilot looks over it"), top > 2.0 and top < 8.5, "%.1f m high" % top)
	t.check(_named("the way out stays in sight"), veil < 0.12 and beside > 0.35, "%.2f there, %.2f elsewhere" % [veil, beside])
	t.check(_named("the ball rolls on straight"), bent < 0.3, "%.2f m aside" % bent)
	await _wait(0.2)
	t.check(_named("nothing is left of it"), _world.find_children("LandingWave", "", true, false).is_empty())
	_close()


func _unseen() -> void:
	await _build(Vector3(-80, 47.05, 520))
	_rig.bring_to(_rig.LANDED, Bowl.new(), _player)
	await _wait(0.2)
	t.check(_named("unseen: no dust and no shake"), _shakes.is_empty() and _world.find_children("LandingWave", "", true, false).is_empty())
	_close()


func _camera_obeys() -> void:
	var before: bool = MotionPrefs.reduced_motion
	for reduced: bool in [false, true]:
		var camera := ChaseCamera.new()
		MotionPrefs.reduced_motion = reduced
		camera.shake(1.0)
		t.check("the camera shakes%s" % (" not at all with reduced motion" if reduced else ""), (camera.shake_amplitude() == 0.0) == reduced)
		camera.free()
	MotionPrefs.reduced_motion = before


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
	_shakes.clear()
	_player.shockwave.connect(func(_at: Vector3, strength: float) -> void: _shakes.append(strength))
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


func _named(what: String) -> String:
	return "%s, %d Hz" % [what, _hz]
