@warning_ignore_start("return_value_discarded", "integer_division", "unsafe_method_access")
extends SceneTree

# Gives every body that wears pictures its far steps of detail, by src/core/detail_chain.gd:
# godot --headless --path sketches/core-loop --script res://tools/bake_body_detail.gd
# The engine's own steps stop early on such a skin, because its picture is cut into many islands. Here the first step is the
# engine's. For the others the outline is thinned without regard to the picture, and then each triangle takes one island that
# all its corners touch, or else the paint of the one place nearest to its middle: from that far it is a few pixels large.

const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const DetailChain := preload("res://src/core/detail_chain.gd")
const BakeDetail := preload("res://tools/bake_detail.gd")


func _init() -> void:
	for id: String in AmbientKinds.KINDS:
		var file := AmbientKinds.steps_file(id)
		if file.is_empty():
			continue
		var mesh := with_steps(AmbientKinds.skin_of(id), float(AmbientKinds.KINDS[id]["height_m"]))
		var error := ResourceSaver.save(mesh, file, ResourceSaver.FLAG_COMPRESS)
		print("%s: %s%s" % [id, DetailChain.steps_of(mesh), "" if error == OK else " NOT SAVED"])
	quit()


static func with_steps(mesh: Mesh, size: float) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var island := _islands(points.size(), full)
	var at := {}
	var places := PackedVector3Array()
	var who: Array[PackedInt32Array] = []
	var joined := PackedInt32Array()
	for i in full:
		var place := points[i].snappedf(BakeDetail.WELD)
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
			facing[joined[k + j]] += BakeDetail.across(places, joined, k)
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
	var own := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var near: PackedByteArray = own.lods[0].index_data
	var first := PackedInt32Array()
	for b in range(0, near.size(), 2):
		first.append(near.decode_u16(b))
	var before := maxf(DetailChain.edge(0, size), float(own.lods[0].edge_length))
	steps[before] = first
	# Places of one paint get points of their own, at the end of the mesh.
	var whence := PackedInt32Array(range(points.size()))
	var painted := PackedInt32Array(range(points.size()))
	for step in range(1, DetailChain.SHARES.size()):
		var most := int(joined.size() * DetailChain.SHARES[step])
		for i in maker.get_surface_lod_count(0):
			var less := maker.get_surface_lod_indices(0, i)
			if less.size() > most:
				continue
			before = maxf(DetailChain.edge(step, size, BakeDetail.error_of(places, joined, less)), before * 1.01)
			steps[before] = _skin(places, less, normals, who, island, whence, painted)
			break
	# The lists in `arrays` are the same ones as `points`, and grow.
	var count := points.size()
	for kind in arrays.size():
		if arrays[kind] == null or kind == Mesh.ARRAY_INDEX:
			continue
		var each: int = arrays[kind].size() / count
		var from := painted if kind == Mesh.ARRAY_TEX_UV else whence
		for i in range(count, whence.size()):
			for part in each:
				arrays[kind].append(arrays[kind][from[i] * each + part])
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], steps)
	return out


# The pieces of the picture: points that share triangles belong together.
static func _islands(count: int, full: PackedInt32Array) -> PackedInt32Array:
	var up := PackedInt32Array(range(count))
	for k in range(0, full.size(), 3):
		var a := _top(up, full[k])
		up[_top(up, full[k + 1])] = a
		up[_top(up, full[k + 2])] = a
	for i in count:
		up[i] = _top(up, i)
	return up


static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


static func _skin(places: PackedVector3Array, less: PackedInt32Array, normals: PackedVector3Array, who: Array[PackedInt32Array],
		island: PackedInt32Array, whence: PackedInt32Array, painted: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var made := {}
	for k in range(0, less.size(), 3):
		var way := BakeDetail.across(places, less, k).normalized()
		var best := PackedInt32Array()
		var most := -INF
		for i in who[less[k]]:
			var three := PackedInt32Array([i])
			var sum := normals[i].dot(way)
			for j: int in [1, 2]:
				var pick := -1
				for o in who[less[k + j]]:
					if island[o] == island[i] and (pick < 0 or normals[o].dot(way) > normals[pick].dot(way)):
						pick = o
				if pick >= 0:
					three.append(pick)
					sum += normals[pick].dot(way)
			if three.size() == 3 and sum > most:
				most = sum
				best = three
		if best.is_empty():
			var middle := (places[less[k]] + places[less[k + 1]] + places[less[k + 2]]) / 3.0
			var paint := 0
			var least := INF
			for place in places.size():
				var far := places[place].distance_squared_to(middle)
				if far >= least:
					continue
				for o in who[place]:
					var off := far * (2.0 - normals[o].dot(way))
					if off < least:
						least = off
						paint = o
			for j in 3:
				var corner := who[less[k + j]][0]
				for o in who[less[k + j]]:
					if normals[o].dot(way) > normals[corner].dot(way):
						corner = o
				var key := Vector2i(corner, paint)
				if not made.has(key):
					made[key] = whence.size()
					whence.append(corner)
					painted.append(paint)
				best.append(made[key])
		out.append_array(best)
	return out
