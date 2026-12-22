extends SceneTree

const Hand := preload("res://src/combat/warden.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const Schema := preload("res://src/world/park/park_schema.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("perch_relay_test")


class Roller extends Node3D:
	var at := Vector3.INF

	func shown_position() -> Vector3:
		return at


class Bowl:
	var beacon := Vector2(0, 470)

	func map():
		return self

	func height(_x, _z) -> float:
		return 128.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_crown.json"))
	var spec: Dictionary = park.landmark.warden.duplicate(true)
	t.check("Crown uses the relay", spec.get("strike_relay", false))
	for hz in [60, 90, 120]:
		_fight(spec, hz)
	park.landmark.warden.path.pop_back()
	t.check("refuse a missing perch", str(Schema.validate(park)).contains("three perches"))
	quit(t.verdict())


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
	hand.setup(roller, bowl, arena, func(): return true, 1.0, spec)
	hand.set_physics_process(false)
	var mind = hand.mount_driver
	var relay := Relay.new()
	root.add_child(relay)
	var carry := Strike.new()
	var dt := 1.0 / hz
	var a := Vector3(0, 128, 515)
	var b := Vector3(39, 128, 447.5)
	mind.mount_offset(hand, 30.0)
	t.check("wait for arrival", mind.phase == "perched" and mind.perch_clock == 0.0)
	relay.start(hand, carry, bowl, null)
	_mark(hand, roller, bowl, arena, hz)
	for tick in range(1, 8 * hz):
		mind.mount_offset(hand, 30.0 + tick * dt)
	t.check("no early strike", not relay.source.is_finite())
	mind.mount_offset(hand, 38.0)
	t.check("eight second hop %d" % hz, relay.source == a and relay.destination == b)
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
	relay.step(dt, relay.source)
	t.check("gap gives a charge", carry.seconds_left() == 9.0)
	carry.spend()
	t.check("a crew spend retires the pickup", not relay.target().is_finite())
	mind.mount_offset(hand, 62.5)
	mind.mount_offset(hand, 66.5)
	t.check("the next hop restores the pickup", relay.target() == relay.source)
	relay.step(dt, relay.source)
	var safe := true
	var pieces := relay.find_children("*", "MeshInstance3D", true, false)
	for piece: MeshInstance3D in pieces:
		var paint := piece.material_override as StandardMaterial3D
		safe = safe and paint != null and paint.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER \
				and paint.distance_fade_min_distance >= 5.0
	t.check("rings and spire clear the near view", safe and pieces.size() >= 5)
	relay.won()
	t.check("unseal clears the storm", not relay.active and carry.seconds_left() == 0)
	relay.restore()
	relay.free()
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
		mind.strike_ground(hand, ring, 1.0)
	roller.at = Vector3(0, 134, 0)
	mind.strike_ground(hand, ring, 1.0)
	t.check("cruise and jump evade", hits.is_empty())
	roller.at = Vector3(0, 129, 0)
	mind.strike_ground(hand, ring, 1.0)
	t.check("one marked hit inside", hits == [[Vector3.UP * 4, 1.0]])
