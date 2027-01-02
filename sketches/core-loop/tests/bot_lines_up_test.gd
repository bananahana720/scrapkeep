extends SceneTree
# guards: tools/bot_driver.gd before_wheel _rope_fight _act
# guards: tools/skill_band.gd make

# Rule: a wheel's ring takes only a ball that goes through it about along its cable. A robot that knows this rolls to a
# place behind the ring first, and so gets through from any side. One that comes from behind goes for the ring at once.
# The expert, a robot without a band and the learner know it. The novice and the newcomer go straight for the ring.
# On that way the robot hooks no machine in reach: the hook drags it off its line. Everywhere else it still tries to.
#
# Evidence limit: a point walks here, not a ball with weight, and nothing stands in its way.

const BotDriver := preload("res://tools/bot_driver.gd")
const SkillBand := preload("res://tools/skill_band.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const CableHoop := preload("res://src/world/cable_hoop.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const T := preload("res://tests/support/t.gd")

const PARK := "res://src/world/park/park_islands.json"
const EXPECTED_CHECKS := 23
const SIDES := 8
const AWAY_M := 60.0
const STEP_M := 0.3
# The way round a ring from its front, with room to spare. A point that has walked so far is stuck.
const WALK_M := 150.0
const DT := 1.0 / 90.0


class StandState:
	var grounded := true
	var air_actions := 1
	var velocity := Vector3.ZERO


class StandKit:
	var mounted := false
	var hooked := false
	var aim := {}


class StandAbilities:
	var casting := AbilityState.UNSTARTED


class StandPlayer:
	var at := Vector3.ZERO
	var state := StandState.new()
	var kit := StandKit.new()
	var abilities := StandAbilities.new()

	func ball_position() -> Vector3:
		return at

	func verb_ready(_verb: String) -> bool:
		return true

	func frozen() -> bool:
		return false

	func shown_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class StandWorld:
	var ride: RefCounted = null


class StandRun:
	var stage_time := 0.0
	var hp := 100.0
	var max_hp := 100.0

	func class_id() -> String:
		return "skipper"


class StandGame:
	var bot_driven := false
	var player := StandPlayer.new()
	var world := StandWorld.new()
	var run := StandRun.new()


# The fight while it asks for one wheel.
class AsksForWheel extends Islands:
	var mouth := Vector3.ZERO

	func plate_targets(_w: Variant) -> Array[Dictionary]:
		return [{"at": mouth, "what": "wheel", "go": true}]


class StandWarden extends Node3D:
	var mount_driver: AsksForWheel
	var home := Vector3.ZERO


# Keeps where the fight sends the robot.
class Pilot extends BotDriver:
	var sent := Vector3.INF

	func _act(steer: Vector3, _aim: Variant, _delta: float, _foe: Node3D = null, _evade := true) -> void:
		sent = steer

	func sent_by(warden: Node3D) -> Vector3:
		sent = Vector3.INF
		_rope_fight(warden, DT)
		return sent


# Counts the machines it would hook. What else its hands do is left out.
class Hooker extends BotDriver:
	var tried := 0

	func _try_chain_jump(_target: Node3D) -> bool:
		tried += 1
		return true

	func _ultimate_hands(_foe: Node3D) -> void:
		pass

	func _active_hands(_foe: Node3D) -> void:
		pass

	func _line_hands() -> void:
		pass

	func _threats() -> Array:
		return []

	func _specials(_foe: Node3D, _by_threat: bool) -> void:
		pass

	func _drive(_steer: Vector3, _aim: Variant, _delta: float, _cornering := false) -> void:
		pass

	func tried_at_wheel(warden: Node3D) -> int:
		tried = 0
		_rope_fight(warden, DT)
		return tried

	func tried_elsewhere() -> int:
		tried = 0
		_act(Vector3.ZERO, null, DT)
		return tried


var _t := T.new("bot_lines_up_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	for wheel: Dictionary in Islands.WHEELS:
		_wheel(wheel, _cable(park, str(wheel["first"])))
	var nowhere := Vector3(1, 2, 3)
	var _unknown := _t.eq("a mouth of no wheel is kept", BotDriver.before_wheel(Vector3(50, 2, 3), nowhere, Islands.WHEELS), nowhere)
	var knows := {"expert": true, "learner": true, "novice": false, "newcomer": false}
	for band: String in knows:
		var made: SkillBand = SkillBand.make(band, 1, 1)
		var _band := _t.eq("lines up: %s" % band, made.lines_up, knows[band])
	_fight(knows)
	_hooks()
	var _count := _t.eq("check count", _t.checks, EXPECTED_CHECKS - 1)
	quit(_t.verdict())


func _wheel(wheel: Dictionary, cable: Dictionary) -> void:
	var id: String = wheel["first"]
	var mouth: Vector3 = wheel["mouth"]
	var from := _point(cable["from"])
	var to := _point(cable["to"])
	var radius: float = cable["radius"]
	var way := (to - from).slide(Vector3.UP).normalized()
	var given: Vector3 = wheel["way"]
	var _same := _t.check("%s: the robot's ring and way are the cable's" % id, mouth == from and given.normalized().dot(way) > 0.999)
	var lost: Array[String] = []
	var lost_straight := 0
	for side in SIDES:
		var start := mouth - way.rotated(Vector3.UP, TAU * side / SIDES) * AWAY_M
		if not _gets_through(start, from, to, radius, true):
			lost.append("%d degrees" % roundi(360.0 * side / SIDES))
		if not _gets_through(start, from, to, radius, false):
			lost_straight += 1
	var _through := _t.check("%s: the ring takes it from every side" % id, lost.is_empty(), "not from %s" % ", ".join(lost))
	# From 90, 135, 180, 225 and 270 degrees round.
	var _control := _t.eq("%s: straight for the ring fails from five sides" % id, lost_straight, 5)
	var behind := mouth - way * AWAY_M
	var _at_once := _t.eq("%s: from behind it goes for the ring at once" % id, BotDriver.before_wheel(behind, mouth, Islands.WHEELS), mouth)


func _gets_through(start: Vector3, from: Vector3, to: Vector3, radius: float, lines_up: bool) -> bool:
	var at := start
	for i in int(WALK_M / STEP_M):
		var goal := BotDriver.before_wheel(at, from, Islands.WHEELS) if lines_up else from
		var along := at.direction_to(goal)
		# The ring is the goal and it is there: a ball does not stop in it, so this pass counts.
		if goal == from and at.distance_to(from) <= STEP_M:
			return CableHoop.goes_through(at, at + along * 2.0 * STEP_M, from, to, radius)
		at += along * STEP_M
	return false


func _fight(knows: Dictionary) -> void:
	var wheel: Dictionary = Islands.WHEELS[0]
	var mouth: Vector3 = wheel["mouth"]
	var way: Vector3 = wheel["way"]
	var game := StandGame.new()
	game.player.at = mouth + way.normalized().cross(Vector3.UP) * AWAY_M
	var warden := StandWarden.new()
	warden.mount_driver = AsksForWheel.new()
	warden.mount_driver.mouth = mouth
	var pilot := Pilot.new(game, "skipper", 1)
	var behind := BotDriver.before_wheel(game.player.at, mouth, Islands.WHEELS)
	var _no_band := _t.check("the fight sends a robot without a band behind the ring", behind != mouth and pilot.sent_by(warden) == behind, str(pilot.sent))
	for band: String in ["expert", "newcomer"]:
		pilot.band = SkillBand.make(band, 1, 1)
		var _sent := _t.eq("the fight sends the %s %s" % [band, "behind the ring" if knows[band] else "to the ring"],
			pilot.sent_by(warden), behind if knows[band] else mouth)
	warden.free()


func _hooks() -> void:
	var game := StandGame.new()
	var mouth: Vector3 = Islands.WHEELS[0]["mouth"]
	game.player.at = mouth + Vector3.RIGHT * AWAY_M
	var machine := Node3D.new()
	root.add_child(machine)
	machine.global_position = game.player.at + Vector3.RIGHT * 10.0
	game.player.kit.aim = {"body": machine}
	var warden := StandWarden.new()
	warden.mount_driver = AsksForWheel.new()
	warden.mount_driver.mouth = mouth
	var pilot := Hooker.new(game, "completionist", 1)
	var _before := _t.eq("a machine in reach is hooked", pilot.tried_elsewhere(), 1)
	for band: String in ["", "expert"]:
		pilot.band = SkillBand.make(band, 1, 1) if band != "" else null
		var who := "a robot without a band" if band == "" else "an expert"
		var _kept := _t.eq("%s hooks nothing on the way to a wheel" % who, pilot.tried_at_wheel(warden), 0)
		var _after := _t.eq("%s hooks again right after it" % who, pilot.tried_elsewhere(), 1)
	# Its kit has no chain yet, so the hook itself would say no. Only that nothing holds it back here is asked.
	pilot.band = SkillBand.make("newcomer", 1, 1)
	var _free := _t.eq("nothing holds a newcomer's hook back on the way to a wheel", pilot.tried_at_wheel(warden), 1)
	warden.free()
	machine.free()


func _cable(park: Dictionary, id: String) -> Dictionary:
	for key: String in park:
		if park[key] is Array:
			var rows: Array = park[key]
			for row: Variant in rows:
				if row is Dictionary:
					var spec: Dictionary = row
					if spec.get("id", "") == id:
						return spec
	return {}


func _point(row: Array) -> Vector3:
	var x: float = row[0]
	var y: float = row[1]
	var z: float = row[2]
	return Vector3(x, y, z)
