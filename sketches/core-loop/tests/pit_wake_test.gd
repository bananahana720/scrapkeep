# smoke: timeout=300s fixed-fps=60 (the real Pit, the real ball, headless)
extends SceneTree

# The Pit's Warden sleeps until the ball goes to him on purpose: up a ramp, onto a skip, or into him or his cage.
# Rolling over the floor, past his tower or under it, or landing there from a cable or the geyser opens nothing: no
# fight, no falling ore, no crews held off, no job. Shots do him no harm while he sleeps, and he shows it.
# `60`, `90` or `120` after `--` runs that rate alone; `rolls` counts how often a roll over the floor climbs a ramp.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

const RATES := [60, 90, 120]
const REST := 1.05
# Rolls over the floor: metres beside the shaft, bearing it rolls along, in degrees from the way north.
const PAST := {"past the tower": [22.0, 135.0], "under the tower": [8.0, 135.0], "across a ramp's foot": [70.0, 90.0], "across a ramp's lower half": [62.0, 90.0]}
const FROM := 90.0
const SPEED := 24.0
# Where the ways through the air set a ball down, from the layout: place, and the way it still flies.
const LANDINGS := {"the geyser": [Vector2(0.0, 240.0), Vector2(70.0, 112.0)], "the floor cable": [Vector2(50.0, 150.0), Vector2(-112.0, 175.0)],
	"the overlook cable": [Vector2(-55.0, 235.0), Vector2(108.0, -79.0)], "the lift": [Vector2(18.0, 236.0), Vector2(0.0, 0.0)]}
const CLIMBS := [12.0, 17.0, 31.0]
const SHOTS_SECONDS := 30.0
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
	game.events.world_fact.connect(func(id: String, _at: Vector3) -> void: answers += int(id == "hoist_nothing"))
	game.flow.press_start()
	game.flow.choose_class(0)
	await _again()
	var parts := OS.get_cmdline_user_args()
	if t.check("the Pit stands its hoist", pit != null):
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
	for way: String in PAST:
		var along := Vector2.UP.rotated(deg_to_rad(PAST[way][1]))
		var beside := Vector2.UP.rotated(deg_to_rad(PAST[way][1] - 90.0)) * float(PAST[way][0])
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
	for i in roundi(SHOTS_SECONDS * hz):
		if i % every == 0:
			game.combat.strike(warden, SHOTS[(i / every) % SHOTS.size()], 60.0)
		await physics_frame
	t.check("%.0f s of shots from outside leave him asleep, at %d Hz" % [SHOTS_SECONDS, hz], _asleep(), _state())
	t.eq("and at full strength, at %d Hz" % hz, [warden.hp, warden.chunks_left()], whole)
	t.check("and he shows that they do nothing, at %d Hz" % hz, answers - before >= 4, "%d answers" % (answers - before))


func _wakes(hz: int) -> void:
	for skip in pit.rig.bearings.size():
		for speed: float in CLIMBS:
			await _climb(skip, speed)
			t.check("climbing ramp %d at %.0f m/s wakes him, at %d Hz" % [skip, speed, hz], _awake(), _state())
			await _again()
	var out: Vector3 = pit.rig.bearings[0]
	var skip_at := _middle() + Vector2(out.x, out.z) * (Rig.LIP + Rig.CREST) * 0.5
	await _roll(skip_at, Vector2.ZERO, 1.0, 12.0)
	t.check("dropping onto a skip wakes him, at %d Hz" % hz, _awake(), _state())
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
