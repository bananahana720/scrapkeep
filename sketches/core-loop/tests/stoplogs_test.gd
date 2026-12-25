extends SceneTree

# The timber wall's rules (stoplog_flood.gd) with made-up balls and a made-up ground, and the Dam's own row.
# (a) held water is level, only where the ground lies under it, and moves nothing;
# (b) the flood pushes along the line only, never up, never against the ball, and never past the speed it is given;
# (c) it reaches the end of its line and is gone, in the same time at 60, 90 and 120 Hz;
# (d) it carries what is loose at its crest and leaves dry ground alone;
# (e) the shader draws the depth the rules use;
# (f) the Dam's wall closes the canal from bank to bank, leaves 14 m between the middle piers, and its pond has a floor;
# (h) one ram through one bay takes the whole wall and the machine in front of it, once, at 60, 90 and 120 Hz, and the ball
#     is never touched by timber;
# (g) loose scrap in the water drifts along the ground, and scrap beside it stays. A hidden cache stays by its lamp, and the
#     lamp goes when a retry takes the cache back;
# (i) a flood with a carry catches a ball ahead of it on its stretch, brings it to the speed, throws it up at the lip, and never
#     brakes it, whatever its pace and side, at 60, 90 and 120 Hz. A ball beside the water rolls on untouched;
# (j) the second blow of the beat lifts the wall and says so once. For its free second a slow ball breaks the wall, before and
#     after it does not, and the wall sinks back to where it stood. A beat meant for another place does nothing;
# (k) a steep bank on both sides lifts no timber: none goes higher than its flight over flat ground takes it, and each
#     comes down to ground it can lie on, at 60, 90 and 120 Hz;
# (l) the halves move at once, part to both sides of the ball's line more than they run ahead, are all falling or lying
#     half a second on, and none comes to the ball, at 15, 22 and 30 m/s through the left, middle and right of the gate.

const Flood := preload("res://src/world/stoplog_flood.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const GraphTool := preload("res://tools/park_graph.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Panels := preload("res://src/build/panels.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")

const DAM := "res://src/world/park/park_dam.json"
const CRUISE := 14.0
# The banks of (k): where they start beside the middle of the wall, and how much they rise per metre.
const BANK_FOOT := 18.0
const BANK_RISE := 4.0

var tick := 1.0 / Engine.physics_ticks_per_second
var t := preload("res://tests/support/t.gd").new("stoplogs_test")


func _initialize() -> void:
	_held()
	_push()
	_ends()
	_drift()
	_shader()
	_dam()
	_carry()
	# Nothing is in the tree before the first frame, and a panel knows where it lies only once it is.
	await process_frame
	_scrap()
	for hz in [60, 90, 120]:
		_breaks(hz)
		_beaten(hz)
		_banks(hz)
		for pace: float in [15.0, 22.0, 30.0]:
			for offset: float in [-5.0, 0.0, 5.0]:
				_burst(hz, pace, offset)
	quit(t.verdict())


# Flat to z 100, then a slope of 40 %, then flat again.
static func _ground(_x: float, z: float) -> float:
	return -clampf(z - 100.0, 0.0, 100.0) * 0.4


static func _flood() -> Flood:
	return Flood.new([[0, 0, 15], [0, 100, 15], [0, 200, 20], [20, 300, 25]], 20.0, Rect2(-20, -30, 40, 50), 0.5, 0.5, _ground)


func _held() -> void:
	var flood := _flood()
	t.near("(a) the pond is level", flood.surface(Vector3(3, 0, -10)), 0.5, 0.001)
	t.eq("(a) dry beside it", flood.surface(Vector3(40, 0, -10)), -INF)
	for i in 200:
		flood.step(0.02)
	t.eq("(a) a held pond pushes nothing", flood.push(Vector3(0, 1, 10), Vector3.ZERO, CRUISE), Vector3.ZERO)
	t.eq("(a) and does not run", flood.front, 20.0)


func _push() -> void:
	var flood := _flood()
	flood.release()
	var pushed := 0
	var wrong := []
	for i in 900:
		flood.step(tick)
		for back: float in [2.0, 20.0, 60.0]:
			var d := flood.front - back
			if d < 1.0 or d > flood.run.total - 1.0:
				continue
			for u: float in [-0.8, 0.0, 0.8]:
				var p := flood.spot(d, u)
				var ball := Vector3(p.x, _ground(p.x, p.y) + 1.0, p.y)
				var along := flood.run.tangent(flood.locate(ball).x)
				for velocity: Vector3 in [Vector3.ZERO, Vector3(along.x, 0, along.y) * 8.0, Vector3(along.x, 0, along.y) * 14.5, Vector3(along.x, 0, along.y) * 30.0,
						Vector3(-along.x, 0, -along.y) * 6.0, Vector3(along.y, 0, -along.x) * 9.0]:
					var push := EventDirector.never_brake(flood.push(ball, velocity, CRUISE), velocity)
					if push.is_zero_approx():
						continue
					pushed += 1
					var flat := Vector2(push.x, push.z)
					if push.y != 0.0 or absf(flat.normalized().dot(along) - 1.0) > 0.001 or flat.length() > Flood.PUSH + 0.001 or velocity.length() >= CRUISE or push.dot(velocity) < -0.001:
						wrong.append([ball, velocity, push])
	t.check("(b) the flood pushes", pushed > 1000, str(pushed))
	t.eq("(b) along the line, never up, back or past cruise", wrong.slice(0, 3), [])
	var still := _flood()
	still.release()
	for i in 180:
		still.step(tick)
	t.eq("(b) nothing under a ball high above the water", still.push(Vector3(0, 6, still.front - 10.0), Vector3.ZERO, CRUISE), Vector3.ZERO)


func _ends() -> void:
	var took := []
	for hz: int in [60, 90, 120]:
		var flood := _flood()
		flood.release()
		var clock := 0.0
		while flood.phase == Flood.RUNNING and clock < 60.0:
			flood.step(1.0 / hz)
			clock += 1.0 / hz
		took.append(clock)
		t.eq("(c) dry at the end, %d Hz" % hz, flood.surface(Vector3(0, 0, 60)), -INF)
	t.check("(c) gone in the same time at every rate", took.max() - took.min() < 0.15 and took.max() < 40.0, str(took))


# A ball that slides on the made-up ground under gravity and the flood's push alone.
func _slide(hz: int, pace: float, u: float) -> Dictionary:
	var flood := _flood()
	flood.set_carry(Vector2(0, 110), Vector2(0, 180), 34.0, 4.0)
	flood.release()
	var p := flood.spot(22.0 + 30.0, u)
	var at := Vector3(p.x, 1.0, p.y)
	var velocity := Vector3(0, 0, pace)
	var out := {"lip": 0.0, "braked": 0, "top": 0.0}
	for i in 14 * hz:
		flood.step(1.0 / hz, at, velocity)
		var push := EventDirector.never_brake(flood.push(at, velocity, CRUISE), velocity)
		if push.dot(Vector3(velocity.x, 0, velocity.z)) < -0.01 or push.y < 0.0:
			out.braked += 1
		velocity += (push + Vector3.DOWN * 26.0) / hz
		at += velocity / hz
		var floor_y := _ground(at.x, at.z) + 1.0
		if at.y <= floor_y:
			at.y = floor_y
			velocity.y = maxf(velocity.y, -0.4 * velocity.z if at.z > 100.0 and at.z < 200.0 else 0.0)
		if at.z < 180.0:
			out.lip = Vector2(velocity.x, velocity.z).length()
		else:
			out.top = maxf(out.top, at.y - floor_y)
		if at.z > 230.0:
			break
	return out


func _carry() -> void:
	for hz: int in [60, 90, 120]:
		for pace: float in [14.0, 20.0, 28.0]:
			for u: float in [-0.5, 0.0, 0.5]:
				var got := _slide(hz, pace, u)
				t.check("(i) %d Hz, %.0f m/s, side %.1f: carried and thrown" % [hz, pace, u],
					got.lip >= 30.0 and got.top > 3.0 and got.braked == 0, str(got))
	var beside := _slide(90, 20.0, 1.2)
	t.check("(i) beside the water nothing carries or throws it", beside.lip < 20.5 and beside.top < 0.1, str(beside))


func _drift() -> void:
	var flood := _flood()
	flood.release()
	for i in 270:
		flood.step(tick)
	var at := flood.run.at(flood.front - 6.0)
	var wet := Vector3(at.x, _ground(at.x, at.y), at.y)
	t.check("(d) the crest carries along the line", flood.drift(wet).z > 5.0, str(flood.drift(wet)))
	t.check("(d) the crest sweeps", flood.sweeps(wet))
	for dry: Vector3 in [wet + Vector3(40, 0, 0), wet + Vector3(0, 0, 30)]:
		t.eq("(d) dry ground stays still", flood.drift(dry), Vector3.ZERO)
		t.check("(d) and sweeps nothing", not flood.sweeps(dry))


func _shader() -> void:
	var code := Stoplogs.WATER.code
	for row in [["body_m", Flood.BODY_M], ["crest_m", Flood.CREST_M], ["body_deep_m", Flood.BODY_DEEP_M], ["rise_m", Flood.RISE_M], ["fade_m", Flood.FADE_M]]:
		var said := RegEx.create_from_string("uniform float %s = ([0-9.]+);" % row[0]).search(code)
		t.near("(e) shader %s" % row[0], float(said.get_string(1)) if said != null else -1.0, row[1], 0.0001)
	t.check("(e) shader curve", code.contains("smoothstep(rise_m, 24.0, back)") and code.contains("smoothstep(body_m - 40.0, body_m, back)"))


func _dam() -> void:
	var map := ParkMap.new(DAM)
	var rows: Array = map.park.stoplog_rows
	t.eq("(f) the Dam has one wall", rows.size(), 1)
	var row: Dictionary = rows[0]
	var broken: Dictionary = ParkSchema.read_file(DAM).data.duplicate(true)
	broken.stoplog_rows[0].wrecks = ["nobody"]
	broken.stoplog_rows[0].run = [[0, 0]]
	t.eq("(f) a bad wall is named twice", ParkSchema.validate(broken).filter(func(e): return e.id == row.id).size(), 2)
	var ground: PackedFloat32Array = GraphTool.load_bake(ParkTerrain.bake_dir("park_dam"))["ground"]
	var height := func(at_x: float, at_z: float) -> float: return Terrain.grid_height(ground, at_x, at_z)
	var x := float(row.at[0])
	var z := float(row.at[1])
	var foot: float = height.call(x, z)
	var edge: float = float(row.bays) * Stoplogs.BAY_M * 0.5
	for side: float in [-1.0, 1.0]:
		t.check("(f) the wall ends in the bank", height.call(x + side * edge, z) > foot + Stoplogs.LOGS_HIGH * Stoplogs.LOG_M, str(height.call(x + side * edge, z) - foot))
	t.check("(f) 13.5 m or more between the middle piers", Stoplogs.OPEN_M >= 13.5, str(Stoplogs.OPEN_M))
	var pond := Rect2(row.pond[0], row.pond[1], row.pond[2], row.pond[3])
	var deepest := 0.0
	var wet_m := 0.0
	var d := pond.position.y
	while d < z - 1.0:
		var deep: float = float(row.level) - height.call(x, d)
		deepest = maxf(deepest, deep)
		wet_m += 1.0 if deep > 0.0 else 0.0
		d += 1.0
	t.check("(f) the pond is at most 0.6 m deep on the line", deepest > 0.2 and deepest <= 0.6, str(deepest))
	t.check("(f) and 30 m long or more", wet_m >= 30.0, str(wet_m))


func _scrap() -> void:
	var field := ScrapField.new()
	root.add_child(field)
	field.setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	field.drop(Vector3(0, 0.6, 0), 1, rng)
	field.drop(Vector3(50, 0.6, 0), 1, rng)
	# What is dropped falls first, and water takes only what lies. The ball stays far from both.
	var ticks := Engine.physics_ticks_per_second
	for i in ticks:
		field.step(Vector3(0, 0, -500), 0.0, 1.0 / ticks)
	t.eq("(g) both pieces have landed", field.airborne(), 0)
	var stream := func(at: Vector3) -> Vector3: return Vector3(0, 0, 10) if absf(at.x) < 20.0 else Vector3.ZERO
	t.eq("(g) one of two moves", field.carry(stream, func(_x, z): return z * 0.1, 0.1), 1)
	field.drop_panel(Vector3(5, 0, 0), Panels.ROWS.keys()[0], false, true)
	var cache: Dictionary = field.caches()[0]
	var stood: Vector3 = cache.at
	field.carry(stream, func(_x, z): return z * 0.1, 0.5)
	t.check("(g) the cache stays by its lamp", stood.x == 5.0 and field.caches()[0].at == stood, "%s, then %s" % [stood, field.caches()[0].at])
	field.clear_caches()
	t.check("(g) the lamp goes with the cache on a retry", cache.lamp.is_queued_for_deletion() and field.cache_count() == 0)
	field.queue_free()


class FakeGround:
	var waters: Array = []
	var bank := 0.0
	func height(x: float, _z: float) -> float:
		return maxf(absf(x) - BANK_FOOT, 0.0) * bank
	func add_water(source: Object) -> void:
		waters.append(source)
	func remove_water(source: Object) -> void:
		waters.erase(source)


class FakeBall:
	var state := {"velocity": Vector3.ZERO}
	var at := Vector3.ZERO
	var pushed := Vector3.ZERO
	func ball_position() -> Vector3:
		return at
	func add_external_accel(accel: Vector3) -> void:
		pushed += accel


class FakeTuning:
	func f(_key: String) -> float:
		return CRUISE


class FakeBeat:
	signal struck(blow: int, beat: Dictionary)
	var loose_s := 0.0
	var freed := []
	func is_loose() -> bool:
		return loose_s > 0.0
	func let_go(place: String, _at: Vector3) -> void:
		freed.append(place)


class FakeEvents:
	signal world_fact(kind: String, at: Vector3)


class FakeCtx:
	var terrain := FakeGround.new()
	var player := FakeBall.new()
	var tuning := FakeTuning.new()
	var events := FakeEvents.new()
	var destructibles
	var build = null
	var root = null
	var calm := false
	var deep_beat := FakeBeat.new()


func _breaks(hz: int) -> void:
	var ctx := FakeCtx.new()
	var facts := []
	ctx.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: facts.append(kind))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": CRUISE})
	ctx.destructibles = pieces
	pieces.add_piece({"id": "camp_gantry", "tier": 4, "at": Vector3(12, 3, 88), "size": Vector3(7, 6, 4), "hp": 140.0, "break_by": "ram"})
	var wall := Stoplogs.new()
	root.add_child(wall)
	wall.setup(ctx, {"id": "wall", "at": [0, 100], "yaw_deg": 0, "bays": 3, "pond": [-23, 60, 46, 40], "level": 0.4,
		"run": [[0, 84, 17], [0, 200, 18], [0, 300, 20]], "wrecks": ["gantry"]}, true)
	t.eq("(h) three bays stand, %d Hz" % hz, range(3).filter(func(i): return pieces.state_of(wall.bay_id(i)) == "intact").size(), 3)
	t.check("(h) water before the wall, none behind it", wall.water_surface(Vector3(0, 0, 90)) > 0.0 and wall.water_surface(Vector3(0, 0, 110)) == -INF)
	ctx.player.at = Vector3(1, 1, 80)
	ctx.player.state.velocity = Vector3(0, 0, 18)
	var gap := INF
	for i in hz * 2:
		ctx.player.at += ctx.player.state.velocity / hz
		pieces.on_ball(ctx.player.at, ctx.player.state.velocity, 1, 1.0 / hz)
		if pieces.state_of(wall.bay_id(1)) == "intact":
			gap = 100.0 - Stoplogs.LOG_M * 0.5 - ctx.player.at.z
		wall._physics_process(1.0 / hz)
		wall._process(1.0 / hz)
	t.eq("(h) the whole wall is gone, %d Hz" % hz, range(3).filter(func(i): return pieces.state_of(wall.bay_id(i)) == "intact"), [])
	t.eq("(h) and the gantry with it", pieces.state_of("camp_gantry"), "shattered")
	t.eq("(h) told once", facts, ["timbers_gone"])
	t.check("(h) it broke before the ball got there", gap > 1.0, "%.2f" % gap)
	t.eq("(h) the flood never pushes a ball above cruise", ctx.player.pushed, Vector3.ZERO)
	for i in hz * 40:
		wall._physics_process(1.0 / hz)
	for i in ceili(20.0 / tick):
		wall._process(tick)
	t.eq("(h) the ground ends dry", wall.water_surface(Vector3(0, 0, 90)), -INF)
	t.check("(h) and no log is left lying", wall.find_children("StoplogHalf*", "MultiMeshInstance3D", true, false).all(func(v): return not v.visible))
	wall.free()
	t.eq("(h) the terrain forgets the pond", ctx.terrain.waters, [])
	pieces.free()


func _beaten(hz: int) -> void:
	for hit_after_s: float in [0.4, 2.0]:
		var ctx := FakeCtx.new()
		var pieces := Destructibles.new()
		root.add_child(pieces)
		pieces.build([], {"no_visuals": true, "cruise": CRUISE})
		ctx.destructibles = pieces
		var wall := Stoplogs.new()
		root.add_child(wall)
		wall.setup(ctx, {"id": "wall", "at": [0, 100], "yaw_deg": 0, "bays": 3, "pond": [-23, 60, 46, 40], "level": 0.4,
			"run": [[0, 84, 17], [0, 200, 18], [0, 300, 20]], "wrecks": [], "beat": "here"}, true)
		var rest: Vector3 = pieces.bounds_of(wall.bay_id(1)).position
		ctx.deep_beat.struck.emit(2, {"place": "elsewhere"})
		t.check("(j) %d Hz: another place's beat leaves it" % hz, not wall.is_loose() and ctx.deep_beat.freed.is_empty())
		ctx.deep_beat.struck.emit(1, {"place": "here"})
		t.check("(j) %d Hz: the first blow only warns" % hz, not wall.is_loose())
		ctx.deep_beat.struck.emit(2, {"place": "here"})
		ctx.deep_beat.loose_s = 1.0
		t.eq("(j) %d Hz: told once" % hz, ctx.deep_beat.freed, ["here"])
		var highest := 0.0
		for i in roundi(hit_after_s * hz):
			ctx.deep_beat.loose_s -= 1.0 / hz
			wall._physics_process(1.0 / hz)
			highest = maxf(highest, pieces.bounds_of(wall.bay_id(1)).position.y - rest.y)
		t.check("(j) %d Hz: it lifts, by less than a ball" % hz, highest > 1.0 and highest < 2.0, "%.2f" % highest)
		var at := Vector3(1, 1, 97.5)
		for i in hz / 4:
			at.z += 3.0 / hz
			pieces.on_ball(at, Vector3(0, 0, 3), 1, 1.0 / hz)
		var stands: bool = pieces.state_of(wall.bay_id(1)) == "intact"
		if hit_after_s < 1.0:
			t.check("(j) %d Hz: loose, it goes at a walking pace" % hz, not stands)
		else:
			t.check("(j) %d Hz: then it is back in place and holds" % hz, stands and pieces.bounds_of(wall.bay_id(1)).position.distance_to(rest) < 0.01)
		wall.free()
		pieces.free()


# Where every half timber is on each tick of the six seconds after the ball takes the wall, on ground with banks
# that rise `bank` per metre.
func _flown(hz: int, bank: float) -> Array[PackedVector3Array]:
	var ctx := FakeCtx.new()
	ctx.terrain.bank = bank
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": CRUISE})
	ctx.destructibles = pieces
	var wall := Stoplogs.new()
	root.add_child(wall)
	wall.setup(ctx, {"id": "wall", "at": [0, 100], "yaw_deg": 0, "bays": 3, "pond": [-23, 60, 46, 40], "level": 0.4,
		"run": [[0, 84, 17], [0, 200, 18], [0, 300, 20]], "wrecks": []}, true)
	ctx.player.at = Vector3(1, 1, 97)
	ctx.player.state.velocity = Vector3(0, 0, 18)
	pieces.on_ball(ctx.player.at, ctx.player.state.velocity, 1, 1.0 / hz)
	var out: Array[PackedVector3Array] = []
	for i in hz * 6:
		wall._physics_process(1.0 / hz)
		wall._process(1.0 / hz)
		out.append(wall.half_places())
	wall.free()
	pieces.free()
	return out


func _banks(hz: int) -> void:
	var flat := _flown(hz, 0.0)
	var banked := _flown(hz, BANK_RISE)
	var highest := 0.0
	var jump := 0.0
	var nearest := INF
	for i in flat[0].size():
		var longest := 0.0
		var start_bank := Vector3.INF
		for tick_i in flat.size():
			var f_at := flat[tick_i][i]
			var b_at := banked[tick_i][i]
			if f_at.is_finite() and b_at.is_finite():
				highest = maxf(highest, b_at.y - f_at.y)
			if tick_i > 0 and f_at.is_finite() and flat[tick_i - 1][i].is_finite():
				longest = maxf(longest, f_at.distance_to(flat[tick_i - 1][i]))
		for tick_i in banked.size():
			var b_at := banked[tick_i][i]
			if b_at.is_finite() and not start_bank.is_finite():
				start_bank = b_at
			if tick_i > 0 and b_at.is_finite() and banked[tick_i - 1][i].is_finite():
				jump = maxf(jump, b_at.distance_to(banked[tick_i - 1][i]) - longest)
		if start_bank.is_finite() and absf(start_bank.x) > BANK_FOOT:
			for places in banked:
				if places[i].is_finite():
					nearest = minf(nearest, absf(places[i].x - 1.0))
	t.check("(k) %d Hz: a bank lifts no timber" % hz, highest <= 0.3, "%.2f m above its flight" % highest)
	t.check("(k) %d Hz: no timber jumps" % hz, jump <= 0.1, "a step %.2f m longer than any of its flight" % jump)
	t.check("(k) %d Hz: what comes out of the bank stays off the ball's line" % hz, nearest > 5.0 and nearest < 100.0, "%.2f m" % nearest)
	var ground := FakeGround.new()
	ground.bank = BANK_RISE
	var last := banked[banked.size() - 1]
	var alive := 0
	var left := []
	for at in last:
		if not at.is_finite():
			continue
		alive += 1
		var over: float = at.y - ground.height(at.x, at.z) - Stoplogs.LOG_REST_M
		if absf(at.x) > BANK_FOOT + 0.1 or absf(over) > 0.3:
			left.append([at.snappedf(0.1), snappedf(over, 0.1)])
	t.eq("(k) %d Hz: all 48 halves lie on the channel floor" % hz, [alive, left.slice(0, 4)], [48, []])


func _burst(hz: int, pace: float, offset: float) -> void:
	var ctx := FakeCtx.new()
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"no_visuals": true, "cruise": CRUISE})
	ctx.destructibles = pieces
	var wall := Stoplogs.new()
	root.add_child(wall)
	wall.setup(ctx, {"id": "wall", "at": [0, 100], "yaw_deg": 0, "bays": 3, "pond": [-23, 60, 46, 40], "level": 0.4,
		"run": [[0, 84, 17], [0, 200, 18], [0, 300, 20]], "wrecks": []}, true)
	ctx.player.at = Vector3(offset, 1, 97)
	ctx.player.state.velocity = Vector3(0, 0, pace)
	pieces.on_ball(ctx.player.at, ctx.player.state.velocity, 1, 1.0 / hz)
	# Where each half is on each tick from the one that lets it go. Read from the wall and not from
	# its drawings: with no screen the renderer keeps no instance's place.
	var paths := {}
	var boxes := wall.half_boxes()
	var nearest := INF
	for i in hz * 3:
		ctx.player.at += ctx.player.state.velocity / hz
		wall._physics_process(1.0 / hz)
		wall._process(1.0 / hz)
		var poses := wall.half_poses()
		for n in poses.size():
			var place := poses[n]
			if not place.origin.is_finite():
				continue
			if not paths.has(n):
				paths[n] = PackedVector3Array()
			paths[n].append(place.origin)
			# The ball is in the wall for the first moments; after those no timber may reach it.
			if i >= hz / 4:
				var box := boxes[n]
				var near: Vector3 = place * (place.affine_inverse() * ctx.player.at).clamp(box.position, box.end)
				nearest = minf(nearest, near.distance_to(ctx.player.at))
	var held := 0
	var hanging := 0
	var wrong_way := 0
	var ahead_most := 0.0
	var launch := 0.0
	var early := hz / 10
	var half_s := hz / 2
	for path: PackedVector3Array in paths.values():
		if path[1].is_equal_approx(path[0]):
			held += 1
		if path[half_s].y >= path[half_s - 1].y - 0.001 and path[half_s].y > Stoplogs.LOG_REST_M + 0.05:
			hanging += 1
		var gone := path[early] - path[0]
		var side := signf(path[0].x - offset)
		if gone.x * side <= 0.0 or absf(gone.x) <= absf(gone.z):
			wrong_way += 1
		ahead_most = maxf(ahead_most, gone.z * hz / early)
		launch += Vector2(gone.x, gone.z).length() * hz / early / paths.size()
	var where := "%d Hz, %.0f m/s at %+.0f" % [hz, pace, offset]
	t.eq("(l) %s: all 48 halves fly" % where, paths.size(), 48)
	t.check("(l) %s: their boxes are timbers" % where, boxes.all(func(box: AABB) -> bool: return box.size.x > 4.0))
	t.eq("(l) %s: none waits in the air" % where, held, 0)
	t.eq("(l) %s: none stands in the air half a second on" % where, hanging, 0)
	t.eq("(l) %s: each parts from the ball's line, more out than ahead" % where, wrong_way, 0)
	t.check("(l) %s: none runs along with the camera" % where, ahead_most <= pace * 0.5, "%.1f m/s" % ahead_most)
	t.check("(l) %s: the burst is no weaker" % where, launch >= pace * 0.7, "%.1f m/s" % launch)
	t.check("(l) %s: no timber comes to the ball" % where, nearest > 1.0, "%.2f m" % nearest)
	wall.free()
	pieces.free()
