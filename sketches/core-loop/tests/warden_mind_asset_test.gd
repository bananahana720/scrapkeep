extends SceneTree

const GLB := "res://assets/models/warden_mind.glb"
const REGISTRY := "res://assets/registry.json"
const BUDGETS := "res://assets/asset_budgets.json"
const ID := "warden_mind"
const T := preload("res://tests/support/t.gd")
const RADIUS := 2.8
const HALF_HEIGHT := 1.6
const LOW_BAND := 2.0
const REACH := 1.0
const LENS_OFFSET_Y := -8.0
const PERCH_PIVOT_Y := 2.9
const GRIP_TO_LENS := 6.0
const PERCH_LENS_OFFSET_Y := 6.086
const CLIPS := {
	"idle": 4.0, "pulse_warn": 2.0, "pulse": 0.3, "active": 0.5, "chunk_lost": 1.0, "shrug": 0.4,
	"quote": 1.4, "grip_falter": 0.5, "takeoff": 0.6, "glide": 3.0, "land": 0.5, "knocked_down": 1.0,
	"final_quiet": 2.0,
	"chunk_lost_ring": 1.0, "chunk_lost_middle": 1.0, "chunk_lost_index": 1.0, "shrug_1": 0.4, "shrug_2": 0.4,
	"perch": 1.0,
}
const LOST := {"chunk_lost": 3, "chunk_lost_ring": 2, "chunk_lost_middle": 1, "chunk_lost_index": 0}
const SEAMS := ["ancient_light_seam0", "ancient_light_seam1", "ancient_light_seam2", "ancient_light_seam3",
	"ancient_light_thumb"]

var _t := T.new("warden_mind_asset_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not ResourceLoader.exists(GLB):
		_t.check("warden_mind.glb missing at %s" % GLB, false)
		_finish()
		return
	var packed := load(GLB) as PackedScene
	_t.check("warden_mind.glb imports as a scene", packed != null)
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate() as Node3D
	_clips(scene)
	var m := _measure(scene)
	_budget(m)
	_collider(scene, m)
	_point(scene)
	_held(scene, m)
	_seams(m)
	_t.check("no light node in the GLB", scene.find_children("*", "Light3D", true, false).is_empty())
	scene.free()
	_finish()


func _finish() -> void:
	quit(_t.verdict())


func _clips(scene: Node) -> void:
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	_t.check("one AnimationPlayer (found %d)" % players.size(), players.size() == 1)
	if players.is_empty():
		return
	var player := players[0] as AnimationPlayer
	for clip in CLIPS:
		if not player.has_animation(clip):
			_t.check("clip %s present" % clip, false)
			continue
		var got := player.get_animation(clip).length
		_t.check("clip %s is %.3f s, wants %.2f within 0.05" % [clip, got, CLIPS[clip]], absf(got - float(CLIPS[clip])) <= 0.05)


func _xf_to(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at: Node = node
	while at != root and at is Node3D:
		xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf


func _bone_name(mi: MeshInstance3D, bind: int) -> String:
	var skin := mi.skin
	if skin == null:
		return ""
	var name := String(skin.get_bind_name(bind))
	if name != "":
		return name
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skel != null and skin.get_bind_bone(bind) >= 0:
		return skel.get_bone_name(skin.get_bind_bone(bind))
	return ""


func _measure(scene: Node3D) -> Dictionary:
	var out := {"tris": 0, "verts": 0, "draws": 0, "points": PackedVector3Array(), "finger": [], "slots": [],
		"local": PackedVector3Array(), "bind": PackedInt32Array(), "bone": [], "mesh": []}
	for found in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _xf_to(mi, scene)
		for s in mi.mesh.get_surface_count():
			out.draws += 1
			var mat := mi.mesh.surface_get_material(s)
			out.slots.append(mat.resource_name if mat != null else "")
			var arrays := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ix = arrays[Mesh.ARRAY_INDEX]
			out.verts += vs.size()
			out.tris += (ix.size() if ix != null else vs.size()) / 3
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			var per: int = 0 if bones == null else bones.size() / maxi(vs.size(), 1)
			for i in vs.size():
				out.points.append(xf * vs[i])
				out.local.append(vs[i])
				out.mesh.append(mi)
				var finger := false
				var bone := ""
				var bind := -1
				if per > 0:
					var best := 0
					for k in per:
						if weights[i * per + k] > weights[i * per + best]:
							best = k
					bind = int(bones[i * per + best])
					bone = _bone_name(mi, bind)
					finger = bone.begins_with("Finger") or bone.begins_with("Thumb")
				out.finger.append(finger)
				out.bind.append(bind)
				out.bone.append(bone)
	return out


func _budget(m: Dictionary) -> void:
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY))
	var row := {}
	for r in registry.get("assets", []):
		if r.get("id", r.get("path", "")) == ID:
			row = r
	_t.check("registry row %s folded" % ID, not row.is_empty())
	if row.is_empty():
		return
	_t.check("registry row: path %s, class warden_base (%s)" % [GLB, row.get("class", "")], row.get("path", "") == GLB and row.get("class", "") == "warden_base")
	_t.check("no budget exception on %s" % ID, not row.has("exception"))
	var budgets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BUDGETS)).classes
	var cap: Dictionary = budgets.get(row.get("class", ""), {})
	_t.check("budget class %s exists" % row.get("class", ""), not cap.is_empty())
	for key in ["tris", "verts", "draws"]:
		_t.check("%s %d within %d" % [key, m[key], cap.get(key, -1)], int(m[key]) <= int(cap.get(key, -1)))


func _rule(points: PackedVector3Array, finger: Array, base_y: float, label: String) -> void:
	var low_r := 0.0
	var fx := 0.0
	var fy0 := INF
	var fy1 := -INF
	var fingers := 0
	for i in points.size():
		var p := points[i]
		if p.y >= base_y and p.y < base_y + LOW_BAND:
			low_r = maxf(low_r, Vector2(p.x, p.z).length())
		if finger[i]:
			fingers += 1
			fx = maxf(fx, absf(p.x))
			fy0 = minf(fy0, p.y)
			fy1 = maxf(fy1, p.y)
	_t.check("%s: finger and thumb vertices found by bone (%d)" % [label, fingers], fingers > 0)
	_t.check("%s: below 2 m above the stalk root, radius %.3f within %.1f" % [label, low_r, RADIUS], low_r <= RADIUS + 0.001)
	_t.check("%s: fingers reach |x| %.3f within %.1f" % [label, fx, RADIUS + REACH], fx <= RADIUS + REACH + 0.001)
	_t.check("%s: fingers' lowest y %.3f at or above %.1f" % [label, fy0, -REACH], fy0 >= -REACH - 0.001)
	_t.check("%s: fingers' highest y %.3f at or below %.1f" % [label, fy1, 2.0 * HALF_HEIGHT + REACH], fy1 <= 2.0 * HALF_HEIGHT + REACH + 0.001)


func _collider(scene: Node3D, m: Dictionary) -> void:
	_rule(m.points, m.finger, 0.0, "hang")
	var perch := scene.find_child("PosePerch", true, false) as Node3D
	var pose := scene.find_child("Pose", true, false) as Node3D
	_t.check("Pose and PosePerch nodes present, siblings", perch != null and pose != null and perch.get_parent() == pose.get_parent())
	if perch == null or pose == null:
		return
	_t.check("the GLB root sits at the scene origin", _xf_to(pose.get_parent() as Node3D, scene).is_equal_approx(Transform3D.IDENTITY))
	_t.check("the rest pose is the hang (Pose at identity)", pose.transform.is_equal_approx(Transform3D.IDENTITY))
	var xf := perch.transform
	var moved := PackedVector3Array()
	for p in m.points:
		moved.append(xf * p)
	_t.check("the perch is a half turn about the Palm bone (y %.1f): palm down, the palm in the collider" % PERCH_PIVOT_Y,
		(xf * Vector3(0, PERCH_PIVOT_Y, 0)).is_equal_approx(Vector3(0, PERCH_PIVOT_Y, 0))
		and (xf * Vector3(0, PERCH_PIVOT_Y + 1.0, 0)).is_equal_approx(Vector3(0, PERCH_PIVOT_Y - 1.0, 0)))
	_rule(moved, m.finger, (xf * Vector3.ZERO).y, "perch")


func _point(scene: Node3D) -> void:
	var skels := scene.find_children("*", "Skeleton3D", true, false)
	_t.check("one Skeleton3D", skels.size() == 1)
	if skels.is_empty():
		return
	var skel := skels[0] as Skeleton3D
	var lens := skel.find_bone("Lens")
	_t.check("Lens bone present", lens >= 0)
	if lens >= 0:
		var at := _xf_to(skel, scene) * skel.get_bone_global_rest(lens).origin
		var offset := at - Vector3(0, HALF_HEIGHT, 0)
		_t.check("the lens sits %s from the Warden's centre (wants 0, %.1f, 0)" % [offset, LENS_OFFSET_Y],
			absf(offset.y - LENS_OFFSET_Y) <= 0.1 and Vector2(offset.x, offset.z).length() <= 0.01)
	for i in 4:
		for s in 3:
			_t.check("bone Finger%d_%d" % [i, s], skel.find_bone("Finger%d_%d" % [i, s]) >= 0)
	for name in ["WeakPoint", "Hardpoint0", "Hardpoint1", "Hardpoint2"]:
		_t.check("socket %s present" % name, not scene.find_children(name, "Node3D", true, false).is_empty())


func _skinned(scene: Node3D, skel: Skeleton3D, m: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var to_scene := _xf_to(skel, scene)
	for i in m.local.size():
		var mi := m.mesh[i] as MeshInstance3D
		var bind: int = m.bind[i]
		if mi.skin == null or bind < 0:
			out.append(m.points[i])
			continue
		var bone := skel.find_bone(String(m.bone[i]))
		out.append(to_scene * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind) * m.local[i])
	return out


func _pose_at_end(player: AnimationPlayer, clip: String) -> void:
	player.play(clip)
	player.seek(player.get_animation(clip).length, true)
	player.advance(0)


func _band(points: PackedVector3Array, finger: Array, label: String) -> void:
	var fx := 0.0
	var fy0 := INF
	var fy1 := -INF
	for i in points.size():
		if finger[i]:
			fx = maxf(fx, absf(points[i].x))
			fy0 = minf(fy0, points[i].y)
			fy1 = maxf(fy1, points[i].y)
	var ok := fx <= RADIUS + REACH + 0.001 and fy0 >= -REACH - 0.001 and fy1 <= 2.0 * HALF_HEIGHT + REACH + 0.001
	_t.check("%s: fingers |x| %.3f, y %.3f..%.3f inside |x| <= %.1f, %.1f..%.1f" % [label, fx, fy0, fy1,
		RADIUS + REACH, -REACH, 2.0 * HALF_HEIGHT + REACH], ok)


func _tip(points: PackedVector3Array, m: Dictionary, bone: String) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for i in points.size():
		if m.bone[i] == bone:
			sum += points[i]
			n += 1
	return sum / maxf(n, 1)


func _held(scene: Node3D, m: Dictionary) -> void:
	var skels := scene.find_children("*", "Skeleton3D", true, false)
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	var perch := scene.find_child("PosePerch", true, false) as Node3D
	if skels.size() != 1 or players.size() != 1 or perch == null:
		_t.check("held poses: one skeleton, one player and PosePerch", false)
		return
	var skel := skels[0] as Skeleton3D
	var player := players[0] as AnimationPlayer
	root.add_child(scene)
	var rest := _skinned(scene, skel, m)
	var drift := 0.0
	for i in rest.size():
		drift = maxf(drift, rest[i].distance_to(m.points[i]))
	_t.check("skinning the rest pose reproduces the mesh (worst %.4f m)" % drift, drift <= 0.01)
	for clip in LOST:
		if not player.has_animation(clip):
			_t.check("held %s: clip present" % clip, false)
			continue
		_pose_at_end(player, clip)
		var pts := _skinned(scene, skel, m)
		var bone := "Finger%d_2" % LOST[clip]
		var moved := _tip(pts, m, bone).distance_to(_tip(rest, m, bone))
		_t.check("held %s: positive control, the lost finger's last segment moved %.2f m" % [clip, moved], moved >= 1.0)
		_band(pts, m.finger, "held %s end, hang" % clip)
		var turned := PackedVector3Array()
		for p in pts:
			turned.append(perch.transform * p)
		_band(turned, m.finger, "held %s end, perch" % clip)
	if not player.has_animation("perch"):
		_t.check("held perch: clip present", false)
		return
	_pose_at_end(player, "perch")
	var pts := _skinned(scene, skel, m)
	var turned := PackedVector3Array()
	for p in pts:
		turned.append(perch.transform * p)
	_band(turned, m.finger, "held perch, perch")
	var grip := INF
	for i in turned.size():
		var b := String(m.bone[i])
		if b.begins_with("Finger") and b.ends_with("_0"):
			grip = minf(grip, turned[i].y)
	var lens := perch.transform * (_xf_to(skel, scene) * skel.get_bone_global_pose(skel.find_bone("Lens")).origin)
	var offset := lens - Vector3(0, HALF_HEIGHT, 0)
	_t.check("held perch: the lens %.3f m above the grip (wants %.1f)" % [lens.y - grip, GRIP_TO_LENS], absf(lens.y - grip - GRIP_TO_LENS) <= 0.1)
	_t.check("held perch: the lens sits %s from the Warden's centre (wants 0, %.3f, 0)" % [offset, PERCH_LENS_OFFSET_Y],
		absf(offset.y - PERCH_LENS_OFFSET_Y) <= 0.1 and Vector2(offset.x, offset.z).length() <= 0.01)
	player.stop()
	root.remove_child(scene)


func _seams(m: Dictionary) -> void:
	for slot in SEAMS:
		_t.check("seam material %s is its own surface" % slot, m.slots.count(slot) == 1)
