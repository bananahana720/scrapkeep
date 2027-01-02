extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")

var enabled := {}
var movement_id := ""
var smash_id := ""
var smash_flavour := ""
var abilities = AbilityState.new()
var tree = UpgradeTree.new()
var cloaked := false

var motion: MotionMode = MotionMode.Rolling.new()
var line: LineState = LineState.Idle.new()

# Staging/post-exit caches so external compat setters/readers preserve exact ordering semantics.
var _slam_cache_fall: float = 0.0
var _slam_cache_velocity: Vector3 = Vector3.ZERO
var _plant_cache: MotionMode.Planted = MotionMode.Planted.new()
var _mount_cache: MotionMode.Mounted = MotionMode.Mounted.new()
var _line_anchor: Vector3 = Vector3.ZERO
var _line_normal: Vector3 = Vector3.ZERO
var _line_rope: float = 0.0
var _line_body: Node3D = null
var _line_offset: Vector3 = Vector3.ZERO
var _line_grip: String = ""
var _line_pole_time: float = 0.0
var _line_winching: bool = false
var _line_smash_left: float = 0.0
var _line_smash_floor: float = 0.0
var _line_closing: float = 0.0
var _line_sling_closing: bool = false

var hooked: bool:
	get:
		return line.is_hooked()
	set(value):
		if value:
			if not line.is_hooked():
				if _line_body != null:
					var lb := LineState.LatchedBody.new()
					lb.body = _line_body
					lb.anchor = _line_anchor
					lb.offset = _line_offset
					lb.normal = _line_normal
					lb.rope = _line_rope
					lb.grip = _line_grip
					lb.pole_time = _line_pole_time
					lb.winching = _line_winching
					lb.sling_closing = _line_sling_closing
					line = lb
				else:
					var lw := LineState.LatchedWorld.new()
					lw.anchor = _line_anchor
					lw.normal = _line_normal
					lw.rope = _line_rope
					lw.winching = _line_winching
					line = lw
		else:
			if line.is_hooked():
				_snapshot_line()
			line = LineState.Idle.new()

var anchor: Vector3:
	get:
		if line is LineState.LatchedWorld:
			return (line as LineState.LatchedWorld).anchor
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).anchor
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).anchor
		return _line_anchor
	set(value):
		_line_anchor = value
		if line is LineState.LatchedWorld:
			(line as LineState.LatchedWorld).anchor = value
		elif line is LineState.LatchedBody:
			(line as LineState.LatchedBody).anchor = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).anchor = value

var anchor_normal: Vector3:
	get:
		if line is LineState.LatchedWorld:
			return (line as LineState.LatchedWorld).normal
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).normal
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).normal
		return _line_normal
	set(value):
		_line_normal = value
		if line is LineState.LatchedWorld:
			(line as LineState.LatchedWorld).normal = value
		elif line is LineState.LatchedBody:
			(line as LineState.LatchedBody).normal = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).normal = value

var rope: float:
	get:
		if line is LineState.LatchedWorld:
			return (line as LineState.LatchedWorld).rope
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).rope
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).rope
		return _line_rope
	set(value):
		_line_rope = value
		if line is LineState.LatchedWorld:
			(line as LineState.LatchedWorld).rope = value
		elif line is LineState.LatchedBody:
			(line as LineState.LatchedBody).rope = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).rope = value

var aim := Augments.no_aim()

var on_body: bool:
	get:
		return line.is_on_body()
	set(value):
		if value:
			if line is LineState.LatchedWorld:
				var lw := line as LineState.LatchedWorld
				var lb := LineState.LatchedBody.new()
				lb.body = _line_body
				lb.anchor = lw.anchor
				lb.offset = _line_offset
				lb.normal = lw.normal
				lb.rope = lw.rope
				lb.grip = _line_grip
				lb.pole_time = _line_pole_time
				lb.winching = lw.winching
				lb.sling_closing = _line_sling_closing
				line = lb
		else:
			if line is LineState.LatchedBody or line is LineState.SmashCommitted:
				_snapshot_line()
				var lw := LineState.LatchedWorld.new()
				lw.anchor = _line_anchor
				lw.normal = _line_normal
				lw.rope = _line_rope
				lw.winching = _line_winching
				line = lw

var anchor_body: Node3D:
	get:
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).body
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).body
		return _line_body
	set(value):
		_line_body = value
		if line is LineState.LatchedBody:
			(line as LineState.LatchedBody).body = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).body = value

var anchor_offset: Vector3:
	get:
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).offset
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).offset
		return _line_offset
	set(value):
		_line_offset = value
		if line is LineState.LatchedBody:
			(line as LineState.LatchedBody).offset = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).offset = value

var line_state: int:
	get:
		return line.code()
	set(value):
		if value == Augments.LINE_IDLE:
			if line.is_hooked():
				_snapshot_line()
			line = LineState.Idle.new()
		elif value == Augments.LINE_SMASH:
			if not (line is LineState.SmashCommitted):
				if line.is_hooked():
					_snapshot_line()
				var sc := LineState.SmashCommitted.new()
				sc.body = _line_body
				sc.anchor = _line_anchor
				sc.offset = _line_offset
				sc.normal = _line_normal
				sc.rope = _line_rope
				sc.grip = _line_grip
				sc.pole_time = _line_pole_time
				sc.smash_left = _line_smash_left
				sc.smash_floor = _line_smash_floor
				sc.closing = _line_closing
				sc.winching = _line_winching
				sc.sling_closing = _line_sling_closing
				line = sc
		elif value == Augments.LINE_LATCHED:
			if line is LineState.SmashCommitted:
				_snapshot_line()
				var lb := LineState.LatchedBody.new()
				lb.body = _line_body
				lb.anchor = _line_anchor
				lb.offset = _line_offset
				lb.normal = _line_normal
				lb.rope = _line_rope
				lb.grip = _line_grip
				lb.pole_time = _line_pole_time
				lb.winching = _line_winching
				lb.sling_closing = _line_sling_closing
				line = lb
			elif not line.is_hooked():
				hooked = true

var winching: bool:
	get:
		if line is LineState.LatchedWorld:
			return (line as LineState.LatchedWorld).winching
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).winching
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).winching
		return _line_winching
	set(value):
		_line_winching = value
		if line is LineState.LatchedWorld:
			(line as LineState.LatchedWorld).winching = value
		elif line is LineState.LatchedBody:
			(line as LineState.LatchedBody).winching = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).winching = value

var reel_body: Node3D = null
var reel_left := 0.0
var line_end := ""

var smash_left: float:
	get:
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).smash_left
		return _line_smash_left
	set(value):
		_line_smash_left = value
		if line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).smash_left = value

var smash_floor: float:
	get:
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).smash_floor
		return _line_smash_floor
	set(value):
		_line_smash_floor = value
		if line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).smash_floor = value

var line_closing: float:
	get:
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).closing
		return _line_closing
	set(value):
		_line_closing = value
		if line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).closing = value

var lock_body: Node3D = null
# Where the last look for a target went, what it weighed best, and which half of a crowd it took.
var lock_look := Vector3.ZERO
var lock_best: Array[Dictionary] = []
var lock_half := false
# Where the view last looked for a target and what it found, what the last picture showed of that, and the tick it was drawn after.
var look := Vector3.ZERO
var look_from := Vector3.ZERO
var view_aim := {}
var shown_aim := {}
var shown_tick := 0
# The last target a picture showed, and when. A picture without one leaves it.
var seen_aim := {}
var seen_tick := 0

var grip: String:
	get:
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).grip
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).grip
		return _line_grip
	set(value):
		_line_grip = value
		if line is LineState.LatchedBody:
			(line as LineState.LatchedBody).grip = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).grip = value

var pole_time: float:
	get:
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).pole_time
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).pole_time
		return _line_pole_time
	set(value):
		_line_pole_time = value
		if line is LineState.LatchedBody:
			(line as LineState.LatchedBody).pole_time = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).pole_time = value

var rewind_left := 0.0

var gliding: bool:
	get:
		return motion is MotionMode.Gliding
	set(value):
		if value:
			if not (motion is MotionMode.Gliding):
				_snapshot_motion()
				motion = MotionMode.Gliding.new()
		elif motion is MotionMode.Gliding:
			motion = MotionMode.Rolling.new()

# Set by the place: over open sky every ball has a sail.
var open_sky := false
# Rising air has hold of the ball this tick. An open sail then stays open on the way up.
var in_updraft := false

var slamming: bool:
	get:
		return motion is MotionMode.Slamming
	set(value):
		if value:
			if not (motion is MotionMode.Slamming):
				_snapshot_motion()
				var s := MotionMode.Slamming.new()
				s.fall = _slam_cache_fall
				s.velocity = _slam_cache_velocity
				motion = s
		elif motion is MotionMode.Slamming:
			_snapshot_motion()
			motion = MotionMode.Rolling.new()

var slam_fall: float:
	get:
		if motion is MotionMode.Slamming:
			return (motion as MotionMode.Slamming).fall
		return _slam_cache_fall
	set(value):
		_slam_cache_fall = value
		if motion is MotionMode.Slamming:
			(motion as MotionMode.Slamming).fall = value

var slam_velocity: Vector3:
	get:
		if motion is MotionMode.Slamming:
			return (motion as MotionMode.Slamming).velocity
		return _slam_cache_velocity
	set(value):
		_slam_cache_velocity = value
		if motion is MotionMode.Slamming:
			(motion as MotionMode.Slamming).velocity = value

var slam_landed := 0.0
var slam_flat := 0.0
var brake_from_ground := false

var plant_time: float:
	get:
		if motion is MotionMode.Planted:
			return (motion as MotionMode.Planted).time
		return 0.0
	set(value):
		if value > 0.0:
			if motion is MotionMode.Planted:
				(motion as MotionMode.Planted).time = value
			else:
				_snapshot_motion()
				var p := _copy_plant(_plant_cache)
				p.time = value
				motion = p
			_plant_cache.time = value
		else:
			if motion is MotionMode.Planted:
				_snapshot_plant(motion as MotionMode.Planted)
				motion = MotionMode.Rolling.new()
			_plant_cache.time = 0.0

var plant_total: float:
	get:
		return (motion as MotionMode.Planted).total if motion is MotionMode.Planted else _plant_cache.total
	set(value):
		_plant_cache.total = value
		if motion is MotionMode.Planted:
			(motion as MotionMode.Planted).total = value

var plant_at: Vector3:
	get:
		return (motion as MotionMode.Planted).at if motion is MotionMode.Planted else _plant_cache.at
	set(value):
		_plant_cache.at = value
		if motion is MotionMode.Planted:
			(motion as MotionMode.Planted).at = value

var plant_normal: Vector3:
	get:
		return (motion as MotionMode.Planted).normal if motion is MotionMode.Planted else _plant_cache.normal
	set(value):
		_plant_cache.normal = value
		if motion is MotionMode.Planted:
			(motion as MotionMode.Planted).normal = value

var plant_exit: Vector3:
	get:
		return (motion as MotionMode.Planted).exit_velocity if motion is MotionMode.Planted else _plant_cache.exit_velocity
	set(value):
		_plant_cache.exit_velocity = value
		if motion is MotionMode.Planted:
			(motion as MotionMode.Planted).exit_velocity = value

var mounted: bool:
	get:
		return motion is MotionMode.Mounted
	set(value):
		if value:
			if not (motion is MotionMode.Mounted):
				_snapshot_motion()
				motion = _copy_mount(_mount_cache)
		elif motion is MotionMode.Mounted:
			_snapshot_mount(motion as MotionMode.Mounted)
			motion = MotionMode.Rolling.new()

var mount_point: Vector3:
	get:
		return (motion as MotionMode.Mounted).point if motion is MotionMode.Mounted else _mount_cache.point
	set(value):
		_mount_cache.point = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).point = value

var mount_face: Vector3:
	get:
		return (motion as MotionMode.Mounted).face if motion is MotionMode.Mounted else _mount_cache.face
	set(value):
		_mount_cache.face = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).face = value

var mount_normal: Vector3:
	get:
		return (motion as MotionMode.Mounted).normal if motion is MotionMode.Mounted else _mount_cache.normal
	set(value):
		_mount_cache.normal = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).normal = value

var mount_block := 0.0
var pass_buffer := 0.0

var sling_closing: bool:
	get:
		if line is LineState.LatchedBody:
			return (line as LineState.LatchedBody).sling_closing
		if line is LineState.SmashCommitted:
			return (line as LineState.SmashCommitted).sling_closing
		return _line_sling_closing
	set(value):
		_line_sling_closing = value
		if line is LineState.LatchedBody:
			(line as LineState.LatchedBody).sling_closing = value
		elif line is LineState.SmashCommitted:
			(line as LineState.SmashCommitted).sling_closing = value

var fresh_pole: Node3D
var fresh_left := 0.0
var pass_fresh := false
# The machine a claw leap would reach now, and the one the ball is on its way to.
var leap_aim: Node3D
var leap_body: Node3D
var leap_left := 0.0
var leap_rest := 0.0
var pass_faces: Array[String] = []
var mount_planted := false

var mount_banked: float:
	get:
		return (motion as MotionMode.Mounted).banked if motion is MotionMode.Mounted else _mount_cache.banked
	set(value):
		_mount_cache.banked = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).banked = value

# For rolling off a wall: whether this mount allows it, how long it has lasted, how long a direction key
# has been held on it, the keys down now, those still down from before it, and the way the ball came.
var mount_rolls: bool:
	get:
		return (motion as MotionMode.Mounted).rolls if motion is MotionMode.Mounted else _mount_cache.rolls
	set(value):
		_mount_cache.rolls = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).rolls = value

var mount_age: float:
	get:
		return (motion as MotionMode.Mounted).age if motion is MotionMode.Mounted else _mount_cache.age
	set(value):
		_mount_cache.age = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).age = value

var mount_key_s: float:
	get:
		return (motion as MotionMode.Mounted).key_s if motion is MotionMode.Mounted else _mount_cache.key_s
	set(value):
		_mount_cache.key_s = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).key_s = value

var mount_keys: Vector2:
	get:
		return (motion as MotionMode.Mounted).keys if motion is MotionMode.Mounted else _mount_cache.keys
	set(value):
		_mount_cache.keys = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).keys = value

var mount_key_old: Vector2:
	get:
		return (motion as MotionMode.Mounted).key_old if motion is MotionMode.Mounted else _mount_cache.key_old
	set(value):
		_mount_cache.key_old = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).key_old = value

var mount_along: Vector3:
	get:
		return (motion as MotionMode.Mounted).along if motion is MotionMode.Mounted else _mount_cache.along
	set(value):
		_mount_cache.along = value
		if motion is MotionMode.Mounted:
			(motion as MotionMode.Mounted).along = value

var dismount_fired := false
var dismount_velocity := Vector3.ZERO
var slingshot = AbilityState.Gauge.new(Augments.SLINGSHOT_CHARGE)
var slingshot_aim := {}
# The pack is attacking the hung ball.
var hemmed_in := false

var vault_faces := {}
var last_vault_face := ""
var vault_aim := {}

var mass_on := false
var mass_q := 0.0
var mass_gap := 0.0

var sprinting := false
var sprint_left := 0.0
var sprint_gear := 0
var movement_buffer := 0.0
var harpoon_buffer := 0.0
# A hook thrown at nothing: how long it has been out (below 0 none is), which way from the ball and how far it flies,
# the one target it was thrown at if one was marked, and whether its key is still down.
var empty_age := -1.0
var empty_way := Vector3.ZERO
var empty_reach := 0.0
var empty_mark := {}
var empty_held := false
var slam_buffer := 0.0

var facts: Array = []


func _init() -> void:
	fit(Augments.DEFAULT_MOVEMENT, "")


func is_holding() -> bool:
	return motion.is_holding()


func enter_rolling() -> void:
	_snapshot_motion()
	motion = MotionMode.Rolling.new()


func enter_gliding() -> void:
	if not (motion is MotionMode.Gliding):
		_snapshot_motion()
		motion = MotionMode.Gliding.new()


func enter_slamming(fall: float, velocity: Vector3) -> MotionMode.Slamming:
	_snapshot_motion()
	var s := MotionMode.Slamming.new()
	s.fall = fall
	s.velocity = velocity
	_slam_cache_fall = fall
	_slam_cache_velocity = velocity
	motion = s
	return s


func enter_planted(time: float, at: Vector3, normal: Vector3, exit_velocity: Vector3) -> MotionMode.Planted:
	_snapshot_motion()
	var p := MotionMode.Planted.new()
	p.time = time
	p.total = time
	p.at = at
	p.normal = normal
	p.exit_velocity = exit_velocity
	p.jump_queued = false
	p.boost_queued = false
	_snapshot_plant(p)
	if time > 0.0:
		motion = p
	else:
		motion = MotionMode.Rolling.new()
	return p


func enter_mounted(point: Vector3, face: Vector3, normal: Vector3, banked: float,
		rolls: bool, keys: Vector2, along: Vector3) -> MotionMode.Mounted:
	_snapshot_motion()
	var m := MotionMode.Mounted.new()
	m.point = point
	m.face = face
	m.normal = normal
	m.banked = banked
	m.rolls = rolls
	m.age = 0.0
	m.key_s = 0.0
	m.keys = keys
	m.key_old = keys
	m.along = along
	_snapshot_mount(m)
	motion = m
	return m


func attach_world(p_anchor: Vector3, p_normal: Vector3, p_rope: float) -> LineState.LatchedWorld:
	var lw := LineState.LatchedWorld.new()
	lw.anchor = p_anchor
	lw.normal = p_normal
	lw.rope = p_rope
	lw.winching = _line_winching
	_line_anchor = p_anchor
	_line_normal = p_normal
	_line_rope = p_rope
	_line_body = null
	_line_offset = Vector3.ZERO
	_line_smash_left = 0.0
	line = lw
	return lw


func attach_body(p_body: Node3D, p_anchor: Vector3, p_offset: Vector3, p_normal: Vector3,
		p_rope: float) -> LineState.LatchedBody:
	var lb := LineState.LatchedBody.new()
	lb.body = p_body
	lb.anchor = p_anchor
	lb.offset = p_offset
	lb.normal = p_normal
	lb.rope = p_rope
	lb.grip = _line_grip
	lb.pole_time = _line_pole_time
	lb.winching = _line_winching
	lb.sling_closing = _line_sling_closing
	_line_body = p_body
	_line_anchor = p_anchor
	_line_offset = p_offset
	_line_normal = p_normal
	_line_rope = p_rope
	_line_smash_left = 0.0
	line = lb
	return lb


func commit_line_smash(p_smash_left: float, p_smash_floor: float) -> LineState.SmashCommitted:
	if line.is_hooked():
		_snapshot_line()
	var sc := LineState.SmashCommitted.new()
	sc.body = _line_body
	sc.anchor = _line_anchor
	sc.offset = _line_offset
	sc.normal = _line_normal
	sc.rope = _line_rope
	sc.grip = _line_grip
	sc.pole_time = _line_pole_time
	sc.smash_left = p_smash_left
	sc.smash_floor = p_smash_floor
	sc.closing = _line_closing
	sc.winching = _line_winching
	sc.sling_closing = _line_sling_closing
	_line_smash_left = p_smash_left
	_line_smash_floor = p_smash_floor
	line = sc
	return sc


func _snapshot_motion() -> void:
	if motion is MotionMode.Slamming:
		var s := motion as MotionMode.Slamming
		_slam_cache_fall = s.fall
		_slam_cache_velocity = s.velocity
	elif motion is MotionMode.Planted:
		_snapshot_plant(motion as MotionMode.Planted)
	elif motion is MotionMode.Mounted:
		_snapshot_mount(motion as MotionMode.Mounted)


func _snapshot_plant(p: MotionMode.Planted) -> void:
	_plant_cache.time = p.time
	_plant_cache.total = p.total
	_plant_cache.at = p.at
	_plant_cache.normal = p.normal
	_plant_cache.exit_velocity = p.exit_velocity
	_plant_cache.jump_queued = p.jump_queued
	_plant_cache.boost_queued = p.boost_queued


static func _copy_plant(src: MotionMode.Planted) -> MotionMode.Planted:
	var p := MotionMode.Planted.new()
	p.time = src.time
	p.total = src.total
	p.at = src.at
	p.normal = src.normal
	p.exit_velocity = src.exit_velocity
	p.jump_queued = src.jump_queued
	p.boost_queued = src.boost_queued
	return p


func _snapshot_mount(m: MotionMode.Mounted) -> void:
	_mount_cache.point = m.point
	_mount_cache.face = m.face
	_mount_cache.normal = m.normal
	_mount_cache.rolls = m.rolls
	_mount_cache.age = m.age
	_mount_cache.key_s = m.key_s
	_mount_cache.keys = m.keys
	_mount_cache.key_old = m.key_old
	_mount_cache.along = m.along
	_mount_cache.banked = m.banked


static func _copy_mount(src: MotionMode.Mounted) -> MotionMode.Mounted:
	var m := MotionMode.Mounted.new()
	m.point = src.point
	m.face = src.face
	m.normal = src.normal
	m.rolls = src.rolls
	m.age = src.age
	m.key_s = src.key_s
	m.keys = src.keys
	m.key_old = src.key_old
	m.along = src.along
	m.banked = src.banked
	return m


func _snapshot_line() -> void:
	if line is LineState.LatchedWorld:
		var lw := line as LineState.LatchedWorld
		_line_anchor = lw.anchor
		_line_normal = lw.normal
		_line_rope = lw.rope
		_line_winching = lw.winching
	elif line is LineState.LatchedBody:
		var lb := line as LineState.LatchedBody
		_line_body = lb.body
		_line_anchor = lb.anchor
		_line_offset = lb.offset
		_line_normal = lb.normal
		_line_rope = lb.rope
		_line_grip = lb.grip
		_line_pole_time = lb.pole_time
		_line_winching = lb.winching
		_line_sling_closing = lb.sling_closing
	elif line is LineState.SmashCommitted:
		var sc := line as LineState.SmashCommitted
		_line_body = sc.body
		_line_anchor = sc.anchor
		_line_offset = sc.offset
		_line_normal = sc.normal
		_line_rope = sc.rope
		_line_grip = sc.grip
		_line_pole_time = sc.pole_time
		_line_smash_left = sc.smash_left
		_line_smash_floor = sc.smash_floor
		_line_closing = sc.closing
		_line_winching = sc.winching
		_line_sling_closing = sc.sling_closing


func fit(movement: String, smash: String) -> void:
	movement_id = movement
	smash_id = smash
	smash_flavour = AbilityState.ABILITIES.get(smash, {}).get("flavour", "")
	var keys: Array = AbilityState.ABILITIES.get(movement, {}).get("augments", []) + Augments.SHARED
	keys = keys + [Augments.GRAPPLE]
	for spec in Augments.SPECS:
		set_on(spec["key"], spec["key"] in keys)


# A pole just thrown is what the next hook is for, unless the aim is locked on a machine.
func offer_pole(pole: Node3D) -> void:
	fresh_pole = pole
	fresh_left = Augments.FRESH_POLE_S


func knob(name: String) -> Variant:
	return tree.knob(name)


func on(key: String) -> bool:
	return enabled.get(key, false)


func can_glide() -> bool:
	return on(Augments.GLIDE) or open_sky


# Rising air says this on every tick it carries the ball.
func lifted_by_air() -> void:
	in_updraft = true


# A pilot who brings their own glide to an open sky can also hold the sail on the way up.
func climbs_on_sail() -> bool:
	return open_sky and on(Augments.GLIDE)


func set_on(key: String, value: bool) -> void:
	enabled[key] = value
	if not value:
		_stop(key)


func toggle(key: String) -> bool:
	set_on(key, not on(key))
	return enabled[key]


func tick_timers(delta: float) -> void:
	mount_block = maxf(0.0, mount_block - delta)
	pass_buffer = maxf(0.0, pass_buffer - delta)
	fresh_left = maxf(0.0, fresh_left - delta)
	leap_left = maxf(0.0, leap_left - delta)
	leap_rest = maxf(0.0, leap_rest - delta)
	reel_left = maxf(0.0, reel_left - delta)
	if reel_left <= 0.0:
		reel_body = null
	rewind_left = maxf(0.0, rewind_left - delta)
	mass_gap = maxf(0.0, mass_gap - delta)
	for key in vault_faces.keys():
		vault_faces[key] -= delta
		if vault_faces[key] <= 0.0:
			vault_faces.erase(key)


func refresh_vault() -> void:
	vault_faces.erase(last_vault_face)


func release_holds() -> void:
	if motion is MotionMode.Planted or motion is MotionMode.Mounted:
		enter_rolling()
	mount_planted = false
	dismount_fired = false
	slingshot.cancel()


func drop_line(end := "let_go") -> void:
	if line.is_hooked():
		line_end = end
		_snapshot_line()
	line = LineState.Idle.new()
	_line_body = null
	_line_grip = ""
	_line_pole_time = 0.0
	_line_winching = false
	_line_smash_left = 0.0
	_line_smash_floor = 0.0
	_line_closing = 0.0
	_line_sling_closing = false


func clear_runtime() -> void:
	for spec in Augments.SPECS:
		_stop(spec["key"])
	release_holds()
	slam_landed = 0.0
	brake_from_ground = true
	mount_block = 0.0
	pass_buffer = 0.0
	fresh_left = 0.0
	pass_faces.clear()
	mount_banked = 0.0
	vault_faces.clear()
	reel_body = null
	reel_left = 0.0
	mass_gap = 0.0
	last_vault_face = ""
	vault_aim = {}
	slingshot_aim = {}
	hemmed_in = false
	lock_body = null
	lock_look = Vector3.ZERO
	lock_best = []
	lock_half = false
	view_aim = {}
	shown_aim = {}
	seen_aim = {}
	rewind_left = 0.0
	movement_buffer = 0.0
	forget_press()
	slam_buffer = 0.0
	facts.clear()


# A new picture: what its hook's mark is on, nothing while the rope holds.
func note_picture() -> void:
	shown_aim = {} if line.is_hooked() else view_aim
	shown_tick = Engine.get_physics_frames()
	if line.is_hooked():
		seen_aim = {}
	elif int(shown_aim.get("state", Augments.AIM_NONE)) != Augments.AIM_NONE:
		seen_aim = shown_aim
		seen_tick = shown_tick


# Neither a press that waits nor an empty throw is left.
func forget_press() -> void:
	harpoon_buffer = 0.0
	empty_age = -1.0
	empty_mark = {}


func _stop(key: String) -> void:
	match key:
		Augments.GRAPPLE:
			drop_line("reset")
			aim = Augments.no_aim()
			forget_press()
		Augments.GLIDE:
			if motion is MotionMode.Gliding:
				enter_rolling()
			in_updraft = false
		Augments.SLAM:
			if motion is MotionMode.Slamming or motion is MotionMode.Planted:
				enter_rolling()
			_slam_cache_fall = 0.0
			slam_buffer = 0.0
		Augments.PYLON:
			if motion is MotionMode.Mounted:
				enter_rolling()
			slingshot.cancel()
		Augments.SPRINT:
			sprinting = false
			sprint_left = 0.0
			movement_buffer = 0.0
			abilities.slot(AbilityState.MOVEMENT).active = false
		Augments.VAULT:
			vault_faces.clear()
			vault_aim = {}
