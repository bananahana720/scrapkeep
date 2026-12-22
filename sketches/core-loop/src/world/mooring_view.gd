extends Node3D

# What a mooring_yard looks like: the barges, the pale ropes and their bollards, and the planked bank. Everything is
# built once; a frame only moves what is swinging.

const Swing := preload("res://src/world/mooring_swing.gd")
const DominoView := preload("res://src/world/domino_view.gd")

const MODELS := "res://assets/models/world_one/"
const BARGE := "res://assets/models/barge.glb"
const FENDERS := "res://assets/models/barge_fenders.glb"
const ROPE_PIECE_M := 4.0
const VIEW_END_M := 900.0
const BANK_PLANK_DEG := 10.0
const RIB_EVERY_M := 5.0
const DECK_TOP_M := 2.0
const DECK_THICK_M := 0.15
const PUFFS := 4
const PUFF_PARTS := 40
const RADIO_HEAR_M := 40.0
# The painted band that says a rope can be hooked: worn cream, on the rope's middle.
const RING_CREAM := Color(0.82, 0.76, 0.6)
const RING_IN_M := 0.3
const RING_OUT_M := 0.55

# Hands out the world's material for a model's surface by its name, or null to keep the model's own.
var dress := Callable()
# Makes a looping sound to stand in the world, for the radio; unset in a headless run.
var loop_sound := Callable()

var _swing: Swing
var _looks: Array[Node3D] = []
var _split: Array[Node3D] = []
var _ropes: MultiMeshInstance3D
# Per barge: the first rope instance and the count, for the holding rope and for the one that lets go.
var _stays := PackedInt32Array()
var _goes := PackedInt32Array()
var _stays_count := PackedInt32Array()
var _goes_count := PackedInt32Array()
var _eyes: Array[Node3D] = []
var _snapped: Array[Node3D] = []
var _turns: Array[Node3D] = []
var _radios: Array[Node3D] = []
var _puffs: Array[CPUParticles3D] = []
var _next_puff := 0
var _rings: Array[MeshInstance3D] = []
var _leaning := PackedByteArray()


func build(swing: Swing, ground: Callable) -> void:
	name = "MooringView"
	_swing = swing
	var total := 0
	for i in swing.barges.size():
		var stays := swing.rope(i, 0.0, true)
		var goes := swing.rope(i, 0.0, false)
		_stays.append(total)
		_stays_count.append(ceili(stays[0].distance_to(stays[1]) / ROPE_PIECE_M))
		total += _stays_count[i]
		_goes.append(total)
		_goes_count.append(ceili(goes[0].distance_to(goes[1]) / ROPE_PIECE_M))
		total += _goes_count[i]
	_build_ropes(total)
	_leaning.resize(swing.barges.size())
	var ring := _ring_mesh()
	for i in swing.barges.size():
		var barge := swing.barges[i]
		var row := barge.row
		var look := Node3D.new()
		look.name = "Look_" + barge.id
		if String(row.get("look", "")) == "lit":
			look.add_child(_model(MODELS + "yard_barge_lit.glb"))
		else:
			look.add_child(_model(BARGE))
			look.add_child(_model(FENDERS))
		# Planks laid over the hull say which barge can be rolled onto.
		if row.has("gangway"):
			look.add_child(_planks(Vector3(Swing.HULL.x, DECK_THICK_M, Swing.HULL.z), Vector3(0.0, DECK_TOP_M - DECK_THICK_M * 0.5, 0.0)))
		add_child(look)
		look.transform = swing.pose(i, 0.0)
		_looks.append(look)
		var split: Node3D = null
		if bool(row.get("opens", false)):
			split = _model(MODELS + "yard_barge_split.glb")
			split.visible = false
			add_child(split)
		_split.append(split)
		# The lit barge has a wireless playing inside.
		var radio: Node3D = null
		if String(row.get("look", "")) == "lit" and loop_sound.is_valid():
			radio = loop_sound.call("find_radio", RADIO_HEAR_M)
			look.add_child(radio)
		_radios.append(radio)
		_string_rope(_stays[i], _stays_count[i], swing.rope(i, 0.0, true))
		_string_rope(_goes[i], _goes_count[i], swing.rope(i, 0.0, false))
		_bollard(barge.pivot, barge.home.origin)
		_turns.append(_bollard(barge.goes, barge.home.origin))
		var eyes := Node3D.new()
		add_child(eyes)
		for local: Vector3 in [barge.eye_stays, barge.eye_goes]:
			var eye := _model(MODELS + "yard_mooring_eye.glb")
			var out := Vector3(local.x, 0.0, local.z)
			out = Vector3(signf(out.x), 0.0, 0.0) if absf(out.x) >= absf(out.z) else Vector3(0.0, 0.0, signf(out.z))
			eye.transform = Transform3D(Basis.looking_at(out), local)
			eyes.add_child(eye)
		eyes.transform = swing.pose(i, 0.0)
		_eyes.append(eyes)
		var end := _model(MODELS + "yard_rope_end.glb")
		end.visible = false
		add_child(end)
		_snapped.append(end)
		var band := MeshInstance3D.new()
		band.name = "HookRing_" + barge.id
		band.mesh = ring
		band.visibility_range_end = VIEW_END_M
		add_child(band)
		_rings.append(band)
		_band(i, swing.rope(i, 0.0, false))
	if swing.barges.size() > 0:
		_build_bank(ground)
	for i in PUFFS:
		var cloud := DominoView.dust(PUFF_PARTS, 2.2, true, 4.0)
		cloud.emission_box_extents = Vector3(6.0, 0.6, 6.0)
		cloud.direction = Vector3.UP
		cloud.spread = 80.0
		cloud.initial_velocity_min = 3.0
		cloud.initial_velocity_max = 9.0
		cloud.gravity = Vector3(0.0, -1.5, 0.0)
		cloud.damping_min = 3.0
		cloud.damping_max = 6.0
		add_child(cloud)
		_puffs.append(cloud)


# Dust off the river bed, under a barge that stirs.
func puff(at: Vector3, amount: float) -> void:
	var out := _puffs[_next_puff]
	_next_puff = (_next_puff + 1) % _puffs.size()
	out.position = at
	out.scale = Vector3.ONE * amount
	out.restart()
	out.emitting = true


func show_yard(yard: Node, _delta: float) -> void:
	for i in _looks.size():
		if not yard.loose(i):
			_show_lean(i, yard)
			continue
		if yard.done(i):
			continue
		var pose: Transform3D = yard.transform_of(i)
		_looks[i].transform = pose
		_eyes[i].transform = pose
		_string_rope(_stays[i], _stays_count[i], _swing.rope(i, yard.turn_of(i), true))
		_hang_end(i, pose)


# A hung barge with a rope dragging on it tips that way, its own ropes going with it.
func _show_lean(i: int, yard: Node) -> void:
	var pulled: bool = yard.pull_of(i) != Vector3.ZERO
	if not pulled and _leaning[i] == 0:
		return
	_leaning[i] = 1 if pulled else 0
	var pose: Transform3D = yard.shown_pose(i)
	_looks[i].transform = pose
	_eyes[i].transform = pose
	var barge := _swing.barges[i]
	var lift := Vector3.UP * Swing.ROPE_UP_M
	_string_rope(_stays[i], _stays_count[i], PackedVector3Array([barge.pivot + lift, pose * barge.eye_stays]))
	var goes := PackedVector3Array([barge.goes + lift, pose * barge.eye_goes])
	_string_rope(_goes[i], _goes_count[i], goes)
	_band(i, goes)


# The pin has given: the taut rope is gone, a frayed end hangs from the hull.
func snap(i: int) -> void:
	for k in _goes_count[i]:
		_ropes.multimesh.set_instance_transform(_goes[i] + k, Transform3D(Basis.from_scale(Vector3.ZERO), _swing.barges[i].goes))
	var turns := _turns[i].find_child("RopeTurns", true, false) as Node3D
	if turns != null:
		turns.visible = false
	_snapped[i].visible = true
	_rings[i].visible = false
	_looks[i].transform = _swing.pose(i, 0.0)
	_eyes[i].transform = _looks[i].transform
	_hang_end(i, _looks[i].transform)


func rest(i: int, pose: Transform3D) -> void:
	_looks[i].transform = pose
	_eyes[i].transform = pose
	if _split[i] == null:
		return
	_looks[i].visible = false
	_eyes[i].visible = false
	if _radios[i] != null and _radios[i].get_parent() != _split[i]:
		_radios[i].reparent(_split[i], false)
		_radios[i].position = Vector3(0.0, Swing.KEEL_M, 0.0)
	_split[i].visible = true
	_split[i].transform = Transform3D(pose.basis, pose.origin + Vector3.DOWN * Swing.KEEL_M)


# The gangway comes down: the yard says where its planks are.
func lay(body: Node3D, holder: CollisionShape3D) -> void:
	var planks := _planks((holder.shape as BoxShape3D).size, Vector3.ZERO)
	add_child(planks)
	planks.global_transform = body.global_transform * holder.transform


func _planks(size: Vector3, at: Vector3) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var out := MeshInstance3D.new()
	out.name = "Planks"
	out.mesh = box
	out.position = at
	out.material_override = dress.call("timber") if dress.is_valid() else null
	out.visibility_range_end = VIEW_END_M
	return out


func _hang_end(i: int, pose: Transform3D) -> void:
	var eye := pose * _swing.barges[i].eye_goes
	_snapped[i].transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), eye)


func _ring_mesh() -> TorusMesh:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = RING_CREAM
	paint.roughness = 0.9
	var ring := TorusMesh.new()
	ring.inner_radius = RING_IN_M
	ring.outer_radius = RING_OUT_M
	ring.material = paint
	return ring


# Round the middle of the taut rope.
func _band(i: int, ends: PackedVector3Array) -> void:
	var along := (ends[1] - ends[0]).normalized()
	_rings[i].transform = Transform3D(Basis(Quaternion(Vector3.UP, along)), ends[0].lerp(ends[1], 0.5))


func _bollard(at: Vector3, toward: Vector3) -> Node3D:
	var bollard := _model(MODELS + "yard_bollard.glb")
	var way := Vector3(toward.x - at.x, 0.0, toward.z - at.z).normalized()
	bollard.transform = Transform3D(Basis.looking_at(way), at)
	add_child(bollard)
	return bollard


func _build_ropes(total: int) -> void:
	var source := _model(MODELS + "yard_rope.glb")
	var view := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = view.mesh
	many.instance_count = total
	_ropes = MultiMeshInstance3D.new()
	_ropes.name = "Ropes"
	_ropes.multimesh = many
	_ropes.material_override = view.get_surface_override_material(0)
	_ropes.visibility_range_end = VIEW_END_M
	source.free()
	add_child(_ropes)


# The rope model runs down its -Z from one end; a few of them laid end to end, stretched to fit.
func _string_rope(first: int, count: int, ends: PackedVector3Array) -> void:
	var way := ends[1] - ends[0]
	var length := way.length()
	var basis := Basis.looking_at(way / length)
	var each := length / count
	var stretched := basis.scaled_local(Vector3(1.0, 1.0, each / ROPE_PIECE_M))
	for k in count:
		_ropes.multimesh.set_instance_transform(first + k, Transform3D(stretched, ends[0] + way / length * each * k))


func _model(path: String) -> Node3D:
	var root := (load(path) as PackedScene).instantiate() as Node3D
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		view.visibility_range_end = VIEW_END_M
		for k in view.mesh.get_surface_count():
			var own := view.mesh.surface_get_material(k)
			var mat: Material = dress.call(own.resource_name) if own != null and dress.is_valid() else null
			if mat != null:
				view.set_surface_override_material(k, mat)
	return root


# The planks follow the bank's own collision faces, so what is seen is what turns the ball.
func _build_bank(ground: Callable) -> void:
	var yard := get_parent()
	if yard == null or not yard.has_method("bank_faces"):
		return
	var faces: PackedVector3Array = yard.bank_faces()
	if faces.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		# Both faces: the ball sees the inside, the yard behind sees the back.
		for order: Array in [[0, 1, 2, 1.0], [0, 2, 1, -1.0]]:
			for k in 3:
				tool.set_normal(normal * float(order[3]))
				tool.add_vertex(faces[i + int(order[k])])
	var wall := MeshInstance3D.new()
	wall.name = "BankPlanks"
	wall.mesh = tool.commit()
	wall.material_override = dress.call("timber") if dress.is_valid() else null
	wall.visibility_range_end = VIEW_END_M
	add_child(wall)
	var line: PackedVector3Array = yard.bank_foot()
	var inward: PackedVector3Array = yard.bank_inward()
	var walked := RIB_EVERY_M
	for i in line.size():
		if i > 0:
			walked += line[i].distance_to(line[i - 1])
		if walked < RIB_EVERY_M:
			continue
		walked = 0.0
		var rib := _model(MODELS + "yard_bank_rib.glb")
		var x := inward[i]
		rib.transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), line[i])
		add_child(rib)
