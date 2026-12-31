# guards: src/presentation/mind_gestures.gd fingers shares
extends SceneTree
# PLANT --plant-bent-back -> [no outer joint bends backwards past straight]
# PLANT --plant-open-fist -> [the fist curls every outer joint clearly beyond the grip]
# PLANT --plant-root-up -> [no root joint is raised far past straight]

# The fingers of the hand on its post through all four calls, on the true model in its grip: no outer joint bends
# backwards past straight, no root joint is raised too far, and the gate's fist curls beyond the grip.

const T := preload("res://tests/support/t.gd")
const Gestures := preload("res://src/presentation/mind_gestures.gd")
const Phrase := preload("res://src/world/events/perch_phrase.gd")

const GLB := "res://assets/models/warden_mind.glb"
const RATES := [60, 90, 120]
# Degrees past straight.
const BACK_MOST := 5.0
const ROOT_UP_MOST := 45.0
# The fist curls each outer joint at least this far beyond the resting grip.
const FIST_LEAST := 30.0

var t: T
var skel: Skeleton3D


func _initialize() -> void:
	t = T.new("mind_gestures_test")
	if t.refused:
		return
	_run.call_deferred()


# How far the bone is bent from straight, in degrees: curled or lowered above 0, backwards or raised below.
func _bend(bone: int) -> float:
	var straight := skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	var turn := skel.get_bone_pose_rotation(bone) * straight.inverse()
	return wrapf(rad_to_deg(2.0 * atan2(turn.x, turn.w)), -180.0, 180.0)


func _run() -> void:
	var body: Node3D = (load(GLB) as PackedScene).instantiate()
	root.add_child(body)
	skel = body.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
	player.play("perch")
	player.advance(1.0)
	player.pause()
	var held := {}
	var grip := {}
	var roots: Array[int] = []
	var outer: Array[int] = []
	for finger in Gestures.FINGERS:
		for joint in Gestures.JOINTS:
			var bone := skel.find_bone("Finger%d_%d" % [finger, joint])
			if bone < 0:
				continue
			held[bone] = skel.get_bone_pose_rotation(bone)
			grip[bone] = _bend(bone)
			if joint == 0:
				roots.append(bone)
			else:
				outer.append(bone)
	var _a := t.check("every finger has its root and two outer joints, curled in the grip",
		roots.size() == 4 and outer.size() == 8 and outer.all(func(b: int) -> bool: return float(grip[b]) > 20.0), str(grip))
	for what: int in [Phrase.POINT, Phrase.GATE, Phrase.SWEEP, Phrase.JAR]:
		for hz: int in RATES:
			_call(what, hz, held, grip, roots, outer)
	body.free()
	quit(t.verdict())


func _call(what: int, hz: int, held: Dictionary, grip: Dictionary, roots: Array[int], outer: Array[int]) -> void:
	var back := 0.0
	var raised := 0.0
	var back_at := ""
	var most := {}
	var folded := 0.0
	var folded_at := ""
	var last := grip.duplicate()
	for i: int in ceili((Gestures.SECONDS + Gestures.LAG_S * Gestures.JOINTS) * hz) + 1:
		var age := float(i) / hz
		for bone: int in held:
			var pose: Quaternion = held[bone]
			skel.set_bone_pose_rotation(bone, pose)
		Gestures.fingers(what, age, skel, 0)
		for bone: int in held:
			if T.plant_active("--plant-bent-back") and bone in outer and what == Phrase.SWEEP:
				skel.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, -0.5) * skel.get_bone_pose_rotation(bone))
			if T.plant_active("--plant-root-up") and bone in roots and what == Phrase.JAR:
				skel.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, -0.5) * skel.get_bone_pose_rotation(bone))
			if T.plant_active("--plant-open-fist") and bone in outer and what == Phrase.GATE:
				var pose: Quaternion = held[bone]
				skel.set_bone_pose_rotation(bone, pose)
			# Followed from one frame to the next, so a joint curled past half a turn does not read as bent back.
			var was: float = last[bone]
			var bend := was + wrapf(_bend(bone) - was, -180.0, 180.0)
			last[bone] = bend
			var name := "%s at %.3f s" % [skel.get_bone_name(bone), age]
			if bone in outer:
				if -bend > back:
					back = -bend
					back_at = name
				most[bone] = maxf(float(most.get(bone, -INF)), bend - float(grip[bone]))
				if bend > folded:
					folded = bend
					folded_at = name
			else:
				raised = maxf(raised, -bend)
	var label := "call %d, %d Hz" % [what, hz]
	var _a := t.check("%s: no outer joint bends backwards past straight" % label, back <= BACK_MOST,
		"%.1f deg %s" % [back, back_at])
	var _b := t.check("%s: no root joint is raised far past straight" % label, raised <= ROOT_UP_MOST, "%.1f deg" % raised)
	if what == Phrase.GATE:
		var least := INF
		for bone: int in outer:
			least = minf(least, float(most[bone]))
		var _c := t.check("%s: the fist curls every outer joint clearly beyond the grip" % label, least >= FIST_LEAST,
			"least %.1f deg beyond" % least)
		print("note: %s: the most curled outer joint is %.1f deg from straight, %s" % [label, folded, folded_at])
