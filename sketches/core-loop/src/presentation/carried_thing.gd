extends Node3D

const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const Kit := preload("res://src/world/camp_kit.gd")

# The thing somebody in Camp wished for, hanging behind the ball's left flank. It swings with the ball and does
# nothing else: no weight, no body, nothing a hit could take away.

# The hook it hangs on, and the room it has, on the part of the ball that stays level: beside the glass behind the pilot,
# under the arms, and clear of the dust on the ground.
const HOOK := Vector3(-1.10, 0.15, 0.90)
const ROOM := Vector3(0.62, 0.72, 0.55)
# Where the hook's iron sits on the shell, as a part of the way out to it.
const FOOT := 0.70
# A seat shows its pan to whoever looks from behind.
const SEAT_LEAN := 0.55
const SEAT_BACK := 0.2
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
var _arm: Node3D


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
		_arm = null
		for child in get_children():
			child.queue_free()
		var thing := WishThing.view(id, ROOM, true, true) if id != "" else null
		if thing != null:
			WishThing.add_edge(thing)
			if WishThing.is_seat(id):
				thing.rotation.x = SEAT_LEAN
				thing.position.z = SEAT_BACK
			add_child(thing)
			_arm = _add_arm()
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
	# The thing swings, the iron that holds it does not.
	if _arm != null:
		_arm.basis = basis.inverse()


func _add_arm() -> Node3D:
	var iron := Kit.new()
	var foot := HOOK * (FOOT - 1.0)
	var out := HOOK.normalized()
	iron.rod(foot, Vector3.ZERO, 0.035, "iron", 8)
	iron.rod(foot - out * 0.03, foot + out * 0.03, 0.10, "iron", 8)
	iron.rod(Vector3.LEFT * 0.03, Vector3.RIGHT * 0.03, 0.06, "iron", 8)
	var arm := iron.finish(self, "Arm")
	for part: MeshInstance3D in arm.get_children():
		part.material_override = Kit.carried("iron")
	return arm
