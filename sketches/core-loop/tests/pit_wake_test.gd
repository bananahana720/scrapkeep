# smoke: timeout=600s fixed-fps=60 (the real Pit, the real ball, headless)
extends SceneTree

# The Pit's Warden sleeps until the ball goes to him on purpose: up a ramp, onto a skip, or into him or his cage.
# Rolling over the floor, past his tower or under it, lying near it, or landing there from a cable or the geyser opens nothing: no
# fight, no falling ore, no crews held off. A ball that is near is told what to do all the same: the job is said and the
# mark stands on a ramp. Shots do him no harm while he sleeps, he shows it and the arrow over the ramp with the mark
# comes out. A run that is continued in the middle of his fight finds him awake.
# `60`, `90` or `120` after `--` runs that rate alone, `continue` the continued run alone; `rolls` counts how often a
# roll over the floor climbs a ramp.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const Continued := preload("res://tests/support/continued_run.gd")

const RATES := [60, 90, 120]
const REST := 1.05
const SPEED := 24.0
# Rolls by over the floor, each: how near to the middle, on which side, in degrees from the way north, which way round,
# and how fast. They keep clear of the tower's legs, so that nothing turns the ball aside.
const BY := [[5.0, 225.0, 1.0, 34.0], [10.0, 225.0, 1.0, 34.0], [15.0, 190.0, -1.0, 34.0], [20.0, 225.0, 1.0, 34.0],
	[25.0, 225.0, 1.0, 34.0], [30.0, 225.0, -1.0, 24.0], [35.0, 225.0, -1.0, 24.0], [40.0, 225.0, 1.0, 14.0],
	[45.0, 225.0, -1.0, 34.0], [50.0, 225.0, 1.0, 24.0], [55.0, 225.0, -1.0, 24.0], [60.0, 225.0, 1.0, 34.0],
	# Across the foot of a ramp and across its lower half.
	[70.0, 0.0, 1.0, 24.0], [62.0, 0.0, 1.0, 24.0]]
const BY_FROM := 45.0
const BY_PAST := 15.0
const BY_MOST_SECONDS := 9.0
# The ground bends a line a little: so many metres, or this share of the way from the middle, are still the same roll.
const BY_OFF := 2.0
const BY_OFF_SHARE := 0.06
const AWAY := 90.0
# A ball that lies there, so many metres from the middle, on the side without a ramp.
const STANDS := [8.0, 20.0]
const STAND_SECONDS := 6.0
# In front of him, in sight of both ramps, for longer than the machine waits before it calls.
const WATCHES := 40.0
const WATCH_SECONDS := 21.0
const RAMS := [[180.0, 24.0], [270.0, 12.0]]
# Where the ways through the air set a ball down, from the layout: place, and the way it still flies.
const LANDINGS := {"the geyser": [Vector2(0.0, 240.0), Vector2(70.0, 112.0)], "the floor cable": [Vector2(50.0, 150.0), Vector2(-112.0, 175.0)],
	"the overlook cable": [Vector2(-55.0, 235.0), Vector2(108.0, -79.0)], "the lift": [Vector2(18.0, 236.0), Vector2(0.0, 0.0)]}
const CLIMBS := [12.0, 31.0]
const SHOT_COUNT := 40
const SHOT_EVERY := 0.25
const SHOTS := ["shot", "blast", "arc", "debris"]
const COUNTED_ROLLS := 60

var t := T.new("pit_wake_test")
var game
var player
var warden
var pit
var answers := 0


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
	game.events.world_fact.connect(func(id: String, _at: Vector3) -> void: answers += int(id == "hoist_tap"))
	game.flow.press_start()
	game.flow.choose_class(0)
	await _again()
	var parts := OS.get_cmdline_user_args()
	if t.check("the Pit stands its hoist", pit != null) and parts != PackedStringArray(["continue"]):
		var rate := Engine.physics_ticks_per_second
		for hz: int in RATES:
			if parts.is_empty() or str(hz) in parts:
				Engine.physics_ticks_per_second = hz
				await _sleeps(hz)
				await _told(hz)
				await _shot_at(hz)
				await _wakes(hz)
		Engine.physics_ticks_per_second = rate
		if "rolls" in parts:
			await _count()
	game.free()
	if parts.is_empty() or "continue" in parts:
		await _continued()
	quit(t.verdict())


# The stage as it stands when the ball first comes in.
func _again() -> void:
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if pit != null:
		warden.mount_driver.pit.begin_with_cage(warden, false)


func _asleep() -> bool:
	return not pit.awake() and not game.flow.engaged() and pit.ore.falls.is_empty() and pit.ore.landed == 0 \
		and not game.world.director.paused and game.flow.beacon.phase == game.flow.beacon.IDLE


func _awake() -> bool:
	return pit.awake() and game.flow.engaged() and pit.job(warden) == "slam_skip"


func _roll(from: Vector2, velocity: Vector2, seconds: float, high := REST) -> void:
	player.source.hold = {}
	player.reset_to(Vector3(from.x, pit.rig.ground.height(from.x, from.y) + high, from.y), Vector3(velocity.x, 0.0, velocity.y))
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _middle() -> Vector2:
	return Vector2(pit.rig.global_position.x, pit.rig.global_position.z)


static func _side(deg: float) -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(deg))


# How near the ball came to the middle, and how far it went on past its nearest place.
func _roll_by(row: Array) -> Dictionary:
	var along := _side(row[1] + 90.0 * row[2])
	var from: Vector2 = _middle() + _side(row[1]) * row[0] - along * BY_FROM
	player.source.hold = {}
	player.reset_to(Vector3(from.x, pit.rig.ground.height(from.x, from.y) + REST, from.y), Vector3(along.x, 0.0, along.y) * row[3])
	var run := {"near": INF, "past": -BY_FROM}
	for i in roundi(BY_MOST_SECONDS * Engine.physics_ticks_per_second):
		await physics_frame
		var ball := Vector2(player.shown_position().x, player.shown_position().z) - _middle()
		run["near"] = minf(run["near"], ball.length())
		run["past"] = ball.dot(along)
		if run["past"] >= BY_PAST:
			break
	return run


func _sleeps(hz: int) -> void:
	var whole := [warden.hp, warden.chunks_left()]
	for row: Array in BY:
		var id := "a roll by at %.0f m, %.0f m/s" % [row[0], row[3]]
		var run := await _roll_by(row)
		t.check("%s goes past him, at %d Hz" % [id, hz], run["past"] >= BY_PAST and absf(run["near"] - row[0]) <= maxf(BY_OFF, BY_OFF_SHARE * row[0]), str(run))
		if not t.check("%s leaves him asleep, at %d Hz" % [id, hz], _asleep(), _state()):
			await _again()
	for r: float in STANDS:
		await _roll(_middle() + _side(225.0 if r > Rig.DECK_RADIUS else 180.0) * r, Vector2.ZERO, STAND_SECONDS)
		if not t.check("a ball left lying at %.0f m leaves him asleep, at %d Hz" % [r, hz], _asleep(), _state()):
			await _again()
	t.eq("and none of them costs him anything, at %d Hz" % hz, [warden.hp, warden.chunks_left()], whole)
	for way: String in LANDINGS:
		var land: Array = LANDINGS[way]
		await _roll(land[0], (land[1] as Vector2).normalized() * 14.0, 0.6, 6.0)
		if not t.check("a landing from %s leaves him asleep, at %d Hz" % [way, hz], _asleep(), _state()):
			await _again()


# A ball that only stands there is told what to do, and that is all.
func _told(hz: int) -> void:
	await _roll(_middle() + _side(225.0) * WATCHES, Vector2.ZERO, 0.5)
	var whole: float = game.run.hp
	var woke := 0
	var untold := 0
	for i in roundi(WATCH_SECONDS * hz):
		await physics_frame
		woke += int(not _asleep())
		var marks: Array = pit.targets(warden)
		untold += int(pit.job(warden) != "slam_skip" or marks.size() != 1 or marks[0]["what"] != "skip")
	t.eq("a ball that stands %.0f m from him is told to slam a skip, by one mark on a ramp, at %d Hz" % [WATCHES, hz], untold, 0)
	t.eq("and nothing starts for it: no fight, no ore, no crews held off, no harm, at %d Hz" % hz, [woke, game.run.hp], [0, whole])


func _state() -> String:
	return "awake %s, engaged %s, job '%s', ore %d, ball %s" % [pit.awake(), game.flow.engaged(), pit.job(warden), pit.ore.falls.size() + pit.ore.landed,
		player.shown_position() - pit.rig.global_position]


func _shot_at(hz: int) -> void:
	await _roll(_middle() + Vector2(-45.0, 0.0), Vector2.ZERO, 0.2)
	var whole := [warden.hp, warden.chunks_left()]
	var before := answers
	var every := maxi(1, roundi(SHOT_EVERY * hz))
	var pointed := [0, 0]
	for i in SHOT_COUNT * every:
		if i % every == 0:
			game.combat.strike(warden, SHOTS[(i / every) % SHOTS.size()], 60.0)
		await physics_frame
		for skip in 2:
			pointed[skip] += int(pit.rig.arrow_shown(skip))
	t.check("%d shots from outside leave him asleep, at %d Hz" % [SHOT_COUNT, hz], _asleep(), _state())
	# What a player throws from afar can count as a ram.
	game.combat.strike(warden, "ram", 60.0, "", "disc_punt")
	await physics_frame
	t.check("a thrown disc leaves him asleep, at %d Hz" % hz, _asleep(), _state())
	t.eq("and at full strength, at %d Hz" % hz, [warden.hp, warden.chunks_left()], whole)
	t.check("and he shows that they do nothing, at %d Hz" % hz, answers - before >= 2, "%d answers" % (answers - before))
	var marked: int = pit.mark_on.held
	t.check("and the arrow comes out over the skip with the mark alone, at %d Hz" % hz, pointed[marked] > hz and pointed[1 - marked] == 0, "ticks %s" % str(pointed))


func _wakes(hz: int) -> void:
	for skip in pit.rig.bearings.size():
		for speed: float in CLIMBS:
			await _climb(skip, speed)
			var up: float = (player.shown_position() - pit.rig.global_position).dot(pit.rig.bearings[skip])
			t.check("climbing ramp %d at %.0f m/s wakes him on the ramp, at %d Hz" % [skip, speed, hz], _awake() and up > Rig.CREST, _state())
			await _again()
	for skip in pit.rig.bearings.size():
		var out: Vector3 = pit.rig.bearings[skip]
		var skip_at := _middle() + Vector2(out.x, out.z) * (Rig.LIP + Rig.CREST) * 0.5
		await _roll(skip_at, Vector2.ZERO, 1.0, 8.0)
		t.check("dropping onto skip %d wakes him, at %d Hz" % [skip, hz], _awake(), _state())
		await _again()
	for row: Array in RAMS:
		await _roll(_middle() + _side(row[0]) * 14.0, -_side(row[0]) * row[1], 1.5)
		t.check("one ram at %.0f m/s from %.0f degrees wakes him, at %d Hz" % [row[1], row[0], hz], _awake(), _state())
		await _roll(_middle() + _side(225.0) * AWAY, Vector2.ZERO, 0.5)
		t.check("and he stays awake once the ball is away, at %d Hz" % hz, _awake(), _state())
		await _again()


func _climb(skip: int, speed: float) -> void:
	var out: Vector3 = pit.rig.bearings[skip]
	var way := Vector2(out.x, out.z)
	player.source.hold = {"move": Vector2(0, 1)}
	var from := _middle() + way * (Rig.FOOT + 2.0)
	player.reset_to(Vector3(from.x, pit.rig.ground.height(from.x, from.y) + REST, from.y), -out * speed)
	game.camera.snap(-out)
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if pit.awake():
			break
	await physics_frame


# The game is closed and continued: before his fight, in the middle of it, and once more after that. A retry finds him asleep.
func _continued() -> void:
	var run := Continued.new(self, "pit_wake_test")
	await run.start(3)
	_take(run.game)
	await run.ticks(5)
	t.check("a run continued before his fight finds him asleep", await _again_in(run) and not pit.awake() and not game.flow.engaged())
	var out: Vector3 = pit.rig.bearings[0]
	var skip_at := _middle() + Vector2(out.x, out.z) * (Rig.LIP + Rig.CREST) * 0.5
	await _roll(skip_at, Vector2.ZERO, 1.0, 8.0)
	t.check("the skip wakes him in that run", _awake(), _state())
	for time in ["", " a second time"]:
		var went: bool = await _again_in(run)
		var far := Vector2(player.shown_position().x, player.shown_position().z).distance_to(_middle())
		t.check("a run continued in the middle of his fight%s is still in it" % time, went and _awake() and far > AWAY, "%s, %.0f m from him" % [_state(), far])
	game.flow.retry_stage()
	await run.ticks(5)
	_take(game)
	t.check("a retry finds him asleep", not pit.awake() and not game.flow.engaged(), _state())
	run.close()


func _again_in(run) -> bool:
	run.game.flow.keep_now()
	var went: bool = await run.again()
	await run.built()
	_take(run.game)
	return went


func _take(with) -> void:
	game = with
	player = game.player
	warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null
	if pit != null:
		warden.mount_driver.pit.begin_with_cage(warden, false)


# How often a roll straight over the floor climbs a ramp by chance. It says so and judges nothing.
func _count() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var woke := {}
	for k in COUNTED_ROLLS:
		var along := Vector2.UP.rotated(dice.randf() * TAU)
		var beside := along.orthogonal() * dice.randf_range(-AWAY, AWAY)
		var speed := dice.randf_range(17.0, 31.0)
		player.source.hold = {}
		var from := _middle() + beside - along * AWAY
		player.reset_to(Vector3(from.x, pit.rig.ground.height(from.x, from.y) + REST, from.y), Vector3(along.x, 0.0, along.y) * speed)
		for i in roundi(2.0 * AWAY / speed * Engine.physics_ticks_per_second):
			await physics_frame
			if pit.awake():
				break
		if pit.awake():
			var r := Vector2(player.shown_position().x, player.shown_position().z).distance_to(_middle())
			var how := "cage" if r < Rig.LIP else ("skip" if r < Rig.CREST else "ramp")
			woke[how] = int(woke.get(how, 0)) + 1
			await _again()
	print("ROLLS %d over the floor, woke him: %s" % [COUNTED_ROLLS, woke])
