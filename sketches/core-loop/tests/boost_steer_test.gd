# smoke: solo timeout=900s fixed-fps=60 (every wait is counted in physics frames)
extends SceneTree

# Where a boost takes the ball while a steering key is held, on the level ground of the Dam's park and in the air over
# it. The real Game, the real ball and its real camera; Shift and the keys come from a scripted hand. Every boost is set
# against the same roll without one, so that what the key does by itself is taken out.
# PLANT --plant-one-rule -> [key: a boost with a key to the side goes there]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RULES := ["roll", "key"]
const RATES := [60, 90, 120]
const SPEEDS := [5.0, 15.0, 25.0]
const PLACES := ["ground", "air"]
# The key, and how long it was down before Shift.
const HANDS := {
	"none": [Vector2.ZERO, 0.0],
	"A": [Vector2(-1, 0), 0.0],
	"D": [Vector2(1, 0), 0.0],
	"S": [Vector2(0, -1), 0.0],
	"W": [Vector2(0, 1), 0.0],
	"S+A": [Vector2(-1, -1), 0.0],
	"W+A": [Vector2(-1, 1), 0.0],
	"A held 0.25 s": [Vector2(-1, 0), 0.25],
}
const SETTLE_S := 0.1
const LATER_S := 0.5
const AIR_M := 12.0
# The level field a roll needs: ahead, behind, to either side.
const FIELD := Vector3(46.0, 4.0, 14.0)
# How level it is: the flattest kind that is found at all.
const FLAT_M := [0.08, 0.2, 0.4]

var t := T.new("boost_steer_test")
var game
var source := Intent.Scripted.new()
var _from := Vector3.INF
var _way := Vector3.FORWARD
var _rows := {}
var _refused := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	t.eq("the game starts with the boost along the roll", Tuning.new().option("boost_steer"), "roll")
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	game.events.verb_failed.connect(func(verb: String, reason: String, _at: Vector3):
		_refused += int(verb == "boost" and reason == "straight_back"))
	var terrain = game.ctx.terrain
	var waited := 0
	while waited < 3000 and not (terrain.rows_ready(1) and terrain.is_ready(1) and game.flow.state_name() == "stage"):
		await process_frame
		waited += 1
	for i in 30:
		await physics_frame
	t.eq("the real game stands in a real park", terrain.map().title, "park_dam")
	if not t.check("there is a level field in it", _find_field(), "from %s along %s" % [_from, _way]):
		game.free()
		quit(t.verdict())
		return
	var normal := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for place: String in PLACES:
			for speed: float in SPEEDS:
				for hand: String in HANDS:
					var plain := await _roll(place, speed, hand, "")
					for rule: String in RULES:
						var got := await _roll(place, speed, hand, rule)
						got["plain"] = plain
						_rows[_key(hz, place, speed, hand, rule)] = got
	Engine.physics_ticks_per_second = normal
	_print_rows()
	_judge()
	game.free()
	quit(t.verdict())


func _key(hz: int, place: String, speed: float, hand: String, rule: String) -> String:
	return "%d|%s|%d|%s|%s" % [hz, place, speed, hand, rule]


# One roll from the same place. An empty rule is the roll without a boost.
func _roll(place: String, speed: float, hand: String, rule: String) -> Dictionary:
	var player = game.player
	var hz := Engine.physics_ticks_per_second
	player.tuning.set_option("boost_steer", "roll" if rule == "" or T.plant_active("--plant-one-rule") else rule)
	var up := AIR_M if place == "air" else 0.02
	source.hold = {}
	source.press = {}
	player.reset_to(_from + Vector3.UP * (Tuning.RADIUS + up), _way * speed)
	player.state.boost_cooldown = 0.0
	player.state.boost_buffer = 0.0
	game.camera.snap(_way)
	var keys: Vector2 = HANDS[hand][0]
	var lead: float = HANDS[hand][1]
	for i in roundi(SETTLE_S * hz):
		player.grant_immunity(1.0)
		await physics_frame
	source.hold = {"move": keys}
	for i in roundi(lead * hz):
		await physics_frame
	var at: Vector3 = player.ball_position()
	var before: Vector3 = player.body().linear_velocity
	var fore := Vector3(before.x, 0.0, before.z).normalized()
	var side := fore.cross(Vector3.UP) * (signf(keys.x) if keys.x != 0.0 else 1.0)
	var grounded: bool = player.state.grounded
	_refused = 0
	if rule != "":
		source.press = {"shift_pressed": true}
	var after := Vector3.ZERO
	for i in roundi(LATER_S * hz):
		await physics_frame
		if i == 1:
			after = player.body().linear_velocity
	var end: Vector3 = player.body().linear_velocity
	var gone: Vector3 = player.ball_position() - at
	source.hold = {}
	return {"grounded": grounded, "before": before.dot(fore), "after": after.dot(fore), "after_side": after.dot(side), "after_all": after.length(), "end_side": end.dot(side), "end": end.dot(fore),
		"side": gone.dot(side), "ahead": gone.dot(fore), "fast": end.length(), "refused": _refused, "spent": player.state.boost_cooldown > 0.0,
		"rise": end.y}


func _print_rows() -> void:
	print("BOOST hz|place|speed|hand|rule|side_plain|side|side_gain|ahead_plain|ahead|ahead_gain|v_before|v_after|v_after_side|v_end|v_end_plain|spent|grounded|rise|rise_plain|v_end_side|v_end_side_plain|refused")
	for key: String in _rows:
		var r: Dictionary = _rows[key]
		var p: Dictionary = r["plain"]
		print("BOOST %s|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%s|%s|%.2f|%.2f|%.2f|%.2f|%d" % [key, p["side"], r["side"], r["side"] - p["side"],
			p["ahead"], r["ahead"], r["ahead"] - p["ahead"], r["before"], r["after"], r["after_side"], r["end"], p["end"], r["spent"], r["grounded"],
			r["rise"], p["rise"], r["end_side"], p["end_side"], r["refused"]])


func _judge() -> void:
	for key: String in _rows:
		var part := key.split("|")
		var r: Dictionary = _rows[key]
		var p: Dictionary = r["plain"]
		var speed := int(part[2])
		var hand := part[3]
		var rule := part[4]
		var today: Dictionary = _rows[_key(int(part[0]), part[1], float(part[2]), hand, "roll")]
		var side: float = r["side"] - p["side"]
		var ahead: float = r["ahead"] - p["ahead"]
		t.check("%s: the ball starts there" % part[1], r["grounded"] == (part[1] == "ground"), key)
		if rule == "roll":
			if hand in ["A", "D"]:
				t.check("roll: with a side key held it goes ahead, not to the side", side < 1.0 and ahead > 3.0,
					"%s: %.2f m to the side, %.2f m ahead" % [key, side, ahead])
		elif part[1] == "air" or hand in ["none", "W"]:
			t.check("key: in the air, with W alone and without a key it is today's boost",
				absf(r["ahead"] - today["ahead"]) < 0.02 and absf(r["side"] - today["side"]) < 0.02 and r["refused"] == 0 and r["spent"],
				"%s: ahead %.3f and %.3f, side %.3f and %.3f m" % [key, r["ahead"], today["ahead"], r["side"], today["side"]])
		elif hand == "S" and speed > 5:
			t.check("key: straight back at speed gives no push, spends nothing and is refused once",
				absf(ahead) < 0.02 and not r["spent"] and r["refused"] == 1, "%s: %.3f m, spent %s, refused %d" % [key, ahead, r["spent"], r["refused"]])
		elif hand == "S":
			t.check("key: straight back when slow pushes back", ahead < -2.0 and r["spent"] and r["refused"] == 0,
				"%s: %.2f m, spent %s, refused %d" % [key, ahead, r["spent"], r["refused"]])
		else:
			t.check("key: a boost with a key to the side goes there", side > 1.4, "%s: %.2f m" % [key, side])
			if speed > 5:
				t.check("key: it never brakes the ball", r["after_all"] >= p["after_all"] - 0.1,
					"%s: %.2f, without a boost %.2f m/s" % [key, r["after_all"], p["after_all"]])
		var middle: Dictionary = _rows[_key(90, part[1], float(part[2]), hand, rule)]
		t.check("the same at 60, 90 and 120 steps", absf(r["side"] - middle["side"]) < 0.6 and absf(r["ahead"] - middle["ahead"]) < 0.8,
			"%s: side %.2f and %.2f, ahead %.2f and %.2f m" % [key, r["side"], middle["side"], r["ahead"], middle["ahead"]])


# A field that is level and free of things for the longest roll. The first one found from the middle outwards.
func _find_field() -> bool:
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	for flat: float in FLAT_M:
		for ring in range(0, 60):
			for step in maxi(1, ring * 6):
				var at := Vector3(ring * 10.0, 0.0, 0.0).rotated(Vector3.UP, TAU * step / maxi(1, ring * 6))
				for turn in 4:
					var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 4.0)
					var y := _level(space, at, way, flat)
					if y != INF and _free(space, Vector3(at.x, y, at.z), way):
						_from = Vector3(at.x, y, at.z)
						_way = way
						print("BOOST field from %s along %s, level within %.2f m" % [_from, _way, flat])
						return true
	return false


func _level(space: PhysicsDirectSpaceState3D, at: Vector3, way: Vector3, flat: float) -> float:
	var side := way.cross(Vector3.UP)
	var lo := INF
	var hi := -INF
	var ahead := -FIELD.y
	while ahead <= FIELD.x:
		var across := -FIELD.z
		while across <= FIELD.z:
			var p := at + way * ahead + side * across
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 200.0, p + Vector3.DOWN * 300.0)
			q.exclude = [game.player.body().get_rid()]
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				return INF
			lo = minf(lo, hit.position.y)
			hi = maxf(hi, hit.position.y)
			if hi - lo > flat:
				return INF
			across += 2.0
		ahead += 2.0
	return hi


func _free(space: PhysicsDirectSpaceState3D, at: Vector3, way: Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(FIELD.z * 2.0, AIR_M + 2.0, FIELD.x + FIELD.y)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.exclude = [game.player.body().get_rid()]
	query.transform = Transform3D(Basis.looking_at(way), at + way * (FIELD.x - FIELD.y) * 0.5 + Vector3.UP * (box.size.y * 0.5 + 0.3))
	return space.intersect_shape(query, 1).is_empty()
