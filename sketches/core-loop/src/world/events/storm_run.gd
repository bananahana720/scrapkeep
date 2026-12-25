extends Node3D

# The road to the summit for a ball with a bolt on it: which jars give the next one. They show themselves, one group at a
# time, in cream with arrows and a pillar of light over them, as the posts of the last fight do. Nothing here speaks of
# a bolt that is lost, and the marks give way while a warning lies near the ball or the jars.

const Rig := preload("res://src/world/events/perch_rig.gd")
const EyeLight := preload("res://src/combat/eye_light.gd")
const RunFacts := preload("res://src/core/run_facts.gd")

const GROUP_M := 12.0
# A group this far behind the ball on the way up is behind it, and one farther off than this is another road's.
const BEHIND_M := 15.0
const REACH_M := 130.0
# Lower and smaller than over a post, so that a ball close by still has them in its picture.
const ARROWS_M := 7.0
const ARROWS_HIGH_M := 9.5
const ARROWS_LOW_M := 5.5
const ARROWS_SCALE := 0.9
const BEAM_FROM_M := 11.0
const STAMP_S := 1.1
# A warning this near hides the marks, and they come back once none has been for this long.
const WARNING_M := 20.0
const CLEAR_S := 0.6
const FACT := "storm_run"
const SCRAP := 60

# {at: the middle of the group on the ground, jars: how many places, spent: bool}
var _groups: Array[Dictionary] = []
# Where the marks stand now. INF while a warning hides them.
var goal := Vector3.INF
var _next := -1
var _marker := Node3D.new()
var _beam: MeshInstance3D
var _beat := 0.0
var _hush := 0.0


func setup(jars: Array[Vector3]) -> void:
	for at in jars:
		var mine := _groups.filter(func(group): return _flat(group.at - at) < GROUP_M)
		if mine.is_empty():
			_groups.append({"at": at, "jars": 1, "spent": false})
			continue
		var group: Dictionary = mine[0]
		group.at = (group.at * group.jars + at) / (group.jars + 1)
		group.jars += 1
	add_child(_marker)
	Rig.arrows(_marker, EyeLight.CREAM, 4, ARROWS_M)
	_beam = Rig.beam()
	_beam.material_override.albedo_color = Color(EyeLight.CREAM, 0.6)
	add_child(_beam)
	rest()


# A jar of this group gave its bolt or went up with the others.
func jar_gone(at: Vector3) -> void:
	for group in _groups:
		if _flat(group.at - at) < GROUP_M:
			group.spent = true


# Whether the next bolt is to be had from a jar, shown or not.
func leads() -> bool:
	return _next >= 0


# `threats` are the places warned of.
func step(delta: float, ball: Vector3, carries: bool, threats: Array[Vector3]) -> void:
	if not carries:
		rest()
		return
	if _next < 0 or not _ahead(_groups[_next], ball):
		_next = _choose(ball)
		_beat = 0.0
	if _next < 0:
		rest()
		return
	var at: Vector3 = _groups[_next].at
	_hush = maxf(0.0, _hush - delta)
	if threats.any(func(spot): return _flat(spot - ball) < WARNING_M or _flat(spot - at) < WARNING_M):
		_hush = CLEAR_S
	visible = _hush <= 0.0
	goal = at if visible else Vector3.INF
	if not visible:
		return
	_beat = fmod(_beat + delta, STAMP_S)
	_marker.global_position = at
	_beam.global_position = at + Vector3.UP * (BEAM_FROM_M + Rig.BEAM_M * 0.5)
	_beam.visible = true
	_stamp(_beat / STAMP_S)


func _stamp(stroke: float) -> void:
	for arrow: Node3D in _marker.get_children():
		arrow.position.y = lerpf(ARROWS_HIGH_M, ARROWS_LOW_M, ease(stroke, 3.0))
		arrow.scale = Vector3.ONE * ARROWS_SCALE


func rest() -> void:
	_next = -1
	goal = Vector3.INF
	_hush = 0.0
	hide()


# The scrap for a bolt brought up the road, once in a run.
static func pay(run, at: Vector3) -> bool:
	if RunFacts.happened(run, FACT):
		return false
	RunFacts.note(run, FACT)
	run.add_scrap(SCRAP, at)
	return true


func _choose(ball: Vector3) -> int:
	var best := -1
	for i in _groups.size():
		if _ahead(_groups[i], ball) and (best < 0 or _flat(_groups[i].at - ball) < _flat(_groups[best].at - ball)):
			best = i
	return best


# The summit lies towards +Z on every map with jars.
static func _ahead(group: Dictionary, ball: Vector3) -> bool:
	return not group.spent and group.at.z > ball.z - BEHIND_M and _flat(group.at - ball) < REACH_M


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()
