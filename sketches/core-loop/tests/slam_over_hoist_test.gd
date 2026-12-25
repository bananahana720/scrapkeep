# smoke: solo timeout=300s fixed-fps=120 (the real Pit, the real ball, headless)
extends SceneTree

# The ramp up to the Pit's hoist ends in a round crest: the ball stops climbing and rolls on for a moment before it is
# free. A slam pressed on the way up and held still comes there, at every speed that gets the ball over, and so does one
# pressed on the crest itself. Until then the held key takes no speed. At 60, 90 and 120 Hz, or one rate with `--hz=`.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

# The slowest gets over the crest because forward is held.
const SPEEDS := [12.0, 16.0, 20.0, 25.0, 30.0, 35.0]
const BEFORE_FOOT := 8.0
const MOST_SECONDS := 6.0

var _t := T.new("slam_over_hoist_test")
var _game
var _player
var _rig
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
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_player = _game.player
	_player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and _game.ctx.terrain.is_ready(3):
			break
	_game.run.set_max_hp(99999.0)
	var warden = _game.flow.warden
	_rig = warden.mount_driver.pit.rig if is_instance_valid(warden) and warden.mount_driver != null else null
	if _t.check("the Pit stands its hoist", _rig != null):
		var only := OS.get_cmdline_user_args()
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
	_t.check("%d Hz, %.0f m/s: premise: the ball leaves the ground past the crest" % [_hz, speed], free.left > 0 and free.slam < 0, str(free))
	var held := await _roll(speed, 0)
	_t.check("%d Hz, %.0f m/s: pressed on the climb and held, it slams as it leaves the ground" % [_hz, speed],
		held.slam > 0 and absi(held.slam - free.left) <= 2, "slam in step %d, free in %d" % [held.slam, free.left])
	_t.check("%d Hz, %.0f m/s: and the held key takes no speed and gives none" % [_hz, speed],
		absf(held.speed / free.speed - 1.0) < 0.03, "%.2f m/s, without it %.2f" % [held.speed, free.speed])
	var late: int = free.left - maxi(2, roundi(0.05 * _hz))
	held = await _roll(speed, late)
	_t.check("%d Hz, %.0f m/s: pressed on the crest 0.05 s before, it slams too" % [_hz, speed],
		held.slam > 0 and absi(held.slam - free.left) <= 2, "slam in step %d, free in %d" % [held.slam, free.left])


# Up the first ramp with forward held. The slam's key goes down in step `press`, with 0 as soon as the
# ball says on the climb that a press would slam, and never with -1. The ride ends where the ball leaves the ground, so no slam lands and the skip stays up.
func _roll(speed: float, press: int) -> Dictionary:
	var out: Vector3 = _rig.bearings[0]
	var from: Vector3 = _rig.global_position + out * (Rig.FOOT + BEFORE_FOOT)
	from.y = _game.ctx.terrain.height(from.x, from.z) + 1.05
	_player.source.hold = {}
	_player.reset_to(from, -out * speed)
	_game.camera.snap(-out)
	for i in 2:
		await physics_frame
	var ride := {"left": -1, "slam": -1, "speed": 0.0, "at": 0.0}
	var down := false
	for i in roundi(MOST_SECONDS * _hz):
		var r: float = (_player.ball_position() - _rig.global_position).dot(out)
		var state = _player.state
		down = down or (press > 0 and i >= press)
		down = down or (press == 0 and state.grounded and r < Rig.FOOT - 2.0 and _player.would_slam())
		_player.source.hold = {"move": Vector2(0.0, 1.0), "brake_held": down}
		await physics_frame
		if _player.kit.slamming:
			ride.slam = i
		if ride.slam >= 0 or (r < Rig.CREST + 1.0 and not state.grounded):
			ride.left = i
			ride.speed = Vector2(state.velocity.x, state.velocity.z).length()
			ride.at = r
			break
	return ride
