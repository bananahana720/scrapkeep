extends SceneTree
# One place, one sign: where a fight sends the ball to a place, that place has the same sign at the edge of the picture
# as in it, while the bolt lies there, while the ball brings one, and while the place crosses the border.
# PLANT --plant-lamp -> [the sign at the edge is the one in the picture]

const Hand := preload("res://src/combat/warden.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const StrikeRing := preload("res://src/ui/strike_ring.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const T := preload("res://tests/support/t.gd")

const SIZE := Vector2(1600.0, 900.0)

var _t := T.new("go_sign_test")
var _cam := Camera3D.new()
var _ring := StrikeRing.new()
var _marks := EdgeMarkers.new()


class Roller:
	extends Node3D
	var at := Vector3(0.0, 129.0, 400.0)

	func shown_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Bowl:
	var beacon := Vector2(0.0, 470.0)
	var gate_slots: Array[Dictionary] = [{"at": Vector2(0.0, 574.0)}]

	func height(_x, _z) -> float:
		return 128.0

	func map():
		return self


class Field:
	const ARC_S := 1.0
	var relay
	var carry
	var arcs := PackedVector3Array()
	var bite_from := 0.0
	var bite_left := 0.0


class Flow:
	var warden: Node3D
	var sealed := true

	func in_play() -> bool:
		return true

	func state_name() -> String:
		return "beacon"


func _initialize() -> void:
	root.size = Vector2i(SIZE)
	root.add_child(_cam)
	root.add_child(_ring)
	root.add_child(_marks)
	_cam.make_current()
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var spec: Dictionary = park.landmark.warden.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	for hz: int in [60, 90, 120]:
		_crown(spec, hz)
	_marks.free()
	_ring.free()
	quit(_t.verdict())


func _crown(spec: Dictionary, hz: int) -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var roller := Roller.new()
	arena.add_child(roller)
	var hand := Hand.new()
	arena.add_child(hand)
	hand.setup(roller, Bowl.new(), arena, func(): return true, 1.0, spec)
	hand.set_physics_process(false)
	hand.set_process(false)
	var relay := Relay.new()
	arena.add_child(relay)
	var field := Field.new()
	field.relay = relay
	field.carry = Strike.new()
	hand.mount_driver.mount_offset(hand, 30.0)
	relay.start(hand, field.carry, Bowl.new(), null)
	hand.mount_driver.mount_offset(hand, 38.0)
	if _t.plant_active("--plant-lamp"):
		hand.goal_sign = ""
	_round("%d Hz, the bolt lies there" % hz, hand, field, roller, hz)
	relay.step(1.0 / hz, relay.source)
	_t.check("%d Hz: (premise) the ball took the bolt" % hz, field.carry.seconds_left() > 0.0)
	_round("%d Hz, the ball brings the bolt" % hz, hand, field, roller, hz)
	arena.free()


# Once round, so that the place goes out of the picture and comes in again.
func _round(label: String, hand: Node3D, field: Field, roller: Roller, hz: int) -> void:
	var place: Vector3 = hand.where_now()
	roller.at = place + Vector3(0.0, 1.0, 60.0)
	var seen := {}
	var edge := {}
	var none := 0
	var turned := 0
	for i in hz * 4:
		var look := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / (hz * 4.0))
		_cam.look_at_from_position(roller.at - look * 12.0 + Vector3.UP * 5.0, roller.at + Vector3.UP * 2.0)
		_ring.track(_cam, roller.at, field)
		var flow := Flow.new()
		flow.warden = hand
		_marks.game = {"flow": flow, "player": roller, "camera": {"cam": _cam}, "world": null, "beacon": null, "ctx": null, "hud": null}
		_marks.engaged = true
		_marks.foe = hand
		_marks.objective_id = "break_guard"
		var at_edge: Array = _marks.markers(SIZE).filter(func(mark): return mark.has("dir"))
		var in_view := _cam.is_position_in_frustum(place + Vector3.UP * 4.0)
		if in_view:
			seen[_ring.shown_sign()] = true
		for mark: Dictionary in at_edge:
			edge[mark.get("head", "lamp")] = true
		none += int(not in_view and at_edge.is_empty())
		turned += int(not in_view)
	_t.check("%s: (premise) the place was in the picture and out of it" % label, not seen.is_empty() and turned > hz, "%s, %d" % [seen, turned])
	_t.check("%s: in the picture it has the bolt" % label, seen.keys() == [StrikeRing.SIGN], str(seen))
	_t.check("%s: the sign at the edge is the one in the picture" % label, edge.keys() == seen.keys(), "edge %s, picture %s" % [edge, seen])
	_t.eq("%s: out of the picture it always has one" % label, none, 0)
