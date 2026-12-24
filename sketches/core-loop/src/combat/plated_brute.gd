extends "res://src/combat/counter.gd"

const BruteMask := preload("res://src/combat/brute_mask.gd")
const BruteStride := preload("res://src/combat/brute_stride.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const SwingArc := preload("res://src/combat/swing_arc.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

enum Breath { NONE, STRIKE, RELEASE }

const PLATING_SCALE := 0.6
# The circle it slams, painted and hit, for a body of ordinary size. A pack's leader draws it half as wide again, and
# even there a ball that boosts as soon as it sees the mark gets out.
const SLAM_RADIUS := 4.4
# It starts only when the ball is this far inside its circle, and walks up that close.
const SLAM_INSIDE := 0.8
# An elite's own trick starts from further away.
const TRICK_RANGE := 6.5
const SLAM_DAMAGE := 12.0
const SLAM_SHOVE := 9.0
const HP := 110.0
const HURL_RANGE := 22.0
const HURL_MIN := 3.0
const HURL_MAX_UP := 20.0
const HURL_RADIUS := 3.0
const HURL_BAND := 5.0
const HURL_LOB := 4.0
const HURL_DAMAGE := 10.0
const HURL_SHOVE := 5.0
const CHARGE_WARN := 0.9
const CHARGE_MIN_RANGE := 7.0
const CHARGE_MAX_RANGE := 16.0
const CHARGE_LENGTH := 16.0
const CHARGE_WIDTH := 3.4
const CHARGE_SPEED := 24.0
const CHARGE_TIME := CHARGE_LENGTH / CHARGE_SPEED
const CHARGE_DAMAGE := 18.0
const CHARGE_SHOVE := 11.0
const CHARGE_HIT_REACH := 2.4
const CHARGE_BREAK_RADIUS := 3.2
const YANK_CANCEL_SPEED := 11.0
const CHARGE_PAD_DROP := -0.35
const CHARGE_LEAN_ANGLE := 18.0
const SLAM_WARN := 1.1
const SLAM_LIVE := 0.15

var plates := 1
var plates_popped := 0
var slams := 0
var charges := 0
var charge_crashes := 0
var yank_cancels := 0
var anchor_braced := false
var braced_ticks := 0
var last_crash_cause := ""
var landed_attack := ""
var slam_shove := SLAM_SHOVE
var affix := {}
var _affix_attack := false
var hurls := 0
var _hurl := false
var _next_affix := true
var _charging := false
var _charge_primed := false
var _charge_dir := Vector3.FORWARD
var _charge_hit_player := false
var _charge_crashed := false
var _absorb := false
var _plate: MeshInstance3D
var windup_pose_enabled := true
var _windup_rig: Skeleton3D
var _boots: BruteStride
var _contacts: BruteMask.Contacts
var _snarl: BruteMask.Snarl
var _vents: Array[GPUParticles3D] = []
var _breath := Breath.NONE
var _pad_bones: Array[int] = []
var _pad_rest: Array[Vector3] = []
var _pad_rest_rot: Array[Quaternion] = []
var _pad_positions: Array[Vector3] = []
var _pad_rotations: Array[Quaternion] = []
var _rear_bone := -1
var _rear_rest: Transform3D
var _rear_position := Vector3.ZERO
var _resting := false
var _last_weight := Vector3.ZERO
var _last_gaze := 0.0
var _last_pitch := 0.0
var _last_twist := 0.0
var _slam_recovery := false
const PAD_RISE := 2.5
const REAR_ANGLE := -30.0
const PAD_DROP_SECONDS := 0.08
const PAD_PLANT := -0.47
const PAD_STAGGER := 0.08
const PAD_SETTLE := 0.56
const PAD_REACH := Vector3(0.4, 0.0, 0.64)
const SLAM_PITCH := 13.5
const DOWNSWING := 0.14
const LOGS := ["Part_Frame", "Part_LogA", "Part_LogB", "Part_LogC"]
# Where a dropped weight meets the ground, on its right side.
const WEIGHT_EDGE := Vector3(1.55, -1.0, 0.3)


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	plating = float(spec.get("plating", 24.0))
	plates = 1
	plates_popped = 0
	slams = 0
	_slam_recovery = false
	charges = 0
	charge_crashes = 0
	yank_cancels = 0
	anchor_braced = false
	braced_ticks = 0
	last_crash_cause = ""
	landed_attack = ""
	affix_attacks = 0
	_affix_attack = false
	hurls = 0
	_hurl = false
	_next_affix = true
	_charging = false
	_charge_primed = false
	_charge_hit_player = false
	_charge_crashed = false
	_absorb = false
	scrap_value = 8
	weight = 3.0
	walk_speed = 3.2
	keep_near = 3.0
	keep_far = 30.0
	attack_range = _slam_from()
	warn_seconds = 1.1
	live_seconds = 0.15
	rest_seconds = 2.8
	interruptible = false
	affix = {}


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	if not String(spec.get("affix", "")).is_empty():
		apply_elite_affix(spec.affix, int(spec.get("affix_world", 1)))


func _reset_tool_for_pool() -> void:
	_slam_recovery = false
	if machine != null:
		return
	_boots.reset()
	_contacts.hide()
	if is_instance_valid(_plate):
		_plate.visible = true
	_pose()


func _affix_progress() -> float:
	if not _affix_attack:
		return 0.0
	if phase == Phase.WARN:
		return maxf(0.001, _warn_progress())
	return 1.0 if phase == Phase.LIVE else 0.0


func apply_elite_affix(affix_id: String, affix_world := 1) -> bool:
	var next_row: Dictionary = EliteAffixes.row(affix_id)
	if next_row.is_empty():
		return false
	affix = next_row
	var step := clampi(affix_world, 1, 3) - 1
	for stat in affix.stats:
		set(stat, affix.stats[stat][step])
	set_meta("enemy_name", affix.name)
	set_meta("elite_affix", affix_id)
	set_meta("elite_stat", {"id": affix.stat, "value": get(affix.stat), "world": step + 1})
	apply_elite_cue(affix_id, step + 1)
	return true


static var _warned_asset := false
static var _shared: Dictionary = {}

const GLYPH_AT := Vector3(0.0, -0.05, 1.64)
const GLYPH_SIZE := 1.5


static func _dress_painted(mat: StandardMaterial3D) -> StandardMaterial3D:
	if mat == null:
		return null
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 1.4
	return mat


func windup_name() -> String:
	return "charge" if _charging else "hurl" if _hurl else "windup"


func apply_elite_cue(affix_id: String, tier := 1) -> void:
	super(affix_id, tier)
	if _elite_cue != null and machine != null:
		var crown := _elite_cue.get_node_or_null("AffixCrown") as Node3D
		if crown != null:
			# Seat the crest on top of the gantry drum (y_glb ~3.05 m) instead of half_height (2.20 m).
			crown.position.y = 1.96


func _build_tool() -> void:
	_crew.free()
	if EnemyClips.has_machine(kind):
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		bounty_seat = Vector3(0.0, 1.92, 0.15)
		var paint := _plate_material(mask_texture([Color.WHITE], 1))
		EnemyModelKit.fade_at_lens(paint)
		_plate = machine.show_apart("Part_Frame", paint)
		_plate.name = "BrutePlates"
		var mark := _add_crack(machine.skeleton.get_node("OnPlateMark/PlateMark"), Vector3.ZERO, GLYPH_SIZE)
		mark.name = "PlateCrack"
		mark.rotation.y = PI
		return
	var parts := _parts()
	_dress_painted(_material)
	_windup_rig = parts["rig"].instantiate() as Skeleton3D
	_visual_parent().add_child(_windup_rig)
	_boots = BruteStride.new(_windup_rig)
	_contacts = BruteMask.Contacts.new(self, parts.patch, -half_height, 1.28, 0.68)
	for bone_name in ["SlamPadLeft", "SlamPadRight"]:
		var pad := _windup_rig.find_bone(bone_name)
		_pad_bones.append(pad)
		var pad_rest := _windup_rig.get_bone_rest(pad)
		_pad_rest.append(pad_rest.origin)
		_pad_positions.append(pad_rest.origin)
		var pad_rot := pad_rest.basis.get_rotation_quaternion()
		_pad_rest_rot.append(pad_rot)
		_pad_rotations.append(pad_rot)
	_rear_bone = _windup_rig.find_bone("BruteRear")
	_rear_rest = _windup_rig.get_bone_rest(_rear_bone)
	_rear_position = _rear_rest.origin
	_crew = MeshInstance3D.new()
	_crew.name = "BruteBody"
	_crew.mesh = parts["body"]
	_crew.set_surface_override_material(parts["flash"], _material)
	_visual_parent().add_child(_crew)
	_crew.skin = parts["skin"]
	_crew.skeleton = _crew.get_path_to(_windup_rig)
	_plate = MeshInstance3D.new()
	_plate.name = "BrutePlates"
	_plate.mesh = parts["plates"]
	var enamel := _plate_material(_rim_mask())
	BruteMask.finish(enamel, parts["enamel"])
	_plate.material_override = enamel
	_visual_parent().add_child(_plate)
	_plate.skin = _crew.skin
	_plate.skeleton = _plate.get_path_to(_windup_rig)
	_snarl = BruteMask.Snarl.new(_windup_rig)
	var crack := _add_crack(_plate, GLYPH_AT, GLYPH_SIZE)
	crack.name = "PlateCrack"
	for child in crack.get_children():
		if child is MeshInstance3D and child.material_override is StandardMaterial3D:
			_dress_painted(child.material_override as StandardMaterial3D)


static func _parts() -> Dictionary:
	if not _shared.is_empty():
		return _shared
	var scene := (load("res://assets/models/world_one/enemy_plated_brute.glb") as PackedScene).instantiate()
	var charcoal := _dress_painted(Palette.solid(Palette.CHARCOAL))
	var painted := Palette.solid(Color.WHITE)
	painted.vertex_color_use_as_albedo = true
	var flash := -1
	var source := scene.find_child("BruteBody", true, false) as MeshInstance3D
	var rig := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var skin: Skin = source.skin.duplicate()
	var body := BruteStride.split_boots(source.mesh, rig, skin)
	var mask := BruteMask.new().build(rig, skin)
	for surface in body.get_surface_count():
		var surface_material := body.surface_get_material(surface)
		if surface_material == null and not _warned_asset:
			_warned_asset = true
			push_warning("plated_brute: surface has no material; using default finish")
		var slot := surface_material.resource_name if surface_material != null else ""
		if slot == "fleet_paint":
			flash = surface
		body.surface_set_material(surface, painted if slot == "paint" else charcoal)
	if flash < 0:
		if not _warned_asset:
			_warned_asset = true
			push_warning("enemy_plated_brute.glb has no fleet_paint surface; using default finish")
		flash = 0
	for child in rig.get_children():
		child.free()
	rig.get_parent().remove_child(rig)
	var packed_rig := PackedScene.new()
	packed_rig.pack(rig)
	rig.free()
	_shared = {"body": body, "plates": mask, "enamel": BruteMask.boar_finishes(PLATE_CLOSED), "patch": BruteMask.Contacts.patch(),
		"flash": flash, "rig": packed_rig, "skin": skin}
	scene.free()
	return _shared


static var _mask: ImageTexture


static func _rim_mask() -> ImageTexture:
	if _mask == null:
		_mask = mask_texture([Color.BLACK, Color.WHITE], 2)
	return _mask


static func _reset() -> void:
	_shared.clear()
	_mask = null
	_warned_asset = false


func _slam_from() -> float:
	return grown(SLAM_RADIUS) - SLAM_INSIDE


func take_rank(rank: Dictionary) -> void:
	super(rank)
	attack_range = _slam_from()
	keep_far = attack_range * 0.9


func _wants_attack(to_ball: Vector3) -> bool:
	var reach := TRICK_RANGE if not affix.is_empty() and _next_affix else attack_range
	return (to_ball.length() <= reach or _can_hurl(to_ball) or _can_charge(to_ball)) and is_on_floor()


func is_charging() -> bool:
	return _charging and phase != Phase.ROAM


func _can_charge(to_ball: Vector3) -> bool:
	if not _charge_primed or not is_on_floor():
		return false
	var dist := Vector2(to_ball.x, to_ball.z).length()
	return dist >= CHARGE_MIN_RANGE and dist <= CHARGE_MAX_RANGE


func _can_hurl(to_ball: Vector3) -> bool:
	var player = _player()
	if player == null or not player.kit.hooked:
		return false
	var ball := _real_ball()
	var ground: float = terrain.height(ball.x, ball.z) if terrain != null else 0.0
	return ball.y - ground >= HURL_MIN and ball.y - global_position.y <= HURL_MAX_UP \
		and Vector2(to_ball.x, to_ball.z).length() <= HURL_RANGE


func _hook_player():
	var p = _player()
	if p != null:
		return p
	if target == null:
		return null
	return target.get("player") if "player" in target else target


func _roam(to_ball: Vector3) -> Vector3:
	if PackPressure.is_harpooned_by(self, _hook_player()):
		anchor_braced = true
		braced_ticks += 1
		return Vector3.ZERO
	anchor_braced = false
	return super(to_ball)


func _haul(to_ball: Vector3) -> Vector3:
	anchor_braced = false
	return super(to_ball)


func _step_counter(delta: float, tick_dt: float) -> void:
	super._step_counter(delta, tick_dt)
	if _dead or phase != Phase.WARN:
		return
	if _affix_attack and String(affix.get("behaviour", "")) == "verb_brace":
		return
	var player = _hook_player()
	if not PackPressure.is_harpooned_by(self, player):
		return
	var pv: Vector3 = player.planar_velocity() if player.has_method("planar_velocity") else Vector3.ZERO
	var winching := PackPressure.is_winching_enemy(self, player)
	if winching or Vector2(pv.x, pv.z).length() >= YANK_CANCEL_SPEED:
		yank_cancels += 1
		anchor_braced = false
		if world_root != null and is_inside_tree():
			FxLibrary.burst(world_root, "brass_spark", global_position + Vector3.UP * 1.4, 14)
			FxLibrary.burst(world_root, "steam_puff", global_position + Vector3.UP * 1.2, 8)
		_stagger()


func attack_lead(to_ball: Vector3) -> float:
	if _can_hurl(to_ball):
		return SLAM_WARN
	if not affix.is_empty() and _next_affix:
		return float(affix.warn_seconds)
	if _can_charge(to_ball):
		return CHARGE_WARN + maxf(0.0, to_ball.length() - CHARGE_HIT_REACH) / CHARGE_SPEED
	return SLAM_WARN


func _commit(to_ball: Vector3) -> Node3D:
	_slam_recovery = false
	var keep_pose := _noticing() and reaction_pivot != null
	var pose := reaction_pivot.global_transform if keep_pose else Transform3D.IDENTITY
	_facing(to_ball)
	if keep_pose:
		reaction_pivot.global_transform = pose
	_charging = false
	_charge_hit_player = false
	_charge_crashed = false
	_hurl = _can_hurl(to_ball)
	if _hurl:
		warn_seconds = SLAM_WARN
		live_seconds = SLAM_LIVE
		_affix_attack = false
		var aim: Vector3 = SwingArc.forecast(_player(), warn_seconds)
		_clear_telegraph()
		_telegraph = Telegraph.aerial_ring(world_root, terrain, Threat.Type.PROJECTILE,
			aim - Vector3.UP * HURL_BAND * 0.5, grown(HURL_RADIUS), HURL_BAND)
		_telegraph.set_flight(global_position + Vector3.UP * 2.5, HURL_LOB)
		_facts_begin(_telegraph)
		return _telegraph
	_affix_attack = not affix.is_empty() and _next_affix
	if not affix.is_empty():
		_next_affix = not _next_affix
		warn_seconds = float(affix.warn_seconds) if _affix_attack else SLAM_WARN
	if _affix_attack:
		live_seconds = SLAM_LIVE
		match String(affix.behaviour):
			"target_stamp":
				return _commit_ring(Threat.Type.INSTANT, _ball(), affix.radius, affix.reach)
			"rail_strike":
				return _commit_lane(Threat.Type.LANE, global_position, to_ball, affix.length, affix.width, affix.reach)
			"rear_blast":
				return _commit_ring(Threat.Type.INSTANT, global_position - global_basis.z * float(affix.offset), affix.radius, affix.reach)
			"arc_fence":
				var flat_to := Vector3(to_ball.x, 0.0, to_ball.z)
				var forward_dir := flat_to.normalized() if flat_to.length() > 0.05 else -global_basis.z
				var fence_dir := Vector3(-forward_dir.z, 0.0, forward_dir.x).normalized()
				var anchor := _ball() - fence_dir * (float(affix.length) * 0.5)
				return _commit_lane(Threat.Type.LANE, anchor, fence_dir, affix.length, affix.width, affix.reach)
			"slag_wake":
				return _commit_ring(Threat.Type.INSTANT, global_position - global_basis.z * float(affix.offset), affix.radius, affix.reach)
			"pressure_surge", "cave_tremor", "rubble_shell":
				return _commit_ring(Threat.Type.INSTANT, global_position, affix.radius, affix.reach)
			"burrow_ambush", "line_snare":
				return _commit_ring(Threat.Type.INSTANT, _ball(), affix.radius, affix.reach)
			"verb_brace", "wind_shear":
				return _commit_lane(Threat.Type.LANE, global_position, to_ball, affix.length, affix.width, affix.reach)
	if _can_charge(to_ball):
		_charging = true
		_charge_primed = false
		warn_seconds = CHARGE_WARN
		live_seconds = CHARGE_TIME
		var flat := Vector3(to_ball.x, 0.0, to_ball.z)
		_charge_dir = flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
		_clear_telegraph()
		_telegraph = Telegraph.secondary_lane(world_root, terrain, Threat.Type.LANE, global_position, _charge_dir, CHARGE_LENGTH, grown(CHARGE_WIDTH), CHARGE_WARN, 2.6)
		_telegraph.run_body(0.0, grown(CHARGE_HIT_REACH))
	else:
		warn_seconds = SLAM_WARN
		live_seconds = SLAM_LIVE
		_clear_telegraph()
		_telegraph = Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, grown(SLAM_RADIUS), 2.2, Palette.HAZARD, true)
	_facts_begin(_telegraph)
	return _telegraph


func _voice(tele: Node3D) -> void:
	super(tele)
	if _affix_attack:
		tele.mechanic_tag = String(affix.mechanic_tag)
		tele.warn_seconds = float(affix.warn_seconds)
	elif _charging:
		tele.mechanic_tag = "klaxon"
		tele.warn_seconds = CHARGE_WARN


func trigger_affix_warn(to_ball: Vector3) -> void:
	_next_affix = true
	_warn(to_ball)


func trigger_live() -> void:
	_go_live()


func _go_live() -> void:
	if _hurl:
		hurls += 1
		landed_attack = "plate_hurl"
		var thrown := telegraph()
		var target_ball := _real_ball()
		if thrown == null or not thrown.contains(target_ball):
			return
		var away: Vector3 = target_ball - thrown.center
		away.y = 0.0
		var heading := away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		hit_player.emit(HURL_DAMAGE, heading * HURL_SHOVE + Vector3.DOWN * 2.0)
		return
	if _charging:
		charges += 1
		landed_attack = "shield_charge"
		if world_root != null and is_inside_tree():
			FxLibrary.burst(world_root, "steam_puff", global_position, 6)
		return
	if _affix_attack:
		affix_attacks += 1
		landed_attack = String(affix.behaviour)
	else:
		slams += 1
		_charge_primed = true
		landed_attack = "slam"
		_shed_grit()
	var ring := telegraph()
	var ball := _real_ball()
	if ring == null or not ring.contains(ball):
		return
	var out: Vector3 = ball - (ring.center if _affix_attack else global_position)
	out.y = 0.0
	var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	hit_player.emit(float(affix.damage) if _affix_attack else SLAM_DAMAGE, dir * slam_shove + Vector3.UP * 3.0)


func _shed_grit() -> void:
	if world_root == null or not world_root.is_inside_tree() or lod_tier != LodTier.NEAR or EnemyMotion.motion_scale <= 0.0:
		return
	var stand: Node3D = _crew if machine == null else reaction_pivot
	var edge := WEIGHT_EDGE if machine != null else Vector3(1.6, PAD_PLANT - 0.31, 0.72) + PAD_REACH
	for side in [-1.0, 1.0]:
		var at := stand.to_global(edge * Vector3(side, 1.0, 1.0))
		var outward: Vector3 = stand.global_basis.x.normalized() * side
		var fan := Basis(Quaternion(Vector3.UP, (outward + Vector3.UP * 0.85).normalized()))
		for spray in [FxLibrary.burst(world_root, "crack_debris", at, 22, Palette.SANDSTONE.darkened(0.28)),
				FxLibrary.burst(world_root, "brass_spark", at, 16), FxLibrary.burst(world_root, "steam_jet", at, 8, Palette.SANDSTONE),
				FxLibrary.burst(world_root, "steam_puff", at + Vector3.UP * 0.25, 10, Palette.SAND.darkened(0.12))]:
			spray.global_basis = fan
	var center := stand.to_global(Vector3(0.0, PAD_PLANT - 0.24, 1.35))
	FxLibrary.burst(world_root, "steam_puff", center, 12, Palette.SANDSTONE.lightened(0.10))


func _live_motion(_to_ball: Vector3) -> Vector3:
	if _charging and not _charge_crashed:
		return _charge_dir * CHARGE_SPEED
	return Vector3.ZERO


func _live(_delta: float) -> bool:
	if not _charging:
		return true
	var lane := telegraph()
	if lane == null or _charge_crashed:
		return false
	var along: float = (global_position - lane.center).dot(lane.dir)
	lane.run_body(along, grown(CHARGE_HIT_REACH))
	if not _charge_hit_player:
		var ball := _real_ball()
		var flat := Vector3(ball.x - global_position.x, 0.0, ball.z - global_position.z)
		if flat.length() <= grown(CHARGE_HIT_REACH) and lane.contains(ball):
			_charge_hit_player = true
			landed_attack = "shield_charge"
			hit_player.emit(CHARGE_DAMAGE, _charge_dir * CHARGE_SHOVE + Vector3.UP * 3.0)
	if along >= 2.0 and (_try_break_destructible() or _try_crash_brute() or _try_crash_wall()):
		return false
	return along < lane.length


func _on_end() -> void:
	_slam_recovery = phase == Phase.LIVE and not (_charging or _hurl or _affix_attack)
	_charging = false
	_charge_hit_player = false
	_charge_crashed = false
	warn_seconds = SLAM_WARN
	live_seconds = SLAM_LIVE


func _destructibles() -> Node:
	if fleet != null and fleet.ctx != null and is_instance_valid(fleet.ctx.destructibles):
		return fleet.ctx.destructibles
	if world_root != null and is_instance_valid(world_root):
		for child in world_root.get_children():
			if child.has_method("on_blast") and child.has_method("intact_count"):
				return child
	return null


func _try_break_destructible() -> bool:
	var props := _destructibles()
	if props == null:
		return false
	var before := int(props.intact_count())
	if before <= 0:
		return false
	props.on_blast(global_position + _charge_dir * 1.4, CHARGE_BREAK_RADIUS, "brute_charge", 0, 5)
	if int(props.intact_count()) < before:
		_on_charge_crash("destructible")
		return true
	return false


func _try_crash_brute() -> bool:
	if not is_inside_tree():
		return false
	for other in get_tree().get_nodes_in_group("enemy"):
		if other == self or not is_instance_valid(other) or other.is_dead() or other.kind != "plated_brute":
			continue
		var to_other: Vector3 = other.global_position - global_position
		var flat := Vector3(to_other.x, 0.0, to_other.z)
		if flat.length() <= radius + float(other.radius) + 1.4 and flat.dot(_charge_dir) > 0.0:
			if other.has_method("strip_outer_plate"):
				other.strip_outer_plate()
			other.knock(_charge_dir, 14.0)
			if "stun_left" in other:
				other.stun_left = maxf(float(other.stun_left), STAGGER_WINDOW)
			_on_charge_crash("brute")
			return true
	return false


func _try_crash_wall() -> bool:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if not BallRules.world_face(hit.get_collider()):
			continue
		var n := hit.get_normal()
		if n.angle_to(Vector3.UP) <= floor_max_angle:
			continue
		var flat_n := Vector3(n.x, 0.0, n.z)
		if flat_n.length_squared() < 0.01:
			continue
		if -_charge_dir.dot(flat_n.normalized()) >= 0.70:
			_on_charge_crash("wall")
			return true
	return false


func strip_plate() -> bool:
	return strip_outer_plate()


func strip_outer_plate() -> bool:
	if plates <= 0:
		return false
	plates = 0
	plates_popped += 1
	_drop_plate()
	if fleet != null:
		fleet.discover("plate_peel", global_position)
	return true


func _on_charge_crash(cause: String) -> void:
	_charge_crashed = true
	charge_crashes += 1
	last_crash_cause = cause
	strip_outer_plate()
	stun_left = maxf(stun_left, STAGGER_WINDOW)
	staggers += 1
	if world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "brass_spark", global_position + _charge_dir * 1.2, 16)
		FxLibrary.burst(world_root, "steam_puff", global_position, 8)


class FlungPlate extends Node3D:
	const LIFE := 0.72
	const GRAVITY := 24.0
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var floor_y := -INF
	var _t := 0.0

	func _physics_process(delta: float) -> void:
		_t += delta
		vel.y -= GRAVITY * delta
		global_position += vel * delta
		if global_position.y < floor_y:
			global_position.y = floor_y
			vel.y = absf(vel.y) * 0.35
			vel.x *= 0.65
			vel.z *= 0.65
		rotation += spin * delta * EnemyMotion.motion_scale
		var fade := clampf((_t - LIFE * 0.55) / (LIFE * 0.45), 0.0, 1.0)
		var s := maxf(0.01, 1.0 - fade)
		scale = Vector3.ONE * s
		if _t >= LIFE:
			queue_free()


func _drop_plate() -> void:
	if machine != null:
		_throw_logs()
	elif _plate != null:
		_fling_plate()
		_plate.visible = false


# The stoplogs it wears for armour go all at once with the clamps that hold them, and its face with them.
func _throw_logs() -> void:
	var loose := []
	for part in machine.parts():
		if part.name in LOGS:
			loose.append({"node": machine.take_off(part.name), "weight": part.weight, "rolls": part.rolls})
	if loose.is_empty() or world_root == null or not is_inside_tree():
		for row in loose:
			row.node.free()
		return
	var at: Vector3 = loose[0].node.transform.origin
	FxLibrary.burst(world_root, "brass_spark", at, 14)
	FxLibrary.burst(world_root, "plate_chunks", at, 10)
	EnemyMotion.fling_parts(loose, get_parent(), _shed_way(Vector3.ZERO), _shed_floor())


func _fling_plate() -> void:
	if _plate == null or world_root == null or not is_inside_tree():
		return
	var at := _plate.global_position
	FxLibrary.burst(world_root, "brass_spark", at, 14)
	FxLibrary.burst(world_root, "plate_chunks", at, 10)
	if _plate.mesh == null or _plate.mesh is PrimitiveMesh:
		return
	var flung := FlungPlate.new()
	flung.name = "FlungBrutePlate"
	world_root.add_child(flung)
	flung.global_transform = _plate.global_transform
	var view := MeshInstance3D.new()
	view.name = "PlateShard"
	view.mesh = _plate.mesh
	view.material_override = _plate.material_override
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flung.add_child(view)
	var out := global_position - _real_ball()
	out.y = 0.0
	var dir := out.normalized() if out.length() > 0.1 else -global_basis.z
	flung.vel = dir * 9.5 + Vector3.UP * 8.5 + global_basis.x * 2.5
	flung.spin = Vector3(11.0, 6.5, -8.0)
	if terrain != null and terrain.has_method("height"):
		flung.floor_y = float(terrain.height(at.x, at.z)) + 0.15


func on_struck(hit_kind: String, _part: String, result: Dictionary) -> void:
	note_player_bait(hit_kind)
	if result.get("full", false) and plates == 0 and plates_popped > 0 and fleet != null:
		fleet.discover("plate_peel", global_position)
	if result.get("full", false) and plates > 0:
		plates -= 1
		plates_popped += 1
		_absorb = true
		_drop_plate()


func absorbs_hit(result: Dictionary) -> bool:
	return bool(result.get("full", false)) and plates > 0


func take_damage(amount: float) -> float:
	if _absorb:
		_absorb = false
		flash()
		return 0.0
	return super.take_damage(amount)


func _move(delta: float, desired: Vector3) -> void:
	var before := global_position
	super(delta, desired)
	if _boots == null:
		return
	var walking := windup_pose_enabled and phase == Phase.ROAM and lod_tier == LodTier.NEAR \
		and is_on_floor() and _knocked_speed() < 1.0 and EnemyMotion.active()
	_boots.advance(delta, global_position - before, _crew.global_transform, EnemyMotion.motion_scale if walking else 0.0)
	if lod_tier == LodTier.NEAR and is_on_floor():
		_contacts.project(reaction_pivot.transform * _crew.transform, get_floor_normal(), _boots.sole(0), _boots.sole(1))
	else:
		_contacts.hide()


func _pose() -> void:
	if _windup_rig == null:
		return
	# Finish the transition to rest once, including after cancellation or pooling.
	var resting := phase == Phase.ROAM and not _slam_recovery and not _charging
	var weight := _boots.weight
	if resting and _resting and weight.is_equal_approx(_last_weight):
		return
	_resting = resting
	_last_weight = weight
	var lift := 0.0
	var pitch := 0.0
	var press := 0.0
	var rock := 0.0
	var rebound := 0.0
	var gaze := 0.0
	var releasing := false
	var rise := 0.0
	var swing := 0.0
	var posing := not resting and windup_pose_enabled and not is_dead() and _in_play()
	if posing:
		if _charging:
			var brace := smoothstep(0.0, 1.0, _warn_progress()) if phase == Phase.WARN else 1.0
			pitch = CHARGE_LEAN_ANGLE * brace
			lift = CHARGE_PAD_DROP * brace
		elif _hurl or _affix_attack:
			if phase == Phase.WARN:
				var progress := clampf(_warn_progress(), 0.0, 1.0)
				lift = PAD_RISE * progress * progress
				pitch = REAR_ANGLE * progress * progress
			elif phase == Phase.LIVE:
				var drop := clampf(_t / PAD_DROP_SECONDS, 0.0, 1.0)
				lift = lerpf(PAD_RISE, PAD_PLANT, drop)
				pitch = REAR_ANGLE * (1.0 - drop)
		elif phase == Phase.WARN:
			rise = smoothstep(0.0, 0.8, _warn_progress())
			swing = clampf(1.0 - (warn_seconds - _t) / DOWNSWING, 0.0, 1.0)
			var ease_swing := smoothstep(0.0, 0.92, swing)
			press = ease_swing * ease_swing
			rock = rise * (1.0 - ease_swing)
			gaze = smoothstep(0.0, 0.32, rise) - 1.46 * smoothstep(0.52, 1.0, rise) - 0.54 * ease_swing
			lift = lerpf(PAD_RISE * rise, PAD_PLANT, press)
			pitch = lerpf(REAR_ANGLE * rise, SLAM_PITCH, ease_swing)
		elif phase == Phase.LIVE:
			press = 1.0
			gaze = -1.0
			lift = PAD_PLANT
			pitch = SLAM_PITCH + 2.5 * sin(PI * _t / SLAM_LIVE)
		elif _slam_recovery:
			releasing = true
			press = 1.0 - smoothstep(0.055, 0.19, _t)
			gaze = -1.0 + 2.0 * smoothstep(0.045, 0.18, _t) - smoothstep(0.21, 0.45, _t)
			rebound = smoothstep(0.055, 0.16, _t) - smoothstep(0.16, 0.29, _t)
			pitch = SLAM_PITCH * press - 11.0 * rebound
			_slam_recovery = _t < PAD_SETTLE + PAD_STAGGER
	gaze *= EnemyMotion.motion_scale
	if not is_equal_approx(gaze, _last_gaze):
		if gaze > 0.0 or _last_gaze > 0.0:
			_plate.set_blend_shape_value(0, maxf(0.0, gaze))
		if gaze < 0.0 or _last_gaze < 0.0:
			_plate.set_blend_shape_value(1, maxf(0.0, -gaze))
		_last_gaze = gaze
	var reach := maxf(press, smoothstep(0.0, 0.85, swing))
	for index in _pad_bones.size():
		var bone := _pad_bones[index]
		var extension := reach
		var bounce := 0.0
		if releasing:
			var age := _t - index * PAD_STAGGER
			bounce = smoothstep(0.29, 0.45, age) - smoothstep(0.45, PAD_SETTLE, age)
			lift = lerpf(PAD_PLANT, 0.16, smoothstep(0.29, 0.45, age)) - 0.16 * smoothstep(0.45, PAD_SETTLE, age)
			extension = 1.0 - smoothstep(0.30, 0.50, age)
		var side := -1.0 if index == 0 else 1.0
		var sway := weight.x * side
		var follow := weight + Vector3(0.0, sway * 0.47 + weight.y * 0.42, sway * 1.42)
		follow += Vector3(0.28 * side, 0.0, -0.52) * rock
		follow += PAD_REACH * Vector3(side, 1.0, 1.0) * extension
		var point := _pad_rest[index] + Vector3.UP * lift + follow
		if not point.is_equal_approx(_pad_positions[index]):
			_windup_rig.set_bone_pose_position(bone, point)
			_pad_positions[index] = point
		var pad_pitch := (-13.0 * rock + 11.0 * press - 9.0 * bounce) * EnemyMotion.motion_scale
		var pad_roll := (8.0 * rock - 4.0 * press + 6.0 * bounce) * side * EnemyMotion.motion_scale
		var pad_yaw := (-5.0 * rock + 3.5 * press) * side * EnemyMotion.motion_scale
		var pad_tilt := Basis(Vector3.UP, deg_to_rad(pad_yaw)) \
			* Basis(Vector3.BACK, deg_to_rad(pad_roll)) \
			* Basis(Vector3.RIGHT, deg_to_rad(pad_pitch))
		var pad_rot := (pad_tilt * Basis(_pad_rest_rot[index])).get_rotation_quaternion()
		if not pad_rot.is_equal_approx(_pad_rotations[index]):
			_windup_rig.set_bone_pose_rotation(bone, pad_rot)
			_pad_rotations[index] = pad_rot
	# Load over the heels, then pitch forward cleanly with face, tusks, and steam clear of the dirt.
	var shift := Vector3(0.0, 0.48, -0.28) * rock + Vector3(0.0, -0.04, 0.44) * press
	shift += Vector3(0.0, 0.18, -0.14) * rebound
	var rear := _rear_rest.origin + weight + shift
	if not rear.is_equal_approx(_rear_position):
		_windup_rig.set_bone_pose_position(_rear_bone, rear)
		_rear_position = rear
	var twist := (2.5 * sin(PI * swing) - 3.0 * rebound + 1.5 * press) * EnemyMotion.motion_scale
	if not is_equal_approx(pitch, _last_pitch) or not is_equal_approx(twist, _last_twist):
		var tilt := Basis(Vector3.UP, deg_to_rad(twist)) \
			* Basis(Vector3.BACK, deg_to_rad(twist * 0.55)) \
			* Basis(Vector3.RIGHT, deg_to_rad(pitch))
		_windup_rig.set_bone_pose_rotation(_rear_bone, (tilt * _rear_rest.basis).get_rotation_quaternion())
		_last_pitch = pitch
		_last_twist = twist
	var show_snarl := posing and not (_charging or _hurl or _affix_attack) and _plate.visible
	if not show_snarl or lod_tier != LodTier.NEAR or EnemyMotion.motion_scale <= 0.0:
		_rest_mask()
	elif phase == Phase.WARN:
		_snarl.load_up(rise, swing, EnemyMotion.motion_scale)
	elif phase == Phase.LIVE:
		_snarl.plant(_t, EnemyMotion.motion_scale)
		_vent(Breath.STRIKE)
	elif _slam_recovery:
		_snarl.release(_t, EnemyMotion.motion_scale)
		if _t >= 0.1 and _t < 0.35:
			_vent(Breath.RELEASE)
	else:
		_rest_mask()


func _rest_mask() -> void:
	_snarl.rest()
	if _breath != Breath.NONE:
		_breath = Breath.NONE
		for steam in _vents:
			steam.emitting = false
			steam.hide()


func _build_vents() -> void:
	var plume: ParticleProcessMaterial
	for label in ["VentLeft", "VentRight"]:
		var steam := FxLibrary.build("steam_puff")
		if plume == null:
			plume = steam.process_material.duplicate() as ParticleProcessMaterial
			plume.initial_velocity_min = 6.4
			plume.initial_velocity_max = 8.5
			plume.scale_min = 0.4
			plume.scale_max = 0.68
			plume.spread = 8.0
		steam.process_material = plume
		steam.name = label
		steam.lifetime = 0.22
		steam.explosiveness = 0.36
		_plate.add_child(steam)
		_vents.append(steam)


func _vent(breath: Breath) -> void:
	if _vents.is_empty():
		_build_vents()
	for index in _vents.size():
		var steam := _vents[index]
		var side := -1.0 if index == 0 else 1.0
		steam.position = _snarl.nostril(side)
		if breath != _breath:
			var exhale := breath == Breath.RELEASE
			var flow := Vector3(side, 0.52, 1.16) if exhale else Vector3(side, -0.18, 0.96)
			steam.speed_scale = 0.72 if exhale else 1.35
			FxLibrary.fire(steam, "steam_puff", "", steam.amount, steam.global_position, Color("cbecff"), Vector3.ZERO, 0.0)
			steam.basis = Basis(Quaternion(Vector3.UP, flow.normalized()))
	_breath = breath
