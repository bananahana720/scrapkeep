extends Node3D

# The plants of a park: one batch per cell, species and step of detail, plus the
# litter and contact shade draped over the ground under them.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const Rows := preload("res://src/world/flora_rows.gd")
const LEAF := preload("res://assets/shaders/flora_leaf.gdshader")
const BARK := preload("res://assets/shaders/flora_bark.gdshader")
const LITTER := preload("res://assets/shaders/flora_litter.gdshader")
const DRIFT := preload("res://assets/shaders/flora_drift.gdshader")
const LEAF_M := 0.065		# a real leaf
const LEAF_SEEN_M := 45.0
# The wind of flora.gdshaderinc and flora_drift.gdshader.
const WIND := Vector2(0.82, 0.57)
const DIR := "res://assets/plants/"
const FADE_M := 4.0
const PATCH_CELLS := 14		# the finest a litter patch is cut
const LITTER_SEEN_M := 140.0
const CELL_M := 128.0		# plants this near share their draws, so far ledges cull
const NEAR_CELL_M := 32.0	# and a step that reaches less far is cut finer: all of a
# drawn cell's vertices are worked, also of the plants its shader then drops
const CELL_PAD_M := 8.0		# how far a plant stands out from its foot
const SHRUB_REACH_M := 300.0	# what is drawn no further is low: far off, its shade is lost
const LITTER_TILE := Rect2(0.5, 0.5, 0.25, 0.25)
const SHRUB_CELL_M := 4.0
const SNAP_SPEED := 4.0		# m/s: slower than this the ball only leans on a shrub
const KNOCK_SPEED := 8.0		# and slower than this it does nothing to a cactus
const GROUP := "flora"		# every holder, so a ball reaches the perched ones too
const CRUSHED := Vector3(1.15, 0.2, 1.15)
# Planting over frames: this much of a frame's shared build time, and the piece begun last on top.
const SLICE_USEC := 2000
const NO_END := 1 << 62
# What flies when one breaks, cut from w1_leaf: [its square, how many, metres across].
const SCRAPS := [[Rect2(0.5, 0.75, 0.25, 0.25), 48, LEAF_M], [Rect2(0.0, 0.5, 0.25, 0.25), 12, 0.3]]

var _materials: Array[ShaderMaterial] = []
var _shrubs := {}		# Vector2i -> the shrubs and cacti still standing there
var _tips := {}		# species -> the highest point of its mesh, from its foot
var _feet := {}		# species -> where each of its plants stands
var _jobs: Array = []	# the planting still to do, in order: [what to go through, what to do with each]
var _done := 0			# how many of the first job's are through
var _pieces := 0		# how many pieces of work have been done in all
var _hurried := false	# nothing may be left for a later frame
var _reading := -1		# the worker task reading the stands
var _asked := {}		# claims on background loads not yet taken
var _held: Array[Resource] = []		# and those taken, kept until all is planted


static func stands_for(map) -> Array:
	var path := Rows.STANDS_FILE % map.get("title")
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else []


static func _holder(parent: Node3D) -> Node3D:
	var holder := new()
	holder.name = "Flora"
	parent.add_child(holder)
	return holder


func _init() -> void:
	add_to_group(GROUP)


# Those of `stands` that stand on something: in a park with a net, ground lower than the net is under the cloud.
static func above(stands: Array, ground: Callable, sky: float) -> Array:
	if sky == -INF:
		return stands
	return stands.filter(func(stand: Array) -> bool: return (ground.call(float(stand[1]), float(stand[2]), 0.0) as Vector3).y >= sky)


# `stands` are the rows of a flora.json (see flora_rows.gd);
# `ground` is (x, z, lift) -> Vector3. Ground lower than `sky` is under the park's net: nothing grows or lies there.
static func build(parent: Node3D, stands: Array, ground: Callable, sky := -INF) -> Node3D:
	stands = above(stands, ground, sky)
	if stands.is_empty():
		return null
	var holder := _holder(parent)
	holder._plant(stands, ground, sky)
	holder.finish()
	return holder


# The same plants as build(stands_for(map)), for a park nobody is in yet: they are
# placed over the coming frames. Whoever needs them all calls finish().
static func build_over_frames(parent: Node3D, map, ground: Callable, sky := -INF) -> Node3D:
	var path := Rows.STANDS_FILE % map.get("title")
	if not FileAccess.file_exists(path):
		return null
	var holder := _holder(parent)
	holder._read(path, ground, sky)
	return holder


# For whoever has its own spots: { species: [Transform3D] }, each the foot of one
# plant. No ground is asked, so no litter is draped and no leaves fall.
static func perch(parent: Node3D, placed: Dictionary) -> Node3D:
	var holder := _holder(parent)
	holder._feet = placed
	for species: String in placed:
		holder._batch(species, placed[species])
	holder.finish()
	return holder


# { species: [Transform3D] }, the foot of every plant placed so far.
func feet() -> Dictionary:
	return _feet


func planted() -> bool:
	return _jobs.is_empty()


func pieces_done() -> int:
	return _pieces


# Does the next piece of the planting and names it, or "" when nothing is left. A
# piece that waits for a file is named and not done: see pieces_done().
func step() -> String:
	_drop_finished()
	if _jobs.is_empty():
		return ""
	var each: Callable = _jobs[0][1]
	var said: Variant = each.call(_jobs[0][0][_done])
	if not (said is bool and not said):
		_done += 1
		_pieces += 1
		_drop_finished()
	return each.get_method()


# Does all that is left, here and now.
func finish() -> void:
	_hurried = true
	_work(NO_END)
	_hurried = false


func _process(_delta: float) -> void:
	if _jobs.is_empty():
		set_process(false)
	elif not BuildBudget.priority_active() and BuildBudget.has_room():
		var from := Time.get_ticks_usec()
		_work(from + BuildBudget.remaining_usec(SLICE_USEC))
		BuildBudget.record(Time.get_ticks_usec() - from)


# A park left, or the game closing: what was asked for is collected and the rest dropped.
func _exit_tree() -> void:
	_jobs.clear()
	_end_reading()
	BackgroundLoads.drop_claims(_asked)
	_held.clear()


# `each` is called once for every one of `items`, after all that was asked for
# before. A false from it means: not ready, ask again in a later frame.
func _later(items: Array, each: Callable) -> void:
	_jobs.append([items, each])


func _drop_finished() -> void:
	while not _jobs.is_empty() and _done >= (_jobs[0][0] as Array).size():
		_jobs.pop_front()
		_done = 0
	if _jobs.is_empty():
		_held.clear()


func _work(until: int) -> void:
	while Time.get_ticks_usec() < until:
		var before := _pieces
		if step() == "" or _pieces == before:
			return


func _read(path: String, ground: Callable, sky: float) -> void:
	var read: Array = []
	# High priority: finish() waits for this one, which must not stand behind loads.
	_reading = WorkerThreadPool.add_task(_parse.bind(path, read), true, "plant stands")
	_later([read], _take_stands.bind(ground, sky))


func _take_stands(read: Array, ground: Callable, sky: float) -> bool:
	if not _hurried and not WorkerThreadPool.is_task_completed(_reading):
		return false
	_end_reading()
	var kept: Array = []
	_later(read[0], _keep.bind(ground, sky, kept))
	_later([kept], _ask_for)
	_later([kept], _plant.bind(ground, sky))
	return true


func _keep(stand: Array, ground: Callable, sky: float, kept: Array) -> void:
	kept.append_array(above([stand], ground, sky))


static func _parse(path: String, into: Array) -> void:
	into.append(JSON.parse_string(FileAccess.get_file_as_string(path)))


func _end_reading() -> void:
	if _reading != -1:
		WorkerThreadPool.wait_for_task_completion(_reading)
		_reading = -1


# Models and sheets come off the disk in the background, so that no frame waits for one.
func _ask_for(stands: Array) -> void:
	var species := {}
	for stand: Array in stands:
		species[stand[0]] = true
		if Rows.SPECIES[stand[0]].has("loose"):
			species[Rows.SPECIES[stand[0]].loose] = true
	for name_of: String in species:
		var row: Dictionary = Rows.SPECIES[name_of]
		BackgroundLoads.claim(_asked, row.model)
		for sheet: String in [row.get("atlas", "w1_leaf"), row.get("bark", "w1_bark")]:
			BackgroundLoads.claim(_asked, DIR + sheet + ".png")
			BackgroundLoads.claim(_asked, DIR + sheet + "_n.png")
	_jobs.insert(1, [_asked.keys(), _take])


func _take(path: String) -> bool:
	if not _hurried and BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	_held.append(BackgroundLoads.take_claimed(_asked, path))
	return true


# The top of each plant here that no ball has broken yet, in world space.
func crowns() -> PackedVector3Array:
	var tops := PackedVector3Array()
	for near: Array in _shrubs.values():
		for plant: Dictionary in near:
			if not _tips.has(plant.species):
				_tips[plant.species] = _tip((plant.parts[0][0] as MultiMesh).mesh)
			tops.append(global_transform * ((plant.stood as Transform3D) * (_tips[plant.species] as Vector3)))
	return tops


static func _tip(mesh: Mesh) -> Vector3:
	var tip := Vector3.ZERO
	for i in mesh.get_surface_count():
		for point: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if point.y > tip.y:
				tip = point
	return tip


# The plants give way to the ball; a radius of 0 means there is none.
func push_from(centre: Vector3, radius: float) -> void:
	for material in _materials:
		material.set_shader_parameter("ball", Vector4(centre.x, centre.y, centre.z, radius))


# A rolling ball passes: plants give way to it, a shrub it runs into at speed
# breaks, and a cactus loses an arm or falls. Returns where something broke.
func roll_through(centre: Vector3, radius: float, velocity: Vector3) -> Array[Vector3]:
	push_from(centre, radius)
	var broken: Array[Vector3] = []
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < SNAP_SPEED:
		return broken
	var home := Vector2i((Vector2(centre.x, centre.z) / SHRUB_CELL_M).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			var near: Array = _shrubs.get(home + Vector2i(x, y), [])
			for i in range(near.size() - 1, -1, -1):
				var shrub: Dictionary = near[i]
				var off: Vector3 = centre - (shrub.stood as Transform3D).origin
				if Vector2(off.x, off.z).length() > radius + float(shrub.half) or absf(off.y - radius) > 1.5:
					continue
				var row: Dictionary = Rows.SPECIES[shrub.species]
				if row.has("knock") and speed < KNOCK_SPEED:
					continue
				near.remove_at(i)
				if row.has("knock"):
					_knock(shrub, row, velocity)
				else:
					_crush(shrub, velocity)
				broken.append((shrub.stood as Transform3D).origin)
	return broken


# One plant that can break, and every instance that draws it.
func _shrub(species: String, stood: Transform3D, half: float, multi: MultiMesh, index: int) -> void:
	var key := Vector2i((Vector2(stood.origin.x, stood.origin.z) / SHRUB_CELL_M).floor())
	var near: Array = _shrubs.get_or_add(key, [])
	for shrub: Dictionary in near:
		if shrub.stood == stood:
			shrub.parts.append([multi, index])
			return
	near.append({"species": species, "stood": stood, "half": half * stood.basis.get_scale().x, "parts": [[multi, index]], "limb": []})


# An instance of the arm that comes off the plant standing there.
func _limb(stood: Transform3D, multi: MultiMesh, index: int) -> void:
	for plant: Dictionary in _shrubs.get(Vector2i((Vector2(stood.origin.x, stood.origin.z) / SHRUB_CELL_M).floor()), []):
		if plant.stood == stood:
			plant.limb.append([multi, index])
			return


# A cactus takes the blow: a young one goes over; a grown one leans away, rocks,
# and drops an arm.
func _knock(plant: Dictionary, row: Dictionary, velocity: Vector3) -> void:
	var stood: Transform3D = plant.stood
	var over := Vector3.UP.cross(Vector3(velocity.x, 0.0, velocity.z).normalized())
	if row.get("falls", false):
		create_tween().tween_method(func(t: float) -> void:
			_pose(plant.parts, Transform3D(Basis(over, 1.48 * t * t) * stood.basis, stood.origin + Vector3.UP * 0.22 * t)), 0.0, 1.0, 1.1)
	else:
		create_tween().tween_method(func(t: float) -> void:
			var lean := 0.055 * (1.0 - exp(-4.0 * t) * cos(11.0 * t))
			_pose(plant.parts, Transform3D(Basis(over, lean) * stood.basis, stood.origin)), 0.0, 2.2, 2.2)
		_drop(plant, row)
	for scrap: Array in SCRAPS:
		_puff(stood.origin + Vector3.UP, velocity, scrap[0], scrap[1], scrap[2])


func _pose(parts: Array, xf: Transform3D) -> void:
	for part: Array in parts:
		(part[0] as MultiMesh).set_instance_transform(part[1], xf)


func _drop(plant: Dictionary, row: Dictionary) -> void:
	var stood: Transform3D = plant.stood
	_pose(plant.limb, Transform3D(Basis.from_scale(Vector3.ZERO), stood.origin))
	var mesh := plant_mesh(row.loose, 0)
	for i in mesh.get_surface_count():
		var material := mesh.surface_get_material(i) as ShaderMaterial
		# It is one mesh now, with no coarser step to hand over to.
		material.set_shader_parameter("far_fade", Vector2(599.0, 600.0))
		_materials.append(material)
	var arm := MeshInstance3D.new()
	arm.name = "Fallen"
	arm.mesh = mesh
	arm.transform = stood
	add_child(arm)
	var shoulder := Vector3(row.pivot[0], row.pivot[1], row.pivot[2])
	var pivot := stood * shoulder
	var axis := Vector3.UP.cross((stood.basis * Vector3(shoulder.x, 0.0, shoulder.z)).normalized()).normalized()
	var fall := maxf(0.0, pivot.y - stood.origin.y - 0.35)
	arm.create_tween().tween_method(func(t: float) -> void:
		var turn := Transform3D(Basis(axis, 1.45 * t * t), pivot) * Transform3D(Basis.IDENTITY, -pivot)
		var xf := turn * stood
		xf.origin.y -= fall * t * t
		arm.transform = xf, 0.0, 1.0, 0.9)


func _crush(shrub: Dictionary, velocity: Vector3) -> void:
	var stood: Transform3D = shrub.stood
	for part: Array in shrub.parts:
		(part[0] as MultiMesh).set_instance_transform(part[1], Transform3D(stood.basis * Basis.from_scale(CRUSHED), stood.origin))
	for scrap: Array in SCRAPS:
		_puff(stood.origin, velocity, scrap[0], scrap[1], scrap[2])


# Leaves and twigs thrown up and on, the way the ball was going.
func _puff(at: Vector3, velocity: Vector3, tile: Rect2, count: int, across: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(DIR + "w1_leaf.png")
	material.uv1_scale = Vector3(tile.size.x, tile.size.y, 1.0)
	material.uv1_offset = Vector3(tile.position.x, tile.position.y, 0.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	material.albedo_color = Color(1.7, 1.55, 1.2)		# the sheet is painted dark, as for the plants
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * across
	quad.material = material
	var bits := CPUParticles3D.new()
	bits.mesh = quad
	bits.one_shot = true
	bits.explosiveness = 0.95
	bits.amount = count
	bits.lifetime = 1.1
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bits.emission_sphere_radius = 0.35
	bits.direction = (velocity * 0.12 + Vector3.UP * 2.0).normalized()
	bits.spread = 55.0
	bits.initial_velocity_min = 2.0
	bits.initial_velocity_max = 5.5
	bits.damping_min = 1.5
	bits.damping_max = 3.0
	bits.gravity = Vector3(WIND.x, -7.0, WIND.y)
	bits.particle_flag_align_y = true		# each tumbles as its path bends
	bits.scale_amount_min = 0.6
	bits.scale_amount_max = 1.0		# no leaf flies bigger than it grew
	bits.position = at + Vector3.UP * 0.4
	add_child(bits)
	bits.finished.connect(bits.queue_free)
	bits.emitting = true


# Another light than the one the plants were matched to: the leaves' colour, and the bark's, times these.
func shade(by: Vector3, bark := Vector3.ONE) -> void:
	finish()
	for material in _materials:
		if material.shader == BARK:
			material.set_shader_parameter("shade", bark)
		var tint = material.get_shader_parameter("tint")
		if tint is Vector3:
			material.set_shader_parameter("tint", tint * by)


# Each step of detail holds this many times as far: for a small place with few plants, seen from standing still.
func hold_detail(by: float) -> void:
	finish()
	for material in _materials:
		for fade in ["near_fade", "far_fade"]:
			var across = material.get_shader_parameter(fade)
			if across is Vector2:
				material.set_shader_parameter(fade, Vector2(across.y * by - FADE_M, across.y * by))
	for view in get_children():
		if view.has_meta("band"):
			_cull(view, by)


# The shader hands each plant from step to step; this only drops the draws of a
# cell that has no plant in a step's band. "band" is [from, to, the cell's own
# half width] in metres.
func _cull(view: GeometryInstance3D, held: float) -> void:
	var band: Vector3 = view.get_meta("band")
	view.visibility_range_end = band.y * held + band.z
	if band.x > 0.0:
		view.visibility_range_begin = maxf(0.0, band.x * held - FADE_M - band.z)


# Foot of a stand on the ground: uses precomputed drawn_y at stand[6] when present, else ground().
static func foot_of(stand: Array, ground: Callable) -> Vector3:
	var at: Vector3 = ground.call(float(stand[1]), float(stand[2]), 0.0)
	if stand.size() > 6:
		at.y = float(stand[6])
	return at


func _plant(stands: Array, ground: Callable, sky: float) -> void:
	for stand: Array in stands:
		if not _feet.has(stand[0]):
			_feet[stand[0]] = [] as Array[Transform3D]
	_later(stands, _stand_up.bind(ground))
	for species: String in _feet:
		_batch(species, _feet[species])
	_shed(stands, ground)
	var cells := {}
	_later(stands, _drape.bind(ground, sky, cells))
	_later([cells], _queue_litter)


func _queue_litter(draped: Dictionary) -> void:
	_jobs.insert(1, [draped.keys(), _lay.bind(self, draped, _litter_material())])


func _stand_up(stand: Array, ground: Callable) -> void:
	var species: String = stand[0]
	var at := foot_of(stand, ground)
	if stand.size() > 5:
		at.y += float(stand[5])
	var basis := Basis(Vector3.UP, deg_to_rad(stand[3]))
	if Rows.SPECIES[species].get("lies", false):
		basis = Basis(Quaternion(Vector3.UP, _slope(ground, at))) * basis
	_feet[species].append(Transform3D(basis.scaled(Vector3.ONE * float(stand[4])), at))


# The litter and contact shade at the feet of `stands`, draped on the ground, one
# mesh for each cell that has any.
static func litter(parent: Node3D, stands: Array, ground: Callable, sky := -INF) -> void:
	var cells := {}
	for stand: Array in stands:
		_drape(stand, ground, sky, cells)
	if cells.is_empty():
		return
	var material := _litter_material()
	for key: Vector2i in cells:
		_lay(key, parent, cells, material)


static func _drape(stand: Array, ground: Callable, sky: float, cells: Dictionary) -> void:
	var radius := float(Rows.SPECIES[stand[0]].litter) * float(stand[4])
	if radius <= 0.0:
		return
	if stand.size() > 6:
		var raw_y: float = (ground.call(float(stand[1]), float(stand[2]), 0.0) as Vector3).y
		if absf(float(stand[6]) - raw_y) > 0.3:
			return		# seated on a cliff lip; skip flat ground decal so it cannot stretch down the wall
	var at := foot_of(stand, ground)
	var key := Vector2i((Vector2(at.x, at.z) / CELL_M).floor())
	if not cells.has(key):
		var patches := SurfaceTool.new()
		patches.begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[key] = patches
	_patch(cells[key], ground, at, radius, deg_to_rad(stand[3]), sky)


static func _litter_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LITTER
	material.set_shader_parameter("albedo_tex", load(DIR + "w1_leaf.png"))
	return material


static func _lay(key: Vector2i, parent: Node3D, cells: Dictionary, material: ShaderMaterial) -> void:
	var patches: SurfaceTool = cells[key]
	patches.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "Litter_%d_%d" % [key.x, key.y]
	view.mesh = patches.commit()
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = LITTER_SEEN_M + view.mesh.get_aabb().size.length() * 0.5
	parent.add_child(view)


# Metres the nearest step of a species reaches, for whoever places it itself.
static func near_reach(species: String) -> float:
	return Rows.SPECIES[species].reach[0]


# One step of detail of a species with its materials on, for whoever places it.
static func plant_mesh(species: String, step: int) -> ArrayMesh:
	var row: Dictionary = Rows.SPECIES[species]
	var scene := (load(row.model) as PackedScene).instantiate()
	var source := scene.find_child("lod%d" % step, true, false) as MeshInstance3D
	var mesh := source.mesh.duplicate() as ArrayMesh
	scene.free()
	var reach: Array = row.reach
	for i in mesh.get_surface_count():
		var bark: bool = mesh.surface_get_material(i).resource_name == "bark"
		var sheet: String = row.get("bark", "w1_bark") if bark else row.get("atlas", "w1_leaf")
		var material := ShaderMaterial.new()
		material.shader = BARK if bark else LEAF
		material.set_shader_parameter("albedo_tex", load(DIR + sheet + ".png"))
		material.set_shader_parameter("normal_tex", load(DIR + sheet + "_n.png"))
		for key in ["sway", "flutter", "bend"]:
			material.set_shader_parameter(key, row[key])
		if step > 0:
			material.set_shader_parameter("near_fade", Vector2(reach[step - 1] - FADE_M, reach[step - 1]))
		material.set_shader_parameter("far_fade", Vector2(reach[step] - FADE_M, reach[step]))
		if not bark:
			var tint: Color = row.tint
			material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		mesh.surface_set_material(i, material)
	return mesh


# Queues the draws of one species; `xfs` may still be filling.
func _batch(species: String, xfs: Array) -> void:
	for step in Rows.SPECIES[species].reach.size():
		_later([step], _cut.bind(species, xfs))
	if Rows.SPECIES[species].has("loose"):
		_batch(Rows.SPECIES[species].loose, xfs)


# One step of detail: its mesh, and then, before anything else, a draw for each cell.
func _cut(step: int, species: String, xfs: Array) -> void:
	var reach: Array = Rows.SPECIES[species].reach
	var mesh := plant_mesh(species, step)
	for i in mesh.get_surface_count():
		_materials.append(mesh.surface_get_material(i) as ShaderMaterial)
	var cell_m := clampf(float(reach[step]), NEAR_CELL_M, CELL_M)
	var cells := {}
	for xf: Transform3D in xfs:
		var key := Vector2i((Vector2(xf.origin.x, xf.origin.z) / cell_m).floor())
		if not cells.has(key):
			cells[key] = [] as Array[Transform3D]
		cells[key].append(xf)
	_jobs.insert(1, [cells.keys(), _view.bind(species, step, mesh, cells)])


func _view(key: Vector2i, species: String, step: int, mesh: ArrayMesh, cells: Dictionary) -> void:
	var row: Dictionary = Rows.SPECIES[species]
	var reach: Array = row.reach
	var feet: Array = cells[key]
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = feet.size()
	var box := AABB((feet[0] as Transform3D).origin, Vector3.ZERO)
	var half := float(row.get("breaks", row.get("knock", 0.0)))
	for i in feet.size():
		multi.set_instance_transform(i, feet[i])
		box = box.expand((feet[i] as Transform3D).origin)
		if half > 0.0:
			_shrub(species, feet[i], half, multi, i)
		elif row.get("limb", false):
			_limb(feet[i], multi, i)
	var view := MultiMeshInstance3D.new()
	view.name = "%s_%d_%d_%d" % [species, step, key.x, key.y]
	view.multimesh = multi
	view.set_meta("band", Vector3(float(reach[step - 1]) if step > 0 else 0.0, float(reach[step]),
			box.size.length() * 0.5 + CELL_PAD_M))
	_cull(view, 1.0)
	if step > 0 and float(reach[-1]) <= SHRUB_REACH_M:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


# Leaves in the air under the trees that shed, all of a park's in one batch.
func _shed(stands: Array, ground: Callable) -> void:
	var at: Array[Vector3] = []
	var falls: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	_later(stands, _fall.bind(ground, rng, at, falls))
	_later([at], _drift.bind(falls))


func _fall(stand: Array, ground: Callable, rng: RandomNumberGenerator, at: Array[Vector3], falls: Array[Color]) -> void:
	var row: Dictionary = Rows.SPECIES[stand[0]]
	var drop := int(row.get("drop", 0))
	if drop == 0:
		return
	var size: float = stand[4]
	var foot := foot_of(stand, ground)
	for i in drop:
		var crown: Array = row.crown
		var off := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(crown[0]) * size
		var start := foot + Vector3(off.x, rng.randf_range(crown[1], crown[2]) * size, off.y)
		var lands := Vector2(start.x, start.z) + WIND * 1.8
		var floor_y: float = (ground.call(lands.x, lands.y, 0.0) as Vector3).y
		at.append(start)
		falls.append(Color(rng.randf(), start.y - floor_y, float(row.get("fallen", 0.0)), rng.randf()))


func _drift(at: Array[Vector3], falls: Array[Color]) -> void:
	if at.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(LEAF_M, LEAF_M)
	var material := ShaderMaterial.new()
	material.shader = DRIFT
	material.set_shader_parameter("albedo_tex", load(DIR + "w1_leaf.png"))
	quad.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = at.size()
	var box := AABB(at[0], Vector3.ZERO)
	for i in at.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
		multi.set_instance_custom_data(i, falls[i])
		box = box.expand(at[i]).expand(at[i] - Vector3.UP * falls[i].g)
	var view := MultiMeshInstance3D.new()
	view.name = "Drift"
	view.multimesh = multi
	view.custom_aabb = box.grow(3.0)
	view.visibility_range_end = box.size.length() * 0.5 + LEAF_SEEN_M
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


static func _slope(ground: Callable, at: Vector3) -> Vector3:
	var dx: float = (ground.call(at.x + 0.6, at.z, 0.0) as Vector3).y - (ground.call(at.x - 0.6, at.z, 0.0) as Vector3).y
	var dz: float = (ground.call(at.x, at.z + 0.6, 0.0) as Vector3).y - (ground.call(at.x, at.z - 0.6, 0.0) as Vector3).y
	return Vector3(-dx, 1.2, -dz).normalized()


# A square of ground-hugging mesh. COLOR.r is the distance from the foot, 0..1.
static func _patch(st: SurfaceTool, ground: Callable, at: Vector3, radius: float, turn: float, sky: float) -> void:
	# A tuft needs no finer net than a tree, and each point asks the ground.
	var cells := clampi(ceili(radius * 3.0), 2, PATCH_CELLS)
	var step_m := 2.0 * radius / float(cells)
	var max_quad_dy := step_m * 1.2
	var points: Array[Vector3] = []
	var ground_ys: Array[float] = []
	var reach: Array[float] = []
	var uvs: Array[Vector2] = []
	for j in cells + 1:
		for i in cells + 1:
			var u := float(i) / cells
			var v := float(j) / cells
			var off := Vector2(u - 0.5, v - 0.5) * 2.0
			var world := off.rotated(turn) * radius + Vector2(at.x, at.z)
			var y: float = (ground.call(world.x, world.y, 0.0) as Vector3).y
			ground_ys.append(y)
			# A low mound where the roots have held the soil.
			points.append(Vector3(world.x, y + 0.02 + minf(0.12, 0.07 * radius) * exp(-off.length_squared() * 9.0), world.y))
			reach.append(minf(1.0, off.length()))
			uvs.append(LITTER_TILE.position + Vector2(u, v) * LITTER_TILE.size)
	for j in cells:
		for i in cells:
			var a := j * (cells + 1) + i
			var b := a + cells + 1
			var lo := minf(minf(ground_ys[a], ground_ys[a + 1]), minf(ground_ys[b], ground_ys[b + 1]))
			var hi := maxf(maxf(ground_ys[a], ground_ys[a + 1]), maxf(ground_ys[b], ground_ys[b + 1]))
			if lo < sky or hi - lo > max_quad_dy:
				continue		# past the lip of a deck or stretched down a cliff wall
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.set_color(Color(reach[k], 0, 0, 1))
				st.set_uv(uvs[k])
				st.add_vertex(points[k])
