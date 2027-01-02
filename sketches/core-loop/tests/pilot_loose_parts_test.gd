extends SceneTree
# Ears, tails and crests stay alive while a pilot reacts to something in a hard turn. They used to stop dead and snap back.
# The glass is checked on the outermost points of the fur itself, not on a guessed tip.
# guards: src/presentation/pilot_liveliness.gd _feel_parents
# guards: src/presentation/pilot_liveliness.gd _process_modification

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Glance := preload("res://src/presentation/pilot_glance.gd")
const T := preload("res://tests/support/t.gd")

const LOOSE := ["ear.L", "ear.R", "crest", "tail.01", "tail.02"]
const CLIPS := ["wince", "cast_special", "ult_windup", "class_up"]
const START_S := 0.5
const END_S := 1.6
# Inside of the glass, as in pilot_rig_liveliness_test.
const GLASS_M := 0.98
# The worst snap was 26 degrees from one picture to the next; a lively whip stays near 7.
const SNAP_DEG := 10.0
const WAYS := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3(1, 1, 1), Vector3(-1, 1, 1),
	Vector3(1, -1, 1), Vector3(1, 1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, -1, -1), Vector3(-1, -1, -1)]

var _t := T.new("pilot_loose_parts_test")
var _live: SkeletonModifier3D
var _skel: Skeleton3D
var _anim: AnimationPlayer
var _pod: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hero: HeroAssets = HeroAssets.previewing()
	root.add_child(hero)
	for id: String in HeroAssets.PILOTS:
		_pod = Node3D.new()
		_pod.name = "HeroPod"
		root.add_child(_pod)
		var seat: Dictionary = hero.fit_pilot_into(_pod, id, Color.WHITE)
		var glance: Glance = Glance.seat(seat.pilot, id)
		_live = glance.liveliness()
		_live.set("reduced_motion_override", 0)
		_skel = glance.get_skeleton()
		_anim = seat.animator
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var fur := _outermost()
		for clip: String in CLIPS:
			var at := {}
			for hz: int in [60, 90, 120]:
				var got := _ride(clip, hz, fur)
				at[hz] = got.seen
				_say("%s: loose parts go on through %s at %d Hz" % [id, clip, hz], got.frozen <= 0.1, "%.0f %% of the pictures stood still" % (100.0 * got.frozen))
				_say("%s: nothing snaps in %s at %d Hz" % [id, clip, hz], got.snap < SNAP_DEG, "%.1f degrees in one picture" % got.snap)
				_say("%s: fur stays in the glass in %s at %d Hz" % [id, clip, hz], got.out < GLASS_M, "%.3f m" % got.out)
			var apart := maxf(_apart(at[60], at[90]), _apart(at[60], at[120]))
			_say("%s: %s looks the same at every frame rate" % [id, clip], apart < 4.0, "%.2f degrees apart" % apart)
		_live.set("reduced_motion_override", 1)
		# An angle between two equal turns still reads as up to 0.06 degrees.
		var calm: float = _ride("wince", 60, {}).snap
		_say(id + ": reduced motion keeps them still", calm < 0.1, "%.3f degrees" % calm)
		_pod.free()
	hero.free()
	quit(_t.verdict())


# The outer points of each loose part, in the space of its bone.
func _outermost() -> Dictionary:
	var out := {}
	for mesh: MeshInstance3D in _skel.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each := roundi(float(bones.size()) / points.size())
			for i in points.size():
				for k in each:
					if weights[i * each + k] <= 0.5:
						continue
					var bind := bones[i * each + k]
					var bone := String(mesh.skin.get_bind_name(bind))
					if bone == "":
						bone = _skel.get_bone_name(mesh.skin.get_bind_bone(bind))
					if bone in LOOSE:
						_keep(out, bone, mesh.skin.get_bind_pose(bind) * points[i])
	return out


func _keep(out: Dictionary, bone: String, point: Vector3) -> void:
	if not out.has(bone):
		var first: Array[Vector3] = []
		for way: Vector3 in WAYS:
			first.append(point)
		out[bone] = first
	var far: Array[Vector3] = out[bone]
	for i in WAYS.size():
		var way: Vector3 = WAYS[i]
		if point.dot(way) > far[i].dot(way):
			far[i] = point


func _say(label: String, ok: bool, detail: String) -> void:
	var _passed := _t.check(label, ok, detail)


func _ride(clip: String, hz: int, fur: Dictionary) -> Dictionary:
	_live.call("reset_state")
	_anim.play("idle_loop", 0.0)
	_anim.advance(0.0)
	var dt := 1.0 / hz
	var last := {}
	var seen := []
	var still := 0
	var counted := 0
	var snap := 0.0
	var out := 0.0
	for tick in roundi(END_S * hz):
		var t := tick * dt
		if tick == roundi(START_S * hz):
			_anim.play(clip, 0.1)
			_live.call("trigger_reaction", clip)
		_anim.advance(dt)
		_live.call("step_motion", dt, Vector3(3.0, 0.0, -17.0), 3.0 if t < 0.9 else -3.0)
		var authored := _poses()
		_live.call("step_now")
		var now := {}
		var moved := 0.0
		for bone: String in LOOSE:
			var i := _skel.find_bone(bone)
			if i < 0:
				continue
			now[bone] = _skel.get_bone_pose_rotation(i) * (authored[i] as Transform3D).basis.get_rotation_quaternion().inverse()
			if last.has(bone):
				moved = maxf(moved, _between(now[bone], last[bone]))
			for point: Vector3 in fur.get(bone, []):
				out = maxf(out, (_skel.get_bone_global_pose(i) * point).distance_to(_skel.global_transform.affine_inverse() * _pod.global_position))
		if t > START_S:
			snap = maxf(snap, moved)
		if tick % roundi(hz / 30.0) == 0:
			if t > START_S and _anim.current_animation == clip:
				counted += 1
				still += int(_apart([now], [seen.back()]) < 0.05)
			seen.append(now)
		last = now
		for i in _skel.get_bone_count():
			_skel.set_bone_pose(i, authored[i])
	return {"frozen": float(still) / maxf(1.0, counted), "snap": snap, "out": out, "seen": seen}


func _poses() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for i in _skel.get_bone_count():
		poses.append(_skel.get_bone_pose(i))
	return poses


func _apart(a: Array, b: Array) -> float:
	var worst := 0.0
	for i in mini(a.size(), b.size()):
		for bone: String in a[i]:
			worst = maxf(worst, _between(a[i][bone], b[i][bone]))
	return worst


func _between(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(a.angle_to(b))
