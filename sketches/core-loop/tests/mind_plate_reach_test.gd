extends SceneTree

const BossPosture := preload("res://src/combat/boss_posture.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const T := preload("res://tests/support/t.gd")

# The attack families the Mind taught the Remembered Cannon, which fires them as its own weapon: phase_cap is one phase
# per posture chunk and one per family, only the last phase exposes the plate, and phase 4 warns equal phase 3 warns,
# never under WARN_FLOOR.

const SEEDS := 50
const CENTER := Vector3(3.0, 0.0, -2.0)
const BALL := Vector3(9.0, 0.0, 4.0)

var _t := T.new("mind_plate_reach_test")


func _initialize() -> void:
	_rules()
	quit(_t.verdict())


func _rules() -> void:
	var cap := MindAttacks.phase_cap()
	_t.check("phase_cap is one phase per family and per posture chunk", cap == MindAttacks.FAMILIES.size() and cap == BossPosture.CHUNKS,
			"cap %d, families %d, chunks %d" % [cap, MindAttacks.FAMILIES.size(), BossPosture.CHUNKS])
	_t.check("only the last phase exposes the plate", MindAttacks.exposed(cap).has("plate") and not MindAttacks.exposed(3).has("plate"),
			"exposed(cap) %s, exposed(3) %s" % [MindAttacks.exposed(cap), MindAttacks.exposed(3)])
	var bad: Array = []
	for family in MindAttacks.FAMILIES:
		for s in SEEDS:
			var four: Array = MindAttacks.commit(family, s, BALL, CENTER, 4)
			var three: Array = MindAttacks.commit(family, s, BALL, CENTER, 3)
			for i in four.size():
				var w := float(four[i]["warn"])
				if w < MindAttacks.WARN_FLOOR or i >= three.size() or not is_equal_approx(w, float(three[i]["warn"])):
					bad.append("%s seed %d: %.2f" % [family, s, w])
	_t.check("every phase 4 warn is at least WARN_FLOOR and equals phase 3's", bad.is_empty(), "%s" % [bad.slice(0, 5)])
