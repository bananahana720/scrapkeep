extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const DestructibleKit := preload("res://src/presentation/destructible_kit.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const PropMotionRig := preload("res://src/presentation/prop_motion_rig.gd")
const SpillwayFx := preload("res://src/presentation/spillway_fx.gd")
const DigFx := preload("res://src/presentation/dig_fx.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const SiteMarkers := preload("res://src/presentation/site_markers.gd")
const TravelDevice := preload("res://src/world/travel_device.gd")
const RelayStake := preload("res://src/world/relay_stake.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const BetCrate := preload("res://src/world/bet_crate.gd")
const RadioCache := preload("res://src/world/radio_cache.gd")
const SluiceValves := preload("res://src/world/sluice_valves.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const SteamCycle := preload("res://src/world/steam_cycle.gd")
const CinderHeat := preload("res://src/world/cinder_heat.gd")
const DustSquall := preload("res://src/world/dust_squall.gd")
const RideRail := preload("res://src/world/ride_rail.gd")

var t := T.new("tom2_worlds_env_objects_test")


class FakeRoll extends RefCounted:
	var heading := Vector3.FORWARD
	var length := 14.0
	var half_width := 2.4
	var mouth_radius := 2.6
	var mouth := Vector3.ZERO


class FakeRelay extends RefCounted:
	var stakes := 0
	var _charging := false
	var _progress := 0.0

	func charging() -> bool:
		return _charging

	func progress() -> float:
		return _progress

	func stake_up() -> void:
		stakes += 1


class FakeRun extends RefCounted:
	var bonus_cores := 2


class FakeTerrain extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, y: float) -> Vector3:
		return Vector3(x, y, z)


class FakeCtx extends RefCounted:
	var run := FakeRun.new()
	var terrain := FakeTerrain.new()
	var spawner = null
	var calm := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_destructible_craft()
	_check_device_states()
	_check_sluice_valve_indicators()
	_check_contraption_dial_beacon()
	_check_state_helpers()
	_check_wake_wobble()
	_check_world_fx_atmosphere()
	_check_planted_greybox_and_static_traps()
	_cleanup_statics()
	quit(t.verdict())


func _has_crafted_state_clarity(node: Node3D) -> bool:
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if meshes.size() < 2:
		return false
	for m in meshes:
		var mat := (m as MeshInstance3D).material_override
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			if sm.emission_enabled or sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				return true
	return false


func _check_destructible_craft() -> void:
	var sizes := {
		1: Vector3(1.4, 1.2, 1.4),
		2: Vector3(2.6, 2.4, 1.0),
		3: Vector3(2.6, 3.2, 2.6),
		4: Vector3(3.2, 4.0, 3.0),
		5: Vector3(3.6, 5.0, 3.0),
	}
	for tier in range(1, 6):
		var mesh := DestructibleKit.piece_mesh(tier, sizes[tier])
		var tris := DestructibleKit.triangle_count(mesh)
		t.check("tier %d destructible exceeds bare greybox and stays in budget" % tier,
			tris > 48 and tris <= DestructibleKit.TRIANGLE_BUDGET, "tris=%d" % tris)
		t.eq("tier %d seam meta matches tier - 1" % tier, int(mesh.get_meta("seam_bands")), tier - 1)


func _check_device_states() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ctx := FakeCtx.new()

	var travel := TravelDevice.new()
	travel.ctx = ctx
	travel.roll = FakeRoll.new()
	stage.add_child(travel)
	travel.build()
	t.check("travel device has crafted beacon and guideway", _has_crafted_state_clarity(travel))
	t.eq("travel device starts armed", travel.visual_state(), "armed")
	travel.tick(0.25)
	var armed_energy: float = travel._beacon_mat.emission_energy_multiplier
	travel.ready_check = func() -> bool: return false
	travel.tick(0.25)
	t.eq("travel device cooling state", travel.visual_state(), "cooling")
	t.check("travel device cooling dims beacon", travel._beacon_mat.emission_energy_multiplier < armed_energy)
	travel.spent = true
	travel.tick(0.25)
	t.eq("travel device spent disables emission", not travel._beacon_mat.emission_enabled, true)

	var relay := RelayStake.new()
	relay.ctx = ctx
	var fake_relay := FakeRelay.new()
	relay.relay = fake_relay
	stage.add_child(relay)
	relay.build()
	t.check("relay stake has crafted beacon collar", relay.find_child("RelayBeaconRotor", true, false) != null)
	relay.tick(0.2)
	var armed_col: Color = relay._beacon_mat.albedo_color
	fake_relay._charging = true
	fake_relay._progress = 0.65
	relay.tick(0.2)
	t.eq("relay stake active when charging", relay.visual_state(), "active")
	t.check("relay stake beacon shifts color when charging", relay._beacon_mat.albedo_color != armed_col)
	relay.spent = true
	relay.tick(0.2)
	t.eq("relay stake spent disables beacon emission", not relay._beacon_mat.emission_enabled, true)

	var altar := AmbushAltar.new()
	altar.ctx = ctx
	stage.add_child(altar)
	altar.build()
	t.check("ambush altar has beacon ring and timer gauge",
		altar.find_child("AltarBeaconRing", true, false) != null
		and altar.find_child("AltarGaugeNeedle", true, false) != null)
	altar.tick(0.2)
	var altar_armed_col: Color = altar._beacon_mat.albedo_color
	var dummy_enemy := Node3D.new()
	stage.add_child(dummy_enemy)
	altar.pack = [dummy_enemy]
	altar.running = true
	altar.left = 15.0
	altar.tick(0.2)
	t.eq("ambush altar active state", altar.visual_state(), "active")
	t.check("ambush altar beacon turns hazard when active", altar._beacon_mat.albedo_color != altar_armed_col)
	altar.running = false
	altar.spent = true
	altar.tick(0.2)
	t.check("ambush altar hides beacon ring when spent", not altar._beacon_ring.visible)

	var bet := BetCrate.new()
	bet.ctx = ctx
	stage.add_child(bet)
	bet.build()
	t.check("bet crate has status lantern", bet.find_child("BetStatusLantern", true, false) != null)
	bet.tick(0.1)
	t.eq("bet crate armed with bonus cores", bet.visual_state(), "armed")
	ctx.run.bonus_cores = 0
	bet.tick(0.1)
	t.eq("bet crate cooling without bonus cores", bet.visual_state(), "cooling")
	bet.rolling = true
	bet.tick(0.1)
	t.eq("bet crate active while rolling", bet.visual_state(), "active")
	bet.rolling = false
	bet.spent = true
	bet.outcome = false
	bet.tick(0.1)
	t.eq("bet crate spent_lost disables lantern emission", not bet._beacon_mat.emission_enabled, true)

	stage.free()


func _check_sluice_valve_indicators() -> void:
	var sv := SluiceValves.new()
	root.add_child(sv)
	sv.build_from_specs([{"id": "sv_1", "at": Vector2.ZERO, "lane": {"from": Vector2.ZERO, "dir": Vector2(0, 1), "length": 16.0}}],
		func(x: float, z: float, y: float) -> Vector3: return Vector3(x, y, z), 14.0, null)
	var v := sv.valve_of("sv_1")
	t.check("sluice valve carries pressure gauge and beacon lamp",
		v.get("gauge_needle") != null and v.get("beacon_mat") != null)
	var ready_col: Color = (v["beacon_mat"] as StandardMaterial3D).albedo_color
	sv.yank("sv_1")
	sv.step(0.1, Vector3(100, 0, 100), Vector3.ZERO, null, false)
	var warn_col: Color = (v["beacon_mat"] as StandardMaterial3D).albedo_color
	t.check("sluice valve warning beacon shifts from ready", warn_col != ready_col)
	sv.clear_valves()
	sv.free()


func _check_contraption_dial_beacon() -> void:
	var c := Contraptions.new()
	root.add_child(c)
	c.begin(preload("res://src/world/map_gorge.gd").new(),
		func(x: float, z: float, y: float) -> Vector3: return Vector3(x, y, z), 14.0, 26.0)
	var needle := c._dial(Vector3.ZERO, {})
	var bmat: StandardMaterial3D = needle.get_meta("beacon_mat", null)
	t.check("contraption dial attaches unshaded state beacon",
		bmat != null and bmat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	Contraptions._needle(needle, 0.2)
	var col_low := bmat.albedo_color
	Contraptions._needle(needle, 0.65)
	var col_mid := bmat.albedo_color
	Contraptions._needle(needle, 0.98)
	var col_ready := bmat.albedo_color
	t.check("contraption dial beacon differentiates cooling, charging, and armed",
		col_low != col_mid and col_mid != col_ready and col_low != col_ready)
	c.free()


func _check_state_helpers() -> void:
	var sc := SteamCycle.new(SteamCycle.ON_DEMAND, 2.0, 0.0)
	t.eq("steam cycle starts cooling", sc.visual_state(), "cooling")
	sc.step(2.1)
	t.eq("steam cycle reaches armed", sc.visual_state(), "armed")
	sc.trigger()
	t.eq("steam cycle active when firing", sc.visual_state(), "active")

	var ch := CinderHeat.new()
	t.eq("cinder heat starts cooling", ch.visual_state(), "cooling")
	ch.step(0.8, true, 100.0)
	t.eq("cinder heat armed when glowing", ch.visual_state(), "armed")
	ch.step(0.9, true, 100.0)
	t.eq("cinder heat active when burning", ch.visual_state(), "active")

	var ds := DustSquall.new(Vector2(1.0, 0.0))
	t.eq("dust squall starts cooling", ds.visual_state(), "cooling")
	ds.begin(10.0)
	ds.step(4.0)
	t.eq("dust squall active at peak", ds.visual_state(), "active")

	var rr := RideRail.line("zip", Vector3.ZERO, Vector3(0, 0, 20), 18.0, 18.0)
	t.eq("ride rail active in flight", rr.visual_state(), "active")


func _check_wake_wobble() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 1
	var rest := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0))
	mm.set_instance_transform(0, rest)
	var view := MultiMeshInstance3D.new()
	view.multimesh = mm
	var inst := {"pos": Vector3.ZERO, "basis": Basis.IDENTITY, "scale": 1.0, "height": 1.5, "tags": ["plant"]}
	view.set_meta("dress_members", [inst])

	var pk := PropKicks.new()
	pk.index([inst], func(_d): return true, [view])
	pk.step(0.05, Vector3(2.8, 0.5, 0.0), Vector3(0.0, 0.0, 18.0), 0.9, func(_x, _z): return 0.0)
	t.eq("fast flyby triggers wake without direct kick", pk.wakes >= 1 and pk.kicks == 0, true)
	var wobbling := pk.current_of(0)
	t.check("wake wobble tilts prop transform", not wobbling.basis.is_equal_approx(rest.basis))
	for _i in 20:
		pk.step(0.05, Vector3(50.0, 0.5, 50.0), Vector3.ZERO, 0.9, func(_x, _z): return 0.0)
	t.check("wake wobble settles back to rest", pk.current_of(0).basis.is_equal_approx(rest.basis))

	pk.reduced_motion = true
	var before_wakes := pk.wakes
	pk.step(0.05, Vector3(2.8, 0.5, 0.0), Vector3(0.0, 0.0, 20.0), 0.9, func(_x, _z): return 0.0)
	t.eq("prop kicks wake respects reduced_motion", pk.wakes, before_wakes)
	view.free()

	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, 1.0, 0.0)
	var rig := PropMotionRig.new()
	rig.add_part("pennant", pivot, {"sway": true})
	var hits := rig.apply_wake(Vector3(2.0, 1.0, 0.0), Vector3(0.0, 0.0, 16.0), 5.5, 7.0)
	t.eq("prop motion rig wake hits nearby part", hits, 1)
	rig.step(0.05)
	t.check("prop motion rig wake displaces visual pivot", not pivot.basis.is_equal_approx(Basis.IDENTITY))
	rig.reduced_motion = true
	t.eq("prop motion rig wake respects reduced_motion",
		rig.apply_wake(Vector3(2.0, 1.0, 0.0), Vector3(0.0, 0.0, 16.0), 5.5, 7.0), 0)
	pivot.free()


func _check_world_fx_atmosphere() -> void:
	var sfx := SpillwayFx.new()
	root.add_child(sfx)
	sfx._attach_mist_veil(sfx, Vector3.ZERO, Vector3.FORWARD)
	var mist_before: Vector3 = (sfx.mist_veils[0]["node"] as MeshInstance3D).position
	sfx.step_mist(0.6, false)
	var mist_after: Vector3 = (sfx.mist_veils[0]["node"] as MeshInstance3D).position
	t.check("spillway mist veil drifts dynamically", not mist_before.is_equal_approx(mist_after))
	sfx.step_mist(0.6, true)
	t.check("spillway mist veil resets under reduced_motion",
		(sfx.mist_veils[0]["node"] as MeshInstance3D).position.is_equal_approx(sfx.mist_veils[0]["base"]))
	sfx.free()

	var dfx := DigFx.new()
	root.add_child(dfx)
	dfx._build_subterranean_motes()
	var mote_before := dfx.mote_transforms[0]
	dfx._clock = 1.5
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	dfx._tick_wayfinding_fx()
	var mote_after := dfx.mote_transforms[0]
	t.check("dig subterranean motes drift upward", not mote_before.origin.is_equal_approx(mote_after.origin))
	MotionPrefs.reduced_motion = true
	dfx._tick_wayfinding_fx()
	t.check("dig subterranean motes freeze under reduced_motion",
		dfx.mote_transforms[0].origin.is_equal_approx(mote_before.origin))
	MotionPrefs.reduced_motion = false
	dfx.free()

	var sky := Node3D.new()
	root.add_child(sky)
	var presence := preload("res://src/presentation/highdraft_scenery.gd").Updater.new()
	sky.add_child(presence)
	var hfx = HighdraftFx.install(sky, presence, null)
	var ribbons := hfx.get_node("HighdraftWindShear") as MultiMeshInstance3D
	var wind := ribbons.material_override as ShaderMaterial
	t.check("wind shear covers the full sweep", ribbons.multimesh.use_custom_data
		and ribbons.multimesh.custom_aabb.has_point(Vector3(-184, 44, -201))
		and ribbons.multimesh.custom_aabb.has_point(Vector3(184, 8, 201)))
	hfx.reduced_motion = false
	FlashGuard.on = false
	hfx.step(0.8, Vector3.INF)
	t.near("wind shear advances with play", wind.get_shader_parameter("wind_seconds"), 0.8)
	hfx.reduced_motion = true
	hfx.step(1.0, Vector3.INF)
	t.near("reduced motion freezes wind shear", wind.get_shader_parameter("wind_seconds"), 0.8)
	hfx.reduced_motion = false
	FlashGuard.on = true
	hfx.step(1.0, Vector3.INF)
	FlashGuard.on = false
	hfx.step(0.1, Vector3.INF)
	t.near("wind shear resumes without jumping after a flash guard", wind.get_shader_parameter("wind_seconds"), 0.9)
	sky.free()


func _check_planted_greybox_and_static_traps() -> void:
	var dead_greybox := Node3D.new()
	var bare := MeshInstance3D.new()
	bare.mesh = BoxMesh.new()
	bare.material_override = Palette.solid(Color(0.5, 0.5, 0.5))
	dead_greybox.add_child(bare)
	t.check("planted trap: dead greybox fails crafted state clarity check",
		not _has_crafted_state_clarity(dead_greybox))
	t.check("planted trap: bare box fails destructible craft triangle floor",
		DestructibleKit.triangle_count(bare.mesh) <= 48)
	dead_greybox.free()

	var static_prop := Node3D.new()
	var start_basis := static_prop.basis
	var empty_rig := PropMotionRig.new()
	t.eq("planted trap: unrigged static prop reports zero wake hits",
		empty_rig.apply_wake(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 20.0), 5.5, 7.0), 0)
	t.check("planted trap: static prop basis remains unchanged", static_prop.basis.is_equal_approx(start_basis))
	static_prop.free()


func _cleanup_statics() -> void:
	UiTokens.reduced_motion = false
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	RadioCache.reset_for_tests()
	SiteMarkers.reset_for_tests()
	DigFx.reset_for_tests()
