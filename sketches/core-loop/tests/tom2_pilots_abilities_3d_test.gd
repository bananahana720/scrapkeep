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
	_reset_all_statics()
	quit(_t.verdict())


static func _is_raw_greybox(mesh: Mesh) -> bool:
	return mesh is BoxMesh or mesh is SphereMesh or mesh is PrismMesh or mesh is CylinderMesh


func _test_all_seven_pilot_hero_fx() -> void:
	var hfx := HeroFx.new()
	root.add_child(hfx)
	hfx.setup()
	_t.eq("HeroFx exposes all 7 pilot signatures", HeroFx.PILOT_SIGNATURES.size(), 7)

	hfx.add_rivet_hot_tracer(Vector3(-4, 1, 0), Vector3(0, 1, -4), Vector3(4, 1, -2))
	hfx.set_sable_pylon_ring(Vector3(0, 0, 0), 4.5, true, true)
	hfx.set_kest_fuse_trace({
		"wall_traces": [{"from": Vector3(-2, 0.5, -2), "to": Vector3(2, 0.5, -2)}],
		"weak_points": [{"at": Vector3(0, 1.2, -3), "radius": 0.6}],
		"destructible_seams": [],
	})
	hfx.add_tarn_claw_slash(Vector3(-3, 0, 2), Vector3(3, 0, 2), 2.2, true)
	hfx.add_tarn_guard_arc(Vector3(0, 0, 2), Vector3.FORWARD, 1.9)
	hfx.add_tally_ledger_lock(Vector3(4, 0, 0), 2.0, true, [Vector3(6, 0, -2)])
	hfx.add_cannon_breech_blast(Vector3(-4, 0, -3), Vector3.FORWARD, 6.0, true)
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

	var src := FileAccess.get_file_as_string("res://src/presentation/hero_fx.gd")
	var has_hazard := false
	for line in src.split("\n"):
		if not line.strip_edges().begins_with("#") and line.find("HAZARD") != -1:
			has_hazard = true
	_t.eq("HeroFx contains zero HAZARD references", has_hazard, false)
	hfx.free()


func _test_greybox_elimination_and_trap() -> void:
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

	var fallback := Consumables.instantiate_model("res://assets/models/consumables/missing_for_test.glb", Palette.AMBER)
	var fallback_mi := fallback.find_child("FieldCanister", true, false) as MeshInstance3D
	_t.check("Consumables fallback builds FieldCanister ArrayMesh",
		fallback_mi != null and fallback_mi.mesh is ArrayMesh and not _is_raw_greybox(fallback_mi.mesh))
	fallback.free()

	var sticky := Sticky.new()
	root.add_child(sticky)
	var c := sticky.drop(Vector3.ZERO, 20.0, 3.5, 2.0, 0.0)
	var cnode: MeshInstance3D = c["node"] as MeshInstance3D
	var collar := cnode.find_child("LedCollar", true, false) as MeshInstance3D
	_t.check("Sticky drop builds satchel puck + LedCollar child",
		cnode != null and not _is_raw_greybox(cnode.mesh) and collar != null and collar.mesh is ArrayMesh)
	sticky.clear()
	sticky.free()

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
