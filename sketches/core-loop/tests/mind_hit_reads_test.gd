extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const BossPlate := preload("res://src/ui/boss_plate.gd")
const BossSpot := preload("res://src/ui/boss_spot.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Intent := preload("res://src/movement/intent.gd")
const Mind := preload("res://src/boss/mind.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")
const T := preload("res://tests/support/t.gd")

# A blow on the Mind that counts looks and sounds like nothing else, one that does not says so, a ball that had set off
# before the guard shut still lands its blow, and the bar only ever shows the blows that landed.
#
# Evidence limit: blows go through combat.strike(), not ball contacts, and the ball is put on its way by hand.

const CLOSED := {"flash": 0, "jerk": false, "rings": 1, "sounds": 0, "guarded": true}
const COUNTS := {"flash": 1, "jerk": true, "rings": 0, "sounds": 1, "guarded": false}
const FAST := 12.0

var _t := T.new("mind_hit_reads_test")
var _game
var _mod
var _plate
var _facts := []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.victory_lap = false
	_game.events.world_fact.connect(func(kind: String, _at: Vector3): _facts.append(kind))
	Harness.boot(_game)
	Harness.enter_world(_game, 3)
	_game.run.set_max_hp(100000.0)
	_mod = Harness.module(_game, 3)
	_plate = BossPlate.new()
	_plate.set_process(false)
	root.add_child(_plate)
	_plate.bind(_mod.warden)
	await _reads()
	await _late()
	await _light()
	await _breaks()
	await _back_up()
	await _last_piece()
	_plate.free()
	_game.free()
	quit(_t.verdict())


func _until(done: Callable, cap := 2700) -> bool:
	for i in cap:
		if done.call():
			return true
		await physics_frame
	return false


func _seconds(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _shut_and_ready() -> bool:
	return _mod.beat.running and not _mod.guard_open() and _mod.beat.count() < Mind.BANG and not _mod.just_struck()


# The ball `out` metres from the machine and `up` above the floor, going at it with `speed`.
func _put(out: float, speed := 0.0, up := 0.0) -> void:
	var hub: Vector3 = _mod.warden.global_position
	var at: Vector3 = _mod.drop_point(hub.x + out, hub.z, _game.tuning.RADIUS) + Vector3.UP * up
	_game.player.reset_to(at, Vector3.LEFT * speed)
	_game.player.state.velocity = Vector3.LEFT * speed
	_game.player.state.grounded = up == 0.0


# One blow, and everything it said about itself.
func _blow(boss = _mod, force := 30.0) -> Dictionary:
	var fx = _game.presentation.player_fx
	var cam: Camera3D = fx.camera.cam
	var hub: Vector3 = _mod.warden.global_position
	cam.look_at_from_position(hub + Vector3(20.0, 9.0, 0.0), hub)
	fx.might = 1.0
	var flashes: int = fx.spawned.get("impact_frame", 0)
	_facts.clear()
	_game.ctx.boss = boss
	_game.ctx.spawner.strike(_mod.warden, "ram", force)
	_game.ctx.boss = _mod
	var flash: int = fx.spawned.get("impact_frame", 0) - flashes
	await physics_frame
	await physics_frame
	return {"flash": flash, "jerk": _mod.find_child("MindDress", true, false).jerked() > 0.3, "rings": _facts.count("mind_blocked"),
		"sounds": _facts.count("mind_struck"), "guarded": _guarded()}


func _guarded() -> bool:
	return Harpoon.warden_guarded({"body": _mod.warden})


func _reads() -> void:
	await _until(_shut_and_ready)
	_put(5.0)
	var missed := await _blow()
	_t.eq("a blow on the shut guard rings, says guarded, and nothing more", missed, CLOSED)
	_t.check("and the tower shows the stop sign", _mod.gloves.get_node("ShutSign").visible)
	_t.eq("and it wears nothing off the piece", [_plate.wear(), _plate.guard()], [0.0, 0.0])
	await _seconds(1.0)
	await _until(_shut_and_ready)
	var planted := await _blow(null)
	_t.eq("planted: without the Mind's word the same blow flashes", planted["flash"], 1)

	await _until(func(): return _mod.guard_open())
	_put(5.0)
	_t.check("open, the piece is still whole and the ring on the machine has its time", _plate.wear() == 0.0 and _plate.open_left() > 0.5,
		"wear %.2f, time %.2f" % [_plate.wear(), _plate.open_left()])
	_mark_is_in_reach()
	await _mark_waits_for_the_lens()
	var hit := await _blow()
	_t.check("and no stop sign on it", not _mod.gloves.get_node("ShutSign").visible)
	_t.eq("a blow that counts flashes, throws the machine back and has its own sound", hit, COUNTS)
	var told: float = _mod.clock
	_mod.clock += Mind.STRUCK_SECONDS
	_t.check("planted: without that second the guard is called shut at once", _guarded())
	_mod.clock = told
	await _seconds(PlayerFx.FRAME_GAP_S)
	var again := await _blow()
	_t.check("a second blow in the same turn does not flash", again["flash"] == 0 and again["sounds"] == 0, str(again))
	await _until(func(): return _mod.clock - told > Mind.STRUCK_SECONDS - 0.1)
	_t.check("for a second nobody calls it guarded", not _guarded())
	await _until(func(): return _mod.clock - told > Mind.STRUCK_SECONDS + 0.1)
	_t.check("then it is guarded again", _guarded() or _mod.guard_open())

	_t.eq("one blow of three is a third of the piece", _plate.guard_fields(), {"of": MindGuard.BLOWS, "done": 1})
	var steady := true
	var charged := false
	while _mod.clock - told < 9.0:
		_put(16.0)
		steady = steady and is_equal_approx(_plate.wear(), 1.0 / 3.0) and _plate.guard() == 0.0 \
			and (_mod.guard_open() or is_equal_approx(_mod.warden.posture(), 100.0 / 3.0))
		charged = charged or _mod.warden.telegraph() != null or _mod.warden.pulses > 0
		await physics_frame
	_t.check("the Mind strikes with its own hands only, never with the pulse of an ordinary Warden", not charged)
	_t.check("the piece stays worn by a third for nine seconds, open and shut", steady, "%.3f, posture %.1f" % [_plate.wear(), _mod.warden.posture()])


# "Hit this now" stands where a rolling ball meets the tower, not on the dial far above it.
func _mark_is_in_reach() -> void:
	for up: float in [3.2, 0.0]:
		_put(5.0, 0.0, up)
		var ball: Vector3 = _game.player.shown_position()
		var at: Vector3 = BossSpot.spot_of(_mod.warden)
		_t.check("%.1f m up, the open mark is within the ball's reach and never below it" % up, at.distance_to(ball) < 4.0 and at.y >= ball.y - 0.01,
			"%.1f m away, %.1f m above it" % [at.distance_to(ball), at.y - ball.y])
		_t.check("planted: the dial is out of its reach", _mod.warden.family_point_at().distance_to(ball) > 5.0)


# Whatever moves the camera last in a frame, the mark still stands on its place in the picture.
class Nudge extends Node:
	var cam: Camera3D

	func _process(_delta: float) -> void:
		cam.global_position += cam.global_basis.x * 0.1


func _mark_waits_for_the_lens() -> void:
	_put(12.0)
	_game.camera.yaw = PI * 0.5
	for i in 6:
		await process_frame
	var nudge := Nudge.new()
	nudge.cam = _game.camera.cam
	nudge.process_priority = 110
	root.add_child(nudge)
	for i in 3:
		await process_frame
	var spot = _game.hud.boss_spot
	var want: Vector2 = nudge.cam.unproject_position(BossSpot.spot_of(_mod.warden))
	_t.check("the open mark stands where the last camera of the frame sees it", spot.shown() and absf(spot.spot().x - want.x) < 2.0, "%s, wants %s" % [spot.spot(), want])
	nudge.free()
	_put(5.0)


# How the ball goes when the guard shuts, whether its blow a moment later counts, and whether the next turn is still good.
func _late() -> void:
	for row in [
		["rolling at it from 7 m", 7.0, FAST, 0.0, 0.2, true],
		["in the air over it", 3.0, 1.0, 9.0, 0.3, true],
		["in the air and there in time", 9.0, 20.0, 5.0, 0.3, true],
		["rolling away from it", 5.0, -FAST, 0.0, 0.2, false],
		["standing beside it", 5.0, 0.0, 0.0, 0.2, false],
		["rolling at it from 14 m", 14.0, FAST, 0.0, 0.2, false],
		["rolling at it, but half a second late", 7.0, FAST, 0.0, 0.5, false],
	]:
		_mod.guard.start_piece()
		await _until(_shut_and_ready)
		await _until(func(): return _mod.guard_open())
		while _mod.shows_open():
			_put(row[1], row[2], row[3])
			await physics_frame
		var shut: float = _mod.clock
		while _mod.clock - shut < row[4]:
			_put(16.0)
			await physics_frame
		var said := await _blow()
		_t.eq("%s: %s" % [row[0], "still counts" if row[5] else "does not count"], [_mod.guard.blows, said["sounds"], said["flash"]], [1, 1, 1] if row[5] else [0, 0, 0])
		_t.check("%s: then the guard is shut" % row[0], not _mod.guard_open())
		_mod.guard.start_piece()
		await _until(func(): return _mod.guard_open())
		_put(5.0)
		await _blow()
		_t.eq("%s: and the next turn takes its blow" % row[0], _mod.guard.blows, 1)


# A ball without armour rolls up at an easy speed. Its blow on the open guard counts, so nothing may ring as if it bounced off.
func _light() -> void:
	var deflected := [0]
	var heard := func(_enemy, _kind, _punch, _plating): deflected[0] += 1
	_game.run.mass = 0.0
	_mod.guard.start_piece()
	await _until(_shut_and_ready)
	await _until(func(): return _mod.guard_open())
	_put(5.0)
	_game.events.strike_deflected.connect(heard)
	var hit := await _blow(_mod, 11.0)
	_t.eq("a light ball's blow that counts looks and sounds like one", [hit, deflected[0]], [COUNTS, 0])
	_game.events.strike_deflected.disconnect(heard)


# A weight that falls right after a blow opens the guard again. The ball still lies where it struck, and is not told to back
# up before that blow is a second old.
func _back_up() -> void:
	_mod.jump_to_phase(3)
	await _until(func(): return _mod.phase == 3 and _mod.guard_open())
	_put(5.0)
	var hit := await _blow()
	var told: float = _mod.clock
	_t.eq("a blow in the weight phase counts", hit["sounds"], 1)
	_mod.room.weight_fell.emit(_mod.warden.global_position)
	var early := 0
	var opened := false
	while _mod.clock - told < Mind.STRUCK_SECONDS - 0.05:
		_put(5.0)
		await physics_frame
		opened = opened or _mod.guard_open()
		early += int(_mod.job() == "mind_run_up")
	_t.check("the weight opens the guard again", opened)
	_t.eq("nobody says back up while that blow is fresh", early, 0)
	for i in 60:
		_put(5.0)
		await physics_frame
	_t.eq("a ball that still leans on it is told then", _mod.job(), "mind_run_up")


func _last_piece() -> void:
	_mod.jump_to_phase(4)
	await _until(func(): return _mod.phase == 4)
	await physics_frame
	_t.eq("the last piece wants two blows and starts whole", _plate.guard_fields(), {"of": 2, "done": 0})
	await _sign_clears()
	await _faces()


# The camera follows the ball, so a sign between the two would hide it. One beyond the ball is whole.
func _sign_clears() -> void:
	await _seconds(0.5)
	var look: BaseMaterial3D = _mod.gloves.find_child("StopSign", true, false).get_node("Plate").material_override
	var out: float = _game.camera.cam.global_position.distance_to(_game.player.ball_position())
	var shown := func(at: float) -> float: return clampf(inverse_lerp(look.distance_fade_min_distance, look.distance_fade_max_distance, at), 0.0, 1.0)
	_t.check("a stop sign in front of the ball is gone, and one behind it is whole", shown.call(out - 1.7) == 0.0 and shown.call(out + 0.3) == 1.0,
		"ball %.1f m from the camera, fades %.1f to %.1f m" % [out, look.distance_fade_min_distance, look.distance_fade_max_distance])


# In the last phase the way in is behind the glove. A blow it turns away has to meet the glove: it stands in the ball's line.
func _faces() -> void:
	for speed: float in [14.0, 24.0]:
		for degrees: float in [0.0, 40.0, -78.0, 78.0]:
			await _until(func(): return _mod.attacks.is_empty() and not _mod.gloves.slapping() and not _mod.listens() and not _mod.just_struck())
			var out := 14.0
			var line := Vector3.ZERO
			while out > 3.6:
				var hub: Vector3 = _mod.warden.global_position
				line = _mod.gloves.facing.rotated(Vector3.UP, deg_to_rad(degrees))
				var at: Vector3 = _mod.drop_point(hub.x + line.x * out, hub.z + line.z * out, _game.tuning.RADIUS)
				_game.player.reset_to(at, -line * speed)
				await physics_frame
				out -= speed / Engine.physics_ticks_per_second
			var off := rad_to_deg(_mod.gloves.lone_at().slide(Vector3.UP).angle_to(line))
			_t.check("%d degrees round it at %d m/s: the glove is in the ball's line, and the guard shut" % [degrees, speed],
				off < 20.0 and not _mod.guard_open(), "%.0f degrees off" % off)


# What broke has the picture first. The plate flies past the ball, never over it, and the gloves come after it.
func _breaks() -> void:
	var gloves: Node3D = _mod.gloves
	_put(5.0)
	_game.camera.yaw = PI * 0.5
	await _seconds(0.5)
	_facts.clear()
	_mod.jump_to_phase(2)
	var plate: Node3D = _game.ctx.root.find_child("MindPlateOff", true, false)
	if not _t.check("a plate leaves the machine when a piece breaks", plate != null):
		return
	var cam: Camera3D = _game.camera.cam
	var clock := 0.0
	var seen := 0.0
	var near := INF
	var came := -1.0
	var raised := -1.0
	while clock < 1.9:
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		if is_instance_valid(plate):
			seen += 1.0 / Engine.physics_ticks_per_second if cam.is_position_in_frustum(plate.global_position) else 0.0
			near = minf(near, plate.global_position.distance_to(_game.player.ball_position()))
		if came < 0.0 and gloves.get_children().any(func(hand): return hand.has_node("StopSign") and hand.visible):
			came = clock
		raised = clock if raised < 0.0 and _mod.room.kickers_up() else raised
	_t.check("it is in the picture for half a second or more", seen >= 0.5, "%.2f s" % seen)
	_t.check("and never comes near the ball", near > 3.5, "%.1f m" % near)
	_t.check("the gloves and the ramps come after it", came >= Mind.PLATE_SECONDS - 0.02 and raised >= Mind.PLATE_SECONDS - 0.02, "gloves %.2f s, ramps %.2f s" % [came, raised])
	_t.eq("it lands once", _facts.count("mind_plate"), 1)
	await _seconds(1.5)
	_t.check("and is gone a moment later", not is_instance_valid(plate))
