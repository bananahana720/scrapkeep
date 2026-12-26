extends SceneTree

# The Hoist Warden is iron: open, only the rims of his cells light, from close by as thin lines and from far off broader.
# The Lamp Warden wears the same plates in cold pale zinc. A light behind him that nothing else takes draws his edge, his
# bars are warm and dark, and open he lights by his form and not flat. Beaten, he lies on a side the fall made flat.
# None of his paints may ask for a new shader in the middle of the fight.
# PLANT --plant-clay -> [shut, he is cold zinc and no brown]
# PLANT --plant-rims -> [shut, no rim or plate of his shines]
# PLANT --plant-white -> [his coat is cream then: warmer than white and far from the goal's amber]
# PLANT --plant-pale-bars -> [his bars are warm and much darker than he is]
# PLANT --plant-edge-on-all -> [the light behind him falls on him alone]
# PLANT --plant-flat-light -> [open, his light keeps his form: what faces down gets less than half of what faces up]
# PLANT --plant-studs -> [nothing on him is so small and bright that it is one white dot from far off]
# PLANT --plant-amber -> [his crown lamps are a warm white, not the goal's amber and not the orange that says hit]
# PLANT --plant-round -> [the side he lies on is flat]
# PLANT --plant-casts -> [and so does the one he throws in the sun]
# PLANT --plant-gold -> [the last of his light is cream and does not turn to amber]
# PLANT --plant-shade -> [his shadow goes where he himself is clear for the lens]
# PLANT --plant-no-marks -> [a scar, dust and a shadow lie on the floor under him]
# PLANT --plant-wreck-solid -> [nothing of his wreck is solid]
# PLANT --plant-bare -> [all the others still sit on him]
# PLANT --plant-hangs -> [nothing hangs in the air beside his wreck]

const Game := preload("res://src/game.gd")
const Warden := preload("res://src/combat/warden.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")
const CaissonCage := preload("res://src/combat/caisson_cage.gd")
const Palette := preload("res://src/core/palette.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const T := preload("res://tests/support/t.gd")

# A piece this near to the hull, to one that rests on it or to the ground counts as lying on it, in metres.
const TOUCHES_M := 0.25
# A glowing piece smaller than this is about one pixel at 40 m.
const DOT_M := 0.3

var checks := T.new("warden_iron_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	await _check_iron(game)
	await _check_brood(game)
	game.queue_free()
	await process_frame
	await process_frame
	quit(checks.verdict())


func _spawn(game, stage: int, variant: String) -> Node3D:
	var spec: Dictionary = game.combat.warden_spec(stage)
	spec.merge({"harpoon_anchor": true, "stage": stage, "family": "swarm", "variant": variant}, true)
	var warden := Warden.new()
	game.add_child(warden)
	warden.setup(game.player, game.ctx.terrain, game, func(): return true, 1.0, spec)
	game.events.enemy_spawned.emit(warden, "warden")
	return warden


func _check_iron(game) -> void:
	var warden := _spawn(game, 3, "")
	await process_frame
	checks.check("the Hoist Warden is iron", WardenIron.worn_by(warden))
	var rec: Dictionary = game.presentation.hero_assets.warden_of(warden)
	var enamel: StandardMaterial3D = rec.materials.ancient_enamel
	var hive: MeshInstance3D = rec.body.find_child("SwarmHive", true, false)
	WardenIron.light_to(enamel, 1.0)
	var near := _lit(hive.mesh, enamel)
	WardenIron.light_to(enamel, 1.0, 60.0)
	var far := _lit(hive.mesh, enamel)
	checks.check("open, his rims light (%.3f)" % near, near > 0.01)
	checks.check("and the hull between them does not (%.3f from far)" % far, far < 0.25)
	checks.check("from far off more of him lights (%.3f and %.3f)" % [near, far], far > near * 1.5)
	WardenIron.light_to(enamel, 0.0)
	checks.check("with no time left nothing lights", _lit(hive.mesh, enamel) < 0.002)
	checks.check("the engine moves the mask", enamel.emission_on_uv2 and enamel.detail_uv_layer == BaseMaterial3D.DETAIL_UV_2)
	PaintKeep.hold(enamel)
	warden.open_guard(3.0)
	var brightest := 0.0
	for i in 60:
		await physics_frame
		brightest = maxf(brightest, enamel.emission_energy_multiplier)
	checks.check("open, his paint burns (open %s, %.2f)" % [warden.staggered(), brightest], warden.staggered() and brightest > 0.5)
	checks.check("opening asks for no new shader", PaintKeep.holds(enamel))
	var wreck: StandardMaterial3D = enamel.duplicate()
	HeroAssets.burst_paint(wreck)
	checks.check("his wreck's shader is ready before the last blow", PaintKeep.holds(wreck))
	warden.queue_free()
	await process_frame


func _check_brood(game) -> void:
	var warden := _spawn(game, 4, "brood")
	await process_frame
	var rec: Dictionary = game.presentation.hero_assets.warden_of(warden)
	var enamel: StandardMaterial3D = rec.materials.ancient_enamel
	var hive: MeshInstance3D = rec.body.find_child("SwarmHive", true, false)
	checks.check("the Lamp Warden is no iron one", not WardenIron.worn_by(warden) and WardenIron.in_zinc(warden))
	_check_zinc(game, warden, rec)
	# In linear light. The dark enamel he had was 0.04 here, and no more than a hole against the sky.
	var pale := _paleness(hive.mesh, enamel)
	checks.check("his plates are pale enough to be seen from below (%.2f)" % pale, pale > 0.15 and pale < 0.6)
	var lamps: StandardMaterial3D = rec.materials.ancient_light
	checks.check("shut, his cells' light is pale and cold", lamps.emission.s < 0.2 and lamps.emission.b > lamps.emission.r)
	PaintKeep.hold(enamel)
	warden.open_guard(3.0)
	for i in 30:
		await physics_frame
	checks.check("open, it is cream", warden.staggered() and lamps.emission.s < 0.2 and lamps.emission.r > lamps.emission.b and lamps.emission_energy_multiplier > 1.0)
	checks.check("and so is the light on his coat", enamel.emission.r > enamel.emission.g and enamel.emission_energy_multiplier > 0.3)
	var coat := enamel.emission if not T.plant_active("--plant-white") else Color("f7f1e3")
	checks.check("his coat is cream then: warmer than white and far from the goal's amber", coat.s > 0.2 and coat.s < 0.45 and Palette.AMBER.s > coat.s + 0.2 and coat.v > 0.9, "%s" % coat)
	checks.check("opening him asks for no new shader", PaintKeep.holds(enamel))
	var wreck: StandardMaterial3D = enamel.duplicate()
	HeroAssets.burst_paint(wreck, true)
	checks.check("the shader of his wreck is ready before the last blow", PaintKeep.holds(wreck))
	var burning: Array = rec.body.find_children("*", "MeshInstance3D", true, false).filter(
		func(part): return part.material_override is StandardMaterial3D and part.material_override.emission_enabled)
	checks.check("six lamps burn on his crown, and their drums do not (%d)" % burning.size(), burning.size() == 6 and rec.body.find_child("PodDrums", true, false) != null)
	var glass: Array = burning.map(func(part): return part.material_override.emission)
	if T.plant_active("--plant-amber"):
		glass[0] = Palette.AMBER
	checks.check("his crown lamps are a warm white, not the goal's amber and not the orange that says hit", glass.size() == 6 and glass.all(
		func(tone: Color) -> bool: return tone.s < 0.2 and tone.r >= tone.b and tone.v > 0.9), "%s" % [glass])
	await _check_wreck(warden, rec)


# He falls with his last piece on him: he lies there with the cells he wore, but for a few that tore away.
func _check_wreck(warden: Node3D, rec: Dictionary) -> void:
	for i in 3:
		warden.open_guard(3.0)
		warden.apply_posture_hit({"shatter": true, "dealt": 0.0})
		for wait in 100:
			await physics_frame
	checks.check("three rings are gone before the last blow (%d pieces left)" % warden.chunks_left(), warden.chunks_left() == 1)
	warden.hp = 0.0
	warden.take_damage(0.0)
	for i in 5:
		await physics_frame
	if not checks.check("he lies there beaten", is_instance_valid(rec.body) and rec.has("lain")):
		return
	# Cells leave him one by one while he goes down, so they are counted once all is still.
	while rec.lain < HeroAssets.HIVE_LIES_OVER_S:
		await physics_frame
	var skel: Skeleton3D = rec.skeleton
	var all := range(skel.get_bone_count()).filter(func(bone: int) -> bool: return skel.get_bone_name(bone).begins_with("Cell")).size()
	var seated := func(cell: Dictionary) -> bool:
		return skel.get_bone_global_pose(cell.bone).origin.distance_to(rec.wreck.seat(skel.get_bone_global_rest(cell.bone)).origin) < 0.1
	var shape := func(cell: Dictionary) -> Vector3: return skel.get_bone_global_pose(cell.bone).basis.get_scale()
	if T.plant_active("--plant-bare"):
		skel.set_bone_global_pose(rec.cells[0].bone, Transform3D(Basis.IDENTITY, Vector3.UP * 30.0))
	var torn: Array = rec.cells.filter(func(cell: Dictionary) -> bool: return cell.tears)
	var lost: Array = rec.cells.filter(func(cell: Dictionary) -> bool: return cell.lost)
	var stay: Array = rec.cells.filter(func(cell: Dictionary) -> bool: return not cell.tears)
	checks.check("every cell of his is accounted for", rec.cells.size() == all and all > 40, "%d of %d" % [rec.cells.size(), all])
	checks.check("as many tore off as are meant to, and lie away from where they sat", torn.size() == HeroAssets.HIVE_TEARS_MOST and not torn.any(seated), "%d" % torn.size())
	checks.check("all the others still sit on him", stay.size() == all - torn.size() and stay.all(seated), "%d of %d" % [stay.filter(seated).size(), all - torn.size()])
	checks.check("where he had lost some there are low sockets, and only there", lost.size() >= 25 and stay.all(func(cell: Dictionary) -> bool:
		var size: Vector3 = shape.call(cell)
		return size.x > 0.7 and (size.y < size.x * 0.7) == cell.lost), "%d lost" % lost.size())
	if T.plant_active("--plant-hangs"):
		skel.set_bone_global_pose(skel.find_bone("Cell9"),
			skel.global_transform.affine_inverse() * Transform3D(Basis.IDENTITY, rec.body.global_position + Vector3.UP * 12.0))
	_check_crushed(rec)
	var pieces := _pieces(rec)
	var hanging := _hanging(pieces, rec.ground)
	checks.check("all the pieces of his wreck were measured", pieces.size() >= 100, "%d" % pieces.size())
	checks.check("nothing hangs in the air beside his wreck", hanging.is_empty(), "%s" % [hanging])
	rec.body.queue_free()
	await process_frame


func _check_zinc(game, warden: Node3D, rec: Dictionary) -> void:
	var enamel: StandardMaterial3D = rec.materials.ancient_enamel
	var hive: MeshInstance3D = rec.body.find_child("SwarmHive", true, false)
	var plates := Vector3.ZERO
	var slots := {}
	for i in hive.mesh.get_surface_count():
		slots[hive.mesh.surface_get_material(i).resource_name] = hive.mesh.surface_get_arrays(i)
	var points: PackedVector3Array = slots[WardenIron.SLOT][Mesh.ARRAY_VERTEX]
	for colour: Color in slots[WardenIron.SLOT][Mesh.ARRAY_COLOR]:
		plates += Vector3(colour.r, colour.g, colour.b) / points.size()
	if T.plant_active("--plant-clay"):
		plates = Vector3(plates.z, plates.y, plates.x)
	checks.check("shut, he is cold zinc and no brown", plates.z > plates.x * 1.25 and plates.z > plates.y, "%s" % plates)
	var bars := CaissonCage.IRON.srgb_to_linear() if not T.plant_active("--plant-pale-bars") else Color(0.5, 0.5, 0.55).srgb_to_linear()
	checks.check("his bars are warm and much darker than he is", bars.r > bars.b and bars.get_luminance() < plates.length() * 0.25 / sqrt(3.0), "%.3f" % bars.get_luminance())
	var light: OmniLight3D = game.presentation.hero_assets.find_child("WardenEdge", true, false)
	if T.plant_active("--plant-edge-on-all"):
		light.light_cull_mask |= 1
	var lens := game.get_viewport().get_camera_3d() as Camera3D
	checks.check("the light behind him falls on him alone", light.visible and light.light_cull_mask == WardenIron.EDGE_LAYER
		and (hive.layers & light.light_cull_mask) != 0 and not rec.body.is_ancestor_of(light))
	var place := WardenIron.edge_place(warden.global_position, lens.global_position)
	checks.check("and stands on his far side", place.distance_to(lens.global_position) > warden.global_position.distance_to(lens.global_position))
	var ramp := enamel.emission_texture.get_image()
	if T.plant_active("--plant-rims"):
		enamel.emission_energy_multiplier = 5.0
	# In linear light, at the brightest point of all of him, his rims included.
	var shines := 0.0
	for at: Vector2 in slots[WardenIron.SLOT][Mesh.ARRAY_TEX_UV2]:
		shines = maxf(shines, ramp.get_pixelv(Vector2i((at * Vector2(ramp.get_size())).clamp(Vector2.ZERO, Vector2(ramp.get_size()) - Vector2.ONE))).srgb_to_linear().r)
	shines *= enamel.emission_energy_multiplier * enamel.emission.srgb_to_linear().get_luminance()
	checks.check("shut, no rim or plate of his shines", shines < 0.1, "%.3f" % shines)
	var sum := {true: 0.0, false: 0.0}
	var count := {true: 0, false: 0}
	var normals: PackedVector3Array = slots[WardenIron.SLOT][Mesh.ARRAY_NORMAL]
	var uv2: PackedVector2Array = slots[WardenIron.SLOT][Mesh.ARRAY_TEX_UV2]
	for v in normals.size():
		if absf(normals[v].y) > 0.6:
			var at := uv2[v] if not T.plant_active("--plant-flat-light") else Vector2(0.6, 0.5)
			sum[normals[v].y > 0.0] += ramp.get_pixelv(Vector2i((at * Vector2(ramp.get_size())).clamp(Vector2.ZERO, Vector2(ramp.get_size()) - Vector2.ONE))).srgb_to_linear().r
			count[normals[v].y > 0.0] += 1
	var up: float = sum[true] / maxi(count[true], 1)
	var down: float = sum[false] / maxi(count[false], 1)
	checks.check("open, his light keeps his form: what faces down gets less than half of what faces up", enamel.emission_on_uv2 and down > 0.005 and down < up * 0.5, "%.3f and %.3f" % [down, up])
	var lamps: Array = slots[WardenIron.LIGHT_SLOT] if not T.plant_active("--plant-studs") else _lamps_of(load(HeroAssets.WARDEN_BODIES.swarm.body))
	var dots := _small_parts(lamps[Mesh.ARRAY_VERTEX], lamps[Mesh.ARRAY_INDEX])
	checks.check("nothing on him is so small and bright that it is one white dot from far off", dots == 0, "%d" % dots)


func _lamps_of(model: PackedScene) -> Array:
	var scene := model.instantiate()
	var mesh: Mesh = scene.find_child("SwarmHive", true, false).mesh
	var out := []
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name == WardenIron.LIGHT_SLOT:
			out = mesh.surface_get_arrays(i)
	scene.free()
	return out


# How many loose parts of a surface are smaller than DOT_M: from each point on over all triangles that share one.
func _small_parts(points: PackedVector3Array, index: PackedInt32Array) -> int:
	var beside := {}
	for t in range(0, index.size(), 3):
		var corners := range(3).map(func(k: int) -> Vector3: return points[index[t + k]].snappedf(0.001))
		for corner: Vector3 in corners:
			beside.get_or_add(corner, []).append_array(corners)
	var small := 0
	while not beside.is_empty():
		var open := [beside.keys()[0]]
		var box := AABB(open[0], Vector3.ZERO)
		while not open.is_empty():
			var at: Vector3 = open.pop_back()
			if beside.has(at):
				box = box.expand(at)
				open.append_array(beside[at])
				beside.erase(at)
		small += int(box.size.length() < DOT_M)
	return small


func _check_crushed(rec: Dictionary) -> void:
	var hull := PackedVector3Array()
	var view: MeshInstance3D = rec.body.find_child("SwarmHive", true, false)
	for i in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var names := _pose(points, arrays, view.skin, rec.skeleton)
		for v in names.size():
			if names[v] == "Hull":
				hull.append(arrays[Mesh.ARRAY_VERTEX][v] * (Vector3(1, -1, 1) if T.plant_active("--plant-round") else Vector3.ONE))
	var low := INF
	for at in hull:
		low = minf(low, at.y)
	# How far apart, along him and across, the points lie that are within a hand of the lowest.
	var bed := AABB()
	for at in hull:
		if at.y < low + 0.25:
			bed = bed.expand(at) if bed.has_volume() or bed.size != Vector3.ZERO or bed.position != Vector3.ZERO else AABB(at, Vector3.ZERO)
	var broad := minf(bed.size.x, bed.size.z)
	checks.check("the side he lies on is flat", broad > 3.2, "%.1f m by %.1f m" % [bed.size.x, bed.size.z])
	var marks: Array = rec.body.find_children("*", "Decal", true, false)
	if T.plant_active("--plant-no-marks"):
		marks[0].get_parent().visible = false
	checks.check("a scar, dust and a shadow lie on the floor under him", marks.size() == 3 and marks.all(
		func(mark: Decal) -> bool: return mark.is_visible_in_tree() and absf(mark.global_position.y - rec.ground.height(mark.global_position.x, mark.global_position.z)) < mark.size.y * 0.25),
		"%s" % [marks.map(func(mark: Decal) -> String: return "%s %.2f" % [mark.is_visible_in_tree(), mark.global_position.y - rec.ground.height(mark.global_position.x, mark.global_position.z)])])
	var shadow: Decal = marks.filter(func(mark: Decal) -> bool: return mark.modulate.v < 0.01)[0]
	var lens := rec.body.get_viewport().get_camera_3d() as Camera3D
	var seen := [0.0, 0.0]
	var casts := [0, 0]
	for i in 2:
		lens.global_position = rec.body.global_position + Vector3(0, 6.0, 40.0 if i == 0 else 4.0)
		HeroAssets.shade_wreck(rec, lens)
		seen[i] = shadow.modulate.a if not T.plant_active("--plant-shade") else 1.0
		casts[i] = rec.body.find_children("*", "MeshInstance3D", true, false).filter(func(part: MeshInstance3D) -> bool: return part.is_visible_in_tree() and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()
	checks.check("his shadow goes where he himself is clear for the lens", seen[0] > 0.95 and seen[1] < 0.05, "%s" % [seen])
	if T.plant_active("--plant-casts"):
		casts[1] = casts[0]
	checks.check("and so does the one he throws in the sun", casts[0] > 0 and casts[1] == 0, "%s" % [casts])
	var cools: Color = rec.materials.ancient_enamel.emission if not T.plant_active("--plant-gold") else Color("ffe5b0")
	checks.check("the last of his light is cream and does not turn to amber", cools.s < 0.2 and cools.r > cools.b, "%s" % cools)
	if T.plant_active("--plant-wreck-solid"):
		rec.body.add_child(StaticBody3D.new())
	checks.check("nothing of his wreck is solid", rec.body.find_children("*", "CollisionObject3D", true, false).is_empty())


# Every piece of him that can be seen: its name, and points all over its surface, nowhere further apart than half of TOUCHES_M.
func _pieces(rec: Dictionary) -> Dictionary:
	var pieces := {}
	for view: MeshInstance3D in rec.body.find_children("*", "MeshInstance3D", true, false):
		if not view.is_visible_in_tree():
			continue
		var skel := view.get_node_or_null(view.skeleton) as Skeleton3D if view.skin != null else null
		for i in view.mesh.get_surface_count():
			var arrays := view.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var names: Array[String] = []
			for v in points.size():
				names.append(String(view.name))
			if skel != null:
				names = _pose(points, arrays, view.skin, skel)
				points = arrays[Mesh.ARRAY_VERTEX]
			else:
				points = view.global_transform * points
			var index := PackedInt32Array(range(points.size())) if arrays[Mesh.ARRAY_INDEX] == null else arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
			for t in range(0, index.size(), 3):
				var name := names[index[t]]
				if not pieces.has(name):
					pieces[name] = []
				_spread(pieces[name], points[index[t]], points[index[t + 1]], points[index[t + 2]])
	# A piece shrunk to nothing cannot be seen.
	for name: String in pieces.keys():
		var box := AABB(pieces[name][0], Vector3.ZERO)
		for point: Vector3 in pieces[name]:
			box = box.expand(point)
		if box.size.length() < 0.02:
			pieces.erase(name)
	return pieces


# Puts the points where the bones have them, and gives the bone that moves each most.
func _pose(points: PackedVector3Array, arrays: Array, skin: Skin, skel: Skeleton3D) -> Array[String]:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var each: int = bones.size() / points.size()
	var carried: Array[Transform3D] = []
	var called: Array[String] = []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skel.find_bone(skin.get_bind_name(bind))
		carried.append(skel.global_transform * skel.get_bone_global_pose(bone) * skin.get_bind_pose(bind))
		called.append(skel.get_bone_name(bone))
	var names: Array[String] = []
	var posed := PackedVector3Array()
	for v in points.size():
		var at := Vector3.ZERO
		var most := 0
		for k in each:
			at += carried[bones[v * each + k]] * points[v] * weights[v * each + k]
			if weights[v * each + k] > weights[v * each + most]:
				most = k
		posed.append(at)
		names.append(called[bones[v * each + most]])
	arrays[Mesh.ARRAY_VERTEX] = posed
	return names


func _spread(into: Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var steps := maxi(1, ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / (TOUCHES_M * 0.5)))
	for i in steps + 1:
		for j in steps + 1 - i:
			into.append(a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps))


# From the hull outward: what touches it, then what touches that. What is left over and is not on the ground hangs.
func _hanging(pieces: Dictionary, ground) -> Array:
	var resting := {}
	var waiting := pieces.keys()
	var next: Array = waiting.filter(func(name): return name == "Hull" or pieces[name].any(
		func(point): return point.y - ground.height(point.x, point.z) < TOUCHES_M))
	while not next.is_empty():
		for name: String in next:
			waiting.erase(name)
			for point: Vector3 in pieces[name]:
				var cell := Vector3i((point / TOUCHES_M).floor())
				if not resting.has(cell):
					resting[cell] = []
				resting[cell].append(point)
		next = waiting.filter(func(name): return pieces[name].any(func(point): return _touches(point, resting)))
	return waiting


func _touches(point: Vector3, resting: Dictionary) -> bool:
	var cell := Vector3i((point / TOUCHES_M).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for other: Vector3 in resting.get(cell + Vector3i(x, y, z), []):
					if point.distance_to(other) < TOUCHES_M:
						return true
	return false


# How much light the painted hull gives back, over the whole of it, before its picture.
func _paleness(mesh: Mesh, enamel: StandardMaterial3D) -> float:
	var sum := 0.0
	var count := 0
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name == WardenIron.SLOT:
			for colour: Color in mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
				sum += (colour * enamel.albedo_color.srgb_to_linear()).get_luminance()
				count += 1
	return sum / maxf(count, 1.0)


# The share of the painted surface that the mask lights, by the middle of each triangle.
func _lit(mesh: Mesh, enamel: StandardMaterial3D) -> float:
	var mask := enamel.emission_texture.get_image()
	var lit := 0.0
	var whole := 0.0
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name != WardenIron.SLOT:
			continue
		var arrays := mesh.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var area := (points[index[t + 1]] - points[index[t]]).cross(points[index[t + 2]] - points[index[t]]).length()
			var at := (uv[index[t]] + uv[index[t + 1]] + uv[index[t + 2]]) / 3.0 + Vector2(enamel.uv2_offset.x, enamel.uv2_offset.y)
			whole += area
			lit += area * mask.get_pixelv(Vector2i((at * mask.get_width()).clamp(Vector2.ZERO, Vector2.ONE * (mask.get_width() - 1)))).srgb_to_linear().r
	return lit / maxf(whole, 0.001)
