extends SceneTree

const Hand := preload("res://src/combat/warden.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const Habits := preload("res://src/combat/habits.gd")
const Schema := preload("res://src/world/park/park_schema.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const CrackLight := preload("res://src/presentation/crack_light.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")

# Metres per second of a ball that is ridden fast through a ring.
const RIDE_SPEED := 30.0

var t := T.new("perch_relay_test")


class Roller extends Node3D:
	var at := Vector3.INF
	var travel := Vector3.ZERO

	func planar_velocity() -> Vector3:
		return travel

	func shown_position() -> Vector3:
		return at


# Works that stand still: the crack's own light never climbs by itself.
class Still:
	func going() -> bool:
		return false


class Works:
	var work_tick := Still.new()


# The great spire, in the pieces the last hit needs. Its crack is 314 m high and has its light.
class Rows extends Node3D:
	var landmark := Node3D.new()

	func _init() -> void:
		for part in ["foot", "left", "right", "crack", "detail2"]:
			var piece := _crack() if part == "crack" else Node3D.new()
			piece.name = "landmark_spire_" + part
			landmark.add_child(piece)
			piece.owner = landmark
		add_child(landmark)

	static func _crack() -> MeshInstance3D:
		var piece := MeshInstance3D.new()
		var tall := BoxMesh.new()
		tall.size = Vector3(3, 314, 3)
		tall.subdivide_height = 80
		piece.mesh = ArrayMesh.new()
		var arrays := tall.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i].y += 157.0
		arrays[Mesh.ARRAY_VERTEX] = points
		piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var light := CrackLight.new()
		light.name = "CrackLight"
		light.material.shader = CrackLight.Glass
		piece.set_surface_override_material(0, light.material)
		piece.add_child(light)
		light.start(Works.new())
		return piece

	func part(id: String) -> Node3D:
		return landmark.get_node("landmark_spire_" + id)


# Notes the tricks a fight reports. Nobody hears its events, and the player has no habit yet.
class Fleet:
	var found := []
	var ctx = null
	var habits := Habits.new()
	var _events := preload("res://src/core/game_events.gd").new()

	func events():
		return _events

	func discover(id: String, _at: Vector3) -> void:
		found.append(id)


# Combat receives a height sampler. Only the relay has the stage map.
class Ground:
	func height(_x, _z) -> float:
		return 128.0


class Bowl extends Ground:
	var beacon := Vector2(0, 470)
	var gate_slots: Array[Dictionary] = [{"at": Vector2(0, 574)}]

	func map():
		return self


# The run's flow holds the beacon that stands there. The map's `beacon` is only its place.
class Flow:
	var warden
	var beacon := Node3D.new()

	func stage() -> int:
		return 6

	func in_stage() -> bool:
		return true


class Summit extends Bowl:
	var events := preload("res://src/core/game_events.gd").new()
	var ctx = self
	var flow := Flow.new()
	var run = self
	var terrain = self
	var contraptions := {}
	var destructibles = null
	var player
	var loose := false

	func stage() -> int:
		return 6

	func in_stage() -> bool:
		return true

	func alive() -> bool:
		return true

	func park_rows(_stage):
		return null

	func warden_chunk_loose() -> bool:
		return loose


# Paint near the chase camera goes away: by its distance fade, or by a shader that discards what chase_cut() names.
func _clears_near_view(paint: Material) -> bool:
	if paint is ShaderMaterial:
		var notes := RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
		var cut := RegEx.create_from_string("if\\s*\\([^;{}]*(?<![!\\w])chase_cut\\s*\\([^;{}]*\\)\\s*\\{?\\s*discard\\s*;")
		return paint.shader != null and cut.search(notes.sub(paint.shader.code, "", true)) != null
	return paint is BaseMaterial3D and paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER \
			and paint.distance_fade_min_distance >= 5.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var spec: Dictionary = park.landmark.warden.duplicate(true)
	t.check("Crown uses the relay", spec.get("strike_relay", false))
	var normal := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_meters(spec, hz)
		await _fight(spec, hz)
		_glass(hz)
		_calls(spec, hz)
		_waits(spec, hz)
		_fair(spec, hz)
		_drains(spec, hz)
		_rings(spec, hz)
	Engine.physics_ticks_per_second = normal
	park.landmark.warden.path.pop_back()
	t.check("refuse a missing perch", str(Schema.validate(park)).contains("three perches"))
	quit(t.verdict())


func _meters(row: Dictionary, hz: int) -> void:
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	for broken in [false, true]:
		var world := Summit.new()
		var arena := Node3D.new()
		root.add_child(arena)
		var roller := Roller.new()
		arena.add_child(roller)
		roller.at = Vector3(0, 129, 400)
		var hand := Hand.new()
		arena.add_child(hand)
		hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
		world.flow.warden = hand
		arena.add_child(world.flow.beacon)
		world.player = roller
		world.loose = broken
		arena.add_child(world.events)
		var field := preload("res://src/world/events/strike_field.gd").new()
		arena.add_child(field)
		field.setup(world, [])
		field.carry.take()
		world.events.warden_engaged.emit(6)
		var left := 3 if broken else 4
		t.check("meters cost one chunk only when broken %d" % hz, hand.chunks_left() == left
			and hand.hp == left * 350.0 and field.carry.seconds_left() == 9.0)
		var crew := Node3D.new()
		arena.add_child(crew)
		for blow in 8:
			world.events.enemy_struck.emit(crew, "ram", 30)
			field._physics_process(1.0 / hz)
		t.check("a crew in the way never takes the bolt %d" % hz, field.carry.seconds_left() > 8.8, str(field.carry.seconds_left()))
		world.events.enemy_struck.emit(hand, "ram", 30)
		hand.mount_driver.mount_offset(hand, 30.0)
		field._physics_process(1.0 / hz)
		t.check("direct contact delivers once %d" % hz, hand.chunks_left() == left - 1
			and field.carry.seconds_left() == 0.0)
		arena.free()


func _fight(row: Dictionary, hz: int) -> void:
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	var bowl := Bowl.new()
	var hand := Hand.new()
	var arena := Node3D.new()
	root.add_child(arena)
	arena.add_child(hand)
	var roller := Roller.new()
	arena.add_child(roller)
	hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
	hand.set_physics_process(false)
	hand.set_process(false)
	t.check("the Warden asks for the lane without the park's beacon", hand.get_meta("hides_beacon", false))
	var mind = hand.mount_driver
	var relay := Relay.new()
	root.add_child(relay)
	var carry := Strike.new()
	var dt := 1.0 / hz
	var a := _foot(spec, 0)
	var b := _foot(spec, 1)
	# The times below are those of a hand that lies as long as ever. After each fall this one lies longer by so much.
	var late := 0.0
	mind.mount_offset(hand, 30.0)
	t.check("wait for arrival", mind.phase == "perched" and mind.perch_clock == 0.0)
	var rows := Rows.new()
	arena.add_child(rows)
	rows.landmark.position = Vector3(0, 128, 470)
	relay.start(hand, carry, bowl, rows)
	t.check("the bolt shows the hit: no word or number over it", hand.has_meta(preload("res://src/boss/boss_rules.gd").QUIET_HITS))
	t.check("the climbed spire stands whole at the start", rows.landmark.is_visible_in_tree() and rows.landmark.scale == Vector3.ONE and rows.part("foot").visible)
	t.check("its 15 m foot leaves every way between two posts free", [[0, 1], [1, 2], [2, 0]].all(func(way):
		var from := _foot(spec, way[0])
		var to := _foot(spec, way[1])
		return Geometry3D.get_closest_point_to_segment(Vector3(0, 128, 470), from, to).distance_to(Vector3(0, 128, 470)) > 15.0 + 5.0))
	var stone := relay.find_children("Spire", "MeshInstance3D", true, false)
	t.check("the lane's stone waits unseen", stone.size() == 4 and stone.all(func(piece): return not piece.is_visible_in_tree()))
	roller.at = Vector3(0, 129, 400)
	roller.travel = Vector3.RIGHT * 20.0
	t.check("teaching mark stays put", mind.aim(hand) == Vector3(0, 0, 400))
	var opening_rest := hand.pulse_rest()
	t.check("no crossing early", not mind.crossing(hand).is_finite())
	_mark(hand, roller, bowl, arena, hz)
	for tick in range(1, int(2.5 * hz)):
		mind.mount_offset(hand, 30.0 + tick * dt)
	t.check("no early strike", not relay.source.is_finite())
	mind.mount_offset(hand, 32.5)
	t.check("the first hop leaves the bolt soon %d" % hz, relay.source == a and relay.destination == b)
	var lamps := relay.find_children("Lamp", "MeshInstance3D", true, false)
	var signals := relay.find_children("Bulbs", "MeshInstance3D", true, false)
	var trail := relay.find_children("*", "MeshInstance3D", true, false).filter(func(piece): return piece.mesh is BoxMesh)
	var receiving := signals.filter(func(piece): return piece.is_visible_in_tree())
	t.check("light only the receiving post", lamps.size() == 3 and lamps[1].material_override.albedo_color == relay.Rig.ION \
			and lamps[0].material_override.albedo_color != relay.Rig.ION and receiving.size() == 4)
	for tick in 2 * hz - 1:
		relay.step(dt, a + Vector3.RIGHT * 20)
	t.check("lightning spans the hop for two seconds", trail.size() == relay.Rig.SPANS and trail.all(func(link): return link.visible))
	relay.step(dt, a + Vector3.RIGHT * 20)
	t.check("the old arc clears", trail.all(func(link): return not link.visible))
	hand.apply_posture_hit({"gain": 1000.0})
	t.check("ordinary hit scratches", hand.posture() > 0 and not hand.staggered())
	relay.step(dt, a + Vector3.RIGHT * 14.1)
	t.check("outside pickup", carry.seconds_left() == 0.0)
	relay.step(dt, a + Vector3.RIGHT * 14.0)
	t.check("take at foot", carry.seconds_left() == 9.0)
	mind.mount_offset(hand, 42.0)
	relay.step(dt, b + Vector3.UP * 24)
	relay.step(dt, b + Vector3.LEFT * 14.1)
	t.check("no delivery above or beyond ring", hand.chunks_left() == 4)
	var fleet := Fleet.new()
	hand.fleet = fleet
	relay.step(dt, b + Vector3.LEFT * 14.0)
	hand.fleet = null
	fleet.events().free()
	t.check("the trick is found once, with the delivery %d" % hz, fleet.found == ["bolt_home"], str(fleet.found))
	t.check("the delivery tears the hand off its post", mind.phase == "knocked" and carry.seconds_left() == 0)
	var pulled: Vector3 = hand.home + mind.mount_offset(hand, 43.0)
	var ahead := pulled - (b + Vector3.LEFT * 14.0)
	t.check("it comes down ahead of the ball, beside its line and clear of the spire", ahead.x > 20.0 and absf(ahead.z) > hand.RADIUS + 1.0
			and pulled.y < 128.0 + 3.0 and Vector2(pulled.x, pulled.z - 470.0).length() > 15.0 + hand.RADIUS, str(ahead))
	relay.step(dt, b)
	t.check("perched spend loses one", hand.hp == 1050 and hand.chunks_left() == 3)
	mind.mount_offset(hand, 43.6)
	t.check("it lies in sight before it climbs", mind.phase == "climb" and is_equal_approx((hand.home + mind.mount_offset(hand, 43.6)).y, pulled.y))
	late += mind.lie_s - mind.LIE_SECONDS
	print("LATER by %.2f s in all" % late)
	mind.mount_offset(hand, late + 45.8)
	t.check("and climbs back to the post it was torn from", mind.phase == "perched" and mind.perch == 1)
	roller.at = Vector3(0, 129, 400)
	for i in 2:
		mind.on_charge(hand, mind.MARK_S)
		mind.on_pulse(hand, false)
	t.check("two fully warned shots fit the perch", hand.pulse_rest() >= 1.0 and hand.pulse_rest() < opening_rest \
			and 2 * mind.MARK_S + hand.pulse_rest() + mind.FLIGHT_SECONDS < 8)
	t.check("lead at speed, a fifth short", mind.aim(hand).is_equal_approx(Vector3(mind.MARK_S * 20 * 0.8, 0, 400)))
	var pace: Vector3 = roller.travel
	roller.travel = Vector3.RIGHT * 40
	t.check("a fast ball is never led more than 8.1 m short", mind.aim(hand).is_equal_approx(Vector3(mind.MARK_S * 40 - 8.1, 0, 400)), str(mind.aim(hand)))
	roller.travel = pace
	roller.at = Vector3(120, 129, 470)
	t.check("stay inside rim", mind.aim(hand).x + mind.MARK_M <= 135)
	roller.travel = Vector3.ZERO
	for foot in [a, b]:
		roller.at = foot
		t.check("no strike on a foot", (mind.aim(hand) - Vector3(foot.x, 0, foot.z)).length() > 14 + mind.MARK_M)
	mind.mount_offset(hand, late + 48.4)
	t.check("first chunk reverses the next hop", relay.destination == a)
	relay.step(dt, b)
	mind.mount_offset(hand, late + 49.9)
	relay.step(dt, relay.destination)
	t.check("airborne delivery falls first", mind.phase == "knocked" and hand.hp == 1050)
	var crash: Vector3 = mind.mount_offset(hand, late + 50.9)
	relay.step(dt, a)
	t.check("floor impact removes second", crash.y < -20 and hand.hp == 700 and mind.phase == "climb")
	late += mind.lie_s - mind.LIE_SECONDS
	print("LATER by %.2f s in all" % late)
	t.check("the torn glass glows when the spire splits", _glow() == 1.0)
	t.check("the crack ends where the foot has gone", rows.part("crack").mesh.get_aabb().position.y == relay.FOOT_HIGH_M
			and rows.part("crack").get_active_material(0) == rows.part("crack").get_node("CrackLight").material)
	mind.mount_offset(hand, late + 53.7)
	mind.mount_offset(hand, late + 56.3)
	t.check("roll split instead of climbing", relay.source == Vector3(0, 128, 470))
	for side in [-1, 1]:
		var flank := Vector3(side * 17.1, 129, 470 + side)
		relay.step(dt, flank)
		var corner := relay.guide(flank)
		t.check("clear stone before crossing", corner.x * side > 17 and absf(corner.z - 470) > 9)
		var outside := Vector3(side * 22, 129, 470 + side * 15)
		relay.step(dt, outside)
		var mouth := relay.guide(outside)
		t.check("lead to open end", mouth.x == 0 and (mouth.z - 470) * side > 9)
		relay.step(dt, mouth)
		t.check("turn in once clear", relay.guide(mouth) == relay.source)
	relay.step(dt, relay.source)
	t.check("gap gives a charge", carry.seconds_left() == 9.0)
	var faces := stone.filter(func(piece): return piece.is_visible_in_tree())
	# Overhead the feet spread and meet. As high as a ball gets in there, every point of them is beside the lane.
	var nearest := func(low: float, high: float) -> float:
		var beside := INF
		for piece: MeshInstance3D in faces:
			for i in piece.mesh.get_surface_count():
				for point: Vector3 in piece.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var at: Vector3 = piece.global_transform * point
					if at.y >= 128.0 + low and at.y <= 128.0 + high:
						beside = minf(beside, absf(at.x))
		return beside
	t.check("two faces open clear of the gap", faces.size() == 2 and nearest.call(-2.0, 10.0) >= relay.GAP - 0.001, "%.2f" % nearest.call(-2.0, 10.0))
	t.check("and carry the spire over it", nearest.call(34.0, 40.0) < 1.0, "%.2f" % nearest.call(34.0, 40.0))
	t.check("only the foot gives way, the spire above it stays", not rows.part("foot").visible and not rows.part("detail2").visible and rows.part("left").is_visible_in_tree()
			and rows.part("right").is_visible_in_tree())
	var hub := Vector3(0, 0, 470)
	roller.at = relay.source
	t.check("no strike in gap", mind.aim(hand).distance_to(hub) > 8 + mind.MARK_M)
	var post: Vector3 = hand.home + mind.perch_offsets[mind.perch]
	post.y = 0.0
	mind.free_marks = 0
	var cross_at: Vector3 = mind.crossing(hand)
	t.check("cross between safe circles", cross_at.distance_to(hub) > 17 and cross_at.distance_to(post) > 23 \
			and Geometry3D.get_closest_point_to_segment(cross_at, hub, post).distance_to(cross_at) < 0.01)
	carry.spend()
	t.check("a crew spend retires the pickup", not relay.target().is_finite())
	relay.step(dt, relay.source)
	mind.mount_offset(hand, late + 60.3)
	mind.mount_offset(hand, late + 64.3)
	t.check("the next hop restores the pickup", relay.target() == relay.source)
	relay.step(dt, relay.source)
	var safe := true
	var pieces := relay.find_children("*", "MeshInstance3D", true, false)
	var counts := {}
	for piece: MeshInstance3D in pieces:
		counts[piece.name] = counts.get(piece.name, 0) + 1
		safe = safe and piece.mesh.get_surface_count() > 0
		for i in piece.mesh.get_surface_count():
			safe = safe and _clears_near_view(piece.get_active_material(i))
	t.check("three copper cages and lamps", counts.get(&"Cage") == 3 and counts.get(&"Lamp") == 3)
	t.check("four arrows per bolt place and two at the gap", counts.get(&"Bulbs") == 18 and counts.get(&"Frame") == 18)
	t.check("two stone halves and the two halves of the road", counts.get(&"Spire") == 4 and counts.get(&"Detail") == 4)
	t.check("rings and spire clear the near view", safe and pieces.size() >= 5)
	for body in ["", "// if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }", "bool near = chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy);"]:
		var bare := ShaderMaterial.new()
		bare.shader = Shader.new()
		bare.shader.code = "shader_type spatial;\n#include \"res://assets/shaders/chase_clearance.gdshaderinc\"\nvoid fragment() {\n%s\n}\n" % body
		t.check("planted: a shader that never cuts does not clear the near view", not _clears_near_view(bare))
	var hits := []
	hand.hit_player.connect(func(_amount, shove): hits.append([shove, hand.big_scale]))
	var lost := 0
	for tick in hz * 10:
		if carry.tick_fuse(dt):
			lost += 1
			relay.expire()
	t.check("a lost bolt costs time, no health, also after the first hit", lost == 1 and hand.chunks_left() < 4 and hits.is_empty() and carry.live(),
			"%d lost, %d pieces, %s" % [lost, hand.chunks_left(), hits])
	mind.mount_offset(hand, late + 68.3)
	mind.mount_offset(hand, late + 72.3)
	relay.step(dt, relay.source)
	mind.mount_offset(hand, late + 76.3)
	relay.step(dt, relay.destination)
	mind.mount_offset(hand, late + 77.3)
	relay.step(dt, b)
	t.check("one chunk is left for the finish", hand.chunks_left() == 1)
	late += mind.lie_s - mind.LIE_SECONDS
	print("LATER by %.2f s in all" % late)
	mind.mount_offset(hand, late + 80.1)
	mind.mount_offset(hand, late + 82.7)
	t.check("the last bolt lies before the spire, on the line to the gates", relay.source == Vector3(0, 128, 400) and relay.destination == Vector3(0, 128, 470))
	t.check("the way leads straight to it and straight on", hand.where_now() != null and relay.guide(Vector3(20, 129, 380)) == relay.source)
	relay.step(dt, relay.source)
	t.check("with the bolt the spire's lane is the goal", relay.guide(relay.source) == relay.destination)
	mind.mount_offset(hand, late + 85.0)
	mind.mount_offset(hand, late + 86.0)
	t.check("the hand makes its last stand on the spire", mind.last_stand() and mind.phase == "perched" and not mind.crossing(hand).is_finite())
	mind.mount_offset(hand, late + 95.0)
	mind.mount_offset(hand, late + 96.0)
	t.check("and never hops on from there", mind.last_stand() and mind.phase == "perched")
	relay.step(dt, relay.destination + Vector3(relay.GAP + 1.0, 1, -10))
	t.check("beside the lane nothing happens", hand.chunks_left() == 1 and carry.seconds_left() > 0.0)
	roller.at = relay.destination - Vector3.BACK * relay.LANE_M
	roller.travel = Vector3.BACK * 20
	# The park's own post, built as the game builds it.
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var foot := _foot(spec, 2)
	var way_out: Dictionary = park.park_rows.filter(func(row): return row.id.begins_with("perch_spire_") and Vector2(row.at[0], row.at[1]) == Vector2(foot.x, foot.z)).front()
	var stump := Recipes.place_row(way_out, rows, func(_x: float, _z: float) -> float: return foot.y)
	var solids := _solids(stump)
	t.check("(premise) the post in the way out is solid", solids > 0 and stump.global_position.is_equal_approx(foot), "%d at %s" % [solids, stump.global_position])
	await _approach(roller.at, hand, relay, arena, hz, stump, late + 96.0)
	var solid := relay.find_children("*", "StaticBody3D", true, false).filter(func(piece): return piece.collision_layer == 1)
	var road := solid.filter(func(piece): return piece.basis.y.z > 0.5)
	t.eq("both legs of the broken spire stop a ball again", solid.size() - road.size(), 2)
	var open := road.size() == 2 and stump.basis.y.z > 0.99
	t.check("both halves of the spire lean away from the lane", rows.part("left").basis.y.x < -0.15 and rows.part("right").basis.y.x > 0.15)
	for half: StaticBody3D in road:
		var toe := half.to_global(Vector3(0, -20, -7.5)) - roller.at
		open = open and half.collision_layer == 1 and toe.z > 15 and toe.z < 60 and absf(toe.x) < 4.1 \
				and toe.y < 0 and toe.y > -1.0 and half.basis.y.z > 0.9 and half.basis.y.y > 0.2
	t.check("road opens ahead of winner", open)
	t.check("unseal clears the storm", not relay.active and carry.seconds_left() == 0)
	relay.restore()
	t.check("restore clears road and returns post", rows.part("foot").visible and rows.part("crack").visible
			and rows.part("left").transform == Transform3D.IDENTITY and stump.basis.is_equal_approx(Basis.IDENTITY))
	t.check("restore cools the glass and gives the whole crack back", _glow() == 0.0 and rows.part("crack").mesh.get_aabb().position.y == 0.0
			and rows.part("crack").get_active_material(0) == rows.part("crack").get_node("CrackLight").material)
	await physics_frame
	t.eq("restore makes the post solid again", _solids(stump), solids)
	relay.free()
	arena.free()


static func _solids(post: Node3D) -> int:
	return Recipes.collider_shapes(post).filter(func(solid): return not solid.disabled and solid.body.collision_layer != 0).size()


static func _glow() -> float:
	return Relay.Rig.VEIN.get_shader_parameter("glow")


# The torn glass cools fast at first and then slowly. The last light climbs the whole crack once and dies there.
func _glass(hz: int) -> void:
	var rows := Rows.new()
	root.add_child(rows)
	var crack: MeshInstance3D = rows.part("crack")
	var mat: ShaderMaterial = crack.get_active_material(0)
	var rig := Relay.Rig.new()
	root.add_child(rig)
	var way: Array[Vector3] = [Vector3.ZERO]
	rig.raise_posts(way, 30.0)
	rig.string_links()
	rig.hold_crack(crack)
	t.check("the glass is cold before the split", _glow() == 0.0 and mat.get_shader_parameter("light") in [null, Vector2.ZERO])
	rig.split()
	var seen: Array[float] = [_glow()]
	for tick in 7 * hz:
		rig.step(1.0 / hz)
		seen.append(_glow())
	var falls := true
	for i in range(1, seen.size()):
		falls = falls and seen[i] <= seen[i - 1]
	t.check("it cools fast to embers and is cold after six seconds %d" % hz, falls and seen[0] == 1.0 and seen[hz] < 0.4 and seen[hz] > 0.3
			and seen[3 * hz] > 0.15 and seen[6 * hz + 1] == 0.0, "%.2f %.2f %.2f" % [seen[hz], seen[3 * hz], seen[6 * hz + 1]])
	for calm in [false, true]:
		FlashGuard.on = calm
		rig.climb(Vector3.UP * 30.0, Vector3.UP * 314.0)
		var climbs := true
		var top := 0.0
		var brightest := 0.0
		for tick in int(1.05 * hz):
			rig.step(1.0 / hz)
			var light: Vector2 = mat.get_shader_parameter("light")
			climbs = climbs and light.x >= top and crack.visible
			top = light.x
			brightest = maxf(brightest, light.y)
		t.check("the last light climbs the whole crack, flash setting %s, %d" % [calm, hz], climbs and top == 1.0
				and (brightest < 0.4 if calm else brightest > 0.9), "%.2f high, %.2f bright" % [top, brightest])
		for tick in hz:
			rig.step(1.0 / hz)
		t.check("and dies there", mat.get_shader_parameter("light").y == 0.0 and _glow() == 0.0 and not crack.visible)
		crack.show()
	FlashGuard.on = false
	rig.free()
	rows.free()


static func _foot(spec: Dictionary, post: int) -> Vector3:
	return Vector3(spec.path[post][0], 128, spec.path[post][2])


# With the bolt on the ball one post calls, at once and faster and faster, and it stays the post until the fuse is out.
# A first miss costs nothing and the same place gives the next bolt.
func _calls(row: Dictionary, hz: int) -> void:
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	var stays := {}
	for held in [true, false]:
		var arena := Node3D.new()
		root.add_child(arena)
		var roller := Roller.new()
		arena.add_child(roller)
		roller.at = Vector3(0, 129, 400)
		var hand := Hand.new()
		arena.add_child(hand)
		hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
		hand.set_physics_process(false)
		hand.set_process(false)
		var hits := []
		hand.hit_player.connect(func(_amount, _shove): hits.append(1))
		var mind = hand.mount_driver
		var relay := Relay.new()
		arena.add_child(relay)
		var carry := Strike.new()
		var dt := 1.0 / hz
		mind.mount_offset(hand, 30.0)
		relay.start(hand, carry, Bowl.new(), null)
		mind.mount_offset(hand, 38.0)
		var arrows := relay.find_children("Bulbs", "MeshInstance3D", true, false).filter(func(piece): return piece.is_visible_in_tree())
		if held:
			t.check("first the bolt's own place is marked", arrows.size() == 4 and relay.target() == _foot(spec, 0) \
					and arrows[0].global_position.distance_to(_foot(spec, 0)) < 20)
		var beats := []
		var clock := [0.0]
		relay.called.connect(func(at: Vector3, _burnt): beats.append([clock[0], at]))
		relay.step(dt, relay.source)
		var post: Vector3 = relay.destination
		var hoops: Array = relay.find_children("*", "MeshInstance3D", true, false).filter(func(piece): return piece.mesh is TorusMesh)
		var lit := func(): return hoops.filter(func(hoop): return hoop.is_visible_in_tree() and hoop.material_override.albedo_color != relay.COLD)
		if held:
			t.check("with the bolt only its post has a ring", hoops.filter(func(hoop): return hoop.is_visible_in_tree()).size() == 1
					and lit.call().size() == 1 and lit.call()[0].global_position.distance_to(post) < 1.0)
			t.check("and the goal line says carry", hand.guard_words == spec.guard_line)
		var same := true
		var tick := 0
		var tops := {}
		while carry.seconds_left() > 0.0:
			tick += 1
			clock[0] = tick * dt
			mind.mount_offset(hand, 38.0 + tick * dt)
			if carry.tick_fuse(dt):
				break
			relay.step(dt, Vector3(0, 129, 400))
			if not held:
				mind.waits = false
			same = same and relay.destination == post
			if held:
				tops[snappedf(relay.get_node("Arrows1").get_child(0).position.y, 1.0)] = true
		stays[held] = same
		if held:
			t.check("the hand waits on its post %d" % hz, mind.phase == "perched" and mind.perch == 1)
			t.check("the post calls at once and faster and faster", beats.size() >= 9 and beats[0][0] <= 2.0 * dt \
					and beats[-1][0] - beats[-2][0] < beats[1][0] - beats[0][0] and beats.all(func(beat): return beat[1] == post), str(beats.size()))
			t.check("its arrows stamp", tops.size() >= 5)
			relay.expire()
			t.check("a lost bolt puts the post's ring out and the line says fetch", hand.guard_words == spec.fetch_line and carry.burnt_out == 1
					and lit.call().size() == 1 and lit.call()[0].global_position.distance_to(relay.source) < 1.0)
			t.check("a miss costs no health and gives a new bolt", hits.is_empty() and carry.live() and relay.target() == relay.source)
		arena.free()
	t.check("the post stays the post while the ball carries", stays[true])
	t.check("planted: a hand that hops on changes the post", not stays[false])


# Every bolt is given exactly inside the ring that is drawn for it. Straight lines at riding speed past each source, a
# little nearer to its middle than the ring reaches and a little further off, from two sides: only the near ones take it.
func _rings(row: Dictionary, hz: int) -> void:
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	for place in ["a post", "the split spire", "the place before the spire"]:
		var arena := Node3D.new()
		root.add_child(arena)
		var roller := Roller.new()
		arena.add_child(roller)
		roller.at = Vector3(0, 129, 400)
		var hand := Hand.new()
		arena.add_child(hand)
		hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
		hand.set_physics_process(false)
		hand.set_process(false)
		var relay := Relay.new()
		arena.add_child(relay)
		var carry := Strike.new()
		var now := [30.0]
		hand.mount_driver.mount_offset(hand, now[0])
		relay.start(hand, carry, Bowl.new(), null)
		for hit in {"a post": 0, "the split spire": 2, "the place before the spire": 3}[place]:
			_next_bolt(hand, relay, now)
			relay.step(1.0 / hz, relay.source)
			hand.mount_driver.mount_offset(hand, now[0] + 0.1)
			relay.step(1.0 / hz, relay.destination)
		_next_bolt(hand, relay, now)
		var source: Vector3 = relay.source
		var wanted: Vector3 = {"a post": _foot(spec, 0), "the split spire": Vector3(0, 128, 470), "the place before the spire": Vector3(0, 128, 400)}[place]
		t.check("(premise) the bolt lies at %s" % place, carry.live() and source.is_equal_approx(wanted), str(source))
		var hoops: Array = relay.find_children("*", "MeshInstance3D", true, false).filter(func(piece):
			return piece.mesh is TorusMesh and piece.is_visible_in_tree() and Vector2(piece.global_position.x - source.x, piece.global_position.z - source.z).length() < 0.1)
		if t.check("one ring is drawn round the bolt at %s %d" % [place, hz], hoops.size() == 1, str(hoops.size())):
			var drawn: float = hoops[0].mesh.outer_radius
			for way: Vector3 in [Vector3.BACK, Vector3.RIGHT]:
				for off: float in [0.0, drawn - 0.5, drawn + 0.5]:
					carry.spend()
					carry.mark_perch(source)
					var from := source + Vector3.UP + way.cross(Vector3.UP) * off - way * 30.0
					for tick in int(60.0 / RIDE_SPEED * hz) + 1:
						relay.step(1.0 / hz, from + way * RIDE_SPEED * tick / hz)
					t.check("a ball that rolls by %.1f m from the middle of %s, where %.0f m are drawn, %s the bolt %d" % [off, place, drawn, "takes" if off < drawn else "does not take", hz],
							(carry.seconds_left() > 0.0) == (off < drawn))
		if place == "a post":
			_brings(hand, relay, carry, hz)
		arena.free()


# The post that waits for the bolt takes it inside its own ring and nowhere else.
func _brings(hand, relay, carry, hz: int) -> void:
	relay.expire()
	relay.step(1.0 / hz, relay.source)
	var post: Vector3 = relay.destination
	var hoops: Array = relay.find_children("*", "MeshInstance3D", true, false).filter(func(piece): return piece.mesh is TorusMesh and piece.is_visible_in_tree())
	if not t.check("only the post that waits has a ring %d" % hz, carry.seconds_left() > 0.0 and hoops.size() == 1 and hoops[0].global_position.distance_to(post) < 1.0):
		return
	var drawn: float = hoops[0].mesh.outer_radius
	for off: float in [drawn + 0.5, drawn - 0.5]:
		var from := post + Vector3.UP + Vector3.RIGHT * off + Vector3.FORWARD * 30.0
		for tick in int(60.0 / RIDE_SPEED * hz) + 1:
			relay.step(1.0 / hz, from + Vector3.BACK * RIDE_SPEED * tick / hz)
		t.check("the post %s the bolt from a ball that rolls by %.1f m from its middle %d" % ["takes" if off < drawn else "does not take", off, hz],
				(carry.seconds_left() == 0.0) == (off < drawn))


# Lets the hand climb back and hop on until its next bolt lies there.
func _next_bolt(hand, relay, now: Array) -> void:
	for i in 400:
		if relay.source.is_finite() and relay.target() == relay.source:
			return
		now[0] += 0.1
		hand.mount_driver.mount_offset(hand, now[0])
		relay.step(0.0, Vector3(0, 129, 300))


# After a climb the first two marks leave the slow ball's way free, no mark ever covers a ring that calls the ball, and the
# hand lies on the ground until a slow ball has come round the post and has time left.
func _fair(row: Dictionary, hz: int) -> void:
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	var dt := 1.0 / hz
	var arena := Node3D.new()
	root.add_child(arena)
	var roller := Roller.new()
	arena.add_child(roller)
	roller.at = Vector3(0, 129, 400)
	var hand := Hand.new()
	arena.add_child(hand)
	hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
	hand.set_physics_process(false)
	hand.set_process(false)
	var mind = hand.mount_driver
	var relay := Relay.new()
	arena.add_child(relay)
	var carry := Strike.new()
	mind.mount_offset(hand, 30.0)
	relay.start(hand, carry, Bowl.new(), null)
	var now := 30.0
	var lies := []
	for left in [3, 2, 1]:
		# To the bolt, and with it to the hand's post at the slow ball's pace.
		while not relay.source.is_finite() or not carry.live():
			now += dt
			mind.mount_offset(hand, now)
			relay.step(dt, Vector3(0, 129, 300))
		relay.step(dt, relay.source + Vector3.UP)
		while mind.phase != "perched":
			now += dt
			mind.mount_offset(hand, now)
		var post: Vector3 = relay.destination
		var way: Vector3 = (post - relay.source).normalized()
		var ball := post - way * 13.9 + Vector3.UP
		roller.travel = way * 14.0
		relay.step(dt, ball)
		if not t.check("(premise) the bolt is home with %d left %d" % [left, hz], mind.phase == "knocked" and hand.chunks_left() == left + 1, "%s %d" % [mind.phase, hand.chunks_left()]):
			break
		var started := now
		var down := Vector3.INF
		while mind.phase == "knocked" or mind.lies():
			now += dt
			mind.mount_offset(hand, now)
			relay.step(dt, ball)
			if mind.open_share() >= 0.0:
				down = hand.home + mind.mount_offset(hand, now)
				lies.append(mind.open_share())
		var road: float = maxf(Relay.round_a_circle(ball, down, post, Relay.ROUND_POST_M), Relay.round_a_circle(ball, down, Vector3(0, 0, 470), Relay.ROUND_SPIRE_M)) - hand.RADIUS
		var spare: float = now - started - road / 14.0 - spec.slow_ball.turn_s
		print("ROAD left %d: %.1f m, lies until %.2f s, spare %.2f" % [left, road, now - started, spare])
		t.check("a slow ball has 1.5 s left to ram it %d, %d" % [left, hz], spare >= 1.5 - 0.001, "%.2f" % spare)
		t.check("the longest lie stays under eight seconds", now - started < 8.0, "%.2f" % (now - started))
		while mind.phase != "perched":
			now += dt
			mind.mount_offset(hand, now)
		_marks_free(mind, hand, relay, roller, spec, left, hz)
	t.check("the time on the ground runs out evenly %d" % hz, lies.size() > 2 and lies[0] > 0.9 and range(1, lies.size()).all(func(i): return lies[i] < lies[i - 1] or lies[i - 1] < 0.1))
	mind.pull_down_to(hand, roller.at, 0.0)
	t.check("a ball beside it finds the usual time", mind.lie_s == mind.LIE_SECONDS)
	arena.free()


# One ram on the hand that lies knocks its lightning out: the next bolt comes at once and no mark falls until it is home
# or burnt out. Without the ram everything goes on as before.
func _drains(row: Dictionary, hz: int) -> void:
	var dt := 1.0 / hz
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	for want in ["ram", "none", "climb"]:
		var arena := Node3D.new()
		root.add_child(arena)
		var roller := Roller.new()
		arena.add_child(roller)
		roller.at = Vector3(0, 129, 300)
		var hand := Hand.new()
		arena.add_child(hand)
		hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
		hand.set_physics_process(false)
		hand.set_process(false)
		var mind = hand.mount_driver
		var relay := Relay.new()
		arena.add_child(relay)
		var carry := Strike.new()
		var rams := []
		relay.rammed.connect(func(at, _ball): rams.append(at))
		var now := [30.0]
		var pass_on := func(ball: Vector3) -> void:
			now[0] += dt
			mind.mount_offset(hand, now[0])
			if carry.tick_fuse(dt):
				relay.expire()
			else:
				relay.step(dt, ball)
		mind.mount_offset(hand, 30.0)
		relay.start(hand, carry, Bowl.new(), null)
		var far := Vector3(0, 129, 300)
		while not relay.source.is_finite():
			pass_on.call(far)
		pass_on.call(relay.source + Vector3.UP)
		while mind.phase != "perched":
			pass_on.call(far)
		pass_on.call(relay.destination + Vector3.UP)
		relay.touch_hand(far)
		t.check("(premise) a hand in the air is not rammed %d" % hz, mind.phase == "knocked" and rams.is_empty())
		var early := false
		while not mind.lies():
			early = early or hand.ram_counts()
			pass_on.call(far)
		if want == "ram":
			relay.touch_hand(far)
			t.check("after the ram none counts %d" % hz, not hand.ram_counts())
			relay.touch_hand(far)
		var told: Array[bool] = []
		while mind.lies():
			told.append(hand.ram_counts())
			pass_on.call(far)
		var edge := roundi(0.2 * hz)
		var late := false
		for i in edge:
			late = late or hand.ram_counts()
			pass_on.call(far)
		t.check("nobody is told to ram a hand in the air: %s %d" % [want, hz], not early and not late, "%s before, %s after" % [early, late])
		var open := told.slice(0, edge) + told.slice(-edge)
		t.check("%s: a ram is asked for in the first and the last 0.2 s on the ground, and never after one %d" % [want, hz],
				told.size() >= int((mind.lie_s - 0.1) * hz) and not open.has(want == "ram"), "%d of %.2f s" % [told.size(), mind.lie_s])
		relay.touch_hand(far)
		t.check("%s: %d ram counts %d" % [want, int(want == "ram"), hz], rams.size() == int(want == "ram"), str(rams.size()))
		t.check("and takes no piece and no health", hand.chunks_left() == 3 and hand.hp == 1050)
		while mind.phase != "perched":
			pass_on.call(far)
		var up: float = now[0]
		var marks := false
		while not relay.source.is_finite():
			marks = marks or mind.charge_allowed(hand)
			pass_on.call(far)
		var wait: float = now[0] - up
		while mind.phase != "perched":
			pass_on.call(far)
		for i in 2 * hz:
			marks = marks or mind.charge_allowed(hand)
			pass_on.call(relay.source + Vector3.RIGHT * 40.0)
		if want == "ram":
			t.check("the next bolt lies within a second %d" % hz, wait <= 1.0, "%.2f" % wait)
			t.check("and no mark falls while it waits %d" % hz, not marks)
			pass_on.call(relay.source + Vector3.UP)
			t.check("(premise) the bolt is on the ball", carry.seconds_left() > 0.0)
			while carry.seconds_left() > 0.0:
				marks = marks or mind.charge_allowed(hand)
				pass_on.call(far)
			t.check("nor while the ball carries it %d" % hz, not marks)
			var back := false
			for i in 9 * hz:
				pass_on.call(far)
				back = back or mind.charge_allowed(hand)
			t.check("a burnt out bolt brings the marks back %d" % hz, back)
		else:
			t.check("planted: without a ram the bolt takes its time and marks fall, %s %d" % [want, hz], wait > 1.0 and marks, "%.2f %s" % [wait, marks])
		arena.free()


func _marks_free(mind, hand, relay, roller, spec: Dictionary, left: int, hz: int) -> void:
	var covered := 0
	var in_way := 0
	var planted := 0
	var asked := 0
	for x in range(-90, 91, 30):
		for z in range(380, 561, 30):
			if Vector2(x, z - 470).length() < 24.0:
				continue
			for speed: float in [14.0, 40.0]:
				roller.at = Vector3(x, 129, z)
				var goal: Vector3 = relay.asks()["way"][1]
				roller.travel = (Vector3(goal.x, 0, goal.z) - Vector3(x, 0, z)).normalized() * speed
				for first in [true, false]:
					mind.free_marks = 2 if first else 0
					var mark: Vector3 = mind.aim(hand)
					var wanted: Dictionary = relay.asks()
					asked += 1
					for ring: Vector3 in wanted["rings"]:
						covered += int(Vector2(ring.x - mark.x, ring.z - mark.z).length() < Relay.FOOT + mind.MARK_M)
					var way: Array = wanted["way"]
					var near := INF
					for i in way.size() - 1:
						near = minf(near, Geometry2D.get_closest_point_to_segment(Vector2(mark.x, mark.z), Vector2(way[i].x, way[i].z), Vector2(way[i + 1].x, way[i + 1].z)).distance_to(Vector2(mark.x, mark.z)))
					if first:
						in_way += int(near < mind.MARK_M + 1.15)
					else:
						planted += int(near < mind.MARK_M + 1.15)
	t.check("no mark covers a ring that calls, %d left %d" % [left, hz], covered == 0, "%d of %d" % [covered, asked])
	t.check("the first two leave the way free, %d left %d" % [left, hz], in_way == 0, "%d of %d" % [in_way, asked / 2])
	t.check("planted: a later mark lies on the way, %d left %d" % [left, hz], planted > 0)
	# A ball that stands is still hit by a later mark, unless it stands in a ring.
	mind.free_marks = 0
	roller.at = Vector3(90, 129, 520)
	roller.travel = Vector3.ZERO
	t.check("a later mark hits the ball that stands %d" % hz, Vector2(mind.aim(hand).x - 90.0, mind.aim(hand).z - 520.0).length() < mind.MARK_M)
	mind.free_marks = int(spec.slow_ball.free_marks)


# The bolt lies still until the first delivery, however long the way. Later only a ball that comes for it holds the hand.
func _waits(row: Dictionary, hz: int) -> void:
	var spec := row.duplicate(true)
	spec.merge({"park_landmark": true, "stage": 6, "hp": 1400.0, "variant": "choir"})
	var dt := 1.0 / hz
	for want in [["the first bolt waits for a ball far away", 4, 90.0, true], ["later it waits for a ball that comes", 3, 50.0, true],
			["later the hand hops on without one", 3, 90.0, false], ["a bolt a crew took holds nobody", 0, 50.0, false]]:
		var arena := Node3D.new()
		root.add_child(arena)
		var roller := Roller.new()
		arena.add_child(roller)
		roller.at = Vector3(0, 129, 400)
		var hand := Hand.new()
		arena.add_child(hand)
		hand.setup(roller, Ground.new(), arena, func(): return true, 1.0, spec)
		hand.set_physics_process(false)
		hand.set_process(false)
		var mind = hand.mount_driver
		var relay := Relay.new()
		arena.add_child(relay)
		var carry := Strike.new()
		mind.mount_offset(hand, 30.0)
		relay.start(hand, carry, Bowl.new(), null)
		mind.mount_offset(hand, 32.5)
		var now := 32.5
		if want[1] == 3:
			relay.step(dt, relay.source)
			mind.mount_offset(hand, 37.0)
			relay.step(dt, relay.destination)
			mind.mount_offset(hand, 38.0)
			relay.step(dt, relay.source)
			var late: float = mind.lie_s - mind.LIE_SECONDS
			print("LATER by %.2f s before the next bolt" % late)
			mind.mount_offset(hand, late + 40.8)
			mind.mount_offset(hand, late + 45.0)
			now = late + 45.0
			t.check("one delivery and the next bolt %d" % hz, hand.chunks_left() == 3 and carry.live())
		elif want[1] == 0:
			carry.take()
			carry.spend()
		var first: Vector3 = relay.source
		for tick in 12 * hz:
			relay.step(dt, first + Vector3.RIGHT * want[2])
			mind.mount_offset(hand, now + tick * dt)
		t.check("%s %d" % [want[0], hz], (relay.source == first) == want[3])
		arena.free()


func _mark(hand, roller, bowl, arena, hz: int) -> void:
	var mind = hand.mount_driver
	var telegraph := preload("res://src/combat/telegraph.gd")
	var threat := preload("res://src/combat/threat_grammar.gd")
	var ring := telegraph.ring(arena, bowl, threat.Type.INSTANT, Vector3.ZERO, mind.MARK_M, 3.0)
	var hits := []
	hand.hit_player.connect(func(_amount, shove): hits.append([shove, hand.big_scale]))
	var seconds := ceilf(mind.MARK_S * hz) / hz
	t.check("visible mark for at least 0.9 seconds", seconds >= 0.9)
	for speed in [14.0, 24.0]:
		roller.at = Vector3(speed * seconds, 129, 0)
		mind.strike_ground(hand, ring)
	roller.at = Vector3(0, 134, 0)
	mind.strike_ground(hand, ring)
	t.check("cruise and jump evade", hits.is_empty())
	roller.at = Vector3(0, 129, 0)
	mind.strike_ground(hand, ring)
	t.check("one marked hit inside", hits == [[Vector3.UP * 4, 1.0]])
	hits.clear()
	mind.strike_ground(hand, ring, ring)
	t.check("overlap only hits once", hits.size() == 1)


func _approach(at: Vector3, hand, relay, arena, hz: int, post: Node3D, now: float) -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 2, 300)
	shape.shape = box
	floor_body.position = at - Vector3.UP
	floor_body.add_child(shape)
	arena.add_child(floor_body)
	var player := preload("res://src/movement/player_ball.gd").new()
	var events := preload("res://src/core/game_events.gd").new()
	var tuning := preload("res://src/movement/tuning.gd").new()
	tuning.set_value("cruise", 21.1)
	arena.add_child(events)
	arena.add_child(player)
	player.setup(tuning, events, at + Vector3(0, 1.2, -60))
	player.source = preload("res://src/movement/intent.gd").Scripted.new()
	player.source.hold = {"move": Vector2(0, -1)}
	for i in 5 * hz:
		await physics_frame
		if player.shown_position().z >= at.z:
			break
	hand.target = player
	var speed := player.planar_velocity().z
	var mind = hand.mount_driver
	hand.died.connect(func(_at, _value): relay.won())
	relay.step(1.0 / hz, player.shown_position())
	var peak := 0.0
	var climb := INF
	var slowest := INF
	for tick in hz * 5:
		if tick == 1:
			t.check("the post in the way out clears before impact", mind.phase == "knocked" and _solids(post) == 0, "%s, %d solid" % [mind.phase, _solids(post)])
		if tick < hz:
			mind.mount_offset(hand, now + float(tick + 1) / hz)
		relay.step(1.0 / hz, player.shown_position())
		await physics_frame
		if tick < 2 * hz:
			slowest = minf(slowest, player.planar_velocity().z)
		peak = maxf(peak, player.shown_position().y - at.y - 1.0)
		if peak > 1.0:
			climb = minf(climb, float(tick + 1) / hz)
	print("ROAD %d Hz straight at %.2f m/s climbed 1 m after %.2f s, peak %.2f m" % [hz, speed, climb, peak])
	t.check("the ball keeps its speed through the last hit %d" % hz, slowest > speed - 1.0, "%.1f of %.1f" % [slowest, speed])
	t.check("ride the road hands straight at %d" % hz, absf(speed - 20.0) < 0.5 and climb <= 5.0 and peak > 4.0)
