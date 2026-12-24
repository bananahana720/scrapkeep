# smoke: timeout=300s fixed-fps=60 (the real Pit, the real ball, headless)
extends SceneTree

# A skip of the Pit's hoist goes down or comes up with a ball anywhere in its place: every two metres over its whole
# footprint and a metre round it, on the iron or on the ground beside it, lying or rolling, with no key and with each key.
# So does one put on the ground where the iron stands. The ball is never pushed into the ground, so the park's net is
# never needed, never pinched by the rising iron, not hit by it, and in the open soon.
# After `--`: a rate, `skip0` or `skip1`, any of WAYS with _ for a blank, and `lies`, `keys` or `rolls`, or `roll_in` with a way up, or `seam`
# for the crest where a skip meets its ramp; `ramp` for the ramps alone.
# What is not named runs in full. With nothing named it is the short form, UNNAMED.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")

const RATES := [60, 90, 120]
const EVERY := 2
const ROUND := 1.0
# From here to there, metres out: the skip's place, and the crest where the skip's filling goes on under its ramp.
const PLACE := [Rig.LIP - ROUND, Rig.CREST + ROUND, EVERY]
const SEAM := [Rig.CREST - 2.0, Rig.CREST + 8.0, 1]
const ROLL := 10.0
const REST := 1.05
# The blow comes this long after the ball is there, and the skip is down in as long as a hard blow takes.
const BLOW := 0.2
# How far down the skip is, as a share, before and after, and how long that takes: struck down, back up as the other
# skip takes the load, back up as the cage sinks home. `set in` is struck down on a ball where no ball can be.
const WAYS := {"down": [0.0, 1.0, 0.3], "up fast": [1.0, 0.0, Hoist.SKIP_DROP / Hoist.SKIP_RETURN], "up slow": [1.0, 0.0, Hoist.LEVEL / Hoist.SINK],
	"set in": [0.0, 1.0, 0.3]}
# `lies` and `rolls` without a key, `keys` lies and takes the other keys in turn.
const HOWS := ["lies", "keys", "rolls"]
const UNNAMED := ["60", "skip1", "down", "lies", "ramp"]
# The middle of a ball on the iron is a radius over it. Nearer for this long and the rising iron has it pinched.
const PINCHED := 0.5
const PINCHED_SECONDS := 1.0
# In the open for this long after the skip has stopped, it is left alone.
const LEFT := 0.5
# Balls rolled in: from so many sides, this fast, and there so long before (-) or after (+) the skip starts to rise.
const IN_SIDES := 8
const IN_SPEEDS := [5.0, 10.0, 20.0]
const ARRIVES := [-0.4, 0.0, 0.4]
const RUN_UP := 6.0
const OPEN_SECONDS := 3.0
const FELL := 1.05
# Speed it may be given, on top of what it had and what it falls.
const GENTLE := 12.0
const INSIDE := 0.2
const IN_RAMP := [Vector2(43.02, 15.77), Vector2(43.0, 0.0), Vector2(52.0, 9.0)]
const KEYS := ["ahead", "back", "left", "right", "jump", "boost"]

var t := T.new("pit_under_test")
var game
var player
var pit


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if t.check("the Pit stands its hoist", pit != null):
		var rate := Engine.physics_ticks_per_second
		for hz: int in _named(RATES):
			Engine.physics_ticks_per_second = hz
			for name: String in _named(["skip0", "skip1"]):
				if "ramp" in _parts():
					await _in_ramp(int(name.right(1)), hz)
				if _parts() == PackedStringArray([str(hz), "ramp"]):
					continue
				for way: String in WAYS.keys().filter(func(one: String) -> bool: return one.replace(" ", "_") in _parts()):
					if "roll_in" in _parts():
						await _roll_in(int(name.right(1)), way, hz)
						continue
					if "seam" in _parts():
						await _all(int(name.right(1)), way, "lies", hz, SEAM)
						continue
					for how: String in _named(HOWS):
						await _all(int(name.right(1)), way, how, hz, PLACE)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


static func _parts() -> PackedStringArray:
	return PackedStringArray(UNNAMED) if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()


static func _named(all: Array) -> Array:
	var parts := _parts()
	var named := all.filter(func(one) -> bool: return str(one) in parts)
	return all if named.is_empty() else named


func _all(skip: int, move: String, how: String, hz: int, places: Array) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var told := Told.new()
	for r in range(int(places[0]), int(places[1]) + 1, int(places[2])):
		var reach := int(Rig.HALF_WIDTH + 7.0 + ROUND)
		for off in range(-reach, reach + 1, EVERY):
			var key: String = KEYS[told.tried % KEYS.size()] if how == "keys" else "none"
			var way := (out if told.tried % 2 == 0 else side).rotated(Vector3.UP, PI * float(told.tried / 2 % 2))
			var at: Vector3 = pit.rig.global_position + out * r + side * off
			await _stand(skip, WAYS[move][0])
			at.y = (game.ctx.terrain.height(at.x, at.z) if move == "set in" else pit.rig.ground.height(at.x, at.z)) + REST
			await _one(skip, move, BLOW, at, way, ROLL if how == "rolls" else 0.0, key, told, "%d out %+d beside, key %s" % [r, off, key])
	_judge(told, "skip %d %s, %s%s, at %d Hz" % [skip, move, how, " at the crest" if places == SEAM else "", hz])


# Balls rolled in over the lowered skip's edge, there shortly before it starts to rise, as it starts and shortly after.
func _roll_in(skip: int, move: String, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var middle: Vector3 = pit.rig.global_position + out * (Rig.LIP + Rig.CREST) * 0.5
	var told := Told.new()
	for k in IN_SIDES:
		var way := out.rotated(Vector3.UP, TAU * k / IN_SIDES)
		# From here it has RUN_UP to go to the edge of the skip's place.
		var edge := minf((Rig.CREST - Rig.LIP) * 0.5 / maxf(absf(way.dot(out)), 0.01), (Rig.HALF_WIDTH + 7.0) / maxf(absf(way.dot(side)), 0.01))
		for speed: float in IN_SPEEDS:
			for late: float in ARRIVES:
				var at := middle - way * (edge + RUN_UP)
				await _stand(skip, WAYS[move][0])
				at.y = pit.rig.ground.height(at.x, at.z) + REST
				await _one(skip, move, maxf(0.0, RUN_UP / speed - late), at, way, speed, "ahead", told, "from %d deg at %.0f m/s, %+.1f s to the rise" % [k * 360 / IN_SIDES, speed, late])
	_judge(told, "skip %d %s, rolled in, at %d Hz" % [skip, move, hz])


class Told:
	var tried := 0
	var sunk := []
	var kept := []
	var hit := []
	var pinched := []
	var deepest := -INF
	var given := 0.0
	var longest := 0.0


# One ball while the skip moves, `wait` seconds after it is there. Its height is read every tick, wherever it is.
func _one(skip: int, move: String, wait: float, at: Vector3, way: Vector3, speed: float, key: String, told: Told, said: String) -> void:
	var hz := Engine.physics_ticks_per_second
	var from: float = WAYS[move][0]
	var to: float = WAYS[move][1]
	var seconds: float = WAYS[move][2]
	told.tried += 1
	_hold(key)
	player.reset_to(at, way * speed)
	game.camera.snap(way)
	var deep := -INF
	var free_at := -1.0
	var pinch := 0.0
	var longest_pinch := 0.0
	var top := speed
	var highest := at.y
	for i in roundi((wait + seconds + OPEN_SECONDS) * hz):
		var clock := float(i) / hz
		_place(skip, lerpf(from, to, clampf((clock - wait) / seconds, 0.0, 1.0)))
		await physics_frame
		var ball: Vector3 = player.shown_position()
		highest = maxf(highest, ball.y)
		deep = maxf(deep, game.ctx.terrain.height(ball.x, ball.z) - ball.y)
		# What its own fall and its own keys give it is not the skip's doing.
		if key == "none":
			top = maxf(top, sqrt(maxf(0.0, player.body().linear_velocity.length_squared() - 2.0 * Hoist.FALL * maxf(0.0, highest - ball.y))))
		var iron: float = pit.rig.surface(ball.x, ball.z)
		if iron - ball.y > INSIDE:
			free_at = -1.0
		elif free_at < 0.0:
			free_at = clock
		pinch = pinch + 1.0 / hz if iron - ball.y > -PINCHED else 0.0
		longest_pinch = maxf(longest_pinch, pinch)
		if free_at >= 0.0 and pinch == 0.0 and clock > maxf(free_at, wait + seconds) + LEFT:
			break
	told.deepest = maxf(told.deepest, deep)
	told.longest = maxf(told.longest, free_at)
	told.given = maxf(told.given, top - speed)
	if deep > FELL:
		told.sunk.append("%s: %.1f m" % [said, deep])
	if free_at < 0.0:
		told.kept.append(said)
	if longest_pinch > PINCHED_SECONDS:
		told.pinched.append("%s: %.1f s" % [said, longest_pinch])
	if top - speed > GENTLE:
		told.hit.append("%s: %.1f m/s" % [said, top - speed])


func _judge(told: Told, which: String) -> void:
	t.check("%s: never pushed into the ground" % which, told.sunk.is_empty(), _few(told.sunk, told.tried))
	t.check("%s: in the open again" % which, told.kept.is_empty(), _few(told.kept, told.tried))
	t.check("%s: never pinched" % which, told.pinched.is_empty(), _few(told.pinched, told.tried))
	t.check("%s: not hit by it" % which, told.hit.is_empty(), _few(told.hit, told.tried))
	print("UNDER %s: %d balls, %.2f m under the ground at deepest (its middle), in the open after %.1f s at most, given %.1f m/s at most" % [which, told.tried, told.deepest, told.longest, told.given])


# A ball set into a ramp's bank, where the empty shell once kept it, comes out.
func _in_ramp(ramp: int, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[ramp]
	var side: Vector3 = out.cross(Vector3.UP)
	var kept := []
	var tried := 0
	for place: Vector2 in IN_RAMP:
		for hand in [-1.0, 1.0]:
			for key: String in ["none", "ahead", "back"]:
				tried += 1
				var at: Vector3 = pit.rig.global_position + out * place.x + side * place.y * hand
				at.y = game.ctx.terrain.height(at.x, at.z) + REST
				_hold(key)
				player.reset_to(at)
				game.camera.snap(out)
				for i in roundi(OPEN_SECONDS * hz):
					_place(ramp, 0.0)
					await physics_frame
				var ball: Vector3 = player.shown_position()
				var free: bool = pit.rig.surface(ball.x, ball.z) - ball.y <= INSIDE and game.ctx.terrain.height(ball.x, ball.z) - ball.y <= FELL
				print("RAMP %d ball set at (%.2f, %.2f, %.2f), key %s: %s, last at %s" % [ramp, at.x, at.y, at.z, key, "out" if free else "KEPT", ball.snappedf(0.1)])
				if not free:
					kept.append("%.1f out %+.1f beside, key %s" % [place.x, place.y * hand, key])
	t.check("ramp %d lets out a ball that was set into it, at %d Hz" % [ramp, hz], kept.is_empty(), _few(kept, tried))


static func _few(bad: Array, of: int) -> String:
	return "%d of %d: %s" % [bad.size(), of, "; ".join(PackedStringArray(bad.slice(0, 6)))]


func _hold(key: String) -> void:
	player.source.hold = {"ahead": {"move": Vector2(0, 1)}, "back": {"move": Vector2(0, -1)}, "left": {"move": Vector2(-1, 0)},
		"right": {"move": Vector2(1, 0)}, "boost": {"move": Vector2(0, 1), "shift_held": true}, "jump": {"jump_held": true}}.get(key, {})
	if key == "jump":
		player.source.press["jump_pressed"] = true
	elif key == "boost":
		player.source.press["shift_pressed"] = true


func _place(skip: int, share: float) -> void:
	pit.hoist.last_skip = skip
	pit.hoist.height = Hoist.LEVEL * share
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0
	pit.hoist.idle = 0.0
	pit.ore.clear()


func _stand(skip: int, share: float) -> void:
	for i in Engine.physics_ticks_per_second:
		_place(skip, share)
		await physics_frame
		if absf(pit.hoist.drops[skip] - share * Hoist.SKIP_DROP) < 0.01:
			break
