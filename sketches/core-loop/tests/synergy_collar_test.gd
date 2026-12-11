extends SceneTree

const Accretion := preload("res://src/build/accretion.gd")
const Synergies := preload("res://src/build/synergies.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("synergy_collar_test")
	var acc := Accretion.new()
	acc.setup()
	root.add_child(acc)
	var all := Synergies.all_rows().keys()
	var parts := ["spiral_wave", "cross_split"]
	acc.show_build(200.0, parts, all, 3)
	var max_radius := 0.0
	var min_radius := INF
	var total_span := 0.0
	var directions: Array[Vector3] = []
	for id in all:
		var badge := acc.find_child("Halo_" + id, true, false) as Node3D
		t.check("%s seats a live contact" % id, acc.halo_visible(id) and badge != null and badge.is_visible_in_tree())
		if badge == null:
			continue
		var points := PackedVector3Array()
		var center := Vector3.ZERO
		for child: MeshInstance3D in badge.find_children("*", "MeshInstance3D", true, false):
			var xf := acc.global_transform.affine_inverse() * child.global_transform
			for vertex in child.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var point: Vector3 = xf * vertex
				max_radius = maxf(max_radius, point.length())
				min_radius = minf(min_radius, point.length())
				center += point
				points.append(point)
		var axis := center.normalized()
		var arc := 0.0
		for pt in points:
			arc = maxf(arc, pt.angle_to(axis))
		t.check("%s leaves its neighbours clear" % id,
			not points.is_empty() and arc < PI / all.size() and arc > 0.04, "half angle %.3f" % arc)
		for other in directions:
			t.check("separate sockets %s" % id, other.angle_to(axis) >= TAU / all.size() - 0.005)
		directions.append(axis)
		total_span += arc * 2.0
	t.check("the full build leaves gaps between fittings", total_span <= TAU * 0.94, "%.3f radians" % total_span)
	t.check("contacts sit outside the shell and inside the rolling profile",
		min_radius >= 1.04 and max_radius <= 1.24, "fit %.3f to %.3f" % [min_radius, max_radius])
	var keep := "pack_relay"
	acc.show_build(20.0, [], [keep])
	t.check("a sole relay still has a visible seat", acc.halo_visible(keep)
		and all.filter(func(key): return acc.halo_visible(key)).size() == 1)
	acc.show_build(20.0, [], [])
	var orphan := []
	for part: MeshInstance3D in acc.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree() and part.mesh.resource_name.begins_with("CraftSynergy"):
			orphan.append(part.get_path())
	t.check("removing the last synergy clears the entire bearing", orphan.is_empty(), str(orphan))
	acc.free()
	quit(t.verdict())
