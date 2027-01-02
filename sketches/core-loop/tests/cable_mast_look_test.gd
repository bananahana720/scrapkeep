extends SceneTree
# guards: src/world/hoop_fade.gd _fade_material_for _dress
# guards: src/world/contraptions.gd _build_cable_mast

# The masts of a cable are one model in every park. A row with "mast" has both of them in that paint; without it a mast
# is dressed as ever. Size, place and mesh are the same either way, and so is what they cost.
# Every cable on the Islands has masts of worn iron, like the winches beside them.
# What is fixed to the mast at a cable's end, its clamp, saddle and bell, thins as one with it and is whole with it.
# Plants: --plant-loose (nothing is fixed to the mast), --plant-forgotten (the row's field does nothing), --plant-everywhere (every cable gets it).

const T := preload("res://tests/support/t.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const ISLANDS := "res://src/world/park/park_islands.json"
const OWN_PAINTS := ["zip_enamel", "zip_metal"]

var t := T.new("cable_mast_look_test")


func _initialize() -> void:
	_run.call_deferred()


func _ground(x: float, z: float, _lift := 0.0) -> Vector3:
	return Vector3(x, 0.0, z)


func _run() -> void:
	var map = Gorge.new()
	var plain := {"kind": "cable", "id": "plain", "from": Vector3(0, 32, 0), "to": Vector3(0, 20, 80), "radius": 7.0, "floor": 30.0}
	var iron := plain.merged({"id": "iron", "from": Vector3(60, 32, 0), "to": Vector3(60, 20, 80)}, true)
	if not T.plant_active("--plant-forgotten"):
		iron["mast"] = "iron"
	if T.plant_active("--plant-everywhere"):
		plain["mast"] = "iron"
	map.contraptions = [plain, iron]
	var built = Contraptions.new()
	root.add_child(built)
	built.setup(map, _ground, 14.0, 26.0)
	var paint: Material = load(Contraptions.MAST_PAINTS["iron"])
	for end: String in ["_MastFrom", "_MastTo"]:
		var as_ever := built.find_child("plain" + end, true, false) as Node3D
		var dressed := built.find_child("iron" + end, true, false) as Node3D
		var old := _paints(as_ever)
		var new := _paints(dressed)
		t.check("%s: a row with masts of iron has them in that paint" % end, new.size() == 2 and new.all(func(m): return m == paint), str(new))
		t.check("%s: without the field each part keeps its own" % end, old.size() == 2 and old.map(func(m): return m.resource_name) == OWN_PAINTS, str(old))
		t.check("%s: same size, same place on the ground" % end, as_ever.basis.is_equal_approx(dressed.basis)
				and (dressed.position - as_ever.position).is_equal_approx(Vector3(60, 0, 0)), "%s, %s" % [as_ever.transform, dressed.transform])
		for mast: Node3D in [as_ever, dressed]:
			var parts := mast.find_children("*", "GeometryInstance3D", true, false) + [mast]
			t.check("%s: %s fades as the hoops do, and nothing else opens or hides it" % [end, mast.name], mast.has_node("PostFade")
					and not parts.any(func(part): return part.is_in_group(HordeCover.HULL_GROUP) or part.is_in_group(HordeCover.NearLens.STANDS)))
		var socket := (dressed.find_child("socket_cable", true, false) as Node3D).global_position
		t.check("%s: the same mesh, and the saddle where it was" % end, _meshes(as_ever) == _meshes(dressed)
				and (socket - (as_ever.find_child("socket_cable", true, false) as Node3D).global_position).is_equal_approx(Vector3(60, 0, 0)), str(socket))
	await _fittings(built)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(ISLANDS))["contraption_rows"].filter(func(row): return row["kind"] == "cable")
	var other := rows.filter(func(row): return row.get("mast", "") != "iron").map(func(row): return row["id"])
	t.check("every cable of the Islands stands on iron", rows.size() > 0 and other.is_empty(), "%d cables, not iron: %s" % [rows.size(), other])
	built.free()
	quit(t.verdict())


# The lens comes up to each mast's top, and goes far away again.
func _fittings(built: Node3D) -> void:
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	for id: String in ["plain", "iron"]:
		var mast := built.find_child(id + "_MastTo", true, false) as Node3D
		var top := (mast.find_child("socket_cable", true, false) as Node3D).global_position
		var parts := []
		for view: MeshInstance3D in built.find_children("*", "MeshInstance3D", true, false):
			if view.is_visible_in_tree() and (view.global_transform * view.get_aabb()).get_center().distance_to(top) < 2.0 and not mast.is_ancestor_of(view):
				parts.append(view)
		t.check("%s: a clamp, a saddle and a bell are at the mast's top" % id, parts.size() == 3, str(parts.map(func(view): return view.name)))
		var lies := mast.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var before := parts.map(func(view): return view.material_override)
		for row: Array in [["whole", 60.0], ["thin", 3.4], ["gone", 1.2], ["whole again", 60.0]]:
			lens.look_at_from_position(top + Vector3.BACK * row[1], top, Vector3.UP)
			for k in 2:
				await process_frame
			var seen: float = lies.get_instance_shader_parameter("hoop_alpha")
			var said := "mast %.2f, %s" % [seen, parts.map(func(view): return "%s %s" % [view.name, view.get_instance_shader_parameter("hoop_alpha")])]
			if T.plant_active("--plant-loose"):
				parts[0].set_instance_shader_parameter("hoop_alpha", 1.0)
			t.check("%s: its fittings are %s with the mast" % [id, row[0]], (seen < 1.0) == (row[1] < 10.0)
					and parts.all(func(view): return view.get_instance_shader_parameter("hoop_alpha") == seen), said)
			var kept := range(parts.size()).all(func(i): return parts[i].material_override == before[i])
			var can := parts.all(func(view): return view.material_override.render_priority > 0 and _can_thin(view.material_override))
			t.check("%s: they wear a paint that can thin only while it does, %s" % [id, row[0]], kept if seen == 1.0 else can)
	lens.free()


static func _can_thin(paint: Material) -> bool:
	return paint.shader.code.contains("ALPHA =") if paint is ShaderMaterial else paint.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and paint.albedo_color.a < 1.0


static func _paints(mast: Node3D) -> Array:
	var out := []
	for view: MeshInstance3D in mast.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			out.append(view.get_active_material(i))
	return out


static func _meshes(mast: Node3D) -> Array:
	return mast.find_children("*", "MeshInstance3D", true, false).map(func(view): return view.mesh)
