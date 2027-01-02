extends Node3D

const BallStep := preload("res://src/movement/ball_step.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const RigidBall := preload("res://src/movement/rigid_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Palette := preload("res://src/core/palette.gd")
const Augments := preload("res://src/movement/augments.gd")
const AugmentKit := preload("res://src/movement/augment_kit.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Stoop := preload("res://src/movement/stoop.gd")
const Grip := preload("res://src/movement/grip.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Contact := preload("res://src/movement/contact.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ChainState := preload("res://src/combat/chain.gd")
const Dunk := preload("res://src/combat/dunk.gd")
const Redline := preload("res://src/combat/redline.gd")
const ExceptionHold := preload("res://src/movement/exception_hold.gd")
const FastSolids := preload("res://src/movement/fast_solids.gd")


const STOMP := "stomp"
const RAM := "ram"
const SLAM := "slam"
const BOW_REACH := 1.0
const CRUSH_PASS := 0.3
const SWARM_BOWL_WEIGHT := 0.6
# Longer than the gun takes to reload, so holding the trigger on a machine never drops the sprint.
const SPRINT_FEED_S := 1.2
const STOMP_SPEED := 3.0
# How steeply up the way from the machine to the ball must point for a stomp.
const STOMP_RISE := 0.3
# A face of a machine is its side as long as its normal points up from the ground, or down to it, by less than this.
const UPRIGHT := 0.5
# The share of its speed that a ball keeps when it rams a solid machine coming down on it.
const RAM_KEEPS := 0.25
# The share it keeps when it knocks a light machine aside that lives: a crowd of them slows it, one does not. A ball that
# meets its side pays less, one that only brushes it nothing.
const RAM_ROLLS_ON := 0.85
# ... and of one that wrecks a heavy machine which stood up to it: about a third of the speed.
const WRECK_ROLLS_ON := 0.67
# How fast that machine flies off. It comes to rest about 8 m away, beside the ball's way and ahead of the ram, where the
# player finds it again. The full shove of a ram carries a light one three times as far.
const ASIDE_MPS := 16.0
# The share of its speed a ball brings toward a machine that it means to ram: within 60 degrees.
const HEAD_ON := 0.5
# So long after a shove a meeting is still judged by the way the ball had before it.
const SHOVE_COUNTS_S := 0.3
# A push that adds less than this in one step (m/s) is a pull that the ball steers through, not a blow.
const BLOW_MPS := 1.0
const CC_IGNORED_GAP_MS := 250
const SKID_REACH := 10.0
const SKID_CONE := 0.35
const SKID_INNER := 1.5
const SKID_REFUND := 0.5
const REND_PULL := 0.8
const DRAG_SECONDS := 0.4
const AIM_CONE_LENGTH := 5.0
const AIM_CONE_HALF := 0.3
const AIM_CONE_CLEAR := 1.3
# How long a push off a wall is shown, and how far its arrow reaches: the first of a run, then every other.
const FIRST_KICK := Vector2(0.6, 8.0)
const KICK := Vector2(0.35, 6.0)
const DRY_FIRE_HOLD := 0.25
const LET_GO_HOLD := 0.15
# How long after a worn part tears off a press of Ctrl still belongs to the line that let go.
const TORN_S := 0.35
const BROKE_HOLD := 0.3
const LANDS_HOLD := 0.1
# A ball slower than this gets no nearer to a wall worth waiting for, so its use key is refused at once.
const PLANT_WAITS_MPS := 4.0
const REFUSE_REST := 0.5
const SHATTER_MARGIN := 0.25

signal shockwave(position: Vector3, strength: float)
# The ball is somewhere else from now on, and rolled over nothing on the way.
signal put_elsewhere
signal swing_launched(at: Vector3)
signal line_spliced(start: Vector3, end: Vector3)
signal ran_through(body: Node3D)
signal line_tied(now: Node3D, at: Vector3)
signal struck(enemy: Node3D, kind: String, force: float)

const GIVEN_WAY_MPS := 2.0

var tuning
var events
var state := BallState.new()
var kit := AugmentKit.new()
var abilities = kit.abilities
var tree = kit.tree
var class_def: Resource
var indicator: Node3D
var intent := Intent.new()
# Whether the player struck out in this tick, read before any tool takes the press for itself.
var struck_out := false
var source = Intent.Source.new()
var drive_basis := Basis.IDENTITY
# Where the player looks, for aim and facing. Null while the held keys are read in the view's own
# frame, which they are unless something reads them another way, as the Lamp Warden's tubes do.
var seen_basis: Variant = null
var spawn_point := Vector3.ZERO
var crush_check := Callable()
var heft_of := Callable()
var mass_of := Callable()
var pressure_grant := Callable()
var hulk_launch := Callable()
var interact_claim := Callable()
# Looks for what the hook would take now. Without it the last look stands.
var look_for_aim := Callable()
var talk_claim := Callable()
var pole_throw := Callable()
# The push off a wall that is being shown (show_kick), and whether this run had one before.
var _kick := {}
var _kicked := false
var _cc_ignored_at := {}
var immune_left := 0.0
var _smashes := {}
var _drags := {}
var smash_landing: Node3D
var chain := ChainState.new()
var dunk := Dunk.new()
var redline := Redline.new()
var _landing_mult := 1.0
var _strike_target: Node3D
var _strike_kind := ""
var _approach_speed := 0.0
var set_piece_phase := Callable()
# Whether something carries the ball (src/core/ball_carry.gd).
var carried_by := Callable()
var line_load_of := Callable()
var _fire_latched := false
var _click_held := false

var _rigid
var _visual_root: Node3D
var _pod_mount: Node3D
var _juice: Node3D
var _mesh: MeshInstance3D
var _roll_mount: Node3D
const GlideSail := preload("res://src/movement/glide_sail.gd")
var _wings: GlideSail
var _pylon: Node3D
var _plate_rim: MeshInstance3D
var _roll := Basis.IDENTITY
const SPIN_AIR_DAMP := 0.25
const SPIN_HELD_DAMP := 2.5
var _spin_on := false
var _spin_basis := Basis.IDENTITY
var _spin_omega := Vector3.ZERO
var _spin_set_tick := -10
var _spin_held := false
var _spin_freeze := false
var _spin_offset := Basis.IDENTITY
var _frozen := false
var _resting := false
var _storm := false
var _was_hooked := false
var _brake_was_held := false
# The last physics tick in which a ride carried the ball, and whether the slam's key went down on it and is still held.
var _ridden_at := -2
var _slam_waits := false
var _winch_was_held := false
var _ctrl_claimed := false
var _torn_left := 0.0
# How long a press of the use key still waits for a wall to plant on.
var _plant_waits := 0.0
var _line_state := ""
var _line_target = null
var _line_anchor := Vector3.ZERO
var _line_hold := 0.0
var _line_standing := false
var _bow: Area3D
var speed_bank := {}
var _speed_bank_airborne := false
var _speed_bank_jumped := false
enum BankMove { NONE, JUMP, SLIDE, SLIDE_FLIGHT }
var _speed_bank_chosen := BankMove.NONE
var _speed_bank_move_held := false
var _speed_bank_brake_held := false
var _speed_bank_rest_ticks := 0
var _speed_bank_rest_braked := false
var _bow_check_queued := false
var _crushing := {}
# Those rammed in passing or on the hull of a large machine at speed, and how long that ram still counts for them once
# they are apart again.
var _rammed_left := {}
# Machines the ball rolls through once because they fell out of its way, by id.
var _rolled_past := {}
# instance id -> how long a ram on its solid body still counts for one in passing
var _rammed_solid := {}
var _came := Vector3.ZERO
var _shoved_left := 0.0
var _crush_left := {}
# The step in which a ram last let the ball roll on, and the speed it left, as long as nothing else has set one since.
var _rolled_on_step := -2
var _rolled_on := Vector3.ZERO
var exceptions
var _destructibles: Node = null
var _destructibles_class := Callable()
var air_draw_active := false
var air_draw_left := Tuning.KEST_AIR_DRAW_MAX_S
var _kest_wall_kick_faces := {}
var _kest_wall_aim := {}
var last_kest_wall_kick := {}
var last_spire_vault := {}
var _recoil_air_shots := 0


func setup(tuning_ref, events_ref, spawn: Vector3) -> void:
	tuning = tuning_ref
	events = events_ref
	spawn_point = spawn

	_rigid = RigidBall.new()
	_rigid.name = "RigidBall"
	add_child(_rigid)
	exceptions = ExceptionHold.new(_rigid, Tuning.RADIUS)
	add_child(FastSolids.new(_rigid, exceptions, _meets_in_passing))
	_rigid.setup(tuning, state)
	_rigid.intent = intent
	_rigid.kit = kit
	_rigid.drives_contact = _drives_contact
	_rigid.velocity_setting.connect(_keep_spin)
	_rigid.teleporting.connect(_spin_clear)
	_rigid.enemy_touched.connect(_on_enemy_touched)
	_rigid.slammed.connect(_on_rigid_slammed)
	_rigid.pylon_planted.connect(_on_pylon_planted)
	_rigid.pylon_ejected.connect(func(v: Vector3):
		# Rolling off along the wall is no push.
		if kit.mount_normal.y < Augments.WALKABLE_Y and v.length() > 1.0 and v.normalized().dot(kit.mount_normal) > 0.3:
			show_kick(v)
		events.dismounted.emit(v))
	_rigid.jumped.connect(func(air: bool): events.jumped.emit(air))
	_rigid.boosted.connect(_on_boosted)
	_rigid.kit_fact.connect(_on_kit_fact)
	tree.events = events
	tree.picked.connect(_on_tree_picked)
	tree.chain_grew.connect(func(cap: int): chain.cap = cap)
	events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int): kit.rewind_left = 0.0)
	events.player_died.connect(func(): kit.drop_line("reset"))
	events.player_died.connect(func(): dunk.clear("reset"))
	events.stage_content_cleared.connect(func(_reason: String): dunk.clear("reset"))
	events.player_died.connect(func(): redline.clear())
	events.stage_entered.connect(func(_stage: int, _retry: bool): redline.clear())
	events.near_miss.connect(func(_kind: String, at: Vector3): redline.skim(state.tier, at))
	redline.cooked_off.connect(_redline_blast)
	redline.detonated.connect(_redline_blast)
	_smashes = {"arc": _smash_arc, "skid": _smash_skid, "demo": _smash_demo, "rend": _smash_rend, "stamp": _smash_stamp}
	events.run_started.connect(func(class_id: String):
		fit_class(ClassDef.by_id(class_id))
		_kick = {}
		_kicked = false
		chain.reset()
		redline.set_mode(tuning.option("heat"))
		redline.reset_counts()
		tree.world_one = tuning.world_one()
		tree.open_checkpoint())
	events.stage_entered.connect(func(_stage: int, _retry: bool): abilities.refill())
	events.stage_content_cleared.connect(func(_reason: String): abilities.refill())
	events.slot_cast.connect(func(_slot: String, _id: String, _at: Vector3): snap_slots("cast"))
	events.ultimate_started.connect(func(_id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float):
		snap_slots("ultimate"))
	events.stage_entered.connect(func(_stage: int, _retry: bool): snap_slots("reset"))
	events.stage_content_cleared.connect(func(_reason: String): snap_slots("reset"))
	events.player_died.connect(func(): snap_slots("reset"))
	events.run_ended.connect(func(_won: bool): snap_slots("reset"))
	events.world_fact.connect(func(kind: String, _at: Vector3):
		if kind in ["ride_chute", "ride_grapple_line", "ride_bowl", "ride_drop", "ride_ledge",
			"kicker_launch", "ride_glide_drop", "thermal_ride", "ride_hop", "crater_ride", "lift_fired"]:
			_clear_speed_bank())
	_rigid.landed.connect(func(impact: float): events.landed.emit(impact))
	_rigid.bumped.connect(func(at: Vector3, normal: Vector3, speed: float): events.bumped.emit(at, normal, speed))
	_rigid.jumped.connect(func(air: bool):
		if not air:
			_speed_bank_jumped = true
		_speed_bank_chosen = BankMove.JUMP
		_speed_bank_airborne = false)

	# Everything under the player is placed per frame in _process, which interpolation
	# must leave alone; only the body is ticked by physics and interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rigid.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON

	_visual_root = Node3D.new()
	_visual_root.name = "Visual"
	add_child(_visual_root)
	_juice = Node3D.new()
	_juice.name = "Juice"
	_visual_root.add_child(_juice)
	_pod_mount = Node3D.new()
	_pod_mount.name = "PodMount"
	_visual_root.add_child(_pod_mount)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = preload("res://src/movement/rolling_shell.gd").mesh(Tuning.RADIUS)
	_mesh.material_override = Palette.ball_material()
	_juice.add_child(_mesh)
	_roll_mount = Node3D.new()
	_roll_mount.name = "RollMount"
	_mesh.add_child(_roll_mount)

	_build_bow()
	_build_augment_visuals()
	indicator = Indicator.new()
	indicator.name = "Indicator"
	indicator.ball_at = shown_position
	add_child(indicator)
	_rigid.set_active(true)
	reset_to(spawn_point)


func body() -> RigidBall:
	return _rigid


func active_body() -> RigidBody3D:
	return _rigid


func ball_position() -> Vector3:
	return _rigid.global_position


func shown_transform() -> Transform3D:
	if is_inside_tree() and get_tree().physics_interpolation and not _rigid.placing:
		return _rigid.get_global_transform_interpolated()
	return _rigid.global_transform


func shown_position() -> Vector3:
	return shown_transform().origin


func juice_node() -> Node3D:
	return _juice


func pod_mount() -> Node3D:
	return _pod_mount


func roll_node() -> Node3D:
	return _roll_mount


func speed_tier() -> int:
	return state.tier


func speed_fraction() -> float:
	return SpeedTier.fraction(state.velocity.length(), tuning.f("cruise"))


func planar_velocity() -> Vector3:
	return Vector3(state.velocity.x, 0.0, state.velocity.z)


func view_basis() -> Basis:
	return drive_basis if seen_basis == null else seen_basis


func drive_heading() -> Vector3:
	return Rules.wish_direction(intent, drive_basis, state)


# The level way the player holds, whatever the ball rolls on: up to length 1, zero with no key held.
func held_heading() -> Vector3:
	return Rules.level_way(intent, drive_basis)


# Where a boost pressed now would go.
func boost_heading() -> Vector3:
	return Rules.boost_way(state, drive_heading(), -view_basis().z)


func add_external_accel(accel: Vector3) -> void:
	if _frozen:
		return
	_rigid.external_accel += accel


# For this tick the ground turns the ball by its own rule, as a water tube does, so W+D does not add its own.
func steered_by_ground() -> void:
	_rigid.ground_steers = not _frozen


func set_frozen(frozen: bool) -> void:
	_frozen = frozen
	_rigid.set_active(not frozen)
	if frozen:
		_clear_speed_bank()
		_rigid.external_accel = Vector3.ZERO


# A ball that was just put down waits on its slope for the player's first move. A hit sets it going as well.
func rest_until_moved() -> void:
	_resting = true
	_rigid.set_resting(true)


func _end_rest() -> void:
	if _resting:
		_resting = false
		_rigid.set_resting(false)


func frozen() -> bool:
	return _frozen


func is_frozen() -> bool:
	return _frozen


func visual_root() -> Node3D:
	return _visual_root


func reset_to(point: Vector3, velocity := Vector3.ZERO) -> void:
	BallStep.put_down()
	put_elsewhere.emit()
	_end_rest()
	_bank_pending = {}
	_drags.clear()
	_clear_speed_bank()
	_speed_bank_move_held = false
	_speed_bank_brake_held = false
	_speed_bank_rest_ticks = 0
	_speed_bank_rest_braked = false
	state.reset()
	kit.clear_runtime()
	chain.clear_active()
	_roll = Basis.IDENTITY
	_spin_clear()
	_was_hooked = false
	_brake_was_held = false
	_slam_waits = false
	_climb_slam_waits = -1.0
	_climb_s = 0.0
	_since_climb = INF
	_crest_s = 0.0
	_winch_was_held = false
	_ctrl_claimed = false
	_torn_left = 0.0
	_plant_waits = 0.0
	_line_state = ""
	_line_target = null
	_line_hold = 0.0
	_line_standing = false
	_shoved_left = 0.0
	air_draw_active = false
	air_draw_left = Tuning.KEST_AIR_DRAW_MAX_S
	_kest_wall_kick_faces.clear()
	_kest_wall_aim = {}
	last_kest_wall_kick = {}
	last_spire_vault = {}
	_recoil_air_shots = 0
	_rigid.external_accel = Vector3.ZERO
	_rigid.teleport(point, velocity)
	if _rigid.is_inside_tree():
		_rigid.reset_physics_interpolation()
	if _visual_root != null:
		# The body refuses a point that is no number and stays where it is. The drawing stays with it.
		if _visual_root.is_inside_tree():
			_visual_root.global_position = _rigid.global_position
			_visual_root.global_basis = Basis.IDENTITY
			_visual_root.reset_physics_interpolation()
		else:
			_visual_root.position = _rigid.position
			_visual_root.basis = Basis.IDENTITY


## Moves the ball out of something solid and leaves its speed, its line and its moves alone.
func shift_to(point: Vector3) -> void:
	_rigid.teleport(point, _rigid.linear_velocity)


func set_hemmed_in(value: bool) -> void:
	kit.hemmed_in = value


func set_velocity_now(velocity: Vector3, cause := "launched") -> void:
	cut_line(cause)
	_clear_speed_bank()
	_rolled_on_step = -2
	_rigid.set_velocity_now(velocity)


func _keep_spin() -> void:
	var tick := Engine.get_physics_frames()
	if state.grounded:
		_spin_end()
		return
	_spin_held = tick - _spin_set_tick <= 1
	_spin_set_tick = tick
	if _spin_on:
		return
	_spin_on = true
	_settle_offset(_body_basis())
	_spin_basis = (_body_basis() * _spin_offset).orthonormalized()
	_spin_omega = _rigid.angular_velocity


func _spin_end() -> void:
	if _spin_on:
		_spin_on = false
		_spin_freeze = true


func _body_basis() -> Basis:
	return shown_transform().basis.orthonormalized()


func _settle_offset(body_basis: Basis) -> void:
	if _spin_freeze:
		_spin_freeze = false
		_spin_offset = (body_basis.inverse() * _spin_basis).orthonormalized()


func _spin_clear() -> void:
	_spin_on = false
	_spin_freeze = false
	_spin_offset = Basis.IDENTITY


func _drawn_basis(body_basis: Basis, delta: float) -> Basis:
	body_basis = body_basis.orthonormalized()
	if _spin_on and state.grounded and Engine.get_physics_frames() - _spin_set_tick > 1:
		_spin_end()
	if _spin_on:
		var held := _spin_held and Engine.get_physics_frames() - _spin_set_tick <= 1
		_spin_omega *= exp(-(SPIN_HELD_DAMP if held else SPIN_AIR_DAMP) * delta)
		var w := _spin_omega.length()
		if w > 0.0001:
			_spin_basis = (Basis(_spin_omega / w, w * delta) * _spin_basis).orthonormalized()
		return _spin_basis
	_settle_offset(body_basis)
	return (body_basis * _spin_offset).orthonormalized()


var _bank_pending := {}
var bank_last := {}
var _bank_logging_deferred := false


func bank_geometry() -> Dictionary:
	var at := ball_position()
	var launch := Augments.bank_exit(state.velocity.length(), at - kit.anchor, view_basis(), kit)
	return _aim_cone(at, launch.normalized(), AIM_CONE_LENGTH * (1.0 + launch.length() / Augments.LAUNCH_CEILING), {"speed": launch.length()})


func _aim_cone(at: Vector3, dir: Vector3, length: float, more := {}) -> Dictionary:
	var shape := {"kind": "cone", "aim": true, "apex": at, "dir": dir, "length": length, "half_angle": AIM_CONE_HALF, "clear": AIM_CONE_CLEAR}
	shape.merge(more, true)
	return yours(shape)


func bank_shot() -> void:
	if kit.line_state == Augments.LINE_SMASH:
		_bank_pending = {"anchor": kit.anchor}
		return
	_bank_release(kit.anchor)


func _bank_release(anchor: Vector3) -> void:
	var incoming := state.velocity.length()
	var base := maxf(incoming, minf(Augments.LAUNCH_CEILING, maxf(incoming, 13.0) * 1.25 + 4.0))
	var launch := Augments.bank_exit(incoming, ball_position() - anchor, view_basis(), kit)
	Augments.mass_spend(kit, base)
	bank_last = {"entry": incoming, "exit": launch.length(), "dir": launch.normalized(), "pending_log": _bank_logging_deferred}
	kit.mounted = false
	kit.slingshot.cancel()
	set_velocity_now(launch, "bank")
	chain.let_go()
	events.dismounted.emit(launch)


func pay_chain(at: Vector3) -> float:
	var paid: Dictionary = chain.pay()
	_publish_chain(paid["events"], null, at)
	return float(paid["mult"])


# The shell is about to go off and the brake key would empty it now: on a line or a mount that key does something else.
func wants_vent() -> bool:
	return redline.fuse_left() > 0.0 and not kit.hooked and not kit.mounted


func in_set_piece() -> bool:
	if not set_piece_phase.is_valid():
		return false
	var phase := String(set_piece_phase.call())
	return phase != "idle" and phase != ""


# Whether a launch is carrying the ball right now, whatever the player holds.
func in_launch() -> bool:
	return set_piece_phase.is_valid() and String(set_piece_phase.call()) == "flight"


func fit_class(def: Resource) -> void:
	class_def = def
	air_draw_active = false
	air_draw_left = Tuning.KEST_AIR_DRAW_MAX_S
	_kest_wall_kick_faces.clear()
	_kest_wall_aim = {}
	tree.reset(def.id if def != null else "")
	abilities.fit(class_def)
	if abilities.id_of(AbilityState.SPECIAL) == "cross_connect":
		abilities.slot(AbilityState.SPECIAL).cooldown = 5.0
	refit()


func refresh_air_draw() -> void:
	air_draw_left = Tuning.KEST_AIR_DRAW_MAX_S


func apply_spire_vault(anchor: Vector3) -> bool:
	if class_def == null or class_def.id != "demolitions_caster" or _frozen:
		return false
	var v: Vector3 = state.velocity
	v.y = maxf(v.y, Tuning.KEST_SPIRE_VAULT_UP)
	_rigid.set_velocity_now(v)
	air_draw_left = Tuning.KEST_AIR_DRAW_MAX_S
	state.air_actions = maxi(state.air_actions, 1)
	last_spire_vault = {"anchor": anchor, "vy": v.y}
	return true


func _on_tree_picked(n: Dictionary) -> void:
	UpgradeTree.apply_pick(abilities, n)
	refit()


func refit() -> void:
	chain.cap = tree.chain_cap()
	if class_def == null:
		kit.fit(Augments.DEFAULT_MOVEMENT, "")
	else:
		kit.fit(abilities.id_of(AbilityState.MOVEMENT), abilities.id_of(AbilityState.SMASH))
	abilities.movement_key = _burst_key()
	_paint_effects()


func _paint_effects() -> void:
	var color := class_color()
	_wings.set_cloth_color(color)
	_plate_rim.material_override = Palette.solid(color, 1.2)


func class_color() -> Color:
	return class_def.color if class_def != null else ClassDef.SABLE_COLOR


func yours(shape: Dictionary) -> Dictionary:
	shape["color"] = class_color()
	shape["ticks"] = class_def.shape if class_def != null else "ring"
	return shape


# The mark of a strike that lies there. A strike is cream, as the pilot's own strike rings are: the pilot's colour is
# for aiming.
func my_strike(shape: Dictionary) -> Dictionary:
	yours(shape)["color"] = Palette.LEDGER_CREAM
	return shape


func heft() -> float:
	return float(heft_of.call()) if heft_of.is_valid() else 1.0


func bind_destructibles(pieces: Node, class_of := Callable()) -> void:
	if is_instance_valid(_destructibles) and _destructibles.piece_shattered.is_connected(_on_piece_shattered):
		_destructibles.piece_shattered.disconnect(_on_piece_shattered)
	_destructibles = pieces
	_destructibles_class = class_of
	redline.blast_props = _break_props if pieces != null else Callable()
	if pieces != null:
		pieces.piece_shattered.connect(_on_piece_shattered)


func _break_props(at: Vector3, radius: float, source: String) -> void:
	if is_instance_valid(_destructibles):
		_destructibles.on_blast(at, radius, source, 1, int(_destructibles_class.call()) if _destructibles_class.is_valid() else -1)


func _point_in_shattered(bounds: AABB, point: Vector3) -> bool:
	var id: String = _destructibles.last_shattered_id() if is_instance_valid(_destructibles) else ""
	if id != "":
		return _destructibles.contains_point(id, point, SHATTER_MARGIN)
	return bounds.grow(SHATTER_MARGIN).has_point(point)


# The ball stands or rolls in deep water for this long.
func soak(delta: float) -> void:
	redline.quench(delta)


func _on_piece_shattered(bounds: AABB) -> void:
	if kit.hooked and not kit.on_body and _point_in_shattered(bounds, kit.anchor):
		cut_line("shattered")
	if kit.mounted and _point_in_shattered(bounds, kit.mount_face):
		kit.mounted = false
		kit.slingshot.cancel()
		kit.mount_block = Augments.MOUNT_COOLDOWN
		kit.dismount_velocity = Vector3.ZERO
		kit.dismount_fired = true
	if _aim_gone(kit.aim, bounds):
		kit.aim = Augments.no_aim()
	# The last picture still shows it, and a press takes what the picture showed.
	if _aim_gone(kit.shown_aim, bounds):
		kit.shown_aim = {}
	if _aim_gone(kit.seen_aim, bounds):
		kit.seen_aim = {}


func _aim_gone(aim: Dictionary, bounds: AABB) -> bool:
	return aim.get("state", Augments.AIM_NONE) != Augments.AIM_NONE and aim.get("body") == null and _point_in_shattered(bounds, aim["point"])


func crowd_control(kind: String, shove := Vector3.ZERO, interrupts := true) -> bool:
	if _frozen:
		return false
	if sprint_shrugs() or immune_left > 0.0 or (kit.mounted and tree.knob("mount_cc_immune")):
		var now := SimClock.msec()
		if now - int(_cc_ignored_at.get(kind, -100000)) >= CC_IGNORED_GAP_MS:
			_cc_ignored_at[kind] = now
			events.cc_ignored.emit(kind)
		return false
	_clear_speed_bank()
	if interrupts:
		for id in abilities.cancel_gauges():
			events.gauge_cancelled.emit(id, kind)
		indicator.collapse_all()
	if shove != Vector3.ZERO:
		if shove.length() * get_physics_process_delta_time() >= BLOW_MPS:
			if _shoved_left <= 0.0:
				_came = pre_contact_velocity()
			_shoved_left = SHOVE_COUNTS_S
		add_external_accel(shove)
	return true


# A sprint shrugs off shoves and holds, unless the pilot traded that for a sprint fed by hits.
func sprint_shrugs() -> bool:
	return kit.sprinting and not tree.knob("sprint_feed")


# A hit with the gun keeps a fed sprint and the hook chain alive.
func feed_sprint() -> void:
	if kit.sprinting and tree.knob("sprint_feed"):
		kit.sprint_left = maxf(kit.sprint_left, SPRINT_FEED_S)
		chain.let_go()


# A throw by one's own blast, or a call that sets charges off, keeps the hook chain a moment longer.
func keep_chain() -> void:
	chain.let_go()


# Throws the ball on along its own way, up to the launch ceiling. It never takes speed.
func push_on(gain: float) -> void:
	var flat := planar_velocity()
	if flat.length() < 1.0:
		return
	var room := clampf(Augments.LAUNCH_CEILING - flat.length(), 0.0, gain)
	add_external_accel(flat.normalized() * room / get_physics_process_delta_time())
	keep_chain()


# A machine rammed in a sprint, for a pilot who shifts up: a gear more, and a little more sprint.
func shift_up() -> void:
	if not kit.sprinting or not tree.knob("sprint_gears"):
		return
	kit.sprint_gear = mini(Augments.GEARS, kit.sprint_gear + 1)
	kit.sprint_left += Augments.GEAR_SPRINT_S


# While the sprint goes through machines the gun is silent.
func gun_silent() -> bool:
	return kit.sprinting and tree.knob("sprint_through")


# At top speed the ball is a storm that goes through machines and cannot hook. It ends well below the
# speed it began at.
func storming() -> bool:
	return _storm


func _step_storm() -> void:
	var speed := planar_velocity().length()
	_storm = not _frozen and tree.knob("be_storm") and speed >= (Tuning.STORM_OFF if _storm else Tuning.STORM_ON)


func _runs_through(body: Node3D) -> bool:
	return (gun_silent() or storming() or leaping_at(body)) and body.has_method("lets_through") and body.lets_through()


# A machine that has nothing to do with the ball any more gets out of its way: the ball rolls on as it came, and that
# earns nothing.
func _gives_way(machine: Node3D) -> bool:
	return machine.has_method("gives_way") and machine.gives_way()


# What the hook would take in this step.
func aim_now() -> Dictionary:
	if look_for_aim.is_valid():
		look_for_aim.call()
	return kit.aim


# The body the hook's mark is on; null on bare ground or nothing.
func hook_marks() -> Node3D:
	var body = aim_now().get("body")
	return body if is_instance_valid(body) else null


# Which machine a claw leap would go for; null when none is in reach.
func offer_leap(body: Node3D) -> void:
	kit.leap_aim = body


func leap_offered() -> Node3D:
	return kit.leap_aim if is_instance_valid(kit.leap_aim) else null


# Whether a leap gets to this machine without giving up speed for the climb. The one already marked may be a
# little steeper, so its ring does not flicker at the limit.
func leap_carries(body: Node3D) -> bool:
	var leap := Augments.leap_velocity(body.global_position - ball_position(), state.velocity, tuning.f("gravity"))
	return absf(leap.y) <= (Augments.LEAP_KEEP_RISE if body == leap_offered() else Augments.LEAP_RISE)


func leaping_at(body: Node3D) -> bool:
	return kit.leap_left > 0.0 and is_instance_valid(kit.leap_body) and body == kit.leap_body


# The roof of the machine a leap came down on is no floor: it does not end the chain.
func _on_leapt_machine() -> bool:
	return kit.leap_rest > Augments.LEAP_REST - Augments.LEAP_ROOF_S


# Whether the ball has just hopped off this machine.
func leapt_off(body: Node3D) -> bool:
	return kit.leap_rest > 0.0 and is_instance_valid(kit.leap_body) and body == kit.leap_body


# A leap that arrives gives the claw back and hops off the machine, keeping the speed it came with.
func _leap_lands(body: Node3D) -> void:
	abilities.grant(AbilityState.MOVEMENT)
	link_chain(body)
	chain.let_go()
	kit.leap_left = minf(kit.leap_left, 0.05)
	kit.leap_rest = Augments.LEAP_REST
	if _runs_through(body):
		var lift := maxf(0.0, Augments.LEAP_HOP - pre_contact_velocity().y)
		add_external_accel(Vector3.UP * lift / get_physics_process_delta_time())


# A machine in the claw is no obstacle for the ball that carries it.
func hold_ahead(body: PhysicsBody3D) -> void:
	var _taken_over: bool = _rolled_past.erase(body.get_instance_id())
	exceptions.hold(body)


# For one that falls out of the ball's way: the ram that is still going on is over, so that its end does not let go of
# this hold, and it is not rammed again before the ball is past it.
func roll_past(machine: PhysicsBody3D) -> void:
	var id := machine.get_instance_id()
	hold_ahead(machine)
	_rolled_past[id] = true
	_rammed_left[id] = CRUSH_PASS
	var _was: bool = _crushing.erase(id)
	var _timed: bool = _crush_left.erase(id)


# Whether the ball only holds it until it is past it.
func rolls_past(machine: Node3D) -> bool:
	return _rolled_past.has(machine.get_instance_id())


# The ball is past it. One that a claw has taken meanwhile stays the claw's.
func rolled_past(id: int) -> void:
	if _rolled_past.erase(id) and is_instance_id_valid(id):
		put_down(instance_from_id(id))


func put_down(body) -> void:
	exceptions.release(body)


# A machine run through is thrown to its side of the road, never on ahead into the ball's way.
func _aside(body: Node3D, away: Vector3) -> Vector3:
	var way := state.velocity.slide(Vector3.UP).normalized()
	return _to_side(way, away) if (_runs_through(body) or _gives_way(body)) and way != Vector3.ZERO else away


func _to_side(way: Vector3, away: Vector3, ahead := 0.25) -> Vector3:
	var side := Vector3(-way.z, 0.0, way.x)
	return (side * (1.0 if away.dot(side) >= 0.0 else -1.0) + way * ahead).normalized()


# Every machine run through fills the sprint again and is a link of the hook chain.
func _ran_through(body: Node3D) -> void:
	if leaping_at(body):
		_leap_lands(body)
		return
	if not _runs_through(body):
		return
	if gun_silent():
		kit.sprint_left = maxf(kit.sprint_left, abilities.slot(AbilityState.MOVEMENT).duration)
	ran_through.emit(body)
	if body != smash_landing:
		link_chain(body)
		chain.let_go()


func grant_immunity(seconds: float) -> void:
	immune_left = maxf(immune_left, seconds)


func bank_air_jump() -> bool:
	if _frozen or state.grounded or state.air_actions >= 2:
		return false
	state.air_actions += 1
	return true


func refresh_air() -> void:
	state.air_actions = 1
	abilities.grant(AbilityState.MOVEMENT)
	kit.refresh_vault()


func grapple_to(point: Vector3, normal := Vector3.ZERO, body: Node3D = null) -> void:
	if not kit.on(Augments.GRAPPLE):
		return
	_clear_speed_bank()
	if Augments.is_worn(body):
		_tear_off(body, point)
		return
	# A worn part that came loose since the aim was taken: nothing is left there to hold a line.
	if body != null and not body is CollisionObject3D:
		return
	var join: bool = class_def != null and class_def.splices_hooks and chain.active() \
		and (kit.hooked or kit.line_end == "let_go" or chain.grace_left > 0.0)
	var previous: Vector3 = kit.anchor
	Augments.attach(kit, ball_position(), point, normal, body)
	if Augments.swings(kit, ball_position(), false):
		state.swing_from_catch()
	var hook: Vector3 = kit.anchor
	kit.grip = Grip.of(body, heft(), tuning.pole_flail())
	events.grapple_fired.emit(point)
	if body != null:
		if body.has_method("flash"):
			body.flash()
		events.harpoon_bit.emit(body, point)
	if (tree.knob("throw_poles") and body != null and body.is_in_group(Augments.STAKE_GROUP)) \
			or (tree.knob("yard_poles") and (body == null or not body.is_in_group("enemy"))):
		chain.hold()
	else:
		_publish_chain(chain.link(body != null and not body.is_in_group(Augments.STAKE_GROUP)
			and not body.is_in_group(Augments.WORLD_ANCHOR_GROUP), state.grounded), body, point)
	if tree.knob("tie_crash") or tree.knob("tie_pin"):
		line_tied.emit(body, hook)
	elif join and previous.distance_squared_to(hook) >= Augments.MIN_ROPE * Augments.MIN_ROPE:
		line_spliced.emit(previous, hook)


# A hit like any other: it links the chain and says so, but the part comes loose in the hook's jaws,
# so there is no line to ride and the ball rolls on as it was.
func _tear_off(part: Node3D, point: Vector3) -> void:
	kit.drop_line()
	events.grapple_fired.emit(point)
	events.harpoon_bit.emit(part, point)
	_publish_chain(chain.link(true, state.grounded), part, point)
	chain.let_go()
	_emit_line("latched_body", part, point)
	_emit_line("let_go", part, point, "", LET_GO_HOLD)
	_torn_left = TORN_S
	if _spare_the_brake():
		intent.brake_held = false


# Ctrl meant for the line that just let go must not brake the ball. The next press is a new one.
func _spare_the_brake() -> bool:
	if _torn_left <= 0.0 or not (intent.brake_held or intent.winch_held):
		return false
	_torn_left = 0.0
	_ctrl_claimed = true
	kit.slam_buffer = 0.0
	return true


func link_chain(body: Node3D) -> void:
	_publish_chain(chain.link(true, state.grounded), body, body.global_position)


func release_grapple() -> void:
	_clear_speed_bank()
	kit.drop_line()


func cut_line(cause := "hold") -> void:
	_clear_speed_bank()
	kit.drop_line(cause)


func grapple_range() -> float:
	return tuning.f("rope_range")


func active_line_id() -> String:
	if abilities != null:
		var slot_id := String(abilities.id_of(AbilityState.LINE))
		if slot_id != "":
			return slot_id
	if class_def != null and String(class_def.line_id) != "":
		return String(class_def.line_id)
	return "line_reel"


func grapple_rig_state() -> Dictionary:
	return {
		"class_id": String(class_def.id) if class_def != null else "",
		"line_id": active_line_id(),
		"hooked": kit.hooked,
		"on_body": kit.on_body,
		"winching": kit.winching,
		"rope": kit.rope,
		"anchor": kit.anchor,
		"anchor_body": kit.anchor_body,
		"anchor_normal": kit.anchor_normal,
		"aim": kit.aim,
		"line_state": kit.line_state,
		"pole_time": kit.pole_time,
		"pole_brace": Augments.POLE_BRACE,
		"pole_snap": Augments.POLE_SNAP,
		"pole_bracing": Augments.pole_bracing(kit),
		"grip": kit.grip,
		"shown_position": shown_position(),
		"velocity": state.velocity,
		"chain": chain.snapshot(),
	}


func _physics_process(delta: float) -> void:
	exceptions.step(delta)
	_step_storm()
	_step_drags(delta)
	source.poll(intent)
	struck_out = intent.strikes_out()
	if _resting and (intent.move != Vector2.ZERO or intent.starts_a_move() or intent.special_pressed or intent.ultimate_pressed or intent.active_pressed or intent.winch_held):
		_end_rest()
	_read_stoop()
	_route_slots(delta)
	abilities.movement_key = _burst_key()
	_read_mass()
	_step_early_plant(delta)
	_route_interact()
	_read_grammar(delta)
	abilities.tick(delta)
	immune_left = maxf(0.0, immune_left - delta)
	_shoved_left = maxf(0.0, _shoved_left - delta)
	if kit.mounted and tree.knob("mounted_recharge") > 1.0:
		abilities.refund(AbilityState.SPECIAL, delta * (tree.knob("mounted_recharge") - 1.0))
	state.tick_timers(delta)
	if state.grounded or kit.hooked or kit.mounted:
		_recoil_air_shots = 0
	_tick_speed_bank(delta)
	# The flight of an ultimate goes its own way: a jump there would move nothing and only use up the spare one.
	if intent.jump_pressed and not (in_set_piece() and String(set_piece_phase.call()) == "flight"):
		state.jump_buffer = FeelTuning.live().jump_buffer
	_step_kest_wall_kick(delta)
	_step_kest_air_draw(delta)
	_rigid.drive_basis = drive_basis
	_rigid.seen_basis = seen_basis
	state.refresh_tier(tuning.f("cruise"))
	if _was_hooked and not kit.hooked:
		events.grapple_released.emit()
	_was_hooked = kit.hooked
	_publish_line(delta)
	dunk.tick(delta)
	if redline.mode != Redline.OFF:
		if carried_by.is_valid() and carried_by.call():
			redline.hold_fuse()
		redline.tick(delta, state.tier, ball_position(), state.velocity.length())
	_tick_chain(delta)
	_try_buffered_harpoon()
	_recheck_bow()
	_step_crush_timers(delta)
	if not _kick.is_empty():
		_kick["age"] += delta
		if _kick["age"] >= _kick["life"]:
			_kick = {}
	_mark_slots()


func _clear_speed_bank() -> void:
	speed_bank = {}
	_speed_bank_airborne = false
	_speed_bank_jumped = false
	_speed_bank_chosen = BankMove.NONE


func _tick_speed_bank(delta: float) -> void:
	var landed := false
	var jumped := _speed_bank_jumped
	_speed_bank_jumped = false
	var moving := intent.move.length_squared() >= 0.02
	var roll_start := moving and not _speed_bank_move_held
	var slide_start := intent.brake_held and not _speed_bank_brake_held
	_speed_bank_move_held = moving
	_speed_bank_brake_held = intent.brake_held
	var cruise: float = tuning.f("cruise")
	if _frozen or kit.hooked or Augments.holding(kit) or in_set_piece():
		_clear_speed_bank()
		_speed_bank_rest_ticks = 0
		_speed_bank_rest_braked = false
		return
	var floored: bool = state.grounded and state.contact_normal.y > Tuning.MAX_SLOPE_DOT
	var planar := planar_velocity()
	var speed := planar.length()
	var free_rest := _speed_bank_rest_ticks > 0 and not _speed_bank_rest_braked
	if floored and speed <= Tuning.BANK_REST * cruise:
		_speed_bank_rest_ticks += 1
		_speed_bank_rest_braked = _speed_bank_rest_braked or intent.brake_held
	else:
		_speed_bank_rest_ticks = 0
		_speed_bank_rest_braked = false
	var probe_grounded: bool = _rigid.has_floor_contact(Tuning.MAX_SLOPE_DOT)
	if _speed_bank_chosen != BankMove.NONE:
		if not probe_grounded:
			_speed_bank_airborne = true
		elif _speed_bank_airborne:
			landed = true
			_speed_bank_chosen = BankMove.NONE
			_speed_bank_airborne = false
	if _speed_bank_chosen == BankMove.SLIDE:
		if not floored:
			_speed_bank_chosen = BankMove.SLIDE_FLIGHT
		elif not intent.brake_held or speed <= Tuning.BANK_REST * cruise:
			_speed_bank_chosen = BankMove.NONE
	if slide_start and floored and speed >= Tuning.BANK_ARM * cruise:
		_speed_bank_chosen = BankMove.SLIDE
		_speed_bank_airborne = false
	roll_start = roll_start and free_rest and floored and not intent.brake_held and speed <= Tuning.BANK_REST * cruise
	if not speed_bank.is_empty() and jumped:
		var row: Dictionary = speed_bank["row"]
		var u: float = speed_bank["t"] / float(row["decay_s"])
		if u >= 1.0 - Tuning.BANK_WINDOW:
			_bank_push(planar, maxf(0.0, float(row["ratio"]) * cruise - speed))
		else:
			_bank_push(planar, -minf(float(speed_bank["bonus"]), maxf(0.0, speed - cruise)))
		speed_bank = {}
		return
	if speed_bank.is_empty():
		if not floored or not (roll_start or (landed and speed >= Tuning.BANK_ARM * cruise)):
			return
		var row := Tuning.bank_row(class_def.id if class_def != null else "")
		var bonus := float(row["ratio"]) * cruise - speed
		if bonus <= 0.0:
			return
		if roll_start:
			var heading := drive_heading()
			var target := Vector3(heading.x, 0.0, heading.z).normalized() * float(row["ratio"]) * cruise
			var push := target - planar
			_bank_push(push, push.length())
		else:
			_bank_push(planar, bonus)
		var banked := minf(bonus, (float(row["ratio"]) - 1.0) * cruise)
		speed_bank = {"row": row, "t": 0.0, "bonus0": banked, "bonus": banked}
		return
	if not floored:
		return
	var row: Dictionary = speed_bank["row"]
	speed_bank["t"] += delta
	var left: float = float(speed_bank["bonus0"]) * Tuning.bank_share(row, speed_bank["t"] / float(row["decay_s"]))
	var give_back: float = float(speed_bank["bonus"]) - left
	speed_bank["bonus"] = left
	_bank_push(planar, -minf(give_back, maxf(0.0, speed - (cruise + left))))
	if speed_bank["t"] >= float(row["decay_s"]):
		_clear_speed_bank()


func _bank_push(planar: Vector3, dv: float) -> void:
	if absf(dv) < 0.0001 or planar.length_squared() < 0.0001:
		return
	add_velocity(planar.normalized() * dv)


func add_velocity(push: Vector3) -> void:
	if _frozen or not push.is_finite():
		return
	_end_rest()
	_rigid.add_velocity(push)
	var axis := Rules.roll_axis(push, state.contact_normal if state.grounded else Vector3.UP)
	if axis != Vector3.ZERO:
		_rigid.angular_velocity += axis / Tuning.RADIUS
	state.velocity += push


# A hit from the world or an enemy: added to the roll under the damage rule's
# limits. Only the player's own moves may replace the velocity or cut the line.
func shove(push: Vector3) -> void:
	add_velocity(DamageRule.shove(state.velocity, push))


# Wind and water, one step of it: pushes toward `top` along `dir`. A ball already
# that fast that way keeps its speed, and a rolling one is never pushed back.
func carry(dir: Vector3, top: float, accel: float, delta: float) -> void:
	var gain := clampf(top - state.velocity.dot(dir), 0.0, accel * delta)
	if gain > 0.0 and delta > 0.0:
		add_external_accel(DamageRule.shove(state.velocity, dir * gain) / delta)


# A surface that moves with the ball leaves it hardly spinning, and the next still ground then
# takes over a quarter of its speed to turn it. This gives it the spin of a ball rolling at the
# speed it has. Its velocity is not touched.
func match_roll() -> void:
	if _frozen:
		return
	_rigid.angular_velocity = Rules.roll_axis(state.velocity, Vector3.UP) / Tuning.RADIUS


const RECOIL_FULL_COS := 0.82 # 35 degrees


func apply_recoil_impulse(aim_dir: Vector3, raw_mps: float, opts: Dictionary = {}) -> Vector3:
	if _frozen or raw_mps <= 0.0001 or not aim_dir.is_finite() or aim_dir.length_squared() < 0.0001:
		return Vector3.ZERO
	var sign_dir: float = float(opts.get("recoil_sign", -1.0))
	var impulse_dir: Vector3 = aim_dir.normalized() * sign_dir
	var grounded: bool = state.on_floor()
	var carving: bool = bool(state.carving)
	var mounted: bool = bool(kit.mounted)
	var surf_mult: float
	if mounted:
		surf_mult = float(opts.get("mounted_recoil_mult", 0.0))
	elif not grounded:
		var decay: float = clampf(float(opts.get("air_recoil_decay", 0.72)), 0.1, 1.0)
		surf_mult = float(opts.get("air_recoil_mult", 1.0)) * pow(decay, float(_recoil_air_shots))
	elif carving:
		surf_mult = float(opts.get("carve_recoil_mult", 0.60))
	else:
		surf_mult = float(opts.get("ground_recoil_mult", 0.15))

	# Only ever along the ball's own way: full for a shot fired nearly dead astern, fading to nothing at a right angle.
	# It never turns the ball, never slows it, and never presses it down.
	var cur_h := Vector3(state.velocity.x, 0.0, state.velocity.z)
	var cur_speed := cur_h.length()
	var h_dir := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	var h_push := h_dir * (raw_mps * surf_mult)
	if cur_speed > 0.5:
		var fwd := cur_h / cur_speed
		var astern := clampf(h_dir.normalized().dot(fwd) / RECOIL_FULL_COS, 0.0, 1.0)
		h_push = fwd * (astern * h_dir.length() * raw_mps * surf_mult)
	h_push = h_push.limit_length(maxf(0.0, float(opts.get("speed_cap_mps", 40.0)) - cur_speed))

	var v_push := 0.0
	if not grounded and not mounted and impulse_dir.y > 0.0:
		v_push = minf(impulse_dir.y * raw_mps * surf_mult, maxf(0.0, float(opts.get("air_up_cap_mps", 10.0)) - maxf(state.velocity.y, 0.0)))

	var push := Vector3(h_push.x, v_push, h_push.z)
	if push.length_squared() <= 0.000001:
		return Vector3.ZERO
	if not grounded and not mounted:
		_recoil_air_shots += 1
	add_velocity(push)
	return push


func _on_boosted(dir: Vector3) -> void:
	if kit.movement_id == "wire_skip":
		var lift := Vector3.UP * 4.0
		if kit.hooked:
			var along := (kit.anchor - ball_position()).normalized()
			lift += along * 9.0 if along.dot(state.velocity) >= 0.0 else Vector3.ZERO
		add_velocity(lift)
	events.boosted.emit(dir)


func _mark_slots() -> void:
	if kit.on(Augments.GRAPPLE) and kit.movement_id in [Augments.GRAPPLE, "wire_skip"]:
		abilities.slot(AbilityState.MOVEMENT).active = kit.hooked
	var smash = abilities.slot(AbilityState.SMASH)
	smash.active = kit.slamming or kit.plant_time > 0.0
	smash.available = smash.active or not state.grounded


func _charging() -> bool:
	var special = abilities.gauge(AbilityState.SPECIAL)
	var line = abilities.gauge(AbilityState.LINE)
	return (special != null and special.charging) or (line != null and line.charging) or kit.slingshot.charging \
		or abilities.casting != AbilityState.UNSTARTED


func _route_slots(delta: float) -> void:
	_click_held = intent.fire_held
	if _fire_latched and not intent.fire_held:
		_fire_latched = false
		intent.fire_released = false
	if in_set_piece():
		_swallow_for_set_piece()
		return
	if abilities.tick_selection(delta, abilities.charging()):
		snap_slots("timeout", intent.fire_held and not intent.fire_pressed)
	if intent.slot_pick >= 0 and intent.slot_pick < AbilityState.BAR.size():
		_pick(AbilityState.BAR[intent.slot_pick])
	var picked: String = abilities.selected
	if picked == AbilityState.SPECIAL:
		intent.special_pressed = intent.special_pressed or intent.fire_pressed
		intent.special_held = intent.special_held or intent.fire_held
		intent.special_released = intent.special_released or intent.fire_released
		_clear_fire()
	elif picked == AbilityState.LINE:
		intent.line_pressed = intent.line_pressed or intent.fire_pressed
		intent.line_held = intent.line_held or intent.fire_held
		intent.line_released = intent.line_released or intent.fire_released
		_clear_fire()
	elif _fire_latched:
		_clear_fire()


func _swallow_for_set_piece() -> void:
	var move := intent.move
	var jump_pressed := intent.jump_pressed
	var jump_held := intent.jump_held
	var ultimate_pressed := intent.ultimate_pressed
	intent.clear()
	intent.move = move
	intent.jump_pressed = jump_pressed
	intent.jump_held = jump_held
	intent.ultimate_pressed = ultimate_pressed


## The gun does not hear this tick's fire button: the press did something else.
func hold_fire() -> void:
	_clear_fire()


func _clear_fire() -> void:
	intent.fire_pressed = false
	intent.fire_held = false
	intent.fire_released = false


func _pick(slot: String) -> void:
	var held: String = abilities.selected
	if slot == AbilityState.WEAPON or slot == held:
		if held == AbilityState.WEAPON:
			return
		_drop_gauge(held, "cancel")
		snap_slots("deselect")
		return
	var swapped := false
	if held != AbilityState.WEAPON:
		swapped = _drop_gauge(held, "swap")
	else:
		for id in abilities.cancel_gauges():
			events.gauge_cancelled.emit(id, "swap")
			indicator.collapse_all()
	var refusal := "loaded" if slot == AbilityState.LINE and _line_loaded() else abilities.select(slot)
	if refusal != "":
		_fail("select", refusal)
		if swapped:
			snap_slots("swap")
		return
	events.slot_selected.emit(slot, "swap" if swapped else "pick")


func _drop_gauge(slot: String, reason: String) -> bool:
	var gauge = abilities.gauge(slot)
	if gauge == null or not gauge.cancel():
		if abilities.casting != slot or abilities.cancel_cast() == "":
			return false
	indicator.collapse(slot)
	events.gauge_cancelled.emit(abilities.id_of(slot), reason)
	return true


func _line_loaded() -> bool:
	return line_load_of.is_valid() and not (line_load_of.call() as Dictionary).is_empty()


func snap_slots(reason: String, latch := true) -> void:
	if not abilities.snap_back(reason):
		return
	if latch and (intent.fire_held or _click_held):
		_fire_latched = true
	events.slot_selected.emit(AbilityState.WEAPON, reason)


func _read_grammar(delta := 0.0) -> void:
	_read_shift(delta)
	if intent.harpoon_pressed and _charging():
		intent.harpoon_pressed = false
		intent.cancel_pressed = true
		kit.forget_press()
		snap_slots("cancel")
	if not _frozen and kit.on(Augments.GRAPPLE) and intent.harpoon_released and kit.hooked:
		_fling()
		_pole_exit()
		release_grapple()
	_read_ctrl(delta)
	if _frozen or not kit.on(Augments.GRAPPLE):
		kit.forget_press()
		return
	if intent.harpoon_pressed or kit.harpoon_buffer > 0.0 or kit.empty_age >= 0.0:
		aim_now()
	_step_harpoon_buffer(delta)
	step_empty_throw(delta)
	if intent.harpoon_pressed and not kit.hooked:
		_press_harpoon()
	if tree.knob("winch_mount") and kit.hooked and kit.winching and not kit.mounted \
			and ball_position().distance_to(kit.anchor) <= Augments.MIN_ROPE + 2.5:
		intent.mount_pressed = true


# Shift fires a burst pilot's move. The others throw theirs, which is the hook's button.
func _burst_key() -> String:
	return Bindings.label("boost" if _burst_pilot() else "harpoon")


func _burst_pilot() -> bool:
	return kit.on(Augments.SPRINT) or kit.on(Augments.BLINK) or kit.on(Augments.CLAW_PULL) or kit.on(Augments.SURGE) \
		or kit.on(Augments.RECOIL)


func _read_shift(delta := 0.0) -> void:
	if delta > 0.0 and kit.movement_buffer > 0.0:
		kit.movement_buffer = maxf(0.0, kit.movement_buffer - delta)
	if intent.cancel_pressed or (kit.on(Augments.SPRINT) and intent.shift_released):
		kit.movement_buffer = 0.0
	if _burst_pilot():
		intent.movement_held = intent.movement_held or intent.shift_held
		intent.movement_released = intent.movement_released or intent.shift_released
		if intent.shift_pressed:
			var wait: float = Harpoon.burst_wait(kit)
			if wait <= 0.0 and tree.knob("claw_leap") and not is_instance_valid(kit.leap_aim):
				_fail("boost", "uncharged")
			elif wait <= 0.0:
				kit.movement_buffer = 0.0
				intent.movement_pressed = true
			elif wait <= FeelTuning.live().action_buffer_s + 0.0001:
				kit.movement_buffer = FeelTuning.live().action_buffer_s
			else:
				_fail("boost", "busy" if kit.mounted else "uncharged")
	else:
		intent.boost_pressed = intent.boost_pressed \
				or (intent.shift_pressed and (state.boost_cooldown <= FeelTuning.live().boost_buffer or kit.plant_time > 0.0))
		if intent.shift_pressed and state.boost_cooldown > FeelTuning.live().boost_buffer:
			_fail("boost", "cooldown")
		elif intent.shift_pressed and kit.mounted:
			_fail("boost", "busy")


func _fail(verb: String, reason: String) -> void:
	events.verb_failed.emit(verb, reason, ball_position())


func verb_ready(verb: String) -> bool:
	match verb:
		"harpoon":
			return not _frozen and kit.on(Augments.GRAPPLE) and not kit.hooked and not _charging() \
					and not kit.mounted and _harpoon_refusal() == ""
		"interact":
			if _frozen or kit.mounted:
				return false
			var taken: bool = interact_claim.is_valid() and interact_claim.call(kit.on(Augments.PYLON) and face_in_reach()) \
					and not mobility_started()
			return taken or mount_ready()
		"jump":
			if _frozen:
				return false
			if kit.mounted:
				return true
			return not kit.mounted and (state.grounded or state.coyote > 0.0 or state.air_actions > 0 or kit.plant_time > 0.0)
		"haul":
			return not _frozen and not Augments.holding(kit) and not kit.mounted \
					and not kit.hooked and not in_set_piece()
		"winch":
			return not _frozen and not Augments.holding(kit) and kit.hooked \
					and (not kit.on_body or (kit.line_state == Augments.LINE_LATCHED and Augments.haul_open(kit)))
		"boost":
			if _burst_pilot():
				return Harpoon.burst_ready(kit)
			return state.boost_cooldown <= 0.0 and not kit.mounted
	return false


func mount_ready() -> bool:
	return not _frozen and not kit.mounted and kit.on(Augments.PYLON) and kit.mount_block <= 0.0 and face_in_reach() \
			and (mobility_started() and not _free_use() or not thing_in_front())


# The target a press takes though the aim has just slipped off it, as an aim. Empty when there is none.
func hook_slipped(pressed := false) -> Dictionary:
	if _frozen or not kit.on(Augments.GRAPPLE) or kit.hooked or _charging() or kit.mounted or storming() or kit.empty_age >= 0.0 \
			or _harpoon_refusal() != "no_aim":
		return {}
	return Harpoon.slipped(kit, tuning, get_world_3d().direct_space_state, ball_position(), pressed)


func _harpoon_refusal() -> String:
	if kit.rewind_left > 0.0:
		return "rewinding"
	if kit.aim.get("state", Augments.AIM_NONE) == Augments.AIM_NONE:
		return "no_aim"
	if kit.mounted or storming():
		return "busy"
	return ""


func _harpoon_wait() -> float:
	if kit.mounted:
		return INF
	return kit.rewind_left


func _refuse_harpoon() -> void:
	var reason := _harpoon_refusal()
	if reason == "":
		return
	if reason == "no_aim" and not kit.hooked and not kit.mounted and not storming():
		Harpoon.throw_empty(kit, tuning, get_world_3d().direct_space_state, ball_position(), intent.harpoon_held)
		events.hook_thrown_empty.emit()
		return
	if not kit.hooked:
		_emit_line("dry_fire", null, ball_position(), "", DRY_FIRE_HOLD)
		if reason == "no_aim":
			_publish_chain(chain.dry_fire(), null, ball_position())
	_fail("harpoon", reason)


func _hook_aimed() -> void:
	kit.forget_press()
	grapple_to(kit.aim["point"], kit.aim["normal"], kit.aim.get("body"))


func _try_buffered_harpoon() -> bool:
	if kit.harpoon_buffer <= 0.0 or _frozen or kit.hooked or not kit.on(Augments.GRAPPLE) or _charging():
		return false
	if _harpoon_refusal() != "":
		return false
	_hook_aimed()
	return true


func _step_harpoon_buffer(delta: float) -> void:
	if intent.harpoon_released or intent.cancel_pressed or kit.hooked or _charging():
		kit.harpoon_buffer = 0.0
		return
	if kit.harpoon_buffer <= 0.0:
		return
	if _try_buffered_harpoon():
		return
	kit.harpoon_buffer = maxf(0.0, kit.harpoon_buffer - delta)
	if kit.harpoon_buffer <= 0.0 and not intent.harpoon_pressed:
		_refuse_harpoon()


# An empty throw flies out and comes home. The throw is heard at once, the dry tick only when it is home and counts as empty.
func step_empty_throw(delta: float) -> void:
	if kit.empty_age < 0.0:
		return
	if intent.cancel_pressed or kit.hooked or kit.mounted or _charging():
		kit.forget_press()
		return
	kit.empty_held = kit.empty_held and intent.harpoon_held and not intent.harpoon_released
	kit.empty_age += delta
	if kit.empty_age >= FeelTuning.live().hook_tap_s and _harpoon_refusal() == "" and Harpoon.empty_takes(kit, ball_position()):
		_hook_aimed()
	elif kit.empty_age >= FeelTuning.live().empty_throw_s - 0.0001:
		kit.forget_press()
		_emit_line("dry_fire", null, ball_position(), "home", DRY_FIRE_HOLD)
		_publish_chain(chain.dry_fire(), null, ball_position())
		_fail("harpoon", "no_aim")


# A quick turn can pass another target between the last picture and the press. The player meant the one they saw.
func _aim_as_shown() -> void:
	var shown := Harpoon.shown(kit, tuning, get_world_3d().direct_space_state, ball_position())
	if shown.is_empty():
		shown = hook_slipped(true)
	if not shown.is_empty():
		kit.aim = shown


func _press_harpoon() -> void:
	_aim_as_shown()
	if _harpoon_refusal() == "":
		_hook_aimed()
		return
	var wait := _harpoon_wait()
	if wait > 0.0 and wait <= FeelTuning.live().action_buffer_s + 0.0001:
		kit.harpoon_buffer = FeelTuning.live().action_buffer_s
		return
	_refuse_harpoon()


func _haul_refusal() -> String:
	if kit.grip == "flail":
		return "flail"
	if is_instance_valid(kit.anchor_body) and kit.anchor_body.is_in_group(Augments.STAKE_GROUP):
		return "stake"
	return "unstaggered"


var _harpoon_landing := false


func line_stands() -> bool:
	return kit.hooked


func harpoon_landing() -> bool:
	return _harpoon_landing


## What the ball was slamming through gave way, so the slam is used up and the level speed stays.
func spend_slam() -> void:
	Augments.spend_slam(kit)


## Something else carries or throws the ball from here: neither a slam nor its landing drags on that.
func end_smash() -> void:
	Augments.spend_slam(kit)
	kit.plant_time = 0.0


## A ride carries the ball in this tick, asked in every one of them. A slam whose key goes down now waits for the end
## of the ride, and is made then if the key is still held and the ball is in the air.
func ride_on() -> void:
	end_smash()
	_ridden_at = Engine.get_physics_frames()


func _keep_slam(pressed: bool) -> void:
	var ridden := Engine.get_physics_frames() - _ridden_at <= 1
	if pressed and ridden:
		_slam_waits = true
	if not intent.brake_held or intent.cancel_pressed or _frozen or kit.hooked or kit.mounted or in_set_piece():
		_slam_waits = false
	if not _slam_waits or ridden:
		return
	_slam_waits = false
	if kit.on(Augments.SLAM) and not state.grounded:
		kit.slam_buffer = FeelTuning.live().slam_buffer_s


func slam_key_busy() -> bool:
	return kit.hooked or kit.mounted or _ctrl_claimed or kit.brake_from_ground


# On the way up, or so shortly after a ramp that its end can still be a lip.
func _on_climb() -> bool:
	return state.velocity.y > 0.5 or _on_ramp()


func _on_ramp() -> bool:
	return _since_climb == 0.0 or _crest_s > 0.0


# Seconds since the slam's key went down on a climb, below zero once that press is over.
var _climb_slam_waits := -1.0
# How long the ball has rolled up a ramp in one piece, the seconds since it last did, and those left in which the end of
# that ramp can still be a lip.
var _climb_s := 0.0
var _since_climb := INF
var _crest_s := 0.0


# A press made on a ramp slams in the first free step within SLAM_WAIT_S, as long as the key stays down, also past a round
# crest or a short dip. It keeps the brake off for its first SLAM_BRAKE_REST_S only: a key held longer brakes, and still
# slams at the lip. On a gentler hill the key brakes at once.
func _wait_for_slam(delta: float) -> void:
	_time_climb(delta)
	var feel: FeelTuning = FeelTuning.live()
	var slam_window := feel.slam_buffer_s
	if _climb_slam_waits < 0.0 or kit.slam_buffer <= 0.0:
		_climb_slam_waits = -1.0
		kit.slam_buffer = maxf(0.0, kit.slam_buffer - delta)
		return
	# A jump after the press is the newer wish: it ends the wait and rises.
	if intent.jump_pressed:
		_climb_slam_waits = -1.0
		kit.slam_buffer = 0.0
		return
	_climb_slam_waits += delta
	if not intent.brake_held or kit.hooked:
		kit.slam_buffer = maxf(0.0, slam_window - _climb_slam_waits)
		_climb_slam_waits = -1.0
	elif state.grounded and _climb_slam_waits > Tuning.SLAM_WAIT_S:
		_climb_slam_waits = -1.0
		kit.slam_buffer = 0.0
	else:
		kit.slam_buffer = slam_window


func _time_climb(delta: float) -> void:
	var rises: bool = state.grounded and state.velocity.y > 0.5
	if not rises or state.velocity.y < state.velocity.length() * Tuning.SLAM_RAMP_RISE:
		_since_climb += delta
		_crest_s = maxf(0.0, (_crest_s if rises else minf(_crest_s, Tuning.SLAM_CREST_S)) - delta)
		return
	if _since_climb > Tuning.SLAM_CLIMB_BREAK_S:
		_climb_s = 0.0
	_climb_s += delta
	_since_climb = 0.0
	if _climb_s >= Tuning.SLAM_CLIMB_S:
		_crest_s = Tuning.SLAM_WAIT_S


func _read_ctrl(delta := 0.0) -> void:
	_wait_for_slam(delta)
	if intent.cancel_pressed or _frozen or kit.mounted or in_set_piece():
		kit.slam_buffer = 0.0
		_climb_slam_waits = -1.0
	var brake_edge: bool = intent.brake_held and not _brake_was_held
	_brake_was_held = intent.brake_held
	var winch_edge: bool = intent.winch_held and not _winch_was_held
	_winch_was_held = intent.winch_held
	if _spare_the_brake():
		brake_edge = false
		winch_edge = false
	_keep_slam(brake_edge)
	_torn_left = maxf(0.0, _torn_left - delta)
	var on_body: bool = kit.hooked and kit.on_body
	kit.winching = kit.hooked and not on_body and not kit.mounted and intent.winch_held
	if winch_edge and not _frozen:
		if on_body and kit.line_state == Augments.LINE_LATCHED and Augments.holding(kit):
			_fail("winch", "busy")
		elif on_body and kit.line_state == Augments.LINE_LATCHED and Augments.haul_open(kit):
			kit.slam_buffer = 0.0
			Augments.commit_smash(kit, tuning, _rigid.linear_velocity)
		elif on_body and kit.line_state == Augments.LINE_LATCHED:
			_fail("winch", _haul_refusal())
		elif on_body:
			_fail("winch", "committed")
		elif kit.mounted:
			_fail("winch", "busy")
		elif not kit.hooked:
			_fail("winch", "no_line")
	if brake_edge and not _frozen:
		if kit.mounted:
			_fail("haul", "busy")
		elif kit.on(Augments.SLAM) and not Augments.holding(kit) and not in_set_piece() \
				and (not state.grounded or state.jump_buffer > 0.0 or intent.jump_pressed or _on_climb()):
			kit.slam_buffer = FeelTuning.live().slam_buffer_s
			_climb_slam_waits = 0.0 if state.grounded and _on_ramp() else -1.0
		elif not kit.hooked and _ctrl_idle():
			_fail("haul", "no_line")
	if kit.mounted:
		_ctrl_claimed = true
	if not intent.brake_held:
		_ctrl_claimed = false
	if _ctrl_claimed or (_climb_slam_waits >= 0.0 and _climb_slam_waits < Tuning.SLAM_BRAKE_REST_S):
		intent.brake_held = false


func _ctrl_idle() -> bool:
	if Augments.holding(kit) or in_set_piece():
		return false
	if not state.grounded:
		return not kit.on(Augments.SLAM)
	if kit.on(Augments.SLAM) and (state.jump_buffer > 0.0 or intent.jump_pressed or _on_climb()):
		return false
	return planar_velocity().length() <= REFUSE_REST


func _emit_line(id: String, target: Node3D, at: Vector3, cause := "", hold := 0.0) -> void:
	_line_state = id
	_line_target = target
	_line_hold = hold
	events.line_state_changed.emit(id, target, at, cause)


func _publish_chain(emitted: Array, target: Node3D, at: Vector3) -> void:
	for e in emitted:
		events.line_state_changed.emit(e["id"], target, at, e["cause"])


func _tick_chain(delta: float) -> void:
	if in_set_piece():
		return
	_publish_chain(chain.tick(delta, state.grounded and not _on_leapt_machine(), kit.hooked), null, ball_position())


const QUIET_ENDS := ["landed", "reset", "ultimate", "bank", ""]
# The hook lost its hold, and nobody meant it to. A line that is cut, burns through or has done its work is no slip.
const SLIPS := ["out_of_reach", "timeout", "shrugged"]
# How far the held pull on this line had come in the last tick. See Warden.held_pull().
var _line_pull := {}


static func _pull_on(target) -> Dictionary:
	var pull: Dictionary = target.held_pull() if is_instance_valid(target) and target.has_method("held_pull") else {}
	return pull if pull.get("on", false) else {}


# The way a held pull lets the ball go, level. Zero while the ball is on none.
func pull_way() -> Vector3:
	return _pull_on(_line_target).get("round", Vector3.ZERO) if _line_standing else Vector3.ZERO


func _publish_end() -> void:
	_line_standing = false
	var end: String = kit.line_end
	if end != "landed":
		_bank_pending = {}
	kit.line_end = ""
	var pull := _pull_on(_line_target)
	if pull.is_empty():
		pull = _line_pull
	_line_pull = {}
	if not end in QUIET_ENDS:
		chain.let_go()
	if end in SLIPS:
		events.hook_went_slack.emit("slipped", _line_anchor)
	elif end == "let_go" and not pull.is_empty() and pull["share"] < 1.0:
		events.hook_went_slack.emit("early", _line_anchor)
	if end in ["let_go", Augments.SLING]:
		_emit_line("let_go", _line_target_alive(), _line_anchor, "", LET_GO_HOLD)
	elif not end in QUIET_ENDS:
		_emit_line("broke", _line_target_alive(), _line_anchor, end, BROKE_HOLD)


func _line_target_alive() -> Node3D:
	return _line_target if is_instance_valid(_line_target) else null


func _publish_line(delta: float) -> void:
	_line_hold = maxf(0.0, _line_hold - delta)
	if kit.hooked:
		if _line_standing and kit.line_end != "":
			_publish_end()
		var id := "smash_committed" if kit.line_state == Augments.LINE_SMASH \
				else ("latched_body" if kit.on_body else "latched_world")
		var target: Node3D = kit.anchor_body if kit.on_body else null
		if id != _line_state or target != _line_target:
			_emit_line(id, target, kit.anchor)
		_line_anchor = kit.anchor
		_line_pull = _pull_on(target)
		_line_standing = true
		kit.line_end = ""
		return
	if _line_standing:
		_publish_end()
	if _line_hold > 0.0:
		return
	var steady := "searching"
	var aimed = null
	if kit.rewind_left > 0.0:
		steady = "rewinding"
	elif not _frozen and kit.on(Augments.GRAPPLE) and _harpoon_refusal() == "":
		steady = "locked"
		aimed = kit.aim.get("body")
	var target: Node3D = aimed if is_instance_valid(aimed) else null
	if steady != _line_state or target != _line_target:
		_emit_line(steady, target, kit.aim.get("point", ball_position()))


# With poles to throw, the plant key throws one whenever no wall is in reach and nothing else
# wants the key, on the line as well.
func _throw_pole() -> bool:
	return not _frozen and tree.knob("throw_poles") and pole_throw.is_valid() and kit.on(Augments.PYLON) \
		and kit.line_state != Augments.LINE_SMASH and bool(pole_throw.call())


# A rolling ball with poles never plants itself: the key throws, whatever slope is near.
func _rolls_on() -> bool:
	return tree.knob("throw_poles") and state.velocity.length() > Tuning.POLE_ROLL


# With these turns the key makes a move on the rope too, so there as well the thing in front has it first.
func _free_use() -> bool:
	return tree.knob("throw_poles") or tree.knob("mount_pass")


func pole_ready() -> bool:
	return not _frozen and tree.knob("throw_poles") and kit.on(Augments.PYLON) and not kit.mounted and kit.line_state != Augments.LINE_SMASH \
		and (_rolls_on() or not face_in_reach()) and (kit.hooked or not mobility_started())


# Something to open or buy stands right here.
func thing_in_front() -> bool:
	return interact_claim.is_valid() and interact_claim.call(true)


# Whether the use key goes to something in the park now, and to no move of the ball.
func use_taken() -> bool:
	return interact_claim.is_valid() and interact_claim.call(kit.hooked or kit.on(Augments.PYLON) and not _rolls_on() and face_in_reach())


func _route_interact() -> void:
	if intent.mount_pressed and kit.hooked and not kit.mounted and _free_use() and use_taken():
		intent.mount_pressed = false
		intent.interact_pressed = true
		return
	if intent.mount_pressed and kit.hooked and not kit.mounted and (_rolls_on() or not face_in_reach()) and _throw_pole():
		intent.mount_pressed = false
		return
	if not intent.mount_pressed or kit.mounted or mobility_started() or not interact_claim.is_valid():
		return
	var face: bool = kit.on(Augments.PYLON) and not _rolls_on() and face_in_reach()
	if interact_claim.call(face):
		intent.mount_pressed = false
		intent.interact_pressed = true
	elif not face and (_throw_pole() or _rolls_on()):
		intent.mount_pressed = false
	elif not _frozen and not face and not tree.knob("mount_pass") and not (talk_claim.is_valid() and talk_claim.call()):
		if kit.on(Augments.PYLON) and state.velocity.length() >= PLANT_WAITS_MPS:
			_plant_waits = FeelTuning.live().action_buffer_s
		else:
			_fail("interact", "nothing")


# At speed a wall is in reach for a few hundredths of a second. A press a little too early counts again once the wall is
# in reach, like one made there: whatever goes before a plant still does. It is refused only when no wall came. Any other
# move the player starts takes its place.
func _step_early_plant(delta: float) -> void:
	if _plant_waits <= 0.0:
		return
	if _frozen or kit.mounted or kit.hooked or in_set_piece() or intent.mount_pressed or intent.cancel_pressed or intent.starts_a_move():
		_plant_waits = 0.0
	elif face_in_reach():
		_plant_waits = 0.0
		intent.mount_pressed = true
	else:
		_plant_waits = maxf(0.0, _plant_waits - delta)
		if _plant_waits <= 0.0:
			_fail("interact", "nothing")


func mobility_started() -> bool:
	return (kit.hooked and kit.on(Augments.PYLON)) or kit.plant_time > 0.0 or kit.slingshot.charging


func face_in_reach() -> bool:
	return mount_spot().is_finite()


# The place on the wall that a mount would grip now. INF: none.
func mount_spot() -> Vector3:
	if not is_inside_tree():
		return Vector3.INF
	return Augments.mount_face(kit, get_world_3d().direct_space_state, ball_position()).get("point", Vector3.INF)


func _read_mass() -> void:
	kit.mass_on = tuning != null and tuning.world_one() and tree.knob("mass_launch")
	var mass := maxf(0.0, float(mass_of.call())) if kit.mass_on and mass_of.is_valid() else 0.0
	kit.mass_q = clampf(mass / Augments.MASS_FULL, 0.0, 1.0)


# Fraction of the available sling impulse that carries us forward or up.
func swing_gain() -> float:
	if not kit.hooked or kit.on_body:
		return 0.0
	var v: Vector3 = state.velocity
	var push := Augments.swing_sling_velocity(v, kit.anchor - ball_position(), kit.rope) - v
	var travel := Vector3(v.x, maxf(0.0, v.y), v.z)
	return clampf(push.dot(travel) / maxf(0.01, v.length_squared() * Augments.SWING_APEX_IMPULSE), 0.0, 1.0)


func _pole_exit() -> void:
	if not kit.hooked:
		return
	var v: Vector3 = state.velocity
	var to_body: Vector3 = kit.anchor - ball_position()
	if to_body.length() < 0.01:
		return
	if Augments.pole_line(kit):
		var share := Augments.POLE_EXIT_SABLE if class_def != null and class_def.id == "pylon_engineer" else Augments.POLE_EXIT
		_rigid.set_velocity_now(Augments.pole_exit(v, to_body.normalized(), share))
	elif not kit.on_body or Augments.anchor_line(kit.anchor_body):
		var launch := Augments.swing_sling_velocity(v, to_body, kit.rope)
		_rigid.set_velocity_now(launch)
		if not launch.is_equal_approx(v):
			swing_launched.emit(shown_position())


func _fling() -> void:
	var fling: float = tree.knob("grapple_fling")
	if not kit.hooked or fling <= 0.0:
		return
	var v: Vector3 = state.velocity
	var dir := v.normalized() if v.length() > 0.5 else -view_basis().z
	var flung := v + dir * fling
	if kit.mass_on:
		flung += dir * Augments.mass_spend(kit, flung.length())
	_rigid.set_velocity_now(flung)


var _pb_proc_pframe := -1
var _pb_vis_accum := 0.0


func _process(delta: float) -> void:
	kit.note_picture()
	var shown := shown_transform()
	_visual_root.global_position = shown.origin
	_visual_root.global_basis = Basis.IDENTITY
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	var horde_on := root != null and bool(root.get_meta("horde_active", false))
	if not horde_on:
		_pb_vis_accum = 0.0
		_update_augment_visuals(shown.origin)
		_update_aim_cones(shown.origin)
	else:
		var pf := Engine.get_physics_frames()
		var ran_phys := pf != _pb_proc_pframe
		_pb_proc_pframe = pf
		_pb_vis_accum += delta
		if (not ran_phys and _pb_vis_accum >= 0.016) or _pb_vis_accum >= 0.048:
			_pb_vis_accum = 0.0
			_update_augment_visuals(shown.origin)
			_update_aim_cones(shown.origin)
	_roll = _drawn_basis(shown.basis, delta)
	_mesh.basis = _roll


static func _align_up(normal: Vector3) -> Basis:
	var up := normal.normalized()
	var right := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	right = (right - up * right.dot(up)).normalized()
	return Basis(right, up, right.cross(up))


func _build_bow() -> void:
	_bow = Area3D.new()
	_bow.name = "Bow"
	_bow.collision_layer = 0
	_bow.collision_mask = 0
	_bow.set_collision_mask_value(3, true)
	_bow.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS + BOW_REACH
	shape.shape = sphere
	_bow.add_child(shape)
	_rigid.add_child(_bow)
	_bow.body_entered.connect(_on_bow_entered)


# Light pass-through uses the base cruise threshold even with faster gear.
func _at_ram_speed(speed: float) -> bool:
	return speed >= SpeedTier.MULTIPLES[SpeedTier.CRUISE] * tuning.tier_cruise()


func _bow_ready() -> bool:
	return state.tier >= SpeedTier.CRUISE or _at_ram_speed(state.planar_speed())


func _on_bow_entered(body: Node3D) -> void:
	if _frozen or not _bow_ready() or body == null or not body.is_in_group("enemy"):
		return
	if _crushing.has(body.get_instance_id()):
		return
	if not _bow_check_queued:
		_bow_check_queued = true
		_flush_bow.call_deferred()


func _flush_bow() -> void:
	_bow_check_queued = false
	_recheck_bow()


func _recheck_bow() -> void:
	# The overlap list still belongs to the previous position during a teleport.
	if _bow == null or _rigid.placing or _frozen or not _bow_ready():
		return
	var bodies := _bow.get_overlapping_bodies()
	if bodies.size() > 1:
		bodies.sort_custom(func(a: Node, b: Node): return b.is_greater_than(a))
	var hits := 0
	for body in bodies:
		var was_crushing := _crushing.has(body.get_instance_id())
		_try_crush(body)
		if not was_crushing and _crushing.has(body.get_instance_id()):
			hits += 1
			if hits >= 3 and bodies.size() > 3:
				if not _bow_check_queued:
					_bow_check_queued = true
					_flush_bow.call_deferred()
				return


func should_bowl_swarm(body: Node3D, speed: float) -> bool:
	return _hits_hard(body, speed) and _can_bowl(body)


# Whether a hit at this speed is a ram. A machine that gives way does so for a slow ball too.
func _hits_hard(machine: Node3D, speed: float) -> bool:
	return _at_ram_speed(speed) or (speed >= GIVEN_WAY_MPS and _gives_way(machine))


func _can_bowl(body: Node3D) -> bool:
	if not is_instance_valid(body) or not body.is_in_group("enemy"):
		return false
	if _runs_through(body) or _gives_way(body):
		return true
	if _rebounds_off(body):
		return false
	var weight = body.get("weight")
	return weight != null and float(weight) <= SWARM_BOWL_WEIGHT


func _step_crush_timers(delta: float) -> void:
	for rammed: Dictionary in [_rammed_left, _rammed_solid]:
		for id in rammed.keys():
			if not exceptions.holding(instance_from_id(id)):
				rammed[id] -= delta
				if rammed[id] <= 0.0:
					rammed.erase(id)
	if _crush_left.is_empty():
		return
	var done: Array = []
	for id in _crush_left:
		_crush_left[id] = float(_crush_left[id]) - delta
		if float(_crush_left[id]) <= 0.0:
			done.append(id)
	for id in done:
		_crush_left.erase(id)
		_end_crush(int(id))


func _try_crush(body: Node3D) -> void:
	if _frozen or not body.is_in_group("enemy"):
		return
	var id := body.get_instance_id()
	# One that gives way is met once for each pass, however long the ball takes through it, and not again from behind.
	if _crushing.has(id) or _rammed_left.has(id) or _turned_from(body) \
			or (_gives_way(body) and (exceptions.holding(body) or planar_velocity().dot(body.global_position - ball_position()) <= 0.0)):
		return
	var speed := planar_velocity().length()
	var bowl := should_bowl_swarm(body, speed)
	if not bowl and (state.tier < SpeedTier.CRUISE or not crush_check.is_valid() or not crush_check.call(body, RAM, speed)):
		return
	_crushing[id] = true
	_crush_left[id] = CRUSH_PASS
	if kit.sprinting and not _gives_way(body):
		kit.sprint_left += tree.knob("crush_refund")
	exceptions.hold(body)
	var closing := kit.line_closing
	var landing := _begin_landing(body)
	if landing:
		smash_landing = body
	_ran_through(body)
	if bowl:
		var to_enemy := body.global_position - ball_position()
		var away := Vector3(to_enemy.x, 0.0, to_enemy.z)
		var radial := away.normalized() if away.length() > 0.01 else (planar_velocity().normalized() if speed > 0.01 else Vector3.FORWARD)
		radial = _aside(body, radial)
		var shove: float = Augments.RAM_KNOCK * _landing_mult if body.get("swarm") != null else Contact.ram_knock(Augments.RAM_KNOCK, speed, heft(), _landing_mult)
		if body.has_method("knock"):
			body.knock(radial + Vector3.UP * 0.35, shove)
		if body.has_method("flash"):
			body.flash()
	kit.stoop.touch(body)
	struck.emit(body, RAM, _landing_force(RAM, speed))
	_bowl_if_killed(body, planar_velocity(), Contact.ram_knock(Augments.RAM_KNOCK, speed, heft(), _landing_mult))
	if landing:
		_finish_landing(body, closing)
	smash_landing = null


func _end_crush(id: int) -> void:
	_crushing.erase(id)
	_crush_left.erase(id)
	var body := instance_from_id(id)
	if is_instance_valid(body) and body is PhysicsBody3D:
		exceptions.release(body)


func _build_augment_visuals() -> void:
	_wings = GlideSail.new()
	add_child(_wings)

	_pylon = Node3D.new()
	_pylon.name = "Pylon"
	var mast_mat := Palette.solid(Color(0.58, 0.52, 0.44))
	mast_mat.roughness = 0.46
	mast_mat.metallic = 0.44
	var post := MeshInstance3D.new()
	post.name = "CoiledMast"
	post.mesh = _build_coiled_mast_mesh(Augments.MOUNT_OFFSET)
	post.material_override = mast_mat
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pylon.add_child(post)

	var coil_mat := Palette.solid(Palette.CHARCOAL)
	coil_mat.roughness = 0.36
	coil_mat.metallic = 0.32
	var coils := MeshInstance3D.new()
	coils.name = "InsulatorCoils"
	coils.mesh = _build_insulator_coils_mesh(Augments.MOUNT_OFFSET)
	coils.material_override = coil_mat
	coils.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pylon.add_child(coils)

	var plate := MeshInstance3D.new()
	plate.name = "AnchorPlate"
	plate.mesh = _build_pylon_plate_mesh()
	plate.material_override = coil_mat
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pylon.add_child(plate)

	_plate_rim = MeshInstance3D.new()
	_plate_rim.name = "AnchorRim"
	_plate_rim.mesh = pylon_rim_mesh()
	_plate_rim.material_override = Palette.solid(class_color(), 1.2)
	_plate_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pylon.add_child(_plate_rim)
	_pylon.visible = false
	add_child(_pylon)


static func _add_aug_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


static func _add_aug_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_aug_tri(st, a, b, c)
	_add_aug_tri(st, a, c, d)


static func _add_oct_band(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, segs := 8) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p10 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var p01 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		_add_aug_quad(st, p00, p10, p11, p01)


static func _add_oct_cap(st: SurfaceTool, y: float, r: float, segs := 8) -> void:
	var center := Vector3(0.0, y, 0.0)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * r, y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y, sin(a1) * r)
		_add_aug_tri(st, center, p0, p1)


static func _build_coiled_mast_mesh(height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_oct_band(st, 0.04, height - 0.06, 0.25, 0.15, 8)
	_add_oct_band(st, height - 0.06, height, 0.15, 0.21, 8)
	_add_oct_cap(st, height, 0.21, 8)
	for k in 3:
		var a := TAU * float(k) / 3.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tan_v := Vector3(-dir.z, 0.0, dir.x) * 0.032
		var b0 := dir * 0.23
		var b1 := dir * 0.30
		var t0 := dir * 0.14
		var t1 := dir * 0.20
		var y_lo := 0.08
		var y_hi := height - 0.10
		_add_aug_quad(st, b1 - tan_v + Vector3.UP * y_lo, b1 + tan_v + Vector3.UP * y_lo, t1 + tan_v + Vector3.UP * y_hi, t1 - tan_v + Vector3.UP * y_hi)
		_add_aug_quad(st, b0 + tan_v + Vector3.UP * y_lo, t0 + tan_v + Vector3.UP * y_hi, t1 + tan_v + Vector3.UP * y_hi, b1 + tan_v + Vector3.UP * y_lo)
		_add_aug_quad(st, b1 - tan_v + Vector3.UP * y_lo, t1 - tan_v + Vector3.UP * y_hi, t0 - tan_v + Vector3.UP * y_hi, b0 - tan_v + Vector3.UP * y_lo)
	return st.commit()


static func _build_insulator_coils_mesh(height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for frac in [0.24, 0.44, 0.64, 0.84]:
		var yc := height * float(frac)
		var base_r := lerpf(0.25, 0.15, float(frac))
		var r_out := base_r + 0.14
		var r_in := base_r + 0.02
		var half_h := 0.055
		_add_oct_band(st, yc - half_h, yc - half_h * 0.45, r_in, r_out, 10)
		_add_oct_band(st, yc - half_h * 0.45, yc + half_h * 0.45, r_out, r_out, 10)
		_add_oct_band(st, yc + half_h * 0.45, yc + half_h, r_out, r_in, 10)
	return st.commit()


static func _build_pylon_plate_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_oct_band(st, 0.05, 0.08, 0.66, 0.60, 8)
	_add_oct_cap(st, 0.08, 0.60, 8)
	_add_oct_band(st, 0.08, 0.14, 0.36, 0.30, 8)
	_add_oct_cap(st, 0.14, 0.30, 8)
	return st.commit()


static func pylon_rim_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_oct_band(st, -0.02, 0.03, 0.72, 0.72, 8)
	_add_oct_band(st, 0.03, 0.05, 0.72, 0.66, 8)
	return st.commit()


func pylon_node() -> Node3D:
	return _pylon


func _update_augment_visuals(at: Vector3) -> void:
	_pylon.visible = kit.mounted
	if kit.mounted:
		_pylon.global_transform = Transform3D(_align_up(kit.mount_normal), kit.mount_face)

	_wings.update_sail(kit.gliding or air_draw_active, state.velocity.length(), get_physics_process_delta_time())
	if _wings.visible:
		_wings.global_position = at
		var heading := Vector3(state.velocity.x, 0.0, state.velocity.z)
		if heading.length() > 0.5:
			_wings.global_basis = Basis.looking_at(heading.normalized(), Vector3.UP)
		else:
			var flat_aim := Vector3(-view_basis().z.x, 0.0, -view_basis().z.z)
			if flat_aim.length() > 0.01:
				_wings.global_basis = Basis.looking_at(flat_aim.normalized(), Vector3.UP)


func slam_radius() -> float:
	return Augments.SLAM_RADIUS + tuning.add("area_radius")


static func slam_strength(speed: float, flatness := 1.0) -> float:
	return clampf(speed / 30.0, 0.4, 1.6) * flatness


func _on_rigid_slammed(at: Vector3, speed: float, flatness: float) -> void:
	_on_slammed(at, speed, flatness)
	var strength := slam_strength(speed, flatness)
	if strength < 0.05:
		return
	dunk.store(Dunk.slam_damage(Augments.SLAM_KNOCK * strength, Contact.STRIKE_DAMAGE["slam"], heft()) * tuning.mod("dunk_store"),
		kit.smash_flavour, String(class_def.id) if class_def != null else "", class_color())


func _on_slammed(at: Vector3, speed: float, flatness: float) -> void:
	var strength := slam_strength(speed, flatness)
	events.slammed.emit(at, strength, flatness)
	if strength >= 0.05:
		shockwave.emit(at, strength)
		_break_props(at, slam_radius(), "slam")
		var hits := _push_enemies(at, slam_radius(), Augments.SLAM_KNOCK * strength, SLAM, Contact.heft_knock(heft()))
		if hits > 0:
			events.drop_landed.emit(hits)
			redline.spend(SLAM, at, Augments.SLAM_KNOCK * strength)
		else:
			events.missed_drop.emit()
	if _smashes.has(kit.smash_flavour):
		_smashes[kit.smash_flavour].call(at, speed)


func _smash_arc(at: Vector3, _speed: float) -> void:
	events.arc_slammed.emit(at)


func _smash_skid(at: Vector3, speed: float) -> void:
	events.skid_smashed.emit(at, _skid_push(at, clampf(speed / 30.0, 0.4, 1.6)))


func _smash_demo(at: Vector3, _speed: float) -> void:
	events.demo_slammed.emit(at)


func _enemies_near(at: Vector3, radius: float) -> Array:
	var parent := get_parent()
	if parent != null:
		var combat = parent.get("combat")
		if combat != null:
			var sh = combat.get("spatial_hash")
			if sh != null and sh.size() > 0:
				return sh.query_radius(at, radius)
	return get_tree().get_nodes_in_group("enemy")


func _smash_rend(at: Vector3, speed: float) -> void:
	if abilities.cap(AbilityState.SMASH, "mutation", "") == "rend_drag":
		_drag_in(at)
		return
	var strength := clampf(speed / 30.0, 0.4, 1.6)
	var r := slam_radius()
	for enemy in _enemies_near(at, r):
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var inward: Vector3 = at - enemy.global_position
		if inward.length() > r:
			continue
		inward.y = 0.0
		inward = inward.normalized() if inward.length() > 0.01 else Vector3.FORWARD
		enemy.knock(inward + Vector3.UP * 0.2, Contact.heft_shove(Augments.SLAM_KNOCK * strength * REND_PULL, heft()))
		enemy.flash()


func _drag_in(at: Vector3) -> void:
	var r := slam_radius()
	for enemy in _enemies_near(at, r):
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var offset: Vector3 = at - enemy.global_position
		if offset.length() > r or Grip.heft_of(enemy) > heft():
			continue
		_drags[enemy.get_instance_id()] = {"enemy": weakref(enemy), "to": at, "t": 0.0}
		enemy.flash()


func _step_drags(delta: float) -> void:
	for id in _drags.keys():
		var drag: Dictionary = _drags[id]
		var enemy = drag["enemy"].get_ref()
		if enemy == null or (enemy.has_method("is_dead") and enemy.is_dead()):
			_drags.erase(id)
			continue
		var before: float = smoothstep(0.0, 1.0, drag["t"] / DRAG_SECONDS)
		drag["t"] = minf(float(drag["t"]) + delta, DRAG_SECONDS)
		var after: float = smoothstep(0.0, 1.0, drag["t"] / DRAG_SECONDS)
		var gap: Vector3 = drag["to"] - enemy.global_position
		gap.y = 0.0
		var step: Vector3 = gap * (after - before) / maxf(1.0 - before, 0.0001)
		if enemy is CharacterBody3D:
			enemy.move_and_collide(step)
		else:
			enemy.global_position += step
		if drag["t"] >= DRAG_SECONDS:
			_drags.erase(id)


func _smash_stamp(at: Vector3, _speed: float) -> void:
	var count := 0
	var r := slam_radius()
	for enemy in _enemies_near(at, r):
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		if (enemy.global_position - at).length() <= r:
			count += 1
	if count > 0 and pressure_grant.is_valid():
		pressure_grant.call(count)


func _skid_push(at: Vector3, strength: float, reach := SKID_REACH, inner := SKID_INNER) -> int:
	var ahead := planar_velocity()
	ahead = ahead.normalized() if ahead.length() > 0.5 else Vector3.FORWARD
	var hits := 0
	for enemy in _enemies_near(at, reach):
		var to: Vector3 = enemy.global_position - at
		to.y = 0.0
		if not in_skid_cone(to, ahead, reach, inner):
			continue
		var falloff := 1.0 - to.length() / reach
		enemy.knock(ahead + Vector3.UP * 0.3, Contact.heft_shove(Augments.SLAM_KNOCK * strength * falloff * tree.knob("skid_pins"), heft()))
		enemy.flash()
		struck.emit(enemy, SLAM, Augments.SLAM_KNOCK * strength * falloff)
		abilities.refund(AbilityState.MOVEMENT, SKID_REFUND)
		hits += 1
	return hits


static func in_skid_cone(to: Vector3, ahead: Vector3, reach := SKID_REACH, inner := SKID_INNER) -> bool:
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() > reach:
		return false
	return flat.length() <= inner or flat.normalized().dot(ahead) >= SKID_CONE


func _update_aim_cones(at: Vector3) -> void:
	if abilities.selected == AbilityState.LINE and abilities.id_of(AbilityState.LINE) in AbilityState.BANK_LINES and kit.hooked:
		indicator.set_shape("bank", bank_geometry())
	else:
		indicator.clear("bank")
	var vault_aim: Dictionary = kit.vault_aim if not kit.vault_aim.is_empty() else _kest_wall_aim
	if not vault_aim.is_empty() and not _just_kicked(vault_aim["dir"]):
		indicator.set_shape("vault", _aim_cone(at, vault_aim["dir"], AIM_CONE_LENGTH))
	else:
		indicator.clear("vault")
	if kit.mounted and not kit.slingshot_aim.is_empty():
		var fill: float = kit.slingshot_aim["fill"]
		indicator.set_shape("slingshot", _aim_cone(at, kit.slingshot_aim["dir"], AIM_CONE_LENGTH * (1.0 + fill), {"fill": fill}))
	else:
		indicator.clear("slingshot")
	if _kick.is_empty():
		indicator.clear("kick")
	else:
		indicator.set_shape("kick", _kick_arrow(at))


# The arrow of a push off a wall is on the screen.
func kick_shown() -> bool:
	return not _kick.is_empty()


# The push that is on the screen went this way, so an arrow that offers the same push stays away.
func _just_kicked(way: Vector3) -> bool:
	return not _kick.is_empty() and way.normalized().dot(_kick["dir"]) > 0.8


func show_kick(way: Vector3) -> void:
	var size := KICK if _kicked else FIRST_KICK
	_kick = {"dir": way.normalized(), "age": 0.0, "life": size.x, "reach": size.y}
	_kicked = true


# The arrow shoots out ahead of the ball, then its tail runs after its head.
func _kick_arrow(at: Vector3) -> Dictionary:
	var t := clampf(_kick["age"] / _kick["life"], 0.0, 1.0)
	var near := Indicator.TOOLS
	if MotionPrefs.reduced_motion:
		return _aim_cone(at, _kick["dir"], _kick["reach"], {"solid": true, "clear": near})
	var tip := lerpf(near + Indicator.HEAD.x, _kick["reach"], ease(minf(t * 3.0, 1.0), 0.4))
	return _aim_cone(at, _kick["dir"], tip, {"solid": true,
		"clear": lerpf(near, tip - Indicator.HEAD.x, smoothstep(0.45, 1.0, t))})


func _on_kit_fact(kind: String, args: Array) -> void:
	if kind == "gauge_cancelled":
		indicator.collapse("slingshot")
	if kind == "vault_kicked":
		# A pass round a pole reports itself as a kick too, but has no wall.
		var aim: Dictionary = kit.vault_aim if not kit.vault_aim.is_empty() else _kest_wall_aim
		if not aim.is_empty():
			show_kick(aim["dir"])
	events.callv("emit_signal", [kind] + args)


func _on_pylon_planted(at: Vector3, banked_speed: float) -> void:
	events.mounted.emit(at, banked_speed)
	if kit.pass_fresh:
		kit.pass_fresh = false
		_publish_chain(chain.link(true, state.grounded), null, at)
	shockwave.emit(at, 0.7)
	_push_enemies(at, Augments.MOUNT_REPEL_RADIUS, Augments.MOUNT_REPEL_KNOCK * tree.knob("plant_repel"), "")


func _redline_blast(at: Vector3, force: float) -> void:
	if force <= 0.0:
		return
	shockwave.emit(at, 1.0)
	_push_enemies(at, Redline.BLAST_RADIUS, force, SLAM, Contact.heft_knock(heft()))


func _push_enemies(at: Vector3, radius: float, force: float, kind: String, knock_mult := 1.0) -> int:
	var hits := 0
	for enemy in _enemies_near(at, radius):
		var away: Vector3 = enemy.global_position - at
		var reach := away.length()
		if reach > radius:
			continue
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
		var falloff := 1.0 - reach / radius
		enemy.knock(away + Vector3.UP * 0.5, minf(force * falloff * knock_mult, maxf(force * falloff, Contact.KNOCK_CEILING)))
		enemy.flash()
		hits += 1
		if kind != "":
			struck.emit(enemy, kind, force * falloff)
	return hits


func pre_contact_velocity(_toward := Vector3.ZERO) -> Vector3:
	return _rigid.contact_velocity if _rigid.contact_velocity.is_finite() else state.velocity


# `body` is untyped on purpose: a typed Node3D argument errors at the call when the body is freed.
func touch_body(body, normal := Vector3.ZERO) -> void:
	if not is_instance_valid(body) or not body is Node3D:
		return
	var n := normal.normalized() if normal.length() > 0.01 else Contact.normal_between(ball_position(), body.global_position)
	_on_enemy_touched(body, n)


# A ram on a body that gives way: it counts and shoves like any other, and the ball rolls on as it was.
# `body` is untyped for the same reason as in touch_body().
# `came` is what the ball brought, where a blow has pushed it since.
func ram_in_passing(body, normal: Vector3, came := Vector3.INF) -> void:
	if not is_instance_valid(body):
		return
	var before := came if came.is_finite() else pre_contact_velocity()
	var planar := Vector2(before.x, before.z).length()
	if _frozen or not _at_ram_speed(planar) or _crushing.has(body.get_instance_id()) or _rammed_left.has(body.get_instance_id()) \
			or _rammed_solid.has(body.get_instance_id()):
		return
	_rammed_left[body.get_instance_id()] = CRUSH_PASS
	var to_enemy: Vector3 = body.global_position - ball_position()
	var away := _aside(body, Vector3(to_enemy.x, 0.0, to_enemy.z).normalized())
	var shove: float = Augments.RAM_KNOCK * _landing_mult if body.get("swarm") != null else Contact.ram_knock(Augments.RAM_KNOCK, planar, heft(), _landing_mult)
	_ran_through(body)
	if _rebounds_off(body):
		body.knock(away + Vector3.UP * 0.2, 6.0 * _landing_mult)
	else:
		body.knock(away + Vector3.UP * 0.35, shove)
	body.flash()
	shockwave.emit(body.global_position, 1.0)
	_strike_body(body, RAM, planar, -before.dot(normal))
	# A fast ball that rolls on over a machine it has just rammed strikes it once more, if that ends it.
	if not body.is_dead() and crush_check.is_valid() and crush_check.call(body, RAM, planar * RAM_KEEPS):
		_strike_body(body, RAM, planar * RAM_KEEPS, -before.dot(normal) * RAM_KEEPS)
	_bowl_if_killed(body, away, shove)
	redline.spend(RAM, ball_position(), _landing_force(RAM, planar))


# A machine too fast to be solid passes through the ball. If the ball drove at it, down on it at stomping speed or toward
# it at ram speed, its blow lands all the same. The machine never rams itself on the ball.
func _meets_in_passing(body, normal: Vector3) -> void:
	if not is_instance_valid(body) or touches(body):
		return
	var came := _came if _shoved_left > 0.0 else pre_contact_velocity()
	if _stomping(body, came, normal):
		_on_enemy_touched(body, normal)
		return
	var flat := came.slide(Vector3.UP)
	if -flat.dot(normal.slide(Vector3.UP).normalized()) > flat.length() * HEAD_ON:
		ram_in_passing(body, normal, came)
	if not _rammed_left.has(body.get_instance_id()):
		events.machine_passed.emit(ball_position())


# Whether it rolls fast enough to ram. A throw upwards or a fall adds nothing to that.
func rolls_to_ram() -> bool:
	return _at_ram_speed(state.planar_speed())


# Strikes are synchronous. Keep the approach available only while resolving this contact.
func resolving_contact(enemy: Node3D, kind: String) -> bool:
	return _strike_target == enemy and _strike_kind == kind


# Does the ball meet this body now? The solver's own contacts, or the strike it is resolving.
func touches(other: Node3D) -> bool:
	return _rigid.touching(other) or (is_instance_valid(other) and _strike_target == other)


# A body that gives way costs the ball nothing: it rolls on through at the speed it came in with. A `way`
# bends the line it leaves on, and that speed stays.
func roll_through(body: PhysicsBody3D, way := Vector3.ZERO) -> void:
	var before := pre_contact_velocity()
	exceptions.hold(body)
	exceptions.release(body)
	if way != Vector3.ZERO:
		before = way.normalized() * before.length()
	if way != Vector3.ZERO or before.slide(Vector3.UP).length() > planar_velocity().length() + 0.5:
		set_velocity_now(before)


# The ball passes through a body that somebody holds out of its way. The body takes the ram as if they had met; the ball
# keeps its way and speed. False where there is no blow: too slow, or it has just taken one.
func ram_passing(machine: Node3D) -> bool:
	var id := machine.get_instance_id()
	var speed := planar_velocity().length()
	if _frozen or _crushing.has(id) or not _at_ram_speed(speed):
		return false
	_crushing[id] = true
	_crush_left[id] = CRUSH_PASS
	var to := machine.global_position - ball_position()
	var away := Vector3(to.x, 0.0, to.z)
	away = away.normalized() if away.length() > 0.01 else planar_velocity().normalized()
	var push: float = Augments.RAM_KNOCK if machine.get("swarm") != null else Contact.ram_knock(Augments.RAM_KNOCK, speed, heft(), 1.0)
	machine.knock(away + Vector3.UP * 0.35, push)
	machine.flash()
	shockwave.emit(machine.global_position, 1.0)
	_strike_body(machine, RAM, speed, speed)
	_bowl_if_killed(machine, away, push)
	redline.spend(RAM, ball_position(), speed)
	return true


func contact_speed_for(enemy: Node3D, kind: String) -> float:
	if resolving_contact(enemy, kind):
		return _approach_speed
	return state.velocity.length()


func _strike_body(enemy: Node3D, kind: String, force: float, approach: float) -> void:
	var outer_target := _strike_target
	var outer_kind := _strike_kind
	var outer_speed := _approach_speed
	_strike_target = enemy
	_strike_kind = kind
	_approach_speed = maxf(0.0, approach)
	kit.stoop.touch(enemy)
	struck.emit(enemy, kind, _landing_force(kind, force))
	_strike_target = outer_target
	_strike_kind = outer_kind
	_approach_speed = outer_speed


# A ball that falls onto a machine stomps it, by the face it meets or, unless it is a large one, by coming from over its
# middle: its upright sides are no wall to a jump. A ball that rolls down a slope comes from over it too, and only rams.
# Where the ball does not meet the machine itself, the face that the caller names decides.
func _stomping(enemy: Node3D, before: Vector3, normal: Vector3) -> bool:
	if before.y >= -STOMP_SPEED:
		return false
	if normal.y > STOMP_RISE:
		return true
	var large: bool = enemy.has_method("is_big_body") and enemy.is_big_body()
	return _rigid.touching(enemy) and not large and not state.grounded \
		and Contact.normal_between(ball_position(), enemy.global_position).y > STOMP_RISE


func _rebounding(enemy: Node3D, before: Vector3, normal: Vector3) -> bool:
	return _rebounds_off(enemy) and before.dot(normal) < -Contact.MIN_CLOSING


# A large machine at speed takes the ball along, and the two part and meet again in the next steps. Only a ball that comes
# at its hull or toward its middle strikes it, and once.
func _only_carried(enemy: Node3D) -> bool:
	if not _rigid.swept_by(enemy):
		return false
	var comes: bool = _rigid.came_at(enemy) \
		or pre_contact_velocity().dot(ball_position().direction_to(enemy.global_position)) > Contact.MIN_CLOSING
	return not comes or _rammed_left.has(enemy.get_instance_id())


# A normal collision keeps Jolt's velocity. Only these contacts choose their own exit.
func _drives_contact(enemy: Node3D, before: Vector3, normal: Vector3) -> bool:
	if _only_carried(enemy):
		return false
	return _stomping(enemy, before, normal) or _rebounding(enemy, before, normal) \
		or should_bowl_swarm(enemy, Vector2(before.x, before.z).length())


func _on_enemy_touched(enemy: Node3D, normal: Vector3) -> void:
	if _crushing.has(enemy.get_instance_id()):
		return
	if Augments.landing_body(kit) != enemy and _only_carried(enemy):
		return
	if _rigid.swept_by(enemy):
		_rammed_left[enemy.get_instance_id()] = CRUSH_PASS
	if leaping_at(enemy) and not _runs_through(enemy):
		_leap_lands(enemy)
	var closing := kit.line_closing
	var landing := _begin_landing(enemy)
	if landing:
		smash_landing = enemy
	var to_enemy := enemy.global_position - ball_position()
	var before := _brings()
	var planar := Vector2(before.x, before.z).length()
	var away := Vector3(to_enemy.x, 0.0, to_enemy.z)
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	if _stomping(enemy, before, normal):
		refresh_air()
		kit.rewind_left = 0.0
		state.impact = maxf(state.impact, -before.y)
		var out: Vector3 = _rigid.stomp_exit(before, tuning.f("jump_speed") * 0.95)
		if not Augments.holding(kit) and (not state.velocity.is_equal_approx(out) or not _rigid.launched_clear(normal)):
			set_velocity_now(out)
		enemy.knock(away * 0.6 + Vector3.DOWN * 0.2, 7.0 * _landing_mult)
		shockwave.emit(enemy.global_position, 0.6)
		_strike_body(enemy, STOMP, -before.y, -before.y)
		redline.spend(STOMP, ball_position(), _landing_force(STOMP, -before.y))
	elif _rebounding(enemy, before, normal):
		_rebound(enemy, normal, before, planar, away)
	elif _hits_hard(enemy, planar) and not _turned_from(enemy):
		var gives_way := _knocks_aside(enemy)
		var done_with_ball := _gives_way(enemy)
		if _can_bowl(enemy):
			var eid := enemy.get_instance_id()
			_crushing[eid] = true
			_crush_left[eid] = CRUSH_PASS
			exceptions.hold(enemy)
			if not Augments.holding(kit) and _rigid.bowl_restores():
				_rigid.set_velocity_now(before)
				_note_roll_on(before)
			away = _aside(enemy, away)
			_ran_through(enemy)
		elif gives_way:
			away = _to_side(before.slide(Vector3.UP).normalized(), away, 1.0)
		var shove: float = Augments.RAM_KNOCK * _landing_mult if enemy.get("swarm") != null else Contact.ram_knock(Augments.RAM_KNOCK, planar, heft(), _landing_mult)
		if gives_way:
			var weight = enemy.get("weight")
			shove = minf(shove, ASIDE_MPS * (float(weight) if weight != null else 1.0))
		enemy.knock(away + Vector3.UP * 0.35, shove)
		enemy.flash()
		shockwave.emit(enemy.global_position, 1.0)
		# Should it give way in the next steps, this was its ram.
		_rammed_solid[enemy.get_instance_id()] = CRUSH_PASS
		_strike_body(enemy, RAM, planar, -before.dot(normal))
		_bowl_if_killed(enemy, away, shove)
		redline.spend(RAM, ball_position(), _landing_force(RAM, planar))
		if _rolls_on_through(enemy, before):
			pass
		elif gives_way and is_instance_valid(enemy):
			_let_pass(enemy)
			_rammed_left[enemy.get_instance_id()] = CRUSH_PASS
			var left := _left_after(before, normal, RAM_ROLLS_ON)
			set_velocity_now(left)
			_note_roll_on(left)
		elif _is_side(normal, before) and not done_with_ball and not _answers_for_itself(enemy):
			_bounces_back(before, normal)
	if landing:
		_finish_landing(enemy, closing)
	smash_landing = null


func _bowl_if_killed(enemy: Node3D, direction: Vector3, shove: float) -> void:
	if not hulk_launch.is_valid() or not is_instance_valid(enemy) or not enemy.has_method("is_dead") or not enemy.is_dead():
		return
	var weight = enemy.get("weight")
	hulk_launch.call(enemy, Vector3(direction.x, 0.0, direction.z), shove / maxf(float(weight) if weight != null else 1.0, 0.1))


func _begin_landing(enemy: Node3D) -> bool:
	if Augments.landing_body(kit) != enemy:
		return false
	kit.drop_line("landed")
	kit.rewind_left = tuning.harpoon_rewind()
	var paid: Dictionary = chain.pay()
	_landing_mult = paid["mult"]
	_publish_chain(paid["events"], enemy, ball_position())
	return true


func _landing_force(kind: String, force: float) -> float:
	if _landing_mult == 1.0 or not Contact.STRIKE_DAMAGE.has(kind):
		return force
	var row: Array = Contact.STRIKE_DAMAGE[kind]
	return (_landing_mult * (row[0] + force * row[1]) - row[0]) / row[1]


func _finish_landing(enemy: Node3D, closing: float) -> void:
	_harpoon_landing = true
	_on_slammed(ball_position(), closing, 1.0)
	_harpoon_landing = false
	var landed_on: Node3D = enemy if is_instance_valid(enemy) else null
	events.harpoon_smashed.emit(landed_on, ball_position(), closing)
	if not _bank_pending.is_empty():
		var anchor: Vector3 = _bank_pending["anchor"]
		_bank_pending = {}
		_bank_logging_deferred = true
		_bank_release(anchor)
		_bank_logging_deferred = false
	_emit_line("smash_lands", landed_on, ball_position(), "", LANDS_HOLD)
	_landing_mult = 1.0


func _rebounds_off(enemy: Node3D) -> bool:
	var weight = enemy.get("weight")
	if _runs_through(enemy) or _gives_way(enemy):
		return false
	if kit.sprinting and tree.knob("sprint_no_rebound"):
		return false
	return weight != null and Contact.rebounds(float(weight), heft(), kit.sprinting)


# The ball rolls on the ground, or just jumped off it, and meets the side of a machine, not its top.
func _is_side(normal: Vector3, before: Vector3) -> bool:
	return (state.grounded or before.y > 0.0) and absf(normal.dot(state.contact_normal)) < UPRIGHT


# Off a machine's side the ball turns along the ground it rolls on, up or down a slope too: the machine never lifts it.
func _level(normal: Vector3) -> Vector3:
	return normal.slide(state.contact_normal)


func _rebound(enemy: Node3D, normal: Vector3, before: Vector3, planar: float, away: Vector3) -> void:
	var out := Contact.rebound_velocity(before, _level(normal) if _is_side(normal, before) else normal, tuning.f("jump_speed"),
		Contact.share_back(ball_position() - enemy.global_position, state.contact_normal))
	if _rigid.launched_clear(normal):
		out = state.velocity
	else:
		set_velocity_now(out)
	refresh_air()
	state.impact = maxf(state.impact, -before.dot(normal))
	enemy.knock(away + Vector3.UP * 0.2, 6.0 * _landing_mult)
	enemy.flash()
	shockwave.emit(enemy.global_position, 0.8)
	if _at_ram_speed(planar):
		# Should it give way in the next steps, this was its ram.
		_rammed_solid[enemy.get_instance_id()] = CRUSH_PASS
		_strike_body(enemy, RAM, planar, -before.dot(normal))
		var on := before
		if _finishes(enemy, out):
			on = _left_after(before, normal, WRECK_ROLLS_ON)
		_bowl_if_killed(enemy, away, Contact.ram_knock(Augments.RAM_KNOCK, planar, heft(), _landing_mult))
		redline.spend(RAM, ball_position(), _landing_force(RAM, planar))
		if _rolls_on_through(enemy, on):
			return
	events.enemy_rebounded.emit(enemy, out.length())


# A light machine that stays up sends the ball back by the bounce of its own iron. Left to the solver, a face that leans
# over the ball presses it on the ground, and the ground eats the bounce of a ball that still spins forward. The rise of
# a jump pressed just before stays.
func _bounces_back(before: Vector3, normal: Vector3) -> void:
	if Augments.holding(kit) or not _rigid.is_unlaunched():
		return
	set_velocity_now(Contact.rebound_velocity(before, _level(normal), tuning.f("jump_speed"), _rigid.physics_material_override.bounce))


# The ball has just rammed this machine and flies away from it. The engine may report that touch once more a few steps
# later: it is no second ram.
func _turned_from(enemy: Node3D) -> bool:
	return _rammed_solid.has(enemy.get_instance_id()) and state.velocity.dot((enemy.global_position - ball_position()).slide(Vector3.UP)) < 0.0


# A heavy machine that stood up to the ram is struck once more by the ball that turns back from it. If that ends it, the
# blow lands before the ball turns: a machine wrecked by a hit never throws the ball back.
func _finishes(enemy: Node3D, out: Vector3) -> bool:
	var speed := out.slide(Vector3.UP).length()
	if not is_instance_valid(enemy) or not enemy.has_method("is_dead") or enemy.is_dead() or state.tier < SpeedTier.CRUISE \
			or not crush_check.is_valid() or not crush_check.call(enemy, RAM, speed):
		return false
	_strike_body(enemy, RAM, speed, speed)
	return enemy.is_dead()


# What a ram leaves the ball: `keeps` of its speed head on, more off a machine's side. The rise of a jump pressed just
# before stays whole.
func _left_after(before: Vector3, normal: Vector3, keeps: float) -> Vector3:
	var rise := before.project(state.contact_normal)
	return rise + (before - rise) * lerpf(1.0, keeps, clampf(-before.normalized().dot(normal), 0.0, 1.0))


# A ram that ends a machine nobody foresaw to end, its plates still on, leaves the ball its way like any other that kills.
func _rolls_on_through(enemy: Node3D, before: Vector3) -> bool:
	if not is_instance_valid(enemy) or not enemy.has_method("is_dead") or not enemy.is_dead() or Augments.holding(kit):
		return false
	if _answers_for_itself(enemy):
		return false
	_let_pass(enemy)
	set_velocity_now(before)
	_note_roll_on(before)
	return true


# A boss answers for his own parts: a wreck of his can stay solid, or he sends the ball on by himself.
func _answers_for_itself(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and enemy.has_method("answers_for_itself") and enemy.answers_for_itself()


func _note_roll_on(speed: Vector3) -> void:
	_rolled_on = speed
	_rolled_on_step = Engine.get_physics_frames()


func _just_rolled_on() -> bool:
	return Engine.get_physics_frames() - _rolled_on_step <= 1


# What the ball brings to a machine. The solver still turns it off the first of a pack for a step, and the next one is met
# with the speed that the first ram left. A jump or a boost in between counts.
func _brings() -> Vector3:
	var before := pre_contact_velocity()
	if not _just_rolled_on():
		return before
	var up := state.contact_normal
	var flat := before.slide(up)
	var left := _rolled_on.slide(up)
	var boosted := _rolled_on_step < Engine.get_physics_frames() and flat.length() > left.length()
	return before.project(up) + (flat if boosted else left)


# A light machine gives way to a ram, whether it lives or not: it flies to its side of the road and the ball rolls on.
# So does the next one of a pack, met in the same step or the one after.
func _knocks_aside(enemy: Node3D) -> bool:
	return enemy.has_method("lets_through") and enemy.lets_through() and not _can_bowl(enemy) \
		and not Augments.holding(kit) \
		and (_rigid.is_unlaunched() or _just_rolled_on())


func _let_pass(enemy: Node3D) -> void:
	exceptions.hold(enemy)
	_crushing[enemy.get_instance_id()] = true
	_crush_left[enemy.get_instance_id()] = CRUSH_PASS


# Kest's hang and dive, movement/stoop.gd. Its own button hides the hook while it is that button.
func _read_stoop() -> void:
	var stoop: Stoop = kit.stoop
	var dials: Tuning = tuning
	stoop.on = dials.f("stoop") > 0.5 and kit.on(Augments.GLIDE) and not _frozen and not in_set_piece()
	stoop.own_button = roundi(dials.f("stoop_button")) == Stoop.OWN_BUTTON
	if not stoop.on:
		stoop.reset()
		return
	if stoop.diving:
		_step_dive(stoop)
	if stoop.hanging and intent.fire_pressed:
		var _aim := aim_now()
		stoop.target = stoop.mark(ball_position(), _enemies_near(ball_position(), Stoop.LOCK_M))
		stoop.wants_dive = true
	if stoop.hanging or stoop.diving:
		_clear_fire()
	if stoop.own_button:
		intent.harpoon_pressed = false
		intent.harpoon_released = false


func _step_dive(stoop: Stoop) -> void:
	var at := ball_position()
	var hit: Node3D = null
	var near := Stoop.SPLASH_M if state.grounded else Stoop.TOUCH_M
	for enemy: Node3D in _enemies_near(at, near):
		var gap := enemy.global_position.distance_to(at)
		if gap <= near and not (enemy.has_method("is_dead") and enemy.call("is_dead")):
			near = gap
			hit = enemy
	var beaten := hit == null and stoop.touched
	if hit == null and not beaten and not state.grounded and not stoop.spent():
		return
	var speed := stoop.speed
	set_velocity_now(stoop.leaves(hit != null or beaten))
	refresh_air()
	if hit != null:
		_let_pass(hit)
		_strike_body(hit, RAM, speed, speed)
	elif beaten and is_instance_valid(stoop.struck):
		_let_pass(stoop.struck)
	if hit != null or beaten or state.grounded:
		_on_slammed(at, speed, 1.0)


func _step_kest_air_draw(delta: float) -> void:
	if class_def == null or class_def.id != "demolitions_caster" or _frozen:
		air_draw_active = false
		return
	if state.grounded:
		air_draw_active = false
		air_draw_left = Tuning.KEST_AIR_DRAW_MAX_S
		return
	if kit.slamming or Augments.holding(kit) or in_set_piece():
		air_draw_active = false
		return
	var wg = abilities.gauge(AbilityState.WEAPON)
	var drawing: bool = (wg != null and wg.charging) or (abilities.selected == AbilityState.WEAPON and intent.fire_held)
	if drawing and air_draw_left > 0.0:
		air_draw_active = true
		air_draw_left = maxf(0.0, air_draw_left - delta)
		add_external_accel(Vector3.UP * tuning.f("gravity") * (1.0 - Tuning.KEST_AIR_DRAW_GRAVITY))
	else:
		air_draw_active = false


func _step_kest_wall_kick(delta: float) -> void:
	for k in _kest_wall_kick_faces.keys():
		_kest_wall_kick_faces[k] = float(_kest_wall_kick_faces[k]) - delta
		if float(_kest_wall_kick_faces[k]) <= 0.0:
			_kest_wall_kick_faces.erase(k)
	_kest_wall_aim = {}
	if class_def == null or class_def.id != "demolitions_caster" or _frozen or state.grounded \
			or kit.hooked or Augments.holding(kit) or in_set_piece() or not is_inside_tree():
		return
	var face := _kest_steep_face()
	if face.is_empty():
		return
	var key := Augments.face_key(face["point"], face["normal"])
	if float(_kest_wall_kick_faces.get(key, 0.0)) > 0.0:
		return
	var n: Vector3 = (face["normal"] as Vector3).normalized()
	var look: Vector3 = -view_basis().z
	var along := look - n * look.dot(n)
	var dir := (Vector3.UP * 0.78 + n * 0.48 + (along.normalized() * 0.35 if along.length_squared() > 0.01 else Vector3.ZERO)).normalized()
	var jump_spd: float = tuning.f("jump_speed")
	var incoming: float = state.velocity.length()
	var speed := minf(Tuning.KEST_WALL_KICK_CAP, maxf(jump_spd * Tuning.KEST_WALL_KICK_MULT, incoming * 1.15))
	var launch := dir * speed
	launch.y = maxf(launch.y, jump_spd * Tuning.KEST_WALL_KICK_UP_MULT)
	_kest_wall_aim = {"point": face["point"], "normal": n, "dir": launch.normalized(), "speed": launch.length()}
	if state.jump_buffer <= 0.0 and not intent.jump_pressed:
		return
	state.jump_buffer = 0.0
	state.coyote = 0.0
	intent.jump_pressed = false
	_kest_wall_kick_faces[key] = Tuning.KEST_WALL_KICK_LOCK_S
	air_draw_left = Tuning.KEST_AIR_DRAW_MAX_S
	_rigid.set_velocity_now(launch)
	last_kest_wall_kick = {"point": face["point"], "normal": n, "velocity": launch}
	_on_kit_fact("vault_kicked", [face["point"], launch.length()])
	events.jumped.emit(true)


func _kest_steep_face() -> Dictionary:
	var space: PhysicsDirectSpaceState3D = _rigid.get_world_3d().direct_space_state
	var origin := ball_position()
	var reach := Tuning.RADIUS + Augments.FACE_REACH
	var best := {}
	var best_tilt := Augments.FACE_MAX_TILT
	for i in Augments.FACE_RAYS:
		var ang := TAU * float(i) / float(Augments.FACE_RAYS)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, Augments.WORLD_MASK))
		if hit.is_empty():
			continue
		var n: Vector3 = (hit["normal"] as Vector3).normalized()
		var tilt := absf(n.y)
		if tilt < best_tilt:
			best_tilt = tilt
			best = {"point": hit["position"], "normal": n}
	return best
