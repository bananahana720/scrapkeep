extends Node3D
# The bells of world/track_bells.gd as they are seen and heard. A rung bell rocks and its clapper swings. On its beam
# stand low black wicks, and tall flames while its siding is set. At rest nothing here costs anything.

const TrackBells := preload("res://src/world/track_bells.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const BELL: PackedScene = preload("res://assets/models/world_four/track_bell.glb")

const SEEN_M := 520.0
# What of a frame lies nearer to its middle than this carries the bell, the rest belongs to a leg.
const MIDDLE := 0.44
const LAMP := Color(1.0, 0.93, 0.76)
const LAMP_LIT := 1.5
# The clapper swings out this far and is still after so long. The bell itself follows it a little.
const SWINGS := 0.62
const ROCKS := 0.16
const RINGS_S := 3.2
const SWING_S := 0.9
const LOUD_DB := Vector2(-4.0, 5.0)

# Called with a place, decibels, a pitch and the name of a sound.
var hear: Callable
var _bells: TrackBells
var _views: Array[Node3D] = []
# Those that still swing: seconds since they were rung, how hard, and the axis they swing about.
var _going := {}
var _lit := HeatView.paint(LAMP, LAMP_LIT)


func show_bells(bells: TrackBells, heard: Callable) -> void:
	_bells = bells
	hear = heard
	bells.add_child(self)
	for bell in bells.bells:
		_views.append(_view(bell))
	var _heard := bells.rung.connect(_ring)
	var _lamps := bells.lamps_changed.connect(_light)
	_light()
	set_process(false)


# Children: "Frame", "Lamps", "Flames", and under "Hung" the bell and its clapper.
func _view(bell: Dictionary) -> Node3D:
	var out: Node3D = BELL.instantiate()
	GreatStone.dress(out)
	add_child(out)
	out.transform = Transform3D(bell.turn, bell.at)
	for id: String in ["Frame", "Lamps", "Flames"]:
		var part: Node3D = out.get_node(id)
		part.scale = Vector3.ONE * bell.size
	_widen(out.get_node("Frame"), bell.leg_m / bell.size - TrackBells.LEG_AT)
	var hung: Node3D = out.get_node("Bell")
	hung.position.y = bell.hung_m
	hung.scale = Vector3.ONE * bell.mouth_m
	var clapper: Node3D = out.get_node("Clapper")
	clapper.position.y = bell.hung_m
	clapper.scale = Vector3.ONE * (bell.hung_m - TrackBells.FOOT_UP_M)
	(out.get_node("Flames") as MeshInstance3D).material_override = _lit
	for part: MeshInstance3D in out.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = SEEN_M
	return out


# The legs and their braces stand further out by that much of its size. They keep their thickness, only the head beam gets longer.
static func _widen(frame: MeshInstance3D, by: float) -> void:
	if by <= 0.0:
		return
	var wide := ArrayMesh.new()
	for i in frame.mesh.get_surface_count():
		var parts := frame.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = parts[Mesh.ARRAY_VERTEX]
		for k in points.size():
			if absf(points[k].x) > MIDDLE:
				points[k].x += signf(points[k].x) * by
		parts[Mesh.ARRAY_VERTEX] = points
		wide.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		wide.surface_set_material(i, frame.get_active_material(i))
	frame.mesh = wide


func _light() -> void:
	for i in _views.size():
		(_views[i].get_node("Flames") as MeshInstance3D).visible = _bells.bells[i].lit


func _ring(which: int, hard: float, way: Vector3) -> void:
	var bell := _bells.bells[which]
	var view := _views[which]
	_going[which] = {"since": 0.0, "hard": hard, "axis": (view.basis.inverse() * way).cross(Vector3.DOWN).normalized()}
	set_process(true)
	var at := _bells.to_global(bell.at + Vector3.UP * bell.hung_m * 0.7)
	hear.call(at, lerpf(LOUD_DB.x, LOUD_DB.y, hard), pow(2.0, bell.note / 12.0), "hour_bell")


func _process(delta: float) -> void:
	for which: int in _going.keys():
		var one: Dictionary = _going[which]
		one.since += delta
		var left := maxf(0.0, 1.0 - one.since / RINGS_S)
		# A long bell swings slower than a short one.
		var turn: float = TAU * one.since / (SWING_S * sqrt(_bells.bells[which].hung_m / 5.0))
		var view := _views[which]
		_lean(view.get_node("Clapper"), one.axis, sin(turn) * SWINGS * one.hard * left * left)
		_lean(view.get_node("Bell"), one.axis, sin(turn - 0.9) * ROCKS * one.hard * left * left)
		if left == 0.0:
			var _gone := _going.erase(which)
	if _going.is_empty():
		set_process(false)


static func _lean(part: Node3D, axis: Vector3, angle: float) -> void:
	part.basis = Basis(axis, angle).scaled(part.scale) if axis.is_normalized() else part.basis
