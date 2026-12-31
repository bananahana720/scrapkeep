# smoke: timeout=300s fixed-fps=90 (the real Pit, the real ball, headless)
extends SceneTree

# No ball gets under a skip or a ramp of the Pit's hoist and none is pressed into the ground: with the skip up, down,
# half way, on its way down and on its way back, from twelve sides, at the speeds of a tube too, and lying beside it as it moves.
# A player who holds the keys is off it within OUT_SECONDS.
# After `--`: `60`, `90` or `120` for the tick rate, `skip0` or `skip1`, `5` to `70` for the speed, `wait` for
# the balls that lie beside the skip, `left` or `right` of it, `solid` for the look inside the iron,
# `door` for the ball in the corner a slowly rising skip closes, `room` for balls put where there was room under the plate once.
# A rate, a skip or a side that is not named runs in full. With nothing named it is the short form, UNNAMED, shared by
# the files in SHARES.

const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")

const RATES := [60, 90, 120]
const UNNAMED := ["90", "solid", "room", "door", "70"]
# With nothing named, the skip and the parts each file plays.
const SHARES := {
	"pit_trap_test": [0, ["solid", "room", "70"]],
	"pit_trap_door_test": [0, ["door"]],
	"pit_trap_other_test": [1, ["solid", "room", "70"]],
	"pit_trap_other_door_test": [1, ["door"]],
}
const SPEEDS := [5, 12, 20, 30, 45, 70]
# At these speeds, out of a tube or a boost, it comes from the shaft and square to the lane, along the floor and from above.
const FAST := 45
const FAST_SIDES := [0, 3]
const DIVE := 12.0
# A ball that lies there is lifted off by the skip, not hit by it: no more speed than this in any BEAT, its own fall
# down the bank included.
const GENTLE := 8.0
const BEAT := 0.1
# The deck and the cage in it end well inside this many metres from the hub.
const SHAFT := 16
const SIDES := 12
const START := 18.0
const PLACES := ["up", "down", "half", "sinking", "rising", "sinking home", "beaten"]
const REST := 1.05
const OUT_SECONDS := 5.0
# The ball goes straight on for this long, then the player steers for the nearer side.
const STRAIGHT := 2.5
const CLEAR := 3.0
# The middle of a ball that rolls on the iron is a radius over it, so this is well inside.
const INSIDE := 0.2
const IN_GROUND := 0.4
const INSIDE_SECONDS := 0.1
const HANDS := {"left": -1.0, "right": 1.0}
# Where a ball may lie when the skip comes back: metres out and metres beside the middle of the lane.
const LIES := [[38.6, 13.5], [38.0, 11.5], [36.5, 13.0], [35.0, 12.0], [32.0, 11.0], [38.6, 9.0]]
# How it moves then, and when it is half way: struck down, back up as the other skip takes the load, and back up as the
# cage sinks home.
const MOVES := {"sinking": 0.6, "rising": 0.6, "sinking home": 1.7}

# Under the plate, by the end wall of the ramp and by the banks: once a room with no way out.
const ROOMS := [[38.9, 12.5], [38.9, -12.5], [38.0, 0.0], [35.0, 0.0], [35.0, 9.0], [35.0, -9.0]]

# How a ball once got in there: beside the lowered bank it rolls into the corner at the ramp's end wall, held there by
# the stick, while the skip comes up as slowly as the cage sinks. Metres out and beside, and its speed out, up, beside.
const CORNER := [[33.3, 12.8, 4.8, 2.3, 5.3], [35.05, 13.7, 19.9, 0.0, 0.0]]
# How far down the skip still is then, as a share.
const LOWERED := [0.725, 0.6, 0.45]
const WEDGED := 0.5
const WEDGED_SECONDS := 1.0

var t := T.new(Shares.suite(self))
var game
var player
var warden
var pit
var fastest := 0.0
var shoved := 0.0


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
	warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	var share: Array = SHARES[Shares.suite(self)]
	if Shares.mine(self, SHARES.keys()) == 0:
		t.eq("every share has its file", Shares.missing(SHARES.keys()), [])
	if t.check("the Pit stands its hoist", pit != null):
		t.eq("the shares hold every skip", SHARES.values().map(func(one: Array) -> int: return one[0]).max() + 1, pit.rig.skips.size())
		var rate := Engine.physics_ticks_per_second
		for hz: int in _named(RATES):
			Engine.physics_ticks_per_second = hz
			for skip in pit.rig.skips.size():
				if T.own_words().is_empty() and skip != share[0]:
					continue
				if _plays("skip%d" % (1 - skip)) and not _plays("skip%d" % skip):
					continue
				if _plays("solid"):
					await _solid(skip, hz)
				if _plays("room"):
					await _rooms(skip, hz)
				if _plays("door"):
					await _door(skip, hz)
				if _plays("wait"):
					await _lies(skip, hz)
				for speed: int in SPEEDS:
					if _plays(str(speed)):
						await _rolls(skip, speed, hz)
		Engine.physics_ticks_per_second = rate
	quit(t.verdict())


func _plays(part: String) -> bool:
	return T.plays(part, part in UNNAMED and (part in SHARES[Shares.suite(self)][1] or part == "90"))


func _named(all: Array) -> Array:
	var named := all.filter(func(one) -> bool: return _plays(str(one)))
	return all if named.is_empty() else named


# The skip is put where the machine would have it: down with the cage level, up with it at rest.
func _place(skip: int, share: float, beaten := false) -> void:
	pit.hoist.phase = Hoist.Phase.DOWN if beaten else Hoist.Phase.SKIP
	pit.hoist.last_skip = skip
	pit.hoist.height = Hoist.LEVEL * share
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0
	pit.hoist.idle = 0.0
	pit.ore.clear()


# Where the skip is to be `after` seconds, with the ball due on it at `due`.
func _share(place: String, after: float, due: float) -> float:
	var back := Hoist.SKIP_DROP / Hoist.SKIP_RETURN
	match place:
		"up":
			return 0.0
		"half":
			return 0.5
		"sinking":
			return clampf((after - due) / 0.3 + 0.5, 0.0, 1.0)
		"rising":
			return clampf(0.5 - (after - due) / back, 0.0, 1.0)
		"sinking home":
			return clampf(0.5 - (after - due) / (Hoist.LEVEL / Hoist.SINK), 0.0, 1.0)
	return 1.0


func _settle(skip: int, share: float) -> void:
	for i in roundi(1.2 * Engine.physics_ticks_per_second):
		_place(skip, share)
		await physics_frame
		if absf(pit.hoist.drops[skip] - share * Hoist.SKIP_DROP) < 0.01:
			break


# How far the ball's middle is under the iron over it, and how far in the ground.
func _under(ball: Vector3) -> float:
	var iron: float = pit.rig.surface(ball.x, ball.z)
	return iron - ball.y if is_finite(iron) else -INF


func _in_ground(ball: Vector3) -> float:
	return game.ctx.terrain.height(ball.x, ball.z) - ball.y


func _over(skip: int, ball: Vector3, more: float) -> bool:
	var local: Vector3 = ball - pit.rig.global_position
	var out: Vector3 = pit.rig.bearings[skip]
	return local.dot(out) > Rig.LIP - more and local.dot(out) < Rig.CREST + more and absf(local.dot(out.cross(Vector3.UP))) < Rig.HALF_WIDTH + 7.0 + more


# Follows the ball until it is off the skip or its time is up, and says what went wrong, if anything did.
func _follow(skip: int, place: String, due: float) -> String:
	var hz := Engine.physics_ticks_per_second
	fastest = 0.0
	shoved = 0.0
	var speeds := []
	var under := 0.0
	var longest := 0.0
	var deepest := -INF
	var been := false
	for i in roundi(OUT_SECONDS * hz):
		var after := float(i) / hz
		_place(skip, _share(place, after, due), place == "beaten")
		if i == roundi(STRAIGHT * hz):
			var side: Vector3 = pit.rig.bearings[skip].cross(Vector3.UP)
			player.source.hold = {"move": Vector2(0, 1)}
			game.camera.snap(side if (player.shown_position() - pit.rig.global_position).dot(side) >= 0.0 else -side)
		await physics_frame
		var ball: Vector3 = player.shown_position()
		if after < STRAIGHT:
			speeds.append(player.body().linear_velocity.length())
			fastest = maxf(fastest, speeds.back())
			shoved = maxf(shoved, speeds.back() - speeds[maxi(0, speeds.size() - 1 - roundi(BEAT * hz))])
		var over := _over(skip, ball, 0.0)
		been = been or over
		under = under + 1.0 / hz if over and _under(ball) > INSIDE else 0.0
		longest = maxf(longest, under)
		deepest = maxf(deepest, _in_ground(ball) if over else -INF)
		if been and not _over(skip, ball, CLEAR) and after > due + 1.0:
			break
		if not been and after > due + 1.5:
			break
	var ball: Vector3 = player.shown_position()
	var at: Vector3 = ball - pit.rig.global_position
	if longest > INSIDE_SECONDS:
		return "%.1f s under the iron, last at %s" % [longest, at.snappedf(0.1)]
	if deepest > IN_GROUND:
		return "%.1f m in the ground, last at %s" % [deepest, at.snappedf(0.1)]
	if _over(skip, ball, 0.0) and player.body().linear_velocity.length() < 1.0:
		return "still there at %s" % at.snappedf(0.1)
	return ""


func _tell(what: String, bad: Array, of: int) -> void:
	t.check(what, bad.is_empty(), "%d of %d: %s" % [bad.size(), of, "; ".join(PackedStringArray(bad.slice(0, 8)))])


func _rolls(skip: int, speed: int, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var centre: Vector3 = pit.rig.global_position + out * (Rig.LIP + Rig.CREST) * 0.5
	for place: String in PLACES:
		var bad := []
		var throws := []
		for k: int in FAST_SIDES if speed >= FAST else range(SIDES):
			throws.append([k, 0.0])
			if speed >= FAST:
				throws.append([k, DIVE])
		for throw: Array in throws:
			var k: int = throw[0]
			await _settle(skip, _share(place, 0.0, START / maxf(speed, 10.0)))
			var way := out.rotated(Vector3.UP, TAU * k / SIDES)
			var from := centre - way * START
			from.y = pit.rig.ground.height(from.x, from.z) + REST
			player.source.hold = {"move": Vector2(0, 1)}
			from.y += throw[1]
			var aim: Vector3 = (centre + Vector3.UP * pit.rig.dish_depth - from).normalized() if throw[1] > 0.0 else way
			player.reset_to(from, aim * speed)
			game.camera.snap(way)
			var wrong := await _follow(skip, place, START / maxf(speed, 10.0))
			if wrong != "":
				bad.append("side %d, %.0f up: %s" % [k * 360 / SIDES, throw[1], wrong])
		_tell("skip %d %s: a ball at %d m/s gets by from every side, at %d Hz" % [skip, place, speed, hz], bad, throws.size())


# A ball lies beside the skip, also at the end wall of its ramp, and the skip goes down or comes back.
func _lies(skip: int, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var hands := _named(HANDS.keys()).map(func(name: String) -> float: return HANDS[name])
	var bad := []
	var tried := 0
	var hardest := {}
	for lie: Array in LIES:
		for hand: float in hands:
			for push: String in ["in", "to the ramp", "none"]:
				for move: String in MOVES:
					tried += 1
					await _settle(skip, _share(move, 0.0, MOVES[move]))
					var at: Vector3 = pit.rig.global_position + out * float(lie[0]) + side * float(lie[1]) * hand
					at.y = pit.rig.ground.height(at.x, at.z) + REST
					player.source.hold = {} if push == "none" else {"move": Vector2(0, 1)}
					player.reset_to(at)
					game.camera.snap(-side * hand if push == "in" else out)
					var wrong := await _follow(skip, move, MOVES[move])
					if push == "none":
						var most: Array = hardest.get(move, [0.0, 0.0])
						hardest[move] = [maxf(most[0], snappedf(shoved, 0.1)), maxf(most[1], snappedf(fastest, 0.1))]
					if wrong != "":
						bad.append("%.1f out %+.1f beside, %s, keys %s: %s" % [lie[0], lie[1] * hand, move, push, wrong])
	_tell("skip %d: a ball that lies beside it as it moves is let go, at %d Hz" % [skip, hz], bad, tried)
	t.check("skip %d: it lifts a lying ball aside and does not hit it, at %d Hz" % [skip, hz], hardest.values().all(func(most: Array) -> bool: return most[0] <= GENTLE), "most m/s gained in a beat, and greatest m/s: %s" % hardest)


# A ball that is under the plate all the same comes out by the shape alone, also while the skip goes down on it.
func _rooms(skip: int, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var bad := []
	var fast := 0.0
	var tried := 0
	for place: String in ["up", "sinking"]:
		for room: Array in ROOMS:
			for push: Vector3 in [out, -out, side]:
				tried += 1
				await _settle(skip, 0.0)
				var at: Vector3 = pit.rig.global_position + out * float(room[0]) + side * float(room[1])
				at.y = game.ctx.terrain.height(at.x, at.z) + REST
				player.source.hold = {"move": Vector2(0, 1)}
				player.reset_to(at)
				game.camera.snap(push)
				var wrong := await _let_out(skip, place)
				fast = maxf(fast, fastest)
				if wrong != "":
					bad.append("%.1f out %+.1f beside, skip %s: %s" % [room[0], room[1], place, wrong])
	_tell("skip %d: a ball under its plate comes out, at %d Hz" % [skip, hz], bad, tried)
	print("ROOMS skip %d %d Hz: greatest speed on the way out %.1f m/s" % [skip, hz, fast])


func _let_out(skip: int, place: String) -> String:
	var hz := Engine.physics_ticks_per_second
	var free := 0
	var deepest := -INF
	fastest = 0.0
	for i in roundi(OUT_SECONDS * hz):
		_place(skip, _share(place, float(i) / hz, 0.6))
		await physics_frame
		var ball: Vector3 = player.shown_position()
		fastest = maxf(fastest, player.body().linear_velocity.length())
		deepest = maxf(deepest, _in_ground(ball))
		free = 0 if _over(skip, ball, 0.0) and _under(ball) > INSIDE else free + 1
		if free > hz / 2 and i > hz:
			break
	if deepest > IN_GROUND:
		return "%.1f m in the ground" % deepest
	return "" if free > 0 else "still under it at %s" % (player.shown_position() - pit.rig.global_position).snappedf(0.1)


func _door(skip: int, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var bad := []
	var tried := 0
	var held_most := 0.0
	var fast := 0.0
	for corner: Array in CORNER:
		for hand: float in HANDS.values():
			for lowered: float in LOWERED:
				for into: Vector3 in [out, (out - side * hand).normalized()]:
					tried += 1
					await _settle(skip, lowered)
					var at: Vector3 = pit.rig.global_position + out * float(corner[0]) + side * float(corner[1]) * hand
					at.y = game.ctx.terrain.height(at.x, at.z) + REST
					player.source.hold = {"move": Vector2(0, 1)}
					player.reset_to(at, out * float(corner[2]) + Vector3.UP * float(corner[3]) + side * float(corner[4]) * hand)
					game.camera.snap(into)
					var slow := 0.0
					var held := 0.0
					var under := 0.0
					var hidden := 0.0
					var deepest := -INF
					fastest = 0.0
					for i in roundi(OUT_SECONDS * hz):
						_place(skip, maxf(0.0, lowered - float(i) / hz * Hoist.SINK / Hoist.LEVEL))
						await physics_frame
						var ball: Vector3 = player.shown_position()
						var speed: float = player.body().linear_velocity.length()
						fastest = maxf(fastest, speed)
						slow = slow + 1.0 / hz if speed < WEDGED else 0.0
						held = maxf(held, slow)
						under = under + 1.0 / hz if _over(skip, ball, 0.0) and _under(ball) > INSIDE else 0.0
						hidden = maxf(hidden, under)
						deepest = maxf(deepest, _in_ground(ball))
					held_most = maxf(held_most, held)
					fast = maxf(fast, fastest)
					if held > WEDGED_SECONDS or hidden > INSIDE_SECONDS or deepest > IN_GROUND:
						bad.append("%.1f out %+.1f beside, skip %.2f down: held %.1f s, under it %.1f s, %.1f m in the ground, last at %s" % [corner[0], corner[1] * hand, lowered,
							held, hidden, deepest, (player.shown_position() - pit.rig.global_position).snappedf(0.1)])
	_tell("skip %d: it does not close over a ball in its corner, at %d Hz" % [skip, hz], bad, tried)
	print("DOOR skip %d %d Hz: held %.2f s at most, greatest speed %.1f m/s" % [skip, hz, held_most, fast])


func _iron(ask: PhysicsShapeQueryParameters3D) -> bool:
	var met: Array = pit.rig.get_world_3d().direct_space_state.intersect_shape(ask, 8)
	return met.any(func(hit: Dictionary) -> bool: return String(hit["collider"].name).left(4) in ["Skip", "Ramp"])


# Whatever looks for room for a ball finds none in the iron, wherever the skip stands.
func _solid(skip: int, hz: int) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var ball := SphereShape3D.new()
	ball.radius = 0.9
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	player.source.hold = {}
	var away: Vector3 = pit.rig.global_position - (pit.rig.bearings[0] + pit.rig.bearings[1]) * 40.0
	player.reset_to(Vector3(away.x, pit.rig.ground.height(away.x, away.z) + REST, away.z))
	for share: float in [0.0, 0.5, 1.0]:
		await _settle(skip, share)
		await physics_frame
		var empty := []
		var asked := 0
		for r in range(27, 74):
			for off in range(-28, 29):
				var at: Vector3 = pit.rig.global_position + out * r + side * off
				var top: float = pit.rig.surface(at.x, at.z)
				var floor_y: float = game.ctx.terrain.height(at.x, at.z)
				var y := floor_y + 1.0
				while y <= top - 0.3:
					asked += 1
					ask.transform.origin = Vector3(at.x, y, at.z)
					if not _iron(ask):
						empty.append("%d out %d beside" % [r, off])
					y += 0.5
		_tell("skip %d at %.1f: the iron is full, at %d Hz" % [skip, share, hz], empty, asked)
		var stray := []
		for x in range(-SHAFT, SHAFT + 1):
			for z in range(-SHAFT, SHAFT + 1):
				for y in range(-24, 6):
					if Vector2(x, z).length() <= SHAFT:
						ask.transform.origin = pit.rig.global_position + Vector3(x, y, z)
						if _iron(ask):
							stray.append("%s" % Vector3(x, y, z))
		_tell("skip %d at %.1f: none of it reaches into the shaft or under the deck, at %d Hz" % [skip, share, hz], stray, 1)
