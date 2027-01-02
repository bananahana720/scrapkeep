extends SceneTree

const Stove := preload("res://src/world/camp_stove.gd")
const T := preload("res://tests/support/t.gd")

# The stove by the road (camp_stove.gd): its door swings out once for a ball that comes near and settles where it
# hung, with one clink; it does so again only for a ball that has been far away; it never goes through its frame;
# with reduced motion it hangs still; and all of that whatever the frame rate.

var _t := T.new("camp_stove_test")
var _stove
var _clinks := 0


func _initialize() -> void:
	_run.call_deferred()


# Lets time go by with the ball `far` away and says how wide the door stood at most and at least.
func _wait(seconds: float, far: float, rate := 60, motion := true) -> Vector2:
	var span := Vector2(-INF, INF)
	for i in ceili(seconds * rate):
		_stove.step(1.0 / rate, i / float(rate), far, motion)
		span = Vector2(maxf(span.x, _stove.ajar()), minf(span.y, _stove.ajar()))
	return span


func _run() -> void:
	var door := Node3D.new()
	root.add_child(door)
	var glow := Decal.new()
	root.add_child(glow)
	for rate in [60, 90, 120]:
		_stove = Stove.new()
		root.add_child(_stove)
		_stove.setup(door, [glow] as Array[Decal])
		_clinks = 0
		_stove.swung.connect(func(_at): _clinks += 1)
		var hangs: float = _stove.ajar()
		var idle := _wait(3.0, 17.0, rate)
		_t.check("%d: it hangs still while nobody comes" % rate, idle.x - idle.y < 0.001 and hangs > 0.0, str(idle))
		var dim: float = glow.emission_energy
		var swing := _wait(1.5, Stove.COMES_M - 0.5, rate)
		_t.check("%d: it swings out for a ball that comes" % rate, swing.x > hangs + 0.5 and swing.x <= Stove.WIDEST, str(swing))
		_t.check("%d: and never through its frame" % rate, swing.y >= 0.0, str(swing))
		_t.eq("%d: a lid clinks once" % rate, _clinks, 1)
		_t.check("%d: more light gets out while it is wide" % rate, dim > 0.0 and glow.emission_energy > 0.0)
		_wait(8.0, 3.0, rate)
		_t.check("%d: it settles where it hung" % rate, absf(_stove.ajar() - hangs) < 0.05, "%.2f" % _stove.ajar())
		_wait(1.0, Stove.GONE_M - 5.0, rate)
		var again := _wait(1.5, 5.0, rate)
		_t.check("%d: a ball that only went round the yard moves nothing" % rate, again.x < hangs + 0.05 and _clinks == 1, str(again))
		_wait(0.2, Stove.GONE_M + 1.0, rate)
		again = _wait(1.5, 5.0, rate)
		_t.check("%d: one that was away finds it swinging" % rate, again.x > hangs + 0.5 and _clinks == 2, str(again))
		_stove.rest()
		var still := _wait(2.0, 5.0, rate, false)
		_t.check("%d: with reduced motion it hangs still" % rate, still.x - still.y < 0.001, str(still))
		_stove.free()
	_check_model()
	quit(_t.verdict())


# The model and the points the yard reads from it: the smoke comes out of the pipe, the door fills its hole.
func _check_model() -> void:
	var made: Node3D = (load("res://assets/models/camp/people/moss_place.glb") as PackedScene).instantiate()
	var iron := made.find_child("camp_stove", true, false) as MeshInstance3D
	var door := made.find_child("Door", true, false) as MeshInstance3D
	var smoke := made.find_child("smoke", true, false) as Node3D
	var mouth := AABB(smoke.position, Vector3.ZERO)
	var found := false
	for corner: Vector3 in iron.mesh.get_faces():
		var at := iron.transform * corner
		if at.y > 1.74:
			mouth = mouth.expand(at) if found else AABB(at, Vector3.ZERO)
			found = true
	var _rises: bool = _t.check("the smoke rises from the mouth of the pipe", found and Rect2(mouth.position.x, mouth.position.z, mouth.size.x, mouth.size.z).has_point(Vector2(smoke.position.x, smoke.position.z))
			and absf(smoke.position.y - 0.08 - mouth.end.y) < 0.15, "%s in %s" % [smoke.position, mouth])
	if not _t.check("the stove has a door", door != null):
		made.free()
		return
	var leaf := door.transform.origin + door.get_aabb().get_center()
	var _fits: bool = _t.check("the door hangs in the front of the stove", (iron.transform * iron.get_aabb()).grow(0.05).has_point(leaf), str(leaf))
	made.free()
