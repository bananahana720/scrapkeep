# smoke: timeout=300s fixed-fps=15 (the real Pit, the real ball, headless)
extends SceneTree

# What the hoist tells a player who has never seen it, at every tick rate: the mark stays on the skip the ball is on its
# way to, every pass at a skip is answered at its gantry within ANSWER_WITHIN, the cage moves at once when a pass
# counts, and while the first piece stands no ore comes down on a ramp. The real ball makes every pass.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")
const Fight := preload("res://src/combat/pit_fight.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Ore := preload("res://src/combat/pit_ore_fall.gd")

const RATES := [60, 90, 120]
# Every gun reaches this far but the slow thrown charge.
const IN_REACH := 46.0
const HEFT := 3.0
const ANSWER_WITHIN := 0.2
const CAGE_WITHIN := 0.4
const START := 98.0
const RUN_SECONDS := 7.0
const GROUND_SPEED := 24.0
# The lens is about this far behind the ball and shows this many degrees to each side of straight ahead.
const EYE_BEHIND := 9.0
const IN_PICTURE := 40.0
# Each pass: how the ball comes, how fast, metres beside the middle, whether a crew sits on the skip, and the answer due.
const PASSES := [
	["slam", 24.0, 0.0, false, "hoist_struck"],
	["roll", 14.0, 0.0, false, "hoist_weak"],
	["over", 30.0, 0.0, false, "hoist_tap"],
	["beside", 30.0, 10.5, false, "hoist_tap"],
	["wide", 26.0, 16.0, false, "hoist_tap"],
	["roll", 24.0, 0.0, true, "hoist_tap"],
	["over", 30.0, 0.0, true, "hoist_tap"],
]
const TOLD := ["hoist_struck", "hoist_weak", "hoist_tap"]

var t
var game
var player
var warden
var pit
var heard: Array[String] = []


func _initialize() -> void:
	t = T.new("pit_reads_test")
	if t.refused:
		return
	await _open()
	if t.check("the Pit's Warden rides the hoist", pit != null):
		game.events.world_fact.connect(func(kind: String, _at: Vector3): heard.append(kind))
		var rate := Engine.physics_ticks_per_second
		for hz: int in RATES:
			# `60`, `90` or `120` after `--` asks at that rate alone.
			if not T.plays(str(hz)):
				continue
			Engine.physics_ticks_per_second = hz
			for row: Array in PASSES:
				await _pass(hz, row)
			_dry_ramps(hz)
			if hz == RATES[0]:
				_lone_load()
			await _refusals(hz)
			await _crew_keeps_off(hz)
			await _last_piece(hz, 2.6 if hz == RATES[1] else 5.5)
			await _single_slams(hz)
		Engine.physics_ticks_per_second = rate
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


func _fresh(guarded: bool) -> void:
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
	if guarded:
		pit.on_chunk_lost(warden, 3)


# The skips the fight offers a mark right now.
func _offered() -> Array:
	return pit.targets(warden).filter(func(target): return target["what"] == "skip").map(func(target): return target["at"])


func _pass(hz: int, row: Array) -> void:
	var rig = pit.rig
	# No player is back at a skip sooner than this.
	player.source.hold = {}
	for i in roundi(1.6 * hz):
		await physics_frame
	# The first piece brings a crew onto the skip that was struck last.
	var skip: int = pit.hoist.last_skip if row[3] else 0
	_fresh(row[3])
	var out: Vector3 = rig.bearings[skip]
	var side: Vector3 = out.cross(Vector3.UP)
	var middle: Vector3 = rig.global_position
	var in_air: bool = row[0] in ["over", "beside"]
	var from: Vector3 = middle + out * (START if not in_air else 60.0) + side * row[2]
	from.y = rig.ground.height(from.x, from.z) + 1.05
	var velocity: Vector3 = -out * row[1]
	if in_air:
		# In the air at the gantry: over the bar, or past a post at half its height.
		from.y = middle.y + rig.dish_depth + (Rig.CREST_UP + Rig.BAIL_UP + 4.0 if row[0] == "over" else Rig.CREST_UP + 7.0)
		velocity += Vector3.UP * 5.0
	player.source.hold = {"move": Vector2(0, 1)}
	player.reset_to(from, velocity)
	game.camera.snap(-out)
	for i in 2:
		await physics_frame
	heard.clear()
	var clock := 0.0
	var hopped := false
	# When the ball met the skip or went through the gantry, whichever came first, and when that was answered.
	var met := -1.0
	var told := -1.0
	var first := ""
	var cage := -1.0
	var hops := 0
	var held_from := -1.0
	var flared := false
	for i in roundi(RUN_SECONDS * hz):
		await physics_frame
		clock += 1.0 / hz
		var ball: Vector3 = player.shown_position()
		var along: float = (ball - middle).dot(out)
		player.source.hold = {"move": Vector2(0, 1)}
		if row[0] == "slam":
			if along < 36.0 + row[1] * 0.4 and not hopped:
				hopped = true
				player.source.press["jump_pressed"] = true
			if along < 41.0 and along > 24.0 and told < 0.0:
				player.source.hold["brake_held"] = true
		if met < 0.0 and (rig.touches(skip, ball) or along <= Rig.BAIL_R):
			met = clock
		var spoken := heard.filter(func(kind): return kind in TOLD)
		if told < 0.0 and not spoken.is_empty():
			told = clock
			first = spoken[0]
		if told >= 0.0 and cage < 0.0 and pit.hoist.height > 0.05:
			cage = clock - told
		if row[3] and told >= 0.0 and pit.perches[skip] != null:
			flared = flared or pit.perches[skip].alive().any(func(drone): return drone.flash_amount() > 0.0)
		# On its way in, from well inside the take to the moment of the answer, one mark and always this skip's.
		if told < 0.0 and along < 90.0 and not row[3]:
			var marks := _offered()
			held_from = clock if held_from < 0.0 else held_from
			if marks.size() != 1 or marks[0].distance_to(rig.crest_mark(skip)) > 0.1:
				hops += 1
		if along < -Rig.DECK_RADIUS or (told >= 0.0 and clock - told > 1.0):
			break
	var id := "%s %.0f m/s%s at %d Hz" % [row[0], row[1], ", crew on the skip" if row[3] else "", hz]
	t.check("%s: answered at the gantry in time" % id, first == row[4] and met >= 0.0 and told - met <= ANSWER_WITHIN + 0.5 / hz,
		"%s, met at %.2f s, answered %.3f s later" % [first if first != "" else "nothing", met, told - met])
	t.eq("%s: answered once" % id, heard.filter(func(kind): return kind in TOLD), [row[4]])
	if not row[3]:
		t.check("%s: the mark stays on the skip ahead" % id, held_from >= 0.0 and hops == 0, "%d ticks with another mark" % hops)
	else:
		t.check("%s: the crew that held it flares up" % id, flared)
	if row[4] == "hoist_struck":
		t.check("%s: the cage moves at once" % id, cage >= 0.0 and cage <= CAGE_WITHIN, "%.2f s" % cage)


# The next slam opens the machine, or it sinks out of the harpoon's reach.
func _hook_sign_goes(hz: int, rig: Rig, hoist: Hoist, far: Vector3) -> void:
	var told: T = t
	var _same := told.eq("the sign and the harpoon share one height", Hoist.HOOK_FROM, Fight.GRAB_HEIGHT)
	for change: String in ["open", "low"]:
		hoist.height = Hoist.LEVEL * 0.8
		hoist.speed = 0.0
		hoist.open_left = 0.0
		rig.refuse(far, true)
		await physics_frame
		var shown := rig.hook_shown()
		hoist.open_left = 3.0 if change == "open" else 0.0
		hoist.height = Hoist.LEVEL if change == "open" else Hoist.HOOK_FROM - 0.5
		await physics_frame
		await physics_frame
		var _gone := told.check("the hook's sign goes at once when the machine is %s, at %d Hz" % [change, hz], shown and not rig.hook_shown())
		rig.refuse(far, true)
		await physics_frame
		var _none := told.check("and none comes while it is %s, at %d Hz" % [change, hz], not rig.hook_shown())
	hoist.open_left = 0.0


# The raised machine shut: the first shot and the first ram that take nothing are answered, and the hook's sign shows.
func _refusals(hz: int) -> void:
	_fresh(false)
	var rig = pit.rig
	var out: Vector3 = rig.bearings[0]
	player.source.hold = {}
	var far: Vector3 = rig.global_position + out * 100.0
	far.y = rig.ground.height(far.x, far.z) + 1.05
	player.reset_to(far)
	await physics_frame
	for i in roundi(2.1 * hz):
		await physics_frame
	var said := []
	var hooks := []
	for blow: String in ["rivet", "rivet", "ram", "ram"]:
		heard.clear()
		var chunks: int = warden.chunks_left()
		for i in roundi(0.2 * hz):
			# It hangs just under level, where the harpoon has it and nothing has opened it.
			pit.hoist.height = Hoist.LEVEL * 0.8
			pit.hoist.speed = 0.0
			await physics_frame
			if i == 1:
				game.ctx.spawner.strike(warden, blow, 40.0)
		said.append(heard.count("hoist_tap") if warden.chunks_left() == chunks else -1)
		hooks.append(rig.hook_shown())
	await _hook_sign_goes(hz, rig, pit.hoist, far)
	t.eq("the first shot and the first ram that take nothing say so, the next ones at once do not, at %d Hz" % hz, said, [1, 0, 1, 0])
	pit.on_chunk_lost(warden, 3)
	heard.clear()
	for i in roundi(0.2 * hz):
		pit.hoist.height = Hoist.LEVEL * 0.8
		pit.hoist.speed = 0.0
		await physics_frame
		if i == 1:
			game.ctx.spawner.strike(warden, "ram", 40.0)
	t.eq("a ram right after one that took a piece is not told off, at %d Hz" % hz, heard.count("hoist_tap"), 0)
	t.eq("and the hook's sign shows, at %d Hz" % hz, hooks, [true, true, true, true])


# Two crews thrown off their skips by a ball that goes on to the raised machine.
func _crew_keeps_off(hz: int) -> void:
	_fresh(true)
	pit.on_chunk_lost(warden, 2)
	var rig = pit.rig
	player.source.hold = {}
	var at: Vector3 = rig.global_position + rig.bearings[0] * 12.0
	at.y = rig.ground.height(at.x, at.z) + 1.05
	for perch in pit.perches:
		perch.scatter(perch.centre + Vector3.RIGHT)
	var near := INF
	for i in roundi(4.0 * hz):
		pit.hoist.height = Hoist.LEVEL * 0.8
		pit.hoist.speed = 0.0
		player.reset_to(at)
		await physics_frame
		if i > 2 * hz:
			for perch in pit.perches:
				for drone in perch.alive():
					near = minf(near, Vector2(drone.global_position.x - rig.global_position.x, drone.global_position.z - rig.global_position.z).length())
	t.check("the small machines keep off while the harpoon can take the big one, at %d Hz" % hz, near >= 20.0 and near < INF, "%.1f m from the middle" % near)
	t.check("and have no hold on a skip yet, at %d Hz" % hz, not pit.guarded(0) and not pit.guarded(1))


# One slam is one timber, whatever else the ball does on its way in and out: it dives through the timbers and lands behind
# them, slides from its slam into them, or bounces against them. Each: from how far beside the middle, how high, how fast.
const SINGLES := {"through them": [-4.5, 8.0, 9.0], "into them": [6.5, 4.0, -9.0], "among them": [1.5, 7.0, 0.0]}


func _single_slams(hz: int) -> void:
	for id: String in SINGLES:
		await _hang(hz)
		var rig = pit.rig
		var row: Array = SINGLES[id]
		var side: Vector3 = rig.bearings[0].cross(Vector3.UP)
		var slams := [0]
		var count := func(_at: Vector3, _strength: float, _flat: float): slams[0] += 1
		game.events.slammed.connect(count)
		player.reset_to(rig.global_position + side * row[0] + Vector3.UP * row[1], side * row[2])
		var slammed_for := 0.0
		for i in roundi(4.0 * hz):
			player.source.hold = {"brake_held": true} if slams[0] == 0 else {}
			await physics_frame
			slammed_for += 1.0 / hz if slams[0] > 0 else 0.0
			if slammed_for > 1.5:
				break
		game.events.slammed.disconnect(count)
		t.eq("one slam %s takes one timber, at %d Hz" % [id, hz], [slams[0], rig.timbers_left(), pit.hoist.chips], [1, Hoist.PROP_CHIPS - 1, 1])
		await _again(hz)


# The last piece: a ball at the hole slams there again and again without leaving. Each slam takes one timber, answered at
# the hole within ANSWER_WITHIN, and brings the cage down a step. The last lets it go. A ball that comes to rest against
# the timbers, nearer than it can touch them, has taken the first by its touch.
func _last_piece(hz: int, out_m: float) -> void:
	await _hang(hz)
	var rig = pit.rig
	var at: Vector3 = rig.global_position + rig.bearings[0].cross(Vector3.UP) * out_m
	at.y = rig.ground.height(at.x, at.z) + 1.05
	var clock := [0.0]
	var landed := []
	var told := []
	# The ball stays under the falling ore for longer than a run survives it. This asks about the timbers, not about that.
	var on_slam := func(_at: Vector3, _strength: float, _flat: float) -> void:
		landed.append(clock[0])
		game.run.hp = game.run.max_hp
	var on_fact := func(kind: String, where: Vector3):
		if kind in ["hoist_prop_crack", "hoist_prop_out"]:
			told.append([clock[0], where.distance_to(rig.global_position) < 3.0])
	game.events.slammed.connect(on_slam)
	game.events.world_fact.connect(on_fact)
	var left := [rig.timbers_left()]
	var heights := [pit.hoist.height]
	player.reset_to(at)
	for i in roundi(0.4 * hz):
		await physics_frame
		clock[0] += 1.0 / hz
	var touched: int = told.size()
	if touched > 0:
		left.append(rig.timbers_left())
	while landed.size() < Hoist.PROP_CHIPS - touched and clock[0] < 12.0:
		var before: int = landed.size()
		player.reset_to(at)
		player.source.hold = {}
		player.source.press["jump_pressed"] = true
		for i in roundi(2.0 * hz):
			await physics_frame
			clock[0] += 1.0 / hz
			player.source.hold = {"brake_held": true} if i > 0.3 * hz and landed.size() == before else {}
			if landed.size() > before and clock[0] - landed.back() > 0.6:
				break
		if pit.hoist.phase == Hoist.Phase.PROP:
			heights.append(pit.hoist.height)
		left.append(rig.timbers_left())
	game.events.slammed.disconnect(on_slam)
	game.events.world_fact.disconnect(on_fact)
	var late := []
	for k in landed.size():
		var row = told[k + touched] if told.size() > k + touched else null
		if row == null or absf(row[0] - landed[k]) > ANSWER_WITHIN or not row[1]:
			late.append([landed[k], row])
	var id := "%.1f m from the middle at %d Hz" % [out_m, hz]
	t.eq("%s: only a ball against the timbers takes one by its touch" % id, touched, 1 if out_m < Rig.PROP_REACH else 0)
	t.check("%s: every slam at the hole is answered there in time" % id, late.is_empty() and landed.size() == Hoist.PROP_CHIPS - touched and told.size() == Hoist.PROP_CHIPS,
		"%d slams, %d answers, wrong %s" % [landed.size(), told.size(), late])
	t.eq("%s: each takes one timber, and the last lets it go" % id, [left, pit.hoist.phase >= Hoist.Phase.FALLING], [[3, 2, 1, 0], true])
	var steps := range(1, heights.size()).map(func(k: int) -> float: return heights[k - 1] - heights[k])
	t.check("%s: the cage comes down with each" % id, steps.size() > 0 and steps.all(func(step): return step > 1.0), str(steps))
	await _again(hz)


# The rope is gone and the cage hangs on its three timbers, with the ball far off.
func _hang(hz: int) -> void:
	_fresh(false)
	player.source.hold = {}
	var rig = pit.rig
	var far: Vector3 = rig.global_position + rig.bearings[0] * Rig.FOOT
	far.y = rig.ground.height(far.x, far.z) + 1.05
	player.reset_to(far)
	pit.hoist.lose_chunk(1)
	for i in 4 * hz:
		await physics_frame
		if pit.hoist.hanging():
			break
	for i in roundi(0.5 * hz):
		await physics_frame


# The whole stage from its start, with new timbers.
func _again(hz: int) -> void:
	game.flow.retry_stage()
	for i in 4 * hz:
		await physics_frame
		if i > 4 and game.ctx.terrain.is_ready(3) and is_instance_valid(game.flow.warden):
			break
	warden = game.flow.warden
	pit = warden.mount_driver.pit
	game.run.set_max_hp(99999.0)


# A ball on its run-up to a ramp, in the quiet between two rocks: a load hangs beside it, off the ramp.
func _lone_load() -> void:
	_fresh(false)
	var said: T = t
	var fight: Fight = pit
	var rig := fight.rig
	var ball: PlayerBall = player
	var bearings: Array = rig.bearings
	var empty: Array[Array] = []
	for skip: int in bearings.size():
		var out: Vector3 = bearings[skip]
		for r: int in range(44, 126, 6):
			for off: float in [-6.0, 0.0, 6.0]:
				ball.reset_to(rig.global_position + out * r + out.cross(Vector3.UP) * off + Vector3.UP, -out * GROUND_SPEED)
				var ore := Ore.new(rig, warden)
				ore.step(Ore.GAP[Hoist.Phase.SKIP], true, Hoist.Phase.SKIP)
				ore.step(Ore.ALONE[Hoist.Phase.SKIP], true, Hoist.Phase.SKIP)
				# Where the ball is once the load is down on its rope.
				var there := ball.ball_position() - out * GROUND_SPEED * HungLoad.HANGS * HungLoad.WARN
				var hung := ore.hanging()
				var at: Vector3 = hung.get("at", Vector3.ZERO)
				var clear: Vector3 = rig.beside_ramps(at, Ore.RADIUS)
				if hung.is_empty() or clear.distance_to(at) > 0.01 or (at - there).slide(Vector3.UP).length() > IN_REACH:
					empty.append([skip, r, off])
				ore.clear()
	var _ok := said.check("in the quiet between two rocks a load hangs beside every run-up, off the ramp and in reach of a shot", empty.is_empty(), "none from %s" % str(empty.slice(0, 6)))


# While the first piece stands every load comes down beside the ramps, wherever on the way up the ball is.
func _dry_ramps(hz: int) -> void:
	_fresh(false)
	var rig = pit.rig
	var on_ramp := []
	var unseen := []
	var loads := 0
	for skip in rig.skips.size():
		var out: Vector3 = rig.bearings[skip]
		for r in range(44, 90, 6):
			for off in [-6.0, 0.0, 6.0]:
				var from: Vector3 = rig.global_position + out * r + out.cross(Vector3.UP) * off
				from.y = rig.ground.height(from.x, from.z) + 1.05
				player.reset_to(from, -out * GROUND_SPEED)
				var ore := Ore.new(rig, warden)
				for turn in 2:
					ore.step(Ore.GAP[Hoist.Phase.SKIP], true, Hoist.Phase.SKIP)
					for fall: Dictionary in ore.falls:
						loads += 1
						var way: Vector3 = fall["at"] - from
						# A ball on its way up has the first mark well inside its picture: ahead, and not far to the side.
						if fall == ore.falls[0] and r > 56 and absf(rad_to_deg(Vector2(way.dot(-out) + EYE_BEHIND, way.dot(out.cross(Vector3.UP))).angle())) > IN_PICTURE:
							unseen.append([skip, r, off])
						if rig.beside_ramps(fall["at"], Ore.RADIUS).distance_to(fall["at"]) > 0.01:
							on_ramp.append([skip, r, off])
					ore.clear()
	t.check("no ore on a ramp while the first piece stands, at %d Hz" % hz, on_ramp.is_empty() and loads > 60, "%d of %d loads, from %s" % [on_ramp.size(), loads, on_ramp.slice(0, 4)])
	t.check("and a ball coming up sees the mark, at %d Hz" % hz, unseen.is_empty(), "out of the picture from %s" % str(unseen.slice(0, 4)))
