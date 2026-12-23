extends StaticBody3D

# A beaten heavy machine keeps its own body and goes off shift where it went
# down. It never blocks the ball: a bump shoves it away, a hook holds on to it.
# How each people stops is a row here, picked by the world its kind lives in.
const Roster := preload("res://src/combat/roster.gd")
const Palette := preload("res://src/core/palette.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Augments := preload("res://src/movement/augments.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const GROUP := "off_shift"
const STANDING := 14
const SIGHT_M := 150.0
const NEAR_M := 60.0

# sink: how far the body settles, as a share of its height. rise: metres it
# floats up. drift: metres the wind carries it before it hangs still.
const MANNERS := {
	"old_job": {"settle_s": 0.34, "sink": 0.0, "lean": 0.0, "rise": 0.0, "drift": 0.0, "slide": 1.0},
	"break": {"settle_s": 0.40, "sink": 0.36, "lean": 0.30, "rise": 0.0, "drift": 0.0, "slide": 0.8},
	"adrift": {"settle_s": 0.55, "sink": 0.0, "lean": 0.20, "rise": 3.4, "drift": 9.0, "slide": 1.0},
}
# What comes off a machine that stays: paint plates, dropped tools, rigging.
const SHED := {
	"old_job": {"kit": "Paint", "parts": 3, "size": 0.62},
	"break": {"kit": "Tools", "parts": 2, "size": 0.7},
	"adrift": {"kit": "Rigging", "parts": 3, "size": 0.55},
}
# The Fleet's paint is off after this long. The angry light in the eyes goes down
# with it, and out altogether when the machine signs off.
const PAINT_OFF_S := 0.35
const CALM := {"old_job": 0.7, "break": 0.5, "adrift": 0.6}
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
const MANNER_OF := {1: "old_job", 2: "break", 3: "adrift"}

const BUMP_CARRY := 1.12
const BUMP_FROM := 1.5
const FRICTION := 17.0
const AIR_FRICTION := 5.0
const FALL := 26.0
const STEP_UP := 1.2
const LOST_M := 60.0
const WOBBLE := 0.34
const WOBBLE_HZ := 2.6
const DRIFT_S := 7.0
const BOB_M := 0.3
const BOB_S := 4.2
# Once nobody near it is fighting any more it signs off: the lamp goes out, or
# it gives one slow nod.
const QUIET_M := 38.0
const QUIET_LOOK_S := 0.4
const SIGN_OFF_S := 2.0
const SIGN_OFF_FOR_S := 0.9
const NOD := 0.16
const NUMBER_SETTLES_S := 2.5
const NUMBER_SHARE := 0.3
const ROPE_S := 0.5

static var _rope: ArrayMesh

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
var _wind := Vector3.ZERO
var _touching := false
var _near := true
var _quiet := 0.0
var _look := 0.0
var _signed := 0.0
var _lamp: MeshInstance3D
var _number: Label3D
var _skin: Array[GeometryInstance3D] = []
var _shade := -1.0
var _dim := -1.0
# The body chips and shows its number by itself.
var _own_number := false
var _line: MeshInstance3D


static func _reset() -> void:
	_rope = null


# Only a kind whose row says so stays. Everything else flies apart.
static func manner_of(enemy_kind: String) -> String:
	var row := Roster.row(enemy_kind)
	if not row.get("stays", false):
		return ""
	return String(row.get("manner", MANNER_OF.get(int(row.get("world", 0)), "")))


static func shed(enemy_kind: String) -> Dictionary:
	return SHED[manner_of(enemy_kind)]


static func standing(tree: SceneTree) -> Array[Node]:
	return tree.get_nodes_in_group(GROUP).filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())


static func clear(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		node.queue_free()


# facts: number (-1: painted on by this node),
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
		_skin.append(view)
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
	match manner:
		"old_job":
			_number = _paint_number() if not _own_number else null
		"break":
			_lamp = _headlamp()
		"adrift":
			_wind = away.normalized() if away.length_squared() > 0.01 else -global_basis.z
			_line = _loose_rope()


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
	if _near:
		_feel_ball(gap)
	elif _still():
		return
	if _signed < 1.0:
		_listen(delta)
	_move(delta)
	_thrown = maxf(0.0, _thrown - delta)
	_pose(delta)


# Whether anybody is close enough to see it move.
func awake() -> bool:
	return _near


func _still() -> bool:
	return _age > DRIFT_S and velocity == Vector3.ZERO and _fall == 0.0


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
		elif _thrown <= 0.0 and (_aloft() or (_fall == 0.0 and _floor != -INF)):
			velocity = velocity.move_toward(Vector3.ZERO, (AIR_FRICTION if _aloft() else FRICTION) * delta)
	if _aloft():
		var t := minf(1.0, _age / DRIFT_S)
		if t < 1.0:
			# Fast off the mark, then slower and slower.
			global_position += _wind * float(_row.drift) * 2.0 * (1.0 - t) * delta / DRIFT_S
			_floor = maxf(_floor, _floor_under(global_position, _floor))
	var goal := _floor + half_height
	if _fall < 0.0:
		_fall += FALL * delta
		global_position.y = maxf(goal, global_position.y - _fall * delta)
		return
	if _floor == -INF:
		if not _aloft():
			_fall += FALL * delta
			global_position.y -= _fall * delta
			if global_position.y < _seat - LOST_M:
				queue_free()
		return
	if _aloft():
		var up := smoothstep(0.0, 1.0, minf(1.0, _age / 1.6)) * float(_row.rise)
		var bob := sin(TAU * _age / BOB_S) * BOB_M * minf(1.0, _age / 2.0) if not MotionPrefs.reduced_motion else 0.0
		global_position.y = lerpf(global_position.y, goal + up + bob, minf(1.0, delta * 9.0))
	elif global_position.y > goal + 0.01:
		_fall += FALL * delta
		global_position.y = maxf(goal, global_position.y - _fall * delta)
	else:
		_fall = 0.0
		global_position.y = goal


func _aloft() -> bool:
	return float(_row.rise) > 0.0


func _pose(delta: float) -> void:
	_rocked += delta
	if _fall == 0.0:
		_sat += delta
	var settle := minf(1.0, _sat / float(_row.settle_s))
	var down := 1.0 - (1.0 - settle) * (1.0 - settle)
	# One bounce on landing, like somebody dropping onto a crate.
	var dip := sin(PI * clampf((_sat - float(_row.settle_s)) / 0.26, 0.0, 1.0)) * 0.05
	var rock := WOBBLE * exp(-_rocked * 3.4) * cos(TAU * WOBBLE_HZ * _rocked) if not MotionPrefs.reduced_motion else 0.0
	_tilt.position.y = -(float(_row.sink) * down + (dip if float(_row.sink) > 0.0 else 0.0)) * half_height
	var lean := Basis(global_basis.x, float(_row.lean) * down + (NOD * sin(PI * _signed) if _lamp == null else 0.0))
	_tilt.basis = Basis(_rock_axis, rock) * lean
	if _lamp != null:
		_burn_lamp()
	if _line != null:
		_whip_rope()
	_wear()
	if _number != null:
		_number.modulate.a = clampf((_age - 0.06) / 0.1, 0.0, 1.0)
		if _age < NUMBER_SETTLES_S:
			_number.position.y = _drawn_top() + 0.55


# However it lies, its number stands right above it.
func _drawn_top() -> float:
	var top := 0.0
	for view in _skin:
		if view is MeshInstance3D and view.mesh != null and view.is_visible_in_tree():
			var box: AABB = view.global_transform * view.get_aabb()
			top = maxf(top, box.end.y - global_position.y)
	return top


func _wear() -> void:
	var bare := minf(1.0, _age / PAINT_OFF_S) if manner == "old_job" else 0.0
	var dim: float = lerpf(float(CALM[manner]) * minf(1.0, _age / PAINT_OFF_S), 1.0, _signed if _lamp != null or manner != "old_job" else 0.0)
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
	return (hit.position as Vector3).y if not hit.is_empty() else -INF


# The Fleet's paint is gone. Two figures off the old crew list were under it.
func _paint_number() -> Label3D:
	var label := Label3D.new()
	label.name = "CrewNumber"
	label.text = "%02d" % (1 + absi(hash(Vector3i(global_position.round()))) % 98)
	label.font_size = 160
	label.outline_size = 22
	label.pixel_size = clampf(half_height * NUMBER_SHARE * 2.0, 0.6, 1.1) / 160.0
	label.modulate = Palette.LEDGER_CREAM
	label.outline_modulate = Palette.CHARCOAL
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.visibility_range_end = NEAR_M * 1.5
	add_child(label)
	label.position = Vector3.UP * (half_height + 0.55)
	return label


func _headlamp() -> MeshInstance3D:
	var lamp := MeshInstance3D.new()
	lamp.name = "BreakLamp"
	var bulb := SphereMesh.new()
	bulb.radius = 0.24
	bulb.height = 0.48
	bulb.radial_segments = 12
	bulb.rings = 6
	lamp.mesh = bulb
	lamp.material_override = Palette.solid(Palette.SODIUM, 3.0).duplicate()
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tilt.add_child(lamp)
	lamp.position = Vector3(0.0, half_height * 0.9, 0.0)
	return lamp


func _burn_lamp() -> void:
	var left := 1.0 - _signed
	FlashGuard.set_emission(_lamp.material_override as StandardMaterial3D, 0.0, 3.0 * left)
	if left <= 0.0:
		_lamp.material_override = Palette.solid(Palette.CHARCOAL, 0.0)
		_lamp = null


# Its own rope, still tied to the peg, lashes back as it parts.
func _loose_rope() -> MeshInstance3D:
	var line := MeshInstance3D.new()
	line.name = "PartedRope"
	line.mesh = _rope_mesh()
	line.material_override = Palette.solid(Palette.SAND, 0.0)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visibility_range_end = NEAR_M * 1.5
	_tilt.add_child(line)
	return line


func _whip_rope() -> void:
	var t := minf(1.0, _age / ROPE_S)
	var lash := sin(t * PI * 2.0) * (1.0 - t) * 1.3 + 0.12 * sin(_age * 1.7)
	_line.position = Vector3.DOWN * half_height * 0.8
	_line.basis = Basis(Vector3.FORWARD, lash) * Basis.from_scale(Vector3(1.0, lerpf(1.7, 1.0, t), 1.0))


static func _rope_mesh() -> ArrayMesh:
	if _rope != null:
		return _rope
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		PropMeshes.bevel_cyl(st, Vector3(0.06 * sin(i * 1.3), -0.22 - 0.42 * i, 0.06 * cos(i * 1.3)), 0.07, 0.07, 0.46, 6, 0.01, 0.5)
	# The frayed end is wider than the rope, so the break can be seen.
	for i in 3:
		var a := TAU * i / 3.0
		PropMeshes.bevel_cyl(st, Vector3(0.12 * cos(a), -2.25, 0.12 * sin(a)), 0.05, 0.02, 0.42, 5, 0.01, 0.5)
	_rope = st.commit()
	return _rope
