extends SceneTree
# smoke: fixed-fps=30 timeout=120s

# What blink_counts_test says of the first park, in the others: Kest's blink strikes a fender drum of the Flume, rings a bell of the
# great track and does the job of a line to roll over (on the test park, in the place of stage 3), each exactly once, as a fast
# roll does. So does one that grazes a pop bumper or a slingshot of the toy box: most of a bumper is solid and stops a blink,
# but its rim is not. Beside them, and put down behind them by something else, the ball counts for nothing.

const BlinkCross := preload("res://tests/support/blink_cross.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Continued := preload("res://tests/support/continued_run.gd")
const FenderView := preload("res://src/world/fender_view.gd")
const FenderRun := preload("res://src/world/fender_run.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const PinMath := preload("res://src/world/pinball/pinball_math.gd")
const PopBumper := preload("res://src/world/pinball/pop_bumper_toy.gd")
const Slingshot := preload("res://src/world/pinball/slingshot_toy.gd")
const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Toybox := preload("res://src/dev/pinball_toybox.gd")
const TOYBOX_SCENE := preload("res://src/dev/pinball_toybox.tscn")
const TrackBells := preload("res://src/world/track_bells.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WardenRelease := preload("res://src/world/warden_release.gd")
const World := preload("res://src/world/world.gd")

const HZ := 90
const FLUME := 2
const TEST_PARK := 3
const TRACK := 8
const JOB := "channel"
# The line of that job in park_test.json runs along z here.
const JOB_AT := Vector3(-190.0, 0.0, -300.0)
const JOB_BESIDE_M := 40.0
const DRUM := 1
# Hangs alone in a yard.
const BELL := 9
const HIGH_M := 1.3
const AWAY := Vector3(0.0, 30.0, 60.0)
# Past the solid core of a bumper and still on its rim.
const GRAZE_M := 2.9
# Along the face of a slingshot and a little toward it, so that it is touched near its end.
const SLING_SLOPE := 0.1
const SLING_ALONG_M := 2.4

# Every strike tells the drums' view, also one on a drum whose flag is up already.
class Strikes extends FenderView:
	var on_drum := 0

	func strike(i: int, _away: Vector3, _velocity: Vector3, _flag_up: bool) -> void:
		on_drum += int(i == DRUM)


var _t := T.new("blink_counts_parks_test")
var _c: Continued
var _game: Game
var _world: World
var _cross: BlinkCross
var _count := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "blink_counts_parks_test")
	# The run that goes on behind the first six parks, to the great track.
	_c.table = "beyond"
	var _first := _c.booted.connect(func(game: Game) -> void: game.ctx.calm = true)
	await _c.start(FLUME, BlinkCross.KEST)
	_game = _c.game
	_world = _game.world
	_cross = BlinkCross.new(self, _t, _game.player, _game.camera, _game.events)
	await _drum()
	await _job()
	await _bell()
	_cross = null
	_world = null
	_game = null
	_c.close()
	for i in 3:
		await process_frame
	await _toys()
	quit(_t.verdict())


func _place(name: String, at: Vector3, way: Vector3) -> BlinkCross.Place:
	var out := BlinkCross.Place.new()
	out.name = name
	out.at = at
	out.way = way.slide(Vector3.UP).normalized()
	out.away = at + AWAY
	out.count = func() -> int: return _count
	return out


func _enter(stage: int) -> void:
	var flow: Flow = _game.flow
	flow.enter_stage(stage, Vector3.ZERO, false)
	await _cross.ticks(20)


func _drum() -> void:
	var run := _world.fender_run
	if not _t.check("the Flume has its drums", run != null):
		return
	var strikes := Strikes.new()
	run.add_child(strikes)
	run.view = strikes
	var place := _place("a fender drum", run.foot(DRUM) + Vector3(0.6, HIGH_M, 0.0), Vector3.FORWARD)
	place.roll_m = FenderRun.SWEEP_MAX_M
	place.beside_m = FenderRun.DRUM_R * 3.0
	place.ready = run.stand_up
	place.count = func() -> int: return strikes.on_drum
	await _cross.all_ways(place, HZ)


func _job() -> void:
	var terrain: Terrain = _world.terrain
	terrain.maps[TEST_PARK - 1] = ParkMap.new()
	await _enter(TEST_PARK)
	var found := _world.find_children("WardenRelease*", "", true, false)
	if not _t.check("the test park has its jobs", found.size() == 1):
		return
	var release: WardenRelease = found[0]
	var _heard := release.job_finished.connect(func(id: String) -> void: _count += int(id == JOB))
	var place := _place("a job to roll over a line", Vector3(JOB_AT.x, terrain.height(JOB_AT.x, JOB_AT.z) + HIGH_M, JOB_AT.z), Vector3.RIGHT)
	place.roll_m = WardenRelease.PLACED_MPS / HZ
	place.beside_m = JOB_BESIDE_M
	place.ready = func() -> void: release.finished.erase(JOB)
	await _cross.all_ways(place, HZ)


func _bell() -> void:
	await _enter(TRACK)
	var bells: TrackBells = _world.track_bells
	if not _t.check("the great track has its bells", bells != null):
		return
	var bell := bells.bells[BELL]
	var turn: Basis = bell["turn"]
	var foot: Vector3 = bell["at"]
	var _heard := bells.rung.connect(func(which: int, _hard: float, _way: Vector3) -> void: _count += int(which == BELL))
	var place := _place("a bell", foot + Vector3.UP * HIGH_M, turn * Vector3.FORWARD)
	place.roll_m = Tuning.RADIUS * 4.0
	place.beside_m = 6.0
	place.wait_ticks = ceili(TrackBells.REST_S * HZ) + 2
	await _cross.all_ways(place, HZ)


func _toys() -> void:
	var box: Toybox = TOYBOX_SCENE.instantiate()
	box.auto_spawn_squad = false
	root.add_child(box)
	for i in 5:
		await physics_frame
	box.player.fit_class(ClassDef.by_id("demolitions_caster"))
	_cross = BlinkCross.new(self, _t, box.player, box.camera, box.events)
	var bumper: PopBumper = box.get_node("Toys/BumperSouth")
	var place := _place("the rim of a pop bumper", bumper.global_position + Vector3(GRAZE_M, HIGH_M, 0.0), Vector3.FORWARD)
	place.roll_m = PinMath.SWEEP_MAX_M
	place.beside_m = 2.0
	place.away = Toybox.PLAYER_SPAWN
	place.ready = bumper.reset_toy
	place.count = func() -> int: return bumper.trigger_count
	await _cross.all_ways(place, HZ)
	var sling: Slingshot = box.get_node("Toys/SlingshotLeft")
	var turn := sling.global_basis
	var touch := Vector3(SLING_ALONG_M, HIGH_M, sling.config.get("trigger_depth_m") + PinMath.BALL_RADIUS)
	place = _place("the face of a slingshot", sling.global_position + turn * touch, turn * Vector3(1.0, 0.0, -SLING_SLOPE))
	place.roll_m = PinMath.SWEEP_MAX_M
	place.before_m = 3.0
	place.beside_m = 2.0
	place.away = Toybox.PLAYER_SPAWN
	place.ready = sling.reset_toy
	place.count = func() -> int: return sling.trigger_count
	await _cross.all_ways(place, HZ)
	_cross = null
	box.free()
	for i in 3:
		await process_frame
