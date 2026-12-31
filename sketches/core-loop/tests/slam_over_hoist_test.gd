# smoke: solo timeout=300s fixed-fps=120 (the real Pit, the real ball, headless)
extends SceneTree

# The ramp up to the Pit's hoist ends in a round crest: the ball stops climbing and rolls on for a moment before it is
# free. A slam pressed near its end and held still comes there, at every speed that gets the ball over, and so does one
# pressed on the crest itself. Within SLAM_BRAKE_REST_S the held key takes no speed. A press 0.5 s before brakes on the way
# and slams all the same. At 60, 90 and 120 Hz, or one rate with `--hz=`.
# guards: src/movement/player_ball.gd _wait_for_slam _time_climb
# slow: builds the whole Pit and rides its ramp at six speeds and three rates

const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Context := preload("res://src/core/context.gd")
const Flow := preload("res://src/core/flow.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Warden := preload("res://src/combat/warden.gd")
const WardenSwarm := preload("res://src/combat/warden_swarm.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

# The slowest gets over the crest because forward is held.
const SPEEDS := [12.0, 16.0, 20.0, 25.0, 30.0, 35.0]
const BEFORE_FOOT := 8.0
const PARK_FRAMES_MAX := 2000
const MOST_SECONDS := 6.0

var _t := T.new("slam_over_hoist_test")
var _game: Game
var _terrain: Terrain
var _camera: ChaseCamera
var _source := Intent.Scripted.new()
var _player: PlayerBall
var _rig: Rig
var _hz := 90


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var ctx: Context = _game.ctx
	ctx.calm = true
	_terrain = ctx.terrain
	_camera = _game.camera
	_player = _game.player
	_player.source = _source
	var flow: Flow = _game.flow
	flow.force_warden = true
	flow.press_start()
	flow.choose_class(0)
	flow.enter_stage(3, Vector3.ZERO, false)
	var frames := 0
	while frames < 42 or (not _terrain.is_ready(3) and frames < PARK_FRAMES_MAX):
		await physics_frame
		frames += 1
	var run: RunState = _game.run
	run.set_max_hp(99999.0)
	var warden: Warden = flow.warden
	var swarm: WardenSwarm = warden.mount_driver if is_instance_valid(warden) else null
	_rig = swarm.pit.rig if swarm != null else null
	if _t.check("the Pit stands its hoist", _rig != null):
		var only := T.own_words()
		for hz: int in [60, 90, 120]:
			if only.is_empty() or only.has("--hz=%d" % hz):
				_hz = hz
				Engine.physics_ticks_per_second = hz
				for speed: float in SPEEDS:
					await _crest(speed)
	Engine.physics_ticks_per_second = 90
	quit(_t.verdict())


func _crest(speed: float) -> void:
	var free := await _roll(speed, -1)
	print("HOIST %d Hz %.0f m/s: free at %.1f m/s, %.1f m from the shaft" % [_hz, speed, free.speed, free.at])
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz, %.0f m/s: premise: the ball leaves the ground past the crest" % [_hz, speed], free.left > 0 and free.slam < 0, str(free))
	if speed >= 20.0:
		var early := await _roll(speed, free.left - roundi(0.5 * _hz))
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz, %.0f m/s: pressed on the climb 0.5 s before and held, it slams as it leaves the ground" % [_hz, speed], _slams_at_the_end(early), str(early))
	var held := await _roll(speed, free.left - roundi(0.15 * _hz))
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz, %.0f m/s: pressed 0.15 s before and held, it slams as it leaves the ground" % [_hz, speed], _slams_at_the_end(held), str(held))
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz, %.0f m/s: and the held key takes no speed and gives none" % [_hz, speed],
		absf(held.speed / free.speed - 1.0) < 0.03, "%.2f m/s, without it %.2f" % [held.speed, free.speed])
	var late: int = free.left - maxi(2, roundi(0.05 * _hz))
	held = await _roll(speed, late)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz, %.0f m/s: pressed on the crest 0.05 s before, it slams too" % [_hz, speed],
		_slams_at_the_end(held), str(held))


# Judged in one ride, because two rides over the hoist can differ by a few steps.
func _slams_at_the_end(ride: Dictionary) -> bool:
	return ride.slam >= 0 and ride.slam - ride.left <= 1 and ride.at < Rig.CREST + 1.0


# Up the first ramp with forward held. The slam's key goes down in step `press`, and never with -1. The ride ends where the ball leaves the ground, so no slam lands and the skip stays up.
func _roll(speed: float, press: int) -> Dictionary:
	var out: Vector3 = _rig.bearings[0]
	var from: Vector3 = _rig.global_position + out * (Rig.FOOT + BEFORE_FOOT)
	from.y = _terrain.height(from.x, from.z) + 1.05
	_source.hold = {}
	_player.reset_to(from, -out * speed)
	_camera.snap(-out)
	for i in 2:
		await physics_frame
	var ride := {"left": -1, "slam": -1, "speed": 0.0, "at": 0.0}
	var down := false
	for i in roundi(MOST_SECONDS * _hz):
		var r: float = (_player.ball_position() - _rig.global_position).dot(out)
		var state := _player.state
		down = down or (press > 0 and i >= press)
		_source.hold = {"move": Vector2(0.0, 1.0), "brake_held": down}
		await physics_frame
		if _player.kit.slamming:
			ride.slam = i
		if ride.left < 0 and (ride.slam >= 0 or (r < Rig.CREST + 1.0 and not state.grounded)):
			ride.left = i
			ride.speed = Vector2(state.velocity.x, state.velocity.z).length()
			ride.at = r
		if ride.slam >= 0 or (ride.left >= 0 and i > ride.left):
			break
	return ride
