extends Node3D

# What a domino_run looks like: the slabs, the cream-painted wedge and the stay it holds, the dust, and the mark on
# the ground where each slab is about to come down. Everything is built once; a frame only moves it.

const DominoFall := preload("res://src/world/domino_fall.gd")
const SetPieceModels := preload("res://src/world/set_piece_models.gd")

# The slabs move while they still wear their standing shape, so both shapes take the slot whose grain travels with the
# block; the standing stone's grain is fixed to the world and would slide across them as they fall.
const ROCK_SLOT := "world_rock_loose"
# A number plate's paint is in its vertex colours, which the model's own material leaves unread.
const PAINT_SLOT := "flat_paint"
# What to ram is painted cream, as everything that may be hit.
const HIT_SLOT := "hit_here"
const VIEW_END_M := 900.0
const STAY_M := 0.7
# How close the ball comes before the first slab starts to shed grit.
const WAKE_M := 110.0
const CREAK_EVERY_S := 4.0
const PUFFS := 8
const PUFF_PARTS := 36
const MARK_LIFT := 0.2
const MARK_STEPS := 12
const MARK_DARK := Color(0.08, 0.06, 0.05, 0.42)
const MARK_EDGE := Color(0.96, 0.62, 0.12, 0.62)
const WEDGE_THROW := Vector3(12.0, 14.0, 0.35)
const WEDGE_GONE_S := 3.0
const HOUSE_M := Vector3(8.0, 4.4, 5.0)
const ROOF_M := 2.4
const WINDOW_M := Vector2(2.6, 2.0)
const LAMP := Color(1.0, 0.74, 0.34)

var _fall: DominoFall
var _standing: Array[MultiMeshInstance3D] = []
var _lying: Array[MultiMeshInstance3D] = []
var _numbers: Array[Node3D] = []
var _marks: Array[MeshInstance3D] = []
var _wedge: Node3D
var _wedge_home := Transform3D.IDENTITY
var _wedge_velocity := Vector3.ZERO
var _stay: MeshInstance3D
var _material := Callable()
var _stay_low := Vector3.ZERO
var _stay_high := 0.0
var _grit: CPUParticles3D
var _puffs: Array[CPUParticles3D] = []
var _next_puff := 0
var _since_knock := -1.0
var _ball := Vector3.ZERO
var _creak := 0.0


# `dress` hands out the world's material for a surface by name.
func build(row: Dictionary, fall: DominoFall, wedge: Vector3, ground: Callable, dress: Callable) -> void:
	_material = dress
	name = "DominoView"
	_fall = fall
	var count := fall.slabs.size()
	for part in _meshes("domino_slab"):
		_standing.append(_batch(part, count))
	for part in _meshes("domino_slab_fallen"):
		var batch := _batch(part, count)
		for i in count:
			batch.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), fall.slabs[i].pivot))
		_lying.append(batch)
	for i in count:
		var standing := fall.pose(i, 0.0)
		for batch in _standing:
			batch.multimesh.set_instance_transform(i, standing)
		var number := Node3D.new()
		number.name = "Number%d" % (i + 1)
		for part in _meshes("domino_num_%d" % (i + 1)):
			number.add_child(_view(part))
		add_child(number)
		number.transform = standing
		_numbers.append(number)
		var mark := _mark(i, ground)
		add_child(mark)
		_marks.append(mark)
	_wedge = Node3D.new()
	_wedge.name = "Wedge"
	for part in _meshes("domino_wedge"):
		_wedge.add_child(_view(part))
	add_child(_wedge)
	_wedge_home = Transform3D(Basis(Vector3.UP, deg_to_rad(float(row.get("wedge_yaw_deg", 0.0)))).scaled(Vector3.ONE * float(row.get("wedge_scale", 1.0))), wedge)
	_wedge.transform = _wedge_home
	_stay = MeshInstance3D.new()
	_stay.name = "Stay"
	var beam := BoxMesh.new()
	beam.size = Vector3.ONE
	_stay.mesh = beam
	_stay.material_override = _material.call(HIT_SLOT)
	add_child(_stay)
	_stay_low = wedge + Vector3.UP * 1.6 * float(row.get("wedge_scale", 1.0))
	_stay_high = float(row["stay_m"])
	_string_stay(_stay_low, _stay_top(0.0))
	if row.has("house"):
		_house(row["house"], ground)
	_grit = _dust(70, 2.6, false, 1.2)
	_grit.position = fall.pose(0, 0.0) * Vector3(0.0, DominoFall.HEIGHT_M, DominoFall.THICK_M * 0.5)
	_grit.emission_box_extents = Vector3(DominoFall.WIDTH_M * 0.4, 0.3, 1.0)
	_grit.direction = Vector3.DOWN
	_grit.initial_velocity_min = 0.5
	_grit.initial_velocity_max = 2.0
	_grit.gravity = Vector3(0.0, -7.0, 0.0)
	add_child(_grit)
	for i in PUFFS:
		var puff := _dust(PUFF_PARTS, 2.4, true, 6.0)
		puff.emission_box_extents = Vector3(7.0, 1.0, 7.0)
		puff.direction = Vector3.UP
		puff.spread = 80.0
		puff.initial_velocity_min = 4.0
		puff.initial_velocity_max = 13.0
		puff.gravity = Vector3(0.0, -1.5, 0.0)
		puff.damping_min = 3.0
		puff.damping_max = 6.0
		add_child(puff)
		_puffs.append(puff)


func knock(speed: float, along: Vector3) -> void:
	_since_knock = 0.0
	var side := Vector3(-along.z, 0.0, along.x).normalized()
	# Over the ball's head and off its far side: it never comes back through the camera.
	var away := -1.0 if side.dot(_ball - _wedge_home.origin) > 0.0 else 1.0
	_wedge_velocity = along * speed * WEDGE_THROW.z + side * away * WEDGE_THROW.x + Vector3.UP * WEDGE_THROW.y
	_grit.emitting = false
	_marks[0].visible = true


func puff(at: Vector3, amount: float) -> void:
	var out := _puffs[_next_puff]
	_next_puff = (_next_puff + 1) % _puffs.size()
	out.position = at
	out.scale = Vector3.ONE * amount
	out.restart()
	out.emitting = true


func show_run(run: Node, delta: float, ball: Vector3) -> void:
	_ball = ball
	for i in _fall.slabs.size():
		if not run.started(i) or run.down(i):
			continue
		var pose: Transform3D = run.transform_of(i)
		for batch in _standing:
			batch.multimesh.set_instance_transform(i, pose)
		_numbers[i].transform = pose
		# The next one along is marked while this one is still going over, well before it can reach anything.
		for k in [i + 1, i + 2]:
			if k < _marks.size() and not run.down(k):
				_marks[k].visible = true
	if _since_knock < 0.0:
		return
	_since_knock += delta
	_fly_wedge()
	_swing_stay(run)


func _process(delta: float) -> void:
	if _since_knock >= 0.0 or _grit == null:
		return
	var camera := get_viewport().get_camera_3d()
	var near := camera != null and camera.global_position.distance_to(_wedge_home.origin) < WAKE_M
	_grit.emitting = near
	_creak = maxf(0.0, _creak - delta)
	if near and _creak <= 0.0:
		_creak = CREAK_EVERY_S
		var run := get_parent()
		if run != null and run.has_method("creak"):
			run.creak()


func land(i: int, run: Node) -> void:
	var pose: Transform3D = run.transform_of(i)
	_marks[i].visible = false
	for at in [12.0, 30.0, 46.0]:
		puff(pose * Vector3(0.0, at, 0.0), 1.0)
	if _fall.slabs[i].ramp:
		return
	for batch in _standing:
		batch.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), pose.origin))
	for batch in _lying:
		batch.multimesh.set_instance_transform(i, pose * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	_numbers[i].transform = pose


func _fly_wedge() -> void:
	if _since_knock > WEDGE_GONE_S:
		_wedge.visible = false
		return
	var t := _since_knock
	var at := _wedge_home.origin + _wedge_velocity * t + Vector3.DOWN * 9.8 * t * t * 0.5
	_wedge.transform = Transform3D(_wedge_home.basis * Basis(Vector3(1.0, 0.3, 0.6).normalized(), t * 7.0), at)


# The stay snaps off the wedge and hangs from the slab it was holding, then drops.
func _swing_stay(run: Node) -> void:
	if _since_knock > WEDGE_GONE_S or run.down(0):
		_stay.visible = false
		return
	var top: Vector3 = _stay_top(run.angle_of(0))
	var free := _stay_low + Vector3.DOWN * 9.8 * _since_knock * _since_knock * 0.5
	_string_stay(free, top)


func _stay_top(angle_from_up: float) -> Vector3:
	return _fall.pose(0, angle_from_up) * Vector3(0.0, _stay_high, DominoFall.THICK_M)


func _string_stay(from: Vector3, to: Vector3) -> void:
	var along := to - from
	if along.length() < 0.1:
		return
	var across := along.cross(Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
	_stay.transform = Transform3D(Basis(across * STAY_M, along, across.cross(along.normalized()) * STAY_M), (from + to) * 0.5)


# The watchman's hut up on the butte: a lit window facing the trough, seen long before anyone can get there.
func _house(row: Dictionary, ground: Callable) -> void:
	var at: Array = row["at"]
	var face := Vector2(float(row["face"][0]), float(row["face"][1])).normalized()
	var house := Node3D.new()
	house.name = "LitHouse"
	add_child(house)
	house.position = Vector3(float(at[0]), float(ground.call(float(at[0]), float(at[1]))) + float(row["lift_m"]), float(at[1]))
	house.rotation.y = atan2(face.x, face.y)
	var timber: Material = _material.call("timber")
	var iron: Material = _material.call("sluice_iron")
	_box(house, HOUSE_M, Vector3(0.0, HOUSE_M.y * 0.5, 0.0), timber)
	var roof := PrismMesh.new()
	roof.size = Vector3(HOUSE_M.x + 1.0, ROOF_M, HOUSE_M.z + 1.2)
	var top := MeshInstance3D.new()
	top.mesh = roof
	top.material_override = iron
	top.position = Vector3(0.0, HOUSE_M.y + ROOF_M * 0.5, 0.0)
	house.add_child(top)
	_box(house, Vector3(0.9, 2.2, 0.9), Vector3(-2.4, HOUSE_M.y + 1.6, -0.6), iron)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = LAMP
	glow.emission_enabled = true
	glow.emission = LAMP
	glow.emission_energy_multiplier = 1.0
	var front := HOUSE_M.z * 0.5
	_box(house, Vector3(WINDOW_M.x, WINDOW_M.y, 0.1), Vector3(1.4, 2.3, front + 0.02), glow)
	# Cross bars, so it reads as a window and not as a lamp.
	_box(house, Vector3(0.14, WINDOW_M.y, 0.1), Vector3(1.4, 2.3, front + 0.1), iron)
	_box(house, Vector3(WINDOW_M.x, 0.14, 0.1), Vector3(1.4, 2.3, front + 0.1), iron)
	for side in [-1.0, 1.0]:
		_box(house, Vector3(0.24, WINDOW_M.y + 0.3, 0.3), Vector3(1.4 + side * (WINDOW_M.x * 0.5 + 0.1), 2.3, front), timber)
	_box(house, Vector3(1.4, 2.8, 0.2), Vector3(-2.2, 1.4, front), iron)


static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var view := MeshInstance3D.new()
	view.mesh = box
	view.material_override = material
	view.position = at
	parent.add_child(view)


# A flat mark over the ground the slab will cover, with barred edges so it reads without its colour.
func _mark(i: int, ground: Callable) -> MeshInstance3D:
	var slab := _fall.slabs[i]
	var basis := Basis(Vector3.UP, slab.yaw)
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	var half := DominoFall.WIDTH_M * 0.5
	for k in MARK_STEPS:
		var near := DominoFall.HEIGHT_M * k / MARK_STEPS
		var far := DominoFall.HEIGHT_M * (k + 1) / MARK_STEPS
		for strip in [[-half, -half + 1.0, true], [-half + 1.0, half - 1.0, false], [half - 1.0, half, true]]:
			var corners := []
			for c in [[strip[0], near], [strip[1], near], [strip[1], far], [strip[0], far]]:
				var p := slab.pivot + basis * Vector3(c[0], 0.0, -c[1])
				p.y = float(ground.call(p.x, p.z)) + MARK_LIFT
				corners.append(p)
			var tone := MARK_EDGE if strip[2] and k % 2 == 0 else MARK_DARK
			for v in [0, 1, 2, 0, 2, 3]:
				points.append(corners[v])
				colors.append(tone)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var view := MeshInstance3D.new()
	view.name = "Mark%d" % (i + 1)
	view.mesh = mesh
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	return view


func _dust(amount: int, life: float, one_shot: bool, size: float) -> CPUParticles3D:
	var out := CPUParticles3D.new()
	out.emitting = false
	out.one_shot = one_shot
	out.explosiveness = 0.95 if one_shot else 0.0
	out.amount = amount
	out.lifetime = life
	out.local_coords = false
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.scale_amount_min = size * 0.5
	out.scale_amount_max = size
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.75))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	soft.gradient = fade
	material.albedo_texture = soft
	quad.material = material
	out.mesh = quad
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.80, 0.70, 0.55, 0.9))
	ramp.set_color(1, Color(0.72, 0.64, 0.52, 0.0))
	out.color_ramp = ramp
	return out


# [mesh, material] for every surface of a world-one model, finished by the material's name in the model.
func _meshes(model: String) -> Array:
	var out := []
	var scene := SetPieceModels.scene(model).instantiate()
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var authored := node.mesh.surface_get_material(0)
		var kind := authored.resource_name if authored != null else "dam_concrete"
		if kind == "concrete" and model.begins_with("domino_slab"):
			out.append(_rock(node.mesh))
		else:
			out.append([node.mesh, _material.call({"warning_paint": PAINT_SLOT, "signal_orange": HIT_SLOT}.get(kind, kind))])
	scene.free()
	return out


# A slab's body as [mesh, material] for the shared rock slot. The rock shader reads vertex colour as a mask (dust red,
# wet green, varnish blue), so the tint baked into the model becomes one that keeps its joints and streaks.
static func _rock(mesh: Mesh) -> Array:
	var arrays := mesh.surface_get_arrays(0)
	var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in paint.size():
		var light := paint[i].get_luminance()
		paint[i] = Color(clampf((light - 0.35) * 2.0, 0.0, 0.5), 0.0, clampf((0.28 - light) * 3.0, 0.0, 0.7))
	arrays[Mesh.ARRAY_COLOR] = paint
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var slot := StandardMaterial3D.new()
	slot.resource_name = ROCK_SLOT
	return [out, slot]


func _batch(part: Array, count: int) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = part[0]
	multi.instance_count = count
	var out := MultiMeshInstance3D.new()
	out.multimesh = multi
	out.material_override = part[1]
	# The instances travel 50 m from where they stand; one fixed box keeps them from being culled.
	out.custom_aabb = AABB(_fall.slabs[0].pivot, Vector3.ZERO).expand(_fall.slabs[-1].pivot).grow(70.0)
	out.visibility_range_end = VIEW_END_M
	add_child(out)
	return out


func _view(part: Array) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = part[0]
	out.material_override = part[1]
	out.visibility_range_end = VIEW_END_M
	return out