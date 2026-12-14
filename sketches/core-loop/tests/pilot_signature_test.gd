extends SceneTree

const GameEvents := preload("res://src/core/game_events.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Signature := preload("res://src/presentation/pilot_signature.gd")
const TarnClaw := preload("res://src/combat/tarn_claw.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("pilot_signature_test")
var _done := false


class Player:
	func planar_velocity() -> Vector3:
		return Vector3(12, 0, 0)


class Combat extends Node:
	var last_shot := {"beat": 1}
	var ultimate := Knobs.new()

	class Knobs:
		func knob(_key: String, fallback: int) -> int:
			return fallback


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var events := GameEvents.new()
	var combat := Combat.new()
	var claw := TarnClaw.new()
	claw.name = "TarnClaw"
	claw.combat = combat
	combat.add_child(claw)
	root.add_child(combat)
	var context := {"events": events, "spawner": combat}
	_check_roster(context)
	_check_fallbacks(context)
	_check_tarn(context, claw)
	_t.check("retiring pilot disconnects gestures", events.shot_fired.get_connections().is_empty() and claw.snatch_swung.get_connections().is_empty())
	combat.free()
	events.free()
	quit(_t.verdict())
	return true


func _shell(id: String) -> Dictionary:
	var pod: Node3D
	if id == "tarn":
		var shell := (load(HeroAssets.SHELLS[id]) as PackedScene).instantiate() as Node3D
		pod = shell.find_child("Pod", true, false) as Node3D
		pod.get_parent().remove_child(pod)
		shell.free()
		HeroAssets.add_bracket_carrier(pod)
	else:
		pod = Node3D.new()
	root.add_child(pod)
	var pilot := (load(HeroAssets.PILOTS[id]) as PackedScene).instantiate() as Node3D
	pod.add_child(pilot)
	return {"class": id, "pilot": pilot, "pod": pod, "player": Player.new()}


func _check_roster(context: Dictionary) -> void:
	var shapes := {}
	for id in HeroAssets.PILOTS:
		var record := _shell(id)
		Signature.fit(record, context)
		var fitted_count: int = record.pod.get_child_count()
		Signature.fit(record, context)
		_t.eq(id + " refit adds no duplicate rig", record.pod.get_child_count(), fitted_count)
		var gear := record.pilot.find_children("SpeciesGear*", "BoneAttachment3D", true, false) as Array
		if id == "pylon_engineer":
			_t.check("Sable keeps her own gear", gear.is_empty() and not record.pod.has_node("PilotSignature"))
		else:
			_t.check(id + " mounts once on head", gear.size() == 1 and gear[0].bone_idx >= 0)
			if not gear.is_empty():
				var frame: Node3D = gear[0].get_node("HeadFrame")
				var left: MeshInstance3D = frame.get_child(0).get_node("Plate")
				var right: MeshInstance3D = frame.get_child(1).get_node("Plate")
				_t.check(id + " mirrors one surface", left.mesh == right.mesh and left.mesh.get_surface_count() == 1 and left.scale.x * right.scale.x < 0)
				shapes[left.mesh.get_aabb().size] = true
				context.events.jumped.emit(false)
				record.pod.get_node("PilotSignature").step(0.05)
				_t.check(id + " flares in opposite directions", frame.get_child(0).rotation.z * frame.get_child(1).rotation.z < 0)
		record.pod.free()
	_t.eq("six different silhouettes", shapes.size(), 6)


func _check_fallbacks(context: Dictionary) -> void:
	var partial := _shell("tarn")
	partial.pod.get_node("CarrierBank/ClawPivot_R").free()
	Signature.fit(partial, context)
	_t.check("missing hinge leaves stock pair intact", partial.pod.get_node("CarrierBank/ClawUpper_L").visible and not partial.pod.has_node("CarrierBank/Redjaw_L"))
	partial.pod.free()
	var pod := Node3D.new()
	Signature.fit({"class": "tarn", "pod": pod, "pilot": pod}, context)
	_t.check("no skeleton or bank needs no parts", pod.get_child_count() == 1 and not pod.has_node("SpeciesGear"))
	pod.free()
	var headless := Node3D.new()
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("spine")
	headless.add_child(skeleton)
	Signature.fit({"class": "tarn", "pod": headless, "pilot": headless}, context)
	_t.check("no head bone leaves the skeleton untouched", skeleton.get_child_count() == 0)
	headless.free()
	var still := _shell("tarn")
	Signature.fit(still, {})
	_t.check("without events keep original claws", still.pod.get_node("CarrierBank/ClawUpper_R").visible and not still.pod.has_node("CarrierBank/Redjaw_R"))
	still.pod.free()
	var preview := _shell("tarn")
	Signature.fit(preview, {"events": context.events})
	context.events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
	preview.pod.get_node("PilotSignature").step(0.1)
	_t.check("no combat beat sweeps both", preview.pod.get_node("CarrierBank/Redjaw_L/Rake").visible and preview.pod.get_node("CarrierBank/Redjaw_R/Rake").visible)
	preview.pod.free()


func _check_tarn(context: Dictionary, claw: TarnClaw) -> void:
	var record := _shell("tarn")
	Signature.fit(record, context)
	var events := context.events as GameEvents
	var rig := record.pod.get_node("PilotSignature") as Signature
	var bank := record.pod.get_node("CarrierBank") as Node3D
	var left := bank.get_node("Redjaw_L") as Node3D
	var right := bank.get_node("Redjaw_R") as Node3D
	var ear := record.pilot.find_child("OcellusLeft", true, false) as Node3D
	_t.check("pivot aligned and no duplicate jaw", left.position == bank.get_node("ClawPivot_L").position and not bank.get_node("ClawUpper_L").visible)
	events.shot_fired.emit("revolver", Vector3.ZERO, Vector3.FORWARD)
	rig.step(0.06)
	_t.check("other shots do not rake", not left.get_node("Rake").visible and not right.get_node("Rake").visible)
	events.ultimate_started.emit("other", "arc", Vector3.ZERO, Vector3.FORWARD, 1.0)
	events.ultimate_peak.emit("other", Vector3.UP)
	events.ultimate_landed.emit("other", Vector3.ZERO, 0, 0.0)
	rig.step(0.08)
	_t.check("unrelated ultimate leaves claws idle", not left.get_node("Rake").visible and not right.get_node("Rake").visible)
	for beat in [1, 2, 3]:
		context.spawner.last_shot.beat = beat
		events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
		rig.step(0.16)
		_t.check("sweep %d uses the right hand(s)" % beat, left.get_node("Rake").visible == (beat != 2) and right.get_node("Rake").visible == (beat != 1))
	rig.step(0.2)
	_t.check("sweep clears before the next beat", not left.get_node("Rake").visible and not right.get_node("Rake").visible)
	for ability in ["claw_pull", "claw_drag"]:
		events.slot_cast.emit("special", ability, Vector3.ZERO)
		rig.step(0.16)
		_t.check(ability + " closes both jaws", right.get_node("Sickle").rotation.z < 0.0 and left.get_node("Sickle").rotation.z > 0.0)
	var baseline := Transform3D.IDENTITY
	for rate in [60, 90, 120]:
		events.stage_content_cleared.emit("test")
		events.slot_cast.emit("special", "clamp", Vector3.ZERO)
		for frame in int(rate / 10):
			rig.step(1.0 / rate)
		var windup: float = right.get_node("Sickle").rotation.z
		for frame in int(rate / 10):
			rig.step(1.0 / rate)
		var shut: float = right.get_node("Sickle").rotation.z
		_t.check("clamp snaps at %d Hz" % rate, windup > 0.35 and shut < 0.0 and right.get_node("Fang").rotation.z > 0.0)
		if rate == 60:
			baseline = right.transform
		_t.check("same clamp timing %d Hz" % rate, baseline.is_equal_approx(right.transform))
	events.line_state_changed.emit("latched_body", null, Vector3.ZERO, "test")
	rig.step(0.6)
	_t.check("tether holds jaw shut", right.rotation.y > 0.8 and right.get_node("Sickle").rotation.z < 0.0)
	events.line_state_changed.emit("idle", null, Vector3.ZERO, "test")
	rig.step(0.16)
	_t.check("release kicks jaw up", right.rotation.z > 0.5 and right.get_node("Sickle").rotation.z > 0.0)
	events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	rig.step(0.17)
	var slam_size: float = right.get_node("Rake").scale.x
	_t.check("slam drives both claws down", right.rotation.z < -1.0 and left.rotation.z > 1.0 and slam_size > 1.0)
	rig.step(0.19)
	_t.check("heavy slam cuts outlast the sweep", right.get_node("Rake").visible and left.get_node("Rake").visible)
	events.ultimate_started.emit("redjaw_rend", "arc", Vector3.ZERO, Vector3.FORWARD, 1.0)
	context.spawner.last_shot.beat = 1
	events.shot_fired.emit("claw_sweep", Vector3.ZERO, Vector3.FORWARD)
	rig.step(0.1)
	_t.check("ordinary shot cannot replace rend", right.get_node("Rake").visible and left.get_node("Rake").visible)
	for beat in [1, 2]:
		claw.tech("redjaw_rend", beat, Vector3.ZERO, Vector3.FORWARD, 1.0)
		rig.step(0.16)
		_t.check("snatch %d follows actual tech" % beat, right.get_node("Rake").visible == (beat == 1) and left.get_node("Rake").visible == (beat == 2))
	events.ultimate_peak.emit("redjaw_rend", Vector3.UP)
	rig.step(0.14)
	_t.check("peak opens pair", left.rotation.z < -0.5 and right.rotation.z > 0.5 and not is_zero_approx(ear.rotation.z))
	events.ultimate_cancelled.emit("redjaw_rend", "test", true)
	_t.check("cancel resets ears and blades immediately", is_zero_approx(ear.rotation.z) and not left.get_node("Rake").visible)
	events.ultimate_landed.emit("redjaw_rend", Vector3.ZERO, 1, 10.0)
	rig.step(0.17)
	_t.check("finisher spreads wider than slam", right.get_node("Rake").scale.x > slam_size)
	rig.step(0.5)
	_t.check("no lingering cuts", not right.get_node("Rake").visible and not left.get_node("Rake").visible)
	claw.hurled.emit()
	rig.step(0.16)
	_t.check("seized target release lifts both claws", right.rotation.z > 0.5 and left.rotation.z < -0.5)
	record.reduced_pref = true
	events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	rig.step(0.12)
	_t.check("reduced motion keeps pose without trails", absf(right.rotation.z) < 0.4 and not right.get_node("Rake").visible)
	record.pod.free()
