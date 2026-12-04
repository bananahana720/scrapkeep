extends SceneTree


const T := preload("res://tests/support/t.gd")
const Digest := preload("res://tests/support/resource_digest.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const PropMeshes := preload("res://src/presentation/craft_prop_meshes.gd")
const Lookdev := preload("res://src/presentation/craft/craft_lookdev.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const CampCraftMeshes := preload("res://src/presentation/craft/camp_craft_meshes.gd")
const Showcase := preload("res://src/presentation/craft/craft_showcase_assembly.gd")
const ArenaBowlYard := preload("res://src/presentation/arena_bowl_yard.gd")

const PINS := {
	"arena_yard_melt": ["88687c624814687e", "e7503255e3d2bb98"],
	"brindle_armour_slate": ["366d6fb979d595df", "544928080a5ca416"],
	"camp_berm": ["c3125b63dff98842", "e3b0c44298fc1c14"],
	"camp_sandstone": ["ca8230ba4cc0c86c", "e3b0c44298fc1c14"],
	"camp_turntable": ["0b148a54337a5fbd", "e3b0c44298fc1c14"],
	"pbr_defaults": ["10118d167a54994f", "c4d090da71db157c"],
	"pbr_deflector_rim": ["11fdb83f9c62dba5", "c4d090da71db157c"],
	"pbr_quiet_gun_band_cold": ["3a16a3e06af053e6", "c4d090da71db157c"],
	"pbr_quiet_gun_band_lit": ["843fb00ba7985b7a", "c4d090da71db157c"],
	"pbr_quiet_gun_barrel": ["afd2a93763e088ce", "c4d090da71db157c"],
	"showcase_copper_coil": ["a8ff3d707c50db44", "e3b0c44298fc1c14"],
	"showcase_gantry_column": ["f699830a1c72f3b4", "e3b0c44298fc1c14"],
	"showcase_gantry_truss": ["b842dec7338440e1", "e3b0c44298fc1c14"],
	"showcase_vista_masonry": ["a780d71731a06cf6", "e3b0c44298fc1c14"],
	"showcase_vista_stack": ["8432cb99c0795e98", "e3b0c44298fc1c14"],
	"unmasked_combat_floor_apron": ["708121955a3df407", "e3b0c44298fc1c14"],
	"unmasked_oil_slicked_iron": ["329a5c5dc5dbbe05", "e3b0c44298fc1c14"],
	"unmasked_oxidized_hull_plating": ["7e92241a21823424", "e3b0c44298fc1c14"],
	"unmasked_plasma_conduit_core": ["3b5884ef56228b15", "e3b0c44298fc1c14"],
	"unmasked_scorched_concrete": ["49931b0356d78522", "e3b0c44298fc1c14"],
	"weathered_activity_colour": ["e6328077226f7e81", "e7503255e3d2bb98"],
	"weathered_crane_boom_2_8_glow": ["8a2a28f2300f7c70", "e7503255e3d2bb98"],
	"weathered_no_plate": ["247ffa64858f2bab", "0f1cd1b43df5bc56"],
	"weathered_quench_grate_2_4": ["57f112eb8b4657d6", "e7503255e3d2bb98"],
	"weathered_shrine_basin_1_8_glow": ["1602ca51d074555e", "e7503255e3d2bb98"],
	"weathered_shrine_body_2_6": ["c9b7a2e609ea4013", "e7503255e3d2bb98"],
	"weathered_slag_channel_3_0": ["2d734ae85a6d63e7", "e7503255e3d2bb98"],
	"weathered_sluice_wheel_2_2": ["bc6eac36aea4937c", "e7503255e3d2bb98"],
	"weathered_untagged": ["ed1248ac3b474f3e", "e7503255e3d2bb98"],
	"weathered_vent_nozzle_default_tile": ["586a58b295d5f149", "e7503255e3d2bb98"],
	"weathered_ward_lantern_2_0_rough_glow": ["d4551b7dc931a06b", "e7503255e3d2bb98"],
	"weathered_warden_crack_glow": ["990c266b8a6391e5", "e7503255e3d2bb98"],
	"weathered_warden_inner_rough": ["a3059e21cdd648f1", "e7503255e3d2bb98"],
}


class Recorder:
	var failed: Array[String] = []
	var skipped := false

	func check(label: String, ok: bool, _detail: String = "") -> bool:
		if not ok:
			failed.append(label)
		return ok

	func skip(_label: String, _reason: String) -> void:
		skipped = true


func _initialize() -> void:
	var t := T.new("craft_materials_pin_test")
	_compare_fails_on_bad_input(t)
	Digest.check(t, _cases(), PINS)
	quit(t.verdict())


func _compare_fails_on_bad_input(t) -> void:
	var good := Digest.digest(StandardMaterial3D.new())
	var rec := Recorder.new()
	Digest.check(rec, {}, {})
	t.eq("an empty case list fails the compare", rec.failed, ["the cases built equal exactly the pinned list"])
	rec = Recorder.new()
	Digest.check(rec, {"a": good, "b": good}, {"a": good})
	t.eq("a case with no pin fails the compare", rec.failed, ["the cases built equal exactly the pinned list", "b shape"] + ([] if rec.skipped else ["b pixels"]))
	rec = Recorder.new()
	Digest.check(rec, {"a": good}, {"a": ["0000000000000000", good[1]]})
	t.eq("a wrong shape pin fails the compare", rec.failed, ["a shape"])
	var empty := Digest.digest(null)
	rec = Recorder.new()
	Digest.check(rec, {"a": empty}, {"a": empty})
	t.eq("a case that built nothing fails even against its own pin", rec.failed, ["a shape"])
	rec = Recorder.new()
	Digest.check(rec, {"a": good}, {"a": [good[0], "0000000000000000"]})
	t.eq("a wrong pixel pin fails the compare where pixels are pinned", rec.failed, [] if rec.skipped else ["a pixels"])
	rec = Recorder.new()
	Digest.check(rec, {"a": good}, {"a": good})
	t.eq("a matching case passes the compare", rec.failed, [])


func _cases() -> Dictionary:
	var out := {}
	out["weathered_slag_channel_3_0"] = Digest.digest(PropMeshes.weathered_material(Color("171a19"), 0.84, 0.22, 0.0, "slag_channel", true, 3.0))
	out["weathered_crane_boom_2_8_glow"] = Digest.digest(PropMeshes.weathered_material(Palette.COPPER, 0.62, 0.42, 0.3, "crane_boom_copper", true, 2.8))
	out["weathered_quench_grate_2_4"] = Digest.digest(PropMeshes.weathered_material(Palette.CHARCOAL, 0.56, 0.52, 0.0, "quench_grate", true, 2.4))
	out["weathered_sluice_wheel_2_2"] = Digest.digest(PropMeshes.weathered_material(Palette.RUST, 0.68, 0.38, 0.0, "sluice_wheel", true, 2.2))
	out["weathered_shrine_body_2_6"] = Digest.digest(PropMeshes.weathered_material(Palette.RUST, 0.78, 0.24, 0.0, "shrine_body", true, 2.6))
	out["weathered_shrine_basin_1_8_glow"] = Digest.digest(PropMeshes.weathered_material(Palette.HAZARD.darkened(0.24), 0.72, 0.22, 0.16, "shrine_basin", true, 1.8))
	out["weathered_ward_lantern_2_0_rough_glow"] = Digest.digest(PropMeshes.weathered_material(Palette.ARC.darkened(0.36), 0.94, 0.0, 0.28, "ward_lantern", true, 2.0))
	out["weathered_vent_nozzle_default_tile"] = Digest.digest(PropMeshes.weathered_material(Palette.VERDIGRIS, 0.72, 0.28, 0.0, "vent_nozzle"))
	out["weathered_warden_crack_glow"] = Digest.digest(PropMeshes.weathered_material(Palette.SLATE, 0.62, 0.18, 1.2, "warden_crack"))
	out["weathered_warden_inner_rough"] = Digest.digest(PropMeshes.weathered_material(Palette.SANDSTONE, 0.92, 0.14, 0.0, "warden_inner_hull"))
	out["weathered_activity_colour"] = Digest.digest(PropMeshes.weathered_material(Palette.AMBER, 0.76, 0.22, 0.0, "act_" + Palette.AMBER.to_html(false)))
	out["weathered_untagged"] = Digest.digest(PropMeshes.weathered_material(Palette.BRASS))
	out["weathered_no_plate"] = Digest.digest(PropMeshes.weathered_material(Palette.COPPER, 0.6, 0.3, 0.0, "no_plate", false))
	out["brindle_armour_slate"] = Digest.digest(EnemyBossCraft.brindle_armour_material(Color("5d6b78")))
	out["pbr_quiet_gun_barrel"] = Digest.digest(Lookdev.make_weathered_pbr(Palette.VERDIGRIS, 0.62, 0.34, Color.BLACK, 0.0, 0.42, 0.44))
	out["pbr_quiet_gun_band_cold"] = Digest.digest(Lookdev.make_weathered_pbr(Palette.CHARCOAL.lightened(0.08), 0.62, 0.40, Color.BLACK, 0.0, 0.5, 0.40))
	out["pbr_quiet_gun_band_lit"] = Digest.digest(Lookdev.make_weathered_pbr(Palette.ANCIENT, 0.36, 0.22, Palette.ANCIENT, 2.2, 0.65, 0.24))
	out["pbr_deflector_rim"] = Digest.digest(Lookdev.make_weathered_pbr(EventKinds.state_color("will_break"), 0.36, 0.42, EventKinds.state_color("will_break"), 1.8, 0.5, 0.34))
	out["pbr_defaults"] = Digest.digest(Lookdev.make_weathered_pbr(Palette.RUST))
	out["camp_sandstone"] = Digest.digest(CampCraftMeshes.sandstone_material())
	out["camp_berm"] = Digest.digest(CampCraftMeshes.berm_material())
	out["camp_turntable"] = Digest.digest(CampCraftMeshes.turntable_material())
	out["showcase_copper_coil"] = Digest.digest(Showcase._get_copper_coil_material())
	out["showcase_vista_masonry"] = Digest.digest(Showcase._get_vista_masonry_material())
	out["showcase_vista_stack"] = Digest.digest(Showcase._get_vista_stack_material())
	out["showcase_gantry_column"] = Digest.digest(Showcase._get_gantry_column_material())
	out["showcase_gantry_truss"] = Digest.digest(Showcase._get_gantry_truss_material())
	for id in Lookdev.PRESET_PATHS:
		out["unmasked_" + id] = Digest.digest(Lookdev.make_unmasked_variant(id))
	var yard := ArenaBowlYard.new()
	var melt := StandardMaterial3D.new()
	melt.resource_name = "slag_glow"
	melt.vertex_color_use_as_albedo = true
	melt.roughness = 0.6
	melt.cull_mode = BaseMaterial3D.CULL_DISABLED
	melt.emission_enabled = true
	yard.melt_material = melt
	yard._weather_yard_surfaces()
	yard._weather_yard_surfaces()
	out["arena_yard_melt"] = Digest.digest(yard.melt_material)
	yard.free()
	return out
