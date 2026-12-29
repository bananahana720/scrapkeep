# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# The Flume's barge yard (mooring_yard.gd, mooring_swing.gd) on the baked ground with no drawn world.
# (a) the rows are valid, and rows that could not work are named;
# (b) every barge ends in the same place at 60, 90 and 120 Hz, and the bell frees the lit barge each time;
# (c) a ball hooked to a rope keeps its speed, and the pin gives within 0.4 s;
# (d) a ball rammed into the taut rope frees that barge;
# (e) balls nobody steers, off the first trough, are in the big one within 10 s and move nothing;
# (f) a ball parked in a barge's way is never touched, and the barge finishes once it has gone;
# (g) a barge that is down stays down: the bell let go after the lit barge does nothing more to it;
# (h) the crew's barge breaks the capstan, the lit barge splits and its room's boxes stand;
# (i) a ball at cruise gets up the gangway and over the ramp barge;
# (j) a yard built again hangs every barge up;
# (k) the real stage builds the yard, its ropes and the capstan on its own ground;
# (l) what the yard draws builds: ropes, bollards, hook rings, planks and the split barge;
# (m) once the pin has given the line rides the barge's loose end, no winch pulls along it, and it comes off when the
#     swing is over; a tap on the button draws the pin as well;
# (n) a press with a rope near the middle of the view takes that rope, and one far off it does not;
# (o) a rope with a ball on it drags its barge over.
# PLANT --plant-stop   -> [(e) an unsteered ball is in the big trough, from 15 on lane 0]: a barge hung where balls roll stops them
# PLANT --plant-rope   -> [(c) the pin gives within 0.4 s: crew from 15]: the pin never gives
# PLANT --plant-twice  -> [(g) the bell let go later leaves the lit barge where it lies]: the bell lets a barge go that is already down, and it swings again

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const ParkGround := preload("res://tests/support/park_ground.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const MooringYard := preload("res://src/world/mooring_yard.gd")
const MooringView := preload("res://src/world/mooring_view.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const Trough := preload("res://src/world/trough.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")
const Intent := preload("res://src/movement/intent.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")

const PARK := "res://src/world/park/park_flume.json"
const LANES := [-3.0, 0.0, 3.0]
const SPEEDS := [15.0, 24.0]
const RATES := [60, 90, 120]
# Past the wide mouth, where the walls have closed.
const INSIDE_D := 166.0
const INSIDE_S := 10.0
const FAR := Vector3(0.0, 500.0, 0.0)


# A player who keeps the grapple button down.
class Holding extends Intent.Source:
	func poll(out) -> void:
		out.clear()
		out.harpoon_held = true


class Ctx extends RefCounted:
	var destructibles: Node
	var player: Node
	var camera: Node
	var root := Node.new()


# The fault in (g): a yard that forgets a barge is already down.
class Forgetful extends MooringYard:
	func release(i: int) -> bool:
		_loose[i] = 0
		_done[i] = 0
		_clock[i] = 0.0
		return super(i)


var t := T.new("mooring_yard_test")
var park := {}
var row := {}
var ground := Callable()
var big: Trough
var _ran := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	park = ParkSchema.read_file(PARK).data
	row = (park.mooring_rows[0] as Dictionary).duplicate(true)
	ground = ParkGround.ground("park_flume")
	for spec in park.trough_rows:
		if spec.id == "trough_big":
			big = Trough.from_row(spec)
	big.seat_mouth(ground)
	if T.plant_active("--plant-stop"):
		_barge(row, "lit").at = [-212.0, -255.0]
	if T.plant_active("--plant-rope"):
		_barge(row, "crew")["give_s"] = 999.0
		_barge(row, "lit")["give_s"] = 999.0
	_rows()
	_rates()
	var land: Array[StaticBody3D] = [_land(), _mouth()]
	await _hooked()
	await _rammed()
	await _untouched()
	await _parked()
	_down()
	await _swung()
	await _tapped()
	await _beckoned()
	_machine_and_room()
	await _gangway()
	_again()
	for body in land:
		body.free()
	await _stage()
	_drawn()
	# A script error ends only the function it is in, so a section cut short would leave its checks unmade and the run green.
	t.eq("every section ran to its end", _ran, ["_rows", "_rates", "_hooked", "_rammed", "_untouched", "_parked", "_down",
		"_swung", "_tapped", "_beckoned", "_machine_and_room", "_gangway", "_again", "_stage", "_drawn"])
	quit(t.verdict())


func _barge(of: Dictionary, id: String) -> Dictionary:
	for spec: Dictionary in of.barges:
		if spec.id == id:
			return spec
	return {}


func _fresh(ctx: Ctx = null, script: GDScript = MooringYard, view: Node3D = null) -> MooringYard:
	var yard: MooringYard = script.new()
	root.add_child(yard)
	yard.setup(ctx, row, ground, view)
	return yard


# Steps a yard with the ball far away until nothing is moving.
func _settle(yard: MooringYard, hz: int) -> float:
	for tick in 20 * hz:
		yard.step(1.0 / hz, FAR, Vector3.ZERO)
		var moving := false
		for i in yard.count():
			moving = moving or (yard.loose(i) and not yard.done(i))
		if not moving:
			return float(tick + 1) / hz
	return -1.0


func _body(faces: PackedVector3Array) -> StaticBody3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.add_child(holder)
	root.add_child(body)
	return body


# The baked ground under the trough's last metres and the yard, as a body.
func _land() -> StaticBody3D:
	var faces := PackedVector3Array()
	var x := -360.0
	while x < -130.0:
		var z := -400.0
		while z < -110.0:
			var c := []
			for o in [Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)]:
				c.append(Vector3(x + o.x, float(ground.call(x + o.x, z + o.y)), z + o.y))
			for v in [0, 1, 2, 0, 2, 3]:
				faces.append(c[v])
			z += 2.0
		x += 2.0
	return _body(faces)


func _mouth() -> StaticBody3D:
	return _body(big.piece(0.0, 260.0).faces)


func _ball(at: Vector3, velocity: Vector3) -> PlayerBall:
	var ball := PlayerBall.new()
	root.add_child(ball)
	var events := GameEvents.new()
	ball.add_child(events)
	ball.setup(Tuning.new(), events, at)
	ball.reset_to(at, velocity)
	return ball


func _rows() -> void:
	t.eq("(a) the park file is valid", ParkSchema.validate(park), [])
	var named := func(change: Callable) -> bool:
		var bad := park.duplicate(true)
		change.call(bad.mooring_rows[0])
		return ParkSchema.validate(bad).any(func(e): return e.id == row.id)
	t.check("(a) a barge with no swing is named", named.call(func(r): _barge(r, "crew").swing_deg = 0.0))
	t.check("(a) a barge that frees one that is not there is named", named.call(func(r): _barge(r, "bell").frees = [{"share": 0.5, "barge": "nobody"}]))
	t.check("(a) a gangway too short to climb is named", named.call(func(r): _barge(r, "ramp").gangway.length_m = 6.0))
	t.check("(a) a bank of one point is named", named.call(func(r): r.bank.points = [[-221, -250]]))
	t.check("(a) a machine no home has is named", named.call(func(r): _barge(r, "crew").breaks = [{"share": 0.5, "piece": "camp_nobody"}]))
	_ran.append("_rows")


func _rates() -> void:
	var first := []
	var ends := {}
	for hz: int in RATES:
		for i in row.barges.size():
			var yard := _fresh()
			yard.release(i)
			var took := _settle(yard, hz)
			var id := String(yard.swing.barges[i].id)
			var where := []
			for k in yard.count():
				where.append(yard.transform_of(k).origin)
			if not ends.has(id):
				ends[id] = [where, took]
			var apart := 0.0
			for k in where.size():
				apart = maxf(apart, (where[k] as Vector3).distance_to(ends[id][0][k]))
			t.check("(b) %s ends where it did, at %d Hz" % [id, hz], took > 0.0 and apart < 0.01 and absf(took - float(ends[id][1])) < 0.1,
				"%.2f s, %.3f m apart" % [took, apart])
			if id == "bell":
				var lit := yard.swing.index_of("lit")
				t.check("(b) and the bell frees the lit barge at %d Hz" % hz, yard.loose(lit) and yard.done(lit))
			yard.free()
	_ran.append("_rates")


# A ball off the first trough, through the yard. It throws its line at `hook` when it is `at_z` south, or never.
func _drive(speed: float, lane: float, hook: String, at_z: float) -> Dictionary:
	var chute := FlumeChute.new()
	root.add_child(chute)
	chute.setup(park.chute_rows[0], ground, null, Callable())
	var yard := _fresh()
	var line = chute.trough.line
	var from: float = line.total - 60.0
	var start: Vector3 = line.at(from) + line.side(from) * lane + Vector3.UP * 1.6
	var ball := _ball(start, line.tangent(from) * speed)
	var target: int = yard.swing.index_of(hook) if hook != "" else -1
	var out := {"given": -1.0, "speeds": [], "inside": -1.0, "loose": [], "at_hook": 0.0, "slowest": INF, "fastest": 0.0}
	var hz := Engine.physics_ticks_per_second
	var left := -1
	var thrown := -1
	for tick in 24 * hz:
		await physics_frame
		var p: Vector3 = ball.shown_position()
		var push := yard.step(1.0 / hz, p, ball.state.velocity, ball.kit)
		if push != Vector3.ZERO:
			ball.add_external_accel(push)
		if left < 0:
			if line.locate(p).x >= line.total - 0.6:
				left = tick
			continue
		if thrown < 0 and p.z >= at_z:
			thrown = tick
			if target >= 0:
				var handle: Node3D = yard.handle_of(target)
				Augments.attach(ball.kit, p, handle.anchor_point(p), Vector3.UP, handle)
				out.at_hook = ball.state.velocity.length()
		if ball.kit.hooked:
			out.slowest = minf(out.slowest, ball.state.velocity.length())
			out.fastest = maxf(out.fastest, ball.state.velocity.length())
		if thrown >= 0:
			if tick - thrown <= 2 * hz:
				out.speeds.append(ball.state.velocity.length())
			if target >= 0 and out.given < 0.0 and yard.loose(target):
				out.given = float(tick - thrown) / hz
		var at: Vector3 = big.line.locate(p)
		if out.inside < 0.0 and at.x >= INSIDE_D and absf(at.y) < big.half_width(at.x) and at.z < 9.0:
			out.inside = float(tick - left) / hz
		if out.inside >= 0.0 and (thrown < 0 or tick - thrown > 2 * hz):
			break
	for i in yard.count():
		if yard.loose(i):
			out.loose.append(yard.swing.barges[i].id)
	ball.free()
	yard.free()
	chute.free()
	return out


func _hooked() -> void:
	for target: Array in [["crew", -268.0], ["lit", -256.0]]:
		for speed: float in SPEEDS:
			var plain := await _drive(speed, 0.0, "", target[1])
			var hooked := await _drive(speed, 0.0, target[0], target[1])
			var label := "%s from %d" % [target[0], speed]
			t.check("(c) the pin gives within 0.4 s: %s" % label, hooked.given > 0.0 and hooked.given <= 0.4, "%.2f s" % hooked.given)
			var worst := 1.0
			var to_pin := int(ceil(float(hooked.given) * Engine.physics_ticks_per_second)) + 2
			for i in mini(to_pin, mini(plain.speeds.size(), hooked.speeds.size())):
				worst = minf(worst, hooked.speeds[i] / maxf(plain.speeds[i], 0.1))
			t.check("(c) and takes no more than 5 percent: %s" % label, worst >= 0.95, "%.1f%% of an unhooked ball's" % (worst * 100.0))
			t.check("(c) the swing never stalls it: %s" % label, hooked.slowest >= hooked.at_hook * 0.9 and hooked.fastest <= Augments.SWING_TOW_MPS + 2.0,
				"%.1f at the hook, %.1f to %.1f after" % [hooked.at_hook, hooked.slowest, hooked.fastest])
	_ran.append("_hooked")


func _rammed() -> void:
	var hz := Engine.physics_ticks_per_second
	var yard := _fresh()
	var i := yard.swing.index_of("crew")
	var rope := yard.swing.rope(i, 0.0, false)
	var mid := rope[0].lerp(rope[1], 0.3)
	var across := Vector3(rope[1].z - rope[0].z, 0.0, rope[0].x - rope[1].x).normalized()
	var from := mid + across * 8.0
	from.y = float(ground.call(from.x, from.z)) + Tuning.RADIUS + 0.2
	var ball := _ball(from, -across * 16.0)
	for tick in 2 * hz:
		await physics_frame
		yard.step(1.0 / hz, ball.shown_position(), ball.state.velocity, ball.kit)
		if yard.loose(i):
			break
	t.check("(d) a ball rammed into the taut rope frees the barge", yard.loose(i))
	ball.free()
	yard.free()
	_ran.append("_rammed")


func _untouched() -> void:
	for speed: float in SPEEDS:
		for lane: float in LANES:
			var run := await _drive(speed, lane, "", -262.0)
			var label := "from %d on lane %d" % [speed, lane]
			t.check("(e) an unsteered ball is in the big trough, %s" % label, run.inside > 0.0 and run.inside <= INSIDE_S, "%.1f s" % run.inside)
			t.check("(e) and moves nothing, %s" % label, run.loose.is_empty(), str(run.loose))
	_ran.append("_untouched")


# A still ball where each barge sweeps past, on its own patch of floor.
func _parked() -> void:
	var hz := Engine.physics_ticks_per_second
	for i in row.barges.size():
		var yard := _fresh()
		var barge := yard.swing.barges[i]
		var half := yard.swing.pose(i, barge.swing * 0.5).origin
		var spot_turn := barge.swing if yard.swing.distance(i, half, 0.0) < 2.0 else barge.swing * 0.5
		var centre := yard.swing.pose(i, spot_turn).origin
		var spot := Vector3(centre.x, float(ground.call(centre.x, centre.z)) + Tuning.RADIUS + 0.05, centre.z)
		var ball := _ball(spot, Vector3.ZERO)
		for tick in 5:
			await physics_frame
		yard.release(i)
		var nearest := INF
		for tick in 8 * hz:
			await physics_frame
			var p: Vector3 = ball.shown_position()
			var push := yard.step(1.0 / hz, p, ball.state.velocity, ball.kit)
			if push != Vector3.ZERO:
				ball.add_external_accel(push)
			for k in yard.count():
				if yard.loose(k):
					nearest = minf(nearest, yard.swing.distance(k, p, yard.turn_of(k)))
			if yard.done(i):
				break
		# Wherever it has been pushed, take it away: the barge must then finish.
		ball.free()
		_settle(yard, hz)
		t.check("(f) %s never touches a parked ball" % barge.id, nearest >= Tuning.RADIUS - 0.05, "%.2f m at nearest" % nearest)
		t.check("(f) and ends where it stays", yard.done(i))
		yard.free()
	_ran.append("_parked")


func _down() -> void:
	var hz := 90
	var yard: MooringYard = _fresh(null, Forgetful if T.plant_active("--plant-twice") else MooringYard)
	var lit := yard.swing.index_of("lit")
	yard.release(lit)
	_settle(yard, hz)
	var lies := yard.transform_of(lit).origin
	yard.release(yard.swing.index_of("bell"))
	var strayed := 0.0
	for tick in 8 * hz:
		yard.step(1.0 / hz, FAR, Vector3.ZERO)
		strayed = maxf(strayed, yard.transform_of(lit).origin.distance_to(lies))
	t.check("(g) the bell let go later leaves the lit barge where it lies", strayed < 0.01 and yard.done(lit), "%.1f m" % strayed)
	yard.free()
	_ran.append("_down")


# A still ball on a short line to barge `i`, somewhere the barge will not run it down.
func _on_rope(yard: MooringYard, i: int, velocity: Vector3) -> PlayerBall:
	var rope := yard.swing.rope(i, 0.0, false)
	var mid := rope[0].lerp(rope[1], 0.5)
	var away := rope[0] - yard.swing.barges[i].home.origin
	var spot := mid + Vector3(away.x, 0.0, away.z).normalized() * 9.0
	spot.y = float(ground.call(spot.x, spot.z)) + Tuning.RADIUS + 0.05
	var ball := _ball(spot, velocity)
	var handle: Node3D = yard.handle_of(i)
	Augments.attach(ball.kit, spot, handle.anchor_point(mid), Vector3.UP, handle)
	return ball


func _swung() -> void:
	var hz := Engine.physics_ticks_per_second
	var yard := _fresh()
	var i := yard.swing.index_of("crew")
	var rope := yard.swing.rope(i, 0.0, false)
	var along := (rope[1] - rope[0]).normalized()
	var ball := _on_rope(yard, i, Vector3(along.x, 0.0, along.z).normalized() * 8.0)
	ball.source = Holding.new()
	var pulled := 0.0
	for tick in hz / 8:
		await physics_frame
		yard.step(1.0 / hz, ball.shown_position(), ball.state.velocity, ball.kit)
		pulled = maxf(pulled, yard.pull_of(i).length())
	t.check("(o) a rope with a ball on it drags its barge over", pulled > 0.5 and not yard.loose(i), "%.2f" % pulled)
	for tick in hz:
		await physics_frame
		yard.step(1.0 / hz, ball.shown_position(), ball.state.velocity, ball.kit)
		if yard.loose(i):
			break
	t.check("(m) the pin gives and the line stays on", yard.loose(i) and ball.kit.hooked)
	var taken: float = ball.kit.rope
	var first: Vector3 = ball.kit.anchor
	var seconds: float = yard.swing.barges[i].seconds
	var off := -1.0
	var shortest := taken
	var strayed := 0.0
	var gap := 0.0
	for tick in int((seconds + 1.0) * hz):
		await physics_frame
		yard.step(1.0 / hz, ball.shown_position(), ball.state.velocity, ball.kit)
		if not ball.kit.hooked:
			off = float(tick) / hz
			break
		shortest = minf(shortest, ball.kit.rope)
		strayed = maxf(strayed, ball.kit.anchor.distance_to(first))
		gap = maxf(gap, ball.kit.anchor.distance_to(yard.swing.rope(i, yard.turn_of(i), false)[1]))
	t.check("(m) on the barge's loose end, which carries it off", strayed > 10.0 and gap < 1.0, "%.1f m, %.2f m from the eye" % [strayed, gap])
	t.check("(m) a held button winds nothing in", shortest > taken - 0.1, "%.1f of %.1f m" % [shortest, taken])
	t.check("(m) and it comes off before the swing is over", off >= 0.0 and off > seconds * 0.5 and off < seconds, "%.2f of %.2f s" % [off, seconds])
	ball.free()
	yard.free()
	_ran.append("_swung")


func _tapped() -> void:
	var hz := Engine.physics_ticks_per_second
	var yard := _fresh()
	var i := yard.swing.index_of("crew")
	var rope := yard.swing.rope(i, 0.0, false)
	var along := (rope[1] - rope[0]).normalized()
	var ball := _on_rope(yard, i, Vector3(along.x, 0.0, along.z).normalized() * 8.0)
	await physics_frame
	yard.step(1.0 / hz, ball.shown_position(), ball.state.velocity, ball.kit)
	ball.kit.drop_line()
	for tick in hz / 2:
		await physics_frame
		yard.step(1.0 / hz, ball.shown_position(), ball.state.velocity, ball.kit)
	t.check("(m) a tap on the button draws the pin", yard.loose(i))
	ball.free()
	yard.free()
	_ran.append("_tapped")


func _beckoned() -> void:
	var tuning := Tuning.new()
	var yard := _fresh()
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var i := yard.swing.index_of("bell")
	var rope := yard.swing.rope(i, 0.0, false)
	var mid := rope[0].lerp(rope[1], 0.5)
	var across := Vector3(rope[1].z - rope[0].z, 0.0, rope[0].x - rope[1].x).normalized()
	var p := mid + across * 20.0
	p.y = float(ground.call(p.x, p.z)) + Tuning.RADIUS + 0.1
	var ball := _ball(p, Vector3.ZERO)
	var from := p + across * 8.0 + Vector3.UP * 4.0
	var at_it := from.direction_to(mid)
	var taken := func(off_deg: float) -> bool:
		var forward := at_it.rotated(Vector3.UP, deg_to_rad(off_deg))
		return Harpoon.target(ball.kit, tuning, space, [], from, forward, p, self).get("body") == yard.handle_of(i)
	t.check("(n) a press takes a rope near the middle of the view", taken.call(20.0) and taken.call(-20.0))
	t.check("(n) but not one far off it", not taken.call(60.0) and not taken.call(-60.0))
	yard.release(i)
	await physics_frame
	await physics_frame
	t.check("(n) nor one already let go", not taken.call(0.0) and not taken.call(20.0))
	ball.free()
	yard.free()
	_ran.append("_beckoned")


func _machine_and_room() -> void:
	var ctx := Ctx.new()
	root.add_child(ctx.root)
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build({"destructible_rows": []}, {"no_visuals": true})
	ctx.destructibles = pieces
	var post := []
	for home in park.home_rows:
		if home.id == "weir_hookers":
			post = home.post.at
	var at := Vector3(float(post[0]), float(ground.call(post[0], post[1])), float(post[1]))
	var size := EnemyCampBodies.size_for("hooker")
	pieces.add_piece({"id": "camp_weir_hookers", "tier": 2, "at": at + Vector3.UP * size.y * 0.5, "size": size, "hp": 70.0, "break_by": "slam"})
	var yard := _fresh(ctx)
	var crew := yard.swing.index_of("crew")
	var lit := yard.swing.index_of("lit")
	t.check("(h) the crew's barge comes to rest over the capstan", yard.swing.distance(crew, at + Vector3.UP * 2.0, yard.swing.barges[crew].swing) < 0.1)
	yard.release(crew)
	yard.release(lit)
	_settle(yard, 90)
	t.eq("(h) and breaks it on the way", pieces.state_of("camp_weir_hookers"), "shattered")
	var boxes: Array = _barge(row, "lit").rewards
	t.check("(h) the lit barge's room has its boxes", boxes.size() > 0 and boxes.all(func(b): return pieces.state_of(String(b.id)) == "intact"))
	var shapes := yard.body_of(lit).get_children()
	t.check("(h) and its hull has given way to a way in", (shapes[0] as CollisionShape3D).disabled and not (shapes[1] as CollisionShape3D).disabled)
	yard.free()
	pieces.free()
	ctx.root.free()
	_ran.append("_machine_and_room")


func _gangway() -> void:
	var hz := Engine.physics_ticks_per_second
	for speed: float in [14.0, 24.0]:
		var yard := _fresh()
		var i := yard.swing.index_of("ramp")
		yard.release(i)
		_settle(yard, hz)
		var planks := yard.body_of(i).get_node("Gangway") as CollisionShape3D
		t.check("(i) the planks are down", not planks.disabled)
		# Down the planks' own line, from short of their foot.
		var lip := yard.body_of(i).global_transform * planks.transform
		var up := Vector3(lip.basis.z.x, 0.0, lip.basis.z.z).normalized()
		var from := lip.origin - up * 12.0
		from.y = float(ground.call(from.x, from.z)) + Tuning.RADIUS + 0.1
		var ball := _ball(from, up * speed)
		var over := false
		var centre := yard.transform_of(i).origin
		for tick in 5 * hz:
			await physics_frame
			var p: Vector3 = ball.shown_position()
			over = over or (p - centre).dot(up) > 6.0 and p.y > centre.y + 2.0
		t.check("(i) a ball at %d gets up and over" % speed, over)
		ball.free()
		yard.free()
	_ran.append("_gangway")


func _again() -> void:
	var yard := _fresh()
	for i in yard.count():
		yard.release(i)
	_settle(yard, 90)
	yard.free()
	var again := _fresh()
	var hung := true
	for i in again.count():
		hung = hung and not again.loose(i) and again.turn_of(i) == 0.0 and (again.handle_of(i) as CollisionObject3D).collision_layer != 0
	t.check("(j) built again, every barge hangs", hung)
	again.free()
	_ran.append("_again")


func _stage() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	var waited := 0
	while waited < 3000 and not (game.ctx.terrain.rows_ready(2) and game.ctx.terrain.is_ready(2) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 30:
		await physics_frame
	var yards: Array = game.world.mooring_yards
	if t.check("(k) the real stage builds the yard", yards.size() == 1, "%d yards" % yards.size()):
		var yard = yards[0]
		t.eq("(k) with all its barges", yard.count(), row.barges.size())
		var astray := []
		for i in yard.count():
			var at: Vector3 = yard.transform_of(i).origin
			if absf(at.y - 3.6 - float(ground.call(at.x, at.z))) > 1.0:
				astray.append("%s at %.1f" % [yard.swing.barges[i].id, at.y])
		t.check("(k) on the stage's ground", astray.is_empty(), str(astray))
	if yards.size() == 1:
		_aimable(yards[0])
	var pieces = game.ctx.destructibles
	for id in ["camp_weir_hookers", "winding_store_1", "winding_store_2", "winding_store_3", "winding_store_4"]:
		t.check("(k) %s stands to be broken" % id, pieces.has_piece(id))
	game.free()
	_ran.append("_stage")


# The player's own aim finds each rope, from where the flight passes it and a camera's height above.
func _aimable(yard: MooringYard) -> void:
	var tuning := Tuning.new()
	var reach := tuning.f("rope_range")
	var space := root.world_3d.direct_space_state
	var mask := Augments.WORLD_MASK | Augments.ENEMY_MASK | Augments.STAKE_MASK
	for i in yard.count():
		var id := String(yard.swing.barges[i].id)
		var rope := yard.swing.rope(i, 0.0, false)
		var mid := rope[0].lerp(rope[1], 0.5)
		var across := Vector3(rope[1].z - rope[0].z, 0.0, rope[0].x - rope[1].x).normalized()
		var found := false
		for side: float in [1.0, -1.0]:
			var ball := mid + across * side * minf(18.0, reach * 0.6) + Vector3.UP * 0.5
			var from := ball + across * side * 8.0 + Vector3.UP * 4.0
			var aim := Augments.grapple_target(space, from, from.direction_to(mid), ball, reach, 0.0, mask, false)
			found = found or aim.get("body") == yard.handle_of(i)
			if aim.get("body") != yard.handle_of(i):
				var q := PhysicsRayQueryParameters3D.create(from, from + from.direction_to(mid) * 80.0, mask | Augments.GRAPPLE_HANDLE_MASK)
				var hit := space.intersect_ray(q)
				var c: Node = hit.get("collider")
				print("  in the way of ", id, ": ", c.get_path() if c != null else null, " at ", hit.get("position"), " ", c.get_parent().get_meta_list() if c != null else [])
		t.check("(k) the player's aim finds the %s barge's rope" % id, found, "reach %.0f m" % reach)


# A headless stage hands the set pieces no materials, so what they draw is built here with stand-ins.
func _drawn() -> void:
	var view := MooringView.new()
	view.dress = func(_slot: String) -> Material: return StandardMaterial3D.new()
	var yard := _fresh(null, MooringYard, view)
	var ropes := view.find_child("Ropes", true, false) as MultiMeshInstance3D
	t.check("(l) the ropes are strung", ropes != null and ropes.multimesh.instance_count >= yard.count() * 2)
	t.check("(l) the bank is planked", view.find_child("BankPlanks", true, false) != null)
	t.check("(l) every rope that can be hooked wears its ring",
		view.find_children("HookRing_*", "MeshInstance3D", true, false).size() == yard.count())
	for i in yard.count():
		yard.release(i)
	_settle(yard, 90)
	t.check("(l) the gangway's planks are drawn", view.find_children("Planks*", "MeshInstance3D", true, false).size() >= 2)
	yard.free()
	_ran.append("_drawn")
