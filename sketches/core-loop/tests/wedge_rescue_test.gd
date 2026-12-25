extends SceneTree
# smoke: fixed-fps=60

# A real ball that solid bodies hold fast is set free (core/wedge_rescue.gd), in a park and in an arena.
#   held    without the rescue the ball is stuck for good: under a low deck and in a corner that closes, no way pushed for
#           a second moves it half a metre;
#   freed   with it the ball is out after 4 s of pushing two ways, at 60, 90 and 120 Hz: at rest, on the pad, with room
#           round it, more than 3 m away, on a place it had rolled over;
#   costs   nothing: hull, scrap and the player's view are what they were;
#   seen    in a park the ball goes back in the dark, as one that fell out does, and the picture is clear again within half a
#           second. In an arena the picture stays open. In both it lands with one thump;
#   loose   a ball that comes loose while the picture closes stays where it is, and the picture opens;
#   again   held again at once, it waits for the dark and lands with its thump;
#   boosts  a player who only boosts, ahead and then back, gets out too;
#   round   so does one who pushes ahead, left and right and never tries back, the only way that looks free.
# The rates are run with the ball alone, the park and the arena in the running game.
# PLANT --plant-no-rescue -> [60 Hz, under a low deck: the ball is set free]
# PLANT --plant-near -> [90 Hz, under a low deck: set down more than 3 m away]
# PLANT --plant-rolls -> [60 Hz, under a low deck: lies at rest]
# PLANT --plant-in-the-light -> [in a park, under a low deck: goes back in full dark, the picture clear again within half a second]
# PLANT --plant-loose -> [a ball that comes loose while the picture closes is left alone]
# PLANT --plant-at-once -> [held again right after the picture broke off, it goes back in the dark]
# PLANT --plant-two-ways -> [60 Hz, in a closing corner: ahead, left and right set it free]
# PLANT --plant-hasty -> [60 Hz, under a low deck: not before 4 s, nor long after]

const Rig := preload("res://tests/support/wedge_rig.gd")
const T := preload("res://tests/support/t.gd")
const WedgeRescue := preload("res://src/core/wedge_rescue.gd")

const FallView := preload("res://src/presentation/fall_view.gd")

const DARK_MOST_S := 0.5
const GONE_TICKS := 1
# The rest of the time until it is stuck, and the pause of two seconds after a picture that broke off.
const AHEAD_S := 6.0
# The picture's last tick but one.
const NEARLY_DARK := 0.8
const RATES := [60, 90, 120]
const STUCK_S := 4.0
const LATEST_S := 5.0
const AWAY_M := 3.0


# What the game did before: nothing.
class NoRescue:
	func step(_delta: float, _ctx) -> bool:
		return false


class Ears:
	var live_output := false
	var thumps := 0

	func play_at(_kind: String, _at: Vector3, _db := 0.0, _pitch := 1.0, _bus := "SFX", sound := "") -> bool:
		thumps += int(sound == FallView.THUMP)
		return true


var ears := Ears.new()
var t := T.new("wedge_rescue_test")
var rig: Rig
var _boosted_by_rescue := 0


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
		await _round("%d Hz, in a closing corner" % hz)
	t.check("the rescue itself answers to boosts alone", _boosted_by_rescue > 0, "at %d of %d rates" % [_boosted_by_rescue, RATES.size()])
	Engine.physics_ticks_per_second = usual
	rig.free_all()
	for arena: bool in [false, true]:
		rig = Rig.new(self)
		await rig.boot(arena)
		var where := "in an arena" if arena else "in a park"
		t.eq("%s: the game is there" % where, rig.game.flow.in_arena, arena)
		var view := FallView.new()
		rig.game.add_child(view)
		view.setup(rig.game.flow.fall, rig.player, ears, rig.game)
		for shape: Array in _shapes():
			await _freed("%s, %s" % [where, shape[0]], shape[1])
		if not arena:
			await _comes_loose()
			await _held_again()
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
	# The seconds the picture is not clear, and how dark it was on the last tick.
	var dark := [0.0, 0.0]
	var fall = rig.game.flow.fall if rig.game != null else null
	var dim := func() -> void:
		dark[1] = fall.dark if fall != null else 0.0
		dark[0] += 1.0 / Engine.physics_ticks_per_second if dark[1] > 0.0 else 0.0
	var both := func() -> void:
		watch.call()
		dim.call()
	ears.thumps = 0
	if rig.game != null:
		rig.game.camera.snap(Vector3.FORWARD)
	rig.put(Rig.REST, Vector3.FORWARD * 15.0)
	await rig.push(Rig.AHEAD, 1.2, {}, watch)
	var jammed := rig.at()
	var had := _worth()
	var to: Vector3 = await rig.struggle({}, both)
	var now := _worth()
	var closed: float = dark[1]
	rig.clear()
	if not t.check("%s: the ball is set free" % label, to.is_finite(), "from %s" % jammed):
		return
	# The key is still down when the ball is set down, so it has at most one tick of it.
	var speed: float = rig.player.state.velocity.length()
	t.check("%s: not before 4 s, nor long after" % label, still[0] >= STUCK_S - 0.02 and still[0] <= LATEST_S, "%.2f s" % still[0])
	t.check("%s: set down more than 3 m away" % label, to.distance_to(jammed) > AWAY_M, "%.1f m, at %s" % [to.distance_to(jammed), to])
	t.check("%s: on ground it had rolled over" % label, absf(to.x) < 0.5 and to.z <= 0.5 and to.z > jammed.z and absf(to.y - Rig.REST.y) < 0.1, str(to))
	t.check("%s: hull, scrap and view are what they were" % label, had == now, "%s, now %s" % [had, now])
	for i in roundi(0.5 * Engine.physics_ticks_per_second):
		await rig.tick()
		dim.call()
	if fall != null:
		if rig.game.flow.in_arena:
			t.check("%s: the picture stays open" % label, dark[0] == 0.0, "%.2f s dark" % dark[0])
		else:
			t.check("%s: goes back in full dark, the picture clear again within half a second" % label,
				closed >= NEARLY_DARK and dark[0] <= DARK_MOST_S and fall.dark == 0.0, "%.2f dark on the tick before, %.2f s in all" % [closed, dark[0]])
		t.eq("%s: lands with one thump" % label, ears.thumps, 1)
	t.check("%s: lies at rest" % label, speed < 0.6 and rig.at().distance_to(to) < 0.25, "%.2f m/s, %.2f m on in half a second" % [speed, rig.at().distance_to(to)])
	await rig.push(Rig.RIGHT, 1.0)
	t.check("%s: and rolls again" % label, rig.at().distance_to(to) > 3.0, "%.1f m in a second" % rig.at().distance_to(to))


func _comes_loose() -> void:
	rig.low_deck()
	rig.rescue = _rescue()
	await rig.roll_in()
	var fall = rig.game.flow.fall
	var deck_gone := [false]
	var most := [0.0]
	var watch := func() -> void:
		most[0] = maxf(most[0], fall.dark)
		if fall.dark > 0.0 and not deck_gone[0]:
			deck_gone[0] = true
			rig.lift()
	var to: Vector3 = await rig.struggle({}, watch)
	await rig.wait(0.5)
	rig.clear()
	t.check("a ball that comes loose while the picture closes is left alone", deck_gone[0] and not to.is_finite() and most[0] < 1.0 and fall.dark == 0.0,
		"put at %s, darkest %.2f, now %.2f" % [to, most[0], fall.dark])


func _held_again() -> void:
	rig.low_deck()
	rig.rescue = _rescue()
	await rig.roll_in()
	var fall = rig.game.flow.fall
	# The deck is gone for these many ticks, too short for the ball to move off.
	var gone := [-1]
	var last := [0.0]
	var watch := func() -> void:
		last[0] = fall.dark
		if gone[0] < 0 and fall.dark > 0.0:
			gone[0] = 0
			rig.lift()
		elif gone[0] >= 0 and gone[0] < GONE_TICKS:
			gone[0] += 1
			if gone[0] == GONE_TICKS:
				rig.low_deck()
	ears.thumps = 0
	# Back first and then ahead: pushed ahead it stays under the deck when that comes down again.
	var to: Vector3 = await rig.push(Rig.BACK, 1.5, {}, watch)
	to = to if to.is_finite() else await rig.push(Rig.AHEAD, AHEAD_S, {}, watch)
	rig.clear()
	await rig.wait(0.5)
	t.check("held again right after the picture broke off, it goes back in the dark", gone[0] == GONE_TICKS and to.is_finite() and last[0] >= NEARLY_DARK and ears.thumps == 1,
		"put at %s, %.2f dark on the tick before, %d thumps" % [to, last[0], ears.thumps])


func _round(label: String) -> void:
	rig.closing_corner()
	rig.rescue = _rescue()
	await rig.roll_in()
	var to := Vector3.INF
	for way: Vector2 in [Rig.AHEAD, Rig.LEFT, Rig.RIGHT]:
		if not to.is_finite():
			to = await rig.push(way, 1.8)
	rig.clear()
	t.check("%s: ahead, left and right set it free" % label, to.is_finite())


func _boosts(label: String) -> void:
	rig.low_deck()
	rig.rescue = _rescue()
	var jammed: Vector3 = await rig.roll_in()
	var to := Vector3.INF
	for ahead: bool in [true, false]:
		rig.player.drive_basis = Basis.IDENTITY if ahead else Basis(Vector3.UP, PI)
		for i in 5:
			if not to.is_finite():
				rig.source.press = {"shift_pressed": true}
				to = await rig.push(Vector2.ZERO, 0.5)
	rig.player.drive_basis = Basis.IDENTITY
	rig.clear()
	# A boost back can pull the ball out by itself, when it sits a hair less tight.
	_boosted_by_rescue += int(to.is_finite())
	t.check("%s: boosts alone set it free too" % label, to.is_finite() or rig.at().distance_to(jammed) > AWAY_M, "%s by the rescue" % ("set down" if to.is_finite() else "not"))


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
	if T.plant_active("--plant-in-the-light"):
		return Rig.planted([["if fall != null and not ctx.flow.in_arena and not (fall.may_close() and fall.lost()):", "if false:"]])
	if T.plant_active("--plant-loose"):
		return Rig.planted([["and not _held(ctx) and _wedged(ctx, ball, _going.failed)", ""]])
	if T.plant_active("--plant-at-once"):
		return Rig.planted([["(fall.may_close() and fall.lost())", "fall.lost()"]])
	if T.plant_active("--plant-two-ways"):
		return Rig.planted([["return _all_round(failed) or ", "return "]])
	if T.plant_active("--plant-hasty"):
		return Rig.planted([["const STUCK_S := 4.0", "const STUCK_S := 2.0"]])
	return WedgeRescue.new()
