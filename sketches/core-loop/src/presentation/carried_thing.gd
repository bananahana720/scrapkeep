extends Node3D

const Wishes := preload("res://src/core/camp_wishes.gd")
const WishThing := preload("res://src/world/wish_thing.gd")
const Kit := preload("res://src/world/camp_kit.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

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
# The moment it is taken: it leaps from its post to the ball, lands there as large as it stood in the park, and shrinks to
# its place under a star of light, with a ring round the ball and a bell. Nothing stops for it.
const LEAP_S := 0.3
const LEAP_M := 6.0
const LEAP_HIGH_M := 1.2
const LAND_S := 1.4
const LARGE := 2.4
const RING_M := Vector2(1.2, 5.0)
const RING_S := 0.6
const BELL_DB := 3.0

var _ctx
var _shown := ""
var _swing := Vector2.ZERO
var _rate := Vector2.ZERO
var _was := Vector3.ZERO
var _arm: Node3D
var _thing: Node3D
var _home := Vector3.ZERO
var _star: MeshInstance3D
var _from := Vector3.ZERO
# Seconds since it was taken, or less than nothing when there is no such moment.
var _moment := -1.0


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


# Whether it is on its way to its place right now.
func arriving() -> bool:
	return _moment >= 0.0


func _process(delta: float) -> void:
	# The run keeps it noted until the next one starts, so off the course the ball shows nothing.
	var id := Wishes.carried(_ctx.run) if _ctx.flow.in_play() else ""
	if id != _shown:
		_shown = id
		_arm = null
		_thing = null
		_star = null
		_moment = -1.0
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
			_thing = thing
			_home = thing.position
			_take()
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
	if arriving():
		_arrive(delta)


func _take() -> void:
	var game = _ctx.get("root")
	var post: Vector3 = game.world.wish.left_from() if game != null else Vector3.INF
	if post == Vector3.INF:
		return
	_from = (post - global_position).limit_length(LEAP_M)
	_moment = 0.0
	_star = WishThing.add_flash(self)
	_arrive(0.0)


# How large it is, and how bright its star, so long after it was taken.
static func moment(age: float, still: bool) -> Dictionary:
	var landed := clampf((age - LEAP_S) / LAND_S, 0.0, 1.0)
	if still:
		return {"way": 1.0, "large": 1.0, "bright": WishThing.GLEAM if landed < 1.0 else 0.0}
	return {"way": smoothstep(0.0, LEAP_S, age), "large": lerpf(LARGE, 1.0, smoothstep(0.55, 1.0, landed)),
		"bright": FlashGuard.info(1.0 - landed) if age >= LEAP_S else 0.0}


func _arrive(delta: float) -> void:
	var before := _moment
	_moment += delta
	var now := moment(_moment, MotionPrefs.reduced_motion)
	var way: float = now.way
	_thing.scale = Vector3.ONE * float(now.large)
	# It hangs from its top: while it is large it is lifted, so that its foot stays clear of the ground.
	var lift := float(_thing.get_meta("high")) * (float(now.large) - 1.0) * way
	_thing.position = _home + global_basis.inverse() * (_from * (1.0 - way) + Vector3.UP * (LEAP_HIGH_M * sin(way * PI) + lift))
	WishThing.shine(_star, _thing, now.bright)
	if before < LEAP_S and _moment >= LEAP_S:
		_land()
	if _moment >= LEAP_S + LAND_S:
		_moment = -1.0
		_star.queue_free()
		_star = null


func _land() -> void:
	var presentation = _ctx.root.presentation
	if presentation == null:
		return
	var ball: Vector3 = _ctx.player.shown_position()
	presentation.vfx.glyph("reward_rare", ball, RING_M.x, RING_M.y, RING_S, Vector3.ZERO, "ring", WishThing.FLASH)
	presentation.audio.play("bay_bell", BELL_DB, 1.0, "SFX", "bay_bell_ring", 2)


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
