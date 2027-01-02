extends SceneTree

# What the cave roof calls shaded for good really is: from every corner of it the way to the sun ends on a piece of roof
# or of the park's rock that throws a shadow. Such a thing is drawn on a layer the sun's shadow map leaves out, so a wrong yes would take a
# shadow away that somebody sees. Under the holes the answer is no, and it is yes often enough to be of use.
# Planted: rock that throws no shadow, a roof that says yes to everything, and one that looks for the sun overhead.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Parks := preload("res://src/core/park_defs.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const CaveVault := preload("res://src/presentation/cave_vault.gd")

const STEP_M := 6.0
# A pebble, a lamp post, a timber portal across a road and a boulder.
const SIZES: Array[Vector3] = [Vector3(1, 1, 1), Vector3(1, 6, 1), Vector3(2, 9, 16), Vector3(10, 7, 10)]
const LEAST_SHARE := 1.0 / 3.0
# The ray starts this far outside the box's own skin, toward the sun.
const OFF_M := 0.01
const ROCK_STEP_M := 0.5

var _t := T.new("cave_vault_shade_test")
# The way of the sunlight, down from the sun.
var _way := Vector3.DOWN


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ParkTerrain.draw_regions = false
	for park: String in CaveVault.PARKS:
		await _park(park)
	quit(_t.verdict())


func _check(what: String, good: bool, detail := "") -> void:
	var _good := _t.check(what, good, detail)


func _park(park: String) -> void:
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var terrain := Terrain.new({"DEFS": Parks.DEFS.filter(func(def: Dictionary) -> bool: return def["map"] == park)})
	await terrain.build(world)
	terrain.use(1)
	_sun(world)
	var row: Dictionary = CaveVault.PARKS[park]
	var title: String = terrain.map().get("title")
	_way = WorldLook.sun_way(Parks.LIGHT[title]).normalized()
	var ground := func(at: Vector2) -> float: return terrain.height(at.x, at.y)
	var laid: Dictionary = terrain.map().get("park")
	var vault := CaveVault.new(row, laid["park_rows"], ground)
	vault.start()
	var parent := Node3D.new()
	while vault.build_next(parent):
		pass
	vault.sun(_way)
	var faces := PackedVector3Array()
	for view: MeshInstance3D in parent.get_children():
		if view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED:
			faces.append_array(view.mesh.get_faces())
		elif view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			faces.append_array(_toward(view.mesh.get_faces()))
	parent.free()
	var casts := TriangleMesh.new()
	_check("%s: the roof throws a shadow" % park, casts.create_from_faces(faces) and faces.size() > 3000, "%d pieces" % roundi(faces.size() / 3.0))

	# Every box under the roof, and the first of its points the sun gets to.
	var boxes: Array[AABB] = []
	var lit: Array[Vector3] = []
	var high := -INF
	var area: Rect2 = row["box"]
	for j in int(area.size.y / STEP_M):
		for i in int(area.size.x / STEP_M):
			var at := area.position + Vector2(i + 0.5, j + 0.5) * STEP_M
			var foot := Vector3(at.x, terrain.height(at.x, at.y), at.y)
			high = maxf(high, foot.y)
			if casts.intersect_ray(foot, Vector3.UP).is_empty():
				continue
			for size in SIZES:
				var box := _standing(foot, size)
				boxes.append(box)
				lit.append(_lit(casts, box))
	var yes := boxes.filter(vault.shades)
	var rock := Rock.new(title, ground, high, _way)
	var bare := _bare(casts, rock, boxes, lit, vault.shades)
	_check("%s: roof and rock keep the sun off all that is called shaded" % park, bare.is_empty(), "%d of %d, first %s" % [bare.size(), yes.size(), bare.slice(0, 8)])
	var share := float(yes.size()) / maxi(boxes.size(), 1)
	_check("%s: much of what is under the roof is called shaded" % park, boxes.size() > 1000 and share >= LEAST_SHARE, "%d of %d, %.2f" % [yes.size(), boxes.size(), share])
	rock.gone = true
	_check("%s: planted, the rock throws no shadow: sun is found" % park, not _bare(casts, rock, boxes, lit, vault.shades, true).is_empty())
	rock.gone = false
	_check("%s: planted, yes to everything: sun is found on it" % park, not _bare(casts, rock, boxes, lit, func(_box: AABB) -> bool: return true, true).is_empty())
	vault.sun(Vector3.DOWN)
	_check("%s: planted, the sun looked for overhead: sun is found" % park, not _bare(casts, rock, boxes, lit, vault.shades, true).is_empty())
	vault.sun(_way)

	var patch := Vector3.INF
	for hole: Dictionary in row["holes"]:
		var middle: Vector2 = hole["at"]
		var spot := Vector3(middle.x, vault.ceiling(middle.x, middle.y), middle.y)
		while spot.y > terrain.height(spot.x, spot.z):
			spot += _way * 0.25
		patch = Vector3(spot.x, terrain.height(spot.x, spot.z), spot.z)
		var said := SIZES.filter(func(size: Vector3) -> bool: return vault.shades(_standing(patch, size)))
		_check("%s: hole at %s: its patch of sun is not shaded" % [park, middle], said.is_empty(), "%s at %s" % [said, patch.round()])
	if not yes.is_empty():
		_moves(vault, world, yes[yes.size() >> 1], _standing(patch, SIZES[0]))
	world.free()


func _sun(world: Node3D) -> void:
	var suns := world.find_children("*", "DirectionalLight3D", true, false).filter(func(light: DirectionalLight3D) -> bool: return light.shadow_enabled)
	_check("the ground brings one sun that throws shadows", suns.size() == 1, "%d" % suns.size())
	for sun: DirectionalLight3D in suns:
		_check("the sun leaves out what the roof shades and nothing else", sun.shadow_caster_mask & CaveVault.ROOFED == 0 and sun.shadow_caster_mask & 1 == 1)
	var plain := DirectionalLight3D.new()
	_check("planted, a light nobody set: it does not leave it out", plain.shadow_caster_mask & CaveVault.ROOFED != 0)
	plain.free()


# Only a thing in the shade that throws a shadow of its own and is drawn on the first layer alone changes its layer.
func _moves(vault: CaveVault, world: Node3D, shaded: AABB, sunny: AABB) -> void:
	const ON := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	const BOTH := GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	const ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for case: Array in [["in the shade", shaded, ON, 1, CaveVault.ROOFED], ["in the sun", sunny, ON, 1, 1], ["without a shadow", shaded, OFF, 1, 1],
			["only a shadow", shaded, ONLY, 1, 1], ["with a shadow of both sides", shaded, BOTH, 1, 1], ["on another layer", shaded, ON, 2, 2], ["on two layers", shaded, ON, 3, 3]]:
		var box: AABB = case[1]
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size
		view.mesh = mesh
		view.cast_shadow = case[2]
		PictureLayers.put(view, case[3])
		# Set before it goes in: the engine hears of a later move only with the next frame.
		view.position = box.get_center()
		world.add_child(view)
		var moves: bool = case[4] != case[3]
		var at_first := false
		var hidden := false
		if moves:
			# Without a picture the engine gives a mesh no size, so it gets one here. Hidden from the engine alone, it is found
			# again only if the vault took it out and brought it back; a bare change of its layer leaves it hidden.
			view.custom_aabb = mesh.get_aabb()
			at_first = _engine_finds(view, box)
			RenderingServer.instance_set_visible(view.get_instance(), false)
			hidden = not _engine_finds(view, box)
		vault.shade([view])
		if moves:
			var again := _engine_finds(view, box)
			_check("a thing %s is taken out of the picture and brought back as it changes its layer" % case[0], at_first and hidden and again, "found at first %s, hidden %s, found again %s" % [at_first, hidden, again])
		_check("a thing %s ends on the right layer" % case[0], view.layers == case[4], "%d, wanted %d" % [view.layers, case[4]])


func _engine_finds(view: VisualInstance3D, box: AABB) -> bool:
	return view.get_instance_id() in RenderingServer.instances_cull_aabb(box, view.get_world_3d().scenario)


func _standing(foot: Vector3, size: Vector3) -> AABB:
	return AABB(foot - Vector3(size.x, 0.0, size.z) * 0.5, size)


# The faces turned to the sun. The others are left out of its shadow map.
func _toward(faces: PackedVector3Array) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for k in range(0, faces.size(), 3):
		if (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).dot(_way) < 0.0:
			kept.append_array(faces.slice(k, k + 3))
	return kept


# The corners of a box and its middle.
func _points(box: AABB) -> PackedVector3Array:
	var points := PackedVector3Array([box.get_center()])
	for n in 8:
		var _full := points.push_back(box.get_endpoint(n))
	return points


func _lit(casts: TriangleMesh, box: AABB) -> Vector3:
	for from in _points(box):
		if casts.intersect_ray(from - _way * OFF_M, -_way).is_empty():
			return from
	return Vector3.INF


# For every box that `says` calls shaded, its first point that neither the roof nor the park's rock covers. `one` stops at the first.
func _bare(casts: TriangleMesh, rock: Rock, boxes: Array[AABB], lit: Array[Vector3], says: Callable, one := false) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for k in boxes.size():
		if lit[k] == Vector3.INF or not says.call(boxes[k]):
			continue
		for from in _points(boxes[k]):
			if casts.intersect_ray(from - _way * OFF_M, -_way).is_empty() and not rock.covers(from):
				found.append(from.round())
				break
		if one and not found.is_empty():
			break
	return found


# The park's ground as the sun's shadow map has it. Steep rock is the drawn tiles themselves. The rest is drawn by
# Terrain3D on the graphics card, which has no triangles to ask here: its points are those of the height map, so the line
# has to come up out of the height map, and at a place the shader draws, one that neither steep rock nor a lining covers.
class Rock:
	var gone := false
	var _tiles := TriangleMesh.new()
	var _faces := PackedVector3Array()
	var _covered: PackedByteArray
	var _ground: Callable
	var _high: float
	var _way: Vector3

	func _init(title: String, ground: Callable, high: float, way: Vector3) -> void:
		_ground = ground
		_high = high
		_way = way
		_covered = ParkTerrain.covered_points(title)
		var skin := CliffSkin.new()
		skin.start(title, false)
		for tile: MeshInstance3D in skin.find_children("*", "MeshInstance3D", false, false):
			if tile.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_faces.append_array(tile.transform * tile.mesh.get_faces())
		skin.free()
		if not _tiles.create_from_faces(_faces):
			_faces.clear()

	func covers(from: Vector3) -> bool:
		return not gone and (_behind_tile(from) or _under_ground(from))

	# The back of a tile throws no shadow, so the line goes on through it.
	func _behind_tile(from: Vector3) -> bool:
		while not _faces.is_empty():
			var hit := _tiles.intersect_ray(from - _way * OFF_M, -_way)
			if hit.is_empty():
				return false
			var k: int = hit["face_index"] * 3
			if (_faces[k + 2] - _faces[k]).cross(_faces[k + 1] - _faces[k]).dot(_way) < 0.0:
				return true
			from = hit["position"]
		return false

	func _under_ground(from: Vector3) -> bool:
		var under := false
		while from.y < _high + 1.0:
			var was := under
			under = from.y < float(_ground.call(Vector2(from.x, from.z)))
			if was and not under and _drawn(from):
				return true
			from -= _way * ROCK_STEP_M
		return false

	func _drawn(at: Vector3) -> bool:
		const SIDE := ParkTerrain.SIDE
		var x := clampi(floori((at.x + SIDE - 1) * 0.5), 0, SIDE - 2)
		var z := clampi(floori((at.z + SIDE - 1) * 0.5), 0, SIDE - 2)
		var k := z * SIDE + x
		return _covered[k] + _covered[k + 1] + _covered[k + SIDE] + _covered[k + SIDE + 1] == 0
