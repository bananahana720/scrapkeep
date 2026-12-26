# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# The nets under the two parks over open sky and a ball the player still holds. In the running game, at places under the
# decks of the Crown and the Islands with a cliff over them, at 60, 90 and 120 physics steps a second.
#   - a ball that dips under the net's height on its line and is pulled up comes out by itself, and the net never pushes it;
#   - one that only hangs on its line is left hanging, and is caught as soon as the line lets go;
#   - one mounted on the cliff stays there;
#   - one that throws its line while the net has it is let go;
#   - with a machine on its line that falls along with it, it is caught like any other;
#   - under an open sail it cannot rise again, and is caught;
#   - and whatever this net does, the one that sets a lost ball back on its road never moves the ball as well.
# `-- --stage=6 --rate=60` asks one park at one rate.
# PLANT --plant-unheard -> [pulled up on its line comes out by itself]: the net is not told that a line holds the ball
# PLANT --plant-deaf -> [is caught once the line lets go]: the net goes on hearing that a line holds it
# PLANT --plant-any-line -> [with a falling machine on its line is caught]: any line counts as one that holds the ball

const Augments := preload("res://src/movement/augments.gd")
const CatchNet := preload("res://src/world/catch_net.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const STAGES := [5, 6]
const RATES := [60, 90, 120]
const SPOTS := 6
const TRIES := 60000
const APART_M := 40.0
# The ball starts this far over the net, falls and goes sideways this fast.
const OVER_M := 1.0
const FALL := 18.0
const ASIDE := 14.0
# The hook holds this far over the net at least, on a face no flatter than a ball can stand on.
const HOLDS_M := 6.0
const LINE_M := 42.0
const WALL_Y := 0.5
const OUT_M := 2.0
const PULL_S := 3.0
const HANG_S := 2.0
const CAUGHT_S := 1.5
# How many of the places at least have to show each case.
const DIPS := 3
const FACES := 2
const UNDER_M := 3.0
const BESIDE_M := 1.3

var _t := T.new("sky_net_line_test")
var _hz := 90
var _game
var _player
var _net
var _net_y := 0.0
var _backs := 0


# Asks the park's own net and plants a fault in what it is told.
class Told extends CatchNet:
	func step(delta: float, ball: Vector3, velocity: Vector3, facing: Vector3, own_flight := false, fight_on := false, held := false) -> Vector3:
		if T.plant_active("--plant-unheard"):
			held = false
		elif T.plant_active("--plant-deaf"):
			held = true
		elif T.plant_active("--plant-any-line"):
			held = own_flight
		return super(delta, ball, velocity, facing, own_flight, fight_on, held)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
		if arg.begins_with("--rate="):
			_hz = int(arg.trim_prefix("--rate="))
	if stage > 0:
		Engine.physics_ticks_per_second = _hz
		await _park(stage)
		quit(_t.verdict())
		return
	var jobs := []
	for each: int in STAGES:
		for hz: int in RATES:
			jobs.append({"script": "res://tests/sky_net_line_test.gd", "fps": hz, "args": ["--stage=%d" % each, "--rate=%d" % hz] + Array(OS.get_cmdline_user_args())})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 400.0, 3):
		for line in String(result["log"]).split("\n"):
			if "[line]" in line or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("stage %d at %d Hz: the net takes no ball that the player holds" % [STAGES[i / RATES.size()], RATES[i % RATES.size()]],
			result["code"] == 0 and not result["timed_out"] and not "SCRIPT ERROR" in result["log"])
		i += 1
	quit(_t.verdict())


func _park(stage: int) -> void:
	var whole := WholePark.new(self, "sky_net_line_%d_%d" % [stage, _hz])
	if not _t.check("stage %d stands" % stage, await whole.enter(stage)):
		whole.close()
		return
	_game = whole.game
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_player.kit.set_on(Augments.GRAPPLE, true)
	_player.kit.set_on(Augments.PYLON, true)
	_net_y = whole.terrain.map().sky_below()
	var map = whole.terrain.map()
	_net = Told.new(map.air(), _game.ctx.tuning.f("gravity"), Callable(whole.terrain, "heights"), map.landing_places(),
		map.play_rect.grow(CatchNet.RIM_BEYOND_M).intersection(map.bounds()), _game.ctx.tuning.f("cruise"))
	_game.world.catch_net = _net
	_game.flow.fall.back.connect(func(_shown: bool) -> void: _backs += 1)
	var spots := _spots(whole.terrain)
	_t.eq("stage %d: places under a cliff that a hook reaches" % stage, spots.size(), SPOTS)
	var name := "stage %d, %d Hz: a ball" % [stage, _hz]
	await _pulled(name, spots)
	await _hung(name, spots)
	await _mounted(name, spots)
	await _late(name, spots)
	await _with_machine(name, spots)
	if _player.kit.open_sky:
		await _sailed(name, spots)
	_t.eq(name + " is never set back by the other net as well", _backs, 0)
	whole.close()
	for i in 4:
		await physics_frame


# Points just over the net with open sky under them, and what a hook thrown from there holds on to.
func _spots(terrain) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var inside: Rect2 = terrain.map().play_rect
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var out := []
	for i in TRIES:
		if out.size() == SPOTS:
			break
		var at := Vector3(rng.randf_range(inside.position.x, inside.end.x), _net_y + OVER_M, rng.randf_range(inside.position.y, inside.end.y))
		var up := rng.randf_range(0.3, 1.2)
		var way := (Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * cos(up) + Vector3.UP * sin(up)).normalized()
		if terrain.height(at.x, at.z) > _net_y - HOLDS_M or out.any(func(spot: Dictionary) -> bool: return spot["at"].distance_to(at) < APART_M):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way * LINE_M, Augments.WORLD_MASK))
		if not hit.is_empty() and hit["normal"].y <= WALL_Y and hit["position"].y > _net_y + HOLDS_M:
			out.append({"at": at, "hold": hit["position"], "normal": hit["normal"]})
	return out


# The ball falls past the net's height beside the cliff, on its line if asked.
func _drop(spot: Dictionary, line: bool, hold := {}) -> void:
	_player.source.hold = {}
	_player.kit.release_holds()
	_player.kit.drop_line()
	var off: Vector3 = spot["at"] - spot["hold"]
	var aside := Vector3(off.x, 0.0, off.z).normalized().cross(Vector3.UP)
	_player.reset_to(spot["at"], aside * ASIDE + Vector3.DOWN * FALL)
	_net.reset()
	if line:
		_hook(spot)
	_player.source.hold = hold


func _hook(spot: Dictionary) -> void:
	Augments.attach(_player.kit, _player.ball_position(), spot["hold"], spot["normal"])


# What happens in this time: how often the net catches and throws, and how high over the net the ball is at its lowest and at last.
func _watch(seconds: float, each := Callable()) -> Dictionary:
	var out := {"catches": 0, "throws": 0, "low": INF, "last": 0.0, "held": true}
	for i in roundi(seconds * _hz):
		if each.is_valid():
			each.call()
		await physics_frame
		out["catches"] += _net.facts.count(CatchNet.CATCH)
		out["throws"] += _net.facts.count(CatchNet.THROW)
		out["last"] = _player.ball_position().y - _net_y
		out["low"] = minf(out["low"], out["last"])
		out["held"] = out["held"] and (_player.kit.hooked or _player.kit.mounted)
	return out


func _pulled(name: String, spots: Array) -> void:
	var dips := 0
	var wrong := []
	for spot: Dictionary in spots:
		_drop(spot, true, {"winch_held": true, "harpoon_held": true})
		var seen := await _watch(PULL_S)
		dips += int(seen["low"] < 0.0)
		if seen["catches"] > 0 or seen["last"] < OUT_M or not seen["held"]:
			wrong.append(seen)
	print("[line] %s pulled up: %d of %d dipped under the net" % [name, dips, spots.size()])
	_t.check(name + " pulled up on its line comes out by itself", dips >= DIPS and wrong.is_empty(), "%d dips, wrong %s" % [dips, wrong.slice(0, 3)])


func _hung(name: String, spots: Array) -> void:
	var dips := 0
	var taken := []
	var lost := []
	for spot: Dictionary in spots:
		_drop(spot, true, {"harpoon_held": true})
		var seen := await _watch(HANG_S)
		dips += int(seen["low"] < 0.0)
		if seen["catches"] > 0 or not seen["held"]:
			taken.append(seen)
		_player.source.hold = {}
		_player.kit.drop_line()
		seen = await _watch(CAUGHT_S)
		if seen["catches"] != 1:
			lost.append(seen)
	_t.check(name + " that hangs on its line is left hanging", dips >= DIPS and taken.is_empty(), "%d dips, taken %s" % [dips, taken.slice(0, 3)])
	_t.check(name + " is caught once the line lets go", lost.is_empty(), str(lost.slice(0, 3)))


func _mounted(name: String, spots: Array) -> void:
	var faces := 0
	var wrong := []
	for spot: Dictionary in spots:
		var from: Vector3 = spot["at"] + Vector3.DOWN * (OVER_M + UNDER_M)
		var to := Vector3(spot["hold"].x, from.y, spot["hold"].z)
		var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + from.direction_to(to) * LINE_M, Augments.WORLD_MASK))
		if hit.is_empty() or hit["normal"].y > WALL_Y:
			continue
		_drop({"at": hit["position"] + hit["normal"] * BESIDE_M, "hold": hit["position"]}, false)
		_player.reset_to(hit["position"] + hit["normal"] * BESIDE_M, Vector3.ZERO)
		_player.source.hold = {"mount_pressed": true}
		await physics_frame
		_player.source.hold = {}
		if not _player.kit.mounted:
			continue
		faces += 1
		_net.reset()
		var seen := await _watch(HANG_S)
		if seen["catches"] > 0 or not seen["held"]:
			wrong.append(seen)
	_t.check(name + " mounted on the cliff under the net stays there", faces >= FACES and wrong.is_empty(), "%d faces, wrong %s" % [faces, wrong.slice(0, 3)])


func _late(name: String, spots: Array) -> void:
	var had := 0
	var wrong := []
	for spot: Dictionary in spots:
		_drop(spot, false)
		for i in _hz:
			await physics_frame
			if _net.state != CatchNet.IDLE:
				break
		if _net.state == CatchNet.IDLE or _player.ball_position().distance_to(spot["hold"]) > LINE_M:
			continue
		had += 1
		_hook(spot)
		_player.source.hold = {"winch_held": true, "harpoon_held": true}
		var seen := await _watch(PULL_S)
		if seen["throws"] > 0 or seen["last"] < OUT_M:
			wrong.append(seen)
	_t.check(name + " that throws its line in the net is let go", had >= DIPS and wrong.is_empty(), "%d, wrong %s" % [had, wrong.slice(0, 3)])


# The machine hangs under the ball and pulls at nothing.
func _with_machine(name: String, spots: Array) -> void:
	var wrong := []
	for spot: Dictionary in spots:
		var machine := Node3D.new()
		_game.add_child(machine)
		_drop(spot, false)
		var under := func() -> void: machine.global_position = _player.ball_position() + Vector3.DOWN * 8.0
		under.call()
		Augments.attach(_player.kit, _player.ball_position(), machine.global_position, Vector3.UP, machine)
		var seen := await _watch(CAUGHT_S, under)
		if seen["catches"] != 1:
			wrong.append(seen)
		_player.kit.drop_line()
		machine.free()
	_t.check(name + " with a falling machine on its line is caught", wrong.is_empty(), str(wrong.slice(0, 3)))


func _sailed(name: String, spots: Array) -> void:
	var wrong := []
	for spot: Dictionary in spots:
		_drop(spot, false, {"jump_held": true})
		_player.state.air_actions = 0
		var glided := [false]
		var seen := await _watch(CAUGHT_S, func() -> void: glided[0] = glided[0] or _player.kit.gliding)
		if seen["catches"] != 1 or not glided[0]:
			wrong.append(seen)
	_t.check(name + " under its sail is caught", wrong.is_empty(), str(wrong.slice(0, 3)))
