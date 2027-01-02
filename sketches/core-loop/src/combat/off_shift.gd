extends StaticBody3D

# A beaten heavy machine keeps its own body and goes off shift where it went
# down. It never blocks the ball: a bump shoves it away, a hook holds on to it.
# How each people stops is a row here, picked by the world its kind lives in.
const Roster := preload("res://src/combat/roster.gd")
const Palette := preload("res://src/core/palette.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const GroundBlot := preload("res://src/combat/ground_blot.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const MachineShadow := preload("res://src/core/machine_shadow.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const GROUP := Augments.BEATEN_GROUP
const STANDING := 14
const SIGHT_M := 150.0
const NEAR_M := 60.0

# One side gives way: the body goes over by `roll`, away from the road, and by
# `pitch` onto its back, and ends up `bed` metres deep in the ground it lies on.
# struck_over: the blow itself knocks it over, so it turns from the first moment, while it still flies out of the road.
# At speed the ball is past it a quarter of a second later, and what falls after that nobody sees.
# falls: nothing holds it up, so it goes all the way over onto its face or its back.
const MANNERS := {
	"old_job": {"settle_s": 0.5, "roll": 0.42, "pitch": 0.10, "bed": 0.08, "falls": false, "bounce": 0.14, "slide": 1.0, "paint_off": true},
	"toppled": {"settle_s": 0.45, "struck_over": true, "roll": 0.0, "pitch": deg_to_rad(92.0), "bed": 0.08, "falls": true, "bounce": 0.03, "slide": 1.0, "paint_off": true},
	"break": {"settle_s": 0.5, "roll": 0.14, "pitch": 0.32, "bed": 0.12, "falls": false, "bounce": 0.14, "slide": 0.8},
	"grounded": {"settle_s": 0.8, "roll": 0.0, "pitch": deg_to_rad(92.0), "bed": 0.08, "falls": true, "bounce": 0.02, "slide": 1.0},
}
# With its top this far to one side, as a share of its length, it is on its way over.
const TIPPED_FROM := 0.2
# Between these, in degrees, a machine that falls all the way finds the pose it lies in.
const RESTS_FROM := 76
const RESTS_TO := 120
# And it rolls this far to either side, in steps that get finer, until a side of it carries it and not a tip.
const ROLLS_TO := 40
const ROLL_STEPS: Array[int] = [16, 8, 4, 2, 1]
const LEANS: Array[int] = [2, -2, 4, -4, 6, -6, 8, -8]
const LEAN_BY := 2
# Its middle this far from over what it lies on does not show.
const OVER_M := 0.05
# What it lies on reaches at least this far from end to end.
const LIES_ON_M := 1.0
# With its own middle higher over the ground than this it does not lie, it stands on what it carries. Then it rolls on,
# as far as its side and a little over.
const STANDS_M := 1.5
const TIPS_TO := 110
const TIPS_BY := 10
# A metre higher than that costs more than anything else: if it can lie low in no way, it lies as low as it can.
const STANDING_COSTS := 10.0
# A point this near the ground touches it, and a metre more between its ends is worth this much height.
const TOUCH_M := 0.05
const WIDE_WORTH := 0.05
# A metre by which its middle is not over what it lies on costs this much height: it would go on falling.
const TOPPLES := 1.0
const HALF_ROUND := 4
const EDGE_LOOKS := HALF_ROUND * 2
# What goes slack: a bone or a node by its name, whichever body the kind wears.
# Never a tool or what hangs on one: a machine that stays has lost those by then.
# turn: which way it falls and how far at most, about the body's own axes (front
# is -z). at: where a node hangs from, as a share of its own box. tip: how far a
# bone reaches in metres, for one long enough to come down on the ground.
# pin: instead of turn, for a bone that may be turned any way when it is struck: the same, about the axes of what carries it.
const SLACK := {
	"plated_brute": [{"name": "Mandible", "turn": Vector3(-0.55, 0.0, 0.0)}, {"name": "SlamPadLeft", "turn": Vector3(-0.7, 0.0, 0.3)}],
	"boom_tender": [{"name": "Boom", "turn": Vector3(-1.2, 0.0, 0.0), "tip": Vector3(0.0, 0.0, -7.9)}],
	"dispatcher": [{"name": "Look", "turn": Vector3(-0.9, 0.0, 0.0)}],
	"foreman": [{"name": "Look", "turn": Vector3(-0.9, 0.0, 0.0)}],
	"drill_crew": [{"name": "Look", "pin": Vector3(-0.8, 0.0, 0.0)}, {"name": "DrillBit", "turn": Vector3(-0.6, 0.0, 0.0), "at": Vector3(0.5, 0.6, 0.9)}],
	"prop_crew": [{"name": "PropSkidL", "pin": Vector3(-0.25, 0.0, 0.0)}, {"name": "PropSkidR", "pin": Vector3(0.25, 0.0, 0.0)}, {"name": "PropShore", "turn": Vector3(0.0, 0.0, 0.5), "at": Vector3(0.5, 1.0, 0.5)}],
	"pit_jaw": [{"name": "Look", "pin": Vector3(-0.8, 0.0, 0.0)}],
	"anchor_crew": [{"name": "Look", "pin": Vector3(-0.9, 0.0, 0.0)}],
	"ballast_heavy": [{"name": "BallastGate", "pin": Vector3(-0.5, 0.0, 0.0)}, {"name": "BallastBrakes", "turn": Vector3(-0.4, 0.0, 0.0), "at": Vector3(0.5, 1.0, 0.5)}],
	"gap_net": [{"name": "NetArmL", "pin": Vector3(0.0, -0.5, 0.0)}, {"name": "NetArmR", "pin": Vector3(0.0, 0.5, 0.0)}, {"name": "GapNetBatten", "turn": Vector3(0.0, 0.0, 0.9), "at": Vector3(0.0, 0.5, 0.5)}],
}
# What is made to dig in: it goes into the ground and does not hold the body up.
const DIGS_IN := {"anchor_crew": "Flukes"}
const SLACK_FROM_S := 0.32
const SLACK_FOR_S := 2.6
const SLACK_HZ := 1.15
const SLACK_DAMP := 1.9
# What a mesh stands on is found by asking which of its points lies farthest
# down, up, forwards, backwards and to the eight sides below. No mesh is asked for more points than this.
const LOOKS := 9
const POINTS_ASKED := 3000
const POINTS_META := &"off_shift_points"
# What falls flat may lie on any of its tips, so its whole hull is asked for once, and the points it can lie on are kept.
const ALL_ROUND_META := &"off_shift_all_round"
const HULL_META := &"off_shift_hull"
const HULL_LOOK := 8
const HULL_SIDES: Array[float] = [-0.84, -0.4, 0.0, 0.4, 0.84]
# The side that gives way is crushed, so that the other side is not left up in
# the air: the body sinks in as far as its middle was lifted, and no deeper than
# CRUSHED_MOST_M. A wide one goes over less far, so that its middle is lifted no
# more than LIFT_MOST_M, but never so little that it could be taken for upright.
const CRUSHED_MOST_M := 0.6
const LIFT_MOST_M := 0.38
const LEAN_LEAST := 0.28
# It lies on its own points once its last pose is reached, and gets there softly.
const RESEAT_S := 0.15
const BOUNCE_S := 0.24
# Only the nearest few cast a shadow.
const SHADOWS := 4
const SHADOW_LOOK_S := 0.3
# This high up nothing of it darkens the ground under it any more.
const BLOT_GONE_M := 6.0
# The old crew number: how high it stands on the side of the body.
const STENCIL := 0.17
# What comes off a machine that stays: paint plates, dropped tools, rigging.
const SHED := {
	"old_job": {"kit": "Paint", "parts": 3, "size": 0.62},
	"toppled": {"kit": "Paint", "parts": 3, "size": 0.62},
	"break": {"kit": "Tools", "parts": 2, "size": 0.7},
	"grounded": {"kit": "Rigging", "parts": 3, "size": 0.55},
}
# The Fleet's paint has come off after this long, from the blow outwards. The eyes
# and every lamp are dark sooner than that, and what was painted to glow is dull.
const PAINT_OFF_S := 1.0
const EYES_DOWN_S := 0.35
# Struck down in front of a fast ball it keeps up for a moment and goes out of
# the way sideways: by all of its own length on that side, and some room more.
# Then it digs in, so it stands beside the road where it was beaten.
const THROWN := 0.95
const THROWN_MOST := 30.0
const THROWN_UP := 3.4
const THROWN_FROM_M := 9.0
const THROWN_SPENT_M := 5.0
const CLEAR_S := 0.3
const DIG_IN_S := 0.2
const CLEAR_ROOM_M := 1.8
const CLEAR_MOST_M := 13.0
const MANNER_OF := {1: "old_job", 2: "break", 3: "grounded"}

const BUMP_CARRY := 1.12
const BUMP_FROM := 1.5
const FRICTION := 17.0
const FALL := 26.0
const STEP_UP := 1.2
# Ground that drops away no steeper than this is slid down, not fallen off.
const DOWNHILL := 0.9
const LOST_M := 60.0
const WOBBLE := 0.34
const WOBBLE_HZ := 2.6
# After this long one that nobody is near no longer moves.
const REST_S := 7.0
# Once nobody near it is fighting any more it signs off: the lamp goes out.
const QUIET_M := 38.0
const QUIET_LOOK_S := 0.4
const SIGN_OFF_S := 2.0
const SIGN_OFF_FOR_S := 0.9
# Pale, never orange: orange is the ball's.
const LAMP_GLOW := 0.7

var kind := ""
var manner := ""
var radius := 1.0
var half_height := 1.0
var velocity := Vector3.ZERO
var bumps := 0
var _row: Dictionary = {}
var _player
var _report := Callable()
var _art: Node3D
var _tilt := Node3D.new()
var _age := 0.0
# Seconds since it came down.
var _sat := 0.0
var _seat := 0.0
var _floor := 0.0
var _fall := 0.0
# Seconds of the throw that are left, and how hard it brakes after them.
var _thrown := 0.0
var _brake := 0.0
var _rocked := 0.0
var _rock_axis := Vector3.RIGHT
# The way it goes over, its own axes, and the ground under it.
var _over := Vector3.ZERO
var _own := Basis.IDENTITY
var _goes_over := Vector2.ZERO
var _tipped := false
var _normal := Vector3.UP
var _feet := PackedVector3Array()
# The middle of what is drawn, for one that falls flat.
var _middle := Vector3.ZERO
# How far it goes over of what its row says, and what is left of the last correction.
var _share := 1.0
var _lift := 0.0
var _reseat := 0.0
var _reseat_left := 0.0
var _reseat_turn := Vector2.ZERO
var _slack: Array[Dictionary] = []
var _measured := false
var _casts := false
var _blot: MeshInstance3D
var _blot_size := Vector2.ONE
var _blot_off := Vector2.ZERO
var _shadow_look := 0.0
var _touching := false
var _near := true
var _quiet := 0.0
var _look := 0.0
var _signed := 0.0
var _lamp: MeshInstance3D
var _skin: Array[GeometryInstance3D] = []
var _shade := -1.0
var _dim := -1.0
# The body chips by itself.
var _own_number := false


# Only a kind whose row says so stays. Everything else flies apart.
static func manner_of(enemy_kind: String) -> String:
	var row := Roster.row(enemy_kind)
	if not row.get("stays", false):
		return ""
	return String(row.get("manner", MANNER_OF.get(int(row.get("world", 0)), "")))


static func _says(enemy_kind: String, what: String) -> bool:
	var row: Dictionary = MANNERS.get(manner_of(enemy_kind), {})
	return row.has(what)


# The blow itself knocks it over.
static func struck_over(enemy_kind: String) -> bool:
	return _says(enemy_kind, "struck_over")


# Its paint comes off as it lies there.
static func loses_paint(enemy_kind: String) -> bool:
	return _says(enemy_kind, "paint_off")


static func shed(enemy_kind: String) -> Dictionary:
	return SHED[manner_of(enemy_kind)]


static func standing(tree: SceneTree) -> Array[Node]:
	return tree.get_nodes_in_group(GROUP).filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())


static func clear(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		node.queue_free()


# facts: number (-1: a body that does not chip by itself),
# kind, radius, half_height, player, velocity, arrived(kind, at), report(at, velocity, radius)
static func take(art: Node3D, facts: Dictionary) -> Node3D:
	var parent := art.get_parent()
	if parent == null or not art.is_inside_tree():
		return null
	var ball: Vector3 = facts.player.shown_position()
	var held := standing(art.get_tree())
	while held.size() >= STANDING:
		var farthest: Node = held.reduce(func(a: Node3D, b: Node3D) -> Node3D:
			return a if a.global_position.distance_squared_to(ball) >= b.global_position.distance_squared_to(ball) else b)
		held.erase(farthest)
		farthest.queue_free()
	var node = new()
	node.name = "OffShift"
	node.kind = facts.kind
	node.manner = manner_of(facts.kind)
	node._row = MANNERS[node.manner]
	node.radius = facts.radius
	node.half_height = facts.half_height
	node.velocity = facts.velocity * float(node._row.slide)
	node._player = facts.player
	node._report = facts.get("report", Callable())
	node._own_number = int(facts.get("number", -1)) >= 0
	parent.add_child(node)
	node.global_position = art.global_position
	node._settle_in(art)
	node._throw_aside(ball, facts.player.planar_velocity())
	if facts.has("arrived"):
		facts.arrived.call(node.kind, node.global_position)
	return node


func _throw_aside(ball: Vector3, speed: Vector3) -> void:
	var to := (global_position - ball).slide(Vector3.UP)
	# A ball that spent its speed on the blow still wants to go on that way.
	var spent := speed.length() < BUMP_FROM
	if to.length() > (THROWN_SPENT_M if spent else THROWN_FROM_M) or to.dot(speed) < -1.0:
		return
	var way := speed.normalized() if not spent else to.normalized()
	if way == Vector3.ZERO:
		return
	var out := way.cross(Vector3.UP)
	if to.dot(out) < 0.0:
		out = -out
	var need := _room_needed(out) - to.dot(out)
	if not _ray(global_position, global_position + out * need).is_empty():
		var other := _room_needed(-out) + to.dot(out)
		if _ray(global_position, global_position - out * other).is_empty():
			out = -out
			need = other
	_over = out
	velocity = way * minf(speed.length() * THROWN, THROWN_MOST) + out * maxf(0.0, need) / CLEAR_S
	_thrown = CLEAR_S
	_brake = velocity.length() / DIG_IN_S
	_fall = _drop_ahead() - THROWN_UP


# On a slope it goes down with the ground instead of sailing out over it.
func _drop_ahead() -> float:
	var hit := _ray(global_position, global_position + Vector3.DOWN * (half_height + STEP_UP))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.5:
		return 0.0
	return maxf(0.0, velocity.dot(hit.normal) / (hit.normal as Vector3).y)


# How far its middle has to be from the ball's line before nothing of it hangs
# over the ball any more. An arm on the near side counts in full.
func _room_needed(out: Vector3) -> float:
	var reach := radius
	for view in _art.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		var box: AABB = view.global_transform * view.get_aabb()
		for i in 8:
			reach = maxf(reach, (global_position - box.get_endpoint(i)).dot(out))
	return minf(reach + Tuning.RADIUS + CLEAR_ROOM_M, CLEAR_MOST_M)


func _init() -> void:
	collision_layer = Augments.GRAPPLE_HANDLE_MASK
	collision_mask = 0
	add_to_group(GROUP)
	add_to_group(Augments.WORLD_ANCHOR_GROUP)
	add_to_group(Augments.ANCHOR_GROUP)


func _settle_in(art: Node3D) -> void:
	_art = art
	add_child(_tilt)
	_tilt.name = "Tilt"
	_tilt.global_transform = global_transform
	art.reparent(_tilt)
	art.show()
	for view in art.find_children("*", "GeometryInstance3D", true, false):
		view.visibility_range_end = SIGHT_M
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		@warning_ignore("return_value_discarded")
		MachineShadow.turn(view, false)
		_skin.append(view)
		view.set_instance_shader_parameter(&"inst_lamp", -1.0)
		if not _own_number:
			EnemyModelKit.wear(view)
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(half_height, radius) * 2.0
	col.shape = shape
	add_child(col)
	_seat = global_position.y
	_floor = _floor_under(global_position, _seat - half_height)
	var away := Vector3(velocity.x, 0.0, velocity.z)
	_rock_axis = Vector3.UP.cross(away.normalized()) if away.length_squared() > 0.01 else global_basis.x
	_rocked = 0.0
	_own = _facing()
	# Already on its way over, it goes on that way and does not turn to its face or its back first.
	var leaning := (_body().global_basis.y.normalized()).slide(Vector3.UP)
	_tipped = _row.has("struck_over") and leaning.length() > TIPPED_FROM
	if _tipped:
		_own = Basis.looking_at(-leaning)
	_over = _own.x if away.length_squared() < 0.01 else away.normalized().cross(Vector3.UP)
	_go_slack()
	_blot = GroundBlot.under(self)
	_blot_size = Vector2.ONE * radius * 2.6
	if not _own_number:
		_stencil()
	if manner == "break":
		_lamp = _headlamp()
	_mark_blow(away)


# The body itself. What is handed over may be a holder that stayed behind when the body turned in it: by the holder's
# axes it would fall over a corner instead of its face, and lie on one edge.
func _body() -> Node3D:
	var body := _art.find_child("ReactionPivot", true, false) as Node3D
	return body if body != null else _art


func _facing() -> Basis:
	var ahead := -_body().global_basis.z.slide(Vector3.UP)
	return Basis.looking_at(ahead) if _row.falls and ahead.length() > 0.1 else _art.global_basis.orthonormalized()


# How far it stood bent, in degrees, when it was struck: that much more or less it has to go to lie flat.
func _bent() -> int:
	var up := _tilt.global_basis.inverse() * _body().global_basis.y
	return roundi(rad_to_deg(atan2(up.dot(_own.z), up.y)))


# The paint starts to come off where it was struck: on the side it is pushed from.
func _mark_blow(away: Vector3) -> void:
	var from: Vector3 = away.normalized() if away.length_squared() > 0.01 else (global_position - _player.shown_position()).slide(Vector3.UP).normalized()
	var blow: Vector3 = global_position - from * radius
	for view in _skin:
		var across: float = maxf(0.001, view.global_basis.get_scale().x)
		var at := view.to_local(blow)
		view.set_instance_shader_parameter(&"inst_blow", Vector4(at.x, at.y, at.z, 2.0 * maxf(radius, half_height) / across))


# The contract a hooked anchor answers.
func anchor_velocity() -> Vector3:
	return Vector3.ZERO


func anchor_point(_point: Vector3, _from = null) -> Vector3:
	return global_position


func _physics_process(delta: float) -> void:
	_age += delta
	var ball: Vector3 = _player.shown_position()
	var gap := global_position - ball
	_near = gap.length_squared() < NEAR_M * NEAR_M
	_shadow_look -= delta
	if _shadow_look <= 0.0 and (_near or _casts):
		_shadow_look = SHADOW_LOOK_S
		_cast(_near and _nearer_ones(gap.length_squared(), ball) < SHADOWS)
	if _near:
		_feel_ball(gap)
	elif _still():
		return
	if _signed < 1.0:
		_listen(delta)
	_move(delta)
	_thrown = maxf(0.0, _thrown - delta)
	_pose(delta)


# Seconds since it was beaten.
func age() -> float:
	return _age


func _still() -> bool:
	return _age > REST_S and velocity == Vector3.ZERO and _fall == 0.0


func _listen(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = QUIET_LOOK_S
		for enemy in get_tree().get_nodes_in_group("enemy"):
			if enemy.global_position.distance_squared_to(global_position) < QUIET_M * QUIET_M:
				_quiet = 0.0
				return
	_quiet += delta
	if _quiet >= SIGN_OFF_S:
		_signed = minf(1.0, _signed + delta / SIGN_OFF_FOR_S)


func signed_off() -> bool:
	return _signed >= 1.0


# The ball keeps every bit of its speed. The machine is the one that gives way.
func _feel_ball(gap: Vector3) -> void:
	var reach := radius + Tuning.RADIUS
	if absf(gap.y) > half_height + Tuning.RADIUS or Vector2(gap.x, gap.z).length() > reach:
		_touching = false
		return
	var ball: Vector3 = _player.planar_velocity()
	var out := Vector3(gap.x, 0.0, gap.z)
	out = out.normalized() if out.length_squared() > 0.0001 else ball.normalized()
	var along := ball.dot(out)
	# While it is on its way out of the road the blow has said it all.
	if along < BUMP_FROM or _thrown > 0.0:
		return
	_brake = 0.0
	# Step out of the lane rather than being carried down it.
	var side := ball.normalized().cross(Vector3.UP)
	var pass_side := signf(out.dot(side)) if absf(out.dot(side)) > 0.02 else 1.0
	velocity = (out + side * pass_side * 0.45).normalized() * maxf(along * BUMP_CARRY, velocity.length())
	if _touching:
		return
	_touching = true
	bumps += 1
	_rock_axis = Vector3.UP.cross(velocity.normalized())
	_rocked = 0.0
	if _age > float(_row.settle_s) and _report.is_valid():
		_report.call(global_position, velocity, radius)


func _move(delta: float) -> void:
	if velocity == Vector3.ZERO:
		_brake = 0.0
	var step := velocity * delta
	if step != Vector3.ZERO:
		var dir := step.normalized()
		var at := global_position
		var wall := _ray(at, at + dir * (step.length() + radius))
		if not wall.is_empty() and absf((wall.normal as Vector3).y) < 0.6:
			velocity = velocity.bounce(wall.normal) * 0.4
			velocity.y = 0.0
			step = Vector3.ZERO
		global_position += step
		_floor = _floor_under(global_position, _floor)
		if _thrown <= 0.0 and _brake > 0.0:
			velocity = velocity.move_toward(Vector3.ZERO, _brake * delta)
		elif _thrown <= 0.0 and _fall == 0.0 and _floor != -INF:
			velocity = velocity.move_toward(Vector3.ZERO, FRICTION * delta)
	var goal := _floor + half_height
	if _fall < 0.0:
		_fall += FALL * delta
		global_position.y = maxf(goal, global_position.y - _fall * delta)
		return
	if _floor == -INF:
		_fall += FALL * delta
		global_position.y -= _fall * delta
		if global_position.y < _seat - LOST_M:
			queue_free()
		return
	if global_position.y > goal + 0.01 and (_fall > 0.0 or global_position.y - goal > step.length() * DOWNHILL + 0.05):
		_fall += FALL * delta
		global_position.y = maxf(goal, global_position.y - _fall * delta)
		if global_position.y <= goal:
			_fall = 0.0
	else:
		_fall = 0.0
		global_position.y = goal


func fell_on_face() -> bool:
	return _row.falls and _goes_over.y > 0.0


func _pose(delta: float) -> void:
	_rocked += delta
	if _fall == 0.0 or _row.has("struck_over"):
		_sat += delta
	if not _measured and _sat > 0.0 and _age >= SLACK_FROM_S:
		_measured = true
		_measure_slack()
		_measure_blot()
	_reseat_left = maxf(0.0, _reseat_left - delta)
	_lie(_gone_over(), delta)
	_swing_slack()
	_darken_ground()
	if _lamp != null:
		_burn_lamp()
	_wear()


# How far it has gone over: it falls faster and faster, and bounces once.
func _gone_over() -> float:
	var settle := minf(1.0, _sat / float(_row.settle_s))
	if MotionPrefs.reduced_motion or (_row.has("struck_over") and settle < 1.0):
		return settle
	return settle * settle - float(_row.bounce) * sin(PI * clampf((_sat - float(_row.settle_s)) / BOUNCE_S, 0.0, 1.0))


# Lays the body on the ground as far as it has gone over, with nothing under it.
func _lie(gone: float, delta := 0.0) -> void:
	if _goes_over == Vector2.ZERO:
		_goes_over = _both_ways()
		_weigh()
	var rock := WOBBLE * exp(-_rocked * 3.4) * cos(TAU * WOBBLE_HZ * _rocked) if delta > 0.0 and not MotionPrefs.reduced_motion else 0.0
	# What lies flat has nothing to rock on until the ball pushes it: it goes down in one move.
	if _row.falls and bumps == 0:
		rock *= 1.0 - clampf(gone, 0.0, 1.0)
	var ground := Vector3.UP.lerp(_normal, clampf(gone, 0.0, 1.0)).normalized()
	_tilt.basis = Basis(Quaternion(Vector3.UP, ground)) * Basis(_rock_axis, rock) * _gives_way(gone)
	if _feet.is_empty():
		return
	var low := _lowest(_tilt.basis, ground) / ground.y + float(_row.bed) + minf(_lift, CRUSHED_MOST_M)
	_tilt.position.y = -low * clampf(gone * 2.0, 0.0, 1.0) + _reseat * _reseat_left / RESEAT_S


func _gives_way(gone: float) -> Basis:
	var turn := (_goes_over + _reseat_turn * _reseat_left / RESEAT_S) * _share * gone
	# On its face or its back its length lies along its own z: it rolls about that.
	return Basis(_own.z if _row.falls else Vector3.UP.cross(_over).normalized(), turn.x) * Basis(_own.x, turn.y)


# How low the body reaches over the ground it lies on, while it is held at its own height.
func _lowest(turned: Basis, ground: Vector3) -> float:
	var low := INF
	for foot in _feet:
		low = minf(low, ground.dot(turned * foot + Vector3.UP * half_height))
	return low


# Lying on its edge it would lift its middle off the ground: a wide body more than a narrow one.
func _weigh() -> void:
	_share = 1.0
	_lift = 0.0
	if _row.falls or _feet.is_empty():
		return
	var flat := _lowest(Basis.IDENTITY, Vector3.UP)
	var lift := maxf(0.0, flat - _lowest(_gives_way(1.0), Vector3.UP))
	var lean := Quaternion(_gives_way(1.0)).get_angle()
	_share = minf(1.0, maxf(LIFT_MOST_M / maxf(lift, 0.001), LEAN_LEAST / maxf(lean, 0.001)))
	_lift = maxf(0.0, flat - _lowest(_gives_way(1.0), Vector3.UP))


# Fallen flat it would balance on one tip: it goes on, or stops short, until its middle is as low as it gets and it
# lies on two. Of two such poses it takes the one with its ends farther apart. Then it rolls off that edge onto a side.
func _comes_to_rest(turn: Vector2) -> Vector2:
	if _feet.is_empty():
		return turn
	var side := signf(turn.y)
	var bent := _bent() * int(side)
	var least := Vector2i(-ROLLS_TO, RESTS_FROM - bent)
	var farthest := Vector2i(ROLLS_TO, RESTS_TO - bent)
	var best := Vector2i(0, least.y)
	var most := -INF
	for degree in range(least.y, farthest.y + 1):
		var firm := _firm(Vector2i(0, degree), side)
		if firm > most:
			most = firm
			best = Vector2i(0, degree)
	best = _firmest_near(best, side, least, farthest)
	if _topples(best, side) > OVER_M:
		best = _leaning(best, side, least, farthest)
	if _stands(best, side) > STANDS_M:
		least.x = -TIPS_TO
		farthest.x = TIPS_TO
		most = -INF
		for roll in range(-TIPS_TO, TIPS_TO + 1, TIPS_BY):
			# Once it has begun to tip to one side it does not change its mind.
			if absf(turn.x) > deg_to_rad(ROLLS_TO) and signf(turn.x) * roll < 0.0:
				continue
			for degree in range(least.y, farthest.y + 1, TIPS_BY):
				var firm := _firm(Vector2i(roll, degree), side)
				if firm > most:
					most = firm
					best = Vector2i(roll, degree)
		best = _firmest_near(best, side, least, farthest)
	return Vector2(deg_to_rad(best.x), deg_to_rad(best.y) * side)


# Struck in the middle of a step it may have one corner shorter than the others. Then it lies on both its ends only with
# a little roll, and the search from its straight poses stops before that.
func _leaning(best: Vector2i, side: float, least: Vector2i, farthest: Vector2i) -> Vector2i:
	var most := _firm(best, side)
	for roll in LEANS:
		for degree in range(least.y, farthest.y + 1, LEAN_BY):
			var at := Vector2i(roll, degree)
			var firm := _firm(at, side)
			if firm > most:
				most = firm
				best = at
		if _topples(best, side) <= OVER_M:
			break
	return _firmest_near(best, side, least, farthest)


func _firmest_near(best: Vector2i, side: float, least: Vector2i, farthest: Vector2i) -> Vector2i:
	var most := _firm(best, side)
	for step in ROLL_STEPS:
		var from := best
		for way: Vector2i in [Vector2i(step, 0), Vector2i(-step, 0), Vector2i(0, step), Vector2i(0, -step),
				Vector2i(step, step), Vector2i(-step, step), Vector2i(step, -step), Vector2i(-step, -step)]:
			var at := (from + way).clamp(least, farthest)
			var firm := _firm(at, side)
			if firm > most:
				most = firm
				best = at
	return best


func _turned(degrees: Vector2i, side: float) -> Basis:
	return Basis(_own.z, deg_to_rad(degrees.x)) * Basis(_own.x, deg_to_rad(degrees.y) * side)


# How high its own middle is over the ground when it lies like that.
func _stands(degrees: Vector2i, side: float) -> float:
	return half_height - _lowest(_turned(degrees, side), Vector3.UP)


# How well it lies, rolled and pitched by so many degrees: its middle low and over what touches the ground, its ends far
# apart.
func _firm(degrees: Vector2i, side: float) -> float:
	var turned := _turned(degrees, side)
	var low := _lowest(turned, Vector3.UP)
	var down := _on_ground(turned, low)
	var ends := Vector2(INF, -INF)
	for at in down:
		var along := at.dot(_own.z)
		ends = Vector2(minf(ends.x, along), maxf(ends.y, along))
	return low - (turned * _middle).y - STANDING_COSTS * maxf(0.0, _stands(degrees, side) - STANDS_M) + WIDE_WORTH * minf(ends.y - ends.x, radius * 2.0) - TOPPLES * _over_the_edge(_plumb(turned * _middle, low - half_height), down)


# How far it is from lying safely like that: see _over_the_edge.
func _topples(degrees: Vector2i, side: float) -> float:
	var turned := _turned(degrees, side)
	var low := _lowest(turned, Vector3.UP)
	return _over_the_edge(_plumb(turned * _middle, low - half_height), _on_ground(turned, low))


func _on_ground(turned: Basis, low: float) -> PackedVector3Array:
	var down := PackedVector3Array()
	for foot in _feet:
		var at := turned * foot
		if at.y + half_height < low + TOUCH_M:
			down.append(at)
	return down


# Where a weight at the middle hangs straight down to the slope: on the side of the valley. Up is away from the slope here.
func _plumb(middle: Vector3, low: float) -> Vector3:
	var down := Quaternion(Vector3.UP, _normal).inverse() * Vector3.DOWN
	return middle + down * ((middle.y - low) / maxf(-down.y, 0.1))


# How far the middle is, seen from above, from being over what touches the ground, and how much is missing until that
# reaches far enough to lie on: over one corner it would not stay.
static func _over_the_edge(middle: Vector3, down: PackedVector3Array) -> float:
	var most := 0.0
	var wide := 0.0
	var reaches := PackedFloat32Array()
	for look in EDGE_LOOKS:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * look / EDGE_LOOKS)
		var reach := -INF
		for at in down:
			reach = maxf(reach, way.dot(at))
		most = maxf(most, way.dot(middle) - reach)
		var _full := reaches.append(reach)
		# The look the other way was four looks ago.
		if look >= HALF_ROUND:
			wide = maxf(wide, reach + reaches[look - HALF_ROUND])
	return most + maxf(0.0, LIES_ON_M - wide)


# How far it leans once it is down, in radians, on level ground.
func rests_at() -> float:
	return Vector3.UP.angle_to(_gives_way(1.0) * Vector3.UP) if _row.falls else Quaternion(_gives_way(1.0)).get_angle()


# Struck on its flank it would roll one way and pitch back the other: then the
# smaller of the two gives in, and it goes all the way over.
func _both_ways() -> Vector2:
	if _row.falls:
		# Away from the blow: forwards if it was struck from behind.
		return _comes_to_rest(Vector2(0.0, float(_row.pitch) * (1.0 if _tipped or _rock_axis.cross(Vector3.UP).dot(_own.z) > 0.0 else -1.0)))
	var ways := Vector2(_row.roll, _row.pitch)
	if Vector3.UP.cross(_over).dot(_own.x) < 0.0:
		ways[ways.min_axis_index()] *= -1.0
	return ways


# What the body stands on, in the space of the tilt: the outermost points of
# what is really drawn, bone by bone. only: the bones asked for, or all but these.
func _reach_of(view: GeometryInstance3D, bones: Array[int] = [], but := true) -> PackedVector3Array:
	var out := PackedVector3Array()
	var into := _tilt.global_transform.affine_inverse() * view.global_transform
	if view is MultiMeshInstance3D:
		var many: MultiMesh = view.multimesh
		if many != null and many.mesh != null:
			var outer: PackedVector3Array = _hull(many.mesh) if _row.falls else _outermost(many.mesh).get(-1, PackedVector3Array())
			for i in many.instance_count if many.visible_instance_count < 0 else many.visible_instance_count:
				# An assembly knows its own poses, also where nothing is drawn.
				var at: Transform3D = view.pose(i) if view.has_method(&"pose") else many.get_instance_transform(i)
				if at.basis.x.length_squared() > 0.0001:
					out.append_array(into * at * outer)
		return out
	# Lines drawn anew every frame are not a body.
	if not view is MeshInstance3D or view.mesh == null or view.mesh is ImmediateMesh:
		return out
	var rig := view.get_node_or_null(view.skeleton) as Skeleton3D if not view.skeleton.is_empty() else null
	if _row.falls and rig == null:
		return into * _hull(view.mesh) if but else out
	var points := _outermost(view.mesh, _row.falls)
	if rig != null:
		into = _tilt.global_transform.affine_inverse() * rig.global_transform
	for bind: int in points:
		if bind < 0 or rig == null or view.skin == null:
			if but:
				out.append_array(into * (points[bind] as PackedVector3Array))
			continue
		var bone: int = view.skin.get_bind_bone(bind)
		if bone < 0:
			bone = rig.find_bone(view.skin.get_bind_name(bind))
		var pose := rig.get_bone_global_pose(bone) if bone >= 0 else Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		# A part that has come off is still in the mesh, shrunk to nothing.
		if _hangs_from(rig, bone, bones) != but and pose.basis.x.length_squared() > 0.0001:
			out.append_array(into * pose * view.skin.get_bind_pose(bind) * (points[bind] as PackedVector3Array))
	return out


# The outermost points of a mesh as its joints hold it now, in its own space.
static func bent_points(view: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var rig := view.get_node_or_null(view.skeleton) as Skeleton3D
	var points := _outermost(view.mesh, true)
	for bind: int in points:
		var bone := -1
		if rig != null and bind >= 0:
			bone = view.skin.get_bind_bone(bind)
			if bone < 0:
				bone = rig.find_bone(view.skin.get_bind_name(bind))
		var pose := rig.get_bone_global_pose(bone) * view.skin.get_bind_pose(bind) if bone >= 0 else Transform3D.IDENTITY
		var held: PackedVector3Array = points[bind]
		out.append_array(pose * held)
	return out


static func _hangs_from(rig: Skeleton3D, bone: int, bones: Array[int]) -> bool:
	while bone >= 0:
		if bone in bones:
			return true
		bone = rig.get_bone_parent(bone)
	return false


# Reads the points of everything a body wears before anybody beats it, so that no blow waits for it.
static func learn(body: Node3D) -> void:
	var falls: bool = MANNERS[manner_of(body.kind)].falls
	for view in body.find_children("*", "GeometryInstance3D", true, false):
		if view is MeshInstance3D and view.mesh != null and not view.mesh is ImmediateMesh:
			if falls and view.skeleton.is_empty():
				_hull(view.mesh)
			else:
				_outermost(view.mesh, falls)
		elif view is MultiMeshInstance3D and view.multimesh != null and view.multimesh.mesh != null:
			if falls:
				_hull(view.multimesh.mesh)
			else:
				_outermost(view.multimesh.mesh)


# What comes with a wreck that stays, whoever it was.
static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = [_lamp_view(), _lamp_view(), GroundBlot.view()]
	(out[1] as MeshInstance3D).material_override = _burnt_out()
	return out


# The body of such a wreck is not taken apart: each of its parts goes on in the worn paint.
static func warm_body(body: Node3D) -> void:
	for view: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		var worn: GeometryInstance3D
		if view is MultiMeshInstance3D and view.multimesh != null:
			worn = MultiMeshInstance3D.new()
			worn.multimesh = view.multimesh
		elif view is MeshInstance3D and view.mesh != null and not view.mesh is ImmediateMesh:
			worn = MeshInstance3D.new()
			worn.mesh = view.mesh
			worn.skin = view.skin
			for i in view.mesh.get_surface_count():
				worn.set_surface_override_material(i, view.get_surface_override_material(i))
		else:
			continue
		worn.name = view.name + "Worn"
		worn.transform = view.transform
		worn.material_override = view.material_override
		worn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.get_parent().add_child(worn)
		if worn is MeshInstance3D:
			worn.skeleton = view.skeleton
		EnemyModelKit.wear(worn)


static func _hull(mesh: Mesh) -> PackedVector3Array:
	if not mesh.has_meta(HULL_META):
		var shape := mesh.create_convex_shape(true, false)
		mesh.set_meta(HULL_META, shape.points if shape != null else PackedVector3Array())
	return mesh.get_meta(HULL_META)


# Of all points only those that can come to lie lowest while it falls, on its face or on its back.
func _can_touch(points: PackedVector3Array) -> PackedVector3Array:
	var kept := {}
	for degree in range(0, RESTS_TO + absi(_bent()) + HULL_LOOK + 1, HULL_LOOK):
		for side: float in [-1.0, 1.0]:
			for lean in HULL_SIDES:
				var way := (Basis(_own.x, side * deg_to_rad(degree)).inverse() * Vector3.UP + _own.x * lean).normalized()
				var lowest := INF
				var at := Vector3.ZERO
				for point in points:
					var high := way.dot(point)
					if high < lowest:
						lowest = high
						at = point
				kept[at] = true
	return PackedVector3Array(kept.keys())


# The outermost points of a mesh for each of its binds, or for -1 if it has no bones. Kept on the mesh. all_round: to
# every side and from every point, for one that may lie on any of them.
static func _outermost(mesh: Mesh, all_round := false) -> Dictionary:
	var kept := ALL_ROUND_META if all_round else POINTS_META
	if mesh.has_meta(kept):
		return mesh.get_meta(kept)
	var ways := PackedVector3Array([Vector3.DOWN, Vector3.UP, Vector3.FORWARD, Vector3.BACK])
	for i in LOOKS - 1:
		ways.append(Vector3(cos(TAU * i / (LOOKS - 1)), -1.0, sin(TAU * i / (LOOKS - 1))))
		if all_round:
			ways.append(Vector3(cos(TAU * i / (LOOKS - 1)), 0.0, sin(TAU * i / (LOOKS - 1))))
			ways.append(Vector3(cos(TAU * i / (LOOKS - 1)), 1.0, sin(TAU * i / (LOOKS - 1))))
	var out := {}
	var best := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if not binds.is_empty() else PackedFloat32Array()
		var per := binds.size() / maxi(points.size(), 1)
		for i in range(0, points.size(), 1 if all_round else maxi(1, ceili(float(points.size()) / POINTS_ASKED))):
			var bind := -1
			var most := 0.0
			for slot in range(i * per, i * per + per):
				if weights[slot] > most:
					most = weights[slot]
					bind = binds[slot]
			var point := points[i]
			if not out.has(bind):
				var first := PackedVector3Array()
				first.resize(ways.size())
				first.fill(point)
				var far := PackedFloat32Array()
				far.resize(ways.size())
				far.fill(-INF)
				out[bind] = first
				best[bind] = far
			for way in ways.size():
				var reach := point.dot(ways[way])
				if reach > best[bind][way]:
					best[bind][way] = reach
					out[bind][way] = point
	mesh.set_meta(kept, out)
	return out


# Finds what goes slack, and what of the body is left to lie on.
func _go_slack() -> void:
	for row: Dictionary in SLACK.get(kind, []):
		var found := _find_slack(row)
		if found.is_empty():
			continue
		var turn: Vector3 = _own * (row.turn as Vector3) if row.has("turn") else _about_its_pin(found, row.pin)
		found.most = turn.length()
		found.axis = turn.normalized()
		found.angle = 0.0
		found.pinned = row.has("pin")
		_slack.append(found)
	_find_feet()


# The points of the body itself, without what only hangs from it. What falls flat may come down on that too,
# but not on what swings on a pin: that would swing away from under it.
func _find_feet() -> void:
	_feet.clear()
	for view in _skin:
		if view.is_visible_in_tree() and view.name != DIGS_IN.get(kind, "") and (_row.falls or not _slack.any(func(part: Dictionary) -> bool: return part.has("node") and (part.node == view or part.node.is_ancestor_of(view)))):
			var rig: Skeleton3D = view.get_node_or_null(view.skeleton) as Skeleton3D if view is MeshInstance3D and not view.skeleton.is_empty() else null
			var hanging: Array[int] = []
			for part in _slack:
				if part.has("rig") and part.rig == rig and (part.pinned or not _row.falls):
					hanging.append(part.bone)
			_feet.append_array(_reach_of(view, hanging))
	if _row.falls and not _feet.is_empty():
		var box := AABB(_feet[0], Vector3.ZERO)
		for foot in _feet:
			box = box.expand(foot)
		_middle = box.get_center()
		_feet = _can_touch(_feet)


func _find_slack(row: Dictionary) -> Dictionary:
	for rig: Skeleton3D in _art.find_children("*", "Skeleton3D", true, false):
		var bone := rig.find_bone(row.name)
		if bone >= 0:
			return {"rig": rig, "bone": bone, "tip": row.get("tip")}
	var node := _art.find_child(row.name, true, false) as Node3D
	return {"node": node, "tip": row.get("tip"), "at": row.get("at")} if node != null else {}


# What a bone hangs from may itself be turned: its pin lies in that, wherever it points now.
func _about_its_pin(part: Dictionary, pin: Vector3) -> Vector3:
	if not part.has("rig"):
		return _own * pin
	var rig: Skeleton3D = part.rig
	var over := rig.get_bone_parent(part.bone)
	var into := (_tilt.global_transform.affine_inverse() * rig.global_transform).basis.orthonormalized()
	return into * (rig.get_bone_global_pose(over).basis.orthonormalized() if over >= 0 else Basis.IDENTITY) * pin


func _still_on(part: Dictionary) -> bool:
	return is_instance_valid(part.rig if part.has("rig") else part.node)


# Once, when it is down: how far each slack part can fall before it lies on the ground.
func _measure_slack() -> void:
	# A plate or a tool may have been taken off it since it was struck.
	_skin.assign(_skin.filter(is_instance_valid))
	_slack.assign(_slack.filter(_still_on))
	# Its last pose is not the one it was struck in.
	var gone := _gone_over()
	_lie(gone)
	var was := _tilt.position.y
	_find_feet()
	_weigh()
	_lie(gone)
	_reseat = was - _tilt.position.y
	if _row.falls:
		_reseat_turn = _goes_over
		_goes_over = _comes_to_rest(_goes_over)
		_reseat_turn -= _goes_over
	_lie(1.0)
	_reseat_left = RESEAT_S
	for part in _slack:
		var frame := _tilt.global_transform.affine_inverse()
		var ends := PackedVector3Array()
		var pivot: Vector3
		if part.has("rig"):
			var rig: Skeleton3D = part.rig
			part.rest = rig.get_bone_global_pose(part.bone)
			part.into = frame * rig.global_transform
			pivot = part.into * (part.rest as Transform3D).origin
			var hanging: Array[int] = [part.bone]
			for view in _skin:
				if view is MeshInstance3D and view.is_visible_in_tree() and not view.skeleton.is_empty() and view.get_node_or_null(view.skeleton) == rig:
					ends.append_array(_reach_of(view, hanging, false))
		else:
			var node: Node3D = part.node
			part.rest = node.transform
			part.into = frame * (node.get_parent() as Node3D).global_transform
			pivot = frame * node.global_position
			if part.at != null and node is MeshInstance3D:
				var box: AABB = node.get_aabb()
				pivot = frame * node.global_transform * (box.position + box.size * (part.at as Vector3))
			for view in _skin:
				if view == node or node.is_ancestor_of(view):
					ends.append_array(_reach_of(view))
		if ends.is_empty() and part.tip != null:
			ends = PackedVector3Array([pivot + _own * (part.tip as Vector3)])
		part.pivot = pivot
		part.grounded = false
		var goal: float = part.most
		if not ends.is_empty():
			# The body may have gone down on top of it: then it is lifted off the ground.
			goal = -0.5 * part.most
			if _row.falls:
				goal = _folds(part, pivot, ends)
			for step in range(-11, 25) if not _row.falls else []:
				var angle: float = part.most * step / 24.0
				var turn := Basis(part.axis, angle)
				var low := INF
				for end in ends:
					low = minf(low, _normal.dot(_tilt.basis * (pivot + turn * (end - pivot)) + _tilt.position + Vector3.UP * half_height))
				if low < 0.0:
					part.grounded = true
					break
				goal = angle
		part.goal = goal


# Under a body that lies on its face or back a part may have to fold either way. It hangs as far as the ground lets it,
# and where it is under the body whatever it does, it goes where it is least in the ground.
func _folds(part: Dictionary, pivot: Vector3, ends: PackedVector3Array) -> float:
	var goal := 0.0
	var least := -INF
	for step in range(-24, 25):
		var angle: float = part.most * step / 24.0
		var turn := Basis(part.axis, angle)
		var low := INF
		for end in ends:
			low = minf(low, _normal.dot(_tilt.basis * (pivot + turn * (end - pivot)) + _tilt.position + Vector3.UP * half_height))
		low = minf(low, -float(_row.bed))
		if low >= least:
			least = low
			goal = angle
	part.grounded = least < 0.0
	return goal


# It drops, swings like something hanging by one bolt, and comes to rest. What
# lands on the ground bounces off it instead.
func _swing_slack() -> void:
	if not _measured:
		return
	var t := _age - SLACK_FROM_S
	for part in _slack:
		if part.get("still", false) or not _still_on(part):
			continue
		var beat := exp(-SLACK_DAMP * t) * cos(TAU * SLACK_HZ * t)
		var angle: float = part.goal * (1.0 - (absf(beat) if part.grounded else beat))
		if t >= SLACK_FOR_S or MotionPrefs.reduced_motion:
			angle = part.goal
			part.still = true
		var hinge := Transform3D(Basis(part.axis, angle), Vector3.ZERO)
		hinge.origin = part.pivot - hinge.basis * part.pivot
		var into: Transform3D = part.into
		var put: Transform3D = into.affine_inverse() * hinge * into * (part.rest as Transform3D)
		if part.has("node"):
			part.node.transform = put
			continue
		var rig: Skeleton3D = part.rig
		var parent := rig.get_bone_parent(part.bone)
		var over := rig.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		rig.set_bone_pose_rotation(part.bone, (over.basis.inverse() * put.basis).orthonormalized().get_rotation_quaternion())


# What hangs from it: a node or the bone of a rig, how far it will have fallen (goal) and whether it has (still).
func slack() -> Array[Dictionary]:
	return _slack


# How wide the body lies, once it is down.
func _measure_blot() -> void:
	var span := Rect2()
	for i in _feet.size():
		var foot := _tilt.basis * _feet[i]
		span = Rect2(Vector2(foot.x, foot.z), Vector2.ZERO) if i == 0 else span.expand(Vector2(foot.x, foot.z))
	if span.has_area():
		_blot_size = span.size * 1.12
		_blot_off = span.get_center()


func _darken_ground() -> void:
	if _floor == -INF:
		_blot.hide()
		return
	var share := clampf(_gone_over(), 0.0, 1.0)
	var off := _blot_off * share
	var at := Vector3(global_position.x + off.x, _floor - (_normal.x * off.x + _normal.z * off.y) / _normal.y, global_position.z + off.y)
	GroundBlot.lay(_blot, at, _normal, _blot_size, 0.0, (global_position.y - half_height - _floor) / BLOT_GONE_M)


func _nearer_ones(mine: float, ball: Vector3) -> int:
	var nearer := 0
	for other: Node3D in get_tree().get_nodes_in_group(GROUP):
		if other != self and other.global_position.distance_squared_to(ball) < mine:
			nearer += 1
	return nearer


func _cast(on: bool) -> void:
	if on == _casts:
		return
	_casts = on
	for view in _skin:
		if is_instance_valid(view) and not MachineShadow.turn(view, on) and not view.get_meta("no_shadow", false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# The old crew number comes out from under the paint on both sides of the biggest
# part of it: which side of the mesh that is depends on how the mesh was built.
func _stencil() -> void:
	var best: MeshInstance3D
	var most := 0.0
	for view in _skin:
		var box := view.get_aabb()
		if view is MeshInstance3D and view.is_visible_in_tree() and box.get_volume() > most:
			most = box.get_volume()
			best = view
	if best == null:
		return
	var turned := best.global_basis.orthonormalized().inverse()
	var side := _nearest_axis(turned * _own.x)
	var up := _nearest_axis(turned * Vector3.UP)
	var box := best.get_aabb()
	var middle := box.get_center()
	EnemyModelKit.stencil(best, middle, STENCIL * box.size[up.abs().max_axis_index()], side, up, absi(hash(str(global_position.snappedf(1.0)))) % 90 + 10)


static func _nearest_axis(way: Vector3) -> Vector3:
	var axis := way.abs().max_axis_index()
	var out := Vector3.ZERO
	out[axis] = signf(way[axis])
	return out


func _wear() -> void:
	var bare := minf(1.0, _age / PAINT_OFF_S) if _row.has("paint_off") else 0.0
	var dim := minf(1.0, _age / EYES_DOWN_S)
	if bare == _shade and is_equal_approx(dim, _dim):
		return
	_shade = bare
	_dim = dim
	for view in _skin:
		if is_instance_valid(view):
			view.set_instance_shader_parameter(&"inst_bare", bare)
			view.set_instance_shader_parameter(&"inst_dim", dim)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Augments.WORLD_MASK))


func _floor_under(at: Vector3, last: float) -> float:
	var top := maxf(at.y, last + STEP_UP) if last != -INF else at.y
	var hit := _ray(Vector3(at.x, top, at.z), Vector3(at.x, top - 40.0, at.z))
	if hit.is_empty():
		return -INF
	if (hit.normal as Vector3).y > 0.6:
		_normal = hit.normal
	return (hit.position as Vector3).y


static func _lamp_view() -> MeshInstance3D:
	var lamp := MeshInstance3D.new()
	lamp.name = "BreakLamp"
	var bulb := SphereMesh.new()
	bulb.radius = 0.15
	bulb.height = 0.30
	bulb.radial_segments = 12
	bulb.rings = 6
	lamp.mesh = bulb
	lamp.material_override = Palette.solid(Palette.LEDGER_CREAM, LAMP_GLOW).duplicate()
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lamp


func _headlamp() -> MeshInstance3D:
	var lamp := _lamp_view()
	_tilt.add_child(lamp)
	# On the highest thing it has.
	lamp.position = Vector3(0.0, half_height * 0.9, 0.0)
	var top := -INF
	for point in _feet:
		if point.y > top:
			top = point.y
			lamp.position = point
	return lamp


static func _burnt_out() -> Material:
	return Palette.solid(Palette.CHARCOAL, 0.0)


func _burn_lamp() -> void:
	var left := 1.0 - _signed
	FlashGuard.set_emission(_lamp.material_override as StandardMaterial3D, 0.0, LAMP_GLOW * left)
	if left <= 0.0:
		_lamp.material_override = _burnt_out()
		_lamp = null
