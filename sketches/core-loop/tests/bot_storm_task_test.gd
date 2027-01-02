extends SceneTree
# guards: tools/bot_driver.gd _storm_task _completionist _roam_on

# Rule: in the last park the robot that does every side job carries the lightning just as the one that heads for the goal
# does: it rams the hand that fell, rolls on through the hand's calls, waits for the gap, brakes at the thrower, and
# fights when there is nothing to carry.
#
# Evidence limit: stand-ins ask one step of each robot. What the steps add up to in a real park is not shown.

const BotDriver := preload("res://tools/bot_driver.gd")
const StrikeField := preload("res://src/world/events/strike_field.gd")
const Relay := preload("res://src/world/events/perch_relay.gd")
const Phrase := preload("res://src/world/events/perch_phrase.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const T := preload("res://tests/support/t.gd")

const ROBOTS := ["skipper", "completionist"]
const EXPECTED_CHECKS := 17
const DT := 1.0 / 90.0
const WARDEN_AT := Vector3(0, 0, 300)
const THROWER := Vector3(200, 0, 0)


class StandPlayer:
	var at := Vector3.ZERO
	var speed := 0.0

	func shown_position() -> Vector3:
		return at

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3(speed, 0, 0)


class StandPhrase extends Phrase:
	var fallen := false

	func _init() -> void:
		super(null, null)

	func lies_near(_metres: float) -> bool:
		return fallen

	func hanging() -> Dictionary:
		return {}


class StandRelay extends Relay:
	var gap := false

	func seeking_gap() -> bool:
		return gap


class StandStrike extends Strike:
	var left := 0.0

	func seconds_left() -> float:
		return left


class StandWorld:
	var activities: RefCounted = null
	var light_horde: RefCounted = null
	var target := THROWER
	var field := StrikeField.new()

	func strike_target() -> Vector3:
		return target

	func strike_field() -> StrikeField:
		return field


class StandFlow:
	var warden := Node3D.new()


class StandGame:
	var bot_driven := false
	var player := StandPlayer.new()
	var world := StandWorld.new()
	var flow := StandFlow.new()


# Tells what its hands would do in one step.
class Pilot extends BotDriver:
	var does := ""
	var called := false

	func _drive(steer: Vector3, _aim: Variant, _delta: float, cornering := false) -> void:
		does = "%s to %s" % ["corners" if cornering else "drives", steer]

	func _through_phrase(steer: Vector3, _jar: Dictionary, _delta: float) -> void:
		does = "goes through the calls to %s" % steer

	func _fight(foe: Node3D, _delta: float) -> void:
		does = "fights at %s" % foe.global_position

	func _hazards() -> Array:
		return [self] if called else []

	func one_step() -> String:
		_planned = true
		source.hold = {}
		does = ""
		_roam_on(DT)
		return "brakes" if does == "" and source.hold == {"brake_held": true} else does


var _t := T.new("bot_storm_task_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# What is different from a ball that stands far from the thrower, and what a robot does then.
	_ask("far from the thrower", {}, "drives to %s" % THROWER)
	_ask("near the thrower", {"at": THROWER + Vector3.LEFT * 5.0}, "brakes")
	_ask("fast and not yet near the thrower", {"at": THROWER + Vector3.LEFT * 40.0, "speed": 46.0}, "brakes")
	_ask("near the post with the lightning", {"at": THROWER + Vector3.LEFT * 5.0, "left": 5.0}, "drives to %s" % THROWER)
	_ask("while the gap is sought", {"gap": true}, "corners to %s" % THROWER)
	_ask("while the hand calls", {"called": true}, "goes through the calls to %s" % THROWER)
	_ask("by the fallen hand", {"fallen": true}, "drives to %s" % WARDEN_AT)
	_ask("with nothing to carry", {"target": Vector3.INF}, "fights at %s" % WARDEN_AT)
	var _count := _t.eq("check count", _t.checks, EXPECTED_CHECKS - 1)
	quit(_t.verdict())


func _ask(when: String, now: Dictionary, wanted: String) -> void:
	var game := StandGame.new()
	var warden := game.flow.warden
	root.add_child(warden)
	warden.global_position = WARDEN_AT
	game.player.at = now.get("at", Vector3.ZERO)
	game.player.speed = now.get("speed", 0.0)
	game.world.target = now.get("target", THROWER)
	var field := game.world.field
	var relay := StandRelay.new()
	var phrase := StandPhrase.new()
	var carry := StandStrike.new()
	phrase.fallen = now.get("fallen", false)
	relay.gap = now.get("gap", false)
	relay.active = true
	relay.phrase = phrase
	carry.left = now.get("left", 0.0)
	field.relay = relay
	field.carry = carry
	for robot: String in ROBOTS:
		var pilot := Pilot.new(game, robot, 1)
		pilot.called = now.get("called", false)
		var _does := _t.eq("%s, the %s" % [when, robot], pilot.one_step(), wanted)
	relay.free()
	field.free()
	warden.free()
