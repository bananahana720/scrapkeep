extends RefCounted

# Where PackPressure.lead_aim puts its aim for a ball that rolls straight and for one
# that weaves as a hand does: 15 degrees left and right, one full swing in 1.5 s.
# It only measures. One "lead|" line per attack, speed and way of rolling, each the
# median over eight moments of the swing:
#   lead    metres from the ball to the aim, when the attack commits
#   off     metres from the aim to where the ball is when the attack arrives
#   across  metres from the ball to the line attacker-to-aim when it arrives

const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Boss := preload("res://src/boss/boss.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SPEEDS := [14.0, 24.0, 29.0, 30.0, 31.0]
const WEAVE_DEG := 15.0
const WEAVE_S := 1.5
const ASIDE_M := 25.0
const DT := 1.0 / 90.0
const WARM_S := 3.0
const MOMENTS := 8


class Ball:
	extends RefCounted
	var at := Vector3.ZERO
	var v := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return v


static func attacks() -> Array:
	var sweep: Dictionary = Rogue.ATTACKS.sweep
	var drop: Dictionary = Rogue.ATTACKS.drop
	# The rogue's table counts beats. The one that sweeps and drops is the Gate Crane,
	# taken here at its own tempo and at site scale 1.
	var crane: Dictionary = Rogue.ROWS.rogue_crane
	var beat := 60.0 / float(crane.bpm)
	var half := Requisition.HULL.z * 0.5
	var warn := ChallengeDials.tell("brindle", BossRules.CHARGE_WARN, Hazard.MIN_WARN)
	# name, tell, travel speed, reach, body
	return [
		["mini-boss slam", Miniboss.SLAM_CROUCH + Miniboss.SLAM_LEAP, 0.0, 0.0, Miniboss.BODY_CONTACT],
		["mini-boss charge", Miniboss.CHARGE_BRACE, Miniboss.CHARGE_LENGTH / Miniboss.CHARGE_TIME, Miniboss.HIT_REACH, Miniboss.BODY_CONTACT],
		["rogue sweep", sweep.wind * beat, 2.0 * sweep.length / (sweep.strike * beat), sweep.reach + 1.0, float(crane.radius) + Tuning.RADIUS],
		["rogue drop", (drop.wind + drop.strike) * beat, 0.0, 0.0, float(crane.radius) + Tuning.RADIUS],
		["Brindle charge", warn, BossRules.CHARGE_SPEED, half + Boss.CHARGE_REACH, half + Tuning.RADIUS],
	]


static func report() -> void:
	for attack in attacks():
		for speed in SPEEDS:
			for weave in [0.0, WEAVE_DEG]:
				var lead: Array = []
				var off: Array = []
				var across: Array = []
				for i in MOMENTS:
					var got := _one(attack, speed, weave, WEAVE_S * i / MOMENTS)
					lead.append(got[0])
					off.append(got[1])
					across.append(got[2])
				print("lead|%-17s %4.0f  %-8s tell %.1f  lead %5.1f  off %5.1f (%4.1f to %4.1f)  across %5.1f" % [attack[0], speed,
					"straight" if weave == 0.0 else "weaving", attack[1], _median(lead), _median(off), off.min(), off.max(), _median(across)])
	PackPressure.reset_for_tests()


static func _velocity(speed: float, weave: float, t: float) -> Vector3:
	var heading := deg_to_rad(weave) * sin(TAU * t / WEAVE_S)
	return Vector3(cos(heading), 0.0, sin(heading)) * speed


static func _one(attack: Array, speed: float, weave: float, moment: float) -> Array:
	PackPressure.reset_for_tests()
	var t := moment - WARM_S
	var fresh := true
	while t <= moment + 1e-6:
		PackPressure.observe_tick(_velocity(speed, weave, t), DT, 0.0, fresh)
		fresh = false
		t += DT
	var ball := Ball.new()
	ball.v = _velocity(speed, weave, moment)
	var from := Vector3(0.0, 0.0, ASIDE_M)
	var tell: float = attack[1]
	var travel: float = attack[2]
	var aim := PackPressure.lead_aim(ball, from, tell, travel, attack[3], attack[4])
	var arrives := tell
	if travel > 0.0:
		arrives += maxf(0.0, Vector2(aim.x - from.x, aim.z - from.z).length() - float(attack[3])) / travel
	var at := Vector3.ZERO
	var passed := 0.0
	while passed < arrives:
		var step := minf(DT, arrives - passed)
		at += _velocity(speed, weave, moment + passed) * step
		passed += step
	var line := Vector2(aim.x - from.x, aim.z - from.z).normalized()
	var to := Vector2(at.x - from.x, at.z - from.z)
	return [Vector2(aim.x, aim.z).length(), Vector2(at.x - aim.x, at.z - aim.z).length(), absf(line.cross(to))]


static func _median(values: Array) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var mid := sorted.size() / 2
	return (float(sorted[mid - 1]) + float(sorted[mid])) / 2.0
