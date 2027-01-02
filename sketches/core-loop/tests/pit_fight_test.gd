# smoke: solo timeout=360s fixed-fps=15 (the real Pit, the real ball, headless)
extends SceneTree

# The Pit fight end to end. The real ball is rolled at the real skips on the real ground at three speeds and three
# lanes and slams them: every run must bring the Warden level, keep its speed and ram it on the way through.
# Mistimed rolls (slam too early, too late, not at all, off the lane) are thrown too: a miss may cost the lift, never
# the ball's speed. Then one whole fight, from the first slam to the open gate.
# A person comes in at an angle and from the side, so those rolls are thrown as well.
# Before all that, balls roll over the lid he waits under, and nobody is hit.
# `-- hz=60` runs another clock. `-- lid`, `-- skip0`, `-- skip1`, `-- fast`, `-- slants`, `-- sides`, `-- misses`, `-- ore`, `-- retry`, `-- blows` or `-- fight` runs one part.

const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")
const Shares := preload("res://tests/support/shares.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const ShaftDraft := preload("res://src/world/shaft_draft.gd")
const Ore := preload("res://src/combat/pit_ore_fall.gd")
const Fight := preload("res://src/combat/pit_fight.gd")
const Augments := preload("res://src/movement/augments.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const BallBody := preload("res://src/movement/player_ball.gd")
const Combat := preload("res://src/combat/combat.gd")
const FlowRun := preload("res://src/core/flow.gd")
const Ground := preload("res://src/world/terrain.gd")

# Which file plays which parts when none is named. A named part runs from any of them. Every file wakes the Warden
# first: he wakes at the first ball that comes near, and that roll would not compare with the later ones.
const SHARES := {
	"pit_fight_test": ["seated", "wake", "lid", "blows", "rolls", "lens", "ore", "retry", "fight"],
	"pit_fight_ramps_test": ["wake", "ramps"],
	"pit_fight_slams_test": ["wake", "skip0", "skip1", "bar", "misses"],
	"pit_fight_fast_test": ["wake", "fast", "slants"],
	"pit_fight_far_test": ["far"],
	"pit_fight_sides_test": ["wake", "lifted", "sides"],
}
const SPEEDS := [14.0, 24.0, 34.0]
const LANES := [-5.0, 0.0, 5.0]
# What a pilot with a run's cards behind them brings. So fast a ball lands past the skip's lip.
const FAST := [44.0, 50.0, 58.0]
const COMES_UP_S := 1.5
# Over the ramp short of the skip, falling towards it.
const SHORT := [50.0, 58.0]
const START := 90.0
const HOP := 36.0
const HOP_PER_SPEED := 0.4
const WAYS := {
	"slam": {"hop": 0.0, "from": 41.0, "to": 24.0},
	"high": {"hop": 14.0, "from": 57.0, "to": 44.0},
	"slant": {"hop": 0.0, "from": 41.0, "to": 24.0},
	"early": {"hop": 22.0, "from": 66.0, "to": 44.0},
	"late": {"hop": 0.0, "from": 30.0, "to": 12.0},
	"roll": {"hop": -INF, "from": -INF, "to": INF},
}
const MISSES := [["early", 24.0, 0.0], ["early", 34.0, 0.0], ["late", 24.0, 0.0], ["late", 34.0, 0.0],
	["roll", 14.0, 0.0], ["roll", 24.0, 0.0], ["roll", 34.0, 0.0], ["slam", 24.0, -11.0], ["slam", 24.0, 11.0], ["slam", 34.0, 16.0],
	["slant", 30.0, -26.0], ["slant", 30.0, 26.0]]
const SLANTS := [[17.0, -18.0], [17.0, 18.0], [24.0, -18.0], [24.0, 18.0]]
const SLANT_AIM := 44.0
const SIDES := [[36.0, 14.0], [38.0, 24.0], [44.0, 14.0], [58.0, 24.0]]
const SIDE_START := 42.0
const SIDE_SECONDS := 4.0
const SLOW := 6.0
# Over the closed lid: speeds, and how far beside its middle.
const LID_SPEEDS := [5.0, 14.0, 24.0, 34.0]
const LID_LANES := [0.0, 0.7, -1.5]
# Up the ramps: speeds, and how far up the cage stands, 1 for level with the deck.
const RAMP_SPEEDS := [8.0, 14.0, 25.0]
const CAGE_UP := [0.0, 0.5, 1.0]
const RAMP_SECONDS := 14.0
# Across the open Warden: speeds, how far beside his middle, and how high over the deck the ball comes off the ramp.
const BLOW_SPEEDS := [9.0, 16.0, 25.0]
const BLOW_LANES := [0.0, 2.0, 3.7]
const FALL_LANES := [0.0, 3.0]
const BLOW_RISES := [0.0, 3.0, 6.0]
const BLOW_FROM := 11.0
const BLOW_SECONDS := 2.5
# A ball on the lid that starts here, metres off the middle and turn, often needs 1 to 2 s to get away without fixed
# frames, longer than with the drum, though the Warden never touches it. In other runs it is in time (XPASS).
const KNOWN_SLOW := [3.75, 1]
# How far off the middle of the lid a ball lies when the cage comes up under it, and how far it must then get away.
const LID_SPOTS := [0.0, 0.75, 1.5, 2.25, 3.0, 3.75, 4.5]
const GET_AWAY := 4.0
const AWAY_SECONDS := 4.0
# So long in touch with him while it steers away is held. So much later than from the same start with the drum is slow.
const HELD_SECONDS := 0.5
const LATER := 0.25
# The game holds any slam that lands flat: on the bare ground beside the ramp the ball is this slow for 0.46 s,
# and a little longer when it lands facing uphill.
const SLAM_PIN := 0.55
const RUN_SECONDS := 8.0
const LOOK_SECONDS := 15.0
# Ten slams, five up each ramp: speed in, metres off the middle, and how far out the slam is pressed.
const BAR := [[14.0, 0.0, "slam"], [20.0, -4.0, "slam"], [24.0, 4.0, "slam"], [34.0, 0.0, "slam"], [24.0, 0.0, "high"]]
const HEFT := 3.0
const CREW_OUT := 85.0
const KEPT := 0.9
const SLOWEST_OUT := 15.0

# Sample after encounter callbacks, before Jolt can hide a stop by accelerating the ball again.
class RollWatch:
	extends Node

	var player
	var rolling := false
	var slowest := INF
	var where := Vector3.ZERO

	func _physics_process(_delta: float) -> void:
		# Movement owns the brief hold after a slam touches down.
		if not rolling or player.kit.plant_time > 0.0:
			return
		var speed: float = player.body().linear_velocity.length()
		if speed < slowest:
			slowest = speed
			where = player.shown_position()


var t := T.new(Shares.suite(self))
var game
var player
var warden
var pit
var _track := []
var _touched := 0.0
var _whole := true


# The part of the fight that every throw starts in.
var _fresh_phase := Hoist.Phase.SKIP


func _initialize() -> void:
	var parts: Array = OS.get_cmdline_user_args()
	for arg: String in parts:
		if arg.begins_with("hz="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("hz="))
	_whole = Array(T.own_words()).all(func(arg: String): return arg.begins_with("hz="))
	await _open()
	if Shares.mine(self, SHARES.keys()) == 0:
		Shares.all_there(t, SHARES.keys())
	if t.check("the Pit's Warden rides the hoist", pit != null):
		if _plays("seated"):
			_seated()
		# Before anything rolls in: a ball within CALL_REACH wakes the Warden for the rest of the run.
		if _plays("wake"):
			await _wakes()
		# In a game of its own: he has to be asleep when it begins.
		if _plays("far"):
			await _shot_from_afar()
		if _plays("lid"):
			await _lid()
		if _plays("ramps"):
			await _ramps()
		if _plays("blows"):
			await _blows()
		if _plays("lifted"):
			await _lifted()
		if _plays("rolls"):
			await _rolls()
		for skip in pit.rig.skips.size():
			if _plays("skip%d" % skip):
				await _table(skip)
		if _plays("fast"):
			await _fast()
		if _plays("bar"):
			await _bar()
		if _plays("slants"):
			await _slants()
		if _plays("sides"):
			await _sides()
		if _plays("misses"):
			await _misses()
		if _plays("lens"):
			_lens()
		if _plays("ore"):
			_ore_marks()
			_ore_beside_the_way()
			_ore_damage()
		if _plays("retry"):
			await _retry_fall()
		if _plays("fight"):
			await _whole_fight()
	quit(t.verdict())


# A clock alone names no part.
func _plays(part: String) -> bool:
	if not SHARES.values().any(func(parts: Array) -> bool: return part in parts):
		var _nobody := t.check("some file plays the part " + part, false)
	var ours: bool = part in SHARES[Shares.suite(self)]
	return T.plays(part, ours) or _whole and ours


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


# The faster the ball, the further it flies off the crest. It hits the skip all the same, and as hard as on the plate:
# once he has lost a piece, a slam's least worth brings him less than half of the way.
func _fast() -> void:
	for phase in [Hoist.Phase.SKIP, Hoist.Phase.SWARM]:
		_fresh_phase = phase
		await _fast_in(phase)
	_fresh_phase = Hoist.Phase.SWARM
	await _short()
	_fresh_phase = Hoist.Phase.SKIP


# A slam that comes down on the ramp has not hit the skip: once he has lost a piece it lifts him, and not all the way.
func _short() -> void:
	var lifted := []
	var idle := []
	for skip in pit.rig.skips.size():
		for from_middle: float in SHORT:
			_fresh()
			var out: Vector3 = pit.rig.bearings[skip]
			var at: Vector3 = pit.rig.global_position + out * from_middle
			at.y = game.ctx.terrain.height(at.x, at.z) + 9.0
			var slams: int = pit.slams
			player.source.hold = {"brake_held": true}
			player.reset_to(at, -out * 24.0)
			var top := 0.0
			for i in roundi(COMES_UP_S * Engine.physics_ticks_per_second):
				await physics_frame
				if pit.slams > slams:
					player.source.hold = {}
					player.reset_to(pit.rig.global_position + out * START + Vector3.UP * 30.0)
				top = maxf(top, pit.hoist.height)
			var id := "skip %d from %.0f m: %.1f m up" % [skip, from_middle, top]
			print("short ", id, ", slams ", pit.slams - slams, ", punch ", pit.last_punch)
			if warden.staggered():
				lifted.append(id)
			if pit.slams == slams:
				idle.append(id)
	t.eq("a slam on the ramp does not bring him level once he has lost a piece", lifted, [])
	t.eq("and it still lifts him", idle, [])


func _fast_in(phase: int) -> void:
	var missed := []
	for skip in pit.rig.skips.size():
		for speed: float in FAST:
			for lane: float in LANES:
				var run := await _throw(skip, speed, lane, "slam")
				# He takes a second to come up, and by then so fast a ball can be past the deck, where a throw ends.
				var level: bool = not run["level_s"] is String
				for i in roundi(COMES_UP_S * Engine.physics_ticks_per_second):
					if level:
						break
					await physics_frame
					level = warden.staggered()
				print("fast phase %d, skip %d, %.0f m/s, lane %+.0f: landed %s, level %s" % [phase, skip, speed, lane, run["landed"], level])
				if not level:
					missed.append("skip %d, %.0f m/s, lane %+.0f" % [skip, speed, lane])
	t.eq("a slam from a fast ball brings the Warden level in phase %d" % phase, missed, [])


# In at an angle, the way a person arrives, with nobody steering: the trough has to do it.
func _slants() -> void:
	var missed := []
	print("skip | speed in | start to the side | landed at | beside the middle at the crest | drive | level after | meets it after")
	for skip in pit.rig.skips.size():
		for row: Array in SLANTS:
			var run := await _throw(skip, row[0], row[1], "slam", false, true)
			print("%d | %.0f | %+.0f | %s | %+.1f | %.0f | %s | %s" % [skip * 90, row[0], row[1], run["landed"], run["side"], run["punch"], run["level_s"], run["ram_s"]])
			if run["level_s"] is String:
				missed.append("skip %d %s" % [skip, row])
	t.eq("a ball that comes in at an angle still slams the skip", missed, [])


# Straight at the side of the mound, where the ball has no business being.
func _sides() -> void:
	var stuck := []
	print("skip | metres out | speed in | slow for | came out at | deepest under the iron")
	for skip in pit.rig.skips.size():
		for row: Array in SIDES:
			for hand in [-1.0, 1.0]:
				_fresh()
				var out: Vector3 = pit.rig.bearings[skip]
				var side: Vector3 = out.cross(Vector3.UP) * hand
				var from: Vector3 = pit.rig.global_position + out * row[0] + side * SIDE_START
				from.y = pit.rig.ground.height(from.x, from.z) + 1.05
				player.source.hold = {"move": Vector2(0, 1)}
				player.reset_to(from, -side * row[1])
				game.camera.snap(-side)
				var slow := 0.0
				var worst := 0.0
				var under := 0.0
				var hz := float(Engine.physics_ticks_per_second)
				for i in roundi(SIDE_SECONDS * hz):
					await physics_frame
					var ball: Vector3 = player.shown_position()
					slow = slow + 1.0 / hz if player.body().linear_velocity.length() < SLOW else 0.0
					worst = maxf(worst, slow)
					under = maxf(under, pit.rig.ground.height(ball.x, ball.z) - ball.y)
					if (ball - pit.rig.global_position).dot(side) < -SIDE_START * 0.6:
						break
				print("%d | %.0f | %.0f | %.2f | %.0f | %.1f" % [skip * 90, row[0], row[1] * hand, worst, player.body().linear_velocity.length(), under])
				if worst > SLAM_PIN or under > 1.0:
					stuck.append("skip %d, %s, hand %.0f" % [skip, row, hand])
	t.eq("a ball rolled at the side of a mound goes over it, never under it", stuck, [])


func _misses() -> void:
	var stuck := []
	var free_lift := []
	print("way | speed in | lane | landed at | drive | highest lift | slow for | level after | meets it after | speed: crest, off the skip, after the Warden")
	for row: Array in MISSES:
		var run := await _throw(0, row[1], row[2], row[0], false, row[0] == "slant")
		print("%s | %.0f | %+.0f | %s | %.0f | %.1f | %.2f | %s | %s | %.0f, %.0f, %.0f" % [row[0], row[1], row[2], run["landed"], run["punch"], run["top"], run["slow_s"],
			run["level_s"], run["ram_s"], run["crest"], run["off"], run["past"]])
		if run["slow_s"] > SLAM_PIN:
			stuck.append("%s: %.2f s, %s" % [row, run["slow_s"], run["slow_at"]])
		if row[0] == "roll" and not run["level_s"] is String:
			free_lift.append(str(row))
	t.eq("a mistimed roll is never slow for longer than the slam's own landing", stuck, [])
	t.eq("rolling through without a slam never brings the Warden level", free_lift, [])


# The first blow on a skip is the fight begun, so nothing that waits for the Warden cuts in after it.
# The iron stands on the ground the layout draws. A dish read wrong lifts it off it, and every ball passes under.
func _seated() -> void:
	var rig = pit.rig
	var terrain = game.ctx.terrain
	var dish: Dictionary = {}
	for row: Dictionary in terrain.map().park["park_rows"]:
		if row.get("id") == "collar_dish":
			dish = row
	t.check("the machine takes the headframe's own dish from the layout",
		not dish.is_empty() and is_equal_approx(rig.dish_depth, float(dish["size"][1])) and is_equal_approx(rig.dish_radius, float(dish["size"][0]) * 0.5),
		"machine %.1f deep %.1f out, layout %s" % [rig.dish_depth, rig.dish_radius, dish.get("size")])
	var off := []
	for out: Vector3 in rig.bearings:
		var side: Vector3 = out.cross(Vector3.UP) * (Rig.HALF_WIDTH + 14.0)
		var bare: Vector3 = rig.global_position + out * (Rig.DECK_RADIUS + 3.0) + side
		var there := Vector2(bare.x - rig.global_position.x, bare.z - rig.global_position.z).length()
		var lip: Vector3 = rig.global_position + out * (Rig.LIP + 0.05)
		off.append(snappedf(rig.global_position.y + rig.dished(there) - terrain.height(bare.x, bare.z), 0.01))
		off.append(snappedf(rig.surface(lip.x, lip.z) - terrain.height(lip.x, lip.z) - Rig.LIP_CLEAR, 0.01))
	t.check("its dish and each skip's lip stand on the real ground", off.all(func(m): return absf(m) <= 0.3), "metres off %s" % str(off))


# Which dish the rig was built on, so a part's result can be tied to its ground.
func _say_dish(part: String) -> void:
	print("%s: dish %.1f deep, %.1f out" % [part, pit.rig.dish_depth, pit.rig.dish_radius])


# The Warden wakes when the ramps are first called, and a crew already on them walks away.
func _wakes() -> void:
	_say_dish("wake")
	var rig = pit.rig
	var locks = game.flow.gate
	var out: Vector3 = rig.bearings[0]
	var far: Vector3 = rig.global_position + out * (Fight.CALL_REACH + 30.0)
	far.y = game.ctx.terrain.height(far.x, far.z) + 1.05
	player.source.hold = {}
	player.reset_to(far)
	await physics_frame
	var asleep: bool = not game.flow.engaged() and pit.job(warden) == ""
	# Within the reach of his ore, outside his own. The first load would hang after 4 s.
	var ball: BallBody = player
	var flow: FlowRun = game.flow
	var terrain: Ground = game.ctx.terrain
	var beside: Vector3 = rig.global_position + out * (Fight.CALL_REACH + 12.0)
	beside.y = terrain.height(beside.x, beside.z) + 1.05
	var ore: Ore = pit.ore
	var fell := 0
	for i in 5 * Engine.physics_ticks_per_second:
		ball.reset_to(beside)
		await physics_frame
		fell = maxi(fell, ore.falls.size())
	var _held := t.check("while he sleeps no ore falls", fell == 0 and not flow.engaged(), "%d loads" % fell)
	ball.reset_to(far)
	await physics_frame
	game.ctx.calm = false
	locks.row = LockRows.row("park_pit")
	locks.call_wave(0, rig.global_position + out * CREW_OUT)
	locks.lock_state = "fighting"
	var crew: Array = locks.crew_alive()
	var before := crew.map(func(e): return Vector2(e.global_position.x - rig.global_position.x, e.global_position.z - rig.global_position.z).length())
	var near: Vector3 = rig.global_position + out * (Fight.CALL_REACH - 5.0)
	near.y = game.ctx.terrain.height(near.x, near.z) + 1.05
	player.reset_to(near)
	for i in 4:
		await physics_frame
	t.check("the Warden wakes when the job is first said",
		asleep and game.flow.engaged() and pit.job(warden) == "slam_skip" and pit.slams == 0,
		"asleep before %s, awake %s, job %s" % [asleep, game.flow.engaged(), pit.job(warden)])
	t.check("the crew stands down and is still there", not crew.is_empty() and not locks.yard_ahead() and locks.leaving().size() == crew.size(),
		"%d landed, %d leaving, lock %s" % [crew.size(), locks.leaving().size(), locks.lock_state])
	# Out of sight a leaving machine is taken away, so its last place counts.
	var gained := []
	var _sized := gained.resize(crew.size())
	gained.fill(0.0)
	for tick in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		for i in crew.size():
			if is_instance_valid(crew[i]):
				gained[i] = snappedf(Vector2(crew[i].global_position.x - rig.global_position.x, crew[i].global_position.z - rig.global_position.z).length() - before[i], 0.1)
	t.check("and rolls off, away from the Warden", gained.all(func(m): return m > 8.0), "metres further out %s" % str(gained))
	# The crew stands on a run-up; later parts roll through there.
	for member in crew:
		if is_instance_valid(member):
			member.queue_free()
	game.ctx.calm = true


# A shot from outside CALL_REACH opens the fight without a call. His ore must not stay up for it.
func _shot_from_afar() -> void:
	var ball: BallBody = player
	var flow: FlowRun = game.flow
	var terrain: Ground = game.ctx.terrain
	var fight: Fight = pit
	var guns: Combat = game.ctx.spawner
	var ore: Ore = fight.ore
	var from: Vector3 = fight.rig.global_position + fight.rig.bearings[0] * (Fight.CALL_REACH + 12.0)
	from.y = terrain.height(from.x, from.z) + 1.05
	ball.reset_to(from)
	await physics_frame
	var asleep := not flow.engaged() and fight.job(warden) == ""
	guns.strike(warden, "turret", 40.0)
	var awake := flow.engaged()
	var loads := 0
	for i in 8 * Engine.physics_ticks_per_second:
		ball.reset_to(from)
		await physics_frame
		loads = maxi(loads, ore.falls.size())
	var _falls := t.check("shot from farther off than he calls, he wakes, says the job and drops ore",
		asleep and awake and loads > 0 and fight.job(warden) == "slam_skip",
		"asleep before %s, awake %s, %d loads, job %s" % [asleep, awake, loads, fight.job(warden)])
	# Every run-up starts out here. One step as long as the quiet has to bring the next ore.
	var dry: Array[float] = []
	for metres: float in [85.0, 105.0, 125.0]:
		ore.clear()
		ball.reset_to(_stood(fight.rig.global_position + fight.rig.bearings[0] * metres))
		fight.step(warden, Ore.GAP[Hoist.Phase.SKIP])
		if ore.falls.is_empty():
			dry.append(metres)
	ore.clear()
	var _runs_on := t.eq("once the fight is on, ore falls for a ball out on its run-up too", dry, [])


# Low on a skip with the camera behind, its usual place is inside the ramp.
func _lens() -> void:
	_fresh()
	var rig = pit.rig
	var out: Vector3 = rig.bearings[0]
	var ball: Vector3 = rig.global_position + out * 30.0 + Vector3.UP * (rig.dish_depth + rig.profile(30.0) + 1.05)
	var free: Vector3 = ball + out * 3.0 + Vector3.UP * 6.0
	t.check("a lens in the open stays where it was put", rig.keep_eye_out(free, ball, -out).is_equal_approx(free), "")
	var inside: Vector3 = ball + out * 8.0 + Vector3.UP * 0.5
	t.check("behind a ball low on a skip is inside the ramp", inside.y < rig.surface(inside.x, inside.z), "")
	var eye: Vector3 = rig.keep_eye_out(inside, ball, -out)
	var under := 0
	for k in range(1, 21):
		var at := ball.lerp(eye, k / 20.0)
		under += 1 if at.y < rig.surface(at.x, at.z) else 0
	t.check("the lens comes out of the iron and sees the ball", eye.y >= rig.surface(eye.x, eye.z) + 0.5 and under == 0,
		"eye %.1f over the iron, %d of 20 under it" % [eye.y - rig.surface(eye.x, eye.z), under])
	t.check("and does not crowd the ball", eye.distance_to(ball) >= Rig.EYE_NEAR - 0.1, "%.1f m" % eye.distance_to(ball))


func _fresh() -> void:
	pit.hoist.phase = _fresh_phase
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
	# Every throw starts with the park's machines at rest, whatever an earlier throw left them doing. The tipple
	# lift still rises on its own clock 3.2 s later, and a slam that lands wide can meet its raised drum.
	game.world.contraptions[game.flow.stage()].reset()


func _throw(skip: int, speed: float, lane: float, way: String, keep := false, slant := false, look := false) -> Dictionary:
	if not keep:
		_fresh()
	var rig = pit.rig
	var out: Vector3 = rig.bearings[skip]
	var middle: Vector3 = rig.global_position
	var from := middle + out * START + out.cross(Vector3.UP) * lane
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	var ahead := {"move": Vector2(0, 1)}
	player.source.hold = ahead
	var heading := -out
	if slant:
		heading = (out * SLANT_AIM - out * START - out.cross(Vector3.UP) * lane).normalized()
	player.reset_to(from, heading * speed)
	game.camera.snap(heading)
	for i in 2:
		await physics_frame
	var run := {"landed": "MISS", "punch": 0.0, "level_s": "never", "ram_s": "never", "crest": 0.0, "off": 0.0, "past": 0.0, "cut": 0.0, "took": false, "top": 0.0, "slow_s": 0.0, "slow_at": "", "slowest": INF, "side": 0.0, "under": 0, "blows": 0, "hardest": 0.0}
	var chunks: int = warden.chunks_left()
	var landed := -1.0
	var hopped := false
	var slow := 0.0
	var slams: int = pit.slams
	var before := speed
	var watch := RollWatch.new()
	if keep:
		watch.player = player
		watch.process_physics_priority = 1000
		root.add_child(watch)
	var hz := float(Engine.physics_ticks_per_second)
	for i in roundi((LOOK_SECONDS if look else RUN_SECONDS) * hz):
		await physics_frame
		if not is_instance_valid(warden):
			break
		var clock := i / hz
		var along: float = (player.shown_position() - middle).dot(out)
		var now: float = player.body().linear_velocity.length()
		player.source.hold = ahead
		if along < HOP + speed * HOP_PER_SPEED + WAYS[way]["hop"] and not hopped:
			hopped = true
			player.source.press["jump_pressed"] = true
		if landed < 0.0 and along < WAYS[way]["from"] and along > WAYS[way]["to"]:
			player.source.hold = ahead.merged({"brake_held": true})
		# After the slam a player only holds forward and turns the view to the Warden.
		if look and landed >= 0.0 and not run["took"]:
			var to: Vector3 = warden.global_position - player.shown_position()
			game.camera.snap(Vector3(to.x, 0.0, to.z).normalized())
		if keep and along <= Rig.CREST + 1.0:
			watch.rolling = true
		if along > Rig.CREST:
			run["crest"] = now
			run["side"] = (player.shown_position() - middle).dot(out.cross(Vector3.UP))
		run["top"] = maxf(run["top"], pit.hoist.height)
		slow = slow + 1.0 / hz if now < SLOW else 0.0
		run["slowest"] = minf(run["slowest"], now)
		var at: Vector3 = player.shown_position()
		run["under"] += 1 if at.y < rig.surface(at.x, at.z) - 0.5 else 0
		if slow > run["slow_s"]:
			run["slow_s"] = slow
			run["slow_at"] = "%.1f m out, %.1f off the lane, %.1f over the deck" % [along, (at - middle).dot(out.cross(Vector3.UP)), at.y - middle.y]
		if pit.slams - slams > run["blows"]:
			run["blows"] = pit.slams - slams
			run["hardest"] = maxf(run["hardest"], pit.last_punch)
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
		if along < -Rig.DECK_RADIUS or (look and run["took"]):
			run["past"] = now
			break
	if keep:
		t.check("a rolling ball keeps moving from the crest through the cage and timber", watch.slowest >= 0.1 and watch.slowest < INF and run["cut"] <= 0.1,
			"slowest %.2f m/s at %s, ram cut %.2f" % [watch.slowest, watch.where, run["cut"]])
	watch.free()
	return run


# He waits right under the deck. A ball that crosses the closed lid touches nobody there.
func _lid() -> void:
	_say_dish("lid")
	var wrong := []
	var hits := []
	var count := func(enemy: Node3D, kind: String, _force: float) -> void: hits.append("%s %s" % [enemy.kind, kind])
	player.struck.connect(count)
	for speed: float in LID_SPEEDS:
		for lane: float in LID_LANES:
			for k in 4:
				_fresh()
				hits.clear()
				var out := Vector3.FORWARD.rotated(Vector3.UP, (k + 0.5) * TAU / 4.0)
				var from: Vector3 = pit.rig.global_position + out * (Rig.DECK_RADIUS - 3.0) + out.cross(Vector3.UP) * lane
				from.y = pit.rig.surface(from.x, from.z) + 1.05
				player.source.hold = {"move": Vector2(0, 1)}
				player.reset_to(from, -out * speed)
				game.camera.snap(-out)
				var met := 0
				var crossed := false
				for i in roundi(6.0 * Engine.physics_ticks_per_second):
					await physics_frame
					met += int(player.body().touching(warden))
					crossed = (player.shown_position() - pit.rig.global_position).dot(out) < -4.0
					if crossed:
						break
				if not hits.is_empty() or met > 0 or not crossed or pit.hoist.height > 0.0:
					wrong.append("%.0f m/s, lane %+.1f, from %d: hits %s, %d ticks against him, crossed %s, cage %.2f up" % [speed, lane, k * 90 + 45, hits,
						met, crossed, pit.hoist.height])
	player.struck.disconnect(count)
	print("lid at %d Hz: %d rolls, %d went wrong" % [Engine.physics_ticks_per_second, LID_SPEEDS.size() * LID_LANES.size() * 4, wrong.size()])
	t.eq("a ball that crosses the closed lid hits nobody under it", wrong, [])


# The ball climbs either ramp and crosses the deck with the cage held down, half way and level. The Warden's old drum goes
# first: his drawn body may cost the ball no speed that it does not cost with the drum.
func _ramps() -> void:
	_say_dish("ramps")
	var skeleton: Skeleton3D = warden.get_node("HeroWarden").find_child("Skeleton3D", true, false)
	var plain := {}
	var slowed := []
	var cut := []
	var caught := []
	for body in ["drum", "drawn"]:
		warden.wear_solid(skeleton if body == "drawn" else null)
		for skip in pit.rig.skips.size():
			for speed: float in RAMP_SPEEDS:
				for up: float in CAGE_UP:
					var run := await _climb(skip, speed, up)
					var id := "ramp %d, %.0f m/s, cage %.0f %% up" % [skip, speed, up * 100.0]
					print("%s, %s: slowest on the ramp %.1f, onto the deck %.1f, slowest there %.1f, %s" % [body, id, run.ramp, run.deck, run.slowest,
						"past him" if run.past else "stopped, away after %.1f s" % run.away])
					if body == "drum":
						plain[id] = run
						continue
					if run.ramp < plain[id].ramp * 0.95:
						slowed.append("%s: %.1f, with the drum %.1f" % [id, run.ramp, plain[id].ramp])
					if plain[id].past and (not run.past or run.slowest < plain[id].slowest * 0.95):
						cut.append("%s: %.1f to %.1f, with the drum to %.1f" % [id, run.deck, run.slowest, plain[id].slowest])
					if not run.past and run.away == INF:
						caught.append(id)
	t.eq("his drawn body slows no ball on a ramp", slowed, [])
	t.eq("a ball at speed crosses the deck through him as it did through the drum", cut, [])
	t.eq("no ball is caught between hive, ramp and cage", caught, [])


# He stands open and level, and the ball comes across the deck or falls in from the ramp, beside his middle too. What
# took a piece off the old drum must take one off his drawn body, and leave the ball nine tenths of the speed it had there.
func _blows() -> void:
	_say_dish("blows")
	var skeleton: Skeleton3D = warden.get_node("HeroWarden").find_child("Skeleton3D", true, false)
	var plain := {}
	var lost := []
	var slowed := []
	for body in ["drum", "drawn"]:
		warden.wear_solid(skeleton if body == "drawn" else null)
		for rise: float in BLOW_RISES:
			for speed: float in BLOW_SPEEDS:
				for lane: float in (BLOW_LANES if rise == 0.0 else FALL_LANES):
					var run := await _blow(speed, lane, rise)
					var id := "%.0f m/s, %+.1f m beside him, from %.0f m up" % [speed, lane, rise]
					print("blow, %s, %s: %s, hits %s, %.1f m of air, touched for %.2f s, slowest %.1f, after it %.1f" % [body, id,
						"a piece after %.2f s" % run.took if run.took < INF else "no piece", run.hits, run.air, run.touched, run.slowest, run.after])
					if body == "drum":
						plain[id] = run
						continue
					if plain[id].took < INF and run.took == INF:
						lost.append("%s: hits %s, %.1f m of air" % [id, run.hits, run.air])
					if run.after < plain[id].after * 0.9:
						slowed.append("%s: %.1f, with the drum %.1f" % [id, run.after, plain[id].after])
	t.eq("a blow that took a piece off the drum takes one off his drawn body", lost, [])
	t.eq("and the ball keeps its speed as it did", slowed, [])


func _blow(speed: float, lane: float, rise: float) -> Dictionary:
	await _fresh_from_afar()
	_hold_cage(1.0)
	await physics_frame
	var rig = pit.rig
	var out: Vector3 = rig.bearings[0]
	var side := out.cross(Vector3.UP)
	var from: Vector3 = rig.global_position + out * BLOW_FROM + side * lane
	from.y = rig.surface(from.x, from.z) + 1.05 + rise
	player.source.hold = {"move": Vector2(0, 1)}
	player.reset_to(from, -out * speed)
	game.camera.snap(-out)
	warden.open_guard(BLOW_SECONDS + 1.0)
	var run := {"took": INF, "air": INF, "touched": 0.0, "slowest": INF, "after": 0.0, "hits": []}
	var tell := func(enemy: Node3D, kind: String, _force: float) -> void:
		if enemy == warden:
			run.hits.append(kind)
	player.struck.connect(tell)
	var hz := float(Engine.physics_ticks_per_second)
	for i in roundi(BLOW_SECONDS * hz):
		_hold_cage(1.0)
		await physics_frame
		var way: Vector3 = (player.shown_position() - warden.global_position) * Vector3(1.0, 0.0, 1.0)
		var now: float = player.body().linear_velocity.length()
		run.air = minf(run.air, warden.nearest_point(player.shown_position()).distance_to(player.shown_position()) - 1.0)
		run.slowest = minf(run.slowest, now)
		run.touched += float(player.body().touching(warden)) / hz
		if warden.chunks_left() < 4 and run.took == INF:
			run.took = (i + 1) / hz
		run.after = now
		if way.dot(out) < -BLOW_FROM:
			break
	player.struck.disconnect(tell)
	return run


# The ball lies on the lid as the cage comes up under it or beside it, then steers away from the Warden.
func _lifted() -> void:
	_say_dish("lifted")
	var skeleton: Skeleton3D = warden.get_node("HeroWarden").find_child("Skeleton3D", true, false)
	var held := []
	var slow := []
	var known := []
	for off: float in LID_SPOTS:
		for turn in 4:
			await _fresh_from_afar()
			warden.wear_solid(skeleton)
			var run := await _lifted_ball(off, turn)
			await _fresh_from_afar()
			warden.wear_solid(null)
			_hold_cage(1.0)
			player.reset_to(run.at, run.velocity)
			var drum := await _steer_away(1.0)
			var id := "%.2f m off the middle at %d deg" % [off, turn * 90 + 45]
			print("cage comes up, ball %s: at most %.1f m/s, %.0f m away after %.2f s, %.2f s of it against him, from the same start with the drum %.2f s" % [
				id, run.fastest, GET_AWAY, run.away, run.touched, drum])
			if run.away == INF or run.touched > HELD_SECONDS:
				held.append("%s: %.2f s against him" % [id, run.touched])
			elif run.away > drum + LATER:
				(known if [off, turn] == KNOWN_SLOW else slow).append("%s: %.2f s, with the drum %.2f" % [id, run.away, drum])
			if run.away > drum + LATER or run.touched > HELD_SECONDS:
				print("  its way, from the Warden's feet, speed, touching him: %s" % [run.track])
	t.eq("no ball on the lid is held when the cage comes up", held, [])
	t.eq("none gets away later than from the same start with the drum", slow, [])
	var _open_fault := t.known_failure("nor does the one 3.75 m off the middle at 135 degrees", known.is_empty(), str(known))


# Setting the cage back is a jump of metres in one tick. No ball may lie against him then.
func _fresh_from_afar() -> void:
	player.source.hold = {}
	player.reset_to(_stood(pit.rig.global_position + pit.rig.bearings[0] * (Rig.FOOT + 10.0)))
	for i in 3:
		await physics_frame
	_fresh()
	for i in 3:
		await physics_frame


func _climb(skip: int, speed: float, up: float) -> Dictionary:
	await _fresh_from_afar()
	_hold_cage(up)
	await physics_frame
	var rig = pit.rig
	var out: Vector3 = rig.bearings[skip]
	player.source.hold = {"move": Vector2(0, 1)}
	player.reset_to(_stood(rig.global_position + out * (Rig.FOOT + 2.0)), -out * speed)
	game.camera.snap(-out)
	var run := {"ramp": INF, "deck": 0.0, "slowest": INF, "past": false, "away": 0.0}
	for i in roundi(RAMP_SECONDS * Engine.physics_ticks_per_second):
		_hold_cage(up)
		await physics_frame
		var along: float = (player.shown_position() - rig.global_position).dot(out)
		var now: float = player.body().linear_velocity.length()
		if along > Rig.LIP:
			run.ramp = minf(run.ramp, now)
		elif along <= Rig.DECK_RADIUS:
			run.deck = now if run.deck == 0.0 else run.deck
			run.slowest = minf(run.slowest, now)
		if along < -Rig.DECK_RADIUS:
			run.past = true
			break
	if not run.past:
		run.away = await _steer_away(up)
	return run


func _lifted_ball(off: float, turn: int) -> Dictionary:
	await _fresh_from_afar()
	var rig = pit.rig
	var out := Vector3.FORWARD.rotated(Vector3.UP, (turn + 0.5) * TAU / 4.0)
	var from: Vector3 = rig.global_position + out * off
	from.y = rig.surface(from.x, from.z) + 1.05
	player.source.hold = {}
	player.reset_to(from)
	var run := {"fastest": 0.0, "away": 0.0}
	for i in roundi(0.3 * Engine.physics_ticks_per_second):
		await physics_frame
	pit.hoist.speed = pit.hoist.slam_speed()
	for i in roundi(2.0 * Engine.physics_ticks_per_second):
		pit.ore.clear()
		await physics_frame
		run.fastest = maxf(run.fastest, player.body().linear_velocity.length())
	run.at = player.shown_position()
	run.velocity = player.body().linear_velocity
	run.away = await _steer_away(1.0)
	run.track = _track
	run.touched = _touched
	return run


# The machine moves on its own clock. Here the cage stands still while the ball comes by.
func _hold_cage(up: float) -> void:
	pit.ore.clear()
	pit.hoist.phase = Hoist.Phase.SKIP
	pit.hoist.height = Hoist.LEVEL * up
	pit.hoist.speed = 0.0
	pit.hoist.open_left = 0.0


# Seconds until the ball is well away from where it was, INF for a ball that never is.
func _steer_away(up: float) -> float:
	var at: Vector3 = player.shown_position()
	var way: Vector3 = (at - warden.global_position) * Vector3(1.0, 0.0, 1.0)
	game.camera.snap(way.normalized() if way.length() > 0.1 else pit.rig.bearings[0])
	player.source.hold = {"move": Vector2(0, 1)}
	_track = []
	_touched = 0.0
	for i in roundi(AWAY_SECONDS * Engine.physics_ticks_per_second):
		_hold_cage(up)
		if i % (Engine.physics_ticks_per_second / 6) == 0:
			var feet: Vector3 = warden.global_position + Vector3.DOWN * warden.HALF_HEIGHT
			_track.append([(player.shown_position() - feet).snappedf(0.1), snappedf(player.body().linear_velocity.length(), 0.1),
				player.body().touching(warden)])
		await physics_frame
		_touched += float(player.body().touching(warden)) / Engine.physics_ticks_per_second
		if ((player.shown_position() - at) * Vector3(1.0, 0.0, 1.0)).length() >= GET_AWAY:
			return (i + 1) / float(Engine.physics_ticks_per_second)
	return INF


# A ball that only rolls through, on the main line or the second skip's, passes over the iron and keeps going.
func _rolls() -> void:
	_say_dish("rolls")
	var caught := []
	var lifted := []
	for skip in pit.rig.skips.size():
		for speed: float in SPEEDS:
			var run := await _throw(skip, speed, 0.0, "roll")
			print("roll line %d, %.0f m/s: %d blows, hardest %.1f, cage up %.2f of %.1f" % [skip, speed, run["blows"], run["hardest"], run["top"], Hoist.LEVEL])
			if run["level_s"] is not String or run["top"] >= Hoist.LEVEL:
				lifted.append("line %d at %.0f m/s" % [skip, speed])
			if run["under"] > 0 or run["slowest"] < SLOW or run["past"] == 0.0:
				caught.append("line %d at %.0f m/s: %d ticks under the iron, down to %.2f m/s, %s" % [skip, speed, run["under"], run["slowest"],
					"never got past" if run["past"] == 0.0 else "got past"])
	t.check("a ball rolling through is never under the iron and never near a stop", caught.is_empty(), "; ".join(PackedStringArray(caught)))
	t.check("and its weight on the skip never brings the Warden level", lifted.is_empty(), "; ".join(PackedStringArray(lifted)))


# From either ramp a slam, then only forward and the view, must reach the Warden while it is open.
func _bar() -> void:
	var reached := 0
	var slams := 0
	for skip in pit.rig.skips.size():
		for slam in BAR:
			var run := await _throw(skip, slam[0], slam[1], slam[2], false, false, true)
			slams += 1
			reached += 1 if run["took"] else 0
			print("bar ramp %d, %.0f m/s, lane %+.0f, %s: landed %s, level after %s, reached after %s" % [skip, slam[0], slam[1], slam[2],
				run["landed"], _seconds(run["level_s"]), _seconds(run["ram_s"])])
	t.check("nine of ten slams reach the open Warden on forward and view alone", reached >= slams - 1, "%d of %d" % [reached, slams])


static func _seconds(value) -> String:
	return value if value is String else "%.1f s" % value


# Check the actual footprints at contact, with the jump at its apex.
# A ball standing on whatever is under `at`. The land out here need not be level with the dish.
func _stood(at: Vector3) -> Vector3:
	return Vector3(at.x, pit.rig.ground.height(at.x, at.z) + 1.05, at.z)


# The fight's very first rock drops on the ball, to teach the shadow. Only the ones after it lead,
# and past the skip's phase it has long fallen. Either way the next step of one full gap looses a fall.
func _ore_for(phase: int) -> Ore:
	var ore := Ore.new(pit.rig, warden)
	if phase != Hoist.Phase.SKIP:
		ore.step(Ore.GAP[Hoist.Phase.SKIP], true, phase)
		ore.clear()
	return ore


func _ore_marks() -> void:
	var from: Vector3 = _stood(pit.rig.run_up(0) + pit.rig.bearings[0] * 25.0)
	var ahead: Vector3 = -pit.rig.bearings[0]
	for phase in [Hoist.Phase.SKIP, Hoist.Phase.SWARM, Hoist.Phase.PROP]:
		for speed: float in [14.0, 21.0, 28.0]:
			var run := ahead * speed
			player.reset_to(from, run)
			var ore := _ore_for(phase)
			ore.step(Ore.GAP[phase], true, phase)
			var leading: bool = phase != Hoist.Phase.SKIP
			var warning := 1.2 if leading else 1.0
			var aim := _stood(from + run * warning)
			var straight := false
			var clear := true
			var timed := true
			for fall in ore.falls:
				var ring = fall.ring
				timed = timed and is_equal_approx(ring.remaining_warn(), warning)
				straight = straight or ring.contains(aim)
				if leading:
					for escape in [aim + Vector3.UP * 3.25, _stood(from + run * 0.4), _stood(aim + ahead.cross(Vector3.UP) * 5.2)]:
						clear = clear and not ring.contains(escape)
			player.reset_to(aim + Vector3.UP * 3.25)
			ore.step(warning - 0.9, false, phase)
			var visible := true
			for fall in ore.falls:
				var cue = fall.ring.get_node_or_null("OreWarning")
				visible = visible and cue is MeshInstance3D and cue.visible and cue.position.y > 1.0
			ore.step(0.89, false, phase)
			var early := ore.landed > 0
			for fall in ore.falls:
				timed = timed and is_equal_approx(fall.ring.remaining_warn(), 0.01)
				visible = visible and not fall.cue.visible
			ore.step(0.02, false, phase)
			t.check("both ore marks report the time left until impact", timed, "phase %d" % phase)
			t.check("both warnings stand above the ground 0.9 s out and clear for the rock", visible)
			t.check("ore leads a moving ball only after the first piece and leaves a way out",
				straight == leading and clear and not early and ore.landed == 2 and ore.hits == 0,
				"phase %d, %.0f m/s" % [phase, run.length()])
			ore.clear()
			if not leading:
				# A load hangs alone in this quiet and is down before the next ore, so the quiet passes tick by tick.
				player.reset_to(from, run)
				var ticks := roundi(Ore.GAP[phase] * Engine.physics_ticks_per_second)
				var hung := false
				for i in ticks + 1:
					ore.step(1.0 / Engine.physics_ticks_per_second, true, phase)
					hung = hung or not ore.hanging().is_empty()
				t.check("the next ore of the first phase comes on time and lands where the ball is going",
					hung and ore.falls.any(func(fall): return not fall["hung"] and fall.ring.contains(aim)),
					"%.0f m/s, a load hung alone: %s" % [speed, hung])
				ore.clear()


# A slam that opens the Warden also shakes the next ore loose. None of it may be marked on the ball's way to him.
func _ore_beside_the_way() -> void:
	var middle: Vector3 = pit.rig.global_position
	for phase in [Hoist.Phase.SKIP, Hoist.Phase.SWARM]:
		var on_the_way := []
		var marks := 0
		for out: Vector3 in pit.rig.bearings:
			# On the skip, over its lip, and past him on the far side; rolling at him, across, and away.
			for from: Vector3 in [out * 38.0, out * 30.0 + out.cross(Vector3.UP) * 6.0, -out * 16.0]:
				var ball := _stood(middle + from)
				for run: Vector3 in [Vector3.ZERO, -out * 12.0, -out * 30.0, out.cross(Vector3.UP) * 14.0]:
					player.reset_to(ball, run)
					var ore := _ore_for(phase)
					warden.open_guard(4.0)
					ore.step(Ore.GAP[phase], true, phase)
					marks += ore.falls.size()
					for i in 21:
						var at := _stood(ball.lerp(middle, i / 20.0))
						if ore.falls.any(func(fall): return fall.ring.contains(at)):
							on_the_way.append("%s at %s, mark %s" % [(ball - middle).round(), run.round(), (ore.falls[0].at - middle).round()])
							break
					ore.clear()
					_fresh()
		t.eq("no ore is marked on the way to the open Warden, phase %d" % phase, on_the_way, [])
		t.check("ore still falls beside that way, phase %d" % phase, marks > 0, "%d marks" % marks)


# Drive the real ore ring through the Warden's damage signal, including the shared hit gap.
func _ore_damage() -> void:
	var state = game.run
	var mass: float = state.mass
	var armor: bool = state.armor_mode
	state.armor_mode = true
	state.grant_start_mass(0.0)
	state.advance(1.0)
	var before: float = state.hp
	var fast := Vector3.BACK * 24.0
	var hits := _take_ore(fast)
	t.check("a marked ore strike hurts at speed even with a larger hull",
		hits == 1 and is_equal_approx(before - state.hp, 28.0 * ChallengeDials.blow_size()), "lost %.2f, hits %d" % [before - state.hp, hits])
	state.advance(0.79)
	before = state.hp
	hits = _take_ore(Vector3.ZERO)
	t.check("a second rock inside the shared gap costs nothing", hits == 0 and state.hp == before,
		"lost %.2f, hits %d" % [before - state.hp, hits])
	state.advance(0.01)
	state.grant_start_mass(1000.0)
	before = state.hp
	hits = _take_ore(Vector3.ZERO)
	t.check("when the gap ends armour takes half the marked ore hit",
		hits == 1 and is_equal_approx(before - state.hp, 14.0 * ChallengeDials.blow_size()), "lost %.2f, hits %d" % [before - state.hp, hits])
	state.armor_mode = armor
	state.grant_start_mass(mass)


func _take_ore(velocity: Vector3) -> int:
	var ore := _ore_for(Hoist.Phase.SWARM)
	var from: Vector3 = _stood(pit.rig.run_up(0) + pit.rig.bearings[0] * 38.0)
	player.reset_to(from, velocity)
	ore.step(Ore.GAP[Hoist.Phase.SWARM], true, Hoist.Phase.SWARM)
	player.reset_to(_stood(from + velocity * 1.2), velocity)
	ore.step(1.21, false, Hoist.Phase.SWARM)
	ore.clear()
	return ore.hits


# A retry between the prop breaking and the cage landing must not leave a second deck over the new shaft.
func _retry_fall() -> void:
	var old = pit.rig
	var paint: BaseMaterial3D = old.props[0].material_override
	t.check("falling timber clears the resting camera arm", paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		and paint.distance_fade_min_distance >= 7.5 and paint.distance_fade_max_distance > paint.distance_fade_min_distance)
	pit.on_chunk_lost(warden, 1)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if pit.hoist.hanging():
			break
	t.check("the timber breaks before retry", pit.hoist.hit_prop(24.0, HEFT))
	await physics_frame
	game.flow.retry_stage()
	for i in 120:
		await physics_frame
		if i > 4 and game.ctx.terrain.is_ready(3) and is_instance_valid(game.flow.warden):
			break
	warden = game.flow.warden
	pit = warden.mount_driver.pit
	t.check("retry during the fall removes the old rig", not is_instance_valid(old))
	t.eq("retry restores the whole fight", [warden.chunks_left(), pit.hoist.phase], [4, Hoist.Phase.SKIP])
	game.run.set_max_hp(99999.0)


# Slam, roll through, come round, slam the next one: until the props go and the gate opens.
# A ball that rests on the lift for longer than it asks for.
func _on_lift(lift: Dictionary, rises: bool) -> void:
	player.source.hold = {}
	var most := 0.0
	player.reset_to(lift["foot"] + Vector3.UP * 1.1, Vector3.ZERO)
	for i in Engine.physics_ticks_per_second * 4:
		await physics_frame
		most = maxf(most, lift["cycle"].extension())
	t.check("a ball that rests on it %s" % ("is lifted" if rises else "stays where it is"), (most > 0.5) == rises, "%.2f of the way up" % most)


func _whole_fight() -> void:
	_fresh()
	var opened := [false]
	game.events.flow_changed.connect(func(state: String): opened[0] = opened[0] or state == "gates")
	var run_now: RunState = game.run
	var phases := {}
	var rolls := 0
	var lift: Dictionary = game.world.contraptions[3].lifts.filter(func(l: Dictionary) -> bool: return l["spec"]["id"] == "tipple_lift")[0]
	var hook := {}
	var last_part := []
	while is_instance_valid(warden) and not warden.is_dead() and pit.hoist.phase < Hoist.Phase.FALLING and rolls < 16:
		# Each piece he loses can work the build out again, and that gives the ball its own small hull back.
		run_now.set_max_hp(99999.0)
		phases[pit.hoist.phase] = true
		var run := await _throw(rolls % pit.rig.skips.size(), 24.0, 0.0, "roll" if pit.hoist.phase == Hoist.Phase.PROP else "slam", true)
		rolls += 1
		if is_instance_valid(warden) and not warden.is_dead() and pit.hoist.phase <= Hoist.Phase.PROP:
			hook[pit.hoist.phase] = hook.get(pit.hoist.phase, true) and Augments.hookable_body(warden) == warden.harpoon_anchor
			if pit.hoist.phase == Hoist.Phase.PROP and not Augments.hookable_body(warden) in last_part:
				last_part.append(Augments.hookable_body(warden))
			if rolls == 1:
				t.check("the lift beside the skips lies dark while the fight is on", not lift["rim"].visible)
				await _on_lift(lift, false)
		print("roll %d: phase %d, drive %.0f, %s, height %.1f" % [rolls, pit.hoist.phase, run["punch"], "took a piece" if run["took"] else "no piece", pit.hoist.height])
	var rig = pit.rig
	# The ball waits: one that rolls on may leave through the gate that has just opened, and the pit goes with the park.
	player.source.hold = {}
	var waits := _stood(rig.global_position + rig.bearings[0] * START)
	var ball: BallBody = player
	for i in 270:
		ball.reset_to(waits)
		await physics_frame
	t.check("the fight can be won by slamming and rolling", not is_instance_valid(warden) or warden.is_dead(), "%d rolls" % rolls)
	t.eq("it went through a free skip, a held skip and the last prop", phases.keys(), [Hoist.Phase.SKIP, Hoist.Phase.SWARM, Hoist.Phase.PROP])
	t.check("a hook marks him exactly while it can take him", not hook.is_empty() and not false in hook.values(), str(hook))
	t.check("and in the last part it never does", last_part == [false], str(last_part))
	t.check("after it the lift is lit again", lift["rim"].visible)
	t.check("the park's gate opens", opened[0], game.flow.state_name())
	t.check("the iron stays and the deck is gone", is_instance_valid(rig) and rig.deck == null)
	if not is_instance_valid(rig):
		return
	player.source.hold = {}
	var rising := ShaftDraft.UP_MPS + 16.0
	player.reset_to(rig.global_position + Vector3.DOWN * (ShaftDraft.DEPTH + 3.0), Vector3.UP * rising)
	for i in 4:
		await physics_frame
	t.check("the shaft draft never brakes a faster ascent", player.body().linear_velocity.y > rising - 5.0, str(player.body().linear_velocity))
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	player.reset_to(rig.global_position + Vector3(2.0, 1.0, 0.0), Vector3.ZERO)
	player.source.hold = {"move": Vector2(0, 1)}
	var lowest := 0.0
	var highest := -INF
	for i in 400:
		await physics_frame
		var up: float = player.shown_position().y - rig.global_position.y
		lowest = minf(lowest, up)
		if lowest < -3.0:
			highest = maxf(highest, up)
	t.check("the open shaft drops a ball and blows it back out", lowest < -3.0 and highest > rig.dish_depth, "down to %.1f, back up to %.1f" % [lowest, highest])
	await _on_lift(lift, true)
