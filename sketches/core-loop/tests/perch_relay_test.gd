extends SceneTree

const Hand := preload("res://src/combat/warden.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const Schema := preload("res://src/world/park/park_schema.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("perch_relay_test")


class Roller extends Node3D:
	var at := Vector3.INF
	var travel := Vector3.ZERO

	func planar_velocity() -> Vector3:
		return travel

	func shown_position() -> Vector3:
		return at


class Rows extends Node3D:
	var landmark := Node3D.new()


# Combat receives a height sampler. Only the relay has the stage map.
class Ground:
	func height(_x, _z) -> float:
		return 128.0


class Bowl extends Ground:
	var beacon := Vector2(0, 470)

	func map():
		return self


class Summit extends Bowl:
	var events := preload("res://src/core/game_events.gd").new()
	var ctx = self
	var flow = self
	var run = self
	var terrain = self
	var contraptions := {}
	var destructibles = null
	var warden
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
		_calls(spec, hz)
		_waits(spec, hz)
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
		world.warden = hand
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
	var mind = hand.mount_driver
	var relay := Relay.new()
	root.add_child(relay)
	var carry := Strike.new()
	var dt := 1.0 / hz
	var a := _foot(spec, 0)
	var b := _foot(spec, 1)
	mind.mount_offset(hand, 30.0)
	t.check("wait for arrival", mind.phase == "perched" and mind.perch_clock == 0.0)
	var rows := Rows.new()
	rows.add_child(rows.landmark)
	arena.add_child(rows)
	relay.start(hand, carry, bowl, rows)
	t.check("intact stone is narrow during the fight", rows.landmark.scale.x * 50.0 <= 8.1)
	var stone := relay.find_children("Spire", "MeshInstance3D", true, false)
	if t.check("two sculpted faces replace the climb landmark", stone.size() == 2 and not rows.landmark.visible):
		var left: AABB = stone[0].global_transform * stone[0].get_aabb()
		var right: AABB = stone[1].global_transform * stone[1].get_aabb()
		t.check("the stone closes on the centreline", is_zero_approx(left.end.x) and is_zero_approx(right.position.x))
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
	relay.step(dt, b + Vector3.LEFT * 14.0)
	t.check("perched spend loses one", hand.hp == 1050 and carry.seconds_left() == 0)
	roller.at = Vector3(0, 129, 400)
	t.check("two fully warned shots fit the perch", hand.pulse_rest() >= 1.0 and hand.pulse_rest() < opening_rest \
			and 2 * mind.MARK_S + hand.pulse_rest() + mind.FLIGHT_SECONDS < 8)
	t.check("lead at speed", mind.aim(hand).is_equal_approx(Vector3(mind.MARK_S * 20, 0, 400)))
	roller.at = Vector3(120, 129, 470)
	t.check("stay inside rim", mind.aim(hand).x + mind.MARK_M <= 135)
	roller.travel = Vector3.ZERO
	for foot in [a, b]:
		roller.at = foot
		t.check("no strike on a foot", (mind.aim(hand) - Vector3(foot.x, 0, foot.z)).length() > 14 + mind.MARK_M)
	mind.mount_offset(hand, 46.0)
	t.check("first chunk reverses the next hop", relay.destination == a)
	relay.step(dt, b)
	mind.mount_offset(hand, 47.5)
	relay.step(dt, relay.destination)
	t.check("airborne delivery falls first", mind.phase == "knocked" and hand.hp == 1050)
	var crash: Vector3 = mind.mount_offset(hand, 48.5)
	relay.step(dt, a)
	t.check("floor impact removes second", crash.y < -20 and hand.hp == 700 and mind.phase == "climb")
	mind.mount_offset(hand, 50.5)
	mind.mount_offset(hand, 58.5)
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
	t.check("the same two faces open clear of the gap", stone.size() == 2 and stone.all(func(piece):
		var box: AABB = piece.global_transform * piece.get_aabb()
		return piece.is_visible_in_tree() and (box.end.x <= -relay.GAP or box.position.x >= relay.GAP)))
	var hub := Vector3(0, 0, 470)
	roller.at = relay.source
	t.check("no strike in gap", mind.aim(hand).distance_to(hub) > 8 + mind.MARK_M)
	var post: Vector3 = hand.home + mind.perch_offsets[mind.perch]
	post.y = 0.0
	var cross_at: Vector3 = mind.crossing(hand)
	t.check("cross between safe circles", cross_at.distance_to(hub) > 17 and cross_at.distance_to(post) > 23 \
			and Geometry3D.get_closest_point_to_segment(cross_at, hub, post).distance_to(cross_at) < 0.01)
	carry.spend()
	t.check("a crew spend retires the pickup", not relay.target().is_finite())
	relay.step(dt, relay.source)
	mind.mount_offset(hand, 62.5)
	mind.mount_offset(hand, 66.5)
	t.check("the next hop restores the pickup", relay.target() == relay.source)
	relay.step(dt, relay.source)
	var safe := true
	var pieces := relay.find_children("*", "MeshInstance3D", true, false)
	var counts := {}
	for piece: MeshInstance3D in pieces:
		counts[piece.name] = counts.get(piece.name, 0) + 1
		safe = safe and piece.mesh.get_surface_count() > 0
		for i in piece.mesh.get_surface_count():
			var paint := piece.get_active_material(i) as BaseMaterial3D
			safe = safe and paint != null and paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER \
					and paint.distance_fade_min_distance >= 5.0
	t.check("three copper cages and lamps", counts.get(&"Cage") == 3 and counts.get(&"Lamp") == 3)
	t.check("four sails per foot and two at the gap", counts.get(&"Sail") == 14 and counts.get(&"Bulbs") == 14 and counts.get(&"Frame") == 14)
	t.check("two stone halves with road fasteners", counts.get(&"Spire") == 2 and counts.get(&"Detail") == 2)
	t.check("rings and spire clear the near view", safe and pieces.size() >= 5)
	var hits := []
	hand.hit_player.connect(func(_amount, shove): hits.append([shove, hand.big_scale]))
	for tick in hz * 10:
		if carry.tick_fuse(dt):
			relay.expire()
	t.check("fuse counts once as marked damage", hits == [[Vector3.UP * 4, 1.0]])
	mind.mount_offset(hand, 70.5)
	mind.mount_offset(hand, 74.5)
	relay.step(dt, relay.source)
	mind.mount_offset(hand, 78.5)
	relay.step(dt, relay.destination)
	t.check("one chunk for the airborne finish", hand.chunks_left() == 1)
	mind.mount_offset(hand, 82.5)
	relay.step(dt, relay.source)
	mind.mount_offset(hand, 85.0)
	roller.at = relay.destination - Vector3.BACK * 14
	roller.travel = Vector3.BACK * 20
	var stump := StaticBody3D.new()
	var post_shape := CollisionShape3D.new()
	var post_box := BoxShape3D.new()
	post_box.size = Vector3(10, 24, 10)
	post_shape.shape = post_box
	stump.add_child(post_shape)
	stump.set_meta("park_recipe", "anchor_hoodoo")
	rows.add_child(stump)
	stump.position = relay.destination
	await _approach(roller.at, hand, relay, arena, hz, post_shape)
	var road := relay.find_children("*", "StaticBody3D", true, false)
	var open := road.size() == 2 and not stump.visible
	for half: StaticBody3D in road:
		var toe := half.to_global(Vector3(0, -20, -7.5)) - roller.at
		open = open and half.collision_layer == 1 and toe.z > 15 and toe.z < 60 and absf(toe.x) < 4.1 \
				and toe.y < 0 and toe.y > -1.0 and half.basis.y.z > 0.9 and half.basis.y.y > 0.2
	t.check("road opens ahead of winner", open)
	t.check("unseal clears the storm", not relay.active and carry.seconds_left() == 0)
	relay.restore()
	t.check("restore clears road and returns post", rows.landmark.visible and rows.landmark.scale == Vector3.ONE and stump.visible)
	await physics_frame
	t.check("restore returns the post collider", not post_shape.disabled)
	relay.free()
	arena.free()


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
			t.check("the first miss costs nothing and gives a new bolt", hits.is_empty() and carry.live() and relay.target() == relay.source)
		arena.free()
	t.check("the post stays the post while the ball carries", stays[true])
	t.check("planted: a hand that hops on changes the post", not stays[false])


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
			mind.mount_offset(hand, 45.0)
			now = 45.0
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


func _approach(at: Vector3, hand, relay, arena, hz: int, post_shape: CollisionShape3D) -> void:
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
	tuning.reset()
	hand.target = player
	var speed := player.planar_velocity().z
	var mind = hand.mount_driver
	hand.died.connect(func(_at, _value): relay.won())
	relay.step(1.0 / hz, player.shown_position())
	var peak := 0.0
	var climb := INF
	for tick in hz * 5:
		if tick == 1:
			t.check("winning post clears before impact", mind.phase == "knocked" and post_shape.disabled)
		if tick < hz:
			mind.mount_offset(hand, 85.0 + float(tick + 1) / hz)
		relay.step(1.0 / hz, player.shown_position())
		await physics_frame
		peak = maxf(peak, player.shown_position().y - at.y - 1.0)
		if peak > 1.0:
			climb = minf(climb, float(tick + 1) / hz)
	print("ROAD %d Hz straight at %.2f m/s climbed 1 m after %.2f s, peak %.2f m" % [hz, speed, climb, peak])
	t.check("ride the road hands straight at %d" % hz, absf(speed - 20.0) < 0.5 and climb <= 5.0 and peak > 4.0)
