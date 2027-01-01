extends SceneTree

# PLANT --plant-slippery -> [stokers at work: nothing slides that stands on the ground]
# PLANT --plant-stiff -> [sweepers at work: both hands of all three are on the brush]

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

const DT := 1.0 / 60.0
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


var _t := T.new("crew_motion_test")
var _ball := Ball.new()
# Worst of what is measured in one run.
var _slid := 0.0
var _stood := 0
var _turned := 0.0
var _turned_who := ""
var _apart := 0.0
var _bends_back := 0


func _initialize() -> void:
	await process_frame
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
	var _moves := _t.check(what + ": nothing slides that stands on the ground", _stood > 0 and _slid < SLIDES_M, "%.3f m in one picture, %d corners stood" % [_slid, _stood])
	_tell_joints(what)


func _tell_joints(what: String) -> void:
	var _snaps := _t.check(what + ": nothing jumps from one picture to the next", _turned < TURNS_RAD, "%.2f rad, %s" % [_turned, _turned_who])
	var _whole := _t.check(what + ": every limb hangs together", _apart < APART_M and _bends_back == 0, "%.3f m apart, %d knees the wrong way" % [_apart, _bends_back])


# --- the cart crew ---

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
	var _all := _t.eq("every stoker is drawn", folk.size(), crew.folk.size())
	for i in 3:
		await process_frame
	_begin()
	for i in 900:
		_step_stokers(crew, view, folk)
	_tell("stokers at work")

	# A ball goes round them, so that they throw.
	_begin()
	var lit := PackedFloat32Array()
	var _sized := lit.resize(folk.size())
	var seen := PackedFloat32Array()
	var _thrown := crew.thrown.connect(func(who: int, _at: Vector3, _to: Vector3, _s: float) -> void: var _one := seen.append(lit[who]))
	var _threw := {"held": 0, "counted": 0}
	for i in 1500:
		var a := i * DT * 0.8
		_ball.at = crew.cart_at + Vector3(17.0 * cos(a), 1.0, 17.0 * sin(a))
		_ball.state.velocity = Vector3(-14.0 * sin(a), 0.0, 14.0 * cos(a))
		_step_stokers(crew, view, folk)
		for k in folk.size():
			var coal: Piece = folk[k].pieces.get("Load")
			lit[k] = lit[k] + DT if coal != null and coal.shown() else 0.0
		_count_grips(folk[crew.row.shovel.who], _threw)
	_tell("stokers who throw")
	var least := INF
	for one in seen:
		least = minf(least, one)
	var _r1 := _t.check("a throw is seen before it comes", seen.size() > 2 and least > SEEN_S, "%d throws, a load burnt %.2f s at least" % [seen.size(), least])
	var _r2 := _t.check("both hands are on the shovel all the time", _threw.counted > 0 and _threw.held == _threw.counted, "%d of %d pictures" % [_threw.held, _threw.counted])

	# One of them is run into. It flies, rolls and gets up again.
	_begin()
	_ball.at = crew.folk[3].at + Vector3(5.5, 1.0, 0.9)
	_ball.state.velocity = Vector3(-22, 0, 0)
	var fell := false
	for i in 300:
		_ball.at += _ball.state.velocity * DT
		_step_stokers(crew, view, folk)
		fell = fell or crew.folk[3].down > 0.0
	var _r3 := _t.check("somebody is knocked over", fell)
	_tell_joints("stokers who are struck")
	crew.queue_free()
	works.queue_free()
	await process_frame


func _step_stokers(crew: Stokers, view: StokerView, folk: Array[Body]) -> void:
	crew.step(DT)
	view._process(DT)
	if T.plant_active("--plant-slippery"):
		view.position.x += 0.05
	for i in folk.size():
		# Whoever lies on the ground rolls.
		folk[i].skips = 20 if crew.folk[i].down > 0.0 else maxi(0, folk[i].skips - 1)
		_measure(folk[i], folk[i].skips == 0)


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
	var _all := _t.eq("every sweeper is drawn", folk.size(), 3)

	var off := {"at": 0.0}
	var _off := crew.stepped_off.connect(func() -> void: off.at = crew.clock)
	_begin()
	var held := 0
	var pictures := 0
	var clock := 0.0
	while off.at == 0.0 and clock < path.lap_s():
		clock += DT
		_step_sweepers(crew, view, folk, clock)
		pictures += 1
		held += int(_hands_on(folk, frame) == 6)
	_tell("sweepers at work")
	var _r1 := _t.check("sweepers at work: both hands of all three are on the brush", pictures > 0 and held == pictures, "%d of %d pictures" % [held, pictures])
	# Off with the brush, and back when the great ball has gone by.
	_begin()
	var least := 6
	for i in 300:
		clock += DT
		_step_sweepers(crew, view, folk, clock)
		least = mini(least, _hands_on(folk, frame))
	_tell("sweepers who step off")
	# They change from the bar to the rail one hand after the other.
	var _r2 := _t.check("sweepers who step off: one hand of each is always on the brush", least >= 3, "%d of 6 hands at least" % least)
	crew.queue_free()
	await process_frame


func _step_sweepers(crew: Sweepers, view: SweeperView, folk: Array[Body], clock: float) -> void:
	crew.step(DT, clock)
	view._process(DT)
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
