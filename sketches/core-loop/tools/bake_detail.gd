@warning_ignore_start("return_value_discarded", "integer_division", "unsafe_cast", "unsafe_method_access")
extends SceneTree

# Gives a model its steps of detail by src/core/detail_chain.gd and stores it as a mesh of its own:
# godot --headless --path sketches/core-loop --script res://tools/bake_detail.gd
# The steps take the outline first: points are joined by place alone, and a corner then keeps the normal and the paint
# of whichever point there looks most the same way. So rounded and sharp edges stay what they were. The paint of a step is
# the mean of all the paint round each of its points, as in the smaller copies of a texture: speckles fade, they do not go.

const DetailChain := preload("res://src/core/detail_chain.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const WELD := 0.00001
const SAMPLES := 500


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Rubble.CHAINED.get_base_dir()))
	for name in Rubble.every_model():
		var mesh := with_steps(Rubble.one_metre(Rubble.KIT % name), 1.0)
		var error := ResourceSaver.save(mesh, Rubble.CHAINED % name, ResourceSaver.FLAG_COMPRESS)
		print("%s: %s%s" % [name, DetailChain.steps_of(mesh), "" if error == OK else " NOT SAVED"])
	quit()


static func with_steps(mesh: Mesh, size: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var steps := {}
		if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 >= DetailChain.SMALL:
			steps = _steps(arrays, size)
			if arrays[Mesh.ARRAY_COLOR] != null:
				_mean_paint(arrays, steps)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], steps)
		out.surface_set_material(surface, mesh.surface_get_material(surface))
	return out


static func _steps(arrays: Array, size: float) -> Dictionary:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var at := {}
	var places := PackedVector3Array()
	var who: Array[PackedInt32Array] = []
	var joined := PackedInt32Array()
	for i in full:
		var place := points[i].snappedf(WELD)
		if not at.has(place):
			at[place] = places.size()
			places.append(points[i])
			who.append(PackedInt32Array())
		if not who[at[place]].has(i):
			who[at[place]].append(i)
		joined.append(at[place])
	var facing := PackedVector3Array()
	facing.resize(places.size())
	for k in range(0, joined.size(), 3):
		for j in 3:
			facing[joined[k + j]] += _across(places, joined, k)
	for i in facing.size():
		facing[i] = facing[i].normalized()
	var outline := []
	outline.resize(Mesh.ARRAY_MAX)
	outline[Mesh.ARRAY_VERTEX] = places
	outline[Mesh.ARRAY_NORMAL] = facing
	outline[Mesh.ARRAY_INDEX] = joined
	var maker := ImporterMesh.new()
	maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, outline)
	maker.generate_lods(60.0, 0.0, [])
	var steps := {}
	var before := 0.0
	for step in DetailChain.SHARES.size():
		var most := maxi(DetailChain.LEAST * 3, int(joined.size() * DetailChain.SHARES[step]) + 2)
		for i in maker.get_surface_lod_count(0):
			var less := maker.get_surface_lod_indices(0, i)
			if less.size() > most:
				continue
			if less.size() < DetailChain.LEAST * 3 or steps.values().any(func(had: PackedInt32Array) -> bool: return had.size() <= less.size()):
				break
			var edge := maxf(DetailChain.edge(step, size, _error(places, joined, less)), before * 1.01)
			before = edge
			steps[edge] = _corners(places, less, normals, who)
			break
	return steps


# Gives every step points of its own, at the end of the mesh, with the mean of the paint that lies nearest to each.
static func _mean_paint(arrays: Array, steps: Dictionary) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var full := points.size()
	var whence := PackedInt32Array(range(full))
	var mean := paint.duplicate()
	for edge: float in steps:
		var own := {}
		var corners: PackedInt32Array = steps[edge]
		for k in corners.size():
			if not own.has(corners[k]):
				own[corners[k]] = whence.size()
				whence.append(corners[k])
				mean.append(Color(0, 0, 0, 0))
			corners[k] = own[corners[k]]
		steps[edge] = corners
		var count := {}
		for i in full:
			var best := -1
			var least := INF
			for source: int in own:
				var far := points[i].distance_squared_to(points[source]) * (2.0 - normals[i].dot(normals[source]))
				if far < least:
					least = far
					best = own[source]
			mean[best] += paint[i]
			count[best] = count.get(best, 0) + 1
		for source: int in own:
			mean[own[source]] = mean[own[source]] / count[own[source]] if count.has(own[source]) else paint[source]
	for kind in arrays.size():
		if arrays[kind] == null or kind == Mesh.ARRAY_INDEX:
			continue
		var each: int = arrays[kind].size() / full
		for i in range(full, whence.size()):
			for part in each:
				arrays[kind].append(arrays[kind][whence[i] * each + part])
	arrays[Mesh.ARRAY_COLOR] = mean


static func _across(places: PackedVector3Array, of: PackedInt32Array, k: int) -> Vector3:
	return (places[of[k + 2]] - places[of[k]]).cross(places[of[k + 1]] - places[of[k]])


static func _corners(places: PackedVector3Array, less: PackedInt32Array, normals: PackedVector3Array, who: Array[PackedInt32Array]) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in range(0, less.size(), 3):
		var way := _across(places, less, k).normalized()
		for j in 3:
			var best := -1
			for i in who[less[k + j]]:
				if best < 0 or normals[i].dot(way) > normals[best].dot(way):
					best = i
			out.append(best)
	return out


# How far the two outlines lie apart at 95 of 100 places, looked at from both.
static func _error(places: PackedVector3Array, full: PackedInt32Array, less: PackedInt32Array) -> float:
	var apart := PackedFloat32Array()
	for pair: Array in [[full, less], [less, full]]:
		var from: PackedInt32Array = pair[0]
		var to: PackedInt32Array = pair[1]
		var mesh := PackedVector3Array()
		for i in to:
			mesh.append(places[i])
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var sizes := PackedFloat32Array()
		for k in range(0, from.size(), 3):
			sizes.append(_across(places, from, k).length())
		for n in SAMPLES:
			var k := rng.rand_weighted(sizes) * 3
			var u := sqrt(rng.randf())
			var v := rng.randf()
			var spot := places[from[k]] * (1.0 - u) + places[from[k + 1]] * (u * (1.0 - v)) + places[from[k + 2]] * (u * v)
			apart.append(_nearest(mesh, spot))
	apart.sort()
	return apart[int(apart.size() * 0.95)]


static func _nearest(mesh: PackedVector3Array, spot: Vector3) -> float:
	var best := INF
	for k in range(0, mesh.size(), 3):
		var a := mesh[k]
		var b := mesh[k + 1]
		var c := mesh[k + 2]
		var way := (c - a).cross(b - a)
		var flat := spot
		if way.length_squared() > 0.0:
			flat = spot - way * (way.dot(spot - a) / way.length_squared())
			if (b - a).cross(flat - a).dot(way) <= 0.0 and (c - b).cross(flat - b).dot(way) <= 0.0 and (a - c).cross(flat - c).dot(way) <= 0.0:
				best = minf(best, spot.distance_to(flat))
				continue
		for edge: Array in [[a, b], [b, c], [c, a]]:
			best = minf(best, spot.distance_to(Geometry3D.get_closest_point_to_segment(spot, edge[0], edge[1])))
	return best
