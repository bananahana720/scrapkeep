extends Node3D

const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")

# The thing somebody in Camp wished for, hanging behind the ball's left flank. It swings with the ball and does
# nothing else: no weight, no body, nothing a hit could take away.

# The hook it hangs on, and the room it has, on the part of the ball that stays level.
const HOOK := Vector3(-0.80, -0.42, 0.88)
const ROOM := Vector3(0.44, 0.48, 0.42)
const NODE := "CarriedThing"
const STIFF := 46.0
const DAMP := 3.4
const PUSH := 1.5
# How far it swings: ahead and in towards the ball hardly, back and out freely. x about the axle, y about the way ahead.
const LEAST := Vector2(-1.0, -0.8)
const MOST := Vector2(0.12, 0.08)
const STEP_S := 1.0 / 60.0

var _ctx
var _shown := ""
var _swing := Vector2.ZERO
var _rate := Vector2.ZERO
var _was := Vector3.ZERO


static func fit(record: Dictionary, context) -> void:
	var pod := record.get("pod") as Node3D
	if pod == null or pod.has_node(NODE):
		return
	var thing := new()
	thing.name = NODE
	thing._ctx = context
	thing.position = HOOK
	pod.add_child(thing)


func shown() -> String:
	return _shown


func swing() -> Vector2:
	return _swing


func _process(delta: float) -> void:
	# The run keeps it noted until the next one starts, so off the course the ball shows nothing.
	var id := Wishes.carried(_ctx.run) if _ctx.flow.in_play() else ""
	if id != _shown:
		_shown = id
		for child in get_children():
			child.queue_free()
		var thing := WishThing.view(id, ROOM) if id != "" else null
		if thing != null:
			add_child(thing)
		_was = _ctx.player.state.velocity
	if _shown == "" or delta <= 0.0:
		return
	var speed: Vector3 = _ctx.player.state.velocity
	var pull: Vector3 = (get_parent() as Node3D).global_basis.orthonormalized().inverse() * ((speed - _was) / delta)
	_was = speed
	var left := delta
	while left > 0.0:
		var step := minf(left, STEP_S)
		_rate += (Vector2(pull.z, -pull.x) * PUSH - _swing * STIFF - _rate * DAMP) * step
		_swing += _rate * step
		for axis in 2:
			if _swing[axis] < LEAST[axis] or _swing[axis] > MOST[axis]:
				_swing[axis] = clampf(_swing[axis], LEAST[axis], MOST[axis])
				_rate[axis] *= -0.3
		left -= step
	rotation = Vector3(_swing.x, 0.0, _swing.y)
