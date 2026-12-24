# smoke: timeout=300s fixed-fps=60 (the real Pit, the real ball, headless)
extends SceneTree

# The Pit's Warden sleeps until the ball goes to him on purpose: up a ramp, onto a skip, or into him or his cage.
# Rolling over the floor, past his tower or under it, or landing there from a cable or the geyser opens nothing: no
# fight, no falling ore, no crews held off, no job. Shots do him no harm while he sleeps, he shows it and the arrow
# over the nearer skip comes out. A run that is continued in the middle of his fight finds him awake.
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
# Rolls over the floor: metres beside the shaft, bearing it rolls along, in degrees from the way north.
const ACROSS := {"across a ramp's foot": [70.0, 90.0], "across a ramp's lower half": [62.0, 90.0]}
const FROM := 90.0
const SPEED := 24.0
# Rolls by, on the side where no ramp stands: so many metres from the middle at the nearest, one after the other at each speed.
const BY := [5.0, 10.0, 15.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0, 50.0, 55.0, 60.0]
const BY_SPEEDS := [14.0, 24.0, 34.0]
const BY_FROM := 45.0
const BY_LONG := 110.0
# Where the ways through the air set a ball down, from the layout: place, and the way it still flies.
const LANDINGS := {"the geyser": [Vector2(0.0, 240.0), Vector2(70.0, 112.0)], "the floor cable": [Vector2(50.0, 150.0), Vector2(-112.0, 175.0)],
	"the overlook cable": [Vector2(-55.0, 235.0), Vector2(108.0, -79.0)], "the lift": [Vector2(18.0, 236.0), Vector2(0.0, 0.0)]}
const CLIMBS := [12.0, 17.0, 31.0]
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


func _asleep() -> bool:
	return not pit.awake() and not game.flow.engaged() and pit.job(warden) == "" and pit.ore.falls.is_empty() and pit.ore.landed == 0 \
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


func _sleeps(hz: int) -> void:
	var whole := [warden.hp, warden.chunks_left()]
	var out := Vector2(-1.0, 1.0).normalized()
	for i in BY.size():
		var speed: float = BY_SPEEDS[i % BY_SPEEDS.size()]
		var along := out.orthogonal() * (1.0 if i % 2 == 0 else -1.0)
		await _roll(_middle() + out * BY[i] - along * BY_FROM, along * speed, BY_LONG / speed)
		if not t.check("a roll by at %.0f m, %.0f m/s leaves him asleep, at %d Hz" % [BY[i], speed, hz], _asleep(), _state()):
			await _again()
	t.eq("and costs him nothing, at %d Hz" % hz, [warden.hp, warden.chunks_left()], whole)
	for way: String in ACROSS:
		var along := Vector2.UP.rotated(deg_to_rad(ACROSS[way][1]))
		var beside := Vector2.UP.rotated(deg_to_rad(ACROSS[way][1] - 90.0)) * float(ACROSS[way][0])
		await _roll(_middle() + beside - along * FROM, along * SPEED, 2.0 * FROM / SPEED)
		if not t.check("a roll %s leaves him asleep, at %d Hz" % [way, hz], _asleep(), _state()):
			await _again()
	for way: String in LANDINGS:
		var land: Array = LANDINGS[way]
		await _roll(land[0], (land[1] as Vector2).normalized() * 14.0, 0.6, 6.0)
		if not t.check("a landing from %s leaves him asleep, at %d Hz" % [way, hz], _asleep(), _state()):
			await _again()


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
	var nearer: int = pit.best_skip(player.ball_position())
	t.check("and the arrow comes out over the nearer skip alone, at %d Hz" % hz, pointed[nearer] > hz and pointed[1 - nearer] == 0, "ticks %s" % str(pointed))


func _wakes(hz: int) -> void:
	for skip in pit.rig.bearings.size():
		for speed: float in CLIMBS:
			await _climb(skip, speed)
			t.check("climbing ramp %d at %.0f m/s wakes him, at %d Hz" % [skip, speed, hz], _awake(), _state())
			await _again()
	for skip in pit.rig.bearings.size():
		var out: Vector3 = pit.rig.bearings[skip]
		var skip_at := _middle() + Vector2(out.x, out.z) * (Rig.LIP + Rig.CREST) * 0.5
		await _roll(skip_at, Vector2.ZERO, 1.0, 8.0)
		t.check("dropping onto skip %d wakes him, at %d Hz" % [skip, hz], _awake(), _state())
		await _again()
	await _roll(_middle() + Vector2(-20.0, 20.0), Vector2(1.0, -1.0).normalized() * SPEED, 1.5)
	t.check("one ram wakes him, at %d Hz" % hz, _awake(), _state())
	await _roll(_middle() + Vector2(-60.0, 60.0), Vector2.ZERO, 0.5)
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
	await _roll(skip_at, Vector2.ZERO, 0.5, 8.0)
	t.check("the skip wakes him in that run", _awake(), _state())
	for time in ["", " a second time"]:
		var went: bool = await _again_in(run)
		var far := Vector2(player.shown_position().x, player.shown_position().z).distance_to(_middle())
		t.check("a run continued in the middle of his fight%s is still in it" % time, went and _awake() and far > FROM, "%s, %.0f m from him" % [_state(), far])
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


# How often a roll straight over the floor climbs a ramp by chance. It says so and judges nothing.
func _count() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var woke := {}
	for k in COUNTED_ROLLS:
		var along := Vector2.UP.rotated(dice.randf() * TAU)
		var beside := along.orthogonal() * dice.randf_range(-FROM, FROM)
		var speed := dice.randf_range(17.0, 31.0)
		player.source.hold = {}
		var from := _middle() + beside - along * FROM
		player.reset_to(Vector3(from.x, pit.rig.ground.height(from.x, from.y) + REST, from.y), Vector3(along.x, 0.0, along.y) * speed)
		for i in roundi(2.0 * FROM / speed * Engine.physics_ticks_per_second):
			await physics_frame
			if pit.awake():
				break
		if pit.awake():
			var r := Vector2(player.shown_position().x, player.shown_position().z).distance_to(_middle())
			var how := "cage" if r < Rig.LIP else ("skip" if r < Rig.CREST else "ramp")
			woke[how] = int(woke.get(how, 0)) + 1
			await _again()
	print("ROLLS %d over the floor, woke him: %s" % [COUNTED_ROLLS, woke])
