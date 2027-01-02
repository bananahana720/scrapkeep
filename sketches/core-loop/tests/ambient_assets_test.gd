extends SceneTree

const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const T := preload("res://tests/support/t.gd")

# Every built ambient GLB against its row in ambient_kinds.gd: triangles inside the row's band and the ambient class
# (800 to 6,000), exactly the three clips idle, move and react on one AnimationPlayer (each 1 to 3 s), no collision object,
# standing height within 15% of height_m, and one surface with one material (one draw). Kinds whose GLB is not built yet
# are skipped; the count line says how many were read.
# The mesh audit (AMBITION-BRIEF, models row) welds positions and asks for no open edge, no edge shared by more than two
# faces and no face whose winding disagrees with its normals. The loop-seam check (rigs and motion row) samples every
# track: idle and move end on their first pose, and react's last pose equals its pose at REACT_HOLD_S (the hold loop).

const HEIGHT_TOL := 0.15
const CLIP_S := Vector2(1.0, 3.0)
const WELD := 1e5
# Seam tolerance in metres or radians: one 30 fps key of sampling drift, far under a visible pop.
const SEAM := 0.002
const HOLD := 0.003
# Joints that have to work in `move`, in radians from the clip's first pose, and the lowest a hoof may reach, in metres.
const FLYERS := ["dam_swift", "tube_bat", "canyon_wren"]
const PEOPLE := ["weir_keeper", "prospector", "net_weaver"]
const HAND_SWING := 0.3
const ELBOW_SWING := 0.5
# Some places put a person down and play no clip (pipe_crew_show.gd): then the arms may be this far from the start of idle.
const STILL := 0.15
const HOOF_LOW := -0.02
# Walkers with a knee: the bones that turn against the upper leg in `move`, by how much at least, and how
# deep a foot may go, in metres.
const WALKERS := {
	"pit_burro": {"bends": ["shin_fl", "shin_fr", "shin_bl", "shin_br"], "swing": 0.4, "low": -0.01},
	"puddle_toad": {"bends": ["hand_l", "hand_r", "shin_l", "shin_r"], "swing": 0.4, "low": -0.01},
	"dusk_quail": {"bends": ["shin_l", "shin_r"], "swing": 0.4, "low": -0.01},
	"horned_lizard": {"bends": ["shin_fl", "shin_fr", "shin_bl", "shin_br"], "swing": 0.3, "low": -0.01},
}
const LEG_PARTS := ["leg", "shin", "hoof", "foot", "toes", "arm", "hand"]
const STEPS := 30
# A hoof counts as landed under this height, in metres; two hooves land at least this many steps apart.
const HOOF_DOWN := 0.01
const BEAT_GAP := 3

var _t := T.new("ambient_assets_test")


func _initialize() -> void:
	_run()
	quit(_t.verdict())


func _run() -> void:
	var built := 0
	for id in AmbientKinds.KINDS:
		var row: Dictionary = AmbientKinds.KINDS[id]
		var path: String = row.model
		if not ResourceLoader.exists(path):
			continue
		built += 1
		var packed := load(path) as PackedScene
		if not _t.check("%s imports as a scene" % id, packed != null, path):
			continue
		var node := packed.instantiate()
		_triangles(id, row, node)
		_clips(id, node)
		_t.eq("%s has no collision object" % id, node.find_children("*", "CollisionObject3D", true, false).size() + (1 if node is CollisionObject3D else 0), 0)
		_height(id, row, node)
		_one_draw(id, node)
		_mesh_audit(id, node)
		_seams(id, node)
		_joints(id, node)
		node.free()
	print("ambient assets read: %d of %d kinds" % [built, AmbientKinds.KINDS.size()])


func _meshes(node: Node) -> Array:
	return node.find_children("*", "MeshInstance3D", true, false).filter(func(m): return (m as MeshInstance3D).mesh != null)


func _triangles(id: String, row: Dictionary, node: Node) -> void:
	var tris := 0
	for mi: MeshInstance3D in _meshes(node):
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	var band: Array = row.tris
	_t.check("%s triangles inside its row band" % id, tris >= band[0] and tris <= band[1], "%d, band %d to %d" % [tris, band[0], band[1]])
	_t.check("%s triangles inside the ambient class" % id, tris >= AmbientKinds.TRIS[0] and tris <= AmbientKinds.TRIS[1],
		"%d, class %d to %d" % [tris, AmbientKinds.TRIS[0], AmbientKinds.TRIS[1]])


func _clips(id: String, node: Node) -> void:
	var players := node.find_children("*", "AnimationPlayer", true, false)
	if not _t.eq("%s has one AnimationPlayer" % id, players.size(), 1):
		return
	var player := players[0] as AnimationPlayer
	var names := Array(player.get_animation_list())
	names.sort()
	var want := AmbientKinds.LOOPS.values()
	want.sort()
	_t.eq("%s has exactly the clips idle, move, react" % id, names, want)
	for clip in names:
		var length := player.get_animation(clip).length
		_t.check("%s %s runs 1 to 3 s" % [id, clip], length >= CLIP_S.x - 0.001 and length <= CLIP_S.y + 0.001, "%.2f s" % length)
		_t.check("%s %s keys at least one track" % [id, clip], player.get_animation(clip).get_track_count() > 0)


# The standing height: the rest pose of every mesh, taken from its bounding box in the scene root's frame.
func _height(id: String, row: Dictionary, node: Node) -> void:
	var low := INF
	var high := -INF
	for mi: MeshInstance3D in _meshes(node):
		var xf := Transform3D.IDENTITY
		var walker: Node = mi
		while walker != null and walker != node:
			if walker is Node3D:
				xf = (walker as Node3D).transform * xf
			walker = walker.get_parent()
		var box := mi.mesh.get_aabb()
		for corner in 8:
			var y := (xf * box.get_endpoint(corner)).y
			low = minf(low, y)
			high = maxf(high, y)
	var height := high - low
	var want: float = row.height_m  # gone-name-ok
	_t.check("%s stands within %d%% of %.2f m" % [id, int(HEIGHT_TOL * 100.0), want], absf(height - want) <= want * HEIGHT_TOL,
		"%.3f m" % height)


func _one_draw(id: String, node: Node) -> void:
	var surfaces := 0
	var materials := {}
	for mi: MeshInstance3D in _meshes(node):
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			materials[mi.mesh.surface_get_material(s)] = true
	_t.eq("%s has one surface" % id, surfaces, 1)
	_t.eq("%s has one material" % id, materials.size(), 1)


func _mesh_audit(id: String, node: Node) -> void:
	var open := 0
	var over := 0
	var flipped := 0
	for mi: MeshInstance3D in _meshes(node):
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var weld := {}
			var key := PackedInt32Array()
			for p in verts:
				var k := Vector3i((p * WELD).round())
				if not weld.has(k):
					weld[k] = weld.size()
				key.append(weld[k])
			var edges := {}
			for f in idx.size() / 3:
				var i := [idx[f * 3], idx[f * 3 + 1], idx[f * 3 + 2]]
				# Godot front faces wind clockwise, so the cross product points against the outward normal.
				var winding := (verts[i[1]] - verts[i[0]]).cross(verts[i[2]] - verts[i[0]])
				if winding.dot(normals[i[0]] + normals[i[1]] + normals[i[2]]) > 0.0:
					flipped += 1
				for e in 3:
					var a := key[i[e]]
					var b := key[i[(e + 1) % 3]]
					var edge := Vector2i(mini(a, b), maxi(a, b))
					edges[edge] = edges.get(edge, 0) + 1
			for edge in edges:
				open += 1 if edges[edge] == 1 else 0
				over += 1 if edges[edge] > 2 else 0
	_t.eq("%s has no open edge" % id, open, 0)
	_t.eq("%s has no edge on more than two faces" % id, over, 0)
	_t.eq("%s has no face wound against its normals" % id, flipped, 0)


func _seams(id: String, node: Node) -> void:
	var players := node.find_children("*", "AnimationPlayer", true, false)
	if players.size() != 1:
		return
	var player := players[0] as AnimationPlayer
	for clip in [AmbientKinds.LOOPS["idle"], AmbientKinds.LOOPS["move"]]:
		if player.has_animation(clip):
			var anim := player.get_animation(clip)
			var gap := _gap(anim, 0.0, anim.length)
			_t.check("%s %s loops without a seam" % [id, clip], gap <= SEAM, "%.5f" % gap)
	if player.has_animation(AmbientKinds.LOOPS["react"]):
		var react := player.get_animation(AmbientKinds.LOOPS["react"])
		var gap := _gap(react, AmbientKinds.REACT_HOLD_S, react.length)
		_t.check("%s react holds from %.1f s without a seam" % [id, AmbientKinds.REACT_HOLD_S], gap <= HOLD, "%.5f" % gap)


# The largest difference between two times over every transform track (metres for position and scale, radians for rotation).
func _gap(anim: Animation, a: float, b: float) -> float:
	var worst := 0.0
	for t in anim.get_track_count():
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				worst = maxf(worst, anim.position_track_interpolate(t, a).distance_to(anim.position_track_interpolate(t, b)))
			Animation.TYPE_ROTATION_3D:
				worst = maxf(worst, anim.rotation_track_interpolate(t, a).angle_to(anim.rotation_track_interpolate(t, b)))
			Animation.TYPE_SCALE_3D:
				worst = maxf(worst, anim.scale_track_interpolate(t, a).distance_to(anim.scale_track_interpolate(t, b)))
	return worst


func _joints(id: String, node: Node) -> void:
	var players := node.find_children("*", "AnimationPlayer", true, false)
	if players.size() != 1 or not (players[0] as AnimationPlayer).has_animation(AmbientKinds.LOOPS["move"]):
		return
	var anim := (players[0] as AnimationPlayer).get_animation(AmbientKinds.LOOPS["move"])
	if id in FLYERS:
		for side: String in ["l", "r"]:
			var hand := _swing(anim, "hand_" + side)
			var _said_1 := _t.check("%s hand_%s folds against its arm in move" % [id, side], hand >= HAND_SWING, "%.2f rad" % hand)
	if id in PEOPLE:
		var elbow := maxf(_swing(anim, "fore_l"), _swing(anim, "fore_r"))
		var _said_2 := _t.check("%s bends an elbow in move" % id, elbow >= ELBOW_SWING, "%.2f rad" % elbow)
		var off := _off_idle(node, (players[0] as AnimationPlayer).get_animation(AmbientKinds.LOOPS["idle"]))
		var _said_8 := _t.check("%s holds its arms as in idle when no clip plays" % id, off <= STILL, "%.2f rad" % off)
	if id == "bighorn_lamb":
		_hooves(id, node, anim)
	if id in WALKERS:
		_walker(id, node, anim)


func _off_idle(node: Node, idle: Animation) -> float:
	var skeleton := node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var worst := 0.0
	for t in idle.get_track_count():
		var bone := skeleton.find_bone(idle.track_get_path(t).get_concatenated_subnames())
		if idle.track_get_type(t) == Animation.TYPE_ROTATION_3D and bone >= 0:
			worst = maxf(worst, skeleton.get_bone_pose_rotation(bone).angle_to(idle.rotation_track_interpolate(t, 0.0)))
	return worst


# How far a bone turns against its parent over the clip; 0 when the bone is missing or not keyed.
func _swing(anim: Animation, bone: String) -> float:
	var worst := 0.0
	for t in anim.get_track_count():
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and anim.track_get_path(t).get_concatenated_subnames() == bone:
			var first := anim.rotation_track_interpolate(t, 0.0)
			for k in 61:
				worst = maxf(worst, first.angle_to(anim.rotation_track_interpolate(t, anim.length * k / 60.0)))
	return worst


# Poses the skeleton through the clip and takes the lowest vertex carried by a leg or shin bone.
func _hooves(id: String, node: Node, anim: Animation) -> void:
	var skeleton := node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for leg: String in ["fl", "fr", "bl", "br"]:
		var _said_3 := _t.check("%s leg_%s has a shin bone" % [id, leg], skeleton.find_bone("shin_" + leg) >= 0)
	var low := _lowest(_feet(node, anim))
	var _said_4 := _t.check("%s hooves stay on the ground in move" % id, low >= HOOF_LOW, "lowest %.3f m" % low)


# Knees that bend, feet that reach the ground and stay out of it, and for the burro four separate beats.
func _walker(id: String, node: Node, anim: Animation) -> void:
	var row: Dictionary = WALKERS[id]
	var swing: float = row.swing
	for bone: String in row.bends:
		var bend := _swing(anim, bone)
		var _said_5 := _t.check("%s %s bends in move" % [id, bone], bend >= swing, "%.2f rad" % bend)
	var feet := _feet(node, anim)
	var low := _lowest(feet)
	var deepest: float = row.low
	var _said_6 := _t.check("%s feet reach the ground in move and stay out of it" % id, low >= deepest and low <= -deepest, "lowest %.4f m" % low)
	if id == "pit_burro":
		var beats: Array = feet.values().map(_landing)
		beats.sort()
		var gap := STEPS
		for i in beats.size():
			gap = mini(gap, posmod(beats[i] - beats[i - 1], STEPS))
		var _said_7 := _t.check("%s hooves land on four beats" % id, beats.size() == 4 and beats[0] >= 0 and gap >= BEAT_GAP, "at steps %s of %d" % [beats, STEPS])


# The step at which a foot comes down; -1 when it never leaves the ground or never reaches it.
func _landing(heights: PackedFloat32Array) -> int:
	for k in range(1, heights.size()):
		if heights[k - 1] > HOOF_DOWN and heights[k] <= HOOF_DOWN:
			return k
	return -1


func _lowest(feet: Dictionary) -> float:
	var low := INF
	for heights: PackedFloat32Array in feet.values():
		for y in heights:
			low = minf(low, y)
	return low


# Poses the skeleton through the clip: for each leg (fl, br, or arm_l), its lowest vertex at every step.
func _feet(node: Node, anim: Animation) -> Dictionary:
	var skeleton := node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var feet := {}
	for k in STEPS + 1:
		for t in anim.get_track_count():
			var bone := skeleton.find_bone(anim.track_get_path(t).get_concatenated_subnames())
			var at := anim.length * k / STEPS
			if bone < 0:
				continue
			match anim.track_get_type(t):
				Animation.TYPE_POSITION_3D:
					skeleton.set_bone_pose_position(bone, anim.position_track_interpolate(t, at))
				Animation.TYPE_ROTATION_3D:
					skeleton.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(t, at))
		for mi: MeshInstance3D in _meshes(node):
			var arrays := mi.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := floori(float(bones.size()) / verts.size())
			for v in verts.size():
				for w in per:
					if weights[v * per + w] < 0.5:
						continue
					var bind := bones[v * per + w]
					var named := mi.skin.get_bind_name(bind)
					var bone := mi.skin.get_bind_bone(bind) if named.is_empty() else skeleton.find_bone(named)
					var parts := skeleton.get_bone_name(bone).split("_")
					if parts[0] not in LEG_PARTS:
						continue
					var leg := ("arm_" if parts[0] in ["arm", "hand"] else "leg_") + parts[-1]
					if not feet.has(leg):
						var heights := PackedFloat32Array()
						var _size := heights.resize(STEPS + 1)
						heights.fill(INF)
						feet[leg] = heights
					feet[leg][k] = minf(feet[leg][k], (_posed(skeleton, bone) * mi.skin.get_bind_pose(bind) * verts[v]).y)
	return feet


# get_bone_global_pose() stays at its first answer off the tree, so the chain is composed here.
func _posed(skeleton: Skeleton3D, bone: int) -> Transform3D:
	var pose := skeleton.get_bone_pose(bone)
	var up := skeleton.get_bone_parent(bone)
	while up >= 0:
		pose = skeleton.get_bone_pose(up) * pose
		up = skeleton.get_bone_parent(up)
	return pose
