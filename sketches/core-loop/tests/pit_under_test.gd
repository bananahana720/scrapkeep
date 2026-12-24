# smoke: timeout=300s fixed-fps=60 (the real Pit, the real ball, headless)
extends SceneTree

# A skip of the Pit's hoist goes down or comes up with a ball anywhere in its place: every two metres over its whole
# footprint and a metre round it, on the iron or on the ground beside it, lying or rolling, with no key and with each key.
# So does one put on the ground where the iron stands. The ball is never pushed into the ground, so the park's net is
# never needed, never pinched by the rising iron, not hit by it, and in the open soon.
# After `--`: a rate, `skip0` or `skip1`, any of WAYS with _ for a blank, and `lies`, `keys` or `rolls`; `ramp` for the ramps alone.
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
const OPEN_SECONDS := 3.0
const FELL := 1.05
# Speed it may be given, on top of what it had and what it falls.
const GENTLE := 12.0
const INSIDE := 0.2
const IN_RAMP := [Vector2(43.0, 15.8), Vector2(43.0, 0.0), Vector2(52.0, 9.0)]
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
					for how: String in _named(HOWS):
						await _all(int(name.right(1)), way, how, hz)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


static func _parts() -> PackedStringArray:
	return PackedStringArray(UNNAMED) if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()


static func _named(all: Array) -> Array:
	var parts := _parts()
	var named := all.filter(func(one) -> bool: return str(one) in parts)
	return all if named.is_empty() else named


func _all(skip: int, move: String, how: String, hz: int) -> void:
	var from: float = WAYS[move][0]
	var to: float = WAYS[move][1]
	var seconds: float = WAYS[move][2]
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var sunk := []
	var kept := []
	var hit := []
	var pinched := []
	var tried := 0
	var most := 0.0
	var longest := 0.0
	for r in range(int(Rig.LIP - ROUND), int(Rig.CREST + ROUND) + 1, EVERY):
		var reach := int(Rig.HALF_WIDTH + 7.0 + ROUND)
		for off in range(-reach, reach + 1, EVERY):
			var key: String = KEYS[tried % KEYS.size()] if how == "keys" else "none"
			tried += 1
			var at: Vector3 = pit.rig.global_position + out * r + side * off
			await _set(skip, from)
			at.y = (game.ctx.terrain.height(at.x, at.z) if move == "set in" else pit.rig.ground.height(at.x, at.z)) + REST
			var way := (out if tried % 2 == 0 else side).rotated(Vector3.UP, PI * float(tried % 4 / 2))
			var start := way * ROLL if how == "rolls" else Vector3.ZERO
			_hold(key)
			player.reset_to(at, start)
			game.camera.snap(way)
			var deep := -INF
			var free_at := -1.0
			var pinch := 0.0
			var longest_pinch := 0.0
			var top := start.length()
			var highest := at.y
			for i in roundi((BLOW + seconds + OPEN_SECONDS) * hz):
				_place(skip, lerpf(from, to, clampf((float(i) / hz - BLOW) / seconds, 0.0, 1.0)))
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
					free_at = float(i) / hz
				pinch = pinch + 1.0 / hz if iron - ball.y > -PINCHED else 0.0
				longest_pinch = maxf(longest_pinch, pinch)
				if free_at >= 0.0 and pinch == 0.0 and float(i) / hz > maxf(free_at, BLOW + seconds) + LEFT:
					break
			var said := "%d out %+d beside, key %s" % [r, off, key]
			if deep > FELL:
				sunk.append("%s: %.1f m" % [said, deep])
			if free_at < 0.0:
				kept.append(said)
			if longest_pinch > PINCHED_SECONDS:
				pinched.append("%s: %.1f s" % [said, longest_pinch])
			longest = maxf(longest, free_at)
			most = maxf(most, top - start.length())
			if top - start.length() > GENTLE:
				hit.append("%s: %.1f m/s" % [said, top - start.length()])
	var which := "skip %d %s, %s, at %d Hz" % [skip, move, how, hz]
	t.check("%s: never pushed into the ground" % which, sunk.is_empty(), _few(sunk, tried))
	t.check("%s: in the open again" % which, kept.is_empty(), _few(kept, tried))
	t.check("%s: never pinched" % which, pinched.is_empty(), _few(pinched, tried))
	t.check("%s: not hit by it" % which, hit.is_empty(), _few(hit, tried))
	print("UNDER %s: %d places, open after %.1f s at most, given %.1f m/s at most" % [which, tried, longest, most])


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


func _set(skip: int, share: float) -> void:
	for i in Engine.physics_ticks_per_second:
		_place(skip, share)
		await physics_frame
		if absf(pit.hoist.drops[skip] - share * Hoist.SKIP_DROP) < 0.01:
			break
