extends Node

const PictureLayers := preload("res://src/core/picture_layers.gd")
const CoreLoadRing := preload("res://src/combat/core_load_ring.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Beacon := preload("res://src/core/beacon.gd")
const Worlds := preload("res://src/core/worlds.gd")
# Loaded at the last arena's door: they bring the far land, and none of that belongs at the title.
const ENDING_OWNERS := ["res://src/presentation/crater_scenery.gd", "res://src/presentation/ending_places.gd"]
const BuildBudget := preload("res://src/core/build_budget.gd")
const WorkerLine := preload("res://src/core/worker_line.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Scatter := preload("res://src/world/scatter.gd")
const Terrain := preload("res://src/world/terrain.gd")
const DeathLeavings := preload("res://src/world/death_leavings.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const CounterSign := preload("res://src/presentation/counter_sign.gd")
const ArmourMarks := preload("res://src/presentation/armour_marks.gd")
const ThrowMark := preload("res://src/presentation/throw_mark.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const GlideSail := preload("res://src/movement/glide_sail.gd")
const HordeMast := preload("res://src/world/horde_mast.gd")
const CodexStyle := preload("res://src/presentation/codex_style.gd")
const Combat := preload("res://src/combat/combat.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Foreman := preload("res://src/combat/foreman.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const ArrivalGates := preload("res://src/world/arrival_gates.gd")
const ShellBreak := preload("res://src/presentation/shell_break.gd")
const BallBreak := preload("res://src/presentation/ball_break.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")
const MachinePaint := preload("res://src/presentation/machine_paint.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const RamReady := preload("res://src/presentation/ram_ready.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const WayOutPaint := preload("res://src/presentation/way_out_paint.gd")
const StopWarning := preload("res://src/presentation/stop_warning.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const VaneRelay := preload("res://src/presentation/active_fx_relay.gd")
const PitHoistLook := preload("res://src/combat/pit_hoist_look.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
const HarpoonPhysicsRig := preload("res://src/presentation/harpoon_physics_rig.gd")
const SalvageCast := preload("res://src/combat/salvage_cast.gd")
const BrindleRider := preload("res://src/presentation/brindle_rider.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")
const FurnacePressure := preload("res://src/boss/furnace_pressure.gd")
const BrindleFall := preload("res://src/presentation/brindle_fall.gd")
const ArenaMindDress := preload("res://src/presentation/arena_mind_dress.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const World23ChunkCraft := preload("res://src/presentation/world23_chunk_craft.gd")
const WaveCross := preload("res://src/world/wave_cross.gd")
const RamWave := preload("res://src/build/ram_wave.gd")
const Accretion := preload("res://src/build/accretion.gd")
const MindHand := preload("res://src/combat/mind_hand.gd")
const WardenSwarm := preload("res://src/combat/warden_swarm.gd")
const WardenReactor := preload("res://src/combat/warden_reactor.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const SwingGantry := preload("res://src/presentation/swing_gantry.gd")
const Panels := preload("res://src/build/panels.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Parts := preload("res://src/build/parts.gd")
const Palette := preload("res://src/core/palette.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const PartFlight := preload("res://src/build/part_flight.gd")
const Hunts := preload("res://src/build/hunts.gd")
const TierMark := preload("res://src/build/tier_mark.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const EliteAttachmentMaterials := preload("res://src/combat/elite_attachment_materials.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Natural := preload("res://src/world/events/natural.gd")
const WorldFxKit := preload("res://src/presentation/world_fx/world_fx_kit.gd")
const WorldFxSpecs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const HighdraftFinishes := preload("res://src/presentation/highdraft_finishes.gd")
const PocketFog := preload("res://src/world/events/pocket_fog.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const Flood := preload("res://src/world/flood.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const Holds := preload("res://src/combat/holds.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Effects := preload("res://src/combat/effects.gd")
const ElementField := preload("res://src/build/element_field.gd")
const W50AssetHooks := preload("res://src/presentation/w50_asset_hooks.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Rival := preload("res://src/combat/rival.gd")
const ParkMachines := preload("res://src/world/park_machines.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const KillMark := preload("res://src/presentation/kill_mark.gd")
const LiftPulse := preload("res://src/combat/actives/lift_pulse.gd")
const CuttingTorch := preload("res://src/combat/actives/cutting_torch.gd")
const HitLight := preload("res://src/presentation/hit_light.gd")
const NoMarks := preload("res://src/presentation/no_marks.gd")
const StruckCream := preload("res://src/combat/struck_cream.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const WOG_SIGNAL_SHADER := preload("res://assets/materials/wog_signal.gdshader")
const CINDER_SHADER := preload("res://assets/materials/dig_stone/cinder.gdshader")
const CATCH_FLOOR_SHADER := preload("res://assets/materials/highdraft/catch_floor.gdshader")

const WORLD_KITS := {
	1: [
		preload("res://src/combat/chaser.gd"), preload("res://src/combat/lobber.gd"),
		preload("res://src/combat/hooker.gd"), preload("res://src/combat/mag_trapper.gd"),
		preload("res://src/combat/jolt_layer.gd"), preload("res://src/combat/plated_brute.gd"),
		preload("res://src/combat/ramp_flipper.gd"), preload("res://src/combat/boom_tender.gd"),
		preload("res://src/combat/reactor_relic.gd"), preload("res://src/combat/foreman.gd"),
		preload("res://src/combat/dispatcher.gd"), preload("res://src/combat/swatter.gd"),
		preload("res://src/combat/gyro_jammer.gd"), preload("res://src/combat/swarm_remnant.gd"),
		preload("res://src/combat/bola_thrower.gd"), preload("res://src/combat/deflector.gd"),
		preload("res://src/combat/netcaster.gd"), preload("res://src/combat/winch_drone.gd"),
		preload("res://src/combat/catch_trap.gd"), preload("res://src/combat/pit_jaw.gd"),
		preload("res://src/combat/miniboss.gd"), preload("res://src/combat/vault.gd"),
	],
	2: [
		preload("res://src/combat/burrower.gd"), preload("res://src/combat/drill_crew.gd"),
		preload("res://src/combat/lamp_swarm.gd"), preload("res://src/combat/pit_jaw.gd"),
		preload("res://src/combat/prop_crew.gd"), preload("res://src/combat/swarm_remnant.gd"),
		preload("res://src/combat/tail_loader.gd"), preload("res://src/combat/powder_car.gd"),
		preload("res://src/combat/foreman.gd"), preload("res://src/combat/plated_brute.gd"),
		preload("res://src/combat/catch_trap.gd"), preload("res://src/combat/dispatcher.gd"),
		preload("res://src/combat/lobber.gd"), preload("res://src/combat/deflector.gd"),
		preload("res://src/combat/mag_trapper.gd"), preload("res://src/combat/winch_drone.gd"),
		preload("res://src/combat/splitter.gd"), preload("res://src/combat/linker.gd"),
		preload("res://src/combat/miniboss.gd"), preload("res://src/combat/vault.gd"),
	],
	3: [
		preload("res://src/combat/kite_drone.gd"), preload("res://src/combat/gap_net.gd"),
		preload("res://src/combat/toller.gd"),
		preload("res://src/combat/gyro_jammer.gd"), preload("res://src/combat/deflector.gd"),
		preload("res://src/combat/line_cutter.gd"), preload("res://src/combat/anchor_crew.gd"),
		preload("res://src/combat/ballast_heavy.gd"), preload("res://src/combat/plated_brute.gd"),
		preload("res://src/combat/mag_trapper.gd"), preload("res://src/combat/swatter.gd"),
	],
}
const MIND_RIGS := [
	"res://assets/models/bosses/boss_mind_base.glb",
	"res://assets/models/bosses/boss_mind_kit.glb",
]
const WORLD_RIGS := {
	1: [
		"res://assets/models/world_one/enemy_foreman.glb",
		"res://assets/models/world_one/enemy_dispatcher.glb",
		"res://assets/models/world_one/enemy_splitter.glb",
		"res://assets/models/world_one/enemy_splitter_piece.glb",
		"res://assets/models/vfx/ordnance_lobber_mortar.glb",
		"res://assets/models/vfx/ordnance_sticky_satchel.glb",
		"res://assets/models/ally_husk/ally_clamp_shackle.glb",
		"res://assets/models/actives/act_cutting_torch_nozzle.glb",
		"res://assets/models/actives/act_glass_lance_spear.glb",
		"res://assets/models/actives/act_lift_pulse_coil.glb",
		"res://assets/models/actives/act_quake_knock_hammer.glb",
		"res://assets/models/actives/act_scrap_rocket_pod.glb",
		"res://assets/models/actives/act_silo_battery_missile.glb",
	],
	2: [
		"res://assets/models/world_two/enemy_burrower.glb",
		"res://assets/models/world_two/enemy_drill_crew.glb",
		"res://assets/models/world_two/enemy_lamp_swarm.glb",
		"res://assets/models/world_two/enemy_pit_jaw.glb",
		"res://assets/models/world_two/enemy_prop_crew.glb",
		"res://assets/models/world_one/enemy_foreman.glb",
		"res://assets/models/world_one/enemy_dispatcher.glb",
		"res://assets/models/world_one/enemy_linker.glb",
		"res://assets/models/world_one/enemy_splitter.glb",
		"res://assets/models/world_one/enemy_splitter_piece.glb",
		"res://assets/models/world_one/enemy_swarm_remnant.glb",
		"res://assets/models/world_one/enemy_miniboss.glb",
		"res://assets/models/world_one/enemy_vault.glb",
		"res://assets/models/world_props/w2_dig_bore_thumper.glb",
		"res://assets/models/vfx/boss_shutter_vent.glb",
		"res://assets/models/vfx/ordnance_lobber_mortar.glb",
		"res://assets/models/vfx/ordnance_sticky_satchel.glb",
		"res://assets/models/ally_husk/ally_clamp_shackle.glb",
		"res://assets/models/actives/act_cutting_torch_nozzle.glb",
		"res://assets/models/actives/act_glass_lance_spear.glb",
		"res://assets/models/actives/act_lift_pulse_coil.glb",
		"res://assets/models/actives/act_quake_knock_hammer.glb",
		"res://assets/models/actives/act_scrap_rocket_pod.glb",
		"res://assets/models/actives/act_silo_battery_missile.glb",
	],
	3: MIND_RIGS + [
		"res://assets/models/bosses/mind_hand.glb",
		"res://assets/models/vfx/boss_shutter_vent.glb",
		"res://assets/models/vfx/ordnance_lobber_mortar.glb",
		"res://assets/models/vfx/ordnance_sticky_satchel.glb",
		"res://assets/models/ally_husk/ally_clamp_shackle.glb",
		"res://assets/models/actives/act_cutting_torch_nozzle.glb",
		"res://assets/models/actives/act_glass_lance_spear.glb",
		"res://assets/models/actives/act_lift_pulse_coil.glb",
		"res://assets/models/actives/act_quake_knock_hammer.glb",
		"res://assets/models/actives/act_scrap_rocket_pod.glb",
		"res://assets/models/actives/act_silo_battery_missile.glb",
	],
}
const WORLD_FIRST_SHADERS := {
	3: "mind_shaders",
}
const BOSS_DRAWS := {
	"brindle": ["brindle_status"],
	"waking": ["vent"],
	"mind": ["vent", "mind_shaders"],
}
const WORLD_EFFECTS := {
	2: {"shader": CINDER_SHADER, "sources": [PocketFog, CaveIns, SwingGantry], "views": [PitHoistLook]},
	3: {"shader": CATCH_FLOOR_SHADER, "sources": [HighdraftFx], "net_deck": true, "chunks": true},
}
const VENT_GLB := "res://assets/models/vfx/boss_shutter_vent.glb"

const WORLD_EXTRA_GLBS := {
	1: [
		"res://assets/models/world_props/w1_sluice_gauge_tower.glb",
		"res://assets/models/world_one/enemy_linker.glb",
		"res://assets/models/world_one/enemy_miniboss.glb",
		"res://assets/models/world_one/enemy_reactor.glb",
		"res://assets/models/world_one/enemy_swarm_remnant.glb",
		"res://assets/models/world_one/enemy_vault.glb",
	],
	2: [
		"res://assets/models/vfx/boss_shutter_vent.glb",
		"res://assets/models/world_props/w2_dig_bore_thumper.glb",
		"res://assets/models/world_two/enemy_burrower.glb",
		"res://assets/models/world_two/enemy_drill_crew.glb",
		"res://assets/models/world_two/enemy_lamp_swarm.glb",
		"res://assets/models/world_two/enemy_pit_jaw.glb",
		"res://assets/models/world_two/enemy_prop_crew.glb",
	],
	3: [
		"res://assets/models/vfx/boss_shutter_vent.glb",
		"res://assets/models/world_props/w3_highdraft_wind_pylon.glb",
		"res://assets/models/world_three/enemy_anchor_crew.glb",
		"res://assets/models/world_three/enemy_ballast_heavy.glb",
		"res://assets/models/world_three/enemy_gap_net.glb",
		"res://assets/models/world_three/enemy_gap_net_curtain.glb",
		"res://assets/models/world_three/enemy_kite_drone.glb",
		"res://assets/models/world_three/enemy_line_cutter.glb",
	],
}
const WORLD_LANDMARKS := {
	1: ["sluice_gauge_tower"],
	2: ["dig_bore_thumper"],
	3: ["highdraft_wind_pylon"],
}
const FIRSTS := ["scrap_pickup", "armour_read", "synergy_ring", "arc_mark", "hero_chunks", "glide_sail", "horde_mast", "grapple_mark"]
const EXTRA_FX_PER_FRAME := 2
const EXTRA_MATS_PER_FRAME := 4
const EXTRA_CLIPS_PER_FRAME := 4
const EXTRA_CPU_ITEMS_PER_FRAME := 8
const PREFETCH_AHEAD := 4
# So many of a list go to the driver in one picture while somebody looks, once it has shown that it knows them already.
# Each is about five compiles, and physics needs the same threads.
const TOGETHER_MOST := 8
# An answer after so many pictures did not have to wait for a compile.
const AT_ONCE_PICTURES := 3
const OUT_OF_SIGHT := Vector3(0.0, -10000.0, 0.0)

static var _warm := {}
static var _stood := {}
static var _held := {}
static var _loading: Array[String] = []
static var _firsts_done := false
static var _kept: Array[Material] = []
static var _glows: Array[Material] = []
static var _stage_kept: Array[Material] = []
# Headless runs do all that a drawn game does here, so that a tool or a test sees what stands ready for a fight.
static var _as_drawn := false

var ctx
var _queue: Array = []
var _to_stand: Array = []
var _standing: Array[String] = []
var _first_queue: Array = []
var _shown: Array[Node3D] = []
var _scheduled := {}
var _extra_queue: Array = []
# What the next park draws. This park is ready without it, and no cover stays shut for it.
var _later_queue: Array = []
# The lists asked for so far. Each keeps its materials, and those keep what the driver made. A shader written in code is
# a copy in there: the real one still has to be asked for, but the driver finds it in its own store.
var _lists: Array[FirstMeshes] = []
var _asked_meshes: Array[RID] = []
var _pending_stage := 0
var _first_total := 0
var _preparing := false
var _spawn_materials := {}
var _ahead_stage := 0
var _line := WorkerLine.new()
var _ahead_materials := {}
var _shown_frame := -1
# Views stand there without being drawn, and are only let go when the driver has made what they asked for.
var _undrawn := false
var _waits := false
var _shown_covered := false
# What the driver had been asked for before the views in `_shown` were hung up.
var _compiles_before := 0
# The driver knew all of the last ones.
var _known := false
var _together := 1
var _asked_frame := -1
# Meshes went to the driver behind a cover, and nobody has waited for them yet.
var _unanswered := false
# Asked for behind the cover of a first start. They stand until the driver is done.
var _parked: Array[Node3D] = []
var _piece_mat: StandardMaterial3D


static func reset_for_tests() -> void:
	settle()
	_warm.clear()
	_stood.clear()
	_held.clear()
	_loading.clear()
	_firsts_done = false
	_kept.clear()
	_glows.clear()
	_stage_kept.clear()
	_as_drawn = false


static func play_as_drawn() -> void:
	_as_drawn = true


static func _drawn() -> bool:
	return _as_drawn or not AppShell.headless()


static func _live() -> bool:
	return _drawn() and not SimClock.ticks


# Everything the driver was ever asked for, but for the second, tuned versions, which no picture waits for.
static func _compiles() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))


static func _frame() -> int:
	return Engine.get_process_frames() if AppShell.headless() else Engine.get_frames_drawn()


static func hook(ctx_ref) -> void:
	if ctx_ref == null:
		return
	var node := new()
	node.name = "BakeWarm"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node.ctx = ctx_ref
	ctx_ref.root.add_child(node)
	ctx_ref.events.stage_entered.connect(node._on_stage_entered)
	if _live():
		ctx_ref.events.boss_arena_entered.connect(Threat.Painter.prepare_lane.bind(node))
		ctx_ref.events.boss_arena_entered.connect(node.queue_ending)
	if _live() and ctx_ref.flow != null and ctx_ref.flow.state_name() in ["title", "class_select"]:
		node._queue_stage_extras(0)
		# Fetch the first park's models as the deck comes together.
		var world: int = ctx_ref.stages.world_of(1)
		var rigs: Array = WORLD_RIGS.get(world, []) if EnemyMotion.active() else []
		for path in rigs + WORLD_EXTRA_GLBS.get(world, []):
			if path != VENT_GLB and path not in MIND_RIGS and not node._extra_has_path(path):
				node._extra_queue.append({"kind": "glb", "path": path})


# The ending is built in one frame after the last fight. Its files are fetched and its shaders
# made at the arena door, so the fight covers the loading and the compiling.
func queue_ending() -> void:
	var stages: Object = ctx.stages
	if _scheduled.has("ending") or not stages.call("is_run_last", ctx.run.stage) or not Worlds.is_final(ctx.stages.world_of(ctx.run.stage)):
		return
	_scheduled["ending"] = true
	var shaders := {}
	for owner: String in ENDING_OWNERS:
		var script: Script = load(owner)
		for path: String in script.call("files") + script.call("shaders"):
			_extra_queue.append({"kind": "glb_hold", "path": path})
		for path: String in script.call("shaders"):
			shaders[path] = true
	for path: String in shaders:
		_extra_queue.append({"kind": "paint", "path": path})
	set_process(true)


func prepare_first_park() -> void:
	# The horde pool is cleared on stage entry. Save the live enemy bodies
	# for that point and submit the shared views under the deck instead.
	_preparing = true
	var row: Dictionary = ctx.stages.of(1)
	_ask_lists_up_to(1)
	queue_row_extras(row, ctx.stages.world_of(1))
	if not _firsts_done and _first_queue.is_empty():
		_first_queue = firsts()
	set_process(true)


# A saved run waits behind the title: the machines of its park are made there, and their materials stay until that park
# is entered. The pilot's own shells wait for the run, which knows the pilot.
func prepare_park(stage: int) -> void:
	if _ahead_stage == stage or _pending_stage > 0:
		return
	_ahead_stage = stage
	_preparing = true
	_queue_stage(stage)


func _batch_count() -> int:
	return _queue.size() + _first_queue.size() + _extra_queue.size() + _shown.size()


func first_batches() -> Vector2i:
	return Vector2i(maxi(0, _first_total - _batch_count()), _first_total)


func _on_stage_entered(stage: int, _retry: bool) -> void:
	_spawn_materials.clear()
	if stage != _ahead_stage:
		_ahead_materials.clear()
	if SimClock.ticks and not Terrain.threaded_in_bot_runs:
		return
	if _live():
		# A direct start can select another stage in the same frame.
		_pending_stage = stage
		set_process(true)
		return
	_queue_stage(stage)


func _queue_stage(stage: int) -> void:
	for row in ctx.stages.DEFS:
		if row["stage"] == stage:
			var world := int(row.get("world", 0))
			var live_pacing: bool = _live()
			# The horde pool drops its distant models between fights.
			var pool := HordePool.for_root(ctx.root) as HordePool if live_pacing else null
			var boss := ""
			if live_pacing and ctx != null and ctx.flow != null and ctx.stages.BOSS != "" and ctx.stages.is_world_last(stage):
				var boss_row: Dictionary = ctx.flow.boss_row(world)
				if boss_row.get("built", false):
					boss = String(boss_row.kind)
			var kinds := _stage_kinds(row, boss)
			_to_stand = kinds.filter(func(kind) -> bool:
				return kind not in _standing and (not _stood.has(kind) or (pool != null and not pool.has_dressing(kind))))
			var draws: Array = BOSS_DRAWS.get(boss, [])
			for item in WORLD_KITS.get(world, []) + (WORLD_RIGS.get(world, []) if EnemyMotion.active() else []):
				if live_pacing and item is Script and kind_of(item) not in kinds:
					continue
				if live_pacing and item is String:
					if item == VENT_GLB and "vent" not in draws:
						continue
					if item in MIND_RIGS and "mind_shaders" not in draws:
						continue
				var owed: bool = not _warm.has(item) or (item is Script and _owed_kind(item) != "")
				if owed and not _queue.has(item):
					_queue.append(item)
			if not _firsts_done and _first_queue.is_empty():
				_first_queue = firsts()
			var world_shader: String = String(WORLD_FIRST_SHADERS.get(world, ""))
			if not world_shader.is_empty() and (not live_pacing or world_shader in draws):
				warm_mind_shaders()
				if not _first_queue.has(world_shader) and not _warm.has(world_shader):
					_first_queue.push_front(world_shader)
			for kind_name in _to_stand:
				var kit := kit_of(String(kind_name))
				if kit != null and not _queue.has(kit):
					_queue.append(kit)
			if live_pacing:
				_ask_lists_up_to(stage)
				queue_row_extras(row, world, boss)
				_ask_list(stage + 1, _later_queue)
			if not is_warmed() or not _later_queue.is_empty():
				set_process(true)
			return


# What a park draws is asked for while the park before it is played. Who starts further on asks for all lists until there.
func _ask_lists_up_to(stage: int) -> void:
	# Whoever was quick has left the park before its rest was asked for. What a park further on draws still waits.
	var due := func(step: Dictionary) -> bool: return step["stage"] <= stage
	_extra_queue = _later_queue.filter(due) + _extra_queue
	_later_queue = _later_queue.filter(func(step: Dictionary) -> bool: return not due.call(step))
	for at in range(1, stage + 1):
		_ask_list(at, _extra_queue)


func _ask_list(stage: int, queue: Array) -> void:
	var map_id := _map_of(stage)
	var path := FirstMeshes.of_park(map_id)
	if map_id == "" or _scheduled.has(path) or not ResourceLoader.exists(path):
		return
	_scheduled[path] = true
	queue.append({"kind": "meshes", "path": path, "first": true, "stage": stage})


func _map_of(stage: int) -> String:
	for row: Dictionary in ctx.stages.DEFS:
		if row["stage"] == stage:
			return String(row.get("map", ""))
	return ""


# The kind this script still has to stand for, or nothing.
func _owed_kind(kit: Script) -> String:
	for kind: String in _to_stand:
		if kit_of(kind) == kit:
			return kind
	return ""


func _stage_kinds(row: Dictionary, boss := "") -> Array:
	var kinds := ParkMachines.kinds(row, ctx.stages, boss)
	if not ctx.terrain is Terrain:
		return kinds
	var park = ctx.terrain.map_for(row.stage).get("park")
	if park is Dictionary:
		for event in park.event_rows:
			var kind := String(event.effect.get("miniboss", ""))
			if kind != "" and kind not in kinds:
				kinds.append(kind)
	return kinds


func _queue_stage_extras(world: int, family: String = "", boss: String = "", map_id: String = "") -> void:
	if not is_inside_tree():
		return
	if not _scheduled.has("build_cpu"):
		_scheduled["build_cpu"] = true
		var panel_ids := Panels.ids()
		for i in range(0, panel_ids.size(), EXTRA_CPU_ITEMS_PER_FRAME):
			_extra_queue.append({"kind": "panels_cpu", "ids": panel_ids.slice(i, i + EXTRA_CPU_ITEMS_PER_FRAME)})
		_extra_queue.append({"kind": "gears_cpu"})
		var part_ids := Parts.ids()
		for i in range(0, part_ids.size(), EXTRA_CPU_ITEMS_PER_FRAME):
			_extra_queue.append({"kind": "parts_cpu", "ids": part_ids.slice(i, i + EXTRA_CPU_ITEMS_PER_FRAME)})
	if not _scheduled.has("enemy_clips_cpu"):
		_scheduled["enemy_clips_cpu"] = true
		var clip_keys := EnemyClips.ROWS.keys()
		for i in range(0, clip_keys.size(), EXTRA_CLIPS_PER_FRAME):
			_extra_queue.append({"kind": "clips_cpu", "keys": clip_keys.slice(i, i + EXTRA_CLIPS_PER_FRAME)})
	if not _scheduled.has("combat_holds"):
		_scheduled["combat_holds"] = true
		var paths := W50AssetHooks.warm_paths()
		paths.push_front(HeroAssets.CHUNKS_PATH)
		for path in paths:
			if ResourceLoader.exists(path) and not _held.has(path) and not _extra_has_path(path):
				_extra_queue.append({"kind": "glb_hold", "path": path})
	if world <= 0:
		return

	var extra_glbs: Array = WORLD_EXTRA_GLBS.get(world, [])
	var draws: Array = BOSS_DRAWS.get(boss, [])
	var needs_vent := "vent" in draws
	for glb_path in extra_glbs:
		if glb_path == VENT_GLB and not needs_vent:
			continue
		if not _warm.has(glb_path) and not _extra_has_path(glb_path):
			_extra_queue.append({"kind": "glb", "path": glb_path})
	if not _scheduled.has("threat_env"):
		_scheduled["threat_env"] = true
		_extra_queue.append({"kind": "threat_env"})
	# An elite wears its crest on its way in, on its head, and off its wreck.
	for affix: String in EliteAffixes.biome_ids(world):
		if not _scheduled.has("elite_" + affix):
			_scheduled["elite_" + affix] = true
			_extra_queue.append({"kind": "elite", "id": affix, "path": EliteAffixes.crown_path(affix)})
	if map_id in Natural.FOAM_PARKS and not _scheduled.has("flood"):
		_scheduled["flood"] = true
		_extra_queue.append({"kind": "flood"})
	if boss != "" and not _scheduled.has("boss_meshes_" + boss):
		_scheduled["boss_meshes_" + boss] = true
		_extra_queue.append({"kind": "meshes", "path": FirstMeshes.of_boss(boss)})
	if needs_vent and extra_glbs.has(VENT_GLB) and not _scheduled.has("extra_vent"):
		_scheduled["extra_vent"] = true
		_extra_queue.append({"kind": "vent"})
	for lid in WORLD_LANDMARKS.get(world, []):
		var lm_key := "extra_landmark_" + String(lid)
		if not _scheduled.has(lm_key):
			_scheduled[lm_key] = true
			_extra_queue.append({"kind": "landmark", "id": String(lid)})
	if not _scheduled.has("stage_extra_props_" + map_id):
		_scheduled["stage_extra_props_" + map_id] = true
		_extra_queue.append({"kind": "stage_props", "map": map_id})
	var world_key := "wave_world_%d" % world
	if not _scheduled.has(world_key):
		_scheduled[world_key] = true
		var materials := _world_materials(world)
		if not materials.is_empty():
			_extra_queue.append({"kind": "wave_mats", "mats": materials})
		for source: GDScript in WORLD_EFFECTS.get(world, {}).get("views", []):
			_extra_queue.append({"kind": "views", "of": source})
	if not _scheduled.has("wave_shaders"):
		_scheduled["wave_shaders"] = true
		_extra_queue.append({"kind": "wave_holds"})
		var wave_mats := _collect_wave_materials(false)
		for i in range(0, wave_mats.size(), EXTRA_MATS_PER_FRAME):
			_extra_queue.append({"kind": "wave_mats", "mats": wave_mats.slice(i, i + EXTRA_MATS_PER_FRAME)})
		var fx_ids := FxLibrary.SPECS.keys()
		for i in range(0, fx_ids.size(), EXTRA_FX_PER_FRAME):
			_extra_queue.append({"kind": "wave_fx", "ids": fx_ids.slice(i, i + EXTRA_FX_PER_FRAME)})
	if family == "swarm" and not _scheduled.has("misc_swarm_pool"):
		_scheduled["misc_swarm_pool"] = true
		_extra_queue.append({"kind": "combat_group", "id": "misc_swarm_pool"})
	if family == "reactor" and not _scheduled.has("misc_reactor_sheet"):
		_scheduled["misc_reactor_sheet"] = true
		_extra_queue.append({"kind": "combat_group", "id": "misc_reactor_sheet"})
	if "brindle_status" in draws and not _scheduled.has("brindle_status"):
		_scheduled["brindle_status"] = true
		_extra_queue.append({"kind": "combat_group", "id": "brindle_status"})
	if not _scheduled.has("combat_extras"):
		_scheduled["combat_extras"] = true
		# A weapon's pod is dressed as it is picked up, so the dressed model is drawn here, not the file.
		for id: String in ActiveDefs.ROWS:
			var kind: Script = ActiveDefs.ROWS[id].kind
			_extra_queue.append({"kind": "active", "id": id, "path": String(kind.get_script_constant_map().get("MODEL_PATH", ""))})
		for group_id in ["enemy_status", "element_field_0", "element_field_1", "panel_sils", "roll_warm_panels"]:
			_extra_queue.append({"kind": "combat_group", "id": group_id})
		for group_id in ["roll_warm_chunks_0", "roll_warm_chunks_1", "roll_warm_chunks_2", "enemy_motion_core"]:
			_extra_queue.append({"kind": "combat_group", "id": group_id})
		for wpath in W50AssetHooks.warm_paths():
			if ResourceLoader.exists(wpath):
				_extra_queue.append({"kind": "w50_prop", "path": wpath})
		for group_id in [
			"fx_element_0", "fx_element_1", "fx_element_2", "fx_element_3",
			"fx_effects", "fx_shells", "fx_foreman", "fx_loose", "fx_dressing", "fx_horde", "fx_steam", "fx_line",
			"fx_armour", "fx_consumables", "fx_player_0", "fx_player_1", "fx_player_2", "fx_player_3", "fx_vfx",
			"fx_accretion", "fx_scrap", "fx_machine_wave",
			"crafted_chunks_0", "crafted_chunks_1", "crafted_chunks_2", "crafted_chunks_3",
			"hero_chunks_hull", "misc_harpoon", "misc_word_ring",
		]:
			_extra_queue.append({"kind": "combat_group", "id": group_id})

	var pilot_id: String = String(ctx.run.class_id()) if ctx != null and ctx.run != null and ctx.run.has_method("class_id") else "runner_gunner"
	if pilot_id.is_empty() or _preparing:
		return
	var shell_key := "shell_" + pilot_id
	if not _scheduled.has(shell_key):
		_scheduled[shell_key] = true
		var live_ha := _live_hero_assets()
		var shell_paths: Array[String] = live_ha.shell_warm_paths_for(pilot_id) if live_ha != null else HeroAssets.shell_warm_paths(pilot_id)
		for spath in shell_paths:
			if not _held.has(spath) and not _extra_has_path(spath):
				_extra_queue.append({"kind": "glb_hold", "path": spath})
		for group_id in ["shell_step_0_core", "shell_step_0_pod", "shell_step_0_cockpit", "shell_step_1", "shell_step_2", "shell_step_3", "shell_step_4"]:
			_extra_queue.append({"kind": "combat_group", "id": group_id})


# What the stage of this row draws besides its machines.
func queue_row_extras(row: Dictionary, world: int, boss := "") -> void:
	_queue_stage_extras(world, String(row.get("warden_family", "")), boss, String(row.get("map", "")))
	if bool(row.get("readiness_ring", true)) and not _scheduled.has("ring_line"):
		_scheduled["ring_line"] = true
		_extra_queue.append({"kind": "ring_line"})


func queue_stage_extras(world: int, family: String = "", boss: String = "") -> void:
	_queue_stage_extras(world, family, boss)
	set_process(true)


func extra_queue_tags() -> Array[String]:
	var out: Array[String] = []
	for step in _extra_queue + _later_queue:
		if not (step is Dictionary):
			continue
		var kind := String(step.get("kind", ""))
		var detail := str(step.get("id", step.get("path", "")))
		out.append("%s:%s" % [kind, detail] if not detail.is_empty() else kind)
	return out


func _live_hero_assets() -> Node:
	var pres: Node = ctx.root.get_node_or_null("Presentation") if ctx != null and ctx.root != null else null
	if pres == null:
		return null
	var ha: Variant = pres.get("hero_assets")
	return ha if ha is Node and is_instance_valid(ha) and ha.has_method("warm_shell_step_for") else null


func _extra_has_path(path: String) -> bool:
	for step in _extra_queue:
		if step is Dictionary and step.get("path", "") == path:
			return true
	return false


func _extra_piece_material() -> StandardMaterial3D:
	if _piece_mat == null:
		_piece_mat = Palette.solid(Palette.COBALT, 1.4)
		_piece_mat.metallic = 0.36
		_piece_mat.roughness = 0.60
		_piece_mat.albedo_texture = Palette.painted_texture(128)
		_piece_mat.uv1_triplanar = true
		_piece_mat.uv1_scale = Vector3.ONE * 3.0
		_piece_mat.vertex_color_use_as_albedo = true
	return _piece_mat


func _make_extra_holder(tag: String) -> Node3D:
	var holder := Node3D.new()
	holder.name = "StageExtraWarm_" + tag
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.position = Vector3(0.0, -150.0, 0.0)
	add_child(holder)
	return holder


func _position_extra_holder(holder: Node3D) -> bool:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.is_inside_tree():
		holder.global_position = cam.global_position - cam.global_basis.z * 8.0
		holder.scale = Vector3.ONE * 0.001
		return true
	return false


func _step_extra(step: Dictionary) -> Node3D:
	match String(step.get("kind", "")):
		"panels_cpu":
			for pid in step["ids"]:
				ScrapField.ground_plate(String(pid))
			return null
		"gears_cpu":
			for kind in ["cross_split", "spiral_wave", "chain_arc", "weapon", "mobility", "class", "milestone", "stat"]:
				CraftedGear.part_mesh(kind, kind)
			return null
		"parts_cpu":
			for id in step["ids"]:
				Accretion.warm_part_mesh(String(id))
			return null
		"clips_cpu":
			for k in step["keys"]:
				EnemyClips.library(String(k))
			return null
		"glb":
			warm(String(step["path"]))
			return null
		"glb_hold":
			var gp := String(step["path"])
			if not _held.has(gp) and ResourceLoader.exists(gp):
				_held[gp] = load(gp)
			return null
		"meshes":
			if ResourceLoader.exists(String(step["path"])):
				# What this park draws goes before its other steps, what its boss adds after them.
				if step.get("first", false):
					_extra_queue = _list_steps(String(step["path"])) + _extra_queue
				else:
					_extra_queue.append_array(_list_steps(String(step["path"])))
			return null
		"mesh_paints":
			var list: FirstMeshes = step["of"]
			for i in range(int(step["from"]), int(step["to"])):
				list.read_paint(i)
			return null
		"mesh":
			var list: FirstMeshes = step["of"]
			_asked_meshes.append(list.ask(int(step["id"])))
			return null
		"paint":
			# Never drawn: standing in the world is enough for the shader to compile, off the frame.
			var held := load(String(step["path"]))
			var paint := held as Material
			if paint == null:
				paint = ShaderMaterial.new()
				(paint as ShaderMaterial).shader = held
			var box := BoxMesh.new()
			box.material = paint
			var view := MeshInstance3D.new()
			view.mesh = box
			view.visible = false
			add_child(view)
			return null
		"threat_env":
			Threat.Painter.prepare_lane(self)
			return Threat.Painter.mount_warm_env(self)
		"elite":
			var affix := String(step["id"])
			var holder := _make_extra_holder("elite")
			_add_warm_views(holder, [ArrivalGates.warm_view(affix), ShellBreak.warm_crest(EliteAffixes.crown_mesh(affix)), CounterSign.warm_view()])
			var rig := EliteAffixes.attach_affix_rig(holder, affix)
			_stage_kept.append((rig.get_node("AffixAura") as MeshInstance3D).material_override)
			_uncull(holder)
			return holder
		"flood":
			var holder := _make_extra_holder("flood")
			var surface := Natural.WaterSurface.new()
			surface.vertices = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.FORWARD])
			Natural.EventGround.mesh_surface(surface, PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]))
			var water := MeshInstance3D.new()
			water.mesh = surface.mesh
			water.material_override = Natural.FloodWater.material(Vector2.ZERO, Vector2.ONE, 0.0, 1.0)
			# Keep the water's shader alive between this draw and
			# the first flood, just as for the other temporary combat views.
			_add_warm_views(holder, [water])
			var ink := ShaderMaterial.new()
			ink.shader = Natural.Crest
			ink.set_shader_parameter("foam", Natural.FOAM)
			var thin := Palette.unshaded(Palette.HAZARD) as StandardMaterial3D
			Natural.EventGround.see_through(thin)
			var edge: ShaderMaterial = Natural.EventGround.edge_line(Palette.HAZARD, {"at": Vector3.ZERO, "yaw": 0.0, "half": Vector2.ONE})
			for mat in [ink, Palette.unshaded(Palette.SANDSTONE), thin, edge]:
				var mark := MeshInstance3D.new()
				mark.mesh = surface.mesh
				mark.material_override = mat
				mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_add_warm_views(holder, [mark])
			for id in WorldFxSpecs.all_sets()[Natural.FOAM_SET]:
				var foam := WorldFxKit.build(id)
				foam.position.y = -10000.0
				foam.top_level = true
				foam.process_mode = Node.PROCESS_MODE_ALWAYS
				foam.emitting = true
				foam.preprocess = 0.05
				_add_warm_views(holder, [foam])
			_uncull(holder)
			return holder
		"ring_line":
			var holder := _make_extra_holder("ring")
			_add_warm_views(holder, [Beacon.warm_view()])
			_uncull(holder)
			return holder
		"vent":
			var wp := load("res://src/boss/weak_part.gd") as GDScript
			if wp == null:
				return null
			var vent = wp.instantiate_vent_model()
			if vent == null:
				return null
			var holder := _make_extra_holder("vent")
			holder.add_child(vent)
			_uncull(holder)
			return holder
		"landmark":
			var ct := load("res://src/world/contraptions.gd") as GDScript
			if ct == null:
				return null
			var lm = ct.instantiate_landmark(String(step["id"]))
			if lm == null:
				return null
			var holder := _make_extra_holder("lm")
			holder.add_child(lm)
			_uncull(holder)
			return holder
		"stage_props":
			var holder := _make_extra_holder("props")
			var plate_mesh := PanelShell.plate_mesh("tile")
			if plate_mesh != null:
				var plate_mi := MeshInstance3D.new()
				plate_mi.mesh = ScrapField.ground_plate(String(Panels.ids()[0])) if not Panels.ids().is_empty() else plate_mesh
				holder.add_child(plate_mi)
				var mmi := MultiMeshInstance3D.new()
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = plate_mesh
				mm.instance_count = 1
				mm.set_instance_transform(0, Transform3D.IDENTITY)
				mm.set_instance_color(0, Color.WHITE)
				mmi.multimesh = mm
				holder.add_child(mmi)
			if ctx != null and ctx.terrain != null:
				var slots := {}
				for row in Scatter.park_rows(ctx.terrain.map()):
					if slots.has(row.slot):
						continue
					slots[row.slot] = true
					var batch := MultiMeshInstance3D.new()
					batch.multimesh = MultiMesh.new()
					batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
					batch.multimesh.mesh = BoxMesh.new()
					batch.multimesh.instance_count = 1
					batch.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
					batch.material_override = Palette.slot_material(row.slot)
					batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					holder.add_child(batch)
			var piece_mat := _extra_piece_material()
			var crafted := MeshInstance3D.new()
			crafted.mesh = CraftedGear.part_mesh("stat", "stat")
			crafted.material_override = piece_mat
			holder.add_child(crafted)
			# A part on its own way to the ball, taken from an open cache or a guard at full speed.
			for part_id in ["stat"] + Hunts.parts():
				var flight := PartFlight.new()
				flight.dress(part_id)
				holder.add_child(flight)
			ParkProps.warm_finishes(holder, crafted.mesh, step.get("map", ""))
			InkOutline.apply(crafted, "pilot")
			for rarity in ["rare", "relic"]:
				var foot := TierMark.foot(rarity, piece_mat)
				if foot != null:
					holder.add_child(foot)
			_uncull(holder)
			return holder
		"views":
			var holder := _make_extra_holder("views")
			_add_warm_views(holder, step["of"].warm_views())
			_uncull(holder)
			return holder
		"wave_holds":
			var holder := _make_extra_holder("holds")
			holder.add_child(Holds.warm_view())
			holder.add_child(Holds.warm_bracket())
			_uncull(holder)
			return holder
		"wave_mats":
			var holder := _make_extra_holder("wmats")
			var quad := QuadMesh.new()
			quad.size = Vector2(0.25, 0.25)
			var box := BoxMesh.new()
			box.size = Vector3(0.25, 0.25, 0.25)
			for entry in step["mats"]:
				var mat: Material = entry["mat"]
				if mat == null:
					continue
				if not _stage_kept.has(mat):
					_stage_kept.append(mat)
				holder.add_child(_warm_entry_view(entry, box, quad))
			_uncull(holder)
			return holder
		"wave_fx":
			var holder := _make_extra_holder("wfx")
			for fx_id in step["ids"]:
				var gp := FxLibrary.build(String(fx_id))
				if gp != null:
					gp.one_shot = false
					gp.explosiveness = 1.0
					gp.local_coords = true
					gp.visible = true
					gp.amount = mini(gp.amount, 2)
					gp.amount_ratio = 1.0
					gp.preprocess = 0.05
					gp.process_mode = Node.PROCESS_MODE_ALWAYS
					gp.emitting = true
					holder.add_child(gp)
					gp.restart()
					gp.emit_particle(Transform3D.IDENTITY, Vector3.UP * 0.2, Color.WHITE, Color.WHITE, GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)
			_uncull(holder)
			return holder
		"w50_prop":
			var wp_path := String(step["path"])
			var holder := _make_extra_holder("w50")
			W50AssetHooks.warm_one(holder, wp_path)
			_uncull(holder)
			return holder
		"combat_group":
			return _step_combat_group(String(step["id"]))
		"active":
			var model: Node3D = ActiveDefs.ROWS[step["id"]].kind.instantiate_model()
			if model == null:
				return null
			var holder := _make_extra_holder("active")
			holder.add_child(model)
			for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
				if view.mesh == null:
					continue
				for i in view.mesh.get_surface_count():
					var mat := view.get_active_material(i)
					if mat != null:
						_stage_kept.append(mat)
			_uncull(holder)
			return holder
	return null


func _step_combat_group(group_id: String) -> Node3D:
	var holder := _make_extra_holder(group_id)
	match group_id:
		"brindle_status":
			var lamps := BrindleFall.bank_lights(0.0)
			holder.add_child(lamps)
			_stage_kept.append(lamps.material_override)
			var sparks := BrindleFall.BrindleShower.batch(1, 1.0, 2.0)
			holder.add_child(sparks)
			_stage_kept.append(sparks.material_override)
			holder.add_child(BrindleFall.open_ledger())
			_add_warm_views(holder, FurnacePressure.warm_views() + BrindleRider.warm_views() + [BankFlood.warm_view()])
		"enemy_status":
			for view in Enemy.warm_status_views():
				holder.add_child(view)
			HordeCover.ready_coats(holder)
			# The sign on a cracked plate goes down with its machine, in the paint of a wreck.
			var crack := Enemy.crack_view()
			EnemyModelKit.wear(crack)
			_add_warm_views(holder, [crack])
			var quad := QuadMesh.new()
			quad.size = Vector2(0.25, 0.25)
			for mat in EliteAttachmentMaterials.all_materials():
				_stage_kept.append(mat)
				var ea_view := MeshInstance3D.new()
				ea_view.mesh = quad
				ea_view.material_override = mat
				ea_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(ea_view)
		"element_field_0":
			for view in ElementField.warm_views_part(0):
				holder.add_child(view)
		"element_field_1":
			for view in ElementField.warm_views_part(1):
				holder.add_child(view)
			var shard_view := MeshInstance3D.new()
			shard_view.mesh = ElementField.build_rime_crystal_mesh()
			var shard_mat := Palette.solid(ElementField.ICE, 2.2)
			shard_mat.vertex_color_use_as_albedo = true
			shard_view.material_override = shard_mat
			shard_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(shard_view)
			var puff_view := MeshInstance3D.new()
			puff_view.mesh = ElementField.build_frost_cluster_mesh()
			var puff_mat := Palette.unshaded(Color(ElementField.FROST.r, ElementField.FROST.g, ElementField.FROST.b, 0.7))
			puff_mat.vertex_color_use_as_albedo = true
			puff_view.material_override = puff_mat
			puff_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(puff_view)
		"panel_sils":
			var seen_sil := {}
			for pid in Panels.ROWS:
				var prow: Dictionary = Panels.ROWS[pid]
				var sil := String(prow.get("silhouette", "tile"))
				if not seen_sil.has(sil):
					seen_sil[sil] = true
					PanelShell.plate_mesh(sil)
					ScrapField.ground_plate(String(pid))
			var louvre_mesh := PanelShell.plate_mesh("louvre")
			if louvre_mesh != null:
				var pmm := MultiMesh.new()
				pmm.transform_format = MultiMesh.TRANSFORM_3D
				pmm.use_colors = true
				pmm.mesh = louvre_mesh
				pmm.instance_count = 1
				pmm.visible_instance_count = 1
				pmm.set_instance_transform(0, Transform3D.IDENTITY)
				pmm.set_instance_color(0, Color.WHITE)
				var pmmi := MultiMeshInstance3D.new()
				pmmi.multimesh = pmm
				pmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(pmmi)
		"roll_warm_panels":
			var roll_warm := Node3D.new()
			roll_warm.name = "StageRollWarmPanels"
			holder.add_child(roll_warm)
			for pview in PanelShell.warm_multimesh_views():
				roll_warm.add_child(pview)
			# Scrap that sticks to the ball wears its window and its ink.
			var stuck := Accretion.warm_views()
			for view in stuck:
				roll_warm.add_child(view)
			roll_warm.add_child(Accretion.plain_chunk())
			BallLooks.ride("cutaway", roll_warm)
			Accretion.ink(stuck)
			# Knocked off, it is whole again.
			roll_warm.add_child(Accretion.plain_chunk())
		"roll_warm_chunks_0", "roll_warm_chunks_1", "roll_warm_chunks_2":
			var band_idx := int(group_id.trim_prefix("roll_warm_chunks_"))
			if ResourceLoader.exists(HeroAssets.CHUNKS_PATH):
				var roll_warm := Node3D.new()
				roll_warm.name = "StageRollWarmChunks_%d" % band_idx
				holder.add_child(roll_warm)
				var live_ha := _live_hero_assets()
				var ha_ref: Node = live_ha if live_ha != null else HeroAssets.new()
				for chunk_batch in ha_ref.warm_chunk_batch_views_for(band_idx):
					roll_warm.add_child(chunk_batch)
				if live_ha == null:
					ha_ref.free()
				BallLooks.ride("cutaway", roll_warm)
		"enemy_motion_core":
			EnemyMotion.warm_views(holder)
			DeathLeavings.warm_views(holder)
			var arc_mark := Combat.arc_mark_view()
			arc_mark.set_instance_shader_parameter("left", 1.0)
			holder.add_child(arc_mark)
		"fx_element_0", "fx_element_1", "fx_element_2", "fx_element_3":
			var epart := int(group_id.trim_prefix("fx_element_"))
			_add_warm_views(holder, ElementField.extra_warm_views_part(epart))
		"fx_effects":
			_add_warm_views(holder, Effects.warm_views() + [LiftPulse.warm_view(), CuttingTorch.warm_view()])
			_add_warm_views(holder, Bolts.warm_views())
		"fx_shells":
			_add_warm_views(holder, Projectile.warm_views())
		"fx_foreman":
			_add_warm_views(holder, Foreman.warm_views())
		"fx_loose":
			_add_warm_views(holder, OffShift.warm_views() + GroundLight.warm_views() + [RubbleFall.warm_view(), WayOutPaint.warm_view(), StopWarning.warm_view(), ThrowMark.warm_view(), CoreLoadRing.warm_view(),
				Indicator.warm_view(), VaneRelay.warm_view(), RollGlass.warm_view(), SalvageCast.warm_treads(), Rival.torn_view()] + BallBreak.warm_views())
		"fx_dressing":
			_add_warm_views(holder, SetDressing.warm_views())
		"fx_horde":
			_add_warm_views(holder, HordePool.warm_views())
		"fx_steam":
			_add_warm_views(holder, [Contraptions.steam_view()])
		"fx_line":
			_add_warm_views(holder, LineView.warm_views() + KillMark.warm_views() + HitLight.warm_views() + NoMarks.warm_views() + StruckCream.warm_views())
			holder.add_child(GrappleMark.warm_view())
		"fx_armour":
			_add_warm_views(holder, ArmourMarks.warm_views())
		"fx_consumables":
			_add_warm_views(holder, Consumables.warm_views())
		"fx_player_0":
			_add_warm_views(holder, PlayerFx.warm_views_part(0))
		"fx_player_1":
			_add_warm_views(holder, PlayerFx.warm_views_part(1))
		"fx_player_2":
			_add_warm_views(holder, PlayerFx.warm_views_part(2))
		"fx_player_3":
			_add_warm_views(holder, PlayerFx.warm_views_part(3))
		"fx_vfx":
			_add_warm_views(holder, Vfx.warm_views())
			var pres: Node = ctx.root.get_node_or_null("Presentation") if ctx != null and ctx.root != null else null
			if pres != null and pres.get("vfx") is Vfx:
				_add_warm_views(holder, pres.vfx.warm_signs())
		"fx_accretion":
			_add_warm_views(holder, Accretion.warm_views())
		"fx_scrap":
			_add_warm_views(holder, ScrapField.warm_views() + ScrapField.extra_warm_views())
		"fx_machine_wave":
			_add_warm_views(holder, WaveCross.warm_views() + RamWave.warm_views())
		"shell_step_0_core", "shell_step_0_pod", "shell_step_0_cockpit":
			var pilot_id: String = String(ctx.run.class_id()) if ctx != null and ctx.run != null and ctx.run.has_method("class_id") else "runner_gunner"
			var part_mode := group_id.trim_prefix("shell_step_0_")
			var live_ha := _live_hero_assets()
			var views: Array[Node3D] = live_ha.warm_shell_step_for(pilot_id, 0, part_mode) if live_ha != null else HeroAssets.warm_shell_step(pilot_id, 0, part_mode)
			for view in views:
				holder.add_child(view)
		"shell_step_1", "shell_step_2", "shell_step_3", "shell_step_4":
			var pilot_id: String = String(ctx.run.class_id()) if ctx != null and ctx.run != null and ctx.run.has_method("class_id") else "runner_gunner"
			var step_idx := int(group_id.trim_prefix("shell_step_"))
			var live_ha := _live_hero_assets()
			var views: Array[Node3D] = live_ha.warm_shell_step_for(pilot_id, step_idx) if live_ha != null else HeroAssets.warm_shell_step(pilot_id, step_idx)
			for view in views:
				holder.add_child(view)
		"crafted_chunks_0", "crafted_chunks_1", "crafted_chunks_2", "crafted_chunks_3":
			var ci := int(group_id.trim_prefix("crafted_chunks_"))
			var cmesh := CraftedGear.chunk_mesh(ci)
			if ci == 0 and cmesh != null:
				var cmm := MultiMesh.new()
				cmm.transform_format = MultiMesh.TRANSFORM_3D
				cmm.mesh = cmesh
				cmm.instance_count = 1
				cmm.set_instance_transform(0, Transform3D.IDENTITY)
				var cmmi := MultiMeshInstance3D.new()
				cmmi.multimesh = cmm
				cmmi.material_override = _extra_piece_material()
				cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(cmmi)
			if cmesh != null:
				InkOutline.hull(cmesh)
		"hero_chunks_hull":
			if ResourceLoader.exists(HeroAssets.CHUNKS_PATH):
				var packed := _held.get(HeroAssets.CHUNKS_PATH) as PackedScene
				if packed == null:
					packed = load(HeroAssets.CHUNKS_PATH) as PackedScene
					if packed != null:
						_held[HeroAssets.CHUNKS_PATH] = packed
				if packed != null:
					var scene := packed.instantiate()
					for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
						if mi.mesh != null:
							InkOutline.hull(mi.mesh)
					scene.free()
				var live_ha := _live_hero_assets()
				var ha_chunk: Node = live_ha if live_ha != null else HeroAssets.new()
				var chunk_mesh: Mesh = ha_chunk.mesh_named(HeroAssets.CHUNKS_PATH, "chunk_small_0")
				if chunk_mesh != null:
					var hero_chunk := MeshInstance3D.new()
					hero_chunk.name = "HeroChunkStageWarm"
					hero_chunk.mesh = chunk_mesh
					ha_chunk.paint(hero_chunk, {})
					holder.add_child(hero_chunk)
				if live_ha == null:
					ha_chunk.free()
		"misc_harpoon":
			var harpoon_head := HarpoonPhysicsRig.make_head()
			if harpoon_head != null:
				holder.add_child(harpoon_head)
		"misc_word_ring":
			# Each further ring round the ball is a little wider, so each has a mesh of its own to make.
			for i in Vfx.MAX_RINGS:
				holder.add_child(Vfx.ring_view(i, Color.WHITE))
			# A sign that turns to the camera is drawn first here, so the first one of a park does not stutter.
			var sign_view := Label3D.new()
			sign_view.text = "A"
			sign_view.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			holder.add_child(sign_view)
		"misc_reactor_sheet":
			var sheet_mi := MeshInstance3D.new()
			var sheet_quad := QuadMesh.new()
			sheet_quad.size = Vector2(0.5, 0.5)
			sheet_mi.mesh = sheet_quad
			sheet_mi.material_override = WardenReactor.sheet_material(0.72, true)
			sheet_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(sheet_mi)
		"misc_swarm_pool":
			var pool_mi := MeshInstance3D.new()
			pool_mi.mesh = EnemyBossCraft.swarm_pool_disc(WardenSwarm.POOL_RADIUS, WardenSwarm.POOL_THICKNESS)
			pool_mi.material_override = EnemyBossCraft.swarm_pool_material()
			holder.add_child(pool_mi)
	_uncull(holder)
	return holder


func _add_warm_views(holder: Node3D, views: Array) -> void:
	for view in views:
		holder.add_child(view)
		if view is GPUParticles3D:
			# In Godot 4.7, freeing a preview's process material after its
			# first draw can invalidate the live mist or power column's binding.
			var particles := view as GPUParticles3D
			if particles.process_material != null and not _stage_kept.has(particles.process_material):
				_stage_kept.append(particles.process_material)
			particles.restart()
		elif view is CPUParticles3D:
			(view as CPUParticles3D).restart()
		if view is GeometryInstance3D and view.material_override != null and not _stage_kept.has(view.material_override):
			_stage_kept.append(view.material_override)


static func _collect_wave_materials(all_worlds: bool = true) -> Array:
	var out := []
	var lifted := Palette.solid(Palette.SAND, 0.0)
	lifted.next_pass = BakeLook.edge_lift()
	out.append({"mat": lifted, "box": true})
	var gm := ShaderMaterial.new()
	gm.shader = Vfx.GLYPH_SHADER
	out.append({"mat": gm, "box": false})
	for look_spec in [["puff", "mix"], ["glow", "mix"], ["glow", "add"], ["glow", "add", true], ["streak", "mix"], ["streak", "add"], ["chunk", "mix"], ["star", "mix"], ["bead", "mix"]]:
		var lm := FxLibrary.look_material(String(look_spec[0]), String(look_spec[1]), look_spec.size() > 2)
		if lm != null:
			out.append({"mat": lm, "box": false})
	var signal_mat := ShaderMaterial.new()
	signal_mat.shader = WOG_SIGNAL_SHADER
	out.append({"mat": signal_mat, "box": false})
	out.append({"mat": Indicator.mark_material(false), "box": false})
	for mat in Flood.warm_materials():
		out.append({"mat": mat, "box": false})
	var brick_mat := CampSurfaces.w1_extra_material("brick")
	if brick_mat != null:
		out.append({"mat": SecretFronts.brick_batch_material(brick_mat), "box": true, "multimesh": true})
	if all_worlds:
		for world in WORLD_KITS:
			out.append_array(_world_materials(world))
	return out


static func _world_materials(world: int) -> Array:
	var out := []
	var effects: Dictionary = WORLD_EFFECTS.get(world, {})
	if effects.is_empty():
		return out
	if effects.get("chunks", false):
		World23ChunkCraft.warm_shaders()
	var surface := ShaderMaterial.new()
	surface.shader = effects.shader
	var mats := [surface]
	if effects.get("net_deck", false):
		mats.append(HighdraftFinishes.catch_floor_material(0.0, 1.25))
	for source in effects.sources:
		mats.append_array(source.warm_materials())
	for mat in mats:
		if mat != null:
			out.append({"mat": mat, "box": false})
	return out


func _prefetch_paths() -> void:
	if _loading.size() >= PREFETCH_AHEAD:
		return
	for item in _queue:
		if item is String and _request_threaded(item):
			return
	for step in _extra_queue:
		if step.kind in ["glb", "glb_hold", "active", "elite", "meshes"] and _request_threaded(step.path):
			return


static func _request_threaded(path: String) -> bool:
	if _held.has(path) or _loading.has(path) or not ResourceLoader.exists(path):
		return false
	BackgroundLoads.request(path)
	_loading.append(path)
	return true


static func _warm_entry_view(entry: Dictionary, box: BoxMesh, quad: QuadMesh) -> GeometryInstance3D:
	var mat: Material = entry["mat"]
	if bool(entry.get("multimesh", false)):
		var batch := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		batch.multimesh = mm
		batch.material_override = mat
		return batch
	var mi := MeshInstance3D.new()
	mi.mesh = box if bool(entry["box"]) else quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func warm_wave_shaders(holder: Node3D) -> int:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.25, 0.25)
	var box := BoxMesh.new()
	box.size = Vector3(0.25, 0.25, 0.25)
	holder.add_child(Holds.warm_view())
	holder.add_child(Holds.warm_bracket())
	var count := 1
	for entry in _collect_wave_materials():
		var mat: Material = entry["mat"]
		if mat == null:
			continue
		if not _stage_kept.has(mat):
			_stage_kept.append(mat)
		holder.add_child(_warm_entry_view(entry, box, quad))
		count += 1
	for fx_id in FxLibrary.SPECS:
		var gp := FxLibrary.build(String(fx_id))
		if gp != null:
			gp.one_shot = false
			gp.explosiveness = 1.0
			gp.local_coords = true
			gp.visible = true
			gp.amount = mini(gp.amount, 2)
			gp.amount_ratio = 1.0
			gp.preprocess = 0.05
			gp.process_mode = Node.PROCESS_MODE_ALWAYS
			gp.emitting = true
			holder.add_child(gp)
			gp.restart()
			gp.emit_particle(Transform3D.IDENTITY, Vector3.UP * 0.2, Color.WHITE, Color.WHITE, GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)
			count += 1
	return count


static func warm_mind_shaders() -> void:
	if _warm.has("mind_shaders_cpu"):
		return
	_warm["mind_shaders_cpu"] = true
	if _drawn():
		ArenaMindDress.prepare()
		MindDress.prepare()
	ArenaMindDress.warm_kit()
	World23ChunkCraft.warm_shaders()


func _exit_tree() -> void:
	settle()
	for mesh in _asked_meshes:
		RenderingServer.free_rid(mesh)
	_asked_meshes.clear()


static func settle() -> void:
	for path: String in _loading:
		if BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_held[path] = BackgroundLoads.take(path)
	_loading.clear()
	ArenaMindDress.settle()
	MindDress.settle()


func _process(_delta: float) -> void:
	if _switched_off():
		return
	var live: bool = _live()
	if _pending_stage > 0:
		var first := _preparing
		_preparing = false
		_queue_stage(_pending_stage)
		if first:
			_first_total = _batch_count()
		_pending_stage = 0
	if live:
		_prefetch_paths()
	for path: String in _loading.duplicate():
		var status := BackgroundLoads.status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_held[path] = BackgroundLoads.take(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(path)
		_loading.erase(path)

	_advance_shown(live, _frame())
	if not _shown.is_empty():
		return
	if not _parked.is_empty() and not _asking():
		_drop_parked()
	if is_warmed():
		_ask_later(live)
		return
	if live and ((not _preparing and BuildBudget.priority_active()) or not BuildBudget.has_room(2000)):
		return
	if live and not _driver_answered():
		return
	if _queue.is_empty() and _first_queue.is_empty() and _asks_list(_extra_queue):
		return

	# CPU work can share a slice. Limit draws separately because creating
	# a mesh can be cheap even when its first driver compilation is costly.
	var step_t0 := Time.get_ticks_usec()
	var asking := _asking()
	var batch: bool = asking or (live and (_known or not _preparing and (get_viewport().disable_3d or _under_a_cover())))
	_compiles_before = _compiles()
	while not _queue.is_empty() or not _first_queue.is_empty() or not _extra_queue.is_empty():
		var holder: Node3D
		if not _queue.is_empty():
			if _queue[0] is String and _loading.has(_queue[0]):
				break
			var item = _queue.pop_front()
			warm(item)
			var owed := _owed_kind(item) if item is Script else ""
			if owed != "":
				_standing.append(owed)
				_to_stand.erase(owed)
				holder = spawn_view(item, self, ctx.player, ctx.spawner.get("ground") if ctx.spawner != null else null, owed)
				if live and ctx.spawner is Combat:
					ctx.spawner.cache_enemy_dressing(owed, holder.get_child(0))
		elif not _first_queue.is_empty():
			if _first_queue[0] == "hero_chunks" and _loading.has(HeroAssets.CHUNKS_PATH):
				break
			holder = first_view(_first_queue.pop_front(), self)
			_firsts_done = _first_queue.is_empty()
		else:
			var step: Dictionary = _extra_queue[0]
			if _loading.has(String(step.get("path", ""))):
				break
			holder = _step_extra(_extra_queue.pop_front())
			if holder != null:
				_position_extra_holder(holder)
		if holder != null:
			_show_holder(holder, live, _frame())
		# Only plain meshes stand undrawn.
		if live and holder != null and not _hidden() and holder.find_children("*", "GeometryInstance3D", true, false).any(func(view: Node) -> bool: return not view is MeshInstance3D):
			break
		if not batch or (_shown.size() >= PREFETCH_AHEAD and not asking) or Time.get_ticks_usec() - step_t0 >= 2000:
			break
	if live:
		BuildBudget.record(Time.get_ticks_usec() - step_t0)
	if is_warmed() and _later_queue.is_empty():
		set_process(false)


func _driver_answered() -> bool:
	if (not _asking() or _asked_frame != -1) and not _line.answers():
		return false
	if _asked_frame != -1:
		_together = mini(_together * 2, TOGETHER_MOST) if _frame() - _asked_frame <= AT_ONCE_PICTURES else 1
		_asked_frame = -1
	return true


# The next park's list, while this one is played. Never under a cover: it would stay shut for it.
func _ask_later(live: bool) -> void:
	if _later_queue.is_empty():
		set_process(false)
		return
	if not live or _hidden() or BuildBudget.priority_active() or not BuildBudget.has_room(2000) or not _driver_answered():
		return
	if _asks_list(_later_queue):
		return
	var path := String(_later_queue[0]["path"])
	if _loading.has(path) or _request_threaded(path):
		return
	var list: Dictionary = _later_queue.pop_front()
	var steps := _list_steps(path)
	for step: Dictionary in steps:
		step["stage"] = list["stage"]
	_later_queue = steps + _later_queue


func _is_later(path: String) -> bool:
	if _later_queue.is_empty():
		return false
	var step: Dictionary = _later_queue[0]
	return step.get("path", "") == path


func _hidden() -> bool:
	return _asking() or get_viewport().disable_3d or _under_a_cover()


func _list_steps(path: String) -> Array:
	var list: FirstMeshes = _held.get(path, null)
	if list == null:
		list = load(path)
	_lists.append(list)
	var count := list.surfaces.size()
	var steps := []
	for i in range(0, count, EXTRA_MATS_PER_FRAME):
		steps.append({"kind": "mesh_paints", "of": list, "from": i, "to": mini(i + EXTRA_MATS_PER_FRAME, count)})
	for i in count:
		steps.append({"kind": "mesh", "of": list, "id": i})
	return steps


# Puts the next part of a list to the driver, if one is up. All its paints first: a mesh waits for the shader of its
# paint, and the picture with it.
func _asks_list(queue: Array) -> bool:
	var kind := String(queue[0].kind) if not queue.is_empty() else ""
	if kind != "mesh_paints" and kind != "mesh":
		return false
	var from := Time.get_ticks_usec()
	var hidden := _hidden()
	var asked := 0
	while not queue.is_empty() and queue[0].kind == kind and (hidden or asked < _together) and Time.get_ticks_usec() - from < 2000:
		var _none := _step_extra(queue.pop_front())
		asked += 1
	# Behind a cover only the first mesh waits, for the last paint.
	var paints_over: bool = kind == "mesh_paints" and (queue.is_empty() or queue[0].kind != kind)
	if paints_over or not hidden:
		_line.ask_again()
		_asked_frame = _frame()
	else:
		_unanswered = true
	if _live():
		BuildBudget.record(Time.get_ticks_usec() - from)
	return true


# The title warms before there is a cover at all.
func _under_a_cover() -> bool:
	return ctx != null and ctx.root != null and ctx.root.launch_take != null and ctx.root.launch_take.holds_ball()


func _show_holder(holder: Node3D, live: bool, frame: int) -> void:
	_hide_ui_labels(holder)
	# A model drawn at once waits for the driver, and the picture with it. What only stands there is made beside the play.
	if live and ctx != null and not _asking() and not get_viewport().disable_3d and not _under_a_cover():
		for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			PictureLayers.put(view, 0)
		_undrawn = true
	_shown.append(holder)
	_shown_frame = frame
	_shown_covered = live and get_viewport().disable_3d and not _asking()


func _advance_shown(live: bool, frame: int) -> void:
	if _shown.is_empty():
		return
	if live:
		var covered := get_viewport().disable_3d and not _asking()
		if covered or _shown_covered:
			_shown_covered = covered
			_shown_frame = frame
			return
		if frame <= _shown_frame:
			return
		if _undrawn:
			_undrawn = false
			_known = _compiles() == _compiles_before and not _unanswered
			if not _known:
				_line.ask_again()
				_waits = true
				_unanswered = false
		if _waits and not _line.answers():
			return
		_waits = false

	_compiles_before = _compiles()
	var debris: Array[Node3D] = []
	for holder in _shown:
		if holder.has_meta("spawn_warm"):
			var kind := String(holder.get_meta("kind", kind_of(holder.get_child(0).get_script())))
			if not holder.has_meta("debris_warm") and not _stood.has(kind):
				holder.set_meta("debris_warm", true)
				glow_warm(holder)
				var far := _far_machine(kind)
				if far != null:
					holder.add_child(far)
				# A later park can introduce an enemy while the ball is
				# moving. Submit its surfaces without forcing a visible draw.
				if live and not _under_a_cover():
					for view: GeometryInstance3D in holder.find_children("*", "GeometryInstance3D", true, false):
						PictureLayers.put(view, 0)
					_undrawn = true
				debris.append(holder)
				continue
			_stood[kind] = true
			_standing.erase(kind)
		if _asking():
			_parked.append(holder)
		else:
			if _preparing and _ahead_stage > 0:
				_keep_materials(holder, _ahead_materials)
			holder.queue_free()
	_shown = debris
	_shown_frame = frame


# The same machine as the crowd draws it far away.
func _far_machine(kind: String) -> MultiMeshInstance3D:
	var pool := HordePool.for_root(ctx.root) as HordePool if ctx != null and ctx.root != null else null
	return pool.warm_proxy(kind) if pool != null else null


func _asking() -> bool:
	return ctx != null and ctx.root != null and ctx.root.get("first_draws") != null


# A pipeline lives as long as its shader has a user, and a draw here would only start the
# driver on the tuned second version of each. So keep the materials and drop the views undrawn.
func _drop_parked() -> void:
	for holder in _parked:
		_keep_materials(holder, _spawn_materials)
		holder.queue_free()
	_parked = []


static func _keep_materials(holder: Node3D, kept: Dictionary) -> void:
	for view: GeometryInstance3D in holder.find_children("*", "GeometryInstance3D", true, false):
		for mat in _materials_of(view):
			kept[mat] = true


static func _materials_of(view: GeometryInstance3D) -> Array[Material]:
	var found: Array[Material] = [view.material_override, view.material_overlay]
	var meshes_drawn: Array[Mesh] = []
	if view is MeshInstance3D and view.mesh != null:
		for i in view.mesh.get_surface_count():
			found.append(view.get_active_material(i))
	elif view is MultiMeshInstance3D and view.multimesh != null:
		meshes_drawn.append(view.multimesh.mesh)
	elif view is GPUParticles3D:
		found.append(view.process_material)
		for i in view.draw_passes:
			meshes_drawn.append(view.get_draw_pass_mesh(i))
	for mesh in meshes_drawn:
		if mesh != null:
			for i in mesh.get_surface_count():
				found.append(mesh.surface_get_material(i))
	return found.filter(func(mat): return mat != null)


func _hide_ui_labels(holder: Node3D) -> void:
	if holder == null or ctx == null or ctx.root == null:
		return
	var pres = ctx.root.get("presentation")
	if pres == null or not bool(pres.get("ui_hidden")):
		return
	for node in holder.find_children("*", "Label3D", true, false):
		(node as Node3D).visible = false


func _switched_off() -> bool:
	var above := get_parent()
	while above != null and above.process_mode == Node.PROCESS_MODE_INHERIT:
		above = above.get_parent()
	return above != null and above.process_mode == Node.PROCESS_MODE_DISABLED


static func firsts() -> Array:
	var queue: Array = FIRSTS.duplicate()
	for id in CodexStyle.CATEGORIES:
		queue.append("codex_icon:" + String(id))
	return queue


static func first_view(first: String, parent: Node) -> Node3D:
	var views: Array[Node3D] = []
	match first:
		"armour_read":
			views = ArmourMarks.warm_views()
		"synergy_ring":
			views = [Vfx.ring_view(0, Color.WHITE)]
		"arc_mark":
			views = [Combat.arc_mark_view()]
		"scrap_pickup":
			views = ScrapField.warm_views()
		"horde_mast":
			var mast := HordeMast.new()
			mast.raise_at(Vector3.ZERO)
			mast.step(1.0)
			views = [mast]
		"glide_sail":
			views = GlideSail.warm_views()
		"grapple_mark":
			var mark := GrappleMark.new()
			mark.hold_paints()
			mark.visible = true
			views = [mark]
		"mind_shaders":
			_warm["mind_shaders"] = true
			warm_mind_shaders()
			var panel := MindDress.build_takeover_panel()
			views = [panel]
			for mat in ArenaMindDress.warm_materials():
				var sample := MeshInstance3D.new()
				sample.mesh = BoxMesh.new()
				sample.material_override = mat
				views.append(sample)
			if not _stood.has(kind_of(MindHand)):
				var hand := Node3D.new()
				spawn_into(MindHand, hand, null, null)
				views.append(hand)
			views.append_array(WaveCross.warm_views())
			views.append_array(Accretion.warm_views())
		"hero_chunks":
			var path := HeroAssets.CHUNKS_PATH
			if ResourceLoader.exists(path) and not _held.has(path):
				_held[path] = load(path)
			if _drawn():
				if ResourceLoader.exists(path):
					var ha := HeroAssets.new()
					var chunk_mesh := ha.mesh_named(path, "chunk_small_0")
					if chunk_mesh != null:
						var hero := MeshInstance3D.new()
						hero.name = "HeroChunkWarm"
						hero.mesh = chunk_mesh
						ha.paint(hero, {})
						views.append(hero)
					ha.free()
				views.append_array(Accretion.warm_views())
				views.append(HarpoonPhysicsRig.make_head())
		_ when first.begins_with("codex_icon:"):
			CodexStyle.icon(first.trim_prefix("codex_icon:"))
	if views.is_empty():
		return null
	var holder := spawn_holder(parent)
	holder.name = "FirstWarm"
	holder.remove_meta("spawn_warm")
	holder.set_meta("first_warm", first)
	for view in views:
		holder.add_child(view)
		if view is GeometryInstance3D and view.material_override != null and not _kept.has(view.material_override):
			_kept.append(view.material_override)
	_uncull(holder)
	return holder


static func _uncull(root: Node) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).extra_cull_margin = 16384.0
	for geo in root.find_children("*", "GeometryInstance3D", true, false):
		(geo as GeometryInstance3D).extra_cull_margin = 16384.0


static func spawn_view(kit: Script, parent: Node, target, ground, kind := "") -> Node3D:
	var holder := spawn_holder(parent)
	holder.set_meta("kind", kind if kind != "" else kind_of(kit))
	spawn_into(kit, holder, target, ground)
	return holder


static func spawn_holder(parent: Node) -> Node3D:
	var holder := Node3D.new()
	holder.name = "SpawnWarm"
	holder.set_meta("spawn_warm", true)
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.position = OUT_OF_SIGHT
	parent.add_child(holder)
	return holder


static func spawn_into(kit: Script, holder: Node3D, target, ground) -> void:
	var enemy: Node3D = kit.new()
	holder.add_child(enemy)
	enemy.setup(target, ground, holder, func() -> bool: return false, 1.0, {"kind": holder.get_meta("kind", kind_of(kit))})
	enemy.position = Vector3.ZERO
	enemy.remove_from_group("enemy")
	var bodies: Array = enemy.find_children("*", "CollisionObject3D", true, false)
	bodies.append(enemy)
	for body in bodies:
		if body is CollisionObject3D:
			body.collision_layer = 0
			body.collision_mask = 0
	_uncull(holder)


static func death_warm(holder: Node3D) -> void:
	var body := holder.get_child(0) as Node3D if holder.get_child_count() > 0 else null
	if body != null and body.get("kind") is String:
		RamReady.warm(body)
		var _paint := MachinePaint.of(body)
		var stays := OffShift.manner_of(body.kind) != ""
		if stays:
			OffShift.warm_body(body)
		EnemyMotion.scatter_alone(body, body.kind, Vector3.FORWARD)
		if stays:
			OffShift.learn(body)
		if body.has_method("warm_later"):
			for view: Node3D in body.warm_later():
				body.add_child(view)
				HordeCover.ready_coats(view)
	_uncull(holder)


static func glow_warm(holder: Node3D) -> int:
	var body := holder.get_child(0) as Node3D if holder.get_child_count() > 0 else null
	if body == null:
		return 0
	for part: Node3D in body.find_children("*", "Node3D", true, false):
		part.visible = true
	# Whole, as it may come between the lens and the ball.
	HordeCover.ready_coats(body)
	death_warm(holder)
	var thrown := Projectile.warm_load(body.get("machine"))
	if thrown != null:
		body.add_child(thrown)
	var owned: Array = body.owned_materials() if body.has_method("owned_materials") else []
	var hero_node: Node = body.get_node_or_null("HeroWarden")
	if owned.is_empty() and hero_node == null:
		return 0
	var flipped := {}
	var copies := 0
	for view: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		var in_hero: bool = hero_node != null and (hero_node == view or hero_node.is_ancestor_of(view))
		var wears := false
		for i in view.mesh.get_surface_count():
			var m: Material = view.get_active_material(i)
			wears = wears or m in owned or EnemyMotion.scatter_source(m) in owned or (in_hero and m is StandardMaterial3D)
		if not wears:
			continue
		var copy := MeshInstance3D.new()
		copy.name = view.name + "Glow"
		copy.mesh = view.mesh
		copy.skin = view.skin
		copy.cast_shadow = view.cast_shadow
		copy.material_overlay = view.material_overlay
		PictureLayers.put(copy, view.layers)
		copy.transform = view.transform
		view.get_parent().add_child(copy)
		copy.skeleton = view.skeleton
		for i in view.mesh.get_surface_count():
			var mat: Material = view.get_active_material(i)
			if (mat in owned or EnemyMotion.scatter_source(mat) in owned or in_hero) and mat is StandardMaterial3D:
				if not flipped.has(mat):
					var glow := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					glow.emission_enabled = not glow.emission_enabled
					_glows.append(glow)
					flipped[mat] = glow
				mat = flipped[mat]
			copy.set_surface_override_material(i, mat)
		copies += 1
	_uncull(holder)
	return copies


# The big site machines share one script.
static func kit_of(kind: String) -> Script:
	var path := "res://src/combat/%s.gd" % kind
	if ResourceLoader.exists(path):
		return load(path)
	return Rogue if Rogue.ROWS.has(kind) else null


static func kind_of(kit: Script) -> String:
	return kit.resource_path.get_file().get_basename()


func is_warmed() -> bool:
	return is_asked() and _parked.is_empty()


# Every view has stood in the world for a frame, so its pipelines are queued.
func is_asked() -> bool:
	return _pending_stage == 0 and _queue.is_empty() and _first_queue.is_empty() and _extra_queue.is_empty() and _standing.is_empty() and _loading.all(_is_later) and _shown.is_empty()


static func unready_kit_meshes(kits: Array) -> Array:
	var out := []
	for kit in kits:
		if kit is Script:
			for mesh in kit_meshes(kit):
				if mesh is ArrayMesh and not (mesh.has_meta("bake_safe") or mesh.get_meta("bake_tangents_ok", false)):
					out.append(kind_of(kit))
					break
	return out


static func kit_meshes(kit: Script) -> Array:
	# Asked by name: a list of a script's functions takes the engine about 6 ms.
	var parts = kit.get("_parts")
	return meshes(parts.call()) if parts is Callable else []


static func warm(item) -> void:
	BakeLook.ramp()
	if _warm.has(item):
		return
	_warm[item] = true
	if item is Script:
		for mesh in kit_meshes(item):
			BakeLook.tangent_safe(mesh)
	elif ResourceLoader.exists(item):
		var scene := _held.get(item) as PackedScene
		if scene == null:
			scene = load(item) as PackedScene
			_held[item] = scene
		if scene == null:
			return
		var model := scene.instantiate()
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if view.mesh != null:
				BakeLook.tangent_safe(view.mesh)
		model.free()


static func meshes(parts) -> Array:
	var out := []
	if parts is Mesh:
		out.append(parts)
	elif parts is PackedScene:
		var model := (parts as PackedScene).instantiate()
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if view.mesh != null:
				out.append(view.mesh)
		model.free()
	elif parts is Array:
		for item in parts:
			out.append_array(meshes(item))
	elif parts is Dictionary:
		for item in parts.values():
			out.append_array(meshes(item))
	return out
