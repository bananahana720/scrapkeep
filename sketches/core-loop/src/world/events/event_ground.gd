extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const CaveSides := preload("res://src/world/events/cave_sides.gd")
const CaveBreak := preload("res://src/world/events/cave_break.gd")
# How finely the level of running water follows its bed, over how many of those steps each way it is evened out, and the
# share of the ground that lies under the level it starts from.
const WATER_CELL_M := 4.0
const WATER_EVEN := 3
const WATER_FILLS_FROM := 0.1
const RIM_UNDER_M := 0.03
# Ground this little under the water counts as dry, so rounding draws no sheet that only touches it.
const WATER_THIN_M := 0.001
# The far machines are told of a lid that sinks in steps this high: each one makes them copy the ground of the whole park.
const TOLD_STEP_M := 0.25
# What the floor throws up where it falls in.
const DUST := Color("8a7050")


class Surface:
	extends RefCounted
	const CORNERS := [Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1)]
	var mesh: ArrayMesh
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var cells := {}
	var arrays := []
	# How far a lid has sunk, and as the far machines are told it.
	var sunk_m := 0.0
	var y_offset := 0.0
	# The banks that stand over a lid that has sunk, how far they are down, and by cell how far under the old ground.
	var banks: CaveSides.Ground = null
	var banks_share := 0.0
	var bank_under := {}
	# Water only: which way along its longer side it falls, 1 or -1, or 0 for a basin.
	var downhill := 0.0
	func finish() -> Surface:
		if not is_instance_valid(mesh):
			mesh = ArrayMesh.new()
		if not arrays.is_empty() and not vertices.is_empty():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		arrays = []
		return self
	func copy() -> Surface:
		var out := Surface.new()
		out.vertices = vertices.duplicate()
		out.normals = normals.duplicate()
		out.cells = cells.duplicate(true)
		out.sunk_m = sunk_m
		out.y_offset = y_offset
		out.banks = banks
		out.banks_share = banks_share
		out.bank_under = bank_under
		out.downhill = downhill
		return out
	func height(point: Vector2) -> float:
		var cell := Vector2i(floori(point.x / ParkTerrain.STEP), floori(point.y / ParkTerrain.STEP))
		for delta: Vector2i in CORNERS:
			var faces: Variant = cells.get(cell + delta)
			if typeof(faces) == TYPE_NIL:
				continue
			for k: int in faces:
				var a := vertices[k]
				var b := Vector2(vertices[k + 1].x - a.x, vertices[k + 1].z - a.z)
				var c := Vector2(vertices[k + 2].x - a.x, vertices[k + 2].z - a.z)
				var d := point - Vector2(a.x, a.z)
				var determinant := b.cross(c)
				if absf(determinant) < 0.0000001:
					continue
				var u := d.cross(c) / determinant
				var v := b.cross(d) / determinant
				if u >= -0.00001 and v >= -0.00001 and u + v <= 1.00001:
					var y := a.y + u * (vertices[k + 1].y - a.y) + v * (vertices[k + 2].y - a.y) - sunk_m
					return maxf(y, banks.bank(point, banks_share)) if banks != null else y
		return -INF


class OverlayMap:
	extends ParkMap
	var swaps := {}
	var profiles := {}
	var source
	var surface_moved := Callable()
	func moved() -> void:
		if surface_moved.is_valid():
			surface_moved.call()
	func apply_swap(id: String, changed: bool) -> void:
		if not swaps.has(id):
			return
		var entry: Dictionary = swaps[id]
		entry.body.position = entry.home if changed else entry.home + Vector3.DOWN * Gorge.SWAP_PARK
		entry.body.visible = changed
		_set_swap_collision(entry.body, changed)
		if is_instance_valid(entry.before):
			entry.before.position = entry.before_home + Vector3.DOWN * Gorge.SWAP_PARK if changed else entry.before_home
			entry.before.visible = false if changed else entry.before_visible
			_set_swap_collision(entry.before, not changed)
		for hidden in entry.get("hidden", []):
			if is_instance_valid(hidden.node):
				hidden.node.position = hidden.home + Vector3.DOWN * Gorge.SWAP_PARK if changed else hidden.home
				hidden.node.visible = false if changed else hidden.visible
				_set_swap_collision(hidden.node, not changed)
		moved()
	static func _set_swap_collision(node: Node, active: bool) -> void:
		if node is CollisionObject3D:
			if not active:
				if not node.has_meta("_swap_col"):
					node.set_meta("_swap_col", [node.collision_layer, node.collision_mask])
				node.collision_layer = 0
				node.collision_mask = 0
			elif node.has_meta("_swap_col"):
				var saved: Array = node.get_meta("_swap_col")
				node.collision_layer = int(saved[0])
				node.collision_mask = int(saved[1])
				node.remove_meta("_swap_col")
		for child in node.get_children():
			_set_swap_collision(child, active)
	func cave_height(x: float, z: float) -> float:
		for entry in swaps.values():
			if entry.get("cave", false):
				var y: float = entry.roof.surface.height(Vector2(x, z))
				if y > -INF:
					return y
		return -INF
	func overlay_height(id: String, x: float, z: float, ground: float) -> float:
		if not profiles.has(id):
			return source.overlay_height(id, x, z, ground)
		var p: Dictionary = profiles[id]
		if not p.has("_cx"):
			var site: Dictionary = p.site
			var half := ParkMap.footprint_half_extents(site)
			var yaw := deg_to_rad(float(site["yaw_deg"]))
			p["_cx"] = float(site["at"][0])
			p["_cz"] = float(site["at"][1])
			p["_hx"] = half.x
			p["_hz"] = half.y
			p["_r2"] = half.length_squared() + 0.01
			p["_cos"] = cos(yaw)
			p["_sin"] = sin(yaw)
		var dx := x - float(p["_cx"])
		var dz := z - float(p["_cz"])
		if dx * dx + dz * dz > float(p["_r2"]):
			return -INF
		var c := float(p["_cos"])
		var s := float(p["_sin"])
		if absf(dx * c - dz * s) > float(p["_hx"]) or absf(dx * s + dz * c) > float(p["_hz"]):
			return -INF
		return p.surface.height(Vector2(x, z))


class Ground:
	extends RefCounted
	var overlays: Array[String] = []
	var parts: Dictionary = {}
	var profiles: Array = []
	var terrain_script: Script
	func map() -> RefCounted:
		return null
	func height(x: float, z: float) -> float:
		var h := floor_height(x, z)
		for profile: Dictionary in profiles:
			if ParkMap.footprint_contains(profile.site, Vector2(x, z)):
				h = maxf(h, profile.surface.height(Vector2(x, z)))
		return h
	func floor_height(x: float, z: float) -> float:
		return terrain_script.floor_from_parts(parts, x, z)
	func bare_grid_height(x: float, z: float) -> float:
		return terrain_script.grid_height(parts.heights, x, z, parts.holes, parts.under, true)
	func hole_floor_at(x: float, z: float) -> float:
		return ParkTerrain.hole_floor(parts.holes, parts.under, x, z)
	func roofs() -> Array:
		return parts.get("roofs", [])
	func copy_roofs() -> void:
		parts = parts.duplicate()
		parts.roofs = (parts.roofs as Array).map(func(roof: Surface) -> Surface: return roof.copy())
	func with_profile(profile: Dictionary) -> Ground:
		var out := Ground.new()
		out.parts = parts
		out.profiles = profiles + [profile]
		out.terrain_script = terrain_script
		return out


class Snapshot:
	extends RefCounted
	var terrain: Ground
	var _copied := true
	func copy_roofs() -> void:
		if _copied:
			return
		terrain.copy_roofs()
		_copied = true
	func with_profile(profile: Dictionary) -> Snapshot:
		var out := Snapshot.new()
		out.terrain = terrain.with_profile(profile)
		out._copied = _copied
		return out


static func snapshot(terrain, index: int, copy_now := true) -> Snapshot:
	var ground := Ground.new()
	ground.parts = terrain.stage_floor_parts(index, copy_now)
	ground.terrain_script = terrain.get_script()
	var out := Snapshot.new()
	out.terrain = ground
	out._copied = copy_now
	return out


static func pristine(terrain, index: int) -> bool:
	return terrain.roofs_pristine(index) if terrain.has_method("roofs_pristine") else true


static func _rectangle(low: Vector2, high: Vector2) -> Array:
	return [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]


static func project_surface(world, geometry: Dictionary, shapes: Array, offset := Callable(), water := false, baseline: Surface = null, overlay_map: OverlayMap = null, mesh: ArrayMesh = null, deferred := false) -> Surface:
	if not is_instance_valid(overlay_map) and world.terrain.map() is OverlayMap:
		overlay_map = world.terrain.map()
	var surface := Surface.new()
	var centre := Vector2(geometry.at.x, geometry.at.z)
	var yaw: float = geometry.yaw
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	if geometry.has("source_surface"):
		var start: Surface = geometry.source_surface
		var target: Surface = geometry.target_surface
		surface.cells = start.cells
		for k in start.vertices.size():
			vertices.append(start.vertices[k].lerp(target.vertices[k], float(geometry.progress)))
		for k in range(0, vertices.size(), 3):
			var normal := (vertices[k + 2] - vertices[k]).cross(vertices[k + 1] - vertices[k]).normalized()
			normals.append_array([normal, normal, normal])
	else:
		var corners := {}
		var grounds := {}
		var markers := {}
		var marker: Surface = geometry.get("marker_surface")
		var span: bool = geometry.get("span", false)
		for shape: Array in shapes:
			var polygon := shape.map(func(p: Vector2) -> Vector2: return p.rotated(-yaw) + centre)
			var low := Vector2.INF
			var high := -Vector2.INF
			for point: Vector2 in polygon:
				low = low.min(point)
				high = high.max(point)
			for j in range(floori(low.y / ParkTerrain.STEP), floori(high.y / ParkTerrain.STEP) + 1):
				for i in range(floori(low.x / ParkTerrain.STEP), floori(high.x / ParkTerrain.STEP) + 1):
					var cell := Vector2i(i, j)
					var a := Vector2(i, j) * ParkTerrain.STEP
					var b := a + Vector2.RIGHT * ParkTerrain.STEP
					var c := a + Vector2.DOWN * ParkTerrain.STEP
					var d := a + Vector2.ONE * ParkTerrain.STEP
					var triangles := [[a, b, c], [b, d, c]]
					var clips := []
					for triangle in triangles:
						var clipped: Array = polygon
						for edge in 3:
							clipped = _clip_edge(clipped, triangle[edge], triangle[posmod(edge + 1, 3)])
						clips.append(clipped)
					if (clips[0] as Array).size() < 3 and (clips[1] as Array).size() < 3:
						continue
					var heights := PackedFloat64Array()
					if not is_instance_valid(baseline):
						for point in [a, b, c, d]:
							if not corners.has(point):
								var y: float = water_ground(world, point) if water else world.terrain.height(point.x, point.y)
								if not water and world.terrain.has_method("bare_grid_height"):
									y = maxf(y, world.terrain.bare_grid_height(point.x, point.y))
								corners[point] = y
							heights.append(corners[point])
						if water and world.terrain.has_method("hole_floor_at"):
							var floor_y: float = world.terrain.hole_floor_at(a.x + ParkTerrain.STEP * 0.5, a.y + ParkTerrain.STEP * 0.5)
							if not is_nan(floor_y):
								for k in 4:
									heights[k] = minf(heights[k], floor_y)
					for t in 2:
						var triangle: Array = triangles[t]
						var clipped: Array = clips[t]
						for k in range(1, clipped.size() - 1):
							var face := PackedVector3Array()
							for point: Vector2 in [clipped[0], clipped[k], clipped[k + 1]]:
								var y: float
								if is_instance_valid(baseline):
									if not grounds.has(point):
										grounds[point] = baseline.height(point)
									y = grounds[point]
								else:
									var f := (point - a) / ParkTerrain.STEP
									y = heights[0] + (heights[1] - heights[0]) * f.x + (heights[2] - heights[0]) * f.y if (triangle[0] as Vector2) == a else heights[3] + (heights[2] - heights[3]) * (1.0 - f.x) + (heights[1] - heights[3]) * (1.0 - f.y)
									if not water:
										if not grounds.has(point):
											var ground: float = world.terrain.height(point.x, point.y)
											if is_instance_valid(overlay_map):
												for id in world.terrain.overlays:
													if overlay_map.profiles.has(id):
														ground = maxf(ground, overlay_map.profiles[id].surface.height(point))
											grounds[point] = ground
										y = maxf(y, grounds[point])
								if is_instance_valid(marker):
									if not markers.has(point):
										markers[point] = marker.height(point)
									y = markers[point] if span else maxf(y, markers[point])
								if offset.is_valid():
									y += maxf(0.0, float(offset.call((point - centre).rotated(yaw), y)))
								face.append(Vector3(point.x, y, point.y))
							var normal := (face[2] - face[0]).cross(face[1] - face[0])
							if normal.length_squared() < 0.00000001:
								continue
							if not surface.cells.has(cell):
								surface.cells[cell] = []
							surface.cells[cell].append(vertices.size())
							vertices.append_array(face)
							normal = normal.normalized()
							normals.append_array([normal, normal, normal])
	surface.vertices = vertices
	return mesh_surface(surface, normals, mesh, deferred)


static func mesh_surface(surface: Surface, normals: PackedVector3Array, mesh: ArrayMesh = null, deferred := false) -> Surface:
	var vertices := surface.vertices
	surface.normals = normals
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(Palette.SANDSTONE)
	arrays[Mesh.ARRAY_COLOR] = colors
	var indices := PackedInt32Array()
	for k in vertices.size():
		indices.append(k)
	arrays[Mesh.ARRAY_INDEX] = indices
	surface.arrays = arrays
	surface.mesh = mesh
	return surface if deferred else surface.finish()


static func _clip_edge(polygon: Array, a: Vector2, b: Vector2) -> Array:
	var clipped := []
	if polygon.is_empty():
		return clipped
	var previous: Vector2 = polygon[-1]
	var previous_distance := (b - a).cross(previous - a)
	for point: Vector2 in polygon:
		var distance := (b - a).cross(point - a)
		if (distance >= 0.0) != (previous_distance >= 0.0):
			clipped.append(previous.lerp(point, previous_distance / (previous_distance - distance)))
		if distance >= 0.0:
			clipped.append(point)
		previous = point
		previous_distance = distance
	return clipped


# The sheet of a flood before it rises, level across: a basin has one height, and a flood that runs falls evenly along its
# longer side. It follows the low ground there and starts so low that `deep_m` more is the depth of its deepest pit. It
# holds only the cells that this can reach.
static func water_surface(world, geometry: Dictionary, runs: bool, deep_m: float) -> Surface:
	var half: Vector2 = geometry.half
	var ground := project_surface(world, geometry, [[-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]], Callable(), true, null, null, null, true)
	var centre := Vector2(geometry.at.x, geometry.at.z)
	var long_x := half.x >= half.y
	var reach := half.x if long_x else half.y
	var along := func(p: Vector3) -> float:
		var local := (Vector2(p.x, p.z) - centre).rotated(geometry.yaw)
		return (local.x if long_x else local.y) + reach
	var levels := _levels(ground.vertices, along, reach * 2.0 if runs else 0.0)
	var deepest := 0.0
	for p: Vector3 in ground.vertices:
		deepest = maxf(deepest, _level_at(levels, along.call(p)) - p.y)
	for i in levels.size():
		levels[i] -= deepest
	var out := Surface.new()
	out.downhill = signf(levels[0] - levels[-1])
	var normals := PackedVector3Array()
	for cell in ground.cells:
		var faces := []
		for k: int in ground.cells[cell]:
			var face := PackedVector3Array()
			var wet := false
			for i in 3:
				var p := ground.vertices[k + i]
				var y := _level_at(levels, along.call(p))
				wet = wet or p.y < y + deep_m - WATER_THIN_M
				face.append(Vector3(p.x, y, p.z))
			if not wet:
				continue
			faces.append(out.vertices.size())
			out.vertices.append_array(face)
			var normal := (face[2] - face[0]).cross(face[1] - face[0]).normalized()
			normals.append_array([normal, normal, normal])
		if not faces.is_empty():
			out.cells[cell] = faces
	return mesh_surface(out, normals, null, true)


static func _level_at(levels: PackedFloat32Array, along_m: float) -> float:
	var at := clampf(along_m / WATER_CELL_M, 0.0, levels.size() - 1)
	return lerpf(levels[floori(at)], levels[ceili(at)], at - floorf(at))


# One height for every WATER_CELL_M along the water, or a single one for a basin. It never climbs downstream, so behind
# a rise in its bed it stands as a pool.
static func _levels(ground: PackedVector3Array, along: Callable, long_m: float) -> PackedFloat32Array:
	var bins: Array[PackedFloat32Array] = []
	for i in ceili(long_m / WATER_CELL_M) + 1:
		bins.append(PackedFloat32Array())
	for p: Vector3 in ground:
		bins[clampi(roundi(float(along.call(p)) / WATER_CELL_M), 0, bins.size() - 1) if long_m > 0.0 else 0].append(p.y)
	var out := PackedFloat32Array()
	for bin in bins:
		bin.sort()
		out.append(bin[int((bin.size() - 1) * WATER_FILLS_FROM)] if not bin.is_empty() else (out[-1] if not out.is_empty() else 0.0))
	if out.size() < 2:
		return out
	var falls := out[0] >= out[-1]
	if not falls:
		out.reverse()
	for i in range(out.size() - 2, -1, -1):
		out[i] = maxf(out[i], out[i + 1])
	var even := out.duplicate()
	for i in out.size():
		var sum := 0.0
		for k in range(-WATER_EVEN, WATER_EVEN + 1):
			sum += out[clampi(i + k, 0, out.size() - 1)]
		even[i] = sum / (WATER_EVEN * 2 + 1)
	if not falls:
		even.reverse()
	return even


static func water_ground(world, point: Vector2) -> float:
	var ground: float = world.terrain.height(point.x, point.y)
	if world.terrain.has_method("floor_height"):
		ground = world.terrain.floor_height(point.x, point.y)
	if world.terrain.has_method("hole_floor_at"):
		for delta: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2.ONE]:
			var probe: Vector2 = point + delta * ParkTerrain.STEP * 0.5
			var floor_y: float = world.terrain.hole_floor_at(probe.x, probe.y)
			if not is_nan(floor_y):
				ground = minf(ground, floor_y)
	return ground


static func cave_roof(heights: PackedFloat32Array, holes: PackedByteArray, site: Dictionary, owner: Node, look: Material, depth_m: float) -> Dictionary:
	var surface := Surface.new()
	var retained := {}
	var half := ParkMap.footprint_half_extents(site).length() + ParkTerrain.STEP
	var centre := Vector2(float(site.at[0]), float(site.at[1]))
	var low := Vector2i((centre - Vector2.ONE * half + Vector2.ONE * ParkTerrain.HALF) / ParkTerrain.STEP)
	var high := Vector2i((centre + Vector2.ONE * half + Vector2.ONE * ParkTerrain.HALF) / ParkTerrain.STEP)
	for j in range(low.y, high.y + 1):
		for i in range(low.x, high.x + 1):
			var at := Vector2(i, j) * ParkTerrain.STEP - Vector2.ONE * ParkTerrain.HALF
			if holes[j * ParkTerrain.CELLS + i] != 1 or not ParkMap.footprint_contains(site, at + Vector2.ONE * ParkTerrain.STEP * 0.5):
				continue
			var k := j * ParkTerrain.SIDE + i
			var a := Vector3(at.x, heights[k], at.y)
			var b := Vector3(at.x + ParkTerrain.STEP, heights[k + 1], at.y)
			var c := Vector3(at.x, heights[k + ParkTerrain.SIDE], at.y + ParkTerrain.STEP)
			var d := Vector3(b.x, heights[k + ParkTerrain.SIDE + 1], c.z)
			surface.cells[Vector2i(floori(at.x / ParkTerrain.STEP), floori(at.y / ParkTerrain.STEP))] = [surface.vertices.size(), surface.vertices.size() + 3]
			for face in [[a, b, c], [b, d, c]]:
				surface.vertices.append_array(PackedVector3Array(face))
			for delta in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]:
				var cell: Vector2i = Vector2i(i, j) + delta
				if cell.x < 0 or cell.y < 0 or cell.x >= ParkTerrain.CELLS or cell.y >= ParkTerrain.CELLS:
					continue
				if holes[cell.y * ParkTerrain.CELLS + cell.x] != GroundSquares.HOLE:
					retained[cell] = true
	# The cells and their corners are wanted at once. All that is drawn or solid may follow, a piece at a time.
	var bare := StaticBody3D.new()
	var view := MeshInstance3D.new()
	view.material_override = look
	bare.add_child(view)
	var roof := {"body": bare, "baseline": surface, "surface": surface}
	var steps: Array[Callable] = [func() -> void:
		var normals := PackedVector3Array()
		for corner: Vector3 in surface.vertices:
			normals.append(_grid_normal(heights, corner))
		view.mesh = mesh_surface(surface, normals).mesh]
	# A body of its own: a sinking lid moves one body, and what stays round it is not touched.
	var lid := StaticBody3D.new()
	lid.name = "Lid"
	bare.add_child(lid)
	roof["lid"] = lid
	for k in range(0, surface.vertices.size(), 6):
		steps.append(func() -> void: lid.add_child(_roof_cell_collider(surface.vertices.slice(k, k + 6))))
	var rim := PackedVector3Array()
	for cell: Vector2i in retained:
		steps.append(func() -> void:
			var at := Vector2(cell) * ParkTerrain.STEP - Vector2.ONE * ParkTerrain.HALF
			var k := cell.y * ParkTerrain.SIDE + cell.x
			var a := Vector3(at.x, heights[k], at.y)
			var b := Vector3(at.x + ParkTerrain.STEP, heights[k + 1], at.y)
			var c := Vector3(at.x, heights[k + ParkTerrain.SIDE], at.y + ParkTerrain.STEP)
			var d := Vector3(b.x, heights[k + ParkTerrain.SIDE + 1], c.z)
			var turned: bool = holes[cell.y * ParkTerrain.CELLS + cell.x] == GroundSquares.TURNED
			var faces := PackedVector3Array([a, b, d, a, d, c] if turned else [a, b, c, b, d, c])
			var collider := _roof_cell_collider(faces)
			bare.add_child(collider)
			rim.append_array(faces))
	steps.append(func() -> void: bare.add_child(_roof_rim(heights, rim, surface.vertices, look)))
	var sides := CaveSides.begin(surface, heights, depth_m, look, DUST)
	bare.add_child(sides.body)
	steps.append_array(sides.steps)
	steps.append(func() -> void: roof["sides"] = sides.body)
	# A game that quits, or a park let go, while a worker still reads for this lid waits for it: the engine aborts otherwise.
	bare.tree_exiting.connect(settle_roof.bind(roof))
	# Into the tree last: a body that stands in it is built anew for every shape it is given.
	steps.append(func() -> void: owner.add_child(bare))
	roof["steps"] = RoofSteps.run(owner, steps, bare)
	return roof


## Does one piece of a roof that is not finished yet, and says whether more are left. From the first call on, the
## caller sets the pace; the roof still finishes by itself the moment its stage is shown.
static func roof_step(roof: Dictionary) -> bool:
	var steps: Variant = roof.get("steps")
	return is_instance_valid(steps) and steps.one()


## The whole roof now, for whoever needs it solid and drawn at once.
static func roof_finish(roof: Dictionary) -> void:
	var steps: Variant = roof.get("steps")
	if is_instance_valid(steps):
		steps.finish()


# What is left of a roof for a stage that is not shown yet: a little each frame, and all of it the moment it is shown.
class RoofSteps extends Node3D:
	const FRAME_USEC := 1500
	var steps: Array[Callable] = []
	var next := 0

	var body: Node

	static func run(owner: Node, work: Array[Callable], roof_body: Node) -> RoofSteps:
		var node := RoofSteps.new()
		node.body = roof_body
		node.name = "RoofSteps"
		node.steps = work
		node.process_mode = Node.PROCESS_MODE_ALWAYS
		var seen := not (owner is Node3D and owner.is_inside_tree()) or (owner as Node3D).is_visible_in_tree()
		owner.add_child(node)
		if seen:
			node.finish()
		return node

	func one() -> bool:
		set_process(false)
		if next < steps.size():
			_step()
		if next < steps.size():
			return true
		_done()
		return false

	func _notification(what: int) -> void:
		# A stage let go before its roof was done: the body never reached the tree, so nothing else frees it.
		if what == NOTIFICATION_PREDELETE and is_instance_valid(body) and body.get_parent() == null:
			body.free()
		if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and is_visible_in_tree():
			finish()

	func _process(_delta: float) -> void:
		var until := Time.get_ticks_usec() + FRAME_USEC
		while next < steps.size() and Time.get_ticks_usec() < until:
			_step()
		if next >= steps.size():
			_done()

	func finish() -> void:
		while next < steps.size():
			_step()
		_done()

	func _step() -> void:
		steps[next].call()
		next += 1

	func _done() -> void:
		steps.clear()
		set_process(false)
		queue_free()


# The drawn ground ends up to two metres short of a hole, wherever one corner of its mesh lies in it. The ring round the
# lid closes that gap. It stays when the lid goes down. It meets the lid corner to corner, since a step there shows as a
# thin line into the hole, and lies a hair low everywhere else so that it does not fight the ground over it.
static func _roof_rim(heights: PackedFloat32Array, corners: PackedVector3Array, lid: PackedVector3Array, look: Material) -> MeshInstance3D:
	var shared := {}
	for corner in lid:
		shared[corner] = true
	var normals := PackedVector3Array()
	for k in corners.size():
		normals.append(_grid_normal(heights, corners[k]))
		if not shared.has(corners[k]):
			corners[k] += Vector3.DOWN * RIM_UNDER_M
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_NORMAL] = normals
	var view := MeshInstance3D.new()
	view.name = "Rim"
	view.mesh = ArrayMesh.new()
	view.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	view.material_override = look
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# As the ground round it is lit: by its slope at this corner, not by each triangle.
static func _grid_normal(heights: PackedFloat32Array, at: Vector3) -> Vector3:
	var last := ParkTerrain.SIDE - 1
	var i := roundi((at.x + ParkTerrain.HALF) / ParkTerrain.STEP)
	var j := roundi((at.z + ParkTerrain.HALF) / ParkTerrain.STEP)
	var west := heights[j * ParkTerrain.SIDE + maxi(i - 1, 0)]
	var east := heights[j * ParkTerrain.SIDE + mini(i + 1, last)]
	var north := heights[maxi(j - 1, 0) * ParkTerrain.SIDE + i]
	var south := heights[mini(j + 1, last) * ParkTerrain.SIDE + i]
	return Vector3(west - east, 2.0 * ParkTerrain.STEP, north - south).normalized()


static func _roof_cell_collider(faces: PackedVector3Array) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	var origin := faces[0]
	# Cell-local meshes keep Jolt's compressed vertices aligned on shared grid edges.
	var local := PackedVector3Array()
	for vertex in faces:
		local.append(vertex - origin)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(local)
	collider.shape = shape
	collider.position = origin
	return collider


static func roof_body(owner: Node, surface: Surface, look: Material, single_collider := true) -> Dictionary:
	var body := StaticBody3D.new()
	var view := MeshInstance3D.new()
	view.mesh = surface.mesh
	view.material_override = look
	body.add_child(view)
	if single_collider:
		var collider := CollisionShape3D.new()
		collider.shape = trimesh(surface)
		body.add_child(collider)
	owner.add_child(body)
	return {"body": body, "baseline": surface, "surface": surface}


const TRIMESH_SNAP := Vector3(0.0001, 0.0001, 0.0001)

# Mesh.create_trimesh_shape() stalls real GPUs waiting on in-flight frames; build ConcavePolygonShape3D with Godot's 0.1 mm trimesh snap instead.
static func trimesh(surface: Surface) -> ConcavePolygonShape3D:
	if surface.vertices.is_empty():
		return null
	var faces := PackedVector3Array()
	faces.resize(surface.vertices.size())
	for k in surface.vertices.size():
		faces[k] = surface.vertices[k].snapped(TRIMESH_SNAP)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape


# What a lid needs before it can start down without a hitch. Asked while it still warns.
static func ready_roof(roof: Dictionary, player = null) -> void:
	roof_finish(roof)
	if roof.has("sides") and player != null:
		CaveSides.watch(roof.sides, player)
	settle_roof(roof)
	if roof.has("sides") and not roof.has("loose") and roof.body.is_inside_tree():
		roof["search"] = CaveSides.search(roof.body.get_tree(), roof.baseline)
		CaveSides.build_solid(roof.sides)


# Nothing still reads for this lid.
static func settle_roof(roof: Dictionary) -> void:
	if roof.has("search"):
		WorkerThreadPool.wait_for_task_completion(roof.search.task)
		roof.erase("search")


# Whether rock still comes down when the roof is this share of its way down.
static func roof_falls(share: float) -> bool:
	return share < CaveBreak.ALL_DOWN


static func lower_roof(roof: Dictionary, drop: float) -> void:
	roof_finish(roof)
	var baseline: Surface = roof.baseline
	if is_zero_approx(drop):
		roof.surface = baseline
	else:
		var surface: Surface = roof.get("shifted_surface")
		if surface == null:
			surface = Surface.new()
			surface.cells = baseline.cells
			surface.vertices = baseline.vertices
			surface.normals = baseline.normals
			surface.mesh = baseline.mesh
			roof["shifted_surface"] = surface
		surface.sunk_m = drop
		if roof.has("sides"):
			var depth_m := float(roof.sides.get_meta("depth"))
			surface.banks = roof.sides.get_meta("ground")
			surface.banks_share = drop / depth_m
			var told := drop if drop >= depth_m else snappedf(drop, TOLD_STEP_M)
			if surface.bank_under.is_empty() or surface.y_offset != -told:
				surface.bank_under = CaveSides.cells_under(roof.sides, told / depth_m)
			surface.y_offset = -told
		else:
			surface.y_offset = -drop
		roof.surface = surface
	var view := roof.body.get_child(0) as Node3D
	if view != null:
		view.position = Vector3.DOWN * drop
	if roof.has("sides"):
		CaveSides.sink_to(roof.sides, drop / float(roof.sides.get_meta("depth")) if drop > 0.0 else 1.0)
		CaveSides.open(roof.sides, drop > 0.0)
		CaveSides.break_to(roof.sides, drop / float(roof.sides.get_meta("depth")))
		# Found as it starts down, when every batch of the park stands.
		if drop > 0.0 and not roof.has("loose"):
			if not roof.has("search"):
				ready_roof(roof)
			if roof.has("search"):
				roof["loose"] = CaveSides.found(roof.search, baseline)
				roof.erase("search")
		CaveSides.sink(roof.get("loose", []), drop)
	if roof.has("lid"):
		roof.lid.position = Vector3.DOWN * drop
	else:
		for collider in roof.body.get_children():
			if collider is CollisionShape3D:
				collider.position = Vector3.DOWN * drop
	var moved: Callable = roof.get("moved", Callable())
	if moved.is_valid():
		moved.call()


static func hidden_rows(world, event_id: String) -> Array:
	var out := []
	var park = world.terrain.map().get("park")
	if not park is Dictionary or not world.terrain.has_method("geometry_root"):
		return out
	var root: Node = world.terrain.geometry_root(world.terrain.stage)
	for park_row in park.get("park_rows", []):
		if String(park_row.get("hide_on", "")) != event_id:
			continue
		var node := root.find_child("Park_" + str(park_row.id), true, false) as Node3D
		if node != null:
			out.append({"node": node, "home": node.position, "visible": node.visible})
	return out


static func _share_hidden(entry: Dictionary, found: Array, id: String) -> void:
	if not entry.has("hidden") or found.is_empty():
		return
	if not entry.owners.is_empty():
		push_warning("event_ground: swap %s is live, so its new hide_on rows are skipped" % id)
		return
	for item in found:
		if not entry.hidden.any(func(have): return have.node == item.node):
			entry.hidden.append(item)


static func prepare_overlay(world, owner: Node, row: Dictionary, record: Dictionary, collapse_target := Callable(), prepared := {}) -> OverlayMap:
	var id: String = str(row.effect.get("swap", row.id))
	if id == "":
		id = row.id
	var current = world.terrain.map()
	var overlay_map: OverlayMap = current if current is OverlayMap else null
	if overlay_map != null and overlay_map.swaps.has(id):
		_share_hidden(overlay_map.swaps[id], hidden_rows(world, str(row.id)), id)
		record.overlay = overlay_map.swaps[id].body
		record.swap = id
		record.overlay_map = overlay_map
		return overlay_map
	if overlay_map == null:
		overlay_map = OverlayMap.new("")
		for property in current.get_property_list():
			if int(property.usage) & (PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE) \
					and property.name != "script" and property.name != "swaps" and property.name != "profiles":
				overlay_map.set(property.name, current.get(property.name))
		overlay_map.source = current
		if world.terrain.has_method("surface_moved"):
			overlay_map.surface_moved = world.terrain.surface_moved
		world.terrain.maps[world.terrain.stage - 1] = overlay_map
	if row.kind == "cave_in":
		var roof: Dictionary = world.terrain.cave_roof(row.id) if world.terrain.has_method("cave_roof") else {}
		if roof.is_empty():
			roof = roof_body(owner, project_surface(world, record.geometry, [_rectangle(-record.geometry.half, record.geometry.half)]),
					ParkTerrain.loose_ground_material(String(current.park.map)))
		roof.body.name = "Natural_" + row.id
		roof["moved"] = overlay_map.moved
		overlay_map.swaps[id] = {"body": roof.body, "roof": roof, "cave": true, "owners": {}, "progress": 0.0}
		record.overlay = roof.body
		record.swap = id
		record.overlay_map = overlay_map
		return overlay_map
	var geometry: Dictionary = record.geometry
	var site: Dictionary = record.site
	if kind_of_span(row):
		site = span_site(current.park, record.site)
		geometry = record.geometry.duplicate()
		geometry.site = site
		geometry.at = Vector3(float(site.at[0]), float(site.y), float(site.at[1]))
		geometry.span = true
		record.geometry = geometry
		record.at = geometry.at
	var kind: String = row.kind
	var surface: Surface
	if geometry.get("span", false):
		surface = prepared.span if prepared.has("span") else span_surface(site, 0.0)
		geometry.marker_surface = surface
	elif prepared.has("surface"):
		surface = prepared.surface
	else:
		surface = overlay_surface(world, kind, geometry)
	var body := StaticBody3D.new()
	body.name = "Natural_" + row.id
	var view := MeshInstance3D.new()
	view.mesh = surface.mesh
	view.material_override = ParkTerrain.overlay_material(row.effect.get("material", ""))
	var collider := CollisionShape3D.new()
	collider.shape = prepared.get("shape", null) if prepared.has("shape") else trimesh(surface)
	if not prepared.is_empty():
		prepared["shape"] = collider.shape
	body.add_child(view)
	body.add_child(collider)
	owner.add_child(body)
	var before: Node3D = null
	if world.terrain.has_method("geometry_root"):
		before = world.terrain.geometry_root(world.terrain.stage).find_child("Park_" + str(site.id), true, false) as Node3D
	overlay_map.swaps[id] = {"body": body, "home": body.position, "before": before,
		"before_home": before.position if is_instance_valid(before) else Vector3.ZERO,
		"before_visible": before.visible if is_instance_valid(before) else false, "owners": {},
		"hidden": hidden_rows(world, str(row.id)),
		"baseline": surface, "geometry": geometry, "progress": 0.0, "collapse": kind == "collapse"}
	if kind == "collapse":
		overlay_map.swaps[id].target = prepared.target if prepared.has("target") else collapse_target.call(row, geometry, surface)
	overlay_map.profiles[id + "_after"] = {"site": site, "surface": surface}
	body.position += Vector3.DOWN * Gorge.SWAP_PARK
	body.visible = false
	OverlayMap._set_swap_collision(body, false)
	record.overlay = body
	record.swap = id
	record.overlay_map = overlay_map
	return overlay_map


static func overlay_surface(world, kind: String, geometry: Dictionary, deferred := false) -> Surface:
	var half: Vector2 = geometry.half
	var shape := [_rectangle(-half, half)]
	if kind == "collapse" or String(ParkSchema.EVENT_FAMILY.get(kind, "")) == "fleet":
		return project_surface(world, geometry, shape, Callable(), false, null, null, null, deferred)
	var radius := minf(half.x, half.y)
	var at: Vector3 = geometry.at
	var yaw: float = geometry.yaw
	var terrain = world.terrain
	var height := func(x: float, z: float) -> float:
		var world_xz := Vector2(x, z).rotated(-yaw) + Vector2(at.x, at.z)
		var base: float = terrain.height(world_xz.x, world_xz.y)
		if kind == "impact":
			return base + maxf(0.0, Gorge.crater_profile(Vector2(x, z).length() * Gorge.CRATER_OUT / radius))
		return base + Gorge.rubble_profile(Vector2(x, z).length() * Gorge.RUBBLE_RADIUS / radius)
	return project_surface(world, geometry, shape,
		func(local: Vector2, base: float) -> float: return float(height.call(local.x, local.y)) - base,
		false, null, null, null, deferred)


static func plan_overlays(world, items: Array) -> Dictionary:
	var terrain = world.terrain
	if items.is_empty() or not terrain.has_method("can_plan_overlays") or not terrain.can_plan_overlays():
		return {}
	var stage: int = terrain.stage
	var ground := snapshot(terrain, stage, false)
	var out := {}
	var work := func() -> void:
		for item: Dictionary in items:
			out[item.id] = overlay_surface(ground, item.kind, item.geometry, true)
	var reach := {}
	for item: Dictionary in items:
		reach[item.id] = _rect_bounds(item.geometry.at, item.geometry.half, item.geometry.yaw)
	return {"task": WorkerThreadPool.add_task(work, true, "event overlays"), "out": out, "stage": stage,
		"roofs": terrain.cave_roof_surfaces(stage), "reach": reach}


static func planned_overlay(world, plan: Dictionary, id: String) -> Dictionary:
	var terrain = world.terrain
	if plan.is_empty() or terrain.stage != plan.stage or not plan.get("reach", {}).has(id) or _overlay_under(world, plan.reach[id]):
		return {}
	if terrain.cave_roof_surfaces(plan.stage) != plan.roofs:
		return {}
	settle_overlays(plan)
	if not plan.out.has(id):
		return {}
	var surface: Surface = plan.out[id]
	if surface.mesh == null:
		surface.finish()
	return {"surface": surface}


static func _overlay_under(world, reach: Rect2) -> bool:
	var m = world.terrain.map()
	for overlay: String in world.terrain.overlays:
		var p: Dictionary = m.profiles.get(overlay, {}) if m is OverlayMap else {}
		if p.is_empty():
			return true
		var site: Dictionary = p.site
		var bounds := _rect_bounds(Vector3(float(site.at[0]), 0.0, float(site.at[1])), ParkMap.footprint_half_extents(site),
			deg_to_rad(float(site.yaw_deg)))
		if bounds.grow(2.0 * ParkTerrain.STEP).intersects(reach, true):
			return true
	return false


static func _rect_bounds(at: Vector3, half: Vector2, yaw: float) -> Rect2:
	var centre := Vector2(at.x, at.z)
	var bounds := Rect2(centre, Vector2.ZERO)
	for corner in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]:
		bounds = bounds.expand(corner.rotated(-yaw) + centre)
	return bounds


static func settle_overlays(plan: Dictionary) -> void:
	if plan.get("task", -1) >= 0:
		WorkerThreadPool.wait_for_task_completion(plan.task)
		plan.task = -1


static func install_surface(overlay_map: OverlayMap, id: String, surface: Surface) -> void:
	var body: StaticBody3D = overlay_map.swaps[id].body
	body.get_child(0).mesh = surface.mesh
	body.get_child(1).shape = trimesh(surface)
	overlay_map.profiles[id + "_after"].surface = surface
	overlay_map.moved()


static func set_overlay(world, row: Dictionary, record: Dictionary, changed: bool) -> void:
	var overlay_map: OverlayMap = record.overlay_map
	var id: String = record.swap
	var entry: Dictionary = overlay_map.swaps[id]
	if entry.get("cave", false):
		if changed:
			entry.owners[row.id] = true
		else:
			entry.owners.erase(row.id)
		return
	var overlays = world.terrain.overlays
	if changed:
		if entry.owners.has(row.id):
			return
		if entry.owners.is_empty():
			entry.before_index = overlays.find(id + "_before")
			entry.had_after = overlays.has(id + "_after")
			if is_instance_valid(entry.before):
				entry.before_home = entry.before.position
				entry.before_visible = entry.before.visible
			for hidden in entry.get("hidden", []):
				if is_instance_valid(hidden.node):
					hidden.home = hidden.node.position
					hidden.visible = hidden.node.visible
			overlay_map.apply_swap(id, true)
			overlays.erase(id + "_before")
			if not entry.had_after:
				overlays.append(id + "_after")
		entry.owners[row.id] = true
	else:
		if not entry.owners.has(row.id):
			return
		entry.owners.erase(row.id)
		if not entry.owners.is_empty():
			return
		overlay_map.apply_swap(id, false)
		entry.progress = 0.0
		if entry.get("collapse", false):
			install_surface(overlay_map, id, entry.baseline)
		if not entry.had_after:
			overlays.erase(id + "_after")
		if entry.before_index >= 0 and not overlays.has(id + "_before"):
			overlays.insert(mini(entry.before_index, overlays.size()), id + "_before")


static func restore_map(world, overlay_map: OverlayMap) -> void:
	if overlay_map == null or world.terrain.map() != overlay_map:
		return
	for entry in overlay_map.swaps.values():
		if not entry.owners.is_empty():
			return
	world.terrain.maps[world.terrain.stage - 1] = overlay_map.source


static func kind_of_span(row: Dictionary) -> bool:
	return String(row.kind) == "collapse" and str(row.effect.get("swap", "")) == "trestle_ramp"


static func span_site(park: Dictionary, event_site: Dictionary) -> Dictionary:
	var span: Dictionary = park.park_rows.filter(func(r: Dictionary) -> bool: return String(r.id) == "flume_hollow_reach")[0]
	var site := event_site.duplicate(true)
	site.id = span.id
	site.y = float(span.y) + float(span.size[1])
	return site


static func span_surface(site: Dictionary, depth_m: float, deferred := false) -> Surface:
	var surface := Surface.new()
	var half := ParkMap.footprint_half_extents(site)
	var centre := Vector2(float(site.at[0]), float(site.at[1]))
	var yaw := deg_to_rad(float(site.yaw_deg))
	var corners := PackedVector3Array()
	var low := Vector2.INF
	var high := -Vector2.INF
	for local: Vector2 in _rectangle(-half, half):
		var point := local.rotated(-yaw) + centre
		corners.append(Vector3(point.x, float(site.y) - depth_m * (local.y + half.y) / (2.0 * half.y), point.y))
		low = low.min(point)
		high = high.max(point)
	var normals := PackedVector3Array()
	for face in [[0, 1, 3], [1, 2, 3]]:
		var a := corners[face[0]]
		var b := corners[face[1]]
		var c := corners[face[2]]
		surface.vertices.append_array(PackedVector3Array([a, b, c]))
		var normal := (c - a).cross(b - a).normalized()
		normals.append_array([normal, normal, normal])
	for j in range(floori(low.y / ParkTerrain.STEP), floori(high.y / ParkTerrain.STEP) + 1):
		for i in range(floori(low.x / ParkTerrain.STEP), floori(high.x / ParkTerrain.STEP) + 1):
			surface.cells[Vector2i(i, j)] = [0, 3]
	return mesh_surface(surface, normals, null, deferred)
