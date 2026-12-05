extends SceneTree

const ModelVariants := preload("res://src/presentation/model_variants.gd")
const EnemyCasting := preload("res://src/combat/enemy_casting.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Accretion := preload("res://src/build/accretion.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const T := preload("res://tests/support/t.gd")

const PAIRS := {
	"res://assets/models/world_one/enemy_chaser.glb": {"tris": 3400, "draws": 5},
	"res://assets/models/camp/camp_pet.glb": {"tris": 2000, "draws": 1},
	"res://assets/models/world_one/enemy_lobber.glb": {"tris": -1, "draws": -1},
	"res://assets/models/world_one/enemy_swatter.glb": {"tris": -1, "draws": -1},
	"res://assets/models/world_one/enemy_hooker.glb": {"tris": -1, "draws": -1},
	"res://assets/models/world_one/enemy_netcaster.glb": {"tris": -1, "draws": -1},
	"res://assets/models/world_one/enemy_boom_tender.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/gate_wheelhouse_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/gate_wheelhouse_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/gate_wheelhouse_a_lod2.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/mixer_wreck_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/mixer_wreck_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/mixer_wreck_a_lod2.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/survey_tent_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/survey_tent_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/survey_tent_a_lod2.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/compressor_cart_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/compressor_cart_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/dam/compressor_cart_a_lod2.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/skiff_on_blocks_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/skiff_on_blocks_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/skiff_on_blocks_a_lod2.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/boom_crane_wreck_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/boom_crane_wreck_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/boom_crane_wreck_a_lod2.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/sluice_shed_a.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/sluice_shed_a_lod1.glb": {"tris": -1, "draws": -1},
	"res://assets/models/park/props/flume/sluice_shed_a_lod2.glb": {"tris": -1, "draws": -1},
}

var _t := T.new("tripo_variants_test")


func _initialize() -> void:
	call_deferred("_run")


func _shape(node: Node) -> Dictionary:
	var names := {}
	var slots := {}
	var tris := 0
	var draws := 0
	for child in node.find_children("*", "", true, false):
		names[String(child.name)] = true
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var own := []
		for s in mi.mesh.get_surface_count():
			draws += 1
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx = arrays[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			var mat := mi.mesh.surface_get_material(s)
			own.append(mat.resource_name if mat != null else "")
		own.sort()
		slots[String(child.name)] = own
	return {"names": names, "slots": slots, "tris": tris, "draws": draws}


func _shape_of(path: String) -> Dictionary:
	var node := (load(path) as PackedScene).instantiate()
	var out := _shape(node)
	node.free()
	return out


func _to_root(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != root:
		if at is Node3D:
			xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf


func _mesh_tris(mesh: Mesh) -> int:
	var tris := 0
	if mesh == null:
		return -1
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx = arrays[Mesh.ARRAY_INDEX]
		tris += (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return tris


func _cast_tris(parts: Array) -> int:
	var tris := 0
	for part in parts:
		tris += _mesh_tris(part.mesh)
	return tris


func _check_accept(authored: String) -> void:
	var sibling := authored.get_basename() + "_tripo.glb"
	ModelVariants.set_rejected({sibling: "test"})
	_t.check("a rejected sibling stays out with the switch on", ModelVariants.path(authored) == authored)
	_t.check("a rejected part shape stays out with the switch on", ModelVariants.only(sibling) == "")
	ModelVariants.set_enabled(true, true)
	_t.check("--models=tripo-all loads a rejected sibling", ModelVariants.path(authored) == sibling)
	_t.check("--models=tripo-all loads a rejected part shape", ModelVariants.only(sibling) == sibling)
	ModelVariants.set_rejected()
	ModelVariants.set_enabled(true)
	_t.check("the real list is back after the test",
		ModelVariants._rejected == ModelVariants.REJECTED and ModelVariants.accepted(sibling) == (not ModelVariants.REJECTED.has(sibling)))
	var rows := 0
	var said := {}
	var dir := DirAccess.open("res://assets/registry.d")
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/registry.d/" + file))
		for row in data["assets"]:
			var path := String(row["path"])
			if not path.ends_with("_tripo.glb"):
				continue
			rows += 1
			_t.check("%s says whether it is accepted" % path.get_file(), row.has("accepted") and row["accepted"] is bool)
			if row.get("accepted") == false:
				said[path] = String(row.get("accepted_why", ""))
				_t.check("%s gives the reason it is rejected" % path.get_file(), said[path] != "")
	_t.check("%d Tripo rows read from the registry (at least 74)" % rows, rows >= 74)
	var listed: Array = ModelVariants.REJECTED.keys()
	var from_rows: Array = said.keys()
	listed.sort()
	from_rows.sort()
	_t.check("ModelVariants.REJECTED %s matches the rejected registry rows %s" % [listed, from_rows], listed == from_rows)


func _run() -> void:
	ModelVariants.set_enabled(false)
	for authored in PAIRS:
		_t.check("switch off keeps %s" % authored.get_file(), ModelVariants.path(authored) == authored)
	ModelVariants.set_enabled(true)
	_t.check("switch on keeps a model that has no sibling",
		ModelVariants.path("res://assets/models/camp/camp_bench.glb") == "res://assets/models/camp/camp_bench.glb")
	for authored in PAIRS:
		var alt := ModelVariants.path(authored)
		var sibling: String = authored.get_basename() + "_tripo.glb"
		if not ModelVariants.accepted(sibling):
			_t.check("switch on keeps the authored %s, its sibling is rejected" % authored.get_file(), alt == authored)
			alt = sibling
		else:
			_t.check("switch on picks %s" % alt.get_file(), alt == sibling)
		var a_scene := load(authored) as PackedScene
		var t_scene := load(alt) as PackedScene
		_t.check("%s and its sibling load" % authored.get_file(), a_scene != null and t_scene != null)
		if a_scene == null or t_scene == null:
			continue
		var a_node := a_scene.instantiate()
		var t_node := t_scene.instantiate()
		var a := _shape(a_node)
		var t := _shape(t_node)
		var missing := []
		for n in a.names:
			if not t.names.has(n):
				missing.append(n)
		_t.check("%s sibling keeps every node and socket name (missing %s)" % [authored.get_file(), missing], missing.is_empty())
		var slot_diff := []
		for n in a.slots:
			if t.slots.has(n) and t.slots[n] != a.slots[n]:
				slot_diff.append("%s %s vs %s" % [n, t.slots[n], a.slots[n]])
		_t.check("%s sibling keeps each part's material slots %s" % [authored.get_file(), slot_diff], slot_diff.is_empty())
		var cap: Dictionary = PAIRS[authored].duplicate()
		if cap.tris < 0:
			cap.tris = a.tris
		if cap.draws < 0:
			cap.draws = a.draws
		_t.check("%s sibling triangles %d <= %d (authored %d)" % [authored.get_file(), t.tris, cap.tris, a.tris], t.tris <= cap.tris)
		_t.check("%s sibling draws %d <= %d (authored %d)" % [authored.get_file(), t.draws, cap.draws, a.draws], t.draws <= cap.draws)
		a_node.free()
		t_node.free()
	_t.check("28 authored-sibling pairs checked (%d)" % PAIRS.size(), PAIRS.size() == 28)
	var tender := "res://assets/models/world_one/enemy_boom_tender.glb"
	_t.check("EnemyCasting.parts loads the boom tender sibling with the switch on",
		_cast_tris(EnemyCasting.parts(tender, "tripo_test", true)) == _shape_of(ModelVariants.path(tender)).tris)
	var shed := "res://assets/models/park/props/dam/gate_wheelhouse_a.glb"
	ParkProps.release_shared()
	_t.check("park_props loads the wheelhouse sibling with the switch on",
		_mesh_tris(ParkProps._mesh(shed)) == _shape_of(ModelVariants.path(shed)).tris)
	ParkProps.release_shared()
	_check_accept(tender)
	ModelVariants.set_enabled(false)
	_t.check("EnemyCasting.parts loads the authored boom tender with the switch off",
		_cast_tris(EnemyCasting.parts(tender, "tripo_test", true)) == _shape_of(tender).tris)
	_t.check("park_props loads the authored wheelhouse with the switch off", _mesh_tris(ParkProps._mesh(shed)) == _shape_of(shed).tris)
	ParkProps.release_shared()
	_check_parts()
	_check_pilots()
	await _check_head_outfits()
	_check_poi_props()
	_check_tells()
	_check_bodies()
	_check_stand_ins()
	quit(_t.verdict())


func _check_parts() -> void:
	var acc := Accretion.new()
	for id in ["slag_rounds", "focus_lens", "gatling_heart", "rime_heart", "sunforged_core", "horizon_optic", "tempest_core", "scrap_gravity",
			"magnet_spool", "storm_mast", "arc_coil", "long_barrel", "hot_rivets", "double_feed", "rime_rounds", "rivet_plating",
			"grounding_spike", "breaker_drive", "drop_weight", "relay_convergence", "galvanic_rounds", "tread_plating", "spark_tread", "ram_plow",
			"grip_tread", "long_spool", "spring_shims", "boost_coil", "slack_coil", "dash_vane", "frost_vane", "live_line",
			"winch_pawl", "riveted_shell", "cracked_plating", "thin_pickings", "load_dividend", "vent_baffle", "bladestorm_rotor", "spiral_wave",
			"runner_overclock", "pylon_capacitor", "spare_cell", "chain_arc", "cross_split", "loose_trigger"]:
		ModelVariants.set_enabled(true, true)
		var piece: Node3D = acc._piece(id)
		var own := piece.get_node_or_null("Own") as MeshInstance3D
		_t.check("%s shows its own shape with the switch on" % id, own != null and own.material_override != null)
		ModelVariants.set_enabled(false)
		var plain_piece: Node3D = acc._piece(id)
		ModelVariants.set_enabled(true)
		var feet := func(node: Node3D) -> Array:
			var out := []
			for child in node.get_children():
				if String(child.name).begins_with("Foot_"):
					out.append(String(child.name))
			return out
		_t.check("%s stands on the same tier foot as its primitive (%s)" % [id, feet.call(piece)], feet.call(piece) == feet.call(plain_piece))
		var rarity_mat := own.material_override as StandardMaterial3D if own != null else null
		var want: Color = Accretion.RARITY_COLORS.get(Accretion.ItemGen.resolve_rarity(Accretion.Parts.def(id).rarity), Color.BLACK)
		_t.check("%s shape wears its rarity colour" % id, rarity_mat != null and rarity_mat.albedo_color.is_equal_approx(want))
		plain_piece.free()
		if own != null:
			var box := own.mesh.get_aabb()
			_t.check("%s shape is at most 1,000 triangles (%d)" % [id, _mesh_tris(own.mesh)], _mesh_tris(own.mesh) <= 1000)
			_t.check("%s shape stands on the origin inside the part box (%s)" % [id, box.size],
				box.position.y > -0.01 and box.end.y <= 0.66 and maxf(box.size.x, box.size.z) <= 0.61)
			_t.check("%s shape is one draw" % id, own.mesh.get_surface_count() == 1)
		piece.free()
		ModelVariants.set_enabled(false)
		piece = acc._piece(id)
		_t.check("%s draws its family primitive with the switch off" % id, piece.get_node_or_null("Own") == null and piece.get_child_count() > 0)
		piece.free()
	ModelVariants.set_enabled(true)
	var plain: Node3D = acc._piece("admirals_crest")
	_t.check("a part with no Tripo file keeps its family primitive with the switch on", plain.get_node_or_null("Own") == null and plain.get_child_count() > 0)
	plain.free()
	ModelVariants.set_enabled(false)
	acc.free()


const PILOT_SIBLINGS := [
	"res://assets/models/pilot_rivet_anim.glb",
	"res://assets/models/pilot_sable_anim.glb",
	"res://assets/models/pilot_kest_anim.glb",
	"res://assets/models/pilot_tarn_anim.glb",
	"res://assets/models/pilot_tally_anim.glb",
	"res://assets/models/pilot_cannon_anim.glb",
]


func _check_pilots() -> void:
	_t.check("six pilot siblings (%d)" % PILOT_SIBLINGS.size(), PILOT_SIBLINGS.size() == 6)
	for authored in PILOT_SIBLINGS:
		var stem := String(authored).get_file()
		ModelVariants.set_enabled(false)
		_t.check("switch off keeps %s" % stem, ModelVariants.path(authored) == authored)
		ModelVariants.set_enabled(true, true)
		var alt := ModelVariants.path(authored)
		_t.check("switch on swaps %s for its sibling" % stem, alt != authored)
		var old := (load(authored) as PackedScene).instantiate()
		var new := (load(alt) as PackedScene).instantiate()
		var bones := func(root: Node) -> Array:
			var sk := root.find_children("*", "Skeleton3D", true, false)
			var out := []
			if not sk.is_empty():
				for i in (sk[0] as Skeleton3D).get_bone_count():
					out.append((sk[0] as Skeleton3D).get_bone_name(i))
			out.sort()
			return out
		var clips := func(root: Node) -> Array:
			var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
			var out := Array(ap.get_animation_list()) if ap != null else []
			out.sort()
			return out
		var new_bones: Array = bones.call(new)
		_t.check("%s sibling keeps the 25 bones (%d)" % [stem, new_bones.size()], new_bones.size() == 25 and new_bones == bones.call(old))
		var new_clips: Array = clips.call(new)
		_t.check("%s sibling keeps every clip (%d)" % [stem, new_clips.size()], not new_clips.is_empty() and new_clips == clips.call(old))
		var skinned := []
		var authored_names := []
		for mi in old.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).skin != null:
				authored_names.append(String(mi.name))
		var strangers := []
		var tris := 0
		var draws_ok := true
		var box := AABB()
		for mi in new.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).skin == null:
				continue
			var part: Mesh = (mi as MeshInstance3D).mesh
			if not authored_names.has(String(mi.name)):
				strangers.append(String(mi.name))
			tris += _mesh_tris(part)
			draws_ok = draws_ok and part.get_surface_count() == 1
			box = part.get_aabb() if skinned.is_empty() else box.merge(part.get_aabb())
			skinned.append(mi)
		var body := new.find_child("Pilot", true, false) as MeshInstance3D
		_t.check("%s sibling has a skinned Pilot mesh and no skinned mesh the authored model lacks (%s)" % [stem, strangers], body != null and skinned.has(body) and strangers.is_empty())
		if body != null:
			_t.check("%s sibling is at most 10,000 triangles (%d)" % [stem, tris], tris <= 10000)
			_t.check("%s sibling is one draw a mesh (%d)" % [stem, skinned.size()], draws_ok)
			var slot := body.mesh.surface_get_material(0)
			_t.check("%s sibling wears the pilot material slot (%s)" % [stem, slot.resource_name if slot != null else "none"], slot != null and slot.resource_name == "pilot")
			_t.check("%s sibling rests inside the cockpit limits (%s to %s)" % [stem, box.position, box.end],
				box.end.y <= 0.575 and box.position.y >= -0.595 and maxf(absf(box.position.x), absf(box.end.x)) <= 0.435 and box.position.z >= -0.585)
		old.free()
		new.free()
	ModelVariants.set_enabled(false)


const HEAD_OUTFITS := [
	{"pilot": "tarn", "outfit": "res://assets/cosmetics/outfits/outfit_tarn_steady_cap.glb", "mesh": "SteadyCap*", "fit": true},
	{"pilot": "tally", "outfit": "res://assets/cosmetics/outfits/outfit_tally_eyeshade.glb", "mesh": "Eyeshade*", "fit": true},
	{"pilot": "rivet", "outfit": "res://assets/cosmetics/outfits/outfit_rivet_hood.glb", "mesh": "HoodShell*", "fit": false},
]


func _check_head_outfits() -> void:
	for row in HEAD_OUTFITS:
		var boxes := {}
		var scale := 1.0
		for suffix in ["", "_tripo"]:
			var rig := (load("res://assets/models/pilot_%s_anim%s.glb" % [row.pilot, suffix]) as PackedScene).instantiate() as Node3D
			root.add_child(rig)
			var hero := HeroAssets.new()
			var mounts := hero.fit_outfit_scene(rig, row.outfit, {})
			await process_frame
			var worn := mounts[0].find_child(row.mesh, true, false) as MeshInstance3D if not mounts.is_empty() else null
			_t.check("%s%s wears its head outfit" % [row.pilot, suffix], worn != null)
			if worn != null:
				boxes[suffix] = worn.global_transform * worn.get_aabb()
			var mark := rig.find_child("MountFit_head", true, false) as Node3D
			if suffix == "_tripo":
				_t.check("%s sibling %s MountFit_head node" % [row.pilot, "carries a" if row.fit else "has no"], (mark != null) == bool(row.fit))
				if mark != null:
					var sizes := mark.transform.basis.get_scale()
					scale = sizes.y
					_t.check("%s sibling's MountFit_head node is one size on every axis (%s)" % [row.pilot, sizes], absf(sizes.x - sizes.y) < 0.005 * sizes.y and absf(sizes.z - sizes.y) < 0.005 * sizes.y)
				var cap := rig.find_child("Cap", true, false) as MeshInstance3D
				if row.pilot == "tarn":
					_t.check("the Steady Cap hides the sibling's modelled Cap", cap != null and cap.layers == 0)
					if cap != null and worn != null:
						var under: AABB = cap.global_transform * cap.get_aabb()
						var over: AABB = boxes[suffix]
						_t.check("the Steady Cap covers where the modelled Cap sat (cap %s, steady %s)" % [under, over],
							over.grow(0.01).encloses(AABB(Vector3(under.position.x, over.position.y, under.position.z), Vector3(under.size.x, 0.0, under.size.z))))
						_t.check("the Steady Cap's crown sits at the modelled Cap's crown, neither sunk nor floating (cap top %.3f, steady top %.3f)" % [under.end.y, over.end.y],
							over.end.y > under.end.y - 0.01 and over.end.y < under.end.y + 0.03)
				if row.pilot == "tally" and worn != null:
					var skin := rig.find_child("Pilot", true, false) as MeshInstance3D
					var body: AABB = skin.global_transform * skin.get_aabb()
					var shade: AABB = boxes[suffix]
					_t.check("the Eyeshade's brim reaches the front of the sibling's head, above the glasses (front %.3f, body front %.3f, height %.3f)" % [shade.position.z, body.position.z, shade.position.y],
						shade.position.z < body.position.z + 0.14 and shade.position.y > 0.3)
			hero.remove_outfit(rig)
			rig.queue_free()
			hero.free()
		if boxes.size() == 2:
			var ratio: float = (boxes["_tripo"] as AABB).size.x / (boxes[""] as AABB).size.x
			if row.fit:
				_t.check("%s's head outfit grows by the node's size (%.2f, node %.2f)" % [row.pilot, ratio, scale], scale > 1.05 and absf(ratio - scale) < 0.05 * scale)
			else:
				_t.check("%s's head outfit mounts as on the authored pilot" % row.pilot, (boxes["_tripo"] as AABB).is_equal_approx(boxes[""]))


const TELLS := [
	["res://assets/models/world_one/enemy_lobber.glb", "LobberBulb"],
	["res://assets/models/world_one/enemy_swatter.glb", "SwatterPaddle"],
	["res://assets/models/world_one/enemy_hooker.glb", "HookerHarpoonMesh"],
	["res://assets/models/world_one/enemy_chaser.glb", "ChaserFin"],
]


func _part_reach(path: String, part: String) -> float:
	var scene := load(path) as PackedScene
	if scene == null:
		return -1.0
	var node := scene.instantiate()
	var mi := node.find_child(part, true, false) as MeshInstance3D
	var reach := -1.0
	if mi != null:
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				reach = maxf(reach, v.length())
	node.free()
	return reach


func _check_tells() -> void:
	for row in TELLS:
		var authored := _part_reach(row[0], row[1])
		var sibling := _part_reach((row[0] as String).replace(".glb", "_tripo.glb"), row[1])
		_t.check("%s on the sibling reaches as far as the authored one (%.3f, authored %.3f)" % [row[1], sibling, authored], authored > 0.0 and sibling >= 0.98 * authored)


const BODIES := [
	["res://assets/models/world_one/enemy_swatter.glb", "SwatterBody"],
	["res://assets/models/world_one/enemy_hooker.glb", "HookerBody"],
	["res://assets/models/world_one/enemy_netcaster.glb", "NetcasterBody"],
]


func _part_brightness(path: String, part: String) -> float:
	var scene := load(path) as PackedScene
	if scene == null:
		return -1.0
	var node := scene.instantiate()
	var mi := node.find_child(part, true, false) as MeshInstance3D
	var total := 0.0
	var area := 0.0
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			var base := mat.albedo_color if mat != null else Color.WHITE
			if cols.size() != verts.size():
				node.free()
				return -1.0
			var count := index.size() if not index.is_empty() else verts.size()
			for t in range(0, count - 2, 3):
				var ids := [t, t + 1, t + 2] if index.is_empty() else [index[t], index[t + 1], index[t + 2]]
				var a := 0.5 * (verts[ids[1]] - verts[ids[0]]).cross(verts[ids[2]] - verts[ids[0]]).length()
				var c := base.srgb_to_linear()
				c = c * ((cols[ids[0]] + cols[ids[1]] + cols[ids[2]]) / 3.0)
				c = c.linear_to_srgb()
				total += a * (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
				area += a
	node.free()
	return total / area if area > 0.0 else -1.0


const SEEN_FLOOR := 0.65


func _part_seen(path: String, part: String) -> float:
	var scene := load(path) as PackedScene
	if scene == null:
		return -1.0
	var node := scene.instantiate()
	var mi := node.find_child(part, true, false) as MeshInstance3D
	var worst := -1.0
	if mi != null and mi.mesh != null:
		var to_root := _to_root(mi, node)
		for side in 4:
			var to_cam := Vector3(0.0, sin(deg_to_rad(25.0)), cos(deg_to_rad(25.0))).rotated(Vector3.UP, side * PI / 2.0)
			var to_light := (to_cam + Vector3(0.0, 0.8, 0.0)).normalized()
			var seen := 0.0
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
				var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
				var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				var base := (mat.albedo_color if mat != null else Color.WHITE).srgb_to_linear()
				if cols.size() != verts.size() or normals.size() != verts.size():
					node.free()
					return -1.0
				var count := index.size() if not index.is_empty() else verts.size()
				for t in range(0, count - 2, 3):
					var ids := [t, t + 1, t + 2] if index.is_empty() else [index[t], index[t + 1], index[t + 2]]
					var a := 0.5 * (to_root.basis * (verts[ids[1]] - verts[ids[0]])).cross(to_root.basis * (verts[ids[2]] - verts[ids[0]])).length()
					var n := (to_root.basis * (normals[ids[0]] + normals[ids[1]] + normals[ids[2]])).normalized()
					var facing := n.dot(to_cam)
					if facing <= 0.0:
						continue
					var c := (base * ((cols[ids[0]] + cols[ids[1]] + cols[ids[2]]) / 3.0)).linear_to_srgb()
					seen += a * facing * (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * (0.35 + 0.65 * maxf(0.0, n.dot(to_light)))
			worst = seen if worst < 0.0 else minf(worst, seen)
	node.free()
	return worst


func _check_bodies() -> void:
	_t.check("3 crew bodies checked for brightness (%d)" % BODIES.size(), BODIES.size() == 3)
	for row in BODIES:
		var twin := (row[0] as String).replace(".glb", "_tripo.glb")
		var authored := _part_brightness(row[0], row[1])
		var sibling := _part_brightness(twin, row[1])
		_t.check("%s on the sibling is as bright as the authored one (%.3f, authored %.3f)" % [row[1], sibling, authored], authored > 0.0 and sibling >= 0.95 * authored)
		var seen_authored := _part_seen(row[0], row[1])
		var seen := _part_seen(twin, row[1])
		_t.check("%s on the sibling sends the chase camera at least %.2f of the authored body's light from its worst side (%.2f, authored %.2f)" % [row[1], SEEN_FLOOR, seen, seen_authored],
			seen_authored > 0.0 and seen >= SEEN_FLOOR * seen_authored)
		var lit_authored := _part_bake(row[0], row[1])
		var lit := _part_bake(twin, row[1])
		_t.check("%s on the sibling is no deeper in baked shadow than the authored one (worst surface %.2f out of shadow, authored %.2f)" % [row[1], lit, lit_authored],
			lit_authored > 0.0 and lit >= 0.8 * lit_authored)


func _part_bake(path: String, part: String) -> float:
	var scene := load(path) as PackedScene
	if scene == null:
		return -1.0
	var node := scene.instantiate()
	var mi := node.find_child(part, true, false) as MeshInstance3D
	var worst := -1.0
	if mi != null and mi.mesh != null:
		worst = 1.0
		for s in mi.mesh.get_surface_count():
			var uv2 = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV2]
			if uv2 == null or (uv2 as PackedVector2Array).is_empty():
				continue
			var sum := 0.0
			for uv in (uv2 as PackedVector2Array):
				sum += uv.x
			worst = minf(worst, sum / (uv2 as PackedVector2Array).size())
	node.free()
	return worst


func _check_stand_ins() -> void:
	var flume := ParkProps.load_json("res://assets/models/park/props/flume/manifest.json")
	var dam := ParkProps.load_json("res://assets/models/park/props/dam/manifest.json")
	var shed_a: Array = flume["kinds"]["sluice_shed"]["variants"]["a"]["lod"]
	var shed_b: Array = flume["kinds"]["sluice_shed"]["variants"]["b"]["lod"]
	var tent_b: Array = dam["kinds"]["survey_tent"]["variants"]["b"]["lod"]
	ModelVariants.set_rejected({})
	ModelVariants.set_enabled(false)
	_t.check("switch off: a variant b sluice shed draws its own model", ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": "b"}) == shed_b)
	ParkProps.release_shared()
	var authored_tris := _mesh_tris(ParkProps._mesh(ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": "b"})[0]))
	ModelVariants.set_enabled(true)
	ParkProps.release_shared()
	for v in ["a", "b", "c"]:
		var lods: Array = ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": v})
		_t.check("switch on: a variant %s sluice shed draws variant a's models" % v, lods == shed_a)
		var tris := _mesh_tris(ParkProps._mesh(lods[0]))
		_t.check("switch on: the variant %s sluice shed's mesh is the generated one (%d triangles, authored b %d)" % [v, tris, authored_tris],
			tris == _shape_of(ModelVariants.path(shed_a[0])).tris and (v == "a" or tris != authored_tris))
	_t.check("switch on: the low survey tent b keeps its own model, variant a is too tall to stand in", ParkProps._lod_paths(dam, {"kind": "survey_tent", "v": "b"}) == tent_b)
	ModelVariants.set_rejected({ModelVariants.path(shed_a[0]): "test"})
	_t.check("a rejected sibling does not stand in for its sisters", ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": "b"}) == shed_b)
	ModelVariants.set_rejected({ModelVariants.path(shed_a[2]): "test"})
	_t.check("a sister with one far detail level rejected does not stand in",
		ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": "b"}) == shed_b and ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": "a"}) == shed_a)
	ModelVariants.set_rejected({})
	_t.check("the kept answer is dropped when the rejected list changes back", ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": "b"}) == shed_a)
	var wide := {"a": {"lod": shed_a, "radius": 6.0, "height": 5.0}, "b": {"lod": shed_b, "radius": 5.0, "height": 5.0}}
	_t.check("a sister 1.2 times as wide does not stand in", ParkProps._find_stand_in(wide, "b") == shed_b)
	wide["a"]["radius"] = 5.25
	_t.check("a sister 1.05 times as wide stands in", ParkProps._find_stand_in(wide, "b") == shed_a)
	ModelVariants.set_rejected()
	var shed_rejected := false
	for lod in shed_a:
		shed_rejected = shed_rejected or not ModelVariants.accepted(String(lod).get_basename() + ModelVariants.SUFFIX + ".glb")
	if shed_rejected:
		var kept := true
		for v in ["a", "b", "c"]:
			kept = kept and ParkProps._lod_paths(flume, {"kind": "sluice_shed", "v": v}) == flume["kinds"]["sluice_shed"]["variants"][v]["lod"]
		_t.check("with the shipped rejected list, no sluice shed variant draws another variant's model", kept)
	ParkProps.release_shared()
	ModelVariants.set_enabled(false)


const POI_PROPS := [
	["poi_tally_stand", 4.0, 3.0, true],
	["poi_yard_gate", 4.0, 8.0, true],
	["poi_camp_tally_post", 2.5, 1.2, true],
	["poi_fence_panel", 2.5, 6.2, false],
	["poi_survey_stake", 3.16, 0.88, false],
	["poi_weighbridge_gantry", 7.0, 12.0, true],
	["poi_ring_flag", 2.0, 1.27, false],
	["poi_siren_mast", 6.0, 2.66, false],
	["poi_furnace_stacks", 60.2, 46.6, false],
	["poi_tagged_crate", 1.2, 1.27, false],
	["poi_tagged_crate_piece_a", 0.8, 0.71, false, true],
	["poi_tagged_crate_piece_b", 0.66, 0.94, false, true],
	["poi_tagged_crate_piece_c", 0.1, 0.96, false, true],
	["poi_tagged_crate_piece_d", 0.52, 0.46, false, true],
	["poi_req_locker", 2.5, 3.0, false],
	["poi_req_locker_door", 1.8, 2.56, false],
	["poi_tag_rack", 3.03, 3.0, false],
	["poi_tag_rack_leaning", 3.66, 4.57, false],
	["poi_scooter_shed", 3.0, 4.0, false],
	["poi_scooter", 1.05, 1.61, false],
	["poi_parade_crew_cheer", 1.4, 1.26, false],
	["poi_parade_crew_standard", 1.4, 1.14, false],
]


func _check_poi_props() -> void:
	for row in POI_PROPS:
		var tris := []
		for suffix in (["", "_lod1", "_lod2"] if row[3] else [""]):
			var scene := load("res://assets/models/world_one/%s%s.glb" % [row[0], suffix]) as PackedScene
			_t.check("%s%s loads" % [row[0], suffix], scene != null)
			if scene == null:
				continue
			var node := scene.instantiate()
			var meshes := node.find_children("*", "MeshInstance3D", true, false)
			_t.check("%s%s is one mesh and one draw" % [row[0], suffix], meshes.size() == 1 and (meshes[0] as MeshInstance3D).mesh.get_surface_count() == 1)
			if meshes.size() == 1:
				var mi := meshes[0] as MeshInstance3D
				var arrays := mi.mesh.surface_get_arrays(0)
				_t.check("%s%s carries vertex colours" % [row[0], suffix], arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0)
				_t.check("%s%s ships no texture coordinates" % [row[0], suffix], arrays[Mesh.ARRAY_TEX_UV] == null)
				var box: AABB = _to_root(mi, node) * mi.mesh.get_aabb()
				tris.append(_mesh_tris(mi.mesh))
				if suffix == "":
					var mid := box.get_center()
					if row.size() > 4 and row[4]:
						_t.check("%s turns about its centre (%.3f from its origin)" % [row[0], mid.length()], mid.length() < 0.1 and absf(mid.y) < 0.04)
					else:
						_t.check("%s stands on its origin (base %.3f, centre %.3f, %.3f)" % [row[0], box.position.y, mid.x, mid.z], absf(box.position.y) < 0.02 and (not row[3] or (absf(mid.x) < 0.05 and absf(mid.z) < 0.05)))
					_t.check("%s is the planned size (%.2f tall, %.2f across)" % [row[0], box.size.y, maxf(box.size.x, box.size.z)],
						absf(box.size.y - row[1]) < 0.1 and absf(maxf(box.size.x, box.size.z) - row[2]) < 0.1)
			node.free()
		if row[3] and tris.size() == 3:
			_t.check("%s LOD files step down (%s)" % [row[0], tris], tris[0] > tris[1] and tris[1] > tris[2])

