extends SceneTree
# guards: src/presentation/pilot_vault.gd _drive pose

# Patch's visor comes down over the eyes for the ultimate and only then. Tally and Tarn keep both hands below the head
# while the ball carves. Both are read from the model files themselves, so a stale import cannot answer for them.
const GameEvents := preload("res://src/core/game_events.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Live := preload("res://src/presentation/pilot_liveliness.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const T := preload("res://tests/support/t.gd")
const MODEL := "res://assets/models/pilot_%s_craft.glb"
# The seat and the yoke as in craft_ball.gd, whose script would load half the game.
const SEAT := Transform3D(Basis(Vector3(1.04, 0, 0), Vector3(0, 1.04, 0), Vector3(0, 0, 1.04)), Vector3(0, -0.058, 0))
const YOKE := Transform3D(Vector3(1.17, 0, 0), Vector3.UP, Vector3.BACK, Vector3(0, -0.287, -0.416))
const SAMPLES := 8
const HZ := 60


class Rider:
	extends RefCounted
	var state := BallState.new()

	func drive_heading() -> Vector3:
		return Vector3.ZERO

	func shown_position() -> Vector3:
		return Vector3.ZERO


var _t := T.new("pilot_visor_and_hands_test")
var _skel: Skeleton3D
var _animator: AnimationPlayer


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_visor()
	for id: String in ["tally", "tarn"]:
		for speed: float in [0.0, 8.0, 12.0]:
			_hands(id, speed)
	quit(_t.verdict())


func _seat(pilot: String) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var read := document.append_from_file(MODEL % pilot, state)
	assert(read == OK)
	var model := document.generate_scene(state) as Node3D
	root.add_child(model)
	_skel = model.find_children("*", "Skeleton3D", true, false)[0]
	_animator = model.find_children("*", "AnimationPlayer", true, false)[0]
	return model


func _visor() -> void:
	var model := _seat("patch")
	for clip: String in ["idle_loop", "ult_ride_loop", "ult_strike"]:
		var least := 2
		var most := 0
		for i in SAMPLES:
			var eyes := _eyes_covered(model, clip, float(i) / (SAMPLES - 1))
			least = mini(least, eyes)
			most = maxi(most, eyes)
		var want := 0 if clip == "idle_loop" else 2
		var label := "visor is up throughout idle_loop" if want == 0 else "visor covers both eyes throughout " + clip
		var _held := _t.check(label, least == want and most == want, "%d to %d eyes behind it" % [least, most])
	var _down := _t.eq("eyes behind the visor at the end of ult_windup", _eyes_covered(model, "ult_windup", 1.0), 2)
	var _up := _t.eq("eyes behind the visor at the end of ult_recover", _eyes_covered(model, "ult_recover", 1.0), 0)
	model.free()


# How many eyes have the visor's drawn surface straight before their middle, at this share of the clip.
func _eyes_covered(model: Node3D, clip: String, share: float) -> int:
	_animator.play(clip)
	_animator.seek(_animator.current_animation_length * share * 0.9999, true)
	var visor := model.find_child("WornGoggles", true, false) as MeshInstance3D
	var glass := _drawn(visor, 0)
	var faces: PackedInt32Array = visor.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var pilot := model.find_child("Pilot", true, false) as MeshInstance3D
	var surface := range(pilot.mesh.get_surface_count()).find_custom(
		func(i: int) -> bool: return pilot.mesh.surface_get_material(i).resource_name == "eye")
	var eyes := _drawn(pilot, surface)
	var covered := 0
	for side: float in [-1.0, 1.0]:
		var middle := Vector3.ZERO
		for at in eyes:
			middle += at * 2.0 / eyes.size() if at.x * side > 0.0 else Vector3.ZERO
		for i in range(0, faces.size(), 3):
			if Geometry3D.ray_intersects_triangle(middle, Vector3.FORWARD, glass[faces[i]], glass[faces[i + 1]], glass[faces[i + 2]]) != null:
				covered += 1
				break
	return covered


# Where the bones put each vertex, seen from a head that is held level.
func _drawn(part: MeshInstance3D, surface: int) -> PackedVector3Array:
	var head := _skel.find_bone("head")
	var to_rest := _skel.get_bone_global_rest(head) * _skel.get_bone_global_pose(head).affine_inverse()
	var arrays := part.mesh.surface_get_arrays(surface)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var binds: Array[Transform3D] = []
	for i in part.skin.get_bind_count():
		var bone := part.skin.get_bind_bone(i)
		if bone < 0:
			bone = _skel.find_bone(part.skin.get_bind_name(i))
		binds.append(to_rest * _skel.get_bone_global_pose(bone) * part.skin.get_bind_pose(i))
	var per := roundi(float(bones.size()) / at.size())
	var drawn := PackedVector3Array()
	for v in at.size():
		var sum := Vector3.ZERO
		for k in range(v * per, (v + 1) * per):
			if weights[k] > 0.0:
				sum += binds[bones[k]] * at[v] * weights[k]
		var _full := drawn.append(sum)
	return drawn


# Seated at the yoke as in the ball: 1.5 s at rest (speed 0) or carving straight ahead.
func _hands(id: String, speed: float) -> void:
	var model := _seat(id)
	model.transform = SEAT
	var yoke := Node3D.new()
	root.add_child(yoke)
	yoke.transform = YOKE
	var live := Live.attach(model, id) as Live
	live.reduced_motion_override = 0
	live.bind_cockpit_controls({"yoke": yoke})
	var rider := Rider.new()
	rider.state.grounded = true
	rider.state.carving = speed > 0.0
	rider.state.velocity = Vector3.FORWARD * speed
	var events := GameEvents.new()
	live.bind_travel(rider, events, Reactions.driver_for(model, id))
	_animator.play("idle_loop")
	for tick in roundi(1.5 * HZ):
		live._process(1.0 / HZ)
		live.step_motion(1.0 / HZ)
	_animator.seek(0.0, true)
	live.step_now()
	var head := _height("head")
	var left := _height("hand.L") - head
	var right := _height("hand.R") - head
	var when := "at rest" if speed == 0.0 else "carving at %d m/s" % roundi(speed)
	var _low := _t.check("%s keeps both hands below the head %s" % [id, when], maxf(left, right) < 0.0, "left %+.2f m, right %+.2f m" % [left, right])
	model.free()
	yoke.free()
	events.free()


func _height(bone: String) -> float:
	return (_skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone(bone))).origin.y
