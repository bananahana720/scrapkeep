extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const HeroFx := preload("res://src/presentation/hero_fx.gd")
const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const SpecialRig := preload("res://src/presentation/special_rig.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const ActiveRack := preload("res://src/combat/actives/active_rack.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")
const GlassLance := preload("res://src/combat/actives/glass_lance.gd")
const LiftPulse := preload("res://src/combat/actives/lift_pulse.gd")
const MagnetSling := preload("res://src/combat/actives/magnet_sling.gd")
const QuakeKnock := preload("res://src/combat/actives/quake_knock.gd")
const ScrapRockets := preload("res://src/combat/actives/scrap_rockets.gd")
const SiloBattery := preload("res://src/combat/actives/silo_battery.gd")
const SlagMortar := preload("res://src/combat/actives/slag_mortar.gd")
const ElementField := preload("res://src/build/element_field.gd")
const Consumables := preload("res://src/build/consumables.gd")

var _t := T.new("tom2_pilots_abilities_3d_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_all_seven_pilot_hero_fx()
	_test_greybox_elimination_and_trap()
	_test_hitbox_and_balance_invariance()
	_test_pilot_antics_and_resets()
	var capture_dir := OS.get_environment("TOM2_CAPTURE_DIR")
	if capture_dir != "":
		await _capture_showcase(capture_dir)
	_reset_all_statics()
	quit(_t.verdict())


static func _is_raw_greybox(mesh: Mesh) -> bool:
	return mesh is BoxMesh or mesh is SphereMesh or mesh is PrismMesh or mesh is CylinderMesh


func _test_all_seven_pilot_hero_fx() -> void:
	var hfx := HeroFx.new()
	root.add_child(hfx)
	hfx.setup()
	_t.eq("HeroFx exposes all 7 pilot signatures", HeroFx.PILOT_SIGNATURES.size(), 7)

	# 1. Rivet
	hfx.add_rivet_hot_tracer(Vector3(-4, 1, 0), Vector3(0, 1, -4), Vector3(4, 1, -2))
	# 2. Sable
	hfx.set_sable_pylon_ring(Vector3(0, 0, 0), 4.5, true, true)
	# 3. Kest
	hfx.set_kest_fuse_trace({
		"wall_traces": [{"from": Vector3(-2, 0.5, -2), "to": Vector3(2, 0.5, -2)}],
		"weak_points": [{"at": Vector3(0, 1.2, -3), "radius": 0.6}],
		"destructible_seams": [],
	})
	# 4. Tarn
	hfx.add_tarn_claw_slash(Vector3(-3, 0, 2), Vector3(3, 0, 2), 2.2, true)
	hfx.add_tarn_guard_arc(Vector3(0, 0, 2), Vector3.FORWARD, 1.9)
	# 5. Tally
	hfx.add_tally_ledger_lock(Vector3(4, 0, 0), 2.0, true, [Vector3(6, 0, -2)])
	# 6. Remembered Cannon
	hfx.add_cannon_breech_blast(Vector3(-4, 0, -3), Vector3.FORWARD, 6.0, true)
	# 7. Patch
	hfx.add_patch_splice_filament(Vector3(-2, 0.5, 4), Vector3(3, 0.5, 4), true)

	hfx._process(0.016)
	var snap := hfx.snapshot()
	_t.eq("Rivet hot tracer active", int(snap["tracers"]), 1)
	_t.check("Sable pylon ring active", not (snap["pylon_ring"] as Dictionary).is_empty())
	_t.eq("Kest fuse trace walls active", int(snap["kest_trace_walls"]), 1)
	_t.eq("Tarn claw slashes active", int(snap["tarn_slashes"]), 2)
	_t.eq("Tally ledger lock active", int(snap["tally_locks"]), 1)
	_t.eq("Remembered Cannon breech blast active", int(snap["cannon_blasts"]), 1)
	_t.eq("Patch splice filament active", int(snap["patch_filaments"]), 1)

	# Reduced motion mode runs cleanly without error.
	hfx.reduced_motion = true
	hfx._process(0.016)
	hfx.reduced_motion = false

	hfx.clear()
	var cleared := hfx.snapshot()
	_t.check("HeroFx.clear() resets all 7 pilot channels",
		int(cleared["tracers"]) == 0 and (cleared["pylon_ring"] as Dictionary).is_empty()
		and int(cleared["kest_trace_walls"]) == 0 and int(cleared["tarn_slashes"]) == 0
		and int(cleared["tally_locks"]) == 0 and int(cleared["cannon_blasts"]) == 0
		and int(cleared["patch_filaments"]) == 0)

	# Confirm HeroFx never uses HAZARD in code.
	var src := FileAccess.get_file_as_string("res://src/presentation/hero_fx.gd")
	var has_hazard := false
	for line in src.split("\n"):
		if not line.strip_edges().begins_with("#") and line.find("HAZARD") != -1:
			has_hazard = true
	_t.eq("HeroFx contains zero HAZARD references", has_hazard, false)
	hfx.free()


func _test_greybox_elimination_and_trap() -> void:
	# Planted greybox trap: raw primitives MUST be caught by our detector.
	var planted_box := BoxMesh.new()
	var planted_sphere := SphereMesh.new()
	var planted_prism := PrismMesh.new()
	var planted_cyl := CylinderMesh.new()
	_t.check("Planted greybox trap catches raw BoxMesh", _is_raw_greybox(planted_box))
	_t.check("Planted greybox trap catches raw SphereMesh", _is_raw_greybox(planted_sphere))
	_t.check("Planted greybox trap catches raw PrismMesh", _is_raw_greybox(planted_prism))
	_t.check("Planted greybox trap catches raw CylinderMesh", _is_raw_greybox(planted_cyl))

	var meshes := {
		"orbital_rotor_drone": OrbitalSatellites.build_rotor_drone_mesh(),
		"sticky_satchel_full": Sticky.build_satchel_puck_mesh(false),
		"sticky_satchel_mini": Sticky.build_satchel_puck_mesh(true),
		"sticky_led_collar": Sticky.build_led_collar_mesh(false),
		"active_drop_pod": ActiveRack.build_drop_pod_mesh(),
		"element_rime_crystal": ElementField.build_rime_crystal_mesh(),
		"element_frost_cluster": ElementField.build_frost_cluster_mesh(),
		"element_rime_slab": ElementField.build_rime_slab_mesh(3.0, 0.3),
		"element_arc_zone": ElementField.build_arc_zone_mesh(4.0),
		"element_steam_vent": ElementField.build_steam_vent_mesh(4.0),
		"consumable_canister": Consumables.build_canister_mesh(Palette.AMBER),
		"active_glass_lance": GlassLance.build_lance_mesh(),
		"active_lift_pulse": LiftPulse.build_shock_fan_mesh(deg_to_rad(35.0)),
		"active_magnet_buoy": MagnetSling.build_buoy_mesh(),
		"active_quake_ring": QuakeKnock.build_shock_ring_mesh(7.0),
		"active_scrap_rocket": ScrapRockets.build_rocket_mesh(),
		"active_silo_shell": SiloBattery.build_shell_mesh(),
		"active_slag_pool": SlagMortar.build_slag_pool_mesh(4.8),
	}
	for label in meshes:
		var m: Mesh = meshes[label]
		_t.check(label + " is authored ArrayMesh (not raw greybox)",
			m is ArrayMesh and not _is_raw_greybox(m) and m.get_surface_count() > 0)

	# Consumables fallback uses strapped field canister, never BoxMesh.
	var fallback := Consumables.instantiate_model("res://assets/models/consumables/missing_for_test.glb", Palette.AMBER)
	var fallback_mi := fallback.find_child("FieldCanister", true, false) as MeshInstance3D
	_t.check("Consumables fallback builds FieldCanister ArrayMesh",
		fallback_mi != null and fallback_mi.mesh is ArrayMesh and not _is_raw_greybox(fallback_mi.mesh))
	fallback.free()

	# Sticky charge creates clamped satchel puck + LedCollar child.
	var sticky := Sticky.new()
	root.add_child(sticky)
	var c := sticky.drop(Vector3.ZERO, 20.0, 3.5, 2.0, 0.0)
	var cnode: MeshInstance3D = c["node"] as MeshInstance3D
	var collar := cnode.find_child("LedCollar", true, false) as MeshInstance3D
	_t.check("Sticky drop builds satchel puck + LedCollar child",
		cnode != null and not _is_raw_greybox(cnode.mesh) and collar != null and collar.mesh is ArrayMesh)
	sticky.clear()
	sticky.free()

	# Source audit: zero raw BoxMesh/SphereMesh/PrismMesh/CylinderMesh in target scripts.
	var audited := [
		"res://src/combat/orbital_satellites.gd",
		"res://src/combat/sticky.gd",
		"res://src/combat/actives/active_rack.gd",
		"res://src/build/element_field.gd",
		"res://src/build/consumables.gd",
	]
	var raw_hits: Array = []
	for path in audited:
		var txt := FileAccess.get_file_as_string(path)
		for token in ["BoxMesh.new", "SphereMesh.new", "PrismMesh.new", "CylinderMesh.new"]:
			if txt.find(token) != -1:
				raw_hits.append(path + ":" + token)
	_t.eq("Zero raw primitive constructors in upgraded scripts", raw_hits, [])


func _test_hitbox_and_balance_invariance() -> void:
	_t.near("Orbital hit radius unchanged", OrbitalSatellites.ORBIT_HIT_RADIUS, 0.95, 0.001)
	_t.near("Orbital base damage unchanged", OrbitalSatellites.ORBIT_BASE_DAMAGE, 11.0, 0.001)
	_t.near("Sticky contact reach unchanged", Sticky.CONTACT_REACH, 0.6, 0.001)
	_t.near("CuttingTorch width unchanged", CuttingTorch.WIDTH, 0.9, 0.001)
	_t.near("CuttingTorch reach unchanged", CuttingTorch.REACH, 14.0, 0.001)
	_t.near("GlassLance half_width unchanged", GlassLance.HALF_WIDTH, 0.9, 0.001)
	_t.near("LiftPulse range unchanged", LiftPulse.RANGE, 10.0, 0.001)
	_t.near("MagnetSling radius unchanged", MagnetSling.RADIUS, 8.0, 0.001)
	_t.near("QuakeKnock radius unchanged", QuakeKnock.RADIUS, 7.0, 0.001)
	_t.near("ScrapRockets blast radius unchanged", ScrapRockets.BLAST_RADIUS, 3.0, 0.001)
	_t.near("SiloBattery radius unchanged", SiloBattery.RADIUS, 3.0, 0.001)
	_t.near("SlagMortar radius unchanged", SlagMortar.RADIUS, 4.8, 0.001)

	# Visual mesh bounds locked honestly to hitbox radii.
	var slab_aabb := ElementField.build_rime_slab_mesh(3.0, 0.3).get_aabb()
	_t.near("Rime slab visual radius matches 3.0m hitbox", slab_aabb.size.x * 0.5, 3.0, 0.08)
	var slag_aabb := SlagMortar.build_slag_pool_mesh(4.8).get_aabb()
	_t.near("Slag mortar pool visual radius matches 4.8m hitbox", slag_aabb.size.x * 0.5, 4.8, 0.08)
	var quake_aabb := QuakeKnock.build_shock_ring_mesh(7.0).get_aabb()
	_t.near("Quake shock ring visual radius matches 7.0m hitbox", quake_aabb.size.x * 0.5, 7.0, 0.08)
	var drone_aabb := OrbitalSatellites.build_rotor_drone_mesh().get_aabb()
	_t.check("Rotor drone visual extent fits inside ORBIT_HIT_RADIUS",
		maxf(drone_aabb.size.x, drone_aabb.size.z) * 0.5 <= OrbitalSatellites.ORBIT_HIT_RADIUS)


func _test_pilot_antics_and_resets() -> void:
	for id in PilotAntics.MOVES:
		var start := PilotAntics.pose_at(id, 0.0)
		var end_p := PilotAntics.pose_at(id, 0.999)
		_t.check(id + " antic starts and ends at SEAT",
			(start.at as Vector3).distance_to(PilotAntics.SEAT) < 0.05
			and (end_p.at as Vector3).distance_to(PilotAntics.SEAT) < 0.1)
	PilotAntics.reduced_motion = true
	var calm_pose := PilotAntics.pose_at("tarn", 0.4)
	_t.eq("PilotAntics reduced_motion zeroes shake", calm_pose.shake, Vector3.ZERO)
	PilotAntics.reset_for_tests()
	_t.eq("PilotAntics.reset_for_tests clears reduced_motion", PilotAntics.reduced_motion, false)


func _reset_all_statics() -> void:
	HeroFx.reset_for_tests()
	PilotAntics.reset_for_tests()
	SpecialRig.reset_for_tests()
	OrbitalSatellites.reset_for_tests()
	Sticky.reset_for_tests()
	ActiveRack.reset_for_tests()
	GlassLance.reset_for_tests()
	MagnetSling.reset_for_tests()
	ScrapRockets.reset_for_tests()
	SiloBattery.reset_for_tests()
	Consumables.reset_for_tests()


func _capture_showcase(out_dir: String) -> void:
	if DisplayServer.get_name() == "headless":
		_t.check("TOM2_CAPTURE_DIR requires rendered display", false)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var stage := Node3D.new()
	root.add_child(stage)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("1e252a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("5a6a78")
	e.ambient_light_energy = 0.85
	env.environment = e
	stage.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.65
	sun.light_color = Color("fff0d6")
	sun.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	stage.add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.75
	rim.light_color = Color("9ad8e8")
	rim.rotation_degrees = Vector3(-25.0, -145.0, 0.0)
	stage.add_child(rim)

	# Ground plane using ArrayMesh (no raw BoxMesh/PlaneMesh).
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = _build_floor_quad(44.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("282f33")
	floor_mat.roughness = 0.88
	floor_mi.material_override = floor_mat
	stage.add_child(floor_mi)

	var cam := Camera3D.new()
	cam.fov = 44.0
	stage.add_child(cam)
	cam.current = true

	# --- Production Showcase Scene ---
	var prod := Node3D.new()
	stage.add_child(prod)

	# All 7 pilot HeroFx signatures arranged cleanly in the mid/back arc.
	var hfx := HeroFx.new()
	prod.add_child(hfx)
	hfx.setup()
	hfx.add_rivet_hot_tracer(Vector3(-8.5, 1.3, -4.5), Vector3(-5.0, 1.3, -6.5), Vector3(-2.5, 1.3, -4.0))
	hfx.set_sable_pylon_ring(Vector3(-5.2, 0.0, -1.0), 2.1, true, true)
	hfx.set_kest_fuse_trace({
		"wall_traces": [{"from": Vector3(-2.4, 0.9, -5.8), "to": Vector3(0.4, 0.9, -5.8)}],
		"weak_points": [{"at": Vector3(-1.0, 1.35, -5.2), "radius": 0.65}],
		"destructible_seams": [],
	})
	hfx.add_tarn_claw_slash(Vector3(1.5, 0.2, -5.8), Vector3(5.8, 0.2, -4.6), 2.2, true)
	hfx.add_tally_ledger_lock(Vector3(6.2, 0.0, -1.4), 1.85, true, [Vector3(8.5, 0.0, -3.5)])
	hfx.add_cannon_breech_blast(Vector3(0.5, 0.0, -1.6), Vector3.FORWARD, 2.6, true)
	hfx.add_patch_splice_filament(Vector3(-6.2, 0.6, 3.2), Vector3(-1.4, 0.6, 3.2), true)
	hfx._process(0.06)

	# Upgraded 3D meshes in the foreground hero row.
	var lit_vc := func(emit_col: Color, emit_e: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.metallic = 0.48
		m.roughness = 0.36
		if emit_e > 0.0:
			m.emission_enabled = true
			m.emission = emit_col
			m.emission_energy_multiplier = emit_e
		return m

	var add_prop := func(mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3, sc := Vector3.ONE) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		prod.add_child(mi)
		mi.position = pos
		mi.rotation_degrees = rot_deg
		mi.scale = sc
		return mi

	# Orbital rotor-drones banking in formation.
	add_prop.call(OrbitalSatellites.build_rotor_drone_mesh(), lit_vc.call(Palette.AMBER, 0.45), Vector3(-6.4, 1.2, 1.4), Vector3(8, 28, 22), Vector3.ONE * 1.4)
	add_prop.call(OrbitalSatellites.build_rotor_drone_mesh(), lit_vc.call(Palette.COPPER, 0.55), Vector3(-4.6, 1.4, 1.9), Vector3(12, -18, 28), Vector3.ONE * 1.4)

	# Clamped demolition satchel puck + glowing LED collar.
	var puck: MeshInstance3D = add_prop.call(Sticky.build_satchel_puck_mesh(false), lit_vc.call(Palette.CHARCOAL, 0.0), Vector3(-2.2, 0.45, 2.0), Vector3(0, 24, 0), Vector3.ONE * 1.9)
	var collar := MeshInstance3D.new()
	collar.mesh = Sticky.build_led_collar_mesh(false)
	collar.material_override = Palette.solid(Palette.AMBER, 2.8, false)
	puck.add_child(collar)

	# Active module pod (replacing PrismMesh).
	add_prop.call(ActiveRack.build_drop_pod_mesh(), lit_vc.call(Palette.ARC, 0.45), Vector3(0.0, 1.15, 2.1), Vector3(0, 20, 0), Vector3.ONE * 1.15)

	# Strapped field canister (replacing BoxMesh).
	add_prop.call(Consumables.build_canister_mesh(Palette.AMBER), lit_vc.call(Palette.AMBER, 0.2), Vector3(2.2, 0.72, 2.1), Vector3(0, -30, 0), Vector3.ONE * 2.1)

	# Actives 3D ordnance: finned rocket, artillery shell, crystal lance, magnet buoy.
	add_prop.call(ScrapRockets.build_rocket_mesh(), lit_vc.call(Palette.AMBER, 0.45), Vector3(4.2, 1.25, 1.8), Vector3(18, -32, 0), Vector3.ONE * 1.65)
	add_prop.call(SiloBattery.build_shell_mesh(), lit_vc.call(Palette.AMBER, 0.4), Vector3(5.9, 1.25, 1.7), Vector3(12, 15, -14), Vector3.ONE * 1.35)
	var lance_mat := Palette.solid(GlassLance.COLOR, 0.65, false)
	lance_mat.vertex_color_use_as_albedo = true
	lance_mat.metallic = 0.3
	lance_mat.roughness = 0.18
	add_prop.call(GlassLance.build_lance_mesh(), lance_mat, Vector3(7.4, 1.25, 1.2), Vector3(-16, -55, 12), Vector3.ONE * 1.15)
	add_prop.call(MagnetSling.build_buoy_mesh(), lit_vc.call(Palette.ARC, 0.45), Vector3(-0.2, 1.25, -0.2), Vector3(0, 18, 0), Vector3.ONE * 1.35)

	# Element field: faceted rime slab + rime crystals + frost cluster + molten slag pool.
	var rime_mat := Palette.solid(ElementField.ICE, 0.65, false)
	rime_mat.vertex_color_use_as_albedo = true
	rime_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rime_mat.albedo_color = Color(ElementField.ICE.r, ElementField.ICE.g, ElementField.ICE.b, 0.88)
	add_prop.call(ElementField.build_rime_slab_mesh(2.1, 0.34), rime_mat, Vector3(-3.4, 0.2, -3.1), Vector3(0, 12, 0))
	add_prop.call(ElementField.build_rime_crystal_mesh(), rime_mat, Vector3(-3.8, 0.9, -2.5), Vector3(-28, 22, 0), Vector3.ONE * 1.9)
	add_prop.call(ElementField.build_frost_cluster_mesh(), rime_mat, Vector3(-2.6, 0.7, -2.4), Vector3(0, 35, 0), Vector3.ONE * 1.5)

	var slag_mat := StandardMaterial3D.new()
	slag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slag_mat.vertex_color_use_as_albedo = true
	slag_mat.vertex_color_is_srgb = true
	slag_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_prop.call(SlagMortar.build_slag_pool_mesh(2.3), slag_mat, Vector3(3.6, 0.08, -2.1), Vector3.ZERO)

	var mode := OS.get_environment("TOM2_CAPTURE_MODE")
	if mode == "" or mode == "1080":
		# 1. Wide 1920x1080 showcase still.
		cam.position = Vector3(0.4, 7.6, 12.2)
		cam.look_at(Vector3(0.2, 0.7, -1.0), Vector3.UP)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var img_1080 := root.get_texture().get_image()
		_t.check("Captured 1920x1080 showcase still", img_1080.save_png(out_dir.path_join("showcase_1920x1080.png")) == OK)

	if mode == "" or mode == "720":
		# 2. Tighter 1280x720 showcase still.
		cam.position = Vector3(-0.4, 4.6, 8.6)
		cam.look_at(Vector3(0.6, 0.85, 0.8), Vector3.UP)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var img_720 := root.get_texture().get_image()
		_t.check("Captured 1280x720 showcase still", img_720.save_png(out_dir.path_join("showcase_1280x720.png")) == OK)

		# 3. Planted raw-BoxMesh greybox control still (1280x720).
		prod.visible = false
		var ctrl := Node3D.new()
		stage.add_child(ctrl)
		var flat_mat := StandardMaterial3D.new()
		flat_mat.albedo_color = Color("9aa0a0")
		flat_mat.roughness = 0.85
		var raw_positions := [Vector3(-4.2, 0.7, 1.5), Vector3(-1.4, 0.7, 1.5), Vector3(1.4, 0.7, 1.5), Vector3(4.2, 0.7, 1.5)]
		for p in raw_positions:
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.3, 1.3, 1.3)
			mi.mesh = box
			mi.material_override = flat_mat
			ctrl.add_child(mi)
			mi.position = p
		cam.position = Vector3(0.0, 4.2, 8.4)
		cam.look_at(Vector3(0.0, 0.7, 1.5), Vector3.UP)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var img_ctrl := root.get_texture().get_image()
		_t.check("Captured 1280x720 planted raw-BoxMesh control", img_ctrl.save_png(out_dir.path_join("control_greybox_1280x720.png")) == OK)

	stage.free()
	await process_frame


static func _build_floor_quad(half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.add_vertex(Vector3(-half, 0.0, -half))
	st.add_vertex(Vector3(half, 0.0, -half))
	st.add_vertex(Vector3(half, 0.0, half))
	st.add_vertex(Vector3(-half, 0.0, -half))
	st.add_vertex(Vector3(half, 0.0, half))
	st.add_vertex(Vector3(-half, 0.0, half))
	st.generate_normals()
	return st.commit()
