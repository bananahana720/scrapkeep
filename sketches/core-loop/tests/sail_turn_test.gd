extends SceneTree
# guards: src/movement/ball_rules.gd at_rest level_way wish_direction

# Under an open sail a hand on W flies where it looks, and every other key flies as before.
# PLANT --plant-stiff-sail -> [W carries the flight to where the player looks]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const KEYS := {"none": Vector2.ZERO, "W": Vector2(0, 1), "W+A": Vector2(-1, 1), "W+D": Vector2(1, 1),
	"D": Vector2(1, 0), "A": Vector2(-1, 0), "S": Vector2(0, -1), "a stick barely touched": Vector2(0, 0.1)}
const SPEEDS := [14, 25, 40]
const LOOK_DEG := 45.0
const FLIGHT_S := 2.0
# From 25 m/s the flight pointed 32 degrees beside the look after two seconds, with W and without a key alike.
const BESIDE_DEG := 17.0
const SPACING := 200.0

var t := T.new("sail_turn_test")
var _rate := -1
var _tick := 0
var _balls := {}
var _done := {}


func _ball(name: String, keys: String, speed: float, look: float, turn := -1.0) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	var tuning := Tuning.new()
	if turn >= 0.0:
		tuning.set_value("sail_turn", turn)
	elif T.plant_active("--plant-stiff-sail"):
		tuning.set_value("sail_turn", 0.0)
	# Each pair to compare flies at the same place, so that it flies through the same numbers.
	var from := Vector3(SPACING * KEYS.keys().find(keys), 3000.0, 400.0 * speed)
	player.setup(tuning, events, from)
	var source := Intent.Scripted.new()
	source.hold = {"move": KEYS[keys], "jump_held": true}
	player.source = source
	player.kit.open_sky = true
	player.drive_basis = Basis(Vector3.UP, -deg_to_rad(look))
	player.reset_to(from, Vector3(0, -0.5, -speed))
	player.state.air_actions = 0
	_balls[name] = {"player": player, "world": world}


func _physics_process(_delta: float) -> bool:
	if _balls.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			_flown()
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		for speed: int in SPEEDS:
			_ball("ahead %d" % speed, "none", speed, 0.0)
			for keys: String in KEYS:
				_ball("%s %d" % [keys, speed], keys, speed, LOOK_DEG)
				_ball("old %s %d" % [keys, speed], keys, speed, LOOK_DEG, 0.0)
		return false
	_tick += 1
	if _tick < roundi(FLIGHT_S * RATES[_rate]) + 1:
		return false
	var seen := {}
	for name: String in _balls:
		var v: Vector3 = _balls[name]["player"].state.velocity
		var flat := Vector2(v.x, v.z)
		seen[name] = {"deg": rad_to_deg(Vector2(0, -1).angle_to(flat)), "speed": flat.length(), "v": v}
		_balls[name]["world"].queue_free()
	_balls.clear()
	_done[RATES[_rate]] = seen
	return false


func _flown() -> void:
	for hz: int in RATES:
		var seen: Dictionary = _done[hz]
		var beside: float = LOOK_DEG - seen["W 25"]["deg"]
		t.check("W carries the flight to where the player looks", absf(beside) <= BESIDE_DEG,
			"%d Hz: %.1f degrees beside the look after %.0f s, before %.1f" % [hz, beside, FLIGHT_S, LOOK_DEG - seen["old W 25"]["deg"]])
		for speed: int in SPEEDS:
			var at := "%d m/s, %d Hz: " % [speed, hz]
			for keys: String in ["none", "A", "D", "S", "a stick barely touched"]:
				t.check("no key, A, D, S and a stick barely touched fly as before, bit for bit", seen["%s %d" % [keys, speed]]["v"] == seen["old %s %d" % [keys, speed]]["v"], at + keys)
			for keys: String in ["W", "W+A", "W+D"]:
				var now: Dictionary = seen["%s %d" % [keys, speed]]
				var old: Dictionary = seen["old %s %d" % [keys, speed]]
				t.check("the turn does not brake the flight", now["speed"] >= old["speed"] - 0.7, at + "%s %.2f m/s, before %.2f" % [keys, now["speed"], old["speed"]])
				t.check("nor is it faster than a flight straight ahead", now["speed"] <= seen["ahead %d" % speed]["speed"] + 0.7,
					at + "%s %.2f m/s, straight ahead %.2f" % [keys, now["speed"], seen["ahead %d" % speed]["speed"]])
				var mid: float = _done[90]["%s %d" % [keys, speed]]["deg"]
				t.check("the same flight at every rate", absf(now["deg"] - mid) <= 1.0, at + "%s %.2f degrees, 90 Hz %.2f" % [keys, now["deg"], mid])
