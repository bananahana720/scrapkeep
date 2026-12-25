# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# A mountain has landed, and a pilot who looks elsewhere knows it: the camera shakes once, the blow runs past the ball and
# stones jump round it. A closed front of dust rolls out to 110 m and no farther, of clouds that never get flat. At the foot dust shoots out wider than the rock, still stands after 4 s and is thin
# after 8. None of it has a body or turns the ball, away from the foot it is so low that a pilot looks over it, it lies
# thin on the sight from the ball to the way out, and nothing is left of it. What stays are the slabs that lean round the
# tip: as solid as they look, and clear of the road. With reduced motion the camera does not shake. A mountain that came down unseen does none of it.
# PLANT --plant-still -> [the blow runs past the ball]
# PLANT --plant-veil -> [the way out stays in sight]
# PLANT --plant-calm -> [the camera is shaken once]
# PLANT --plant-tall -> [a pilot looks over it]
# PLANT --plant-flat -> [no cloud of the front is flat]
# PLANT --plant-far -> [the front ends in the bowl]
# PLANT --plant-gaps -> [the front is closed]
# PLANT --plant-short -> [the dust at the foot stands after 4 s]
# PLANT --plant-ghost -> [the slabs are as solid as they look]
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
	"--plant-veil": [WAVE, "const HAZE := 0.16", "const HAZE := 1.0"],
	"--plant-calm": [RIG, "		_pilot.shockwave.emit(foot, LAND_SHAKE)", "		pass"],
	"--plant-tall": [WAVE, "const ROUND := 0.7", "const ROUND := 1.6"],
	"--plant-gaps": [WAVE, "const OVERLAP := 1.7", "const OVERLAP := 0.5"],
	"--plant-flat": [WAVE, "const ROUND := 0.7", "const ROUND := 0.3"],
	"--plant-far": [WAVE, "const END_M := 110.0", "const END_M := 160.0"],
	"--plant-short": [WAVE, "const FOOT_STANDS_S := Vector2(4.2, 8.4)", "const FOOT_STANDS_S := Vector2(1.0, 2.4)"],
	"--plant-ghost": [RIG, "		body.add_child(solid, true)", "		solid.free()"],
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
	var gap := 0.0
	var flattest := INF
	var farthest := 0.0
	var gone_after := 0.0
	var foot_high := 0.0
	var wide_at_4 := 0.0
	var thick_at_4 := 0.0
	var thick_at_8 := 0.0
	var sight := 0.0
	for k in 10 * _hz:
		await physics_frame
		if not is_instance_valid(wave) or wave.is_queued_for_deletion():
			break
		var ball := _player.shown_position()
		bent = maxf(bent, absf(ball.x + 60.0))
		if passed == INF and wave.radius() > (ball - foot).slide(Vector3.UP).length():
			passed = float(k) / _hz
		jumped = maxi(jumped, wave.jumping())
		var age := float(k) / _hz
		var eye := Vector2(ball.x, ball.z)
		for i in wave.count():
			var one: Dictionary = wave.puff(i)
			var at := Vector2(one.at.x, one.at.z)
			var near := Geometry2D.get_closest_point_to_segment(at, eye, Vector2(GATES.x, GATES.z))
			if at.distance_to(near) < one.size.x * 0.5:
				sight = maxf(sight, one.thick)
			var high: float = one.at.y + one.size.y * 0.5 - one.ground
			if i >= RAYS * 2:
				if absf(age - 4.0) < 0.05 and one.thick > 0.3:
					# So wide is the rock there.
					var rock := 7.0 + 0.45 * maxf(0.0, one.at.y - foot.y)
					wide_at_4 = maxf(wide_at_4, at.distance_to(Vector2(foot.x, foot.z)) + one.size.x * 0.3 - rock)
				if absf(age - 4.0) < 0.05:
					thick_at_4 = maxf(thick_at_4, one.thick)
				elif age > 8.0:
					thick_at_8 = maxf(thick_at_8, one.thick)
				continue
			var away := at.distance_to(Vector2(foot.x, foot.z))
			if one.thick > 0.01:
				flattest = minf(flattest, one.size.y / one.size.x)
				farthest = maxf(farthest, away)
				gone_after = maxf(gone_after, age)
			if away < 50.0:
				foot_high = maxf(foot_high, high)
			elif away > 85.0:
				top = maxf(top, high)
			if i >= RAYS:
				continue
			var next: Dictionary = wave.puff((i + 1) % RAYS)
			if one.thick > 0.05 and next.thick > 0.05:
				gap = maxf(gap, at.distance_to(Vector2(next.at.x, next.at.z)) / (0.5 * (one.size.x + next.size.x)))
			var way := Vector2(one.at.x - foot.x, one.at.z - foot.z).angle()
			var off := absf(angle_difference(way, Vector2(GATES.x - foot.x, GATES.z - foot.z).angle()))
			if off < 0.3:
				veil = maxf(veil, one.thick)
			elif off > 1.0:
				beside = maxf(beside, one.thick)
	t.check(_named("the blow runs past the ball"), passed < 3.0, "after %.2f s" % passed)
	t.check(_named("stones jump round it"), jumped >= 5, "%d at once" % jumped)
	t.check(_named("a pilot looks over it"), top > 2.0 and top < 8.5, "%.1f m high" % top)
	t.check(_named("near the foot it is higher"), foot_high > top * 1.3, "%.1f m" % foot_high)
	t.check(_named("no cloud of the front is flat"), flattest > 0.55, "%.2f as high as wide" % flattest)
	t.check(_named("the front ends in the bowl"), farthest > 90.0 and farthest < 111.0 and gone_after < 1.8, "%.0f m out, gone after %.2f s" % [farthest, gone_after])
	t.check(_named("the front is closed"), gap > 0.0 and gap < 0.75, "%.2f of a cloud to the next" % gap)
	t.check(_named("the dust at the foot stands after 4 s"), thick_at_4 > 0.4, "%.2f" % thick_at_4)
	t.check(_named("wider than the rock"), wide_at_4 > 6.0, "%.1f m wider" % wide_at_4)
	t.check(_named("and is thin after 8"), thick_at_8 < 0.08, "%.2f" % thick_at_8)
	t.check(_named("nothing thick stands between the ball and the way out"), sight < 0.15, "%.2f" % sight)
	t.check(_named("the way out stays in sight"), veil < 0.12 and beside > 0.35, "%.2f there, %.2f elsewhere" % [veil, beside])
	t.check(_named("the ball rolls on straight"), bent < 0.3, "%.2f m aside" % bent)
	await _wait(0.2)
	_slabs_stand()
	t.check(_named("nothing is left of it"), _world.find_children("LandingWave", "", true, false).is_empty())
	_close()


# From above onto each slab: a ball meets the rock where the slab is drawn. And none reaches the lane.
func _slabs_stand() -> void:
	var road := _world.get_node_or_null("KeelRoad")
	if not t.check(_named("the road is there with its slabs"), road != null):
		return
	var slabs := road.get_node("Rock").find_children("Slab*", "MeshInstance3D", false, false)
	var space := _world.get_world_3d().direct_space_state
	var off := 0.0
	var lane := INF
	var out := 0
	for slab: MeshInstance3D in slabs:
		var faces := slab.mesh.get_faces()
		var highest := Vector3.DOWN * 1000.0
		for k in range(0, faces.size(), 3):
			for n in 3:
				lane = minf(lane, absf((slab.global_transform * faces[k + n]).x))
			var at := slab.global_transform * ((faces[k] + faces[k + 1] + faces[k + 2]) / 3.0)
			highest = at if at.y > highest.y else highest
		var ray := PhysicsRayQueryParameters3D.create(highest + Vector3.UP * 0.5, highest + Vector3.DOWN * 0.5, road.collision_layer)
		ray.exclude = [_rig.tip.get_rid()]
		var hit := space.intersect_ray(ray)
		off = maxf(off, INF if hit.is_empty() else absf(hit.position.y - highest.y))
		out += int(highest.y > GROUND + 3.0)
	t.check(_named("five slabs lean round the tip"), slabs.size() == 5 and out == 5, "%d, %d of them over 3 m high" % [slabs.size(), out])
	t.check(_named("the slabs are as solid as they look"), off < 0.3, "%.2f m off" % off)
	t.check(_named("and leave the lane free"), lane > 10.5, "%.1f m from its middle" % lane)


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
