# smoke: solo timeout=360s (about 20 drives of the Dam's powerhouse pipes)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const PipeWorks := preload("res://src/world/park/pipe_works.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

# The powerhouse pipes (park_dam.json pipe_rows), driven on the real Dam: up the red ramp, over the
# roof, down the flowing spill pipe and out into the Warden's yard. The ball starts at the ramp on
# three lanes at four speeds, the view turns with the travel as a player's would, and the drive is
# read at the ramp foot, at the pipe's mouth and on the Warden's line. The test prints that table.
#  - every row is accepted;
#  - every drive reaches the yard, and at least 9 of 12 leave the pipe faster than they came to the
#    ramp (the slice test fails a design under 7 in 10);
#  - the same entry ends differently for a driver who boosts, brakes or steers;
#  - a kicker ridden shatters and pays its scrap once;
#  - the crane's hook is out of the harpoon's reach while the crane line is unfinished.
# Planted: the same drive on a dry pipe must not leave faster than it came, so the speed check is
# shown to fail before its passes are trusted.

const LANES: Array[float] = [115.0, 124.0, 133.0]
const SPEEDS: Array[float] = [22.0, 32.0, 40.0, 46.0]
const START_Z := 399.0
const LIP_Z := 215.0
const LIP_SPEED := 14.0
## The lane from the canyon lip that clears the gate standing on it.
const LIP_LANE := 135.0
const FOOT_Z := 420.0
const MOUTH_X := 15.0
const WARDEN_X := -8.0
const PAST_Z := 500.0
const DRIVE_S := 22.0
const TURN_RATE := 150.0

var _t := T.new("pipe_works_test")
var _game
var _rows: Array


func _initialize() -> void:
	_run.call_deferred()


func _boot() -> void:
	StageLocks.active = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 120:
		await physics_frame
	_game.ctx.calm = true
	_game.run.set_max_hp(99999.0)
	_rows = _game.ctx.terrain.map().park["pipe_rows"]


func _run() -> void:
	seed(1)
	await _boot()
	for row: Dictionary in _rows:
		_t.eq("row %s is accepted" % row["id"], PipeWorks.validate_row(row), "")
	await _main_line()
	await _from_the_lip()
	await _inputs_matter()
	await _kicker()
	_hook_out_of_reach()
	await _dry_pipe()
	quit(_t.verdict())


func _main_line() -> void:
	var faster := 0
	print("lane speed | ramp foot, pipe mouth, Warden line, seconds")
	for lane in LANES:
		for speed in SPEEDS:
			var d: Dictionary = await _drive(lane, speed)
			print("x%.0f %.0f | %.0f, %.0f, %.0f, %.1f" % [lane, speed, d.foot, d.mouth, d.warden, d.seconds])
			_t.check("x%.0f %.0f reaches the yard" % [lane, speed], d.warden > 0.0)
			faster += int(d.mouth > d.foot)
	_t.check("drives leaving faster than they came", faster >= 9, "%d of 12" % faster)


func _from_the_lip() -> void:
	var d: Dictionary = await _drive(LIP_LANE, LIP_SPEED, "", LIP_Z)
	print("lip x%.0f | %.0f, %.0f, %.0f, %.1f" % [LIP_LANE, d.foot, d.mouth, d.warden, d.seconds])
	_t.check("from the lip the ball runs the whole line", d.warden > 0.0 and d.mouth > d.foot,
		"ramp foot %.0f, pipe mouth %.0f" % [d.foot, d.mouth])


func _inputs_matter() -> void:
	var plain: Dictionary = await _drive(124.0, 40.0)
	for name: String in ["boost", "brake", "steer"]:
		var other: Dictionary = await _drive(124.0, 40.0, name)
		var apart: float = (other.end as Vector3).distance_to(plain.end)
		var gap := absf(other.warden - plain.warden)
		_t.check("%s changes the drive" % name, apart > 4.0 or gap > 3.0,
			"ends %.0f m and %.0f m/s apart" % [apart, gap])


func _kicker() -> void:
	_rebuild()
	var works = _game.world.pipe_works
	var scrap: int = _game.run.scrap
	_t.check("the middle kicker starts whole", works.kicker_intact("kicker_mid"))
	await _place(Vector3(124.0, 21.2, 488.0), Vector3(0.0, 0.0, 30.0))
	for i in 90:
		await physics_frame
	_t.check("the middle kicker shatters once ridden", not works.kicker_intact("kicker_mid"))
	_t.check("its tray pays scrap", _game.run.scrap > scrap, "%d to %d" % [scrap, _game.run.scrap])


func _hook_out_of_reach() -> void:
	var hook: CollisionObject3D = _game.world.pipe_works.crane("gantry").hook
	_t.check("the harpoon cannot take the crane's hook", hook.collision_layer == 0
		and not hook.is_in_group(Augments.ANCHOR_GROUP) and not hook.is_in_group(Augments.WORLD_ANCHOR_GROUP))


func _dry_pipe() -> void:
	var speeds := {}
	for row: Dictionary in _rows:
		if row.has("flow_mps"):
			speeds[row["id"]] = row["flow_mps"]
			row.erase("flow_mps")
	var d: Dictionary = await _drive(124.0, 46.0)
	_t.check("planted: a dry pipe does not leave faster", d.mouth <= d.foot, "%.0f from %.0f" % [d.mouth, d.foot])
	for row: Dictionary in _rows:
		if speeds.has(row["id"]):
			row["flow_mps"] = speeds[row["id"]]


func _rebuild() -> void:
	_game.world.rebuild_pipe_works()


func _place(at: Vector3, velocity: Vector3) -> void:
	_game.player.source.hold = {}
	_game.player.reset_to(at, velocity)
	_game.camera.snap(Vector3.BACK)


## One drive from `from_z`. `extra` is what the driver does besides pushing forward: "boost" on the
## roof, "brake" on the roof, or "steer" across the pipe.
func _drive(lane: float, speed: float, extra := "", from_z := START_Z) -> Dictionary:
	_rebuild()
	var ground: float = _game.ctx.terrain.height(lane, from_z)
	var ahead: float = _game.ctx.terrain.height(lane, from_z + 4.0)
	await _place(Vector3(lane, ground + 1.15, from_z), Vector3(0.0, ahead - ground, 4.0).normalized() * speed)
	var out := {"foot": 0.0, "mouth": 0.0, "warden": 0.0, "seconds": 0.0, "end": Vector3.ZERO}
	var ticks := 0
	var rate := Engine.physics_ticks_per_second
	while ticks < int(DRIVE_S * rate):
		var at: Vector3 = _game.player.ball_position()
		var velocity: Vector3 = _game.player.state.velocity
		if Vector2(velocity.x, velocity.z).length() > 4.0:
			var want := atan2(-velocity.x, -velocity.z)
			if at.x < MOUTH_X:
				want = atan2(at.x, at.z - 577.0)
			_game.camera.yaw = rotate_toward(_game.camera.yaw, want, deg_to_rad(TURN_RATE) / rate)
		var hold := {"move": Vector2(0, 1)}
		var on_roof := at.z > 490.0 and at.z < 540.0 and at.y > 19.0
		if on_roof and extra == "boost":
			hold["shift_pressed"] = ticks % 90 == 0
		elif on_roof and extra == "brake":
			hold["move"] = Vector2(0, -1)
		elif on_roof and extra == "steer":
			hold["move"] = Vector2(1, 0.3)
		_game.player.source.hold = hold
		await physics_frame
		ticks += 1
		at = _game.player.ball_position()
		var now: float = _game.player.state.velocity.length()
		if out.foot == 0.0 and at.z >= FOOT_Z:
			out.foot = now
		if at.z > PAST_Z:
			if out.mouth == 0.0 and at.x <= MOUTH_X:
				out.mouth = now
			if at.x <= WARDEN_X:
				out.warden = now
				break
	out.seconds = float(ticks) / rate
	out.end = _game.player.ball_position()
	return out
