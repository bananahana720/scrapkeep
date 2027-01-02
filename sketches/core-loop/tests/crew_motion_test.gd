extends SceneTree

# PLANT --plant-slippery -> [60 Hz: stokers at work: nothing slides that stands on the ground]
# PLANT --plant-slips -> [60 Hz: sweepers at work: nothing slides that stands on the ground]
# PLANT --plant-heavy -> [60 Hz: stokers at work: no belly touches the ground]
# PLANT --plant-folded -> [60 Hz: stokers at work: elbows and knees bend as far as they can, and no further]
# PLANT --plant-jerky -> [60 Hz: stokers at work: no limb turns faster than muscles take it]
# PLANT --plant-sunk -> [60 Hz: stokers at work: no free arm sinks into the belly]
# PLANT --plant-stiff -> [60 Hz: sweepers at work: both hands of all three are on the brush]

const T := preload("res://tests/support/t.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Stokers := preload("res://src/world/stokers.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const SweeperView := preload("res://src/presentation/sweeper_view.gd")

# How the two crews of the kilns move, measured on what is drawn, picture by picture: what stands on the ground stays where it
# is, no limb jumps or comes off, both hands are on the brush or the shovel, and a throw is seen before it comes.

const RATES := [60, 90, 120]
# As near to the ground as this in two pictures running, it stands.
const STANDS_M := 0.004
# What a boot that stands may move in one picture. At work they go 0.13 to 0.17 m in that time.
const SLIDES_M := 0.02
# A limb turns no further than this in one picture. In a run at 10 m/s a leg of half a metre turns a third of a radian in that
# time under the body, and its shin twice as far. One that turns over at once has gone three.
const TURNS_RAD := 1.15
const APART_M := 0.05
const HOLDS_M := 0.22
const LIMBS := [["Thigh", "Shin"], ["Shin", "Foot"], ["Upper", "Fore"], ["Fore", "Hand"]]
# So far from the end of the shin the middle of a boot is, and from the end of the forearm the middle of a hand.
const LAST_M := {"Foot": 0.24, "Hand": 0.20}
# The belly is as near to the ground as this, or nearer: it touches it. They are held at 0.03 m (CLEAR_M in crew_body.gd).
const TOUCHES_M := 0.01
# So much of a belly is near enough to its lowest corner to come down first when it leans.
const UNDER_M := 0.25
# A forearm is 0.30 m thick. Sunk in by a third it still lies on the belly, by more it goes through it.
const SINKS_M := 0.10
# What is measured of an arm: one corner in each cube of this size.
const GRAIN_M := 0.05
# Where the belly goes over from the hips to the chest (WAIST in build_stokers.py), and where both stand as built.
const WAIST := Vector2(0.98, 1.30)
const LIMITS := "res://../../scripts/motion-limits.json"
# Each joint: what is before it, what turns in it.
const JOINTS := {"shoulder": ["Chest", "Upper"], "elbow": ["Upper", "Fore"], "hip": ["Hips", "Thigh"], "knee": ["Thigh", "Shin"]}
# Speeds are taken over so long: as far apart as the keys motion-check.mjs reads them from.
const SPEED_OVER_S := 0.05
# In their first pictures they get from the pose they were built in to the one they are wanted in.
const SETTLES_S := 0.5
# Seconds a load burns in their hands before it flies.
const SEEN_S := 0.55


class Rows:
	func f(_key: String) -> float:
		return 26.0


class Ball:
	var at := Vector3(0, 1, 400)
	var state := {"velocity": Vector3.ZERO}
	var kit: Variant = null
	var tuning := Rows.new()

	func ball_position() -> Vector3:
		return at

	func shown_position() -> Vector3:
		return at

	func drive_heading() -> Vector3:
		return Vector3.ZERO

	func add_external_accel(more: Vector3) -> void:
		state.velocity += more / 60.0


# One part as it is drawn: a mesh of its own, or what of a skin hangs on one bone. Its corners are seen from its joint.
class Piece:
	var view: MeshInstance3D
	var skeleton: Skeleton3D
	var bone := -1
	var corners := PackedVector3Array()
	var box := AABB()

	func now() -> Transform3D:
		return view.global_transform if skeleton == null else skeleton.global_transform * skeleton.get_bone_global_pose(bone)

	func shown() -> bool:
		return view.is_visible_in_tree()

	func sole() -> PackedVector3Array:
		var out := PackedVector3Array()
		for corner in corners:
			if corner.y < box.position.y + 0.03 and not out.has(corner):
				var _more := out.append(corner)
		return out

	func take(corner: Vector3) -> void:
		box = AABB(corner, Vector3.ZERO) if corners.is_empty() else box.expand(corner)
		var _more := corners.append(corner)


# One of them as it is drawn: the pieces, and of each the corners it can stand on.
class Body:
	var pieces: Dictionary[String, Piece] = {}
	var soles: Dictionary[String, PackedVector3Array] = {}
	var was: Dictionary[String, Transform3D] = {}
	var skips := 0
	# How each limb was turned in its joint in the last pictures.
	var turns: Dictionary[String, Array] = {}
	# What of the belly can touch the ground, the belly as it was built, and the corners of whose free arms are held against it.
	var under := PackedVector3Array()
	var belly: TriangleMesh
	var arms: Dictionary[String, PackedVector3Array] = {}


var _t := T.new("crew_motion_test")
var _ball := Ball.new()
var _hz := ""
var _dt := 1.0 / 60.0
var _over := 3
# Worst of what is measured in one run.
var _slid := 0.0
var _stood := 0
var _turned := 0.0
var _turned_who := ""
var _apart := 0.0
var _bends_back := 0
var _clear := INF
var _sunk := 0.0
# By joint: the least and most it was bent, degrees, and the fastest it turned, degrees a second.
var _bent: Dictionary[String, Vector2] = {}
var _fastest: Dictionary[String, float] = {}
var _limits := {}


func _initialize() -> void:
	await process_frame
	for rate: int in RATES:
		_hz = "%d Hz: " % rate
		_dt = 1.0 / rate
		_over = roundi(SPEED_OVER_S * rate)
		await _check_stokers()
		await _check_sweepers()
	quit(_t.verdict())


static func _flat(_x: float, _z: float) -> float:
	return 0.0


# Everybody a view draws, by the name their pieces begin with. Whoever hangs under one node is one body.
static func _bodies(view: Node3D, prefix: String) -> Array[Body]:
	var out: Array[Body] = []
	var of: Dictionary[Node, Body] = {}
	for part: MeshInstance3D in view.find_children(prefix + "_*", "MeshInstance3D", true, false):
		var top: Node = part
		while top.get_parent() != view:
			top = top.get_parent()
		if not of.has(top):
			of[top] = Body.new()
			out.append(of[top])
		var parts := _parts(part, String(part.name).trim_prefix(prefix + "_"))
		for name_of in parts:
			of[top].pieces[name_of] = parts[name_of]
			of[top].soles[name_of] = parts[name_of].sole()
	return out


# Every part a view draws: itself, or each bone of its skin with the corners that hang on it.
static func _parts(view: MeshInstance3D, own_name: String) -> Dictionary[String, Piece]:
	var out: Dictionary[String, Piece] = {}
	if view.skin == null:
		out[own_name] = Piece.new()
		out[own_name].view = view
		for corner in view.mesh.get_faces():
			out[own_name].take(corner)
		return out
	var skeleton: Skeleton3D = view.get_node(view.skeleton)
	var by_bind: Array[Piece] = []
	for bind in view.skin.get_bind_count():
		var bone_name := String(view.skin.get_bind_name(bind))
		by_bind.append(Piece.new())
		by_bind[bind].view = view
		by_bind[bind].skeleton = skeleton
		by_bind[bind].bone = skeleton.find_bone(bone_name)
		out[bone_name] = by_bind[bind]
	var arrays := view.mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var holds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	@warning_ignore("integer_division")
	var each := holds.size() / spots.size()
	for i in spots.size():
		by_bind[holds[i * each]].take(view.skin.get_bind_pose(holds[i * each]) * spots[i])
	return out


func _begin() -> void:
	_slid = 0.0
	_stood = 0
	_turned = 0.0
	_turned_who = ""
	_apart = 0.0
	_bends_back = 0
	_clear = INF
	_sunk = 0.0
	_bent = {}
	_fastest = {}


func _measure(body: Body, stands: bool) -> void:
	for part: String in body.pieces:
		var piece := body.pieces[part]
		var now := piece.now()
		if not piece.shown():
			var _gone := body.was.erase(part)
			continue
		if body.was.has(part):
			var before := body.was[part]
			var turn := before.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion())
			if turn > _turned and part != "Load":
				_turned = turn
				_turned_who = part
			for corner in body.soles[part] if stands else PackedVector3Array():
				var here := now * corner
				var there := before * corner
				if here.y < STANDS_M and there.y < STANDS_M:
					_stood += 1
					_slid = maxf(_slid, Vector2(here.x - there.x, here.z - there.z).length())
		body.was[part] = now
	for side: String in ["L", "R"]:
		_measure_joints(body, side)


func _measure_joints(body: Body, side: String) -> void:
	for pair: Array in LIMBS:
		if not body.pieces.has(pair[0] + side):
			continue
		var upper := body.pieces[pair[0] + side]
		var lower := body.pieces[pair[1] + side]
		var end := upper.now() * Vector3(0.0, upper.box.position.y + 0.02, 0.0)
		_apart = maxf(_apart, end.distance_to(lower.now().origin) - float(LAST_M.get(pair[1], 0.0)))
	if body.pieces.has("Shin" + side):
		var thigh := body.pieces["Thigh" + side].now().basis
		var shin := body.pieces["Shin" + side].now().basis
		# Across the body: a knee takes the shin back, never forward.
		if (thigh.y.cross(shin.y)).dot(body.pieces["Hips"].now().basis.x) > 0.12:
			_bends_back += 1


func _tell(what: String) -> void:
	var _moves := _t.check(_hz + what + ": nothing slides that stands on the ground", _stood > 0 and _slid < SLIDES_M, "%.3f m in one picture, %d corners stood" % [_slid, _stood])
	_tell_joints(what)


func _tell_joints(what: String) -> void:
	var _snaps := _t.check(_hz + what + ": nothing jumps from one picture to the next", _turned < TURNS_RAD, "%.2f rad, %s" % [_turned, _turned_who])
	var _whole := _t.check(_hz + what + ": every limb hangs together", _apart < APART_M and _bends_back == 0, "%.3f m apart, %d knees the wrong way" % [_apart, _bends_back])


# --- the cart crew ---

func _ready_bodies(folk: Array[Body], shovels: int) -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(LIMITS).simplify_path()))
	_limits = table.families["cart crew"].joints
	for i in folk.size():
		var hips := folk[i].pieces["Hips"]
		for corner in hips.corners:
			if corner.y < hips.box.position.y + UNDER_M and not folk[i].under.has(corner):
				var _more := folk[i].under.append(corner)
		# The first two have their hands on the bar, and one on the shovel.
		if i < 2 or i == shovels:
			continue
		folk[i].belly = _belly_of(hips.view)
		for part: String in ["ForeL", "ForeR", "HandL", "HandR"]:
			var cubes := {}
			for corner in folk[i].pieces[part].corners:
				cubes[corner.snapped(Vector3.ONE * GRAIN_M)] = corner
			folk[i].arms[part] = PackedVector3Array(cubes.values())


# The faces that hang on hips and chest, where they were built.
static func _belly_of(view: MeshInstance3D) -> TriangleMesh:
	var arrays := view.mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var holds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	@warning_ignore("integer_division")
	var each := holds.size() / spots.size()
	var faces := PackedVector3Array()
	for k in index.size():
		if String(view.skin.get_bind_name(holds[index[k - k % 3] * each])) in ["Hips", "Chest"]:
			var _more := faces.append(spots[index[k]])
	var out := TriangleMesh.new()
	var _made := out.create_from_faces(faces)
	return out


func _measure_stoker(body: Body, stands: bool) -> void:
	for side: String in ["L", "R"]:
		for joint: String in JOINTS:
			_measure_turn(body, joint, side)
	var hips := body.pieces["Hips"].now()
	for corner in body.under if stands else PackedVector3Array():
		_clear = minf(_clear, (hips * corner).y)
	for part in body.arms:
		for corner in body.arms[part]:
			_sunk = maxf(_sunk, _depth(body, body.pieces[part].now() * corner))


func _measure_turn(body: Body, joint: String, side: String) -> void:
	var before: String = JOINTS[joint][0]
	var limb: String = JOINTS[joint][1]
	var first := body.pieces[before if body.pieces.has(before) else before + side].now().basis
	var second := body.pieces[limb + side].now().basis
	if Dictionary(_limits[limb]).has("bend"):
		# An elbow takes the forearm ahead, a knee the shin back.
		var bent := rad_to_deg(first.y.signed_angle_to(second.y, first.x if joint == "elbow" else -first.x))
		var seen: Vector2 = _bent.get(joint, Vector2(bent, bent))
		_bent[joint] = Vector2(minf(seen.x, bent), maxf(seen.y, bent))
	var turn := (first.inverse() * second).get_rotation_quaternion()
	var turns: Array = body.turns.get_or_add(limb + side, [])
	turns.append(turn)
	if turns.size() > _over:
		var was: Quaternion = turns.pop_front()
		_fastest[joint] = maxf(_fastest.get(joint, 0.0), rad_to_deg(was.angle_to(turn)) / (_over * _dt))


# How deep a place is in the belly: the shortest way out of it to the side, up or down. The place is taken back to where it
# would be beside the belly as built.
func _depth(body: Body, at: Vector3) -> float:
	var hips := body.pieces["Hips"]
	var chest := body.pieces["Chest"]
	var high := chest.now().affine_inverse() * at + _joint_of(chest)
	var here := (hips.now().affine_inverse() * at + _joint_of(hips)).lerp(high, smoothstep(WAIST.x, WAIST.y, high.y))
	var deep := INF
	for way: Vector3 in [Vector3(here.x, 0.0, here.z).normalized(), Vector3.UP, Vector3.DOWN]:
		var hit := body.belly.intersect_ray(here + way * 3.0, -way)
		if hit.is_empty():
			return 0.0
		deep = minf(deep, (Vector3(hit.position) - here).dot(way))
		if deep <= 0.0:
			return 0.0
	return deep


static func _joint_of(piece: Piece) -> Vector3:
	return piece.skeleton.get_bone_rest(piece.bone).origin


func _tell_bends(what: String) -> void:
	var ok := _bent.size() == 2
	var seen := PackedStringArray()
	for joint in _bent:
		var most: Array = _limits[JOINTS[joint][1]].bend
		ok = ok and _bent[joint].x >= float(most[0]) and _bent[joint].y <= float(most[1])
		var _more := seen.append("%s %.0f to %.0f of %.0f degrees" % [joint, _bent[joint].x, _bent[joint].y, most[1]])
	var _bends := _t.check(_hz + what + ": elbows and knees bend as far as they can, and no further", ok, ", ".join(seen))


func _tell_stokers(what: String) -> void:
	_tell(what)
	_tell_bends(what)
	var ok := _fastest.size() == JOINTS.size()
	var seen := PackedStringArray()
	for joint in _fastest:
		var most: float = _limits[JOINTS[joint][1]].speed
		ok = ok and _fastest[joint] <= most
		var _more := seen.append("%s %.0f of %.0f" % [joint, _fastest[joint], most])
	var _turns := _t.check(_hz + what + ": no limb turns faster than muscles take it", ok, ", ".join(seen) + " degrees a second")
	var _off := _t.check(_hz + what + ": no belly touches the ground", _clear > TOUCHES_M and _clear < INF, "%.3f m over it at least" % _clear)
	_tell_arms(what)


func _tell_arms(what: String) -> void:
	var _arms := _t.check(_hz + what + ": no free arm sinks into the belly", _sunk < SINKS_M, "%.3f m deep" % _sunk)


# What a plant does to the bones, after the view has set them.
static func _spoil(body: Body, picture: int) -> void:
	var hips := body.pieces["Hips"]
	var bones := hips.skeleton
	if T.plant_active("--plant-heavy"):
		bones.set_bone_pose_position(hips.bone, bones.get_bone_pose_position(hips.bone) + Vector3.DOWN * 0.1)
	var fore := body.pieces["ForeR"].bone
	if T.plant_active("--plant-folded"):
		bones.set_bone_pose_rotation(fore, bones.get_bone_pose_rotation(body.pieces["UpperR"].bone) * Quaternion(Vector3.RIGHT, 2.8))
	if T.plant_active("--plant-jerky") and picture % 20 == 0:
		bones.set_bone_pose_rotation(fore, bones.get_bone_pose_rotation(fore) * Quaternion(Vector3.RIGHT, 1.3))
	if T.plant_active("--plant-sunk"):
		bones.set_bone_pose_position(fore, bones.get_bone_pose_position(fore).lerp(bones.get_bone_pose_position(body.pieces["Chest"].bone), 0.5))

func _check_stokers() -> void:
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(_ball, [])
	works.set_physics_process(false)
	var crew := Stokers.new()
	root.add_child(crew)
	crew.setup(_ball, works, CrewDefs.crew_at("top_yard"), _flat, Vector3(0, 0, -60), Vector3(0, 0, 60), 3)
	var view := StokerView.new()
	view.show_crew(crew, func(_at: Vector3, _db: float, _pitch: float, _sound: String) -> void: pass, 3)
	view.set_process(false)
	var folk := _bodies(view, "Stoker")
	var _all := _t.eq(_hz + "every stoker is drawn", folk.size(), crew.folk.size())
	for i in 3:
		await process_frame
	_ready_bodies(folk, crew.row.shovel.who)
	_begin()
	for i in roundi(15.0 / _dt):
		_step_stokers(crew, view, folk, i * _dt >= SETTLES_S)
	_tell_stokers("stokers at work")

	# A ball goes round them, so that they throw.
	_begin()
	var lit := PackedFloat32Array()
	var _sized := lit.resize(folk.size())
	var seen := PackedFloat32Array()
	var _thrown := crew.thrown.connect(func(who: int, _at: Vector3, _to: Vector3, _s: float) -> void: var _one := seen.append(lit[who]))
	var _threw := {"held": 0, "counted": 0}
	for i in roundi(25.0 / _dt):
		var a := i * _dt * 0.8
		_ball.at = crew.cart_at + Vector3(17.0 * cos(a), 1.0, 17.0 * sin(a))
		_ball.state.velocity = Vector3(-14.0 * sin(a), 0.0, 14.0 * cos(a))
		_step_stokers(crew, view, folk)
		for k in folk.size():
			var coal: Piece = folk[k].pieces.get("Load")
			lit[k] = lit[k] + _dt if coal != null and coal.shown() else 0.0
		_count_grips(folk[crew.row.shovel.who], _threw)
	_tell_stokers("stokers who throw")
	var least := INF
	for one in seen:
		least = minf(least, one)
	var _r1 := _t.check(_hz + "a throw is seen before it comes", seen.size() > 2 and least > SEEN_S, "%d throws, a load burnt %.2f s at least" % [seen.size(), least])
	var _r2 := _t.check(_hz + "both hands are on the shovel all the time", _threw.counted > 0 and _threw.held == _threw.counted, "%d of %d pictures" % [_threw.held, _threw.counted])

	# A fight near by: they get down behind the cart.
	_begin()
	_ball.at = crew.cart_at + Vector3(0, 1, 300)
	_ball.state.velocity = Vector3.ZERO
	var ducked := 0
	for i in roundi(5.0 / _dt):
		crew.mind(crew.cart_at + Vector3(0, 0, 30))
		_step_stokers(crew, view, folk)
		ducked += int(crew.state == Stokers.WATCH)
	var _r4 := _t.check(_hz + "they get down behind the cart", ducked * _dt > 3.3, "%d pictures" % ducked)
	_tell_stokers("stokers who duck")

	# One of them is run into. It flies, rolls and gets up again.
	_begin()
	_ball.at = crew.folk[3].at + Vector3(5.5, 1.0, 0.9)
	_ball.state.velocity = Vector3(-22, 0, 0)
	var fell := false
	for i in roundi(5.0 / _dt):
		_ball.at += _ball.state.velocity * _dt
		_step_stokers(crew, view, folk)
		fell = fell or crew.folk[3].down > 0.0
	var _r3 := _t.check(_hz + "somebody is knocked over", fell)
	_tell_joints("stokers who are struck")
	_tell_bends("stokers who are struck")
	_tell_arms("stokers who are struck")
	crew.queue_free()
	works.queue_free()
	await process_frame


func _step_stokers(crew: Stokers, view: StokerView, folk: Array[Body], settled := true) -> void:
	crew.step(_dt)
	view._process(_dt)
	if T.plant_active("--plant-slippery"):
		view.position.x += 0.05
	for i in folk.size():
		# Whoever lies on the ground rolls.
		folk[i].skips = roundi(0.33 / _dt) if crew.folk[i].down > 0.0 else maxi(0, folk[i].skips - 1)
		_spoil(folk[i], roundi(crew.clock / _dt))
		_measure(folk[i], folk[i].skips == 0)
		if settled:
			_measure_stoker(folk[i], folk[i].skips == 0)


func _count_grips(body: Body, into: Dictionary) -> void:
	into.counted += 1
	var shovel: Piece = body.pieces.get("Shovel")
	if shovel == null or not (body.pieces.has("HandL") and body.pieces.has("HandR")):
		return
	var on := 0
	for hand: String in ["HandL", "HandR"]:
		var at := shovel.now().affine_inverse() * body.pieces[hand].now().origin
		on += int(Vector2(at.x, at.y).length() < 0.05 and at.z < 0.05 and at.z > -1.0)
	into.held += int(on == 2)


# --- the brush crew ---

func _check_sweepers() -> void:
	var path := GreatPath.new()
	path.setup([[0, 0, 0, 40], [0, 0, 600, 40], [300, 0, 600, 40], [0, 0, 0, 40]])
	_ball.at = Vector3(0, 1, -400)
	_ball.state.velocity = Vector3.ZERO
	var crew := Sweepers.new()
	root.add_child(crew)
	crew.setup(_ball, path, CrewDefs.SWEEPERS, _flat, 100.0, 500.0, 3)
	crew.walk.setup(path, CrewDefs.SWEEPERS.walk, 100.0, 500.0, 200.0, 1, 1)
	var view := SweeperView.new()
	view.show_crew(crew, func(_at: Vector3, _db: float, _pitch: float, _sound: String) -> void: pass, func(_much: float, _long: float) -> void: pass, 3)
	view.set_process(false)
	var folk := _bodies(view, "Sweeper")
	var frame: MeshInstance3D = view.find_children("Brush_Frame", "MeshInstance3D", true, false)[0]
	for i in 3:
		await process_frame
	var _all := _t.eq(_hz + "every sweeper is drawn", folk.size(), 3)

	var off := {"at": 0.0}
	var _off := crew.stepped_off.connect(func() -> void: off.at = crew.clock)
	_begin()
	var held := 0
	var pictures := 0
	var clock := 0.0
	while off.at == 0.0 and clock < path.lap_s():
		clock += _dt
		_step_sweepers(crew, view, folk, clock)
		pictures += 1
		held += int(_hands_on(folk, frame) == 6)
	_tell("sweepers at work")
	var _r1 := _t.check(_hz + "sweepers at work: both hands of all three are on the brush", pictures > 0 and held == pictures, "%d of %d pictures" % [held, pictures])
	# Off with the brush, and back when the great ball has gone by.
	_begin()
	var least := 6
	for i in roundi(5.0 / _dt):
		clock += _dt
		_step_sweepers(crew, view, folk, clock)
		least = mini(least, _hands_on(folk, frame))
	_tell("sweepers who step off")
	# They change from the bar to the rail one hand after the other.
	var _r2 := _t.check(_hz + "sweepers who step off: one hand of each is always on the brush", least >= 3, "%d of 6 hands at least" % least)
	crew.queue_free()
	await process_frame


func _step_sweepers(crew: Sweepers, view: SweeperView, folk: Array[Body], clock: float) -> void:
	crew.step(_dt, clock)
	view._process(_dt)
	if T.plant_active("--plant-slips"):
		view.position.x += 0.05
	for body in folk:
		_measure(body, true)


# Hands that are at the brush's frame: near the bar they push it by, or the rail they hold it by when it stands on its edge.
func _hands_on(folk: Array[Body], frame: MeshInstance3D) -> int:
	var on := 0
	for body in folk:
		for hand: String in ["HandL", "HandR"]:
			if not body.pieces.has(hand) or T.plant_active("--plant-stiff"):
				continue
			var at := frame.global_transform.affine_inverse() * body.pieces[hand].now().origin
			var bar := Vector2(at.y - 1.0, at.z - 3.3).length()
			var rail := Vector2(at.y - 1.3, at.z - 2.3).length()
			on += int(minf(bar, rail) < HOLDS_M * 0.5)
	return on
