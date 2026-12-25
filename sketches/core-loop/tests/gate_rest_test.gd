# smoke: fixed-fps=60 timeout=600s (three clocks on made ground, then six parks)
extends SceneTree

# A ball at rest after the win gets its gates, and by its own choice only: none stands on the line the player looks along,
# where rolling off straight ahead would take a card. A pause is no rest. And whoever has earned many parts on top gets as
# many gates as the place holds, the earned ones among them, never none. On a slope both posts reach the ground.
#
# PLANT --plant-no-gap -> [60 Hz: 5 s of pause are no rest]
# PLANT --plant-look-aside -> [60 Hz: no gate stands on the look's own line]

const Continued := preload("res://tests/support/continued_run.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Parts := preload("res://src/build/parts.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const IDS := ["fan_spread", "runner_overclock", "riveted_shell"]
const PARKS := 6
const MANY := [4, 5, 6, 7, 8, 9]
const LOOK := Vector3(0.0, 0.0, -1.0)
const PAUSE_S := 5.0

var _t := T.new("gate_rest_test")
var _c


# Level ground with a steep bank: it rises from `from_m` before the ball on, over the angles from `left` to `right`.
class Bank:
	var from_m := 0.0
	var left := 0.0
	var right := 0.0

	func height(x: float, z: float) -> float:
		var round_deg := rad_to_deg(atan2(x, -z))
		return maxf(0.0, Vector2(x, z).length() - from_m) * 2.0 if round_deg > left and round_deg < right else 0.0

	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, height(x, z) + lift, z)


# Ground that falls to one side.
class Slope:
	const FALLS := 0.3

	func height(x: float, _z: float) -> float:
		return x * FALLS

	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, height(x, z) + lift, z)


func _initialize() -> void:
	if _t.refused:
		return
	_c = Continued.new(self, "gate_rest_test")
	_run.call_deferred()


func _run() -> void:
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pause(hz)
		await _look_line(hz)
	_piers()
	Engine.physics_ticks_per_second = 90
	await _c.start(1)
	for stage in range(1, PARKS + 1):
		await _many(stage)
	_c.close()
	quit(_t.verdict())


func _gates(from_m: float, left: float, right: float, ids: Array = IDS) -> RewardGates:
	var bank := Bank.new()
	bank.from_m = from_m
	bank.left = left
	bank.right = right
	var gates := RewardGates.new()
	root.add_child(gates)
	gates.setup(bank)
	gates.open(ids, Vector3.ZERO, LOOK)
	return gates


# Seconds of play until the gates stand, with a pause after `before_s`, INF for never.
func _stands_after(gates: RewardGates, before_s: float, pause_s: float, hz: int) -> float:
	for i in 6 * hz:
		if gates.is_open():
			return float(i) / hz
		if i == roundi(before_s * hz):
			for k in roundi(pause_s * hz):
				await physics_frame
				if T.plant_active("--plant-no-gap"):
					gates.step(Vector3.ZERO, LOOK)
		await physics_frame
		gates.step(Vector3.ZERO, LOOK)
	return INF


func _pause(hz: int) -> void:
	var gates := _gates(5.0, -120.0, 120.0)
	_t.check("%d Hz: (premise) no place in view" % hz, not gates.is_open())
	var plain := await _stands_after(gates, 0.0, 0.0, hz)
	gates.free()
	gates = _gates(5.0, -120.0, 120.0)
	var paused := await _stands_after(gates, 1.0, PAUSE_S, hz)
	gates.free()
	_t.check("%d Hz: a ball at rest gets its gates after about 3 s" % hz, plain >= 3.0 and plain < 4.0, str(plain))
	_t.check("%d Hz: %.0f s of pause are no rest" % [hz, PAUSE_S], absf(paused - plain) < 0.3, "%.2f s of play, %.2f s without a pause" % [paused, plain])


func _look_line(hz: int) -> void:
	var on_line: Array[String] = []
	var stood := 0
	for left: float in [-60.0, -40.0, -25.0, -12.0]:
		for right: float in [12.0, 25.0, 40.0, 60.0]:
			for from_m: float in [9.0, 13.0, 17.0, 21.0]:
				var gates := _gates(from_m, left, right)
				if gates.is_open():
					gates.free()
					continue
				for i in 5 * hz:
					if gates.is_open():
						break
					await physics_frame
					gates.step(Vector3.ZERO, LOOK)
				stood += int(gates.is_open())
				var look := LOOK.rotated(Vector3.UP, deg_to_rad(60.0 if T.plant_active("--plant-look-aside") else 0.0))
				for offer: Dictionary in gates.offers:
					if RewardGates.on_course(offer["at"], Vector3.ZERO, look):
						on_line.append("bank %s to %s from %s m: %s" % [left, right, from_m, offer["at"].round()])
				gates.free()
	_t.check("%d Hz: (premise) a ball at rest got its gates on many grounds" % hz, stood >= 5, str(stood))
	_t.eq("%d Hz: no gate stands on the look's own line" % hz, on_line.slice(0, 4), [])


# Every post stands on the ground, the lower one of an arch on a slope too.
func _piers() -> void:
	var gates := RewardGates.new()
	root.add_child(gates)
	var slope := Slope.new()
	gates.setup(slope)
	gates.open(["fan_spread"], Vector3.ZERO, LOOK)
	var hangs: Array[String] = []
	var posts := gates.find_children("Post?", "MeshInstance3D", true, false)
	for post: MeshInstance3D in posts:
		var at := post.global_position
		var foot: float = (post.global_transform * post.get_aabb()).position.y
		for pier: MeshInstance3D in gates.find_children("Pier?", "MeshInstance3D", true, false):
			var box := pier.global_transform * pier.get_aabb()
			if box.grow(0.1).has_point(at):
				foot = minf(foot, box.position.y)
		if foot > slope.height(at.x, at.z) + 0.06:
			hangs.append("%s: %.2f m over the ground" % [at.round(), foot - slope.height(at.x, at.z)])
	gates.free()
	_t.check("both posts stand on a slope", posts.size() == 2 and hangs.is_empty(), str(hangs))


func _many(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	var tag := "%s: " % game.ctx.terrain.map().park.map
	game.flow.unseal()
	var gates = game.build.gates
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if gates.is_open() and gates.visible:
			break
	if not _t.check(tag + "(premise) the gates stand", gates.is_open(), game.flow.state_name()):
		return
	var all: Array = Parts.offer_pool("", ["common", "rare"]).slice(0, MANY[-1])
	var stood: Array[int] = []
	for count: int in MANY:
		var ids := all.slice(0, count)
		gates.close()
		gates.open(ids, game.player.shown_position(), LOOK)
		var got: Array = gates.offers.map(func(offer: Dictionary) -> String: return offer["part_id"])
		stood.append(got.size())
		_t.check(tag + "%d parts: at least the park's own number of gates, and the ones earned on top" % count, got.size() >= 4 and got == ids.slice(count - got.size()), str(got))
	print("MANY %s asked %s stood %s" % [tag, MANY, stood])
