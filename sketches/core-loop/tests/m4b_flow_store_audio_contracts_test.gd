extends SceneTree
# guards: src/core/typed_json_store.gd read_versioned load_or_recover_unversioned write_document flush_version_backup
# guards: src/core/flow.gd state_name trace_snapshot in_play
# guards: src/presentation/sfx_bank.gd file_samples stream
# guards: src/presentation/highdraft_finishes.gd island_material catch_floor_material thermal_air_material
# guards: src/presentation/spillway_scenery.gd w1_riding_material
# guards: src/presentation/vfx.gd ring_view
# guards: src/presentation/world23_chunk_craft.gd build_lightning_bolt_material build_slipstream_wake_material build_electric_aura_material

const CosmeticPresentation := preload("res://src/presentation/cosmetic_presentation.gd")
const Flow := preload("res://src/core/flow.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const HighdraftFinishes := preload("res://src/presentation/highdraft_finishes.gd")
const HighdraftScenery := preload("res://src/presentation/highdraft_scenery.gd")
const HitLight := preload("res://src/presentation/hit_light.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const Profile := preload("res://src/core/profile.gd")
const RunStore := preload("res://src/core/run_store.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const T := preload("res://tests/support/t.gd")
const Vfx := preload("res://src/presentation/vfx.gd")

const EXTRACTED_SHADERS: Array[String] = [
	"res://assets/shaders/cosmetic_companion_paint.gdshader",
	"res://assets/shaders/cosmetic_decal_core.gdshader",
	"res://assets/shaders/cosmetic_decal_plate.gdshader",
	"res://assets/shaders/gap_net_electric_aura.gdshader",
	"res://assets/shaders/highdraft_catch_floor.gdshader",
	"res://assets/shaders/highdraft_island_stone.gdshader",
	"res://assets/shaders/highdraft_landing_pad.gdshader",
	"res://assets/shaders/highdraft_lightning_bolt.gdshader",
	"res://assets/shaders/highdraft_runner_ash.gdshader",
	"res://assets/shaders/highdraft_thermal_air.gdshader",
	"res://assets/shaders/hit_light_glow.gdshader",
	"res://assets/shaders/hit_light_mark.gdshader",
	"res://assets/shaders/kite_slipstream_wake.gdshader",
	"res://assets/shaders/player_might_aura.gdshader",
	"res://assets/shaders/player_muzzle_flash.gdshader",
	"res://assets/shaders/spillway_arch.gdshader",
	"res://assets/shaders/spillway_arch_riding.gdshader",
	"res://assets/shaders/spillway_prop_pbr.gdshader",
	"res://assets/shaders/vfx_glyph_chevron.gdshader",
	"res://assets/shaders/vfx_glyph_flash.gdshader",
	"res://assets/shaders/vfx_glyph_ring.gdshader",
	"res://assets/shaders/vfx_synergy_ring.gdshader",
]

const BAKED_SPOT_CUES: Array[String] = [
	"bell_toll",
	"warn_belt",
	"wf_cannon_pulse",
	"yard_arrival",
	"destructible_rock",
	"valve_womp_hiss",
	"stop_rev",
	"cadence_patch_bridge_open",
]

var t := T.new("m4b_flow_store_audio_contracts_test")


func _ok(label: String, cond: bool, detail := "") -> void:
	var _passed := t.check(label, cond, detail)


func _eq(label: String, actual: Variant, expected: Variant) -> void:
	var _passed := t.eq(label, actual, expected)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var work_dir := "%s/m4b_contracts_%d" % [OS.get_user_data_dir(), OS.get_process_id()]
	var _mk := DirAccess.make_dir_recursive_absolute(work_dir)
	_check_typed_json_store(work_dir)
	_check_flow_states()
	_check_sfx_bank_loader()
	_check_extracted_shaders()
	_remove_dir_recursive(work_dir)
	HighdraftFinishes.reset_for_tests()
	SpillwayScenery.reset_for_tests()
	World23ChunkCraft.reset_for_tests()
	SfxBank.reset_for_tests()
	quit(t.verdict())


func _check_typed_json_store(work_dir: String) -> void:
	var shape := {"tags": SafeStore.STRINGS, "counts": SafeStore.NUMBERS}
	var absent := TypedJsonStore.read_versioned(work_dir + "/missing.json", 2, Callable(), shape)
	_ok("missing file reports MISSING status", absent.is_missing() and not absent.is_ok())

	var p := work_dir + "/versioned.json"
	var v0_doc := {"tags": ["a"], "counts": {"score": 3}}
	_eq("write_document persists valid JSON with backup copy", TypedJsonStore.write_document(p, v0_doc), OK)
	_ok("write_document creates sibling .bak copy", FileAccess.file_exists(TypedJsonStore.copy_path(p)))

	var migrated := TypedJsonStore.read_versioned(
		p,
		2,
		func(ver: int, doc: Dictionary) -> Dictionary:
			var next := doc.duplicate(true)
			next["schema"] = ver + 1
			next["migrated_from"] = ver
			return next,
		shape,
	)
	_ok("read_versioned migrates v0 to v2 and records from_version=0",
		migrated.is_ok() and migrated.from_version == 0 and migrated.from_version < 2
		and int(migrated.doc.get("schema", 0)) == 2 and int(migrated.doc.get("migrated_from", -1)) == 1)

	var backup := TypedJsonStore.VersionBackup.new()
	backup.stage(p, migrated.from_version, migrated.bytes)
	_ok("VersionBackup stages pending .v0 path", backup.has_pending() and backup.backup_path == p + ".v0")
	_eq("flush_version_backup writes backup and clears pending state", TypedJsonStore.flush_version_backup(backup), OK)
	_ok("VersionBackup clears after flush and .v0 exists", not backup.has_pending() and FileAccess.file_exists(p + ".v0"))

	_eq("write_document rejects non-finite NAN values", TypedJsonStore.write_document(p, {"bad": NAN}), ERR_INVALID_DATA)
	TypedJsonStore.drop_copy(p)
	_ok("drop_copy removes sibling .bak file", not FileAccess.file_exists(TypedJsonStore.copy_path(p)))

	var newer_path := work_dir + "/newer.json"
	var _w1 := SafeStore.write_atomic(newer_path, JSON.stringify({"schema": 9, "tags": []}))
	var newer := TypedJsonStore.read_versioned(newer_path, 2, Callable(), shape)
	_ok("newer schema is refused with NEWER_SCHEMA", newer.is_newer() and newer.newer_version == 9)

	var bad_schema_path := work_dir + "/bad_schema.json"
	var _w2 := SafeStore.write_atomic(bad_schema_path, JSON.stringify({"schema": "two", "tags": []}))
	var bad_schema := TypedJsonStore.read_versioned(bad_schema_path, 2, Callable(), shape)
	_ok("non-count schema reports BAD_SCHEMA", bad_schema.status == TypedJsonStore.ReadResult.Status.BAD_SCHEMA and not bad_schema.is_ok())

	var wrong_type_path := work_dir + "/wrong_type.json"
	var _w3 := SafeStore.write_atomic(wrong_type_path, JSON.stringify({"schema": 2, "tags": [123]}))
	var wrong_type := TypedJsonStore.read_versioned(wrong_type_path, 2, Callable(), shape)
	_ok("shape mismatch reports WRONG_TYPE", wrong_type.status == TypedJsonStore.ReadResult.Status.WRONG_TYPE and not wrong_type.is_ok())

	var trunc_path := work_dir + "/truncated.json"
	var _w4 := SafeStore.write_atomic(trunc_path, "{\"schema\": 1, \"tags\": [\"cut")
	var trunc := TypedJsonStore.read_versioned(trunc_path, 2, Callable(), shape)
	_ok("truncated JSON reports CORRUPT", trunc.status == TypedJsonStore.ReadResult.Status.CORRUPT and not trunc.is_ok())

	_check_unversioned_and_stores(work_dir)


func _check_unversioned_and_stores(work_dir: String) -> void:
	var u_path := work_dir + "/unversioned.json"
	var u_missing := TypedJsonStore.load_or_recover_unversioned(u_path, SafeStore.STRINGS)
	_ok("unversioned missing returns MISSING", u_missing.kind == TypedJsonStore.LoadOutcome.Kind.MISSING)

	_eq("unversioned write_document succeeds", TypedJsonStore.write_document(u_path, ["alpha", "beta"]), OK)
	var u_ok := TypedJsonStore.load_or_recover_unversioned(u_path, SafeStore.STRINGS)
	_ok("unversioned valid file returns OK with array payload", u_ok.is_ok() and u_ok.doc == ["alpha", "beta"])

	var _w5 := SafeStore.write_atomic(u_path, "{broken")
	var u_recovered := TypedJsonStore.load_or_recover_unversioned(u_path, SafeStore.STRINGS)
	_ok("unversioned corrupt primary recovers from .bak copy", u_recovered.is_ok() and u_recovered.doc == ["alpha", "beta"])

	TypedJsonStore.drop_copy(u_path)
	var _w6 := SafeStore.write_atomic(u_path, "{broken_without_copy")
	var u_kept := TypedJsonStore.load_or_recover_unversioned(u_path, SafeStore.STRINGS)
	_ok("unversioned corrupt without copy quarantines and returns KEPT",
		u_kept.kind == TypedJsonStore.LoadOutcome.Kind.KEPT and not FileAccess.file_exists(u_path))

	var prof_path := work_dir + "/profile.json"
	var p1 := Profile.new(prof_path)
	_ok("Profile loads cleanly from empty path", p1.load_profile() and p1.can_save)
	p1.unlock_world("world_1")
	_ok("Profile saves via TypedJsonStore", p1.save())
	var p2 := Profile.new(prof_path)
	_ok("Profile round-trips saved world unlock", p2.load_profile() and p2.has_world("world_1"))

	var run_path := work_dir + "/run.json"
	var rs := RunStore.new(run_path)
	_ok("RunStore empty load succeeds", rs.load().is_empty() and rs.refusal.is_empty())
	var saved_doc := {"run_id": "m4b-test", "stage": 2, "class_id": "runner_gunner"}
	_eq("RunStore saves entrance via TypedJsonStore", rs.save(saved_doc), "")
	var rs2 := RunStore.new(run_path)
	var loaded := rs2.load()
	_ok("RunStore round-trips entrance document", String(loaded.get("run_id", "")) == "m4b-test" and int(loaded.get("stage", 0)) == 2)


func _check_flow_states() -> void:
	var dummy := Node3D.new()
	root.add_child(dummy)
	dummy.global_position = Vector3(12.0, 3.0, -4.0)
	var w := FlowStates.WardenState.new()
	w.reset_for_stage(true, dummy)
	_ok("WardenState enters GUARDING when sealed with node",
		w.phase == FlowStates.WardenState.Phase.GUARDING and w.is_sealed() and w.at == Vector3(12.0, 3.0, -4.0))
	_ok("WardenState hold transitions to HELD", w.hold() and w.is_held() and w.phase_name() == "held")
	_ok("WardenState wake transitions back to GUARDING", w.wake() and w.phase == FlowStates.WardenState.Phase.GUARDING)
	_ok("WardenState mark_sighted transitions to SIGHTED", w.mark_sighted() and w.is_sighted())
	_ok("WardenState engage(true) transitions to ENGAGED_EARLY", w.engage(true) and w.is_early() and w.is_engaged())
	_ok("WardenState engage(false) promotes ENGAGED_EARLY to ENGAGED", not w.engage(false) and not w.is_early() and w.is_engaged())
	w.begin_fall()
	_ok("WardenState begin_fall clears node and enters FALLING", w.is_falling() and w.node == null)
	w.finish_fall(1.2)
	_ok("WardenState finish_fall enters CLEAR with weight_wait",
		w.phase == FlowStates.WardenState.Phase.CLEAR and not w.step_weight_wait(0.5) and w.step_weight_wait(0.8))
	root.remove_child(dummy)
	dummy.free()

	var ex := FlowStates.ExitTransition.new()
	ex.begin_launch()
	ex.attach_seam_take()
	ex.step_flight(0.3)
	var snap := ex.trace_snapshot()
	_ok("ExitTransition seam_take snapshot tracks launch and flight",
		bool(snap["launched"]) and bool(snap["seam_take"]) and is_equal_approx(float(snap["flight"]), 0.3))
	_ok("ExitTransition finish_seam_take returns to LAUNCHED", ex.finish_seam_take() and ex.is_launched() and not ex.is_seam_take())
	_ok("ExitTransition flight_complete triggers past duration", not ex.flight_complete(0.6, true))
	ex.step_flight(0.4)
	_ok("ExitTransition flight_complete true once flight >= launch_flight", ex.flight_complete(0.6, true))
	ex.begin_ride_take(0.24)
	_ok("ExitTransition ride_take covers after ride_s", not ex.ride_covered(true))
	ex.step_flight(0.25)
	_ok("ExitTransition ride_covered and finish_ride_take reset to NONE",
		ex.ride_covered(true) and ex.finish_ride_take() and ex.mode == FlowStates.ExitTransition.Mode.NONE)

	var v := FlowStates.VictoryState.new()
	v.begin(2.5, {"hold": 1.0, "veil": 0.5, "play_out": true, "roams": 0.8})
	_ok("VictoryState begins in ROAMING with combined hold and play_out",
		v.phase == FlowStates.VictoryState.Phase.ROAMING and v.is_roaming(false) and is_equal_approx(v.left_s, 3.5))
	v.step(0.9)
	_ok("VictoryState steps from ROAMING to TELLING once play_out expires",
		v.phase == FlowStates.VictoryState.Phase.TELLING and not v.is_playing_out(false))
	v.cut(0.5)
	_ok("VictoryState cut trims hold and clears veil", is_equal_approx(v.hold_s, 0.5) and v.veil_s == 0.0)
	v.end_play_out(true)
	_ok("VictoryState end_play_out(true) marks LEAVING", v.phase == FlowStates.VictoryState.Phase.LEAVING and v.has_left())
	v.enter_ending_lap()
	_ok("VictoryState enter_ending_lap sets ENDING_LAP and INF",
		v.phase == FlowStates.VictoryState.Phase.ENDING_LAP and v.left_s == INF)

	var cs := FlowStates.ContinueSyncState.new()
	_ok("ContinueSyncState starts READY", cs.is_park_open_sync() and not cs.is_resuming())
	cs.begin_enter_stage()
	_ok("ContinueSyncState normal enter returns false on finish", not cs.finish_enter_stage() and cs.is_park_open_sync())
	cs.begin_resume()
	cs.begin_enter_stage()
	cs.note_park_due()
	_ok("ContinueSyncState resume enter marks entrance_due", cs.finish_enter_stage() and cs.is_resuming())
	var flags := cs.finish_resume()
	_ok("ContinueSyncState finish_resume flushes both flags and resets READY",
		bool(flags["park_due"]) and bool(flags["entrance_due"]) and cs.is_park_open_sync())

	var flow := Flow.new()
	_eq("Flow starts in TITLE phase", flow.state_name(), "title")
	_ok("Flow.in_play false in TITLE", not flow.in_play())
	flow.state = Flow.STAGE
	_ok("Flow state setter syncs typed Phase enum and in_play",
		flow.phase == Flow.Phase.STAGE and flow.state_name() == "stage" and flow.in_play())
	flow.state = Flow.VICTORY
	_ok("Flow VICTORY is not in_play", not flow.in_play() and flow.state_name() == "victory")
	flow.sealed = true
	_ok("Flow sealed compat property and trace_snapshot reflect public state",
		flow.sealed and not flow.engaged() and not bool(flow.trace_snapshot()["launched"]))
	flow.sealed = false
	_ok("Flow sealed compat clears cleanly", not flow.sealed)
	flow.free()


func _check_sfx_bank_loader() -> void:
	SfxBank.load_events()
	var missing_wav: Array[String] = []
	var bad_header: Array[String] = []
	for cue_key: Variant in SfxBank.TRIM_DB:
		var cue := String(cue_key)
		var path := SfxBank.BAKED_DIR + SfxBank.baked_name(cue) + ".wav"
		if not FileAccess.file_exists(path):
			if SfxBank.FILE_SOUNDS.has(cue):
				path = SfxBank.file_path(cue)
			elif cue in SfxBank.EVENT_CUES:
				path = SfxBank.event_path(cue)
		if not FileAccess.file_exists(path):
			missing_wav.append(cue)
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		var head := f.get_buffer(12) if f != null else PackedByteArray()
		if f != null:
			f.close()
		if head.size() != 12 or head.slice(0, 4).get_string_from_ascii() != "RIFF" or head.slice(8, 12).get_string_from_ascii() != "WAVE":
			bad_header.append(cue)
	_ok("every TRIM_DB cue resolves to an on-disk WAV (baked, foley, or event)", missing_wav.is_empty(), str(missing_wav.slice(0, 6)))
	_ok("every TRIM_DB WAV has a valid RIFF/WAVE header", bad_header.is_empty(), str(bad_header.slice(0, 6)))

	for cue: String in BAKED_SPOT_CUES:
		var baked_path := SfxBank.BAKED_DIR + SfxBank.baked_name(cue) + ".wav"
		var wav := SfxBank.stream(cue)
		_ok("SfxBank.stream(%s) loads newly baked 16-bit AudioStreamWAV" % cue,
			FileAccess.file_exists(baked_path) and is_instance_valid(wav)
			and wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.mix_rate == Harmony.RATE and not wav.data.is_empty())

	var file_pcm := SfxBank.file_samples("arena_lock_slam")
	var event_pcm := SfxBank.file_samples("land_thud")
	_ok("SfxBank.file_samples decodes FILE_SOUNDS and EVENT_CUES to non-empty PCM",
		not file_pcm.is_empty() and not event_pcm.is_empty())
	_ok("SfxBank.file_samples returns empty array for unknown stinger",
		SfxBank.file_samples("stinger:nonexistent_zone/missing_cue").is_empty())


func _check_shader_res(label: String, res: Shader) -> void:
	_ok("%s preloads from assets/shaders/" % label,
		res != null and res.resource_path.begins_with("res://assets/shaders/"))


func _check_extracted_shaders() -> void:
	for path: String in EXTRACTED_SHADERS:
		var sh := ResourceLoader.load(path) as Shader
		_ok("%s loads as Shader with spatial declaration" % path.get_file(),
			sh != null and not sh.code.is_empty() and sh.code.contains("shader_type spatial;"))

	var arch_static := ResourceLoader.load("res://assets/shaders/spillway_arch.gdshader") as Shader
	var arch_riding := ResourceLoader.load("res://assets/shaders/spillway_arch_riding.gdshader") as Shader
	var arch_inc := FileAccess.get_file_as_string("res://assets/shaders/spillway_arch.gdshaderinc")
	_ok("spillway_arch variants share spillway_arch.gdshaderinc with RIDES_PIECE toggle",
		arch_static != null and arch_riding != null
		and arch_static.code.contains("spillway_arch.gdshaderinc") and not arch_static.code.contains("#define RIDES_PIECE")
		and arch_riding.code.contains("spillway_arch.gdshaderinc") and arch_riding.code.contains("#define RIDES_PIECE")
		and arch_inc.contains("#ifdef RIDES_PIECE"))

	var island_mat := HighdraftFinishes.island_material()
	var catch_mat := HighdraftFinishes.catch_floor_material()
	var air_mat := HighdraftFinishes.thermal_air_material()
	_ok("HighdraftFinishes builders wire preloaded Shader resources",
		island_mat.shader == HighdraftFinishes.ISLAND_SHADER
		and catch_mat.shader == HighdraftFinishes.CATCH_FLOOR_SHADER
		and air_mat.shader == HighdraftFinishes.THERMAL_AIR_SHADER)

	var bolt_mat := World23ChunkCraft.build_lightning_bolt_material()
	var wake_mat := World23ChunkCraft.build_slipstream_wake_material(Color.CYAN)
	var aura_mat := World23ChunkCraft.build_electric_aura_material(Color.CYAN)
	_ok("World23ChunkCraft builders wire preloaded Shader resources",
		bolt_mat.shader == World23ChunkCraft.LIGHTNING_BOLT_SHADER
		and wake_mat.shader == World23ChunkCraft.SLIPSTREAM_WAKE_SHADER
		and aura_mat.shader == World23ChunkCraft.ELECTRIC_AURA_SHADER)

	var ride_mat := SpillwayScenery.w1_riding_material("dam_concrete") as ShaderMaterial
	_ok("SpillwayScenery.w1_riding_material uses W1_RIDING_SHADER",
		ride_mat != null and ride_mat.shader == SpillwayScenery.W1_RIDING_SHADER)

	var ring := Vfx.ring_view(0, Color.WHITE)
	var ring_mat := ring.material_override as ShaderMaterial
	_ok("Vfx.ring_view uses preloaded RING_SHADER", ring_mat != null and ring_mat.shader == Vfx.RING_SHADER)
	ring.free()

	_check_shader_res("HitLight.MARK_SHADER", HitLight.MARK_SHADER)
	_check_shader_res("HitLight.GLOW_SHADER", HitLight.GLOW_SHADER)
	_check_shader_res("PlayerFx.AURA_SHADER_RES", PlayerFx.AURA_SHADER_RES)
	_check_shader_res("PlayerFx.FLASH_SHADER_RES", PlayerFx.FLASH_SHADER_RES)
	_check_shader_res("CosmeticPresentation.PLATE_SHADER_RES", CosmeticPresentation.PLATE_SHADER_RES)
	_check_shader_res("CosmeticPresentation.CORE_DECAL_SHADER_RES", CosmeticPresentation.CORE_DECAL_SHADER_RES)
	_check_shader_res("CosmeticPresentation.COMPANION_PAINT_SHADER_RES", CosmeticPresentation.COMPANION_PAINT_SHADER_RES)
	_check_shader_res("HighdraftScenery.RUNNER_ASH_SHADER", HighdraftScenery.RUNNER_ASH_SHADER)
	_check_shader_res("HighdraftScenery.LANDING_PAD_SHADER", HighdraftScenery.LANDING_PAD_SHADER)


static func _remove_dir_recursive(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	var _begin := dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full := dir_path + "/" + entry
			if dir.current_is_dir():
				_remove_dir_recursive(full)
			else:
				var _rm_file := DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	var _rm_dir := DirAccess.remove_absolute(dir_path)
