# smoke: timeout=60s
extends SceneTree

# A housing's floor slab runs out into the ground round it (src/world/plinth_run_out.gd): no low edge is left where the
# ground lies up to 0.3 m under the slab, what is drawn is what is solid, and a slab that stands high keeps its side.

const RunOut := preload("res://src/world/run_out.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const T := preload("res://tests/support/t.gd")

const HUTS := ["w1_pump_hut", "w1_pier", "w2_adit", "w2_column_nook"]

var _t := T.new("plinth_run_out_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in HUTS:
		var low := func(_x: float, _z: float) -> float: return 4.94
		var apron := _laid(id, low)
		_t.check("%s: 6 cm over the ground it runs out" % id, not apron.faces.is_empty())
		_t.check("%s: the run-out ends under the ground" % id, _lowest(apron.faces) <= -0.06 - RunOut.FOOT_M + 0.001, "%.3f" % _lowest(apron.faces))
		_t.check("%s: it is drawn as it is solid" % id, apron.drawn == apron.faces.size(), "%d drawn, %d solid" % [apron.drawn, apron.faces.size()])
		_t.eq("%s: a ball meets no upright edge round the slab" % id, _edges(apron.body, low), 0)
		apron.site.free()
		var bare := _laid(id, low, false)
		_t.check("%s, planted: without the run-out it does" % id, _edges(bare.body, low) > 20, str(_edges(bare.body, low)))
		bare.site.free()
		var deep := _laid(id, func(_x: float, _z: float) -> float: return 4.0)
		_t.check("%s: 1 m over the ground its side stays a wall" % id, deep.faces.is_empty())
		deep.site.free()
		var steep := _laid(id, func(_x: float, z: float) -> float: return 5.0 - 0.3 * z)
		for i in range(0, steep.faces.size(), 3):
			if absf((steep.faces[i + 1] - steep.faces[i]).cross(steep.faces[i + 2] - steep.faces[i]).normalized().y) < 0.99:
				_t.check("%s: the run-out stays flat on a slope" % id, false, str(steep.faces.slice(i, i + 3)))
		steep.site.free()
	quit(_t.verdict())


func _laid(id: String, ground: Callable, lay := true) -> Dictionary:
	var site := Node3D.new()
	root.add_child(site)
	site.position = Vector3(20.0, 5.0, -30.0)
	site.rotation.y = 0.7
	var holder := SecretFronts.place_housing_prop(site, id, Vector3.ZERO, 0.0)
	var faces := SecretFronts.run_out(holder, id, ground) if lay else PackedVector3Array()
	var housing := holder.get_node("SecretHousing_" + id)
	var view := housing.get_node_or_null("RunOut") as MeshInstance3D
	return {"site": site, "faces": faces, "body": housing.get_node(id + "_solid"), "drawn": view.mesh.get_faces().size() if view != null else 0}


func _lowest(faces: PackedVector3Array) -> float:
	var low := INF
	for p in faces:
		low = minf(low, p.y)
	return low


# How often the solid drops by more than 2 cm from one sample to the next, on lines from inside the slab outwards.
func _edges(body: StaticBody3D, ground: Callable) -> int:
	var shape := body.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(shape.transform * (shape.shape as ConcavePolygonShape3D).get_faces())
	var place := body.global_transform
	var count := 0
	for k in 48:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 48.0)
		var last := -INF
		for i in 200:
			var p := out * (4.0 + i * 0.1) - Vector3(0.0, 0.0, 4.0)
			var hit := mesh.intersect_segment(p + Vector3.UP * 0.4, p + Vector3.DOWN * 0.6)
			var spot := place * p
			var under: float = ground.call(spot.x, spot.z) - place.origin.y
			var high := maxf(under, hit.position.y) if not hit.is_empty() else under
			if last - high > 0.02:
				count += 1
			# From inside a wall the way up leads out through its top: that is no floor.
			var up := mesh.intersect_segment(p + Vector3.UP * 0.4, p + Vector3.UP * 30.0)
			last = -INF if not up.is_empty() and Vector3(up.normal).y > 0.0 else high
	return count
