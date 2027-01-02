extends Node3D
# The points and walls of the great ball's sidings (world/great_sidings.gd) as they are seen and heard.
#   A tongue of linked plates lies on the bed from where a siding leaves the round, and lies for the way the great ball will
#   go. On a post beside its root stands a great hand across the way: straight up for straight on, and swung down to the side
#   the siding leaves to. The tongue goes over from its root to its tip, the hand a little past its place and back.
#   One, two or three pale bars mark whatever belongs together: a siding's post, its arch and its bells.
#   While points are set a row of lamps burns along the siding, one for every ten seconds, and they go out one by one.
#   The wall is laid brick by brick. The great ball throws them along its way and off its bed.

const GreatSidings := preload("res://src/world/great_sidings.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const TrackBells := preload("res://src/world/track_bells.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const GrooveView := preload("res://src/presentation/groove_view.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const StokerView := preload("res://src/presentation/stoker_view.gd")
const BellView := preload("res://src/presentation/bell_view.gd")
const BrickFall := preload("res://src/presentation/brick_fall.gd")
const PARTS: PackedScene = preload("res://assets/models/world_four/track_points.glb")

const SEEN_M := 620.0
# The tongue: so many plates, the first one so far behind the points, and how much later each one starts than the last.
const PLATES := 18
const PLATE_FROM_M := 14.0
const PLATE_M := 3.3
const PLATE_LAG_S := 0.045
const PLATE_OVER_M := 0.11
const SWINGS_S := 2.4
const LANDS_S := 0.6
# Before the post, on the side the great ball comes from.
const HAND_UP_M := 8.4
const HAND_BEFORE_M := 1.1
const HAND_BIG := 2.0
const HAND_SIDE := 1.35
const POST_BAR := 1.3
const LAMPS := 10
const LAMP_S := GreatSidings.HOLDS_S.y / LAMPS
const LAMP_FROM_M := 34.0
const LAMP_EVERY_M := 12.0
const LAMP_BESIDE_M := 15.0
const FLAME_AT_M := 5.0
const FLAME_GOES_S := 0.4
const FLAME_LAG_S := 0.07
const BAR_UP_M := 0.85
# On a bell's gate, as shares of its size.
const BELL_BAR := Vector3(1.03, 0.52, 0.17)
const BELL_BAR_BIG := 0.15


class Points:
	extends RefCounted
	var hand: MeshInstance3D
	var round_lies: Array[Transform3D] = []
	var siding_lies: Array[Transform3D] = []
	var plates: MultiMeshInstance3D
	# How far over each plate is and, last, the hand, and where they were when they began to swing.
	var at := PackedFloat32Array()
	var from := PackedFloat32Array()
	var lies := 0
	var since := INF
	var lamps: Array[Transform3D] = []
	var flames: MultiMeshInstance3D
	var lit := 0.0
	var wall: BrickFall


# Called with a place, decibels, a pitch and the name of a sound.
var hear: Callable
# Called with how much and for how long.
var shake: Callable
var _sidings: GreatSidings
var _height: Callable
var _views: Array[Points] = []
var _parts := {}
var _flame := HeatView.paint(BellView.LAMP, 1.5)


func show_sidings(sidings: GreatSidings, heard: Callable, shaken: Callable, ground: Callable) -> void:
	_sidings = sidings
	hear = heard
	shake = shaken
	_height = ground
	sidings.add_child(self)
	var parts: Node = PARTS.instantiate()
	for view: MeshInstance3D in parts.find_children("*", "MeshInstance3D", true, false):
		_parts[String(view.name)] = view.mesh
	parts.free()
	for i in sidings.sidings.size():
		_views.append(_view(i))
		var bed := GrooveView.new()
		add_child(bed)
		bed.lay(sidings.stone.ways.sidings[i].line, ground, false)
		if sidings.sidings[i].open and sidings.sidings[i].row.has("draught"):
			_blow(i)
	var _broke := sidings.broke.connect(_break)
	var _opened := sidings.opened.connect(_blow)


# The marks on the bells, which are hung after the sidings are laid.
func mark_bells(bells: TrackBells) -> void:
	var places: Array[Transform3D] = []
	for bell in bells.bells:
		var big: float = float(bell.size) * BELL_BAR_BIG
		for k in _sidings.index_of(bell.sets) + 1:
			for side: float in [-1.0, 1.0]:
				var at := Vector3(side * BELL_BAR.x * bell.size, BELL_BAR.y * bell.size + k * BAR_UP_M * big, 0.0)
				for face: float in [-1.0, 1.0]:
					places.append(Transform3D(bell.turn, bell.at) * Transform3D(Basis.from_scale(Vector3.ONE * big), at + Vector3(0, 0, face * BELL_BAR.z * bell.size)))
	var _bars := _many("Bar", places)


func _many(part: String, places: Array[Transform3D]) -> MultiMeshInstance3D:
	var out := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _parts[part]
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	out.multimesh = many
	out.material_override = GreatStone.FINISH
	out.visibility_range_end = SEEN_M
	add_child(out)
	return out


func _one(part: String, at: Vector3) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = _parts[part]
	out.material_override = GreatStone.FINISH
	out.visibility_range_end = SEEN_M
	add_child(out)
	out.position = at
	return out


func _view(which: int) -> Points:
	var one := _sidings.sidings[which]
	var ways := _sidings.stone.ways
	var siding := ways.sidings[which]
	var out := Points.new()
	var post := one.post
	var _post := _one("Post", post)
	out.hand = _one("Hand", post + Vector3.UP * HAND_UP_M - one.post_way * HAND_BEFORE_M)
	_turn_hand(out.hand, one, 0.0)
	var bars: Array[Transform3D] = []
	for k in which + 1:
		bars.append(Transform3D(Basis(Vector3.UP, _angle(one.post_way)).scaled(Vector3.ONE * POST_BAR), post + Vector3.UP * (2.6 + k * BAR_UP_M * POST_BAR)))
		for side: float in [-1.0, 1.0]:
			for face: float in [-2.2, 4.0]:
				bars.append(Transform3D(Basis(Vector3.UP, _angle(one.way)), one.at) * Transform3D(Basis.from_scale(Vector3.ONE * 1.8), Vector3(side * 15.6, 9.0 + k * BAR_UP_M * 1.8, face)))
	var _bars := _many("Bar", bars)

	for i in PLATES:
		var metre := PLATE_FROM_M + i * PLATE_M
		out.round_lies.append(_lies(ways.along(siding.from + metre)))
		out.siding_lies.append(_lies(siding.line.along(metre)))
	out.plates = _many("Plate", out.round_lies)
	var _sized := out.at.resize(PLATES + 1)

	out.lamps = _lamp_places(siding.line)
	var _rods := _many("Lamp", out.lamps)
	out.flames = _many("Flame", out.lamps)
	out.flames.material_override = _flame
	out.flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.flames.visible = false
	if not one.open:
		var wall := BrickFall.new()
		add_child(wall)
		wall.transform = Transform3D(Basis(Vector3.UP, _angle(-one.way)), one.at)
		var metre: float = one.row.wall_m
		var bend := func(behind: float) -> float:
			var middle: Vector3 = siding.line.along(metre + behind).at
			return (wall.transform.affine_inverse() * middle).x
		wall.build(_height, float(siding.line.at_time(siding.line.time_at(metre)).speed), bend)
		out.wall = wall
	return out


# From straight up, 0, to the side of its siding, 1. Its flat face looks along the way.
static func _turn_hand(hand: Node3D, one: GreatSidings.Place, over: float) -> void:
	var points := Vector3.UP * cos(over * HAND_SIDE) + one.side * sin(over * HAND_SIDE)
	hand.basis = Basis((-one.post_way).cross(points), -one.post_way, points).scaled(Vector3.ONE * HAND_BIG)


# On the ground, along that way.
func _lies(spot: Dictionary) -> Transform3D:
	var at: Vector3 = spot.at
	var way: Vector3 = spot.way
	at.y = _ground(at) + PLATE_OVER_M
	var side := Vector3.UP.cross(way).normalized()
	return Transform3D(Basis(side, way.cross(side), way), at)


func _ground(at: Vector3) -> float:
	var there := to_global(at)
	return float(_height.call(there.x, there.z)) - global_position.y


static func _angle(way: Vector3) -> float:
	return atan2(way.x, way.z)


# Along the side where the ground is more like the bed, so that no bank hides them.
func _lamp_places(line: GreatPath) -> Array[Transform3D]:
	var sides: Array[Array] = [[], []]
	var off := [0.0, 0.0]
	for s in 2:
		for i in LAMPS:
			var spot := line.along(LAMP_FROM_M + i * LAMP_EVERY_M)
			var way: Vector3 = spot.way
			var at: Vector3 = spot.at + way.cross(Vector3.UP).normalized() * LAMP_BESIDE_M * (s * 2 - 1)
			var up := _ground(at)
			off[s] += absf(up - float(spot.at.y))
			at.y = up
			sides[s].append(Transform3D(Basis.IDENTITY, at))
	var out: Array[Transform3D] = []
	out.assign(sides[0] if off[0] < off[1] else sides[1])
	return out


# From rest over to its place, a little past it and back.
static func swing(t: float) -> float:
	return 1.0 - exp(-4.5 * t) * (cos(5.0 * t) + 0.9 * sin(5.0 * t)) if t > 0.0 else 0.0


func _process(delta: float) -> void:
	for i in _views.size():
		_show_points(i, delta)
		_show_lamps(i, delta)


func _show_points(which: int, delta: float) -> void:
	var view := _views[which]
	var post := _sidings.to_global(_sidings.sidings[which].post)
	var lies := 1 if _sidings.lies_for(which) else 0
	if lies != view.lies:
		view.lies = lies
		view.since = 0.0
		view.from = view.at.duplicate()
		hear.call(post + Vector3.UP * HAND_UP_M, 3.0, 0.62, "clank")
	if view.since > SWINGS_S:
		return
	var before := view.since
	view.since += delta
	if before < LANDS_S and view.since >= LANDS_S:
		hear.call(post, 1.0, 0.45, "clank")
	# The hand is the last of them.
	view.at[PLATES] = lerpf(view.from[PLATES], lies, swing(view.since))
	_turn_hand(view.hand, _sidings.sidings[which], view.at[PLATES])
	for i in PLATES:
		# The tongue lies against a stop on either side.
		view.at[i] = lerpf(view.from[i], lies, minf(1.0, swing(view.since - i * PLATE_LAG_S)))
		var lifted := view.round_lies[i].interpolate_with(view.siding_lies[i], view.at[i])
		lifted.origin.y = maxf(lifted.origin.y, _ground(lifted.origin) + PLATE_OVER_M)
		view.plates.multimesh.set_instance_transform(i, lifted)


# How tall each flame stands: the first ones are the last to go out.
static func burns(lamp: int, left_s: float) -> float:
	return clampf((left_s - lamp * LAMP_S) / FLAME_GOES_S, 0.0, 1.0)


func _show_lamps(which: int, delta: float) -> void:
	var view := _views[which]
	var left := _sidings.left_s(which)
	# They catch one after the other from the points on.
	view.lit = view.lit + delta if left > 0.0 else 0.0
	view.flames.visible = left > 0.0
	if left <= 0.0:
		return
	for i in LAMPS:
		var catches := clampf((view.lit - i * FLAME_LAG_S) / FLAME_GOES_S, 0.0, 1.0)
		var tall := maxf(0.001, burns(i, left) * catches)
		var sways := sin(view.lit * 5.1 + i * 2.3) * 0.07 + sin(view.lit * 11.7 + i) * 0.03
		var wide := minf(1.0, tall * 2.0)
		var shape := Basis(Vector3(wide, 0.0, 0.0), Vector3(sways, 1.0 + sways * 0.6, 0.0) * tall, Vector3(0.0, 0.0, wide))
		view.flames.multimesh.set_instance_transform(i, Transform3D(shape, view.lamps[i].origin + Vector3.UP * FLAME_AT_M))


func _break(which: int, at: Vector3, way: Vector3, _speed: float) -> void:
	_views[which].wall.burst()
	shake.call(0.7, 0.6, at)
	hear.call(at + Vector3.UP * 6.0, 8.0, 0.8, "rockfall_boom")
	hear.call(at + Vector3.UP * 3.0, 6.0, 0.9, "crater_crump_sub_boom")
	hear.call(at + Vector3.UP * 9.0, 4.0, 0.7, "destructible_brick")
	# First from the joints, low and sideways, then along with it.
	for side: float in [-1.0, 1.0]:
		StokerView.dust(self, to_local(at) + way.cross(Vector3.UP) * side * 9.0 + Vector3.UP * 2.0, 40, 14.0, (way.cross(Vector3.UP) * side + way * 0.6).normalized(), 28.0)
	StokerView.dust(self, to_local(at) + Vector3.UP * 14.0, 40, 9.0, way, 60.0)


# Air that is drawn along an open siding shows by the sparks it carries.
func _blow(which: int) -> void:
	for row in _sidings.draughts(which):
		var sparks := HeatView.embers(Vector3(row.size[0], row.size[1], row.size[2]))
		add_child(sparks)
		var tilt := Basis(Quaternion(Vector3.UP, row.up))
		sparks.global_transform = Transform3D(tilt * Basis(Vector3.UP, deg_to_rad(row.yaw_deg)), Vector3(row.at[0], row.at[1], row.at[2]))
