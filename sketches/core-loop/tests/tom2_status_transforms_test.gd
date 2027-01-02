extends SceneTree

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const StatusMarks := preload("res://src/presentation/status_marks.gd")
const Density := preload("res://src/presentation/density.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Effects := preload("res://src/combat/effects.gd")
const Palette := preload("res://src/core/palette.gd")

var _game
var _ctx
var _marks: StatusMarks
var _mfx
var _field
var _failures := 0
var _phase := 0
var _ticks := 0
var _frost_mob: Node3D
var _arc_mob: Node3D
var _slag_mob: Node3D
var _stagger_mob: Node3D
var _clean_mob: Node3D
var _brute: Node3D


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _report(check: String, ok: bool, detail: String) -> void:
	print("[%s] %s -> %s" % [check, detail, "PASS" if ok else "FAIL"])
	if not ok:
		_failures += 1


func _has_visible_diegetic_read(enemy: Node3D, status_id: String) -> bool:
	if not is_instance_valid(enemy) or not enemy.has_method("status_rig"):
		return false
	var rig: Node3D = enemy.status_rig()
	if rig == null or not rig.visible:
		return false
	match status_id:
		"frost":
			var collar := rig.get_node_or_null("FrostRimeCollar") as MeshInstance3D
			return collar != null and collar.visible and collar.mesh is ArrayMesh and collar.mesh.get_surface_count() > 0
		"arc":
			var lines := rig.get_node_or_null("ArcFilaments") as MeshInstance3D
			var horns := rig.get_node_or_null("GalvanicSparks") as MeshInstance3D
			return lines != null and lines.visible and lines.mesh != null and lines.mesh.get_surface_count() > 0 and horns != null and horns.visible
		"slag":
			var seams := rig.get_node_or_null("SlagMoltenSeams") as MeshInstance3D
			var chev := rig.get_node_or_null("ExposedTargetChevron") as MeshInstance3D
			return seams != null and seams.visible and chev != null and chev.visible
		"stagger":
			var frac := rig.get_node_or_null("StaggerFractureChevron") as MeshInstance3D
			return frac != null and frac.visible and enemy.reaction_pivot != null and enemy.reaction_pivot.position.y < -0.05
	return false


func _physics_process(delta: float) -> bool:
	if _game.flow == null:
		return false
	if _phase == 0:
		_setup()
		_phase = 1
		return false
	_ticks += 1
	if _phase == 1 and _ticks == 10:
		_check_initial_transforms()
		_phase = 2
		return false
	if _phase == 2 and _ticks >= 52:
		_check_persistence_and_governors(delta)
		_check_crack_geometry_and_planted_trap()
		_cleanup()
		print("tom2_status_transforms_test: %s" % ("PASS" if _failures == 0 else "FAIL"))
		quit(0 if _failures == 0 else 1)
		return true
	return false


func _setup() -> void:
	_ctx = _game.ctx
	_ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_marks = _game.presentation.status_marks
	_mfx = _game.presentation.machine_fx
	_field = _ctx.build.field
	var spawn: Vector3 = _ctx.terrain.spawn_point(1)
	var base: Vector3 = _ctx.terrain.drop_point(spawn.x, spawn.z, 1.8)
	_game.player.reset_to(base + Vector3(0.0, 0.0, 26.0))

	_clean_mob = _ctx.spawner.spawn_enemy("chaser", base + Vector3(-12.0, 0.0, 0.0))
	_frost_mob = _ctx.spawner.spawn_enemy("chaser", base + Vector3(-6.0, 0.0, 0.0))
	_arc_mob = _ctx.spawner.spawn_enemy("chaser", base + Vector3(0.0, 0.0, 0.0))
	_slag_mob = _ctx.spawner.spawn_enemy("chaser", base + Vector3(6.0, 0.0, 0.0))
	_stagger_mob = _ctx.spawner.spawn_enemy("plated_brute", base + Vector3(12.0, 0.0, 0.0))
	_brute = _ctx.spawner.spawn_enemy("plated_brute", base + Vector3(18.0, 0.0, 0.0))

	_frost_mob.soak(3.0)
	_field.touch(_frost_mob, "frost")
	_field.touch(_arc_mob, "arc")
	_field.touch(_slag_mob, "heat")
	_stagger_mob.stun_left = 2.5
	_stagger_mob.set_tint("amber")
	_marks.sync_all()


func _check_initial_transforms() -> void:
	_report("clean_mob_no_rig", _clean_mob.status_rig() == null and _marks.active_statuses(_clean_mob).is_empty(),
		"clean mob spawns with zero status rig nodes and unmarked")
	_report("frost_diegetic_read", _has_visible_diegetic_read(_frost_mob, "frost") and not _marks.active_statuses(_frost_mob).is_empty(),
		"frosted/soaked mob shows faceted rime collar and is marked")
	_report("arc_diegetic_read", _has_visible_diegetic_read(_arc_mob, "arc") and not _marks.active_statuses(_arc_mob).is_empty(),
		"galvanized mob shows cobalt/ancient arc filaments and spark horns")
	_report("slag_diegetic_read", _has_visible_diegetic_read(_slag_mob, "slag") and not _marks.active_statuses(_slag_mob).is_empty(),
		"slagged/burning mob shows molten seams and exposed-hull target chevron")
	_report("stagger_diegetic_droop", _has_visible_diegetic_read(_stagger_mob, "stagger")
		and _stagger_mob.reaction_pivot.rotation.x > deg_to_rad(8.0),
		"staggered mob shows fracture chevron and hunched forward droop (pitch=%.1f deg, y=%.3f)"
		% [rad_to_deg(_stagger_mob.reaction_pivot.rotation.x), _stagger_mob.reaction_pivot.position.y])


func _check_persistence_and_governors(_delta: float) -> void:
	var elapsed := float(_ticks) / 60.0
	_report("persists_past_pip_window", elapsed > StatusMarks.SHOWN_SECONDS + 0.25
		and _has_visible_diegetic_read(_frost_mob, "frost")
		and _has_visible_diegetic_read(_arc_mob, "arc")
		and _has_visible_diegetic_read(_slag_mob, "slag")
		and _has_visible_diegetic_read(_stagger_mob, "stagger"),
		"all 4 diegetic body transforms persist past %.2fs pip window (at %.2fs)" % [StatusMarks.SHOWN_SECONDS, elapsed])

	Density.live().force(0.85)
	_marks.sync_all()
	_mfx._sample_statuses()
	var frost_glaze := _frost_mob.status_rig().get_node("FrostRimGlaze") as MeshInstance3D
	var slag_wisp := _slag_mob.status_rig().get_node("SlagHeatWisp") as MeshInstance3D
	_report("density_governor", not frost_glaze.visible and not slag_wisp.visible
		and _has_visible_diegetic_read(_frost_mob, "frost") and _has_visible_diegetic_read(_slag_mob, "slag")
		and _mfx._status_emitters.is_empty(),
		"high density sheds secondary glaze/wisps and ambient emitters while preserving primary silhouettes")
	Density.reset_for_tests()

	FlashGuard.on = true
	_slag_mob._sync_diegetic_statuses(0.05)
	var seam_mat := (_slag_mob.status_rig().get_node("SlagMoltenSeams") as MeshInstance3D).material_override as StandardMaterial3D
	_report("flash_guard_clamps_energy", seam_mat.emission_energy_multiplier <= 2.0 * FlashGuard.INFO_SHARE + 0.05,
		"FlashGuard scales molten seam emission to %.2f" % seam_mat.emission_energy_multiplier)
	FlashGuard.on = false

	EnemyMotion.motion_scale = 0.0
	_frost_mob._sync_diegetic_statuses(0.05)
	var frost_pose: Transform3D = _frost_mob._status_pose_transform()
	var stagger_pose: Transform3D = _stagger_mob._status_pose_transform()
	_report("reduced_motion_steady", frost_pose.origin.is_zero_approx() and stagger_pose.origin.y < -0.05,
		"reduced_motion zeroes chill shiver while keeping steady stagger droop")
	EnemyMotion.motion_scale = 1.0

	var fx := Effects.new()
	root.add_child(fx)
	fx.setup()
	for i in 24:
		fx.hull_filaments(Vector3.ZERO, 1.0, 1.5, Palette.COBALT, Palette.ANCIENT)
	_report("effects_hull_filaments_cap", fx._arcs.size() > 0 and fx._arcs.size() <= Effects.STATUS_ARC_CAP,
		"hull_filaments draws %d arcs within cap %d" % [fx._arcs.size(), Effects.STATUS_ARC_CAP])
	fx.queue_free()


func _check_crack_geometry_and_planted_trap() -> void:
	_brute.set_tint("amber")
	var crack := _brute.get_node("ReactionPivot/BrutePlates/PlateCrack") as Node3D
	var has_box := false
	var has_array_mesh := false
	for child in crack.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh is BoxMesh:
				has_box = true
			if mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 0:
				has_array_mesh = true
	_report("crack_jagged_chevron_no_boxmesh", has_array_mesh and not has_box and crack.visible,
		"PlateCrack uses sculpted jagged lightning-chevron ArrayMesh with zero BoxMesh sticks")

	var planted: Node3D = _ctx.spawner.spawn_enemy("chaser", _clean_mob.global_position + Vector3(-6.0, 0.0, 0.0))
	planted.soak(3.0)
	var _synced: Dictionary = _marks.sync_enemy(planted)
	var before_suppress := _has_visible_diegetic_read(planted, "frost")
	planted.status_rig().visible = false
	var after_suppress := _has_visible_diegetic_read(planted, "frost")
	_report("planted_silent_status_trap", before_suppress and not after_suppress,
		"planted silent-status control is caught (visible=%s -> suppressed=%s)" % [before_suppress, after_suppress])
	planted.queue_free()


func _cleanup() -> void:
	Density.reset_for_tests()
	FlashGuard.on = false
	EnemyMotion.motion_scale = 1.0
	Enemy.reset_for_tests()
	for mob in [_clean_mob, _frost_mob, _arc_mob, _slag_mob, _stagger_mob, _brute]:
		if is_instance_valid(mob):
			mob.queue_free()
