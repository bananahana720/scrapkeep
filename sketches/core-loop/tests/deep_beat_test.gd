extends SceneTree

# The double beat: one call that everything listens to, on the music's grid, two blows always the
# same distance apart, and a free second after the second. Then who asks for it.
const T := preload("res://tests/support/t.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const BeatRows := preload("res://src/world/beat_rows.gd")
const BeatWatch := preload("res://src/world/beat_watch.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const RunState := preload("res://src/core/run_state.gd")
const BallState := preload("res://src/movement/ball_state.gd")

var t := T.new("deep_beat_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_blows()
	_grid()
	_slow_motion()
	_arrival()
	_rolls()
	_stage()
	_owed()
	await _view()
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
		if rows.any(func(row): return row["id"] == "stoplogs"):
			came += 1
	t.eq("the sure ones come in every run", sure, 300)
	t.check("a place is freed in about two runs of three", came > 170 and came < 230, str(came))
	t.eq("the same run hears the same beats", BeatWatch.roll("park_dam", 7, 1), BeatWatch.roll("park_dam", 7, 1))


class Seen:
	extends RefCounted

	var ids := []

	func is_seen(id: String) -> bool:
		return id in ids


class Flow:
	extends Node

	func in_stage() -> bool:
		return true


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


# The road the game takes: a stage begins, the watch steps, and the opening beat falls by itself.
func _stage() -> void:
	var ctx := Ctx.new()
	var watch := BeatWatch.new()
	root.add_child(watch)
	watch.setup(ctx)
	watch.set_physics_process(false)
	var heard := []
	ctx.deep_beat.struck.connect(func(blow: int, beat: Dictionary): heard.append([blow, beat["place"]]))
	ctx.events.stage_entered.emit(1, false)
	for i in Engine.physics_ticks_per_second * 5:
		watch._physics_process(1.0 / Engine.physics_ticks_per_second)
	t.eq("a stage begins and its opening beat falls by itself, once", heard, [[1, "opening"], [2, "opening"]])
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


func _owed() -> void:
	var watch := BeatWatch.new()
	var ctx := Ctx.new()
	watch.ctx = ctx
	var place: Dictionary = BeatRows.of("park_dam").filter(func(row): return row["id"] == "stoplogs")[0]
	var here := func(run_seed: int) -> bool: return BeatWatch.roll("park_dam", run_seed, 1, watch.owed).any(func(row): return row["id"] == "stoplogs")
	t.check("the first place comes in every run until it was seen", range(100).all(here))
	var at: Vector2 = place["at"]
	watch.clock_s = 20.0
	watch.last_s = 11.0
	t.check("it comes to a slow ball too, and soon after another beat", watch.due(place, at + Vector2(0, 20), Vector2.ZERO))
	watch.owed_s["stoplogs"] = 15.0
	watch.last_s = 5.0
	t.check("but not twice in a minute", not watch.due(place, at + Vector2(0, 20), Vector2.ZERO))
	watch.owed_s.clear()
	watch.ctx.profile.ids.append(BeatWatch.SEEN_KEY + "stoplogs")
	t.check("once seen it waits its turn and wants a rolling ball", not watch.due(place, at + Vector2(0, 20), Vector2.ZERO))
	var came := range(300).filter(here).size()
	t.check("once seen it comes in about two runs of three", came > 170 and came < 230, str(came))
	ctx.flow.free()
	ctx.events.free()
	watch.free()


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
