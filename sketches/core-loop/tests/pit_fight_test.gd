# smoke: timeout=360s (the real Pit, the real ball, headless)
extends SceneTree

# The Pit fight end to end. The real ball is rolled at the real skips on the real ground at three speeds and three
# lanes and slams them: every run must bring the Warden level, keep its speed and ram it on the way through.
# Then one whole fight, from the first slam to the open gate. `-- skip0`, `-- skip1` or `-- fight` runs one part.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

const SPEEDS := [14.0, 24.0, 34.0]
const LANES := [-5.0, 0.0, 5.0]
const START := 90.0
const HOP := 36.0
const HOP_PER_SPEED := 0.4
const SLAM_FROM := 41.0
const SLAM_TO := 24.0
const RUN_SECONDS := 8.0
const HEFT := 3.0
const KEPT := 0.9
const SLOWEST_OUT := 15.0

var t := T.new("pit_fight_test")
var game
var player
var warden
var pit


func _initialize() -> void:
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		var parts := OS.get_cmdline_user_args()
		for skip in pit.rig.skips.size():
			if parts.is_empty() or "skip%d" % skip in parts:
				await _table(skip)
		if parts.is_empty() or "fight" in parts:
			await _whole_fight()
	quit(t.verdict())


func _open() -> void:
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
	game.ctx.spawner.heft_override = HEFT
	warden = game.flow.warden
	pit = warden.mount_driver.pit if is_instance_valid(warden) and warden.mount_driver != null else null


func _table(skip: int) -> void:
	var missed := []
	var slowed := []
	var unmet := []
	print("skip bearing | speed in | lane | landed at | drive | level after | meets it after | speed: crest, off the skip, after the Warden")
	for speed: float in SPEEDS:
		for lane: float in LANES:
			var run := await _throw(skip, speed, lane, "slam")
			var id := "skip %d, %.0f m/s, lane %+.0f" % [skip, speed, lane]
			print("%d | %.0f | %+.0f | %s | %.0f | %s | %s | %.0f, %.0f, %.0f" % [skip * 90, speed, lane, run["landed"], run["punch"],
				run["level_s"], run["ram_s"], run["crest"], run["off"], run["past"]])
			if run["level_s"] is String:
				missed.append(id)
			if run["off"] < minf(SLOWEST_OUT, run["crest"] * KEPT) or run["cut"] > 0.1:
				slowed.append("%s: %.0f to %.0f, cut %.2f" % [id, run["crest"], run["off"], run["cut"]])
			if not run["took"]:
				unmet.append(id)
	t.eq("every slam from every speed and lane brings the Warden level", missed, [])
	t.eq("no run is slowed by the machine", slowed, [])
	t.eq("the ball that slammed meets the Warden on the same roll", unmet, [])


func _fresh() -> void:
	pit.hoist.phase = Hoist.Phase.SKIP
	pit.hoist.height = 0.0
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0
	pit.hoist.idle = 0.0
	pit.hoist.drops.fill(0.0)
	for i in pit.perches.size():
		if pit.perches[i] != null:
			for drone in pit.perches[i].alive():
				drone.queue_free()
			pit.perches[i] = null
	pit.ore.clear()
	warden.posture_model().chunks = 4
	warden.posture_model().step(99.0)


func _throw(skip: int, speed: float, lane: float, way: String, keep := false) -> Dictionary:
	if not keep:
		_fresh()
	var rig = pit.rig
	var out: Vector3 = rig.bearings[skip]
	var middle: Vector3 = rig.global_position
	var from := middle + out * START + out.cross(Vector3.UP) * lane
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	var ahead := {"move": Vector2(0, 1)}
	player.source.hold = ahead
	player.reset_to(from, -out * speed)
	game.camera.snap(-out)
	for i in 2:
		await physics_frame
	var run := {"landed": "MISS", "punch": 0.0, "level_s": "never", "ram_s": "never", "crest": 0.0, "off": 0.0, "past": 0.0, "cut": 0.0, "took": false}
	var chunks: int = warden.chunks_left()
	var landed := -1.0
	var hopped := false
	var slams: int = pit.slams
	var before := speed
	var hz := float(Engine.physics_ticks_per_second)
	for i in roundi(RUN_SECONDS * hz):
		await physics_frame
		if not is_instance_valid(warden):
			break
		var clock := i / hz
		var along: float = (player.ball_position() - middle).dot(out)
		var now: float = player.body().linear_velocity.length()
		player.source.hold = ahead
		if way == "slam" and along < HOP + speed * HOP_PER_SPEED and not hopped:
			hopped = true
			player.source.press["jump_pressed"] = true
		if way == "slam" and landed < 0.0 and along < SLAM_FROM and along > SLAM_TO:
			player.source.hold = ahead.merged({"brake_held": true})
		if along > Rig.CREST:
			run["crest"] = now
		if pit.slams > slams and landed < 0.0:
			landed = clock
			run["landed"] = "%.0f m out" % along
			run["punch"] = pit.last_punch
		if landed >= 0.0 and run["level_s"] is String and warden.staggered():
			run["level_s"] = clock - landed
		if along < Rig.LIP - 2.0 and run["off"] == 0.0:
			run["off"] = now
		if warden.chunks_left() < chunks and not run["took"]:
			run["took"] = true
			run["ram_s"] = clock - landed
			run["cut"] = maxf(0.0, 1.0 - now / maxf(before, 0.1))
		before = now
		if along < -Rig.DECK_RADIUS:
			run["past"] = now
			break
	return run


# Slam, roll through, come round, slam the next one: until the props go and the gate opens.
func _whole_fight() -> void:
	_fresh()
	var opened := [false]
	game.events.flow_changed.connect(func(state: String): opened[0] = opened[0] or state == "gates")
	var phases := {}
	var rolls := 0
	while is_instance_valid(warden) and not warden.is_dead() and pit.hoist.phase < Hoist.Phase.FALLING and rolls < 16:
		phases[pit.hoist.phase] = true
		var run := await _throw(rolls % pit.rig.skips.size(), 24.0, 0.0, "roll" if pit.hoist.phase == Hoist.Phase.PROP else "slam", true)
		rolls += 1
		print("roll %d: phase %d, drive %.0f, %s, height %.1f" % [rolls, pit.hoist.phase, run["punch"], "took a piece" if run["took"] else "no piece", pit.hoist.height])
	var rig = pit.rig
	for i in 270:
		await physics_frame
	t.check("the fight can be won by slamming and rolling", not is_instance_valid(warden) or warden.is_dead(), "%d rolls" % rolls)
	t.eq("it went through a free skip, a held skip and the last prop", phases.keys(), [Hoist.Phase.SKIP, Hoist.Phase.SWARM, Hoist.Phase.PROP])
	t.check("the park's gate opens", opened[0], game.flow.state_name())
	t.check("the iron stays and the deck is gone", is_instance_valid(rig) and rig.deck == null)
	if not is_instance_valid(rig):
		return
	player.reset_to(rig.global_position + Vector3(2.0, 1.0, 0.0), Vector3.ZERO)
	player.source.hold = {"move": Vector2(0, 1)}
	var lowest := 0.0
	var highest := -INF
	for i in 400:
		await physics_frame
		var up: float = player.ball_position().y - rig.global_position.y
		lowest = minf(lowest, up)
		if lowest < -3.0:
			highest = maxf(highest, up)
	t.check("the open shaft drops a ball and blows it back out", lowest < -3.0 and highest > Rig.DISH_DEPTH, "down to %.1f, back up to %.1f" % [lowest, highest])
