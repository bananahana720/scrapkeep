extends SceneTree

# PLANT --plant-short-list -> [every list by stage reaches the last stage]

# Every list with a value for each stage reaches as far as the longest run: a stage no list names must not fall back to a
# value nobody chose for it. Reads the tables only, so it is over in a second.

const ChallengeDials := preload("res://src/core/challenge_dials.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const Warden := preload("res://src/combat/warden.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const T := preload("res://tests/support/t.gd")
const NOBODY := -12345.0

var _t := T.new("stage_lists_test")


func _initialize() -> void:
	var last: int = ParkDefs.ALL.size()
	_t.check("the longest run has stages behind the first six", last > 6, str(last))
	ChallengeDials.quiet = true
	if T.plant_active("--plant-short-list"):
		ChallengeDials.set_overrides({"mobs.damage_by_stage": [1, 1, 1, 1, 1]})
	var short := []
	for key: String in ChallengeDials.DEFAULTS:
		if not key.ends_with("_by_stage"):
			continue
		for stage in range(1, last + 1):
			if ChallengeDials.by_stage_or(key, stage, NOBODY) == NOBODY:
				short.append("%s at %d" % [key, stage])
	_t.eq("every list by stage reaches the last stage", short, [])
	for stage in range(7, last + 1):
		var softer := []
		for key: String in ChallengeDials.DEFAULTS:
			if key.ends_with("_by_stage") and ChallengeDials.by_stage(key, stage) != ChallengeDials.by_stage(key, 6):
				softer.append(key)
		_t.eq("stage %d is as hard as the sixth" % stage, softer, [])
		_t.check("and so are the Warden's answer, the chasers and the hazards", Warden.counter_damage(stage) == Warden.counter_damage(6) and Warden.counter_damage(stage) > 0.0
			and Chaser.stage_speed(stage) == Chaser.stage_speed(6) and Chaser.stage_speed(stage) > Chaser.SPEED and HazardHits.applies(stage),
			"%.1f, %.1f m/s, %s" % [Warden.counter_damage(stage), Chaser.stage_speed(stage), HazardHits.applies(stage)])
	quit(_t.verdict())
