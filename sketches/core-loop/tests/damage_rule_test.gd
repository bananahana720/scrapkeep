extends SceneTree

# PLANT --plant-raw-shove -> [a ball at 14 m/s keeps its speed from every side]
# PLANT --plant-hard-edge -> [with a share nobody pays a full hit for a hair less speed]

const T := preload("res://tests/support/t.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const ChallengeDials := preload("res://src/core/challenge_dials.gd")

# The big-hit push (DamageRule.shove):
# - the full push fades from 4.5 to 6 m/s;
# - above that a rolling ball keeps its speed and turns little, from every side;
# - the lift is capped, and there is no step where the rule starts.

const PUSH_MPS := 14.0
const LIFT_MPS := 9.0
const TURN_DEG := 16.7


func _initialize() -> void:
	var t := T.new("damage_rule_test")
	for speed in [0.0, 3.0, 4.5]:
		var velocity := Vector3(speed, 0.0, 0.0)
		var push := Vector3(-PUSH_MPS, LIFT_MPS, 2.0)
		t.check("at %.0f m/s the push is the attack's own" % speed, _shove(velocity, push).is_equal_approx(push), str(_shove(velocity, push)))
	for speed in [6.0, 6.25, 7.0, 8.0, 14.0, 24.0]:
		var least := INF
		var most := 0.0
		var lift := 0.0
		for side in 8:
			var velocity := Vector3(speed, 0.0, 0.0)
			var push := Vector3(PUSH_MPS, 0.0, 0.0).rotated(Vector3.UP, TAU * side / 8.0) + Vector3.UP * LIFT_MPS
			var after := velocity + _shove(velocity, push)
			var flat := Vector3(after.x, 0.0, after.z)
			least = minf(least, flat.length() / speed)
			most = maxf(most, rad_to_deg(flat.angle_to(velocity)))
			lift = maxf(lift, after.y)
		t.check("a ball at %.0f m/s keeps its speed from every side" % speed, least >= 0.9999 and most <= TURN_DEG,
			"keeps %.0f%%, turns %.1f deg" % [least * 100.0, most])
		t.near("a ball at %.0f m/s is lifted at most %.0f m/s" % [speed, DamageRule.KEEP_LIFT], lift, DamageRule.KEEP_LIFT, 0.001)
	var push := Vector3(-PUSH_MPS, LIFT_MPS, PUSH_MPS)
	var step := 0.0
	var last := _shove(Vector3(4.0, 0.0, 0.0), push)
	for i in 500:
		var now := _shove(Vector3(4.0 + i * 0.01, 0.0, 0.0), push)
		step = maxf(step, (now - last).length())
		last = now
	t.check("no step where the rule starts", step < 0.3, "most change per 0.01 m/s: %.3f m/s" % step)
	_pays(t)
	quit(t.verdict())


# What a ball at speed still pays of an ordinary hit (DamageRule.at_pace), and where the share comes from.
func _pays(t) -> void:
	for share in [0.0, 0.25, 0.4]:
		t.near("share %.2f: a slow ball pays all of it" % share, _part(0.84, share), 1.0)
		for pace in [1.0, 1.4, 2.0]:
			t.near("share %.2f: at %.1f times cruise that share is left" % [share, pace], _part(pace, share), share)
	t.near("with no share left the whole hit counts up to cruise", _part(0.99, 0.0), 1.0)
	var step := 0.0
	for i in 100:
		step = maxf(step, absf(_part(0.8 + i * 0.0025, 0.25) - _part(0.8 + (i + 1) * 0.0025, 0.25)))
	t.check("with a share nobody pays a full hit for a hair less speed", step < 0.02, "most change in 0.0025 of cruise: %.3f" % step)
	ChallengeDials.reset()
	for stage in [1, 4, 6]:
		t.near("stage %d: nothing is left by itself" % stage, LandingBook.glance_share(stage), 0.0)
	ChallengeDials.set_overrides(ChallengeDials.parse("mobs.glance_share_by_stage=0.25/0.25/0.25/0.4/0.4/0.4"))
	t.near("a run can set it, stage 1", LandingBook.glance_share(1), 0.25)
	t.near("a run can set it, stage 4", LandingBook.glance_share(4), 0.4)
	ChallengeDials.reset()
	t.near("and the next run starts from the data", LandingBook.glance_share(1), 0.0)


func _part(pace: float, share: float) -> float:
	return (1.0 if pace < 1.0 else share) if T.plant_active("--plant-hard-edge") else DamageRule.at_pace(pace, share)


func _shove(velocity: Vector3, push: Vector3) -> Vector3:
	return push if T.plant_active("--plant-raw-shove") else DamageRule.shove(velocity, push)
