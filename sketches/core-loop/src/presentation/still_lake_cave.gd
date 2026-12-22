extends RefCounted
## Joins the cave's rock round a lake into one mesh for the lake's mirror. Safe on a worker.


## `parts` are {surfaces, stands, baked, day}: mesh arrays, where they stand, whether their UV is baked lamplight, and
## the heights between which day falls on them. Triangles farther than `reach` from `middle` stay out. Fills `out` with
## mesh arrays for still_lake_rock.gdshader.
static func join(parts: Array[Dictionary], middle: Vector2, reach: float, out: Array) -> void:
	var points := PackedVector3Array()
	var lamps := PackedVector2Array()
	var days := PackedVector2Array()
	var order := PackedInt32Array()
	for part in parts:
		for arrays: Array in part["surfaces"]:
			var stands: Transform3D = part["stands"]
			var place: PackedVector3Array = stands * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var close := PackedByteArray()
			close.resize(place.size())
			for i in place.size():
				close[i] = int(middle.distance_to(Vector2(place[i].x, place[i].z)) < reach)
			var corners := PackedInt32Array(range(place.size()))
			if arrays[Mesh.ARRAY_INDEX] != null:
				corners = arrays[Mesh.ARRAY_INDEX]
			var first := points.size()
			for i in range(0, corners.size(), 3):
				if close[corners[i]] or close[corners[i + 1]] or close[corners[i + 2]]:
					for k in 3:
						order.append(first + corners[i + k])
			points.append_array(place)
			var light := PackedVector2Array()
			if part["baked"] and arrays[Mesh.ARRAY_TEX_UV] != null:
				light = arrays[Mesh.ARRAY_TEX_UV]
			light.resize(place.size())
			lamps.append_array(light)
			var day := PackedVector2Array()
			day.resize(place.size())
			day.fill(part["day"])
			days.append_array(day)
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_TEX_UV] = lamps
	out[Mesh.ARRAY_TEX_UV2] = days
	out[Mesh.ARRAY_INDEX] = order
