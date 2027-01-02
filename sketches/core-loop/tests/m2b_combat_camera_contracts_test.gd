extends SceneTree

# Behavioral contracts for the M2b combat & camera extractions:
# 1. EnemyCombatLedger (src/combat/enemy_combat_state.gd)
# 2. EnemyStatusRig (src/combat/enemy_status_rig.gd)
# 3. World-0 retired enemy lazy demotion (fleet.gd + horde_pool.gd)
# 4. ChaseCamera _CameraOcclusion hysteresis (chase_camera.gd)

const EnemyCombatLedger := preload("res://src/combat/enemy_combat_state.gd")
const EnemyStatusRig := preload("res://src/combat/enemy_status_rig.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

const WORLD_ZERO_RETIRED: Array[String] = [
	"netcaster", "bola_thrower", "deflector", "gyro_jammer", "swatter", "catch_trap",
]

var _t := T.new("m2b_combat_camera_contracts")
var _ran := false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_check_ledger_timers_and_heat()
	_check_ledger_death_and_shred()
	_check_ledger_exposure_and_pool()
	_check_status_rig()
	_check_world_zero_lazy_demotion()
	_check_camera_occlusion_hysteresis()
	quit(_t.verdict())
	return true


func _check_ledger_timers_and_heat() -> void:
	var ledger := EnemyCombatLedger.new()
	var id := 7001
	ledger.set_primed(id, 5.0)
	_t.check("ledger: primed active before deadline", ledger.is_primed(id, 4.9) and not ledger.primer_expired(id, 4.9))
	_t.check("ledger: primed expired at deadline", not ledger.is_primed(id, 5.0) and ledger.primer_expired(id, 5.0))
	ledger.set_prow(id, 8.0)
	_t.check("ledger: prow stagger blocks ready until deadline", ledger.prow_staggered(id, 7.9) and not ledger.prow_ready(id, 7.9))
	_t.check("ledger: prow ready at deadline", ledger.prow_ready(id, 8.0) and not ledger.prow_staggered(id, 8.0))
	var h1 := ledger.record_heat_hit(id, 10.0)
	var h2 := ledger.record_heat_hit(id, 10.5)
	var h3 := ledger.record_heat_hit(id, 11.0)
	_t.eq("ledger: first heat hit lights without bonus", [bool(h1["lit"]), bool(h1["bonus"])], [true, false])
	_t.eq("ledger: second heat hit pays bonus", [bool(h2["bonus"]), is_equal_approx(float(h2["mult"]), EnemyCombatLedger.HEAT_BONUS)], [true, true])
	_t.eq("ledger: third hit in cooldown skips bonus", [bool(h3["bonus"]), ledger.is_heated(id, 12.9), ledger.is_heated(id, 13.1)], [false, true, false])


func _check_ledger_death_and_shred() -> void:
	var ledger := EnemyCombatLedger.new()
	var id := 7002
	ledger.set_primed(id, 5.0)
	ledger.set_prow(id, 8.0)
	ledger.set_mark(id, 20.0)
	ledger.set_clamped(id, 15.0)
	ledger.mark_boss_add(id)
	ledger.mark_pendulum_zapped(id)
	ledger.record_pulled(id, 10.0)
	ledger.on_enemy_died(id)
	_t.eq("ledger: on_enemy_died clears death-scoped states",
		[ledger.is_primed(id, 0.0), ledger.prow_staggered(id, 0.0), ledger.is_clamped(id, 0.0),
		ledger.is_heated(id, 0.0), ledger.is_boss_add(id), ledger.is_pendulum_zapped(id), ledger.has_any_pulled()],
		[false, false, false, false, false, false, false])
	_t.eq("ledger: on_enemy_died preserves line mark until _hit consumes on kill",
		[ledger.consume_mark_on_kill(id, 19.0), ledger.entries.is_empty()], [true, true])
	ledger.add_shred(id, 20.0, 10.0, 0.4)
	_t.near("ledger: shred clamps to plating cap", ledger.shred_of(id), 8.0)
	ledger.add_shred(id, 20.0, 10.0, 0.4)
	_t.near("ledger: shred caps at plating", ledger.shred_of(id), 10.0)
	ledger.clear_all()
	_t.eq("ledger: clear_all resets entries and counters",
		[ledger.entries.is_empty(), ledger.has_any_shred(), ledger.has_any_guards(), ledger.has_any_exposure(), ledger.has_any_reel_hits()],
		[true, false, false, false, false])


func _check_ledger_exposure_and_pool() -> void:
	var ledger := EnemyCombatLedger.new()
	var host := Node3D.new()
	root.add_child(host)
	var id := host.get_instance_id()
	var arc_mark := MeshInstance3D.new()
	arc_mark.name = "ArcMark"
	host.add_child(arc_mark)
	ledger.set_exposure(id, 10.0, 5.0, "plate", null)
	ledger.set_arc_mark(id, 12.0, 5.0, 1.5, arc_mark)
	ledger.set_arc_live(id, 11.0, 3)
	_t.check("ledger: plate exposure and arc mark coexist on one enemy",
		ledger.is_exposed(id, 9.5) and ledger.is_arc_marked(id, 9.5) and is_equal_approx(ledger.live_arc_left(id, 9.5), 1.5))
	_t.eq("ledger: spend_live_arc returns jumps once", ledger.spend_live_arc(id, 9.5), 3)
	_t.eq("ledger: spent live arc cannot fire twice", ledger.spend_live_arc(id, 9.5), 0)
	ledger.step_exposure(10.5)
	_t.check("ledger: plate expires independently of arc mark",
		not ledger.is_exposed(id, 10.5) and ledger.is_arc_marked(id, 10.5))
	ledger.step_exposure(12.5)
	_t.check("ledger: expired arc mark pools its MeshInstance3D",
		not ledger.is_arc_marked(id, 12.5) and ledger.entries.is_empty() and arc_mark.get_parent() == null)
	var reused := ledger.acquire_pooled_arc_mark()
	_t.check("ledger: acquire_pooled_arc_mark recycles the released mark", reused == arc_mark)
	ledger.pool_arc_mark(reused)
	ledger.dispose_pool()
	host.free()


func _check_status_rig() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var ctrl := EnemyStatusRig.new()
	var colors := {
		"seam_albedo": Palette.HAZARD, "seam_emit": Palette.HAZARD,
		"chevron": Palette.SODIUM, "wisp": Palette.SODIUM,
	}
	ctrl.set_externals({"frost": true, "arc": true, "slag": true}, false)
	var alive := ctrl.update_state(0.2, {"stagger": true}, false, 0.0)
	_t.check("status_rig: update_state merges external and own flags and advances droop",
		alive and ctrl.is_active("frost") and ctrl.is_active("stagger") and ctrl.droop > 0.0)
	ctrl.sync_visuals(0.2, host, null, Vector3(1.0, 1.5, 1.0), -1, true, colors)
	var rig := ctrl.node()
	_t.check("status_rig: sync_visuals attaches DiegeticStatusRig with all active parts visible",
		rig != null and rig.visible and (rig.get_node("FrostRimeCollar") as Node3D).visible
		and (rig.get_node("ArcFilaments") as Node3D).visible and (rig.get_node("ExposedTargetChevron") as Node3D).visible
		and (rig.get_node("StaggerFractureChevron") as Node3D).visible)
	ctrl.dense = true
	ctrl.sync_visuals(0.05, host, null, Vector3(1.0, 1.5, 1.0), 5, true, colors)
	_t.check("status_rig: dense low-priority rank culls filaments, chevron, glaze, and wisp",
		not (rig.get_node("ArcFilaments") as Node3D).visible and not (rig.get_node("ExposedTargetChevron") as Node3D).visible
		and not (rig.get_node("FrostRimGlaze") as Node3D).visible and not (rig.get_node("SlagHeatWisp") as Node3D).visible)
	var pose := ctrl.pose_transform(1.5, 1.0, true)
	_t.check("status_rig: pose_transform pitches and drops body while staggered", pose.origin.y < 0.0)
	ctrl.set_externals({}, false)
	_t.check("status_rig: clearing statuses hides rig", not ctrl.update_state(0.1, {}, true, 0.0) and not rig.visible and is_zero_approx(ctrl.droop))
	var warmed := EnemyStatusRig.warm_views(colors)
	_t.eq("status_rig: warm_views returns 8 pre-warmed meshes", warmed.size(), 8)
	for view in warmed:
		view.free()
	ctrl.release_to_pool(null)
	host.free()
	EnemyStatusRig.reset_for_tests()


func _check_world_zero_lazy_demotion() -> void:
	for kind in WORLD_ZERO_RETIRED:
		_t.check("world0: %s excluded from eager Fleet.SCRIPTS" % kind, not Fleet.SCRIPTS.has(kind))
		_t.check("world0: %s excluded from HordePool.POOLABLE_KINDS" % kind, not HordePool.POOLABLE_KINDS.has(kind))
		_t.check("world0: %s registered in Fleet.LAZY_SCRIPTS and discoverable via has_script" % kind,
			Fleet.LAZY_SCRIPTS.has(kind) and Fleet.has_script(kind))
	var fleet := Fleet.new()
	var spawned := fleet.make("netcaster")
	_t.check("world0: lazy fleet.make instantiates retired kind on demand", spawned != null)
	if spawned != null:
		spawned.free()
	fleet.free()


func _check_camera_occlusion_hysteresis() -> void:
	var occ := ChaseCamera.OcclusionState.new()
	var rock_enum := ChaseCamera.OcclusionState.RockContact
	var relief_enum := ChaseCamera.OcclusionState.TerrainRelief
	_t.check("camera_occ: starts CLEAR and OPEN", occ.rock == rock_enum.CLEAR and occ.relief == relief_enum.OPEN)
	occ.update_rock(-0.1, false)
	_t.check("camera_occ: negative clearance marks BURIED and in_rock", occ.rock == rock_enum.BURIED and occ.in_rock() and occ.lens_low())
	occ.update_rock(ChaseCamera.CAM_FLOOR_CLEARANCE + 0.5, false)
	_t.check("camera_occ: rising above clearance while occluded transitions to EXITING", occ.rock == rock_enum.EXITING and occ.in_rock() and not occ.lens_low())
	occ.update_rock(ChaseCamera.CAM_FLOOR_CLEARANCE + 0.5, true)
	_t.eq("camera_occ: clear sight restores CLEAR rock contact", occ.rock, rock_enum.CLEAR)
	occ.wall_age = 0.0
	occ.step_wall(ChaseCamera.DROP_HOLDS_S * 0.5, ChaseCamera.STONE_DEEP_M.x + 1.0)
	_t.eq("camera_occ: step_wall holds false during hysteresis window", occ.in_wall, false)
	occ.step_wall(ChaseCamera.DROP_HOLDS_S * 0.6, ChaseCamera.STONE_DEEP_M.x + 1.0)
	_t.eq("camera_occ: step_wall enters in_wall after hysteresis window", occ.in_wall, true)
	occ.set_humped(true)
	occ.commit_relief(false, true, true)
	_t.check("camera_occ: hump + drop composes into HUMP_DROP", occ.relief == relief_enum.HUMP_DROP and occ.is_humped() and occ.is_drop())
	var saved := occ.begin_over_probe()
	_t.eq("camera_occ: over_probe strips drop back to HUMP", occ.relief, relief_enum.HUMP)
	occ.end_over_probe(saved)
	_t.eq("camera_occ: end_over_probe restores HUMP_DROP", occ.relief, relief_enum.HUMP_DROP)
	occ.reset()
	_t.check("camera_occ: reset restores CLEAR, OPEN, and wall/drop flags",
		occ.rock == rock_enum.CLEAR and occ.relief == relief_enum.OPEN and not occ.in_wall and not occ.walled)
