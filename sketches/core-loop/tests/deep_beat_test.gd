extends SceneTree

# The double beat: one call that everything listens to, on the music's grid, two blows always the
# same distance apart, and a free second after the second. Then who asks for it, and what hops.
const T := preload("res://tests/support/t.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const BeatRows := preload("res://src/world/beat_rows.gd")
const BeatWatch := preload("res://src/world/beat_watch.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const BeatShake := preload("res://src/presentation/beat_shake.gd")
const Harmony := preload("res://src/presentation/harmony.gd")

var t := T.new("deep_beat_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_blows()
	_grid()
	_strength()
	_slow_motion()
	_arrival()
	_rolls()
	_stage()
	_rests()
	_stoplogs()
	_tram_halt()
	_owed()
	_freed()
	_one_at_a_time()
	_leaving_the_stage()
	_cut_short()
	await _pause()
	await _view()
	_hops()
	_sounds()
	_loudness()
	quit(t.verdict())


# Steps a beat to its end and returns [first blow, second blow, loose from, loose until] in seconds.
func _times(beat: DeepBeat, hz: int, time_scale := 1.0) -> Array:
	var at := []
	var tell := func(_blow: int, _beat: Dictionary): at.append(0.0)
	beat.struck.connect(tell)
	var now := 0.0
	var loose := []
	for i in hz * 6:
		var delta := time_scale / hz
		now += 1.0 / hz
		var before := at.size()
		beat.step(delta, time_scale)
		for k in range(before, at.size()):
			at[k] = now
		if beat.is_loose():
			if loose.is_empty():
				loose = [now, now]
			loose[1] = now
	beat.struck.disconnect(tell)
	return at + loose


func _blows() -> void:
	for hz in [60, 90, 120]:
		var beat := DeepBeat.new()
		var said := []
		beat.falls.connect(func(row: Dictionary): said.append(row))
		t.check("it falls at %d Hz" % hz, beat.fall("here") and beat.falling() and not beat.is_loose())
		t.check("a second one waits its turn", not beat.fall("there") and said.size() == 1)
		var at := _times(beat, hz)
		t.check("two blows, the gap apart, then one free second at %d Hz" % hz, at.size() == 4
			and absf(at[0] - said[0]["first_s"]) <= 1.01 / hz and absf(at[1] - said[0]["second_s"]) <= 1.01 / hz
			and is_equal_approx(at[2], at[1]) and absf(at[3] - at[2] - DeepBeat.LOOSE_S) <= 2.01 / hz, str(at))
		t.check("and it can fall again", not beat.falling() and beat.fall())


func _grid() -> void:
	var beat := DeepBeat.new()
	beat.next_beat = func(lead_s: float) -> Dictionary: return {"in_s": lead_s + 0.2, "at": 777}
	var said := []
	beat.falls.connect(func(row: Dictionary): said.append(row))
	beat.fall()
	t.check("it takes the next beat of the music", said[0]["at"] == 777 and is_equal_approx(said[0]["first_s"], DeepBeat.LEAD_S + 0.2), str(said))
	for bpm in [172.0, 129.0]:
		var eighths: float = DeepBeat.GAP_S * bpm / 60.0 * 2.0
		t.check("the second blow lies on an eighth at %d" % bpm, absf(eighths - roundf(eighths)) < 0.001, str(eighths))


func _strength() -> void:
	var beat := DeepBeat.new()
	var said := []
	var blows := []
	beat.falls.connect(func(row: Dictionary): said.append(row["strength"]))
	beat.struck.connect(func(_blow: int, row: Dictionary): blows.append(row["strength"]))
	beat.fall("here")
	_times(beat, 90)
	t.check("a beat is a whole one unless somebody asks for less", said == [1.0] and blows == [1.0, 1.0], "%s %s" % [said, blows])
	beat.fall("hall", Vector3.ONE, 0.7)
	beat.hold()
	beat.go_on()
	_times(beat, 90)
	t.check("a weaker one says so, at both blows and after a pause", said == [1.0, 0.7, 0.7] and blows == [1.0, 1.0, 0.7, 0.7], "%s %s" % [said, blows])


func _slow_motion() -> void:
	var beat := DeepBeat.new()
	beat.fall()
	var at := _times(beat, 90, 0.3)
	t.check("slow motion leaves the blows on the music and stretches the free second", at.size() == 4
		and absf(at[1] - at[0] - DeepBeat.GAP_S) < 0.02 and absf(at[3] - at[2] - DeepBeat.LOOSE_S / 0.3) < 0.05, str(at))


func _arrival() -> void:
	var speed := 18.0
	var hits := 0
	var first_in := 0.3
	for tick in 400:
		var to := Vector2(0, 60.0 - speed * tick / 90.0)
		if BeatWatch.due_on_arrival(to, Vector2(0, speed), first_in):
			var arrives := to.y / speed
			var freed := first_in + DeepBeat.GAP_S
			t.check("the ball arrives inside the free second", arrives > freed and arrives < freed + DeepBeat.LOOSE_S, "%.2f after %.2f" % [arrives, freed])
			hits += 1
			break
	t.eq("a ball on its way is met once", hits, 1)
	t.check("not for a ball going past", not BeatWatch.due_on_arrival(Vector2(30, 26), Vector2(0, speed), first_in))
	t.check("not for a ball going away", not BeatWatch.due_on_arrival(Vector2(0, -26), Vector2(0, speed), first_in))
	t.check("not for a slow ball", not BeatWatch.due_on_arrival(Vector2(0, 7), Vector2(0, 4.9), first_in))


func _rolls() -> void:
	for id in BeatRows.ROWS:
		var row: Dictionary = BeatRows.ROWS[id][0]
		t.check(id + " opens with a beat", row.get("always", false) and row.has("after_s"))
	var came := 0
	var sure := 0
	for run_seed in 300:
		var rows := BeatWatch.roll("park_dam", run_seed, 1)
		sure += int(rows.any(func(row): return row["id"] == "opening") and rows.any(func(row): return row["id"] == "last_quiet"))
		if rows.any(func(row): return row["id"] == "slot_bulkhead"):
			came += 1
	t.eq("the sure ones come in every run", sure, 300)
	t.check("a place is freed in about two runs of three", came > 170 and came < 230, str(came))
	t.eq("the same run hears the same beats", BeatWatch.roll("park_dam", 7, 1), BeatWatch.roll("park_dam", 7, 1))


class Seen:
	extends RefCounted

	var ids := []

	var can_save := false

	func is_seen(id: String) -> bool:
		return id in ids

	func mark_seen(id: String) -> bool:
		if is_seen(id):
			return false
		ids.append(id)
		return true


class Flow:
	extends Node

	var stage := true
	var boss := false
	var won := false

	func in_stage() -> bool:
		return stage

	func hands_on() -> bool:
		return stage or boss or won


class Ball:
	extends RefCounted

	var state := BallState.new()
	var at := Vector3(0, 0, -470)

	func frozen() -> bool:
		return false

	func shown_position() -> Vector3:
		return at


class Ground:
	extends RefCounted

	var park := {"map": "park_dam"}

	func map() -> Ground:
		return self


class Ctx:
	extends RefCounted

	var profile := Seen.new()
	var deep_beat := DeepBeat.new()
	var events := GameEvents.new()
	var run := RunState.new()
	var flow := Flow.new()
	var player := Ball.new()
	var terrain := Ground.new()


# The game answers the watch out of the profile; here the stand-in does.
func _remembers(watch: BeatWatch, ctx: Ctx) -> void:
	watch.seen_before = ctx.profile.is_seen
	watch.saw = ctx.profile.mark_seen


# The road the game takes: a stage begins, the watch steps, and the opening beat falls by itself.
func _stage() -> void:
	var ctx := Ctx.new()
	var watch := BeatWatch.new()
	root.add_child(watch)
	watch.setup(ctx)
	_remembers(watch, ctx)
	watch.set_physics_process(false)
	var heard := []
	ctx.deep_beat.struck.connect(func(blow: int, beat: Dictionary): heard.append([blow, beat["place"]]))
	var told := []
	ctx.events.moment_seen.connect(func(moment: String, _detail: Dictionary): told.append([moment, ctx.deep_beat.is_loose()]))
	ctx.events.stage_entered.emit(1, false)
	for i in Engine.physics_ticks_per_second * 5:
		watch._physics_process(1.0 / Engine.physics_ticks_per_second)
	t.eq("a stage begins and its opening beat falls by itself, once", heard, [[1, "opening"], [2, "opening"]])
	t.eq("whoever has something to say about it is told once, with the second blow", told, [["beat_felt", true]])
	var opening: Dictionary = watch.fallen[0] if not watch.fallen.is_empty() else {}
	t.check("a little over two seconds in", absf(float(opening.get("s", 0.0)) - 2.2) < 0.05, str(watch.fallen))
	ctx.events.warden_engaged.emit(1)
	ctx.player.at = Vector3(125, 0, 330)
	for i in Engine.physics_ticks_per_second:
		watch._physics_process(1.0 / Engine.physics_ticks_per_second)
	t.eq("no beat falls into the fight with the warden", watch.fallen.size(), 1)
	ctx.flow.free()
	ctx.events.free()
	watch.free()


# A stage with a ball that rolls from `from` with `velocity`, for a player who has seen the places in `seen` freed. Every beat as [place, seconds].
func _roll_ball(map_id: String, run_seed: int, seen: Array, from: Vector3, velocity: Vector3, seconds: float, rows := []) -> Array:
	var ctx := Ctx.new()
	var watch := BeatWatch.new()
	root.add_child(watch)
	watch.setup(ctx)
	_remembers(watch, ctx)
	watch.set_physics_process(false)
	ctx.run.run_seed = run_seed
	ctx.terrain.park["map"] = map_id
	for place: String in seen:
		ctx.profile.ids.append(BeatWatch.SEEN_KEY + place)
	ctx.events.stage_entered.emit(1, false)
	if not rows.is_empty():
		watch.rows = rows.duplicate()
	ctx.player.at = from
	ctx.player.state.velocity = velocity
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		ctx.player.at += velocity * tick
		watch._physics_process(tick)
	var beats: Array = watch.fallen.map(func(beat): return [beat["id"], beat["s"]])
	ctx.flow.free()
	ctx.events.free()
	watch.free()
	return beats


# The ball is at the second place from the start on, and the beat there waits for its rest and no longer.
func _rests() -> void:
	var whole_beat := DeepBeat.LEAD_S + DeepBeat.GAP_S + DeepBeat.LOOSE_S
	var quiet: Dictionary = BeatRows.of("park_dam").filter(func(row): return row["id"] == "last_quiet")[0]
	var lake := {"id": "black_lake", "at": Vector2(5, 167), "near_m": 45.0, "always": true, "rest_s": 6.0}
	var sure := {"id": "sure", "at": Vector2(5, 167), "near_m": 45.0, "always": true}
	var some := {"id": "some", "at": Vector2(5, 167), "near_m": 45.0}
	for case: Array in [[quiet, 10.0], [lake, 6.0], [sure, BeatWatch.APART_S], [some, BeatWatch.REST_S]]:
		var row: Dictionary = case[0]
		var here := Vector3(row["at"].x, 0, row["at"].y + 20.0)
		var earlier := {"id": "earlier", "at": row["at"], "near_m": 45.0}
		var beats := _roll_ball("park_dam", 1, ["stoplogs"], here, Vector3.ZERO, 130.0, [earlier, row])
		var gap: float = beats[1][1] - beats[0][1] if beats.size() > 1 else -1.0
		t.check("%s: once, %d s after the beat before" % [row["id"], case[1]], beats.size() == 2 and beats[1][0] == row["id"]
			and gap >= case[1] - 0.001 and gap < case[1] + 0.05, str(beats))
		var after := _roll_ball("park_dam", 1, ["stoplogs"], here, Vector3.ZERO, 5.0, [{"id": "opening", "after_s": 0.0, "always": true}, row])
		t.check("%s waits only until the opening beat and its free second are over" % row["id"], after.map(func(beat): return beat[0]) == ["opening", row["id"]]
			and after[1][1] - after[0][1] < whole_beat + 0.05, str(after))


# Twenty runs, the ball at the stoplogs 20 s after the opening beat, for a player who has seen them freed and one who has not.
func _stoplogs() -> void:
	var at := Vector2(128, 90)
	for seen in [false, true]:
		for way: Array in [["straight", 18.0, 0.0], ["creeping", 5.0, 0.0], ["at the rim of the way", 18.0, 13.0]]:
			var speed: float = way[1]
			var good := 0
			var odd := []
			for run_seed in 20:
				var beats := _roll_ball("park_dam", run_seed, ["stoplogs"] if seen else [], Vector3(at.x + way[2], 0, at.y - speed * 22.2), Vector3(0, 0, speed), 30.0)
				var there := beats.filter(func(beat): return beat[0] == "stoplogs")
				if there.size() == 1 and there[0][1] > 15.0 and there[0][1] < 22.3:
					good += 1
				else:
					odd.append([run_seed, beats])
			t.eq("%s, %s: a beat at the stoplogs in 20 of 20 runs" % ["seen before" if seen else "never seen", way[0]], good, 20)
			if not odd.is_empty():
				print("  first odd run: %s" % [odd[0]])
	t.check("a ball that turns in at the last moment still gets it", BeatWatch.due_at_last(Vector2(0, 12), Vector2(0, 18), 0.12))
	t.check("one that is on time gets it on time", not BeatWatch.due_at_last(Vector2(0, 13), Vector2(0, 7), 0.12))


# Twenty runs, the ball at the tram halt 20 s after the opening beat. Sure until this player has seen it freed, then as any other place.
func _tram_halt() -> void:
	var at := Vector2(0, -430)
	var roll := func(run_seed: int) -> bool: return BeatWatch.roll("park_islands", run_seed, 1).any(func(row): return row["id"] == "tram_halt")
	for seen in [false, true]:
		for way: Array in [["straight", 18.0, 0.0], ["creeping", 5.0, 0.0], ["at the rim of the way", 18.0, 13.0]]:
			if seen and way[0] != "straight":
				continue
			var speed: float = way[1]
			var came := []
			for run_seed in 20:
				var beats := _roll_ball("park_islands", run_seed, ["tram_halt"] if seen else [], Vector3(at.x + way[2], 0, at.y - speed * 22.2), Vector3(0, 0, speed), 30.0)
				var there := beats.filter(func(beat): return beat[0] == "tram_halt")
				if there.size() == 1 and there[0][1] > 15.0 and there[0][1] < 22.3:
					came.append(run_seed)
			t.eq("%s, %s: a beat at the tram halt" % ["seen before, in the runs that hold it" if seen else "never seen, in 20 of 20 runs", way[0]],
				came, range(20).filter(roll) if seen else range(20))
	var share := range(300).filter(roll).size()
	t.check("once seen it comes in about two runs of three", share > 170 and share < 230, str(share))


func _owed() -> void:
	var watch := BeatWatch.new()
	var ctx := Ctx.new()
	watch.ctx = ctx
	_remembers(watch, ctx)
	var place: Dictionary = BeatRows.of("park_dam").filter(func(row): return row["id"] == "stoplogs")[0]
	var here := func(run_seed: int) -> bool: return BeatWatch.roll("park_dam", run_seed, 1, watch.owed).any(func(row): return row["id"] == "stoplogs")
	t.check("the first place comes in every run, seen or not", range(100).all(here))
	var at: Vector2 = place["at"]
	watch.clock_s = 20.0
	watch.last_s = 13.0
	t.check("it comes to a slow ball too, and soon after another beat", watch.due(place, at + Vector2(0, 20), Vector2.ZERO))
	watch.last_s = 15.0
	t.check("but two beats never run into each other", not watch.due(place, at + Vector2(0, 20), Vector2.ZERO))
	watch.owed_s["stoplogs"] = 10.0
	watch.last_s = 10.0
	t.check("nor twice in a minute at one place", not watch.due(place, at + Vector2(0, 20), Vector2.ZERO))
	watch.ctx.profile.ids.append(BeatWatch.SEEN_KEY + "stoplogs")
	t.check("once seen it still comes in every run", range(100).all(here))
	var halt: Dictionary = BeatRows.of("park_islands").filter(func(row): return row["id"] == "tram_halt")[0]
	watch.last_s = 13.0
	watch.some_s = 13.0
	var beside: Vector2 = halt["at"] + Vector2(0, 20)
	t.check("a place not yet seen is sure: a ball standing by it gets the beat, soon after another place", watch.sure(halt) and watch.due(halt, beside, Vector2.ZERO))
	watch.ctx.profile.ids.append(BeatWatch.SEEN_KEY + "tram_halt")
	t.check("once seen it is not: no beat for a standing ball", not watch.sure(halt) and not watch.due(halt, beside, Vector2.ZERO))
	var speed := Vector2(0, -18)
	t.check("nor for one on its way, within the minute", not _met(watch, halt, speed))
	watch.some_s = -BeatWatch.REST_S
	t.check("after the minute it is met on its way", _met(watch, halt, speed))
	ctx.flow.free()
	ctx.events.free()
	watch.free()


# Something else's beat frees the place, then the ball stands beside it for more than a minute.
func _freed() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var before := Vector3(0, 0, -20)
	for case: Array in [["out of view", -before, false], ["in view, after an earlier run had seen it", before, true], ["in view for the first time", before, false]]:
		for place: Array in [["park_dam", "stoplogs"], ["park_islands", "tram_halt"]]:
			var ctx := Ctx.new()
			var watch := _watch(ctx)
			var key: String = BeatWatch.SEEN_KEY + place[1]
			if case[2]:
				ctx.profile.ids.append(key)
			watch.rows = BeatRows.of(place[0]).filter(func(row): return row["id"] == place[1])
			var at: Vector2 = watch.rows[0]["at"]
			ctx.player.at = Vector3(at.x, 0, at.y + 20.0)
			ctx.deep_beat.let_go(place[1], case[1])
			for i in roundi((BeatWatch.REST_S + 5.0) / tick):
				watch._physics_process(tick)
			t.check("%s, freed %s: no more beat for it in this stage" % [place[1], case[0]], watch.fallen.is_empty(), str(watch.fallen))
			t.check("%s, freed %s: it is owed in the next run only if nobody saw it" % [place[1], case[0]], ctx.profile.is_seen(key) == (case[0] != "out of view"))
			_end(ctx, watch)
	camera.free()


# What a listener does that books both blows ahead, as the sound does, on a clock that never stops.
class Booker:
	extends RefCounted

	var booked := []
	var told := []
	var off := []
	var dropped := []

	func _init(beat: DeepBeat) -> void:
		beat.falls.connect(func(row: Dictionary):
			told.append(row["place"])
			booked = [now() + row["first_s"], now() + row["second_s"]])
		beat.struck.connect(func(blow: int, _row: Dictionary): off.append(absf(now() - booked[blow - 1]) if booked.size() == 2 else INF))
		beat.dropped.connect(func(row: Dictionary):
			dropped.append(row["place"])
			booked = [])

	func now() -> float:
		return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


func _one_at_a_time() -> void:
	var beat := DeepBeat.new()
	var tick := 1.0 / Engine.physics_ticks_per_second
	var second := []
	var places := []
	beat.struck.connect(func(blow: int, _row: Dictionary): second.append(beat.fall("from blow %d" % blow)))
	beat.struck.connect(func(_blow: int, row: Dictionary): places.append(row["place"]))
	beat.fall("here")
	var both := 0
	var loose := 0
	for i in roundi(5.0 / tick):
		if not beat.falling() and not beat.is_loose():
			break
		beat.step(tick)
		both += int(beat.falling() and beat.is_loose())
		if beat.is_loose() and not beat.fall("in the free second"):
			loose += 1
	t.check("no beat falls into another one's blows or free second", second == [false, false] and places == ["here", "here"] and both == 0
		and absf(loose * tick - DeepBeat.LOOSE_S) < 0.05, "%s %s both %d loose %d" % [second, places, both, loose])
	t.check("after it the next one may", beat.fall("next"))

	var ctx := Ctx.new()
	var watch := _watch(ctx)
	watch.rows = [{"id": "row", "at": Vector2.ZERO, "near_m": 5.0, "always": true}]
	ctx.player.at = Vector3(100, 0, 0)
	ctx.deep_beat.fall("asked for by somebody")
	for i in ceili((DeepBeat.LEAD_S + DeepBeat.GAP_S) / tick) + 1:
		watch._physics_process(tick)
	ctx.player.at = Vector3.ZERO
	watch._physics_process(tick)
	t.check("a place met in that second keeps its beat", watch.fallen.is_empty() and ctx.deep_beat.is_loose() and not ctx.deep_beat.falling())
	for i in roundi(1.2 / tick):
		watch._physics_process(tick)
	t.eq("and gets it afterwards", watch.fallen.map(func(row): return row["id"]), ["row"])
	_end(ctx, watch)


# A stage that has begun, with no rows of its own, and a watch that steps only when told.
func _watch(ctx: Ctx) -> BeatWatch:
	var watch := BeatWatch.new()
	root.add_child(watch)
	watch.setup(ctx)
	_remembers(watch, ctx)
	watch.set_physics_process(false)
	ctx.events.stage_entered.emit(1, false)
	watch.rows = []
	return watch


func _end(ctx: Ctx, watch: BeatWatch) -> void:
	ctx.flow.free()
	ctx.events.free()
	watch.free()


func _cut_short() -> void:
	var ctx := Ctx.new()
	var watch := _watch(ctx)
	var told := []
	ctx.events.moment_seen.connect(func(moment: String, _detail: Dictionary): told.append(moment))
	ctx.deep_beat.fall("here")
	watch._physics_process(DeepBeat.LEAD_S + 0.01)
	ctx.deep_beat.drop()
	watch._physics_process(2.0)
	t.eq("a beat that ends after its first blow is nothing to remark on", told, [])
	_end(ctx, watch)


func _leaving_the_stage() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	for state in ["boss", "dead", "title", "stage tried again"]:
		for moment: Array in [["before the first blow", 0.05, 0], ["between the blows", 0.4, 1], ["in the free second", 1.2, 2]]:
			var ctx := Ctx.new()
			var watch := _watch(ctx)
			var booker := Booker.new(ctx.deep_beat)
			ctx.deep_beat.fall("here")
			for i in roundi(moment[1] / tick):
				watch._physics_process(tick)
			var before := booker.off.size()
			if state == "stage tried again":
				ctx.events.stage_entered.emit(1, true)
				watch.rows = []
			else:
				ctx.flow.stage = false
				ctx.flow.boss = state == "boss"
				ctx.events.flow_changed.emit(state)
			var ended := not ctx.deep_beat.falling() and not ctx.deep_beat.is_loose()
			for i in roundi(2.0 / tick):
				watch._physics_process(tick)
			var what := "%s, %s" % [state, moment[0]]
			t.check(what + ": the beat ends at once and no blow follows", before == moment[2] and booker.off.size() == before and ended,
				"%d blows, then %d" % [before, booker.off.size()])
			t.check(what + ": whoever booked it is told, once", booker.dropped == ["here"] and booker.booked.is_empty(), str(booker.dropped))
			_end(ctx, watch)
	_asked_for_outside()
	_asked_for_at_a_boss()
	_asked_for_after_the_win()
	_nothing_left()


func _asked_for_outside() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ctx := Ctx.new()
	var watch := _watch(ctx)
	ctx.flow.stage = false
	var asked := Booker.new(ctx.deep_beat)
	ctx.deep_beat.fall("at the title")
	for i in roundi(1.0 / tick):
		watch._physics_process(tick)
	t.check("asked for outside a stage: taken back at once", asked.off.is_empty() and asked.dropped == ["at the title"] and not ctx.deep_beat.falling())
	_end(ctx, watch)


# A win that is played through: the boss lies, the ball still rolls, and the beat goes on below.
func _asked_for_after_the_win() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ctx := Ctx.new()
	var watch := _watch(ctx)
	ctx.flow.stage = false
	ctx.flow.won = true
	ctx.events.flow_changed.emit("victory")
	var booker := Booker.new(ctx.deep_beat)
	watch.clock_s = 0.0
	ctx.deep_beat.fall("hall", Vector3.ONE, 0.7)
	for i in roundi(1.0 / tick):
		watch._physics_process(tick)
	t.check("asked for while the win is played through: it falls whole, with its free second", booker.off.size() == 2 and booker.dropped.is_empty()
		and ctx.deep_beat.is_loose(), "%d blows, dropped %s" % [booker.off.size(), booker.dropped])
	t.check("nothing falls there by itself", watch.clock_s == 0.0 and watch.fallen.is_empty())
	for i in roundi(1.0 / tick):
		watch._physics_process(tick)
	ctx.deep_beat.fall("hall")
	for i in roundi(0.4 / tick):
		watch._physics_process(tick)
	ctx.flow.won = false
	for i in roundi(1.0 / tick):
		watch._physics_process(tick)
	t.check("once the ball is no longer the player's it ends early", booker.off.size() == 3 and booker.dropped == ["hall"], "%d blows, dropped %s" % [booker.off.size(), booker.dropped])
	_end(ctx, watch)


# A boss asks every 4 s for twenty seconds, and once more just before the fight ends.
func _asked_for_at_a_boss() -> void:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var ctx := Ctx.new()
	var watch := _watch(ctx)
	watch.rows = [{"id": "row", "at": Vector2.ZERO, "near_m": 1000.0, "always": true}]
	ctx.flow.stage = false
	ctx.flow.boss = true
	ctx.events.flow_changed.emit("boss")
	var clock := [0.0]
	var at := []
	var places := {}
	ctx.deep_beat.struck.connect(func(_blow: int, beat: Dictionary):
		at.append(clock[0])
		places[beat["place"]] = true)
	var next_s := 0.0
	while clock[0] < 20.0:
		if clock[0] >= next_s and ctx.deep_beat.fall("hall"):
			next_s = clock[0] + 4.0
		watch._physics_process(tick)
		clock[0] += tick
	var even := range(0, at.size() - 1, 2).all(func(i: int): return absf(at[i + 1] - at[i] - DeepBeat.GAP_S) < 2.0 * tick)
	t.check("a boss gets a pair of blows every 4 s, and nothing else falls there", at.size() == 10 and even and places.keys() == ["hall"], "%s %s" % [at, places])
	t.check("no place is remembered for it", ctx.profile.ids.is_empty())
	ctx.deep_beat.fall("hall")
	ctx.flow.boss = false
	ctx.events.flow_changed.emit("victory")
	watch._physics_process(2.0)
	t.eq("the fight is over: no blow follows", at.size(), 10)
	_end(ctx, watch)


func _nothing_left() -> void:
	var beat := DeepBeat.new()
	var idle := Booker.new(beat)
	beat.drop()
	beat.fall("here")
	_times(beat, 90)
	beat.drop()
	t.check("nobody is told when nothing was left of it", idle.dropped.is_empty())


# The game's own pause: the tree stops, the listener's clock does not.
func _pause() -> void:
	for moment: Array in [["before the first blow", 0.05, 0], ["between the blows", 0.4, 1]]:
		var ctx := Ctx.new()
		var watch := _watch(ctx)
		watch.set_physics_process(true)
		var booker := Booker.new(ctx.deep_beat)
		await physics_frame
		ctx.deep_beat.fall("here", Vector3.ONE)
		await _frames(moment[1])
		paused = true
		var early := booker.off.size()
		var silent := booker.booked.is_empty() and not ctx.deep_beat.falling()
		await _frames(0.6)
		t.check("paused %s: nothing stays booked over the pause, no blow falls in it" % moment[0], early == moment[2] and silent
			and booker.off.size() == early, "%d blows, booked %s" % [booker.off.size(), booker.booked])
		paused = false
		await _frames(1.0)
		t.check("paused %s: it falls anew afterwards, both blows where they were booked" % moment[0], booker.told == ["here", "here"]
			and booker.off.size() == early + 2 and booker.off.max() < 2.5 / Engine.physics_ticks_per_second and ctx.deep_beat.is_loose(), "%s off %s" % [booker.told, booker.off])
		_end(ctx, watch)
	_left_in_the_pause()


func _left_in_the_pause() -> void:
	var ctx := Ctx.new()
	var watch := _watch(ctx)
	var booker := Booker.new(ctx.deep_beat)
	ctx.deep_beat.fall("here")
	paused = true
	ctx.flow.stage = false
	ctx.events.flow_changed.emit("title")
	paused = false
	t.check("left for the title out of the pause: it does not come back", booker.told == ["here"] and booker.dropped == ["here"] and not ctx.deep_beat.falling())
	_end(ctx, watch)


func _frames(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _met(watch: BeatWatch, row: Dictionary, velocity: Vector2) -> bool:
	return range(60).any(func(m: int): return watch.due(row, row["at"] - velocity.normalized() * m, velocity))


func _view() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 4, 1)
	wall.add_child(shape)
	root.add_child(wall)
	wall.position = Vector3(0, 0, -20)
	await physics_frame
	await physics_frame
	t.check("what lies open before the eye is in full view", BeatWatch.in_full_view(camera, Vector3(6, 0, -30)))
	t.check("the place itself does not hide it", BeatWatch.in_full_view(camera, Vector3(0, 0, -21)))
	t.check("what stands behind a wall is not", not BeatWatch.in_full_view(camera, Vector3(0, 0, -50)))
	t.check("nor behind the eye, nor far off, nor at the edge of the picture", not BeatWatch.in_full_view(camera, Vector3(0, 0, 20))
		and not BeatWatch.in_full_view(camera, Vector3(0, 40, -110)) and not BeatWatch.in_full_view(camera, Vector3(0, -22, -30)))
	camera.free()
	wall.free()


func _prop(kind: String, x: float, height := 0.5, tags := []) -> Dictionary:
	return {"kind": kind, "pos": Vector3(x, 0, 0), "basis": Basis.IDENTITY, "scale": 1.0, "height": height, "tags": tags}


func _hops() -> void:
	var rows := [_prop("bush", 1.0, 0.5, ["plant"]), _prop("crane", 2.0, 4.0)]
	for i in 20:
		rows.append(_prop("bucket", 3.0 + i))
	rows.append(_prop("lunch_pail", 26.0))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = rows.size()
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.set_meta("dress_members", rows)
	var kicks := PropKicks.new()
	kicks.index(rows, func(_inst): return true, [view])
	var hopped := kicks.hop(Vector3.ZERO, 60.0, 12, 0.5)
	t.check("at most the cap, small things only, the lunch pail among them", hopped.size() == 12 and Vector3(26, 0, 0) in hopped
		and not Vector3(1, 0, 0) in hopped and not Vector3(2, 0, 0) in hopped, str(hopped))
	var top := 0.0
	var flat := func(_x: float, _z: float) -> float: return 0.0
	for i in 200:
		kicks.step(1.0 / Engine.physics_ticks_per_second, Vector3(500, 0, 0), Vector3.ZERO, 1.0, flat)
		top = maxf(top, kicks.current_of(rows.size() - 1).origin.y)
	t.check("it hops as high as asked", top > 0.3 and top <= 0.51, str(top))
	t.check("and stands where it stood", kicks.live_count() == 0 and kicks.current_of(rows.size() - 1) == kicks.base_of(rows.size() - 1)
		and kicks.base_of(rows.size() - 1).origin == Vector3(26, 0, 0))
	view.free()


func _sounds() -> void:
	for world in range(1, BeatShake.WORLDS + 1):
		for id in BeatShake.sounds(world):
			t.check(id + " is recorded", SfxBank.file_exists(id) and SfxBank.samples(id).size() > Harmony.RATE)
	# The two blows of the recording lie where the call says they do.
	var buf := SfxBank.samples(BeatShake.BLOW_ID)
	var second := _loudest_rise(buf)
	t.check("the second blow lies GAP_S after the first", absf(second - DeepBeat.GAP_S) < 0.012, "%.3f s" % second)


class Ear extends RefCounted:
	var booked := []
	var shaken := []

	func book(_kind: String, sound: String, _at: int, db: float) -> void: booked.append([sound, snappedf(db, 0.1)])
	func unbook(sound: String) -> void: booked.append([sound, "off"])
	func play_at(_kind: String, _pos: Vector3, db: float, _pitch: float, _bus: String, _sound: String) -> void: shaken.append(snappedf(db, 0.1))
	func dip(_amount: float, _hold_s: float) -> void: pass
	func warm(_sounds: Array[String]) -> void: pass


class Screen extends Ctx:
	var camera = null


func _loudness() -> void:
	var ctx := Screen.new()
	var watch := _watch(ctx)
	var ear := Ear.new()
	var shake := BeatShake.new()
	shake.setup(ctx, ear, null, func(): return null)
	ctx.deep_beat.fall("hall", Vector3.ONE, 0.7)
	_times(ctx.deep_beat, 90)
	t.check("a weaker beat sounds weaker, and so does what it shakes", ear.booked == [["deep_beat", -3.1]] and ear.shaken == [-3.1, -3.1], "%s %s" % [ear.booked, ear.shaken])
	ctx.deep_beat.drop()
	t.check("a beat that has struck twice rings out", ear.booked.size() == 1, str(ear.booked))
	ctx.deep_beat.fall("hall")
	ctx.deep_beat.drop()
	t.check("one that ends early is silenced", ear.booked.slice(1) == [["deep_beat", 0.0], ["deep_beat", "off"]], str(ear.booked))
	shake.free()
	_end(ctx, watch)


# Where the level jumps most, in seconds, leaving out the start itself.
func _loudest_rise(buf: PackedFloat32Array) -> float:
	var block := Harmony.RATE / 200
	var was := 0.0
	var best := 0.0
	var at := 0.0
	for i in range(int(0.3 * Harmony.RATE), buf.size() - block, block):
		var sum := 0.0
		for k in block:
			sum += absf(buf[i + k])
		if sum - was > best and was > 0.0:
			best = sum - was
			at = float(i) / Harmony.RATE
		was = sum
	return at
