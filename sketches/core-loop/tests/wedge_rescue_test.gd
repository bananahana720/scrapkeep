extends SceneTree
# smoke: fixed-fps=60

# A real ball that solid bodies hold fast is set free (core/wedge_rescue.gd), in a park and in an arena.
#   held    without the rescue the ball is stuck for good: under a low deck and in a corner that closes, no way pushed for
#           a second moves it half a metre;
#   freed   with it the ball is out after 4 s of pushing two ways, at 60, 90 and 120 Hz: at rest, on the pad, with room
#           round it, more than 3 m away, on a place it had rolled over;
#   costs   nothing: hull, scrap and the player's view are what they were;
#   boosts  a player who only boosts, ahead and then back, gets out too.
# The rates are run with the ball alone, the park and the arena in the running game.
# PLANT --plant-no-rescue -> [60 Hz, under a low deck: the ball is set free]
# PLANT --plant-near -> [60 Hz, under a low deck: set down more than 3 m away]
# PLANT --plant-rolls -> [60 Hz, under a low deck: lies at rest]
# PLANT --plant-hasty -> [60 Hz, under a low deck: not before 4 s, nor long after]

const Rig := preload("res://tests/support/wedge_rig.gd")
const T := preload("res://tests/support/t.gd")
const WedgeRescue := preload("res://src/core/wedge_rescue.gd")

const RATES := [60, 90, 120]
const STUCK_S := 4.0
const LATEST_S := 5.0
const AWAY_M := 3.0


# What the game did before: nothing.
class NoRescue:
	func step(_delta: float, _ctx) -> bool:
		return false


var t := T.new("wedge_rescue_test")
var rig: Rig


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var usual := Engine.physics_ticks_per_second
	rig = Rig.new(self)
	rig.light()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for shape: Array in _shapes():
			await _held("%d Hz, %s" % [hz, shape[0]], shape[1])
			await _freed("%d Hz, %s" % [hz, shape[0]], shape[1])
		await _boosts("%d Hz" % hz)
	Engine.physics_ticks_per_second = usual
	rig.free_all()
	for arena: bool in [false, true]:
		rig = Rig.new(self)
		await rig.boot(arena)
		var where := "in an arena" if arena else "in a park"
		t.eq("%s: the game is there" % where, rig.game.flow.in_arena, arena)
		for shape: Array in _shapes():
			await _freed("%s, %s" % [where, shape[0]], shape[1])
		rig.free_all()
	quit(t.verdict())


func _shapes() -> Array:
	return [["under a low deck", rig.low_deck], ["in a closing corner", rig.closing_corner]]


func _held(label: String, build: Callable) -> void:
	build.call()
	rig.rescue = NoRescue.new()
	var jammed: Vector3 = await rig.roll_in()
	var far := 0.0
	for way: Vector2 in [Rig.AHEAD, Rig.BACK, Rig.RIGHT, Rig.LEFT, Rig.BACK]:
		await rig.push(way, 1.0)
		far = maxf(far, rig.at().distance_to(jammed))
	rig.clear()
	t.check("%s: without the rescue the ball is stuck" % label, far < 0.5, "moved %.2f m in 5 s" % far)


func _freed(label: String, build: Callable) -> void:
	build.call()
	rig.rescue = _rescue()
	var still := [0.0, rig.at()]
	var watch := func() -> void:
		if rig.at().distance_to(still[1]) >= 0.5:
			still[0] = 0.0
			still[1] = rig.at()
		still[0] += 1.0 / Engine.physics_ticks_per_second
	if rig.game != null:
		rig.game.camera.snap(Vector3.FORWARD)
	rig.put(Rig.REST, Vector3.FORWARD * 15.0)
	await rig.push(Rig.AHEAD, 1.2, {}, watch)
	var jammed := rig.at()
	var had := _worth()
	var to: Vector3 = await rig.struggle({}, watch)
	var now := _worth()
	rig.clear()
	if not t.check("%s: the ball is set free" % label, to.is_finite(), "from %s" % jammed):
		return
	# The key is still down when the ball is set down, so it has at most one tick of it.
	var speed: float = rig.player.state.velocity.length()
	t.check("%s: not before 4 s, nor long after" % label, still[0] >= STUCK_S - 0.02 and still[0] <= LATEST_S, "%.2f s" % still[0])
	t.check("%s: set down more than 3 m away" % label, to.distance_to(jammed) > AWAY_M, "%.1f m, at %s" % [to.distance_to(jammed), to])
	t.check("%s: on ground it had rolled over" % label, absf(to.x) < 0.5 and to.z <= 0.5 and to.z > jammed.z and absf(to.y - Rig.REST.y) < 0.1, str(to))
	t.check("%s: hull, scrap and view are what they were" % label, had == now, "%s, now %s" % [had, now])
	await rig.wait(0.5)
	t.check("%s: lies at rest" % label, speed < 0.6 and rig.at().distance_to(to) < 0.25, "%.2f m/s, %.2f m on in half a second" % [speed, rig.at().distance_to(to)])
	await rig.push(Rig.RIGHT, 1.0)
	t.check("%s: and rolls again" % label, rig.at().distance_to(to) > 3.0, "%.1f m in a second" % rig.at().distance_to(to))


func _boosts(label: String) -> void:
	rig.low_deck()
	rig.rescue = _rescue()
	await rig.roll_in()
	var to := Vector3.INF
	for ahead: bool in [true, false]:
		rig.player.drive_basis = Basis.IDENTITY if ahead else Basis(Vector3.UP, PI)
		for i in 5:
			if not to.is_finite():
				rig.source.press = {"shift_pressed": true}
				to = await rig.push(Vector2.ZERO, 0.5)
	rig.player.drive_basis = Basis.IDENTITY
	rig.clear()
	t.check("%s: boosts alone set it free too" % label, to.is_finite())


func _worth() -> Array:
	if rig.game == null:
		return []
	return [rig.game.run.hp, rig.game.run.scrap, rig.game.camera.yaw, rig.game.camera.pitch]


func _rescue() -> Object:
	if T.plant_active("--plant-no-rescue"):
		return NoRescue.new()
	if T.plant_active("--plant-near"):
		return Rig.planted([["const AWAY_M := 3.0", "const AWAY_M := 0.0"], ["const ROOM_M := 0.3", "const ROOM_M := 0.0"], ["const ROLLING_MPS := 3.0", "const ROLLING_MPS := 0.0"],
			["const APART_M := 2.0", "const APART_M := 0.1"]])
	if T.plant_active("--plant-rolls"):
		return Rig.planted([["player.reset_to(to, Vector3.ZERO)", "player.reset_to(to, Vector3.BACK * 9.0)"]])
	if T.plant_active("--plant-hasty"):
		return Rig.planted([["const STUCK_S := 4.0", "const STUCK_S := 2.0"]])
	return WedgeRescue.new()
